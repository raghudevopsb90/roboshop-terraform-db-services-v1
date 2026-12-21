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
