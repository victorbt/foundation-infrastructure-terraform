variable "name" {
  description = "Web ACL name (e.g. foundation-production)."
  type        = string
}

variable "resource_arn" {
  description = "Regional resource to protect (ALB ARN)."
  type        = string
}

variable "managed_rule_groups" {
  description = "AWS managed rule groups, in priority order."
  type        = list(string)
  default = [
    "AWSManagedRulesCommonRuleSet",
    "AWSManagedRulesKnownBadInputsRuleSet",
    "AWSManagedRulesSQLiRuleSet",
    "AWSManagedRulesLinuxRuleSet",
  ]
}

variable "managed_rules_count_only" {
  description = "Run managed rule groups in COUNT mode (observe false positives before blocking)."
  type        = bool
  default     = false
}

variable "rate_limit" {
  description = "Requests per 5 minutes per IP before blocking."
  type        = number
  default     = 2000

  validation {
    condition     = var.rate_limit >= 10
    error_message = "WAF rate limits start at 10 requests per 5 minutes."
  }
}

variable "log_retention_days" {
  description = "Retention of the WAF log group."
  type        = number
  default     = 90
}

variable "tags" {
  description = "Extra tags (provider default_tags are merged automatically)."
  type        = map(string)
  default     = {}
}
