vpc_name = "roboshop-prod"
vpc_cidr = "10.20.0.0/24"

public_subnets = {
  public1 = { cidr = "10.20.0.0/27", az = "us-east-1a" }
  public2 = { cidr = "10.20.0.32/27", az = "us-east-1b" }
}

app_subnets = {
  app1 = { cidr = "10.20.0.64/26", az = "us-east-1a" }
  app2 = { cidr = "10.20.0.128/26", az = "us-east-1b" }
}

db_subnets = {
  db1 = { cidr = "10.20.0.192/27", az = "us-east-1a" }
  db2 = { cidr = "10.20.0.224/27", az = "us-east-1b" }
}

default_vpc_id         = "vpc-0ab12bd117c7816b1"
default_vpc_cidr       = "172.31.0.0/16"
default_route_table_id = "rtb-08b0ae6a00611f3c1"
