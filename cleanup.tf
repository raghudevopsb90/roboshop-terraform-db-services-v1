resource "terraform_data" "kubernetes_cleanup" {
  input = {
    cluster_name  = aws_eks_cluster.main.name
    region        = var.aws_region
    vpc_id        = aws_vpc.main.id
    namespace     = "monitoring"
    app_namespace = "roboshop"
  }

  depends_on = [
    helm_release.kube_prometheus_stack,
    aws_eks_cluster.main,
    aws_eks_node_group.main,
    aws_eks_access_policy_association.admin,
    aws_internet_gateway.main,
    aws_route.public_internet,
    aws_vpc_peering_connection.default,
    aws_route.to_default_vpc,
    aws_route.from_default_vpc,
    aws_route_table_association.main,
  ]

  provisioner "local-exec" {
    when        = destroy
    interpreter = ["/bin/bash", "-c"]
    command     = "${path.module}/scripts/k8s-destroy-cleanup.sh"
    environment = {
      CLUSTER_NAME  = self.input.cluster_name
      AWS_REGION    = self.input.region
      VPC_ID        = self.input.vpc_id
      NAMESPACE     = self.input.namespace
      APP_NAMESPACE = try(self.input.app_namespace, "roboshop")
    }
  }
}
