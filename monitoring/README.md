# Monitoring

OTEL collector, Amazon Managed Prometheus and Grafana for the EKS cluster. It has its own state,
so run it by hand from the workstation server (the EKS API is private).

1. Create the cluster first with the Terraform in the repo root.
2. In this folder: `make apply env=dev`
3. Before destroying the cluster: `make destroy env=dev`. This also deletes the metrics history.

The AWS provider needs about 700 MB, so use a folder with enough space, such as one under `/var/tmp`.

The two images must already be in private ECR (see `variables.tf`), because the cluster has no internet route.

## Open Grafana

From your own machine, then browse to http://localhost:3000/d/eks-overview and sign in as `admin`:

    ssh -t -L 3000:localhost:3000 ec2-user@<server> kubectl -n observability port-forward svc/grafana 3000:80

Password, on the server:

    kubectl -n observability get secret grafana -o jsonpath='{.data.admin-password}' | base64 -d; echo
