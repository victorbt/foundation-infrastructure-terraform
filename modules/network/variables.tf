variable "name" {
  description = "Name prefix for every resource (e.g. foundation-development)."
  type        = string
}

variable "cidr_block" {
  description = "VPC CIDR, e.g. 10.3.0.0/16."
  type        = string

  validation {
    condition     = can(cidrhost(var.cidr_block, 0))
    error_message = "cidr_block must be a valid IPv4 CIDR."
  }
}

variable "azs" {
  description = "Availability zones, in order. Pinned explicitly (like cdk.context.json) so plans are deterministic."
  type        = list(string)

  validation {
    condition     = length(var.azs) >= 1 && length(var.azs) == length(distinct(var.azs))
    error_message = "azs must have at least one zone and no duplicates."
  }
}

variable "subnet_newbits" {
  description = "Bits added to the VPC prefix for each subnet (8 turns a /16 into /24 subnets)."
  type        = number
  default     = 8
}

variable "nat_count" {
  description = "NAT instances, one per AZ starting from the first. 0 = no egress from private subnets; 1 = shared NAT; len(azs) = one per AZ."
  type        = number
  default     = 1

  validation {
    condition     = var.nat_count >= 0 && var.nat_count <= length(var.azs)
    error_message = "nat_count must be between 0 and the number of AZs."
  }
}

variable "nat_instance_type" {
  description = "NAT instance type. Graviton (t4g) by default; change nat_ami_ssm_parameter if you switch to x86."
  type        = string
  default     = "t4g.nano"
}

variable "nat_ami_ssm_parameter" {
  description = "Public SSM parameter that resolves the NAT AMI (Amazon Linux 2023)."
  type        = string
  default     = "/aws/service/ami-amazon-linux-latest/al2023-ami-kernel-default-arm64"
}

variable "nat_use_eip" {
  description = "Attach an Elastic IP to each NAT so the egress IP survives instance replacement (needed for IP allowlists)."
  type        = bool
  default     = false
}

variable "gateway_endpoints" {
  description = "Gateway VPC endpoints attached to every route table."
  type        = list(string)
  default     = ["s3", "dynamodb"]

  validation {
    condition     = alltrue([for e in var.gateway_endpoints : contains(["s3", "dynamodb"], e)])
    error_message = "Only s3 and dynamodb have gateway endpoints."
  }
}

variable "enable_flow_logs" {
  description = "Send VPC flow logs (all traffic) to CloudWatch Logs."
  type        = bool
  default     = false
}

variable "flow_log_retention_days" {
  description = "Retention of the flow log group."
  type        = number
  default     = 30
}

variable "tags" {
  description = "Extra tags (provider default_tags are merged automatically)."
  type        = map(string)
  default     = {}
}
