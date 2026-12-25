resource "aws_security_group" "endpoints" {
  name        = "${var.vpc_name}-endpoints"
  description = "HTTPS to VPC endpoints from this VPC"
  vpc_id      = aws_vpc.main.id

  ingress {
    description = "HTTPS from this VPC"
    from_port   = 443
    to_port     = 443
    protocol    = "tcp"
    cidr_blocks = [var.vpc_cidr]
  }

  tags = merge(local.common_tags, {
    Name = "${var.vpc_name}-endpoints"
  })
}

resource "aws_vpc_endpoint" "interface" {
  for_each = toset(["aps-workspaces", "ec2", "ecr.api", "ecr.dkr", "sts"])

  vpc_id              = aws_vpc.main.id
  service_name        = "com.amazonaws.${var.aws_region}.${each.key}"
  vpc_endpoint_type   = "Interface"
  private_dns_enabled = true
  subnet_ids          = local.app_subnet_ids
  security_group_ids  = [aws_security_group.endpoints.id]

  tags = merge(local.common_tags, {
    Name = "${var.vpc_name}-${each.key}"
  })
}

resource "aws_vpc_endpoint" "s3" {
  vpc_id            = aws_vpc.main.id
  service_name      = "com.amazonaws.${var.aws_region}.s3"
  vpc_endpoint_type = "Gateway"
  route_table_ids   = [aws_route_table.tier["app"].id]

  tags = merge(local.common_tags, {
    Name = "${var.vpc_name}-s3"
  })
}
