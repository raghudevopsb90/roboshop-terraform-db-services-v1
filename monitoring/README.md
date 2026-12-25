# EKS monitoring

Sends EKS metrics to Amazon Managed Prometheus and shows them in Grafana.

    EKS nodes, pods -> OTEL collector -> Amazon Managed Prometheus -> Grafana

There are two ways to install it. Use one or the other on a cluster, not both: they create resources with the same names.

- [With make](#with-make): one command.
- [By hand](#by-hand): every step as a command, to see how it works.

## Before you start

- Create the cluster first with the Terraform in the repo root. It also creates the private network endpoint for Prometheus.
- Work on the workstation server. The EKS API is private, and the server has the admin role.
- The server needs `aws`, `kubectl`, `docker`, `jq`, `curl` and, for make, `terraform`.
- Connect kubectl to the cluster:

      aws eks update-kubeconfig --region us-east-1 --name roboshop-dev-eks

Run everything below from this `monitoring` folder.

## With make

| Command | What it does |
|---|---|
| `make apply env=dev` | Installs everything: images, Prometheus, OTEL collector, Grafana |
| `make verify env=dev` | Checks the pods, and that metrics are arriving |
| `make password` | Prints the Grafana admin password |
| `make plan env=dev` | Previews changes |
| `make destroy env=dev` | Removes everything except the images, including the metrics history |

`apply` and `destroy` do not ask for confirmation. Run `make destroy` **before** you destroy the cluster.

After `make apply`, wait about 2 minutes, run `make verify env=dev`, then [open Grafana](#open-grafana).

## By hand

Run all the steps in the same terminal, because later steps use the variables from step 1.

### 1. Set the variables

```bash
export AWS_REGION=us-east-1 AWS_PAGER=""
export CLUSTER=roboshop-dev-eks
export ACCOUNT_ID=$(aws sts get-caller-identity --query Account --output text)
export REGISTRY=$ACCOUNT_ID.dkr.ecr.$AWS_REGION.amazonaws.com
export OIDC=$(aws eks describe-cluster --name $CLUSTER --query cluster.identity.oidc.issuer --output text | sed 's#https://##')
echo $ACCOUNT_ID $OIDC
```

### 2. Put the images in ECR

The cluster has no internet route, so it can only pull from private ECR. Skip this step if both images are already there.

```bash
aws ecr create-repository --repository-name otel-collector-contrib
aws ecr create-repository --repository-name grafana-amp
aws ecr get-login-password | docker login --username AWS --password-stdin $REGISTRY

docker pull docker.io/otel/opentelemetry-collector-contrib:0.167.0
docker tag docker.io/otel/opentelemetry-collector-contrib:0.167.0 $REGISTRY/otel-collector-contrib:0.167.0
docker push $REGISTRY/otel-collector-contrib:0.167.0

docker build -t $REGISTRY/grafana-amp:13.4.1-3.3.6 grafana
docker push $REGISTRY/grafana-amp:13.4.1-3.3.6
```

### 3. Create the Prometheus workspace

```bash
export WORKSPACE_ID=$(aws amp create-workspace --alias $CLUSTER --query workspaceId --output text)
export WORKSPACE_ARN=arn:aws:aps:$AWS_REGION:$ACCOUNT_ID:workspace/$WORKSPACE_ID
aws amp wait workspace-active --workspace-id $WORKSPACE_ID
echo $WORKSPACE_ID
```

### 4. Let pods use IAM roles

This registers the cluster's identity provider with IAM. It is needed once per cluster.

```bash
aws iam create-open-id-connect-provider --url https://$OIDC --client-id-list sts.amazonaws.com
```

### 5. Create the two IAM roles

The collector may only write metrics. Grafana may only read them.

```bash
trust() {
  jq -n --arg arn arn:aws:iam::$ACCOUNT_ID:oidc-provider/$OIDC --arg oidc $OIDC --arg sa $1 '{
    Version: "2012-10-17",
    Statement: [{Effect: "Allow", Principal: {Federated: $arn}, Action: "sts:AssumeRoleWithWebIdentity",
      Condition: {StringEquals: {($oidc + ":aud"): "sts.amazonaws.com", ($oidc + ":sub"): ("system:serviceaccount:observability:" + $sa)}}}]}'
}
allow() {
  jq -n --arg arn $WORKSPACE_ARN '{Version: "2012-10-17", Statement: [{Effect: "Allow", Action: $ARGS.positional, Resource: $arn}]}' --args "$@"
}

aws iam create-role --role-name $CLUSTER-otel-collector --assume-role-policy-document "$(trust otel-collector)"
aws iam put-role-policy --role-name $CLUSTER-otel-collector --policy-name amp-remote-write \
  --policy-document "$(allow aps:RemoteWrite)"

aws iam create-role --role-name $CLUSTER-grafana --assume-role-policy-document "$(trust grafana)"
aws iam put-role-policy --role-name $CLUSTER-grafana --policy-name amp-query \
  --policy-document "$(allow aps:GetLabels aps:GetMetricMetadata aps:GetSeries aps:QueryMetrics)"
```

### 6. Install the OTEL collector

The first command fills in the collector config, which is shared with the Terraform.

```bash
sed -e "s|\${aws_region}|$AWS_REGION|" -e "s|\${namespace}|observability|" -e "s|\${cluster_name}|$CLUSTER|" \
  -e "s|\${remote_write_endpoint}|https://aps-workspaces.$AWS_REGION.amazonaws.com/workspaces/$WORKSPACE_ID/api/v1/remote_write|" \
  -e 's|\$\${env|${env|' otel-collector-config.yaml.tftpl > /tmp/otel-config.yaml

kubectl create namespace observability
kubectl -n observability create configmap otel-collector --from-file=config.yaml=/tmp/otel-config.yaml
sed -e "s|ACCOUNT_ID|$ACCOUNT_ID|" -e "s|CLUSTER|$CLUSTER|" manual/otel-collector.yaml | kubectl apply -f -
kubectl -n observability rollout status daemonset/otel-collector
```

### 7. Check that metrics are arriving

Wait about 2 minutes. This should print the number of pods in the cluster.

```bash
bash scripts/query.sh $CLUSTER 'count(k8s_pod_phase)'
```

If it does not, look for errors in the collector log:

```bash
kubectl -n observability logs daemonset/otel-collector --tail=50
```

### 8. Install Grafana

```bash
kubectl -n observability create secret generic grafana --from-literal=admin-password="$(openssl rand -hex 12)"
kubectl -n observability create configmap grafana-dashboards --from-file=grafana/dashboards
sed -e "s|ACCOUNT_ID|$ACCOUNT_ID|" -e "s|CLUSTER|$CLUSTER|" -e "s|WORKSPACE_ID|$WORKSPACE_ID|" manual/grafana.yaml | kubectl apply -f -
kubectl -n observability rollout status deployment/grafana
```

Now [open Grafana](#open-grafana).

### Remove a manual install

This deletes the metrics history. Run step 1 first if you are in a new terminal.

```bash
export WORKSPACE_ID=$(aws amp list-workspaces --alias $CLUSTER --query 'workspaces[0].workspaceId' --output text)
kubectl delete namespace observability
kubectl delete clusterrolebinding otel-collector
kubectl delete clusterrole otel-collector
aws iam delete-role-policy --role-name $CLUSTER-otel-collector --policy-name amp-remote-write
aws iam delete-role --role-name $CLUSTER-otel-collector
aws iam delete-role-policy --role-name $CLUSTER-grafana --policy-name amp-query
aws iam delete-role --role-name $CLUSTER-grafana
aws iam delete-open-id-connect-provider --open-id-connect-provider-arn arn:aws:iam::$ACCOUNT_ID:oidc-provider/$OIDC
aws amp delete-workspace --workspace-id $WORKSPACE_ID
```

## Open Grafana

Grafana has no public address.

1. On the server, get the password: `make password`
2. On your own computer, run this and leave it running:

       ssh -t -L 3000:localhost:3000 ec2-user@<server-ip> kubectl -n observability port-forward svc/grafana 3000:80

3. Browse to http://localhost:3000/d/eks-overview and sign in as `admin`.

Dashboards saved only in the Grafana UI are lost when its pod restarts. To keep one, export its JSON into `grafana/dashboards` and run `make apply` again.
