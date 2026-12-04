variable "project_id" {
  description = "GCP project that owns the service account and receives its project roles."
  type        = string
}

variable "account_id" {
  description = "Service account ID (the part before @)."
  type        = string

  validation {
    condition     = can(regex("^[a-z][a-z0-9-]{4,28}[a-z0-9]$", var.account_id))
    error_message = "account_id must be 6-30 chars: lowercase letters, digits and hyphens, starting with a letter."
  }
}

variable "display_name" {
  description = "Display name of the service account."
  type        = string
  default     = null
}

variable "description" {
  description = "What the service account is for."
  type        = string
  default     = null
}

variable "workload_identity_pool_name" {
  description = "Full name of the workload identity pool that federates GitHub: projects/<number>/locations/global/workloadIdentityPools/<id>."
  type        = string
}

variable "subjects" {
  description = <<-EOT
    GitHub OIDC `sub` claims allowed to impersonate the service account, e.g.
    repo:<owner>/<name>:environment:production. Exact matches only: unlike an AWS trust policy,
    a GCP principal cannot contain wildcards.
  EOT
  type        = list(string)

  validation {
    condition     = length(var.subjects) > 0
    error_message = "subjects must not be empty: nothing could impersonate the service account."
  }

  validation {
    condition     = alltrue([for s in var.subjects : can(regex("^repo:[^*?]+$", s))])
    error_message = "Each subject must start with repo: and contain no wildcards."
  }
}

variable "project_roles" {
  description = "Project-level roles granted to the service account."
  type        = list(string)
  default     = []
}
