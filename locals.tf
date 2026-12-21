locals {
  common_tags = {
    project = "roboshop"
    env     = var.environment
  }

  subnet_groups = {
    public = var.public_subnets
    app    = var.app_subnets
    db     = var.db_subnets
  }

  app_subnet_ids = [
    for name, subnet in local.subnets : aws_subnet.main[name].id
    if subnet.tier == "app"
  ]

  app_subnet_cidrs = [
    for name, subnet in local.subnets : subnet.cidr
    if subnet.tier == "app"
  ]

  db_subnet_ids = [
    for name, subnet in local.subnets : aws_subnet.main[name].id
    if subnet.tier == "db"
  ]

  subnets = merge([
    for tier, group in local.subnet_groups : {
      for name, subnet in group : name => {
        tier = tier
        cidr = subnet.cidr
        az   = subnet.az
      }
    }
  ]...)
}
