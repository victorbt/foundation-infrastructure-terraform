output "alb_dns_name" {
  description = "Public DNS of the ALB (point records here, or test with curl before having a domain)."
  value       = module.load_balancers.alb_dns_name
}

output "https_enabled" {
  description = "Whether the ALB serves HTTPS."
  value       = local.https
}

output "cluster_name" {
  description = "ECS cluster name."
  value       = module.cluster.cluster_name
}

output "namespace_name" {
  description = "Cloud Map namespace for internal DNS (<service>.<namespace>)."
  value       = module.cluster.namespace_name
}

output "ssm_parameters" {
  description = "SSM contract published by this layer (relative name => full path)."
  value       = module.contract.parameter_names
}
