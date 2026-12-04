output "arn" {
  description = "Role ARN."
  value       = aws_iam_role.this.arn
}

output "assume_role_policy" {
  description = "Trust policy JSON (who can assume the role)."
  value       = aws_iam_role.this.assume_role_policy
}

output "name" {
  description = "Role name."
  value       = aws_iam_role.this.name
}
