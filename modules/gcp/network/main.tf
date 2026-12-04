# One network per scope: a custom-mode VPC with one regional subnet per tier.
#
#   public    resources that carry their own external IP; not behind NAT
#   private   no external IPs; egress through Cloud NAT
#   isolated  no external IPs and no NAT: no route out to the internet
#
# A custom-mode network has no firewall rules of its own, so all ingress is denied until a layer
# adds a rule (the counterpart of the emptied default security group on AWS).

locals {
  tiers = ["public", "private", "isolated"]

  subnet_cidr_blocks = { for i, tier in local.tiers : tier => cidrsubnet(var.cidr_block, var.subnet_newbits, i) }

  # The next range after the subnets belongs to Google-managed services.
  private_services_cidr_block = cidrsubnet(var.cidr_block, var.subnet_newbits, length(local.tiers))

  tier_descriptions = {
    public   = "Resources with their own external IP; not behind Cloud NAT."
    private  = "No external IPs; egress through Cloud NAT."
    isolated = "No external IPs and no NAT: no route out to the internet."
  }
}

resource "google_compute_network" "this" {
  name                    = var.name
  auto_create_subnetworks = false
  routing_mode            = "REGIONAL"
}

resource "google_compute_subnetwork" "this" {
  for_each = local.subnet_cidr_blocks

  name                     = "${var.name}-${each.key}"
  description              = local.tier_descriptions[each.key]
  region                   = var.region
  network                  = google_compute_network.this.id
  ip_cidr_range            = each.value
  private_ip_google_access = var.private_google_access

  dynamic "log_config" {
    for_each = var.enable_flow_logs ? [1] : []

    content {
      aggregation_interval = var.flow_log_aggregation_interval
      flow_sampling        = var.flow_log_sampling
      metadata             = "INCLUDE_ALL_METADATA"
    }
  }
}

# --- Private services access ---------------------------------------------------------------------
# Managed databases live in a Google-owned network peered with this one, inside a range reserved
# here. It plays the role the isolated subnets play for RDS on AWS.

resource "google_compute_global_address" "private_services" {
  count = var.private_services_access ? 1 : 0

  name          = "${var.name}-private-services"
  description   = "Range for Google-managed services (Cloud SQL, Memorystore) of ${var.name}."
  purpose       = "VPC_PEERING"
  address_type  = "INTERNAL"
  address       = cidrhost(local.private_services_cidr_block, 0)
  prefix_length = tonumber(split("/", local.private_services_cidr_block)[1])
  network       = google_compute_network.this.id
}

resource "google_service_networking_connection" "private_services" {
  count = var.private_services_access ? 1 : 0

  network                 = google_compute_network.this.id
  service                 = "servicenetworking.googleapis.com"
  reserved_peering_ranges = [google_compute_global_address.private_services[0].name]
}
