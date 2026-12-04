output "state_bucket_name" {
  description = "State bucket. The Makefile derives the same name for every layer."
  value       = google_storage_bucket.state.name
}

output "contract_bucket_name" {
  description = "Bucket where every layer publishes its contract as <scope>/<layer>.json."
  value       = google_storage_bucket.contract.name
}

output "state_kms_key_id" {
  description = "KMS key that encrypts the state and contract buckets."
  value       = google_kms_crypto_key.state.id
}

output "workload_identity_provider" {
  description = "Full name of the GitHub OIDC provider (GitHub variable GCP_WORKLOAD_IDENTITY_PROVIDER)."
  value       = google_iam_workload_identity_pool_provider.github.name
}

output "plan_service_account_email" {
  description = "Service account for terraform plan in pull requests (GitHub variable GCP_PLAN_SERVICE_ACCOUNT)."
  value       = module.plan_service_account.email
}

output "apply_service_account_emails" {
  description = "Apply service account per GitHub Environment (environment variable GCP_APPLY_SERVICE_ACCOUNT)."
  value       = { for env, sa in module.apply_service_accounts : env => sa.email }
}
