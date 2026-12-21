resource "aws_db_subnet_group" "main" {
  count = var.create_rds ? 1 : 0

  name       = "${var.vpc_name}-db"
  subnet_ids = local.db_subnet_ids

  tags = merge(local.common_tags, {
    Name = "${var.vpc_name}-db"
  })
}

resource "aws_security_group" "rds" {
  count = var.create_rds ? 1 : 0

  name        = "${var.vpc_name}-rds"
  description = "MySQL from app subnets only"
  vpc_id      = aws_vpc.main.id

  ingress {
    description = "MySQL from app subnets"
    from_port   = 3306
    to_port     = 3306
    protocol    = "tcp"
    cidr_blocks = local.app_subnet_cidrs
  }

  tags = merge(local.common_tags, {
    Name = "${var.vpc_name}-rds"
  })
}

resource "aws_db_instance" "main" {
  count = var.create_rds ? 1 : 0

  identifier     = var.rds_identifier
  engine         = "mysql"
  engine_version = var.rds_engine_version
  instance_class = var.rds_instance_class

  allocated_storage = var.rds_allocated_storage
  storage_type      = "gp3"

  username = var.rds_username
  # Temporary: password is hardcoded until a secret store is wired in.
  password = "RoboShop12345"

  db_subnet_group_name   = aws_db_subnet_group.main[0].name
  vpc_security_group_ids = [aws_security_group.rds[0].id]
  publicly_accessible    = false
  multi_az               = false

  skip_final_snapshot = true

  tags = merge(local.common_tags, {
    Name = var.rds_identifier
  })
}
