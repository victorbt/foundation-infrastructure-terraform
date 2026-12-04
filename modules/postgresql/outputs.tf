locals {
  node_keys = sort(keys(local.nodes))

  host = {
    standalone = try(module.node[local.node_keys[0]].dns_name, null)
    patroni    = var.nlb_dns_name
    rds        = try(aws_db_instance.this[0].address, null)
  }[var.mode]

  read_port = var.mode == "patroni" ? 5433 : local.port
}

output "mode" {
  description = "standalone, patroni or rds."
  value       = var.mode
}

output "host" {
  description = "Write endpoint: postgresql.<namespace>, the NLB, or the RDS address."
  value       = local.host
}

output "port" {
  description = "Write port."
  value       = local.port
}

output "read_host" {
  description = "Read endpoint (same host; patroni serves replicas on read_port)."
  value       = local.host
}

output "read_port" {
  description = "Read port: 5433 (replicas) for patroni, 5432 otherwise."
  value       = local.read_port
}

output "credentials_secret_arn" {
  description = "Secrets Manager secret with the superuser username/password (RDS-managed in rds mode)."
  value       = var.mode == "rds" ? try(aws_db_instance.this[0].master_user_secret[0].secret_arn, null) : try(aws_secretsmanager_secret.credentials[0].arn, null)
}

output "security_group_id" {
  description = "Security group of the database."
  value       = aws_security_group.this.id
}

output "node_dns_names" {
  description = "Per-node DNS names (EC2 modes; empty for rds)."
  value       = [for k in local.node_keys : module.node[k].dns_name]
}

output "node_instance_ids" {
  description = "Per-node instance IDs for configuration management over SSM (EC2 modes; empty for rds)."
  value       = [for k in local.node_keys : module.node[k].instance_id]
}
