provider "aws" {
  region = var.aws_region
}

# The cluster is created by the Terraform in the repo root.
data "aws_eks_cluster" "main" {
  name = "${var.vpc_name}-eks"
}

# The EKS API is private, so run this where it is reachable (the workstation server).
provider "kubernetes" {
  host                   = data.aws_eks_cluster.main.endpoint
  cluster_ca_certificate = base64decode(data.aws_eks_cluster.main.certificate_authority[0].data)

  exec {
    api_version = "client.authentication.k8s.io/v1beta1"
    command     = "aws"
    args        = ["eks", "get-token", "--cluster-name", data.aws_eks_cluster.main.name, "--region", var.aws_region]
  }
}
