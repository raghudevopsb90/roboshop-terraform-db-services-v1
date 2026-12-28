resource "aws_vpc" "main" {
  cidr_block           = var.vpc_cidr
  enable_dns_hostnames = true

  tags = merge(local.common_tags, {
    Name = var.vpc_name
  })
}

resource "aws_subnet" "main" {
  for_each = local.subnets

  vpc_id                  = aws_vpc.main.id
  cidr_block              = each.value.cidr
  availability_zone       = each.value.az
  map_public_ip_on_launch = each.value.tier == "public"

  tags = merge(local.common_tags, {
    Name                                        = "${var.vpc_name}-${each.key}"
    tier                                        = each.value.tier
    "kubernetes.io/cluster/${var.vpc_name}-eks" = "shared"
    }, each.value.tier == "public" ? {
    "kubernetes.io/role/elb" = "1"
    } : {
    "kubernetes.io/role/internal-elb" = "1"
  })
}

resource "aws_internet_gateway" "main" {
  vpc_id = aws_vpc.main.id

  tags = merge(local.common_tags, {
    Name = "${var.vpc_name}-igw"
  })
}

resource "aws_vpc_peering_connection" "default" {
  vpc_id      = aws_vpc.main.id
  peer_vpc_id = var.default_vpc_id
  auto_accept = true

  tags = merge(local.common_tags, {
    Name = "${var.vpc_name}-default"
  })
}

resource "aws_route_table" "tier" {
  for_each = local.subnet_groups

  vpc_id = aws_vpc.main.id

  tags = merge(local.common_tags, {
    Name = "${var.vpc_name}-${each.key}"
  })
}

resource "aws_route_table_association" "main" {
  for_each = local.subnets

  subnet_id      = aws_subnet.main[each.key].id
  route_table_id = aws_route_table.tier[each.value.tier].id
}

resource "aws_route" "public_internet" {
  route_table_id         = aws_route_table.tier["public"].id
  destination_cidr_block = "0.0.0.0/0"
  gateway_id             = aws_internet_gateway.main.id
}

resource "aws_route" "to_default_vpc" {
  for_each = aws_route_table.tier

  route_table_id            = each.value.id
  destination_cidr_block    = var.default_vpc_cidr
  vpc_peering_connection_id = aws_vpc_peering_connection.default.id
}

resource "aws_route" "from_default_vpc" {
  route_table_id            = var.default_route_table_id
  destination_cidr_block    = var.vpc_cidr
  vpc_peering_connection_id = aws_vpc_peering_connection.default.id
}
