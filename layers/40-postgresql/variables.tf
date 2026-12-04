variable "mode" {
  description = "standalone (1 EC2 node), patroni (1 node per AZ behind the NLB) or rds."
  type        = string
}

variable "allow_private_subnets" {
  description = "Allow 5432 from every private subnet of the VPC."
  type        = bool
  default     = true
}

variable "allow_ecs_instances" {
  description = "Allow 5432 from the ECS container instances of 30-platform."
  type        = bool
  default     = true
}

# --- EC2 modes -----------------------------------------------------------------------------------

variable "node_instance_type" {
  description = "Node instance type."
  type        = string
  default     = "t4g.nano"
}

variable "node_volume_size" {
  description = "Data volume per node (GiB)."
  type        = number
  default     = 10
}

variable "disable_api_termination" {
  description = "Termination protection on the nodes."
  type        = bool
  default     = false
}

variable "snapshot_retention_days" {
  description = "Daily data volume snapshots to keep (0 = off)."
  type        = number
  default     = 7
}

variable "credentials_version" {
  description = "Bump to generate a new superuser password."
  type        = number
  default     = 1
}

# --- RDS mode ------------------------------------------------------------------------------------

variable "rds_instance_class" {
  description = "RDS instance class."
  type        = string
  default     = "db.t4g.medium"
}

variable "rds_engine_version" {
  description = "PostgreSQL version (major lets RDS manage minors)."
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
  description = "Standby in another AZ with automatic failover."
  type        = bool
  default     = false
}

variable "rds_backup_retention_days" {
  description = "Point-in-time restore window (days)."
  type        = number
  default     = 7
}

variable "rds_deletion_protection" {
  description = "Deletion protection."
  type        = bool
  default     = true
}

variable "rds_db_name" {
  description = "Initial database."
  type        = string
  default     = "app"
}

variable "rds_performance_insights" {
  description = "Performance Insights."
  type        = bool
  default     = false
}
