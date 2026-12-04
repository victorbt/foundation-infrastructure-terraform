# CI identities for GitHub Actions through Workload Identity Federation: GitHub's OIDC token is
# exchanged for short-lived credentials of a service account. No service account keys exist.

locals {
  github_issuer = "https://token.actions.githubusercontent.com"
  repo_subject  = "repo:${var.github_repository}"

  state_bucket_resource = "projects/_/buckets/${local.state_bucket_name}"
}

resource "google_iam_workload_identity_pool" "github" {
  workload_identity_pool_id = var.workload_identity_pool_id
  display_name              = "GitHub Actions"
  description               = "GitHub Actions jobs of ${var.github_repository}"

  depends_on = [google_project_service.this]
}

resource "google_iam_workload_identity_pool_provider" "github" {
  workload_identity_pool_id          = google_iam_workload_identity_pool.github.workload_identity_pool_id
  workload_identity_pool_provider_id = var.workload_identity_provider_id
  display_name                       = "GitHub Actions OIDC"

  # First gate: tokens of any other repository are rejected before they can impersonate anything.
  attribute_condition = "assertion.repository == \"${var.github_repository}\""

  attribute_mapping = {
    "google.subject"       = "assertion.sub"
    "attribute.repository" = "assertion.repository"
    "attribute.ref"        = "assertion.ref"
  }

  oidc {
    issuer_uri = local.github_issuer
  }
}

# Plan: read-only on the project, reads any state, may only create and delete lock files.
module "plan_service_account" {
  source = "../../../modules/gcp/github-oidc-service-account"

  project_id                  = var.gcp_project_id
  account_id                  = "${var.service_account_prefix}-plan"
  display_name                = "Terraform plan (GitHub Actions)"
  description                 = "Read-only terraform plan from pull requests and main of ${var.github_repository}"
  workload_identity_pool_name = google_iam_workload_identity_pool.github.name
  subjects = [
    "${local.repo_subject}:pull_request",
    "${local.repo_subject}:ref:refs/heads/main",
  ]
  project_roles = var.plan_roles
}

resource "google_storage_bucket_iam_member" "plan_read_state" {
  bucket = google_storage_bucket.state.name
  role   = "roles/storage.objectViewer"
  member = module.plan_service_account.member
}

resource "google_storage_bucket_iam_member" "plan_lock_state" {
  bucket = google_storage_bucket.state.name
  role   = "roles/storage.objectUser"
  member = module.plan_service_account.member

  condition {
    title       = "terraform-lock-files"
    description = "Create and delete only the lock objects of the GCS backend."
    expression  = "resource.name.startsWith(\"${local.state_bucket_resource}/objects/\") && resource.name.endsWith(\".tflock\")"
  }
}

# Apply: one service account per GitHub Environment, read/write only the state under its prefixes.
module "apply_service_accounts" {
  source   = "../../../modules/gcp/github-oidc-service-account"
  for_each = var.apply_environments

  project_id                  = var.gcp_project_id
  account_id                  = "${var.service_account_prefix}-apply-${each.key}"
  display_name                = "Terraform apply ${each.key} (GitHub Actions)"
  description                 = "terraform apply for the ${each.key} GitHub Environment of ${var.github_repository}"
  workload_identity_pool_name = google_iam_workload_identity_pool.github.name
  subjects                    = ["${local.repo_subject}:environment:${each.key}"]
  project_roles               = each.value.project_roles
}

resource "google_storage_bucket_iam_member" "apply_state" {
  for_each = var.apply_environments

  bucket = google_storage_bucket.state.name
  role   = "roles/storage.objectUser"
  member = module.apply_service_accounts[each.key].member

  # Listing is checked against the bucket itself; every other object operation against the object.
  condition {
    title       = "terraform-state-${each.key}"
    description = "List the bucket; read and write only the state of: ${join(", ", each.value.state_prefixes)}."
    expression = join(" || ", concat(
      ["resource.type == \"storage.googleapis.com/Bucket\""],
      [for prefix in each.value.state_prefixes : "resource.name.startsWith(\"${local.state_bucket_resource}/objects/${prefix}/\")"],
    ))
  }
}
