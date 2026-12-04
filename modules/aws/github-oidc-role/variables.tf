variable "name" {
  description = "IAM role name."
  type        = string
}

variable "description" {
  description = "IAM role description."
  type        = string
  default     = null
}

variable "oidc_provider_arn" {
  description = "ARN of the GitHub Actions OIDC provider (token.actions.githubusercontent.com)."
  type        = string

  validation {
    condition     = can(regex("^arn:aws:iam::[0-9]{12}:oidc-provider/token\\.actions\\.githubusercontent\\.com$", var.oidc_provider_arn))
    error_message = "oidc_provider_arn must be the GitHub Actions OIDC provider ARN."
  }
}

variable "audience" {
  description = "Expected aud claim."
  type        = string
  default     = "sts.amazonaws.com"
}

variable "subjects" {
  description = "Allowed sub claims (StringLike), e.g. repo:<owner>/<repo>:environment:production. Never a bare wildcard."
  type        = list(string)

  validation {
    condition     = length(var.subjects) > 0
    error_message = "At least one subject is required."
  }

  validation {
    condition     = alltrue([for s in var.subjects : can(regex("^repo:[A-Za-z0-9-]+(@[0-9]+)?/[A-Za-z0-9._-]+", s))])
    error_message = "Every subject must be pinned to a specific repository (repo:<owner>/<repo>...). Org-wide or bare wildcards are not allowed."
  }
}

variable "managed_policy_arns" {
  description = "Managed policy ARNs attached to the role."
  type        = list(string)
  default     = []
}

variable "inline_policies" {
  description = "Inline policies as a map of policy name => JSON document."
  type        = map(string)
  default     = {}
}

variable "max_session_duration" {
  description = "Maximum session duration in seconds."
  type        = number
  default     = 3600
}

variable "permissions_boundary_arn" {
  description = "Optional permissions boundary ARN."
  type        = string
  default     = null
}

variable "tags" {
  description = "Extra tags for the role (provider default_tags are merged automatically)."
  type        = map(string)
  default     = {}
}
