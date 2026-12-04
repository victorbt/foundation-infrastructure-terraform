output "network_id" {
  description = "Network ID."
  value       = module.network.network_id
}

output "subnet_ids" {
  description = "Subnet IDs per tier (one regional subnet each)."
  value       = module.network.subnet_ids
}

output "nat_public_ips" {
  description = "Static egress IPs of Cloud NAT (empty when Google allocates them automatically)."
  value       = module.network.nat_public_ips
}

output "contract_url" {
  description = "Where this layer's contract is published."
  value       = module.contract.url
}

output "contract" {
  description = "Contract published by this layer (relative name => value)."
  value       = module.contract.values
}
