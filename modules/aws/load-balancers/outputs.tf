output "alb_arn" {
  description = "ALB ARN."
  value       = aws_lb.alb.arn
}

output "alb_arn_suffix" {
  description = "ALB ARN suffix (CloudWatch metric dimension)."
  value       = aws_lb.alb.arn_suffix
}

output "alb_dns_name" {
  description = "ALB DNS name (alias target)."
  value       = aws_lb.alb.dns_name
}

output "alb_zone_id" {
  description = "ALB canonical hosted zone ID (alias target)."
  value       = aws_lb.alb.zone_id
}

output "alb_security_group_id" {
  description = "ALB security group; targets allow ingress from it."
  value       = aws_security_group.alb.id
}

output "https_enabled" {
  description = "Whether the ALB serves HTTPS."
  value       = local.https_enabled
}

output "alb_listener_arns" {
  description = "Listener ARNs where application layers add rules: https when there is a certificate, http otherwise."
  value = local.https_enabled ? {
    https = aws_lb_listener.https[0].arn
    http  = aws_lb_listener.http_redirect[0].arn
    } : {
    http = aws_lb_listener.http_only[0].arn
  }
}

output "nlb_arn" {
  description = "NLB ARN (null when disabled)."
  value       = try(aws_lb.nlb[0].arn, null)
}

output "nlb_arn_suffix" {
  description = "NLB ARN suffix (null when disabled)."
  value       = try(aws_lb.nlb[0].arn_suffix, null)
}

output "nlb_dns_name" {
  description = "NLB DNS name (null when disabled)."
  value       = try(aws_lb.nlb[0].dns_name, null)
}

output "nlb_zone_id" {
  description = "NLB canonical hosted zone ID (null when disabled)."
  value       = try(aws_lb.nlb[0].zone_id, null)
}

output "nlb_security_group_id" {
  description = "NLB security group (null when disabled)."
  value       = try(aws_security_group.nlb[0].id, null)
}
