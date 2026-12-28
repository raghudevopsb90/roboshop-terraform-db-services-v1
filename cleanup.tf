resource "terraform_data" "kubernetes_cleanup" {
  input = {
    cluster_name = aws_eks_cluster.main.name
    region       = var.aws_region
    vpc_id       = aws_vpc.main.id
    namespace    = "monitoring"
  }

  depends_on = [
    aws_eks_cluster.main,
    aws_eks_node_group.main,
    aws_eks_access_policy_association.admin,
    aws_internet_gateway.main,
    aws_route.public_internet,
  ]

  provisioner "local-exec" {
    when        = destroy
    interpreter = ["/bin/bash", "-c"]
    command     = "${path.module}/scripts/k8s-destroy-cleanup.sh"
    environment = {
      CLUSTER_NAME = self.input.cluster_name
      AWS_REGION   = self.input.region
      VPC_ID       = self.input.vpc_id
      NAMESPACE    = self.input.namespace
    }
  }
}
