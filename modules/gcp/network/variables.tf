variable "name" {
  description = "Name prefix for every resource (e.g. foundation-development)."
  type        = string
}

variable "region" {
  description = "Region of the subnets, the router and the NAT."
  type        = string
}

variable "cidr_block" {
  description = "Address block of this network, e.g. 10.13.0.0/16. A GCP VPC has no CIDR of its own: this is the block the subnets and the private services range are carved from."
  type        = string

  validation {
    condition     = can(cidrhost(var.cidr_block, 0))
    error_message = "cidr_block must be a valid IPv4 CIDR."
  }
}

variable "subnet_newbits" {
  description = "Bits added to the block prefix for each range (4 turns a /16 into /20 ranges). Subnets are regional, so there is one per tier, not one per zone."
  type        = number
  default     = 4
}

variable "private_google_access" {
  description = "Let resources without an external IP reach Google APIs (Cloud Storage, Artifact Registry...) without going through NAT. The counterpart of gateway endpoints on AWS."
  type        = bool
  default     = true
}

variable "nat_enabled" {
  description = "Cloud NAT for the private subnet. false = no egress from private resources."
  type        = bool
  default     = true
}

variable "nat_static_ip_count" {
  description = "Reserved static IPs for Cloud NAT so the egress IPs never change (needed for IP allowlists). 0 = Google allocates them automatically."
  type        = number
  default     = 0

  validation {
    condition     = var.nat_static_ip_count >= 0 && var.nat_static_ip_count == floor(var.nat_static_ip_count)
    error_message = "nat_static_ip_count must be a non-negative integer."
  }
}

variable "nat_log_filter" {
  description = "Which Cloud NAT events are logged."
  type        = string
  default     = "ERRORS_ONLY"

  validation {
    condition     = contains(["ERRORS_ONLY", "TRANSLATIONS_ONLY", "ALL"], var.nat_log_filter)
    error_message = "nat_log_filter must be ERRORS_ONLY, TRANSLATIONS_ONLY or ALL."
  }
}

variable "enable_flow_logs" {
  description = "Send VPC flow logs of every subnet to Cloud Logging."
  type        = bool
  default     = false
}

variable "flow_log_sampling" {
  description = "Fraction of flows that are logged (1 = all)."
  type        = number
  default     = 0.5

  validation {
    condition     = var.flow_log_sampling > 0 && var.flow_log_sampling <= 1
    error_message = "flow_log_sampling must be greater than 0 and at most 1."
  }
}

variable "flow_log_aggregation_interval" {
  description = "How long flows are aggregated before being logged."
  type        = string
  default     = "INTERVAL_10_MIN"
}

variable "private_services_access" {
  description = "Reserve a range and peer the network with Google's service network, so managed services (Cloud SQL, Memorystore) get private IPs that are only reachable from this network."
  type        = bool
  default     = true
}
