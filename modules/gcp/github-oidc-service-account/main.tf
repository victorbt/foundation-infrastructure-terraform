# A service account that GitHub Actions impersonates through Workload Identity Federation, the GCP
# counterpart of an IAM role with an OIDC trust policy: no keys are created or stored anywhere.

resource "google_service_account" "this" {
  project      = var.project_id
  account_id   = var.account_id
  display_name = var.display_name
  description  = var.description
}

# One binding per GitHub subject. The pool provider already rejects tokens of other repositories;
# this narrows it to the exact workflow context (pull request, branch or environment).
resource "google_service_account_iam_member" "workload_identity_user" {
  for_each = toset(var.subjects)

  service_account_id = google_service_account.this.name
  role               = "roles/iam.workloadIdentityUser"
  member             = "principal://iam.googleapis.com/${var.workload_identity_pool_name}/subject/${each.value}"
}

resource "google_project_iam_member" "this" {
  for_each = toset(var.project_roles)

  project = var.project_id
  role    = each.value
  member  = google_service_account.this.member
}
