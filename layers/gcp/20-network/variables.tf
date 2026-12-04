variable "cidr_block" {
  description = "Address block of this scope's network. Keep them disjoint across scopes and across clouds so VPN routing/peering stays possible."
  type        = string
}

variable "azs" {
  description = "Zones of gcp_region that the next layers may place zonal resources in, in order. Subnets are regional, so the network itself does not depend on them."
  type        = list(string)

  validation {
    condition     = length(var.azs) >= 1 && length(var.azs) == length(distinct(var.azs))
    error_message = "azs must have at least one zone and no duplicates."
  }

  validation {
    condition     = alltrue([for az in var.azs : startswith(az, "${var.gcp_region}-")])
    error_message = "Every zone in azs must belong to gcp_region."
  }
}

variable "nat_enabled" {
  description = "Cloud NAT for the private subnet."
  type        = bool
  default     = true
}

variable "nat_static_ip_count" {
  description = "Reserved static egress IPs for Cloud NAT (0 = allocated automatically by Google)."
  type        = number
  default     = 0
}

variable "private_google_access" {
  description = "Reach Google APIs from resources without an external IP, without going through NAT."
  type        = bool
  default     = true
}

variable "private_services_access" {
  description = "Reserve a range and peer with Google's service network (needed by Cloud SQL and Memorystore with private IPs)."
  type        = bool
  default     = true
}

variable "enable_flow_logs" {
  description = "VPC flow logs to Cloud Logging."
  type        = bool
  default     = false
}

variable "flow_log_sampling" {
  description = "Fraction of flows that are logged (1 = all)."
  type        = number
  default     = 0.5
}

variable "activate_apis" {
  description = "APIs this layer needs."
  type        = list(string)
  default = [
    "compute.googleapis.com",
    "servicenetworking.googleapis.com",
  ]
}
