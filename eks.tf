# resource "aws_iam_role" "cluster" {
#   name = "${var.vpc_name}-eks"
#
#   assume_role_policy = jsonencode({
#     Version = "2012-10-17"
#     Statement = [{
#       Effect    = "Allow"
#       Principal = { Service = "eks.amazonaws.com" }
#       Action    = "sts:AssumeRole"
#     }]
#   })
#
#   tags = local.common_tags
# }
#
# resource "aws_iam_role_policy_attachment" "cluster" {
#   role       = aws_iam_role.cluster.name
#   policy_arn = "arn:aws:iam::aws:policy/AmazonEKSClusterPolicy"
# }
#
# resource "aws_security_group" "cluster" {
#   name        = "${var.vpc_name}-eks"
#   description = "EKS API access from the default VPC"
#   vpc_id      = aws_vpc.main.id
#
#   ingress {
#     description = "Kubernetes API from the default VPC"
#     from_port   = 443
#     to_port     = 443
#     protocol    = "tcp"
#     cidr_blocks = [var.default_vpc_cidr]
#   }
#
#   egress {
#     from_port   = 0
#     to_port     = 0
#     protocol    = "-1"
#     cidr_blocks = ["0.0.0.0/0"]
#   }
#
#   tags = merge(local.common_tags, {
#     Name = "${var.vpc_name}-eks"
#   })
# }
#
# data "aws_iam_role" "console" {
#   name = var.eks_console_role_name
# }
#
# resource "aws_eks_cluster" "main" {
#   name     = "${var.vpc_name}-eks"
#   version  = var.eks_version
#   role_arn = aws_iam_role.cluster.arn
#
#   access_config {
#     authentication_mode = "API_AND_CONFIG_MAP"
#   }
#
#   vpc_config {
#     subnet_ids              = local.app_subnet_ids
#     endpoint_private_access = true
#     endpoint_public_access  = false
#     security_group_ids      = [aws_security_group.cluster.id]
#   }
#
#   tags = local.common_tags
#
#   depends_on = [aws_iam_role_policy_attachment.cluster]
# }
#
# resource "aws_eks_access_entry" "console" {
#   cluster_name  = aws_eks_cluster.main.name
#   principal_arn = data.aws_iam_role.console.arn
#   type          = "STANDARD"
# }
#
# resource "aws_iam_role" "node" {
#   name = "${var.vpc_name}-eks-node"
#
#   assume_role_policy = jsonencode({
#     Version = "2012-10-17"
#     Statement = [{
#       Effect    = "Allow"
#       Principal = { Service = "ec2.amazonaws.com" }
#       Action    = "sts:AssumeRole"
#     }]
#   })
#
#   tags = local.common_tags
# }
#
# resource "aws_iam_role_policy_attachment" "node" {
#   for_each = toset([
#     "arn:aws:iam::aws:policy/AmazonEKSWorkerNodePolicy",
#     "arn:aws:iam::aws:policy/AmazonEKS_CNI_Policy",
#     "arn:aws:iam::aws:policy/AmazonEC2ContainerRegistryReadOnly",
#   ])
#
#   role       = aws_iam_role.node.name
#   policy_arn = each.value
# }
#
# resource "aws_eks_node_group" "main" {
#   cluster_name    = aws_eks_cluster.main.name
#   node_group_name = "${var.vpc_name}-spot1"
#   node_role_arn   = aws_iam_role.node.arn
#   subnet_ids      = local.app_subnet_ids
#
#   capacity_type  = "SPOT"
#   instance_types = ["t3.medium", "t3.large", "t3.xlarge"]
#
#   scaling_config {
#     min_size     = 1
#     max_size     = 10
#     desired_size = 1
#   }
#
#   tags = local.common_tags
#
#   lifecycle {
#     ignore_changes = [scaling_config[0].desired_size]
#   }
#
#   depends_on = [
#     aws_iam_role_policy_attachment.node,
#     aws_vpc_endpoint.interface,
#     aws_vpc_endpoint.s3,
#   ]
# }
#
# resource "aws_eks_access_policy_association" "console" {
#   cluster_name  = aws_eks_cluster.main.name
#   principal_arn = aws_eks_access_entry.console.principal_arn
#   policy_arn    = "arn:aws:eks::aws:cluster-access-policy/AmazonEKSAdminViewPolicy"
#
#   access_scope {
#     type = "cluster"
#   }
# }
#
# resource "aws_eks_access_entry" "admin" {
#   cluster_name  = aws_eks_cluster.main.name
#   principal_arn = var.eks_admin_role_arn
#   type          = "STANDARD"
# }
#
# resource "aws_eks_access_policy_association" "admin" {
#   cluster_name  = aws_eks_cluster.main.name
#   principal_arn = aws_eks_access_entry.admin.principal_arn
#   policy_arn    = "arn:aws:eks::aws:cluster-access-policy/AmazonEKSClusterAdminPolicy"
#
#   access_scope {
#     type = "cluster"
#   }
# }
