resource "aws_memorydb_subnet_group" "main" {
  count = var.create_memorydb ? 1 : 0

  name       = "${var.vpc_name}-memorydb"
  subnet_ids = local.db_subnet_ids

  tags = merge(local.common_tags, {
    Name = "${var.vpc_name}-memorydb"
  })
}

resource "aws_security_group" "memorydb" {
  count = var.create_memorydb ? 1 : 0

  name        = "${var.vpc_name}-memorydb"
  description = "MemoryDB from app subnets only"
  vpc_id      = aws_vpc.main.id

  ingress {
    description = "MemoryDB from app subnets"
    from_port   = 6379
    to_port     = 6379
    protocol    = "tcp"
    cidr_blocks = local.app_subnet_cidrs
  }

  tags = merge(local.common_tags, {
    Name = "${var.vpc_name}-memorydb"
  })
}

resource "aws_memorydb_user" "main" {
  count = var.create_memorydb ? 1 : 0

  user_name     = var.memorydb_username
  access_string = "on ~* &* +@all"

  authentication_mode {
    type = "password"
    # Temporary: password is hardcoded until a secret store is wired in.
    passwords = ["Ywa2Rkkj2V6A701Bdy"]
  }

  tags = merge(local.common_tags, {
    Name = var.memorydb_username
  })
}

resource "aws_memorydb_acl" "main" {
  count = var.create_memorydb ? 1 : 0

  name = "${var.vpc_name}-memorydb"
  # MemoryDB requires the built-in default user on every ACL.
  user_names = ["default", aws_memorydb_user.main[0].user_name]

  tags = merge(local.common_tags, {
    Name = "${var.vpc_name}-memorydb"
  })
}

resource "aws_memorydb_cluster" "main" {
  count = var.create_memorydb ? 1 : 0

  name                   = var.memorydb_name
  engine                 = "valkey"
  engine_version         = var.memorydb_engine_version
  node_type              = var.memorydb_node_type
  num_shards             = var.memorydb_num_shards
  num_replicas_per_shard = var.memorydb_num_replicas_per_shard
  acl_name               = aws_memorydb_acl.main[0].name
  subnet_group_name      = aws_memorydb_subnet_group.main[0].name
  security_group_ids     = [aws_security_group.memorydb[0].id]
  tls_enabled            = true

  snapshot_retention_limit = 0

  tags = merge(local.common_tags, {
    Name = var.memorydb_name
  })
}
