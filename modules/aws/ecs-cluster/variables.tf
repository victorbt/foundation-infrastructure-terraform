variable "name" {
  description = "Cluster name (e.g. foundation-staging)."
  type        = string
}

variable "vpc_id" {
  description = "VPC ID."
  type        = string
}

variable "instance_subnet_ids" {
  description = "Private subnets where container instances run."
  type        = list(string)
}

variable "namespace_name" {
  description = "Private DNS namespace for Cloud Map / Service Connect (e.g. staging.foundation.internal)."
  type        = string
}

variable "container_insights" {
  description = "Container Insights: enhanced, enabled or disabled."
  type        = string
  default     = "enabled"

  validation {
    condition     = contains(["enhanced", "enabled", "disabled"], var.container_insights)
    error_message = "container_insights must be enhanced, enabled or disabled."
  }
}

variable "instance_type" {
  description = "Container instance type."
  type        = string
  default     = "t3.large"
}

variable "ami_ssm_parameter" {
  description = "Public SSM parameter with the ECS-optimized AMI (Amazon Linux 2023). Use the arm64 one for Graviton types."
  type        = string
  default     = "/aws/service/ecs/optimized-ami/amazon-linux-2023/recommended/image_id"
}

variable "min_size" {
  description = "Minimum container instances."
  type        = number
  default     = 1
}

variable "max_size" {
  description = "Maximum container instances."
  type        = number
  default     = 1

  validation {
    condition     = var.max_size >= var.min_size
    error_message = "max_size must be >= min_size."
  }
}

variable "target_capacity" {
  description = "Managed scaling target utilization (%). 100 = no headroom, 75 = keep spare room for deployments."
  type        = number
  default     = 75

  validation {
    condition     = var.target_capacity >= 1 && var.target_capacity <= 100
    error_message = "target_capacity must be 1-100."
  }
}

variable "protect_from_scale_in" {
  description = "Managed termination protection: ECS never scales in an instance that still runs tasks."
  type        = bool
  default     = false
}

variable "detailed_monitoring" {
  description = "1-minute EC2 metrics (extra cost)."
  type        = bool
  default     = false
}

variable "root_volume_size" {
  description = "Root volume size (GiB) of container instances; images and container logs live here."
  type        = number
  default     = 30
}

variable "ingress_security_group_ids" {
  description = "Security groups (load balancers) allowed to reach the bridge-mode dynamic port range, keyed by a static name (e.g. alb, nlb) so for_each works before the IDs exist."
  type        = map(string)
  default     = {}
}

variable "tags" {
  description = "Extra tags (provider default_tags are merged automatically)."
  type        = map(string)
  default     = {}
}
