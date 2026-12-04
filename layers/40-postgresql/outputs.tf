output "mode" {
  description = "standalone, patroni or rds."
  value       = module.postgresql.mode
}

output "host" {
  description = "Write endpoint."
  value       = module.postgresql.host
}

output "credentials_secret_arn" {
  description = "Secret with the superuser credentials (aws secretsmanager get-secret-value --secret-id ...)."
  value       = module.postgresql.credentials_secret_arn
}

output "node_instance_ids" {
  description = "EC2 nodes for Ansible over SSM (empty for rds)."
  value       = module.postgresql.node_instance_ids
}

output "ssm_parameters" {
  description = "SSM contract published by this layer (relative name => full path)."
  value       = module.contract.parameter_names
}
