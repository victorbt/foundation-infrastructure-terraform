variable "name" {
  description = "Name prefix (e.g. foundation-staging); resources are named <name>-postgresql..."
  type        = string
}

variable "mode" {
  description = "standalone = 1 EC2 node; patroni = 1 EC2 node per AZ behind the NLB (5432 write, 5433 read); rds = Amazon RDS."
  type        = string

  validation {
    condition     = contains(["standalone", "patroni", "rds"], var.mode)
    error_message = "mode must be standalone, patroni or rds."
  }
}

variable "vpc_id" {
  description = "VPC ID."
  type        = string
}

variable "allowed_cidr_blocks" {
  description = "CIDRs allowed to connect on 5432."
  type        = list(string)
  default     = []
}

variable "allowed_security_group_ids" {
  description = "Security groups allowed to connect on 5432, keyed by a static name (e.g. ecs)."
  type        = map(string)
  default     = {}
}

# --- EC2 modes -----------------------------------------------------------------------------------

variable "private_subnets" {
  description = "Private subnets in AZ order. standalone uses the first; patroni one node per subnet."
  type = list(object({
    id                = string
    availability_zone = string
  }))
  default = []

  validation {
    condition     = var.mode != "patroni" || length(var.private_subnets) >= 3
    error_message = "patroni needs at least 3 subnets in different AZs (etcd quorum)."
  }

  validation {
    condition     = var.mode != "standalone" || length(var.private_subnets) >= 1
    error_message = "standalone needs at least one private subnet."
  }
}

variable "namespace_id" {
  description = "Cloud Map namespace where nodes register (EC2 modes)."
  type        = string
  default     = null
}

variable "namespace_name" {
  description = "Cloud Map namespace name (EC2 modes)."
  type        = string
  default     = null
}

variable "node_instance_type" {
  description = "Node instance type (EC2 modes)."
  type        = string
  default     = "t4g.nano"
}

variable "node_volume_size" {
  description = "Data volume per node in GiB (EC2 modes)."
  type        = number
  default     = 10
}

variable "node_ami_ssm_parameter" {
  description = "AMI parameter of the nodes (arm64 Amazon Linux 2023 by default)."
  type        = string
  default     = "/aws/service/ami-amazon-linux-latest/al2023-ami-kernel-default-arm64"
}

variable "disable_api_termination" {
  description = "Termination protection on the nodes."
  type        = bool
  default     = false
}

variable "snapshot_retention_days" {
  description = "Daily EBS snapshots of the data volumes to keep (EC2 modes). 0 = no snapshots."
  type        = number
  default     = 7
}

variable "master_username" {
  description = "Superuser name."
  type        = string
  default     = "postgres"
}

variable "credentials_version" {
  description = "EC2 modes: bump to generate and store a new superuser password (then apply it in the engine)."
  type        = number
  default     = 1
}

variable "nlb_enabled" {
  description = "patroni: publish write (5432) and read (5433) listeners on the shared NLB. Required for patroni."
  type        = bool
  default     = false

  validation {
    condition     = var.mode != "patroni" || var.nlb_enabled
    error_message = "patroni needs the NLB: clients connect to one write endpoint that follows the primary."
  }
}

variable "nlb_arn" {
  description = "Shared NLB ARN (patroni)."
  type        = string
  default     = null

  validation {
    condition     = !var.nlb_enabled || var.nlb_arn != null
    error_message = "nlb_arn is required when nlb_enabled = true."
  }
}

variable "nlb_dns_name" {
  description = "Shared NLB DNS name (patroni endpoint)."
  type        = string
  default     = null

  validation {
    condition     = !var.nlb_enabled || var.nlb_dns_name != null
    error_message = "nlb_dns_name is required when nlb_enabled = true."
  }
}

variable "nlb_security_group_id" {
  description = "Shared NLB security group (patroni)."
  type        = string
  default     = null

  validation {
    condition     = !var.nlb_enabled || var.nlb_security_group_id != null
    error_message = "nlb_security_group_id is required when nlb_enabled = true."
  }
}

# --- RDS mode ------------------------------------------------------------------------------------

variable "isolated_subnet_ids" {
  description = "Isolated subnets (no internet route) for the RDS subnet group."
  type        = list(string)
  default     = []

  validation {
    condition     = var.mode != "rds" || length(var.isolated_subnet_ids) >= 2
    error_message = "rds needs at least 2 isolated subnets in different AZs."
  }
}

variable "rds_instance_class" {
  description = "RDS instance class."
  type        = string
  default     = "db.t4g.medium"
}

variable "rds_engine_version" {
  description = "PostgreSQL version. A major (\"17\") lets RDS pick and auto-upgrade the minor without drift."
  type        = string
  default     = "17"
}

variable "rds_allocated_storage" {
  description = "Initial storage (GiB)."
  type        = number
  default     = 20
}

variable "rds_max_allocated_storage" {
  description = "Storage autoscaling ceiling (GiB)."
  type        = number
  default     = 100
}

variable "rds_multi_az" {
  description = "Synchronous standby in another AZ (automatic failover, about double the cost)."
  type        = bool
  default     = false
}

variable "rds_backup_retention_days" {
  description = "Automated backup retention (point-in-time restore window)."
  type        = number
  default     = 7
}

variable "rds_deletion_protection" {
  description = "Block deleting the instance through the API."
  type        = bool
  default     = true
}

variable "rds_db_name" {
  description = "Initial database."
  type        = string
  default     = "app"
}

variable "rds_parameters" {
  description = "Extra parameter group values (merged over rds.force_ssl=1 and slow query logging)."
  type        = map(string)
  default     = {}
}

variable "rds_performance_insights" {
  description = "Enable Performance Insights."
  type        = bool
  default     = false
}

variable "rds_backup_window" {
  description = "Daily backup window (UTC)."
  type        = string
  default     = "07:00-08:00"
}

variable "rds_maintenance_window" {
  description = "Weekly maintenance window (UTC)."
  type        = string
  default     = "sun:08:30-sun:09:30"
}

variable "tags" {
  description = "Extra tags (provider default_tags are merged automatically)."
  type        = map(string)
  default     = {}
}
