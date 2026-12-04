variable "name" {
  description = "Name prefix (e.g. foundation-staging). Load balancer names are limited to 32 chars."
  type        = string
}

variable "vpc_id" {
  description = "VPC ID."
  type        = string
}

variable "vpc_cidr_block" {
  description = "VPC CIDR; load balancers may only send traffic to targets inside it."
  type        = string
}

variable "public_subnet_ids" {
  description = "Public subnets (internet-facing load balancers)."
  type        = list(string)
}

variable "private_subnet_ids" {
  description = "Private subnets (internal load balancers)."
  type        = list(string)
}

# --- ALB ---------------------------------------------------------------------------------------

variable "alb_internal" {
  description = "Make the ALB internal instead of internet-facing."
  type        = bool
  default     = false
}

variable "alb_ingress_cidrs" {
  description = "CIDRs allowed to reach the ALB on 80/443."
  type        = list(string)
  default     = ["0.0.0.0/0"]
}

variable "alb_idle_timeout" {
  description = "ALB idle timeout in seconds (raise it for long requests or websockets)."
  type        = number
  default     = 60
}

variable "alb_deletion_protection" {
  description = "Block deletion of the ALB through the API."
  type        = bool
  default     = false
}

variable "enable_https" {
  description = "Serve HTTPS (443) and redirect 80 to it. false = HTTP-only ALB (no domain yet; development/sandbox only). A plain bool so plans never depend on the certificate ARN being known."
  type        = bool
  default     = false
}

variable "certificate_arn" {
  description = "ACM certificate for the HTTPS listener (required when enable_https = true)."
  type        = string
  default     = null

  validation {
    condition     = !var.enable_https || var.certificate_arn != null
    error_message = "certificate_arn is required when enable_https = true."
  }
}

variable "ssl_policy" {
  description = "TLS policy of the HTTPS listener (TLS 1.3 + 1.2, same as CDK's RECOMMENDED_TLS)."
  type        = string
  default     = "ELBSecurityPolicy-TLS13-1-2-2021-06"
}

# --- NLB ---------------------------------------------------------------------------------------

variable "nlb_enabled" {
  description = "Create a Network Load Balancer (e.g. TCP databases, UDP services)."
  type        = bool
  default     = false
}

variable "nlb_internal" {
  description = "Make the NLB internal."
  type        = bool
  default     = true
}

variable "nlb_ingress" {
  description = "Ports the NLB accepts. Listeners themselves are created by the layers that own the targets."
  type = list(object({
    port        = number
    protocol    = string
    cidr_blocks = list(string)
    description = optional(string, "")
  }))
  default = []

  validation {
    condition     = alltrue([for r in var.nlb_ingress : contains(["tcp", "udp"], r.protocol)])
    error_message = "nlb_ingress protocol must be tcp or udp."
  }
}

variable "tags" {
  description = "Extra tags (provider default_tags are merged automatically)."
  type        = map(string)
  default     = {}
}
