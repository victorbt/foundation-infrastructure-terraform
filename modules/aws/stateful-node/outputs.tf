output "instance_id" {
  description = "EC2 instance ID (Ansible over SSM connects with it)."
  value       = aws_instance.this.id
}

output "private_ip" {
  description = "Private IP."
  value       = aws_instance.this.private_ip
}

output "volume_id" {
  description = "Data volume ID."
  value       = aws_ebs_volume.data.id
}

output "dns_name" {
  description = "Internal DNS name (<service>.<namespace>), or null without Cloud Map registration."
  value       = local.register && var.namespace_name != null ? "${var.service_name}.${var.namespace_name}" : null
}

output "role_name" {
  description = "IAM role of the node (attach extra policies, e.g. S3 backups, from the engine module)."
  value       = aws_iam_role.this.name
}
