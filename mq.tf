resource "aws_security_group" "mq" {
  count = var.create_mq ? 1 : 0

  name        = "${var.vpc_name}-mq"
  description = "RabbitMQ from app subnets only"
  vpc_id      = aws_vpc.main.id

  ingress {
    description = "AMQP TLS from app subnets"
    from_port   = 5671
    to_port     = 5671
    protocol    = "tcp"
    cidr_blocks = local.app_subnet_cidrs
  }

  ingress {
    description = "RabbitMQ management from app subnets"
    from_port   = 443
    to_port     = 443
    protocol    = "tcp"
    cidr_blocks = local.app_subnet_cidrs
  }

  tags = merge(local.common_tags, {
    Name = "${var.vpc_name}-mq"
  })
}

resource "aws_mq_broker" "main" {
  count = var.create_mq ? 1 : 0

  broker_name        = var.mq_broker_name
  engine_type        = "RabbitMQ"
  engine_version     = var.mq_engine_version
  host_instance_type = var.mq_instance_type
  deployment_mode    = "SINGLE_INSTANCE"
  # RabbitMQ 3.13 requires automatic minor version upgrades.
  auto_minor_version_upgrade = true

  # Single-instance RabbitMQ accepts one subnet. db1 is the first DB subnet.
  subnet_ids          = [aws_subnet.main["db1"].id]
  security_groups     = [aws_security_group.mq[0].id]
  publicly_accessible = false

  user {
    username = var.mq_username
    # Temporary: password is hardcoded until a secret store is wired in.
    password = "RoboShop12345"
  }

  tags = merge(local.common_tags, {
    Name = var.mq_broker_name
  })
}
