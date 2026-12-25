output "prometheus_workspace_id" {
  description = "Amazon Managed Prometheus workspace that receives the EKS metrics."
  value       = aws_prometheus_workspace.main.id
}

output "prometheus_endpoint" {
  description = "Amazon Managed Prometheus endpoint."
  value       = aws_prometheus_workspace.main.prometheus_endpoint
}
