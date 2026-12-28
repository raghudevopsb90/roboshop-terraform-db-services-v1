variable "aws_region" {
  description = "AWS region for the VPC and the same-region peering connection."
  type        = string
}

variable "environment" {
  description = "Deployment environment name used in tags."
  type        = string
}

variable "vpc_name" {
  description = "Name tag of the VPC."
  type        = string
}

variable "vpc_cidr" {
  description = "CIDR block of the VPC. The subnet CIDRs below must fit inside it."
  type        = string
}

variable "public_subnets" {
  description = "Public subnets. Each entry sets the CIDR and availability zone."
  type = map(object({
    cidr = string
    az   = string
  }))
}

variable "app_subnets" {
  description = "App subnets. Each entry sets the CIDR and availability zone."
  type = map(object({
    cidr = string
    az   = string
  }))
}

variable "db_subnets" {
  description = "Database subnets. Each entry sets the CIDR and availability zone."
  type = map(object({
    cidr = string
    az   = string
  }))
}

variable "default_vpc_id" {
  description = "Existing default VPC to peer with. Same account and same region."
  type        = string
}

variable "default_vpc_cidr" {
  description = "CIDR of the default VPC. Added as a route in each new route table."
  type        = string
}

variable "default_route_table_id" {
  description = "Main route table of the default VPC. Receives a route back to this VPC."
  type        = string
}

variable "eks_version" {
  description = "Kubernetes version of the EKS cluster."
  type        = string
}

variable "eks_console_role_name" {
  description = "IAM Identity Center role name that can view this cluster in the AWS console. The session name after the slash is not used."
  type        = string
}

variable "eks_admin_role_arn" {
  description = "IAM role ARN that receives AmazonEKSClusterAdminPolicy on this cluster."
  type        = string
}

variable "create_rds" {
  description = "Create the MySQL RDS instance, subnet group, and security group."
  type        = bool
  default     = false
}

variable "rds_identifier" {
  description = "RDS DB instance identifier."
  type        = string
  default     = "rb-def"
}

variable "rds_engine_version" {
  description = "MySQL engine version."
  type        = string
  default     = "8.4.13"
}

variable "rds_instance_class" {
  description = "RDS instance class."
  type        = string
  default     = "db.t3.micro"
}

variable "rds_allocated_storage" {
  description = "Allocated storage in GiB."
  type        = number
  default     = 20
}

variable "rds_username" {
  description = "Master username for the RDS instance."
  type        = string
  default     = "admin"
}

variable "create_docdb" {
  description = "Create the DocumentDB cluster, instance, subnet group, and security group."
  type        = bool
  default     = false
}

variable "docdb_cluster_identifier" {
  description = "DocumentDB cluster identifier."
  type        = string
  default     = "rb-docdb"
}

variable "docdb_engine_version" {
  description = "DocumentDB engine version."
  type        = string
  default     = "8.0.3"
}

variable "docdb_instance_class" {
  description = "DocumentDB instance class."
  type        = string
  default     = "db.t3.medium"
}

variable "docdb_instance_count" {
  description = "Number of DocumentDB instances in the cluster."
  type        = number
  default     = 1
}

variable "docdb_username" {
  description = "Master username for the DocumentDB cluster."
  type        = string
  default     = "roboshop"
}

variable "create_memorydb" {
  description = "Create the MemoryDB cluster, subnet group, security group, user, and ACL."
  type        = bool
  default     = false
}

variable "memorydb_name" {
  description = "MemoryDB cluster name."
  type        = string
  default     = "roboshop-dev"
}

variable "memorydb_engine_version" {
  description = "MemoryDB engine version."
  type        = string
  default     = "7.3"
}

variable "memorydb_node_type" {
  description = "MemoryDB node type."
  type        = string
  default     = "db.t4g.small"
}

variable "memorydb_num_shards" {
  description = "Number of MemoryDB shards."
  type        = number
  default     = 1
}

variable "memorydb_num_replicas_per_shard" {
  description = "Number of MemoryDB replicas per shard."
  type        = number
  default     = 0
}

variable "memorydb_username" {
  description = "MemoryDB user name."
  type        = string
  default     = "roboshop"
}

variable "create_mq" {
  description = "Create the Amazon MQ RabbitMQ broker and security group."
  type        = bool
  default     = false
}

variable "mq_broker_name" {
  description = "Amazon MQ broker name."
  type        = string
  default     = "roboshop-dev"
}

variable "mq_engine_version" {
  description = "RabbitMQ engine version."
  type        = string
  default     = "3.13"
}

variable "mq_instance_type" {
  description = "Amazon MQ broker instance type."
  type        = string
  default     = "mq.m7g.medium"
}

variable "mq_username" {
  description = "Amazon MQ broker username."
  type        = string
  default     = "roboshop"
}

variable "monitoring_images" {
  description = "Full ECR image names passed into the kube-prometheus-stack chart. Each value is registry/repository:tag."
  type = object({
    prometheus                 = string
    prometheus_operator        = string
    prometheus_config_reloader = string
    alertmanager               = string
    grafana                    = string
    grafana_sidecar            = string
    grafana_init_chown         = string
    kube_state_metrics         = string
    node_exporter              = string
    admission_webhook          = string
    kube_webhook_certgen       = string
  })

  validation {
    condition = alltrue([
      for image in values(var.monitoring_images) :
      can(regex("^[^/:]+/.+:[^/:]+$", image))
    ])
    error_message = "Each monitoring image must be a full ECR name in the form registry/repository:tag."
  }

  validation {
    condition = alltrue([
      can(regex("[0-9]+\\.[0-9]+\\.[0-9]+", var.monitoring_images.prometheus)),
      can(regex("[0-9]+\\.[0-9]+\\.[0-9]+", var.monitoring_images.alertmanager)),
      can(regex("[0-9]+\\.[0-9]+\\.[0-9]+", var.monitoring_images.node_exporter)),
    ])
    error_message = "The prometheus, alertmanager, and node_exporter image tags must contain a semantic version such as 3.17.0."
  }
}
