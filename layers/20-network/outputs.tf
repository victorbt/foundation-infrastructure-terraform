output "vpc_id" {
  description = "VPC ID."
  value       = module.network.vpc_id
}

output "subnet_ids" {
  description = "Subnet IDs per tier, in AZ order."
  value       = module.network.subnet_ids
}

output "nat_public_ips" {
  description = "Egress IP per NAT AZ."
  value       = module.network.nat_public_ips
}

output "ssm_parameters" {
  description = "SSM contract published by this layer (relative name => full path)."
  value       = module.contract.parameter_names
}
