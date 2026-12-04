output "policy_arn" {
  description = "DLM lifecycle policy ARN."
  value       = aws_dlm_lifecycle_policy.this.arn
}
