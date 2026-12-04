output "network_id" {
  description = "Network ID (projects/<project>/global/networks/<name>)."
  value       = google_compute_network.this.id
}

output "network_name" {
  description = "Network name."
  value       = google_compute_network.this.name
}

output "network_self_link" {
  description = "Network self link."
  value       = google_compute_network.this.self_link
}

output "cidr_block" {
  description = "Address block the subnets and the private services range are carved from."
  value       = var.cidr_block
}

output "subnet_ids" {
  description = "Subnet IDs per tier (public, private, isolated). One regional subnet per tier."
  value       = { for tier in local.tiers : tier => [google_compute_subnetwork.this[tier].id] }
}

output "subnet_names" {
  description = "Subnet names per tier."
  value       = { for tier in local.tiers : tier => [google_compute_subnetwork.this[tier].name] }
}

output "subnet_cidr_blocks" {
  description = "Subnet CIDRs per tier."
  value       = { for tier in local.tiers : tier => [google_compute_subnetwork.this[tier].ip_cidr_range] }
}

output "router_name" {
  description = "Cloud Router of the NAT (null when nat_enabled = false)."
  value       = try(google_compute_router.this[0].name, null)
}

output "nat_public_ips" {
  description = "Static egress IPs of Cloud NAT (empty when Google allocates them automatically)."
  value       = google_compute_address.nat[*].address
}

output "private_services_range_name" {
  description = "Name of the range reserved for Google-managed services (null when private_services_access = false)."
  value       = try(google_compute_global_address.private_services[0].name, null)
}

output "private_services_cidr_block" {
  description = "CIDR reserved for Google-managed services (null when private_services_access = false)."
  value       = var.private_services_access ? local.private_services_cidr_block : null
}

output "private_services_connection" {
  description = "Peering with Google's service network; managed services must be created after it (null when private_services_access = false)."
  value       = try(google_service_networking_connection.private_services[0].peering, null)
}
