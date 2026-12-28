output "vpc_id" {
  description = "ID of the created VPC."
  value       = aws_vpc.main.id
}

output "subnet_ids" {
  description = "Subnet IDs keyed by name."
  value       = { for name, subnet in aws_subnet.main : name => subnet.id }
}

output "route_table_ids" {
  description = "Route table IDs keyed by tier."
  value       = { for tier, route_table in aws_route_table.tier : tier => route_table.id }
}

output "peering_connection_id" {
  description = "Peering connection to the default VPC."
  value       = aws_vpc_peering_connection.default.id
}

output "internet_gateway_id" {
  description = "Internet gateway attached to the VPC."
  value       = aws_internet_gateway.main.id
}

output "rds_endpoint" {
  description = "RDS MySQL endpoint, when the instance is created."
  value       = try(aws_db_instance.main[0].endpoint, null)
}

output "rds_subnet_group_name" {
  description = "RDS subnet group name, when the instance is created."
  value       = try(aws_db_subnet_group.main[0].name, null)
}

output "rds_security_group_id" {
  description = "RDS security group ID, when the instance is created."
  value       = try(aws_security_group.rds[0].id, null)
}

output "docdb_endpoint" {
  description = "DocumentDB cluster endpoint, when the cluster is created."
  value       = try(aws_docdb_cluster.main[0].endpoint, null)
}

output "docdb_reader_endpoint" {
  description = "DocumentDB reader endpoint, when the cluster is created."
  value       = try(aws_docdb_cluster.main[0].reader_endpoint, null)
}

output "docdb_subnet_group_name" {
  description = "DocumentDB subnet group name, when the cluster is created."
  value       = try(aws_docdb_subnet_group.main[0].name, null)
}

output "docdb_security_group_id" {
  description = "DocumentDB security group ID, when the cluster is created."
  value       = try(aws_security_group.docdb[0].id, null)
}

output "memorydb_cluster_endpoint" {
  description = "MemoryDB cluster endpoint, when the cluster is created."
  value       = try(aws_memorydb_cluster.main[0].cluster_endpoint[0].address, null)
}

output "memorydb_subnet_group_name" {
  description = "MemoryDB subnet group name, when the cluster is created."
  value       = try(aws_memorydb_subnet_group.main[0].name, null)
}

output "memorydb_security_group_id" {
  description = "MemoryDB security group ID, when the cluster is created."
  value       = try(aws_security_group.memorydb[0].id, null)
}

output "mq_broker_endpoint" {
  description = "Amazon MQ RabbitMQ AMQP endpoint, when the broker is created."
  value       = try(aws_mq_broker.main[0].instances[0].endpoints[0], null)
}

output "mq_broker_console_url" {
  description = "Amazon MQ RabbitMQ management URL, when the broker is created."
  value       = try(aws_mq_broker.main[0].instances[0].console_url, null)
}

output "mq_security_group_id" {
  description = "Amazon MQ security group ID, when the broker is created."
  value       = try(aws_security_group.mq[0].id, null)
}

output "prometheus_load_balancer" {
  description = "Internet-facing load balancer hostname for Prometheus."
  value       = try(data.kubernetes_service.prometheus.status[0].load_balancer[0].ingress[0].hostname, null)
}

output "grafana_load_balancer" {
  description = "Internet-facing load balancer hostname for Grafana."
  value       = try(data.kubernetes_service.grafana.status[0].load_balancer[0].ingress[0].hostname, null)
}

# output "eks_cluster_name" {
#   description = "EKS cluster name."
#   value       = aws_eks_cluster.main.name
# }

# output "eks_cluster_endpoint" {
#   description = "Private EKS API endpoint."
#   value       = aws_eks_cluster.main.endpoint
# }

# output "eks_node_group_name" {
#   description = "Spot managed node group."
#   value       = aws_eks_node_group.main.node_group_name
# }

# output "eks_cluster_security_group_id" {
#   description = "Security group that allows the default VPC CIDR to reach the EKS API."
#   value       = aws_security_group.cluster.id
# }
