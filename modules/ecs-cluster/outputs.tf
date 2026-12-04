output "cluster_arn" {
  description = "ECS cluster ARN."
  value       = aws_ecs_cluster.this.arn
}

output "cluster_name" {
  description = "ECS cluster name."
  value       = aws_ecs_cluster.this.name
}

output "capacity_provider_name" {
  description = "EC2 capacity provider (default strategy of the cluster)."
  value       = aws_ecs_capacity_provider.instances.name
}

output "autoscaling_group_name" {
  description = "Auto Scaling group of the container instances."
  value       = aws_autoscaling_group.instances.name
}

output "instance_security_group_id" {
  description = "Security group of the container instances (bridge-mode tasks use it)."
  value       = aws_security_group.instances.id
}

output "instance_role_arn" {
  description = "IAM role of the container instances."
  value       = aws_iam_role.instances.arn
}

output "namespace_id" {
  description = "Cloud Map namespace ID."
  value       = aws_service_discovery_private_dns_namespace.this.id
}

output "namespace_arn" {
  description = "Cloud Map namespace ARN."
  value       = aws_service_discovery_private_dns_namespace.this.arn
}

output "namespace_name" {
  description = "Cloud Map namespace name."
  value       = aws_service_discovery_private_dns_namespace.this.name
}
