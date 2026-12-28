#!/usr/bin/env bash
set -euo pipefail

: "${CLUSTER_NAME:?CLUSTER_NAME is required}"
: "${AWS_REGION:?AWS_REGION is required}"
: "${VPC_ID:?VPC_ID is required}"
: "${NAMESPACE:?NAMESPACE is required}"

echo "Cleaning Kubernetes resources, load balancers, and disks for ${CLUSTER_NAME}"

cluster_ready=false
if aws eks describe-cluster --name "${CLUSTER_NAME}" --region "${AWS_REGION}" >/dev/null 2>&1; then
  aws eks update-kubeconfig --name "${CLUSTER_NAME}" --region "${AWS_REGION}" >/dev/null
  cluster_ready=true
fi

if [[ "${cluster_ready}" == "true" ]]; then
  echo "Deleting LoadBalancer services"
  kubectl get svc -A -o jsonpath='{range .items[?(@.spec.type=="LoadBalancer")]}{.metadata.namespace}{" "}{.metadata.name}{"\n"}{end}' \
    | while read -r ns name; do
        [[ -z "${ns}" ]] && continue
        kubectl delete svc "${name}" -n "${ns}" --ignore-not-found --wait=true --timeout=180s
      done

  echo "Deleting PVCs and PVs"
  kubectl delete pvc --all -A --ignore-not-found --wait=true --timeout=180s
  kubectl delete pv --all --ignore-not-found --wait=true --timeout=180s

  echo "Deleting namespace ${NAMESPACE}"
  kubectl delete namespace "${NAMESPACE}" --ignore-not-found --wait=true --timeout=180s

  echo "Deleting kube-prometheus-stack CRDs"
  kubectl delete crd \
    alertmanagerconfigs.monitoring.coreos.com \
    alertmanagers.monitoring.coreos.com \
    podmonitors.monitoring.coreos.com \
    probes.monitoring.coreos.com \
    prometheusagents.monitoring.coreos.com \
    prometheuses.monitoring.coreos.com \
    prometheusrules.monitoring.coreos.com \
    scrapeconfigs.monitoring.coreos.com \
    servicemonitors.monitoring.coreos.com \
    thanosrulers.monitoring.coreos.com \
    --ignore-not-found --wait=true --timeout=180s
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
