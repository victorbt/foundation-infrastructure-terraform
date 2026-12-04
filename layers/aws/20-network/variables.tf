variable "cidr_block" {
  description = "VPC CIDR for this scope. Keep them disjoint across scopes so VPN routing/peering stays possible."
  type        = string
}

variable "azs" {
  description = "Availability zones, in order."
  type        = list(string)
}

variable "nat_count" {
  description = "NAT instances (1 = shared, len(azs) = one per AZ)."
  type        = number
  default     = 1
}

variable "nat_instance_type" {
  description = "NAT instance type."
  type        = string
  default     = "t4g.nano"
}

variable "nat_use_eip" {
  description = "Stable Elastic IP per NAT."
  type        = bool
  default     = false
}

variable "gateway_endpoints" {
  description = "Gateway endpoints (s3, dynamodb)."
  type        = list(string)
  default     = ["s3", "dynamodb"]
}

variable "enable_flow_logs" {
  description = "VPC flow logs to CloudWatch Logs."
  type        = bool
  default     = false
}

variable "flow_log_retention_days" {
  description = "Flow log retention."
  type        = number
  default     = 30
}
