resource "aws_prometheus_workspace" "main" {
  alias = "${var.vpc_name}-eks"
  tags  = local.common_tags
}

resource "aws_iam_openid_connect_provider" "eks" {
  url            = data.aws_eks_cluster.main.identity[0].oidc[0].issuer
  client_id_list = ["sts.amazonaws.com"]
  tags           = local.common_tags
}

resource "aws_iam_role" "otel_collector" {
  name = "${var.vpc_name}-eks-otel-collector"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Federated = aws_iam_openid_connect_provider.eks.arn }
      Action    = "sts:AssumeRoleWithWebIdentity"
      Condition = {
        StringEquals = {
          "${local.oidc_issuer}:aud" = "sts.amazonaws.com"
          "${local.oidc_issuer}:sub" = "system:serviceaccount:${local.otel_namespace}:${local.otel_name}"
        }
      }
    }]
  })

  tags = local.common_tags
}

resource "aws_iam_role_policy" "otel_collector" {
  name = "amp-remote-write"
  role = aws_iam_role.otel_collector.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect   = "Allow"
      Action   = "aps:RemoteWrite"
      Resource = aws_prometheus_workspace.main.arn
    }]
  })
}
