variable "aws_region" {
  description = "AWS region of the EKS cluster."
  type        = string
}

variable "environment" {
  description = "Deployment environment name used in tags."
  type        = string
}

variable "vpc_name" {
  description = "VPC name used by the root Terraform. The cluster is named <vpc_name>-eks."
  type        = string
}

variable "otel_collector_image" {
  description = "OpenTelemetry collector image. Must be in private ECR, because the app subnets have no internet route."
  type        = string
  default     = "633788536644.dkr.ecr.us-east-1.amazonaws.com/otel-collector-contrib:0.167.0"
}

variable "grafana_image" {
  description = "Grafana image built from grafana/Dockerfile. Must be in private ECR, because the app subnets have no internet route."
  type        = string
  default     = "633788536644.dkr.ecr.us-east-1.amazonaws.com/grafana-amp:13.4.1-3.3.6"
}

locals {
  common_tags = {
    project = "roboshop"
    env     = var.environment
  }
}
