output "email" {
  description = "Service account email (the value GitHub Actions impersonates)."
  value       = google_service_account.this.email
}

output "member" {
  description = "IAM member string of the service account (serviceAccount:<email>)."
  value       = google_service_account.this.member
}

output "name" {
  description = "Fully qualified name of the service account."
  value       = google_service_account.this.name
}

output "workload_identity_members" {
  description = "Federated principals allowed to impersonate the service account."
  value       = sort([for binding in google_service_account_iam_member.workload_identity_user : binding.member])
}

output "project_roles" {
  description = "Project-level roles granted to the service account."
  value       = sort([for binding in google_project_iam_member.this : binding.role])
}
