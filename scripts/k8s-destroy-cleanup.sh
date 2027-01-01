#!/usr/bin/env bash
set -euo pipefail

: "${CLUSTER_NAME:?CLUSTER_NAME is required}"
: "${AWS_REGION:?AWS_REGION is required}"
: "${NAMESPACE:?NAMESPACE is required}"
APP_NAMESPACE="${APP_NAMESPACE:-roboshop}"

echo "Cleaning Kubernetes resources, namespaces, load balancers, and disks for ${CLUSTER_NAME}"

cluster_ready=false
if aws eks describe-cluster --name "${CLUSTER_NAME}" --region "${AWS_REGION}" >/dev/null 2>&1; then
  if [[ -z "${VPC_ID:-}" ]]; then
    VPC_ID=$(aws eks describe-cluster --name "${CLUSTER_NAME}" --region "${AWS_REGION}" \
      --query 'cluster.resourcesVpcConfig.vpcId' --output text)
  fi
  aws eks update-kubeconfig --name "${CLUSTER_NAME}" --region "${AWS_REGION}" >/dev/null
  if kubectl get --raw=/readyz --request-timeout=10s >/dev/null 2>&1; then
    cluster_ready=true
  else
    echo "EKS API is not reachable; continuing with AWS load balancer and disk cleanup"
  fi
fi

if [[ -z "${VPC_ID:-}" || "${VPC_ID}" == "None" ]]; then
  VPC_ID=$(aws ec2 describe-vpcs --region "${AWS_REGION}" \
    --filters "Name=tag:Name,Values=${CLUSTER_NAME%-eks}" \
    --query 'Vpcs[0].VpcId' --output text)
fi

if [[ -z "${VPC_ID:-}" || "${VPC_ID}" == "None" ]]; then
  echo "No VPC found for ${CLUSTER_NAME}; skipping AWS load balancer cleanup"
  VPC_ID=""
fi

strip_finalizers() {
  local resource="$1"
  kubectl get "${resource}" -A -o jsonpath='{range .items[*]}{.metadata.namespace}{" "}{.metadata.name}{"\n"}{end}' 2>/dev/null \
    | while read -r ns name; do
        [[ -z "${name}" ]] && continue
        if [[ -n "${ns}" ]]; then
          kubectl patch "${resource}" "${name}" -n "${ns}" --type=merge -p '{"metadata":{"finalizers":[]}}' >/dev/null || true
        else
          kubectl patch "${resource}" "${name}" --type=merge -p '{"metadata":{"finalizers":[]}}' >/dev/null || true
        fi
      done
}

if [[ "${cluster_ready}" == "true" ]]; then
  echo "Deleting LoadBalancer services"
  kubectl get svc -A -o jsonpath='{range .items[?(@.spec.type=="LoadBalancer")]}{.metadata.namespace}{" "}{.metadata.name}{"\n"}{end}' \
    | while read -r ns name; do
        [[ -z "${ns}" ]] && continue
        kubectl delete svc "${name}" -n "${ns}" --ignore-not-found --wait=true --timeout=180s
      done

  echo "Deleting Prometheus and Alertmanager resources"
  strip_finalizers prometheus
  strip_finalizers alertmanager
  kubectl delete prometheus,alertmanager,servicemonitor,podmonitor,prometheusrule --all -A --ignore-not-found --wait=false || true

  echo "Deleting PVCs and PVs"
  kubectl delete pvc --all -A --ignore-not-found --wait=true --timeout=180s
  kubectl delete pv --all --ignore-not-found --wait=true --timeout=180s

  echo "Deleting namespace ${APP_NAMESPACE}"
  kubectl delete namespace "${APP_NAMESPACE}" --ignore-not-found --wait=true --timeout=180s || true
  if kubectl get namespace "${APP_NAMESPACE}" >/dev/null 2>&1; then
    echo "Namespace ${APP_NAMESPACE} is still present; clearing leftover finalizers"
    kubectl get namespace "${APP_NAMESPACE}" -o json \
      | python3 -c 'import json,sys; ns=json.load(sys.stdin); ns["spec"]["finalizers"]=[]; print(json.dumps(ns))' \
      | kubectl replace --raw "/api/v1/namespaces/${APP_NAMESPACE}/finalize" -f - >/dev/null || true
    kubectl wait --for=delete "namespace/${APP_NAMESPACE}" --timeout=60s || true
  fi
