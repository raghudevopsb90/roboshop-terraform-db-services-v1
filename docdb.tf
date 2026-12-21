resource "aws_docdb_subnet_group" "main" {
  count = var.create_docdb ? 1 : 0

  name       = "${var.vpc_name}-docdb"
  subnet_ids = local.db_subnet_ids

  tags = merge(local.common_tags, {
    Name = "${var.vpc_name}-docdb"
  })
}

resource "aws_security_group" "docdb" {
  count = var.create_docdb ? 1 : 0

  name        = "${var.vpc_name}-docdb"
  description = "DocumentDB from app subnets only"
  vpc_id      = aws_vpc.main.id

  ingress {
    description = "DocumentDB from app subnets"
    from_port   = 27017
    to_port     = 27017
    protocol    = "tcp"
    cidr_blocks = local.app_subnet_cidrs
  }

  tags = merge(local.common_tags, {
    Name = "${var.vpc_name}-docdb"
  })
}

resource "aws_docdb_cluster" "main" {
  count = var.create_docdb ? 1 : 0

  cluster_identifier = var.docdb_cluster_identifier
  engine             = "docdb"
  engine_version     = var.docdb_engine_version
  storage_type       = "standard"

  master_username = var.docdb_username
  # Temporary: password is hardcoded until a secret store is wired in.
  master_password = "RoboShop12345"

  db_subnet_group_name   = aws_docdb_subnet_group.main[0].name
  vpc_security_group_ids = [aws_security_group.docdb[0].id]
  deletion_protection    = false
  skip_final_snapshot    = true

  tags = merge(local.common_tags, {
    Name = var.docdb_cluster_identifier
  })
}

resource "aws_docdb_cluster_instance" "main" {
  count = var.create_docdb ? var.docdb_instance_count : 0

  identifier         = "${var.docdb_cluster_identifier}-${count.index + 1}"
  cluster_identifier = aws_docdb_cluster.main[0].id
  instance_class     = var.docdb_instance_class

  tags = merge(local.common_tags, {
    Name = "${var.docdb_cluster_identifier}-${count.index + 1}"
  })
}
