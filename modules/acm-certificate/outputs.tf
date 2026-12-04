output "arn" {
  description = "ARN of the certificate, available once DNS validation completes (safe to attach to listeners)."
  value       = aws_acm_certificate_validation.this.certificate_arn
}

output "domain_name" {
  description = "Primary name of the certificate."
  value       = aws_acm_certificate.this.domain_name
}
