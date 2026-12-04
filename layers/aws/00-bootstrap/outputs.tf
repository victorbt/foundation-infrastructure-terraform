output "state_bucket_name" {
  description = "State bucket. The Makefile derives the same name for every layer."
  value       = aws_s3_bucket.state.bucket
}

output "state_kms_key_arn" {
  description = "KMS key that encrypts the state bucket."
  value       = aws_kms_key.state.arn
}

output "github_oidc_provider_arn" {
  description = "GitHub Actions OIDC provider used by the CI roles."
  value       = local.github_oidc_provider_arn
}

output "plan_role_arn" {
  description = "Role for terraform plan in pull requests (GitHub variable AWS_PLAN_ROLE_ARN)."
  value       = module.plan_role.arn
}

output "apply_role_arns" {
  description = "Apply role per GitHub Environment (environment variable AWS_APPLY_ROLE_ARN)."
  value       = { for env, role in module.apply_roles : env => role.arn }
}
