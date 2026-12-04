variable "github_repository" {
  description = "GitHub repository that runs this code in CI, as <owner>/<name>. The identity provider rejects tokens of any other repository."
  type        = string

  validation {
    condition     = can(regex("^[A-Za-z0-9](?:[A-Za-z0-9-]{0,38})/[A-Za-z0-9._-]+$", var.github_repository))
    error_message = "github_repository must look like <owner>/<name> (replace the TU_USUARIO placeholder with your GitHub user)."
  }
}

variable "activate_apis" {
  description = "APIs this layer needs: IAM and federation for CI, KMS and Cloud Storage for the state. Later layers enable their own."
  type        = list(string)
  default = [
    "cloudkms.googleapis.com",
    "cloudresourcemanager.googleapis.com",
    "iam.googleapis.com",
    "iamcredentials.googleapis.com",
    "serviceusage.googleapis.com",
    "storage.googleapis.com",
    "sts.googleapis.com",
  ]
}

variable "state_bucket_name" {
  description = "State bucket name. Defaults to <project>-tfstate-<gcp_project_id>, the same name the Makefile derives."
  type        = string
  default     = null
}

variable "state_location" {
  description = "Location of the state bucket and its KMS key. Defaults to gcp_region; a multi-region such as US also works."
  type        = string
  default     = null
}

variable "state_kms_key_ring" {
  description = "KMS key ring that holds the state key. Key rings can never be deleted in GCP, so pick the name once."
  type        = string
  default     = "terraform-state"
}

variable "state_kms_rotation_period" {
  description = "Rotation period of the state key, in seconds with an s suffix."
  type        = string
  default     = "7776000s" # 90 days
}

variable "state_noncurrent_version_days" {
  description = "Days to keep old state versions (recovery window after a bad apply)."
  type        = number
  default     = 90
}

variable "workload_identity_pool_id" {
  description = "ID of the workload identity pool for GitHub Actions. A deleted pool keeps its ID reserved for 30 days."
  type        = string
  default     = "github"
}

variable "workload_identity_provider_id" {
  description = "ID of the GitHub OIDC provider inside the pool."
  type        = string
  default     = "github-actions"
}

variable "state_lister_role_id" {
  description = "ID of the custom role that lets apply service accounts list the state bucket. A deleted custom role keeps its ID reserved for 37 days."
  type        = string
  default     = "terraformStateLister"
}

variable "service_account_prefix" {
  description = "Prefix for the CI service accounts (<prefix>-plan, <prefix>-apply-<environment>)."
  type        = string
  default     = "terraform"
}

variable "plan_roles" {
  description = "Project roles of the plan service account (pull requests). Viewer reads resources; Security Reviewer reads the IAM policies a plan refreshes."
  type        = list(string)
  default     = ["roles/viewer", "roles/iam.securityReviewer"]
}

variable "apply_environments" {
  description = <<-EOT
    One apply service account per GitHub Environment. It can only be impersonated from a job bound
    to that environment, and its grants on the state and contract buckets only let it write under
    its prefixes (the scopes it applies). roles/owner is the starting default because layers create
    IAM, network, compute and database resources; narrow it per environment later (the bucket
    grants only become the effective limit once you do).
  EOT
  type = map(object({
    state_prefixes = list(string)
    project_roles  = optional(list(string), ["roles/owner"])
  }))
}