fi

wait_for_empty() {
  local description="$1"
  local command="$2"
  local attempt
  for attempt in $(seq 1 60); do
    if eval "${command}"; then
      echo "${description} cleared"
      return 0
    fi
    echo "Waiting for ${description} (${attempt}/60)"
    sleep 10
  done
  return 1
}

classic_lb_count() {
  aws elb describe-load-balancers --region "${AWS_REGION}" \
    --query "length(LoadBalancerDescriptions[?VPCId=='${VPC_ID}'])" --output text
}

v2_lb_count() {
  aws elbv2 describe-load-balancers --region "${AWS_REGION}" \
    --query "length(LoadBalancers[?VpcId=='${VPC_ID}'])" --output text
}

k8s_volume_ids() {
  aws ec2 describe-volumes --region "${AWS_REGION}" \
    --filters "Name=tag:kubernetes.io/cluster/${CLUSTER_NAME},Values=owned,shared" \
    --query 'Volumes[].VolumeId' --output text
}

if [[ -z "${VPC_ID}" ]]; then
  echo "Kubernetes cleanup finished"
  exit 0
fi

echo "Waiting for Kubernetes load balancers to disappear"
if ! wait_for_empty "classic load balancers" "[[ \$(classic_lb_count) == 0 ]]"; then
  echo "Deleting leftover classic load balancers in ${VPC_ID}"
  aws elb describe-load-balancers --region "${AWS_REGION}" \
    --query "LoadBalancerDescriptions[?VPCId=='${VPC_ID}'].LoadBalancerName" --output text \
    | tr '\t' '\n' | while read -r name; do
        [[ -z "${name}" ]] && continue
        aws elb delete-load-balancer --region "${AWS_REGION}" --load-balancer-name "${name}"
      done
  wait_for_empty "classic load balancers" "[[ \$(classic_lb_count) == 0 ]]"
fi

if ! wait_for_empty "v2 load balancers" "[[ \$(v2_lb_count) == 0 ]]"; then
  echo "Deleting leftover v2 load balancers in ${VPC_ID}"
  aws elbv2 describe-load-balancers --region "${AWS_REGION}" \
    --query "LoadBalancers[?VpcId=='${VPC_ID}'].LoadBalancerArn" --output text \
    | tr '\t' '\n' | while read -r arn; do
        [[ -z "${arn}" ]] && continue
        aws elbv2 delete-load-balancer --region "${AWS_REGION}" --load-balancer-arn "${arn}"
      done
  wait_for_empty "v2 load balancers" "[[ \$(v2_lb_count) == 0 ]]"
fi

echo "Waiting for Kubernetes disks to disappear"
if ! wait_for_empty "Kubernetes disks" "[[ -z \$(k8s_volume_ids | xargs) ]]"; then
  echo "Deleting leftover Kubernetes disks"
  for volume_id in $(k8s_volume_ids); do
    [[ -z "${volume_id}" || "${volume_id}" == "None" ]] && continue
    aws ec2 detach-volume --region "${AWS_REGION}" --volume-id "${volume_id}" --force >/dev/null || true
    aws ec2 wait volume-available --region "${AWS_REGION}" --volume-ids "${volume_id}" || true
    aws ec2 delete-volume --region "${AWS_REGION}" --volume-id "${volume_id}"
  done
  wait_for_empty "Kubernetes disks" "[[ -z \$(k8s_volume_ids | xargs) ]]"
fi

echo "Waiting for Kubernetes load balancer security groups"
wait_for_empty "k8s load balancer security groups" \
  "[[ \$(aws ec2 describe-security-groups --region ${AWS_REGION} --filters Name=vpc-id,Values=${VPC_ID} --query \"length(SecurityGroups[?starts_with(GroupName, 'k8s-')])\" --output text) == 0 ]]" \
  || {
    echo "Deleting leftover k8s load balancer security groups"
    aws ec2 describe-security-groups --region "${AWS_REGION}" \
      --filters "Name=vpc-id,Values=${VPC_ID}" \
      --query "SecurityGroups[?starts_with(GroupName, 'k8s-')].GroupId" --output text \
      | tr '\t' '\n' | while read -r sg; do
          [[ -z "${sg}" ]] && continue
          aws ec2 delete-security-group --region "${AWS_REGION}" --group-id "${sg}" || true
        done
  }

echo "Kubernetes cleanup finished"
