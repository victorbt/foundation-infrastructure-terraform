variable "github_repository" {
  description = "GitHub repository that runs this code in CI, as <owner>/<name>. Pins the OIDC trust of every CI role."
  type        = string

  validation {
    condition     = can(regex("^[A-Za-z0-9](?:[A-Za-z0-9-]{0,38})/[A-Za-z0-9._-]+$", var.github_repository))
    error_message = "github_repository must look like <owner>/<name> (replace the TU_USUARIO placeholder with your GitHub user)."
  }
}

variable "create_github_oidc_provider" {
  description = "Create the GitHub Actions OIDC provider. Set to false if the account already has one (only one per issuer URL is allowed)."
  type        = bool
  default     = true
}

variable "state_bucket_name" {
  description = "State bucket name. Defaults to <project>-tfstate-<account>-<region>, the same name the Makefile derives."
  type        = string
  default     = null
}

variable "state_kms_alias" {
  description = "Alias of the KMS key that encrypts the state bucket."
  type        = string
  default     = "alias/terraform-state"
}

variable "state_noncurrent_version_days" {
  description = "Days to keep old state versions (recovery window after a bad apply)."
  type        = number
  default     = 90
}

variable "role_name_prefix" {
  description = "Prefix for the CI IAM roles."
  type        = string
  default     = "terraform"
}

variable "plan_role_managed_policy_arns" {
  description = "Managed policies for the plan role (pull requests)."
  type        = list(string)
  default     = ["arn:aws:iam::aws:policy/ReadOnlyAccess"]
}

variable "apply_environments" {
  description = <<-EOT
    One apply role per GitHub Environment. The role can only be assumed from a job bound to that
    environment and can only write state under its prefixes. AdministratorAccess is the starting
    default because layers create IAM, VPC, ECS and RDS resources; narrow it per environment later.
  EOT
  type = map(object({
    state_prefixes      = list(string)
    managed_policy_arns = optional(list(string), ["arn:aws:iam::aws:policy/AdministratorAccess"])
  }))
}
