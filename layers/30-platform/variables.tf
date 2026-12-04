# --- Domain (optional) ---------------------------------------------------------------------------

variable "domain_name" {
  description = "Base domain of this scope, e.g. staging.example.com. Issues *.<domain> + <domain> and enables HTTPS. null = HTTP-only ALB."
  type        = string
  default     = null
}

variable "hosted_zone_name" {
  description = "Public Route 53 zone that validates the certificate (e.g. example.com). Required with domain_name."
  type        = string
  default     = null

  validation {
    condition     = var.domain_name == null || var.hosted_zone_name != null
    error_message = "hosted_zone_name is required when domain_name is set."
  }
}

# --- Load balancers ----------------------------------------------------------------------------

variable "alb_ingress_cidrs" {
  description = "CIDRs allowed to reach the ALB."
  type        = list(string)
  default     = ["0.0.0.0/0"]
}

variable "alb_idle_timeout" {
  description = "ALB idle timeout (seconds)."
  type        = number
  default     = 60
}

variable "alb_deletion_protection" {
  description = "Protect the ALB from deletion."
  type        = bool
  default     = false
}

variable "nlb_enabled" {
  description = "Create the NLB."
  type        = bool
  default     = false
}

variable "nlb_internal" {
  description = "Internal NLB (private subnets) or internet-facing."
  type        = bool
  default     = true
}

variable "nlb_ingress" {
  description = "Ports the NLB accepts. from_private_subnets adds the private subnet CIDRs of this scope's VPC."
  type = list(object({
    port                 = number
    protocol             = string
    cidr_blocks          = optional(list(string), [])
    from_private_subnets = optional(bool, false)
    description          = optional(string, "")
  }))
  default = []
}

# --- ECS cluster -------------------------------------------------------------------------------

variable "namespace_name" {
  description = "Cloud Map namespace. null = <scope>.<project>.internal."
  type        = string
  default     = null
}

variable "container_insights" {
  description = "Container Insights: enhanced, enabled or disabled."
  type        = string
  default     = "enabled"
}

variable "instance_type" {
  description = "Container instance type."
  type        = string
  default     = "t3.large"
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
}

variable "target_capacity" {
  description = "Managed scaling target utilization (%)."
  type        = number
  default     = 75
}

variable "protect_from_scale_in" {
  description = "Managed termination protection."
  type        = bool
  default     = false
}

variable "detailed_monitoring" {
  description = "1-minute EC2 metrics."
  type        = bool
  default     = false
}

variable "instance_az_count" {
  description = "Spread container instances over the first N private subnets. null = all of them."
  type        = number
  default     = null
}

# --- WAF ---------------------------------------------------------------------------------------

variable "waf_enabled" {
  description = "Attach a WAF web ACL to the ALB."
  type        = bool
  default     = false
}

variable "waf_rate_limit" {
  description = "WAF requests per 5 minutes per IP."
  type        = number
  default     = 2000
}

variable "waf_count_only" {
  description = "Managed WAF rules in COUNT mode (tuning)."
  type        = bool
  default     = false
}
