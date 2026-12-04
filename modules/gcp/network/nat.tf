# Cloud NAT is a managed regional service: there is no instance to size, patch or replace, and it
# already spans every zone of the region. It only serves the private subnet.

resource "google_compute_router" "this" {
  count = var.nat_enabled ? 1 : 0

  name    = var.name
  region  = var.region
  network = google_compute_network.this.id
}

resource "google_compute_address" "nat" {
  count = var.nat_enabled ? var.nat_static_ip_count : 0

  name         = "${var.name}-nat-${count.index + 1}"
  description  = "Static egress IP of the Cloud NAT of ${var.name}."
  region       = var.region
  address_type = "EXTERNAL"
}

resource "google_compute_router_nat" "this" {
  count = var.nat_enabled ? 1 : 0

  name   = var.name
  region = var.region
  router = google_compute_router.this[0].name

  nat_ip_allocate_option = var.nat_static_ip_count > 0 ? "MANUAL_ONLY" : "AUTO_ONLY"
  nat_ips                = var.nat_static_ip_count > 0 ? google_compute_address.nat[*].self_link : null

  source_subnetwork_ip_ranges_to_nat = "LIST_OF_SUBNETWORKS"

  subnetwork {
    name                    = google_compute_subnetwork.this["private"].id
    source_ip_ranges_to_nat = ["ALL_IP_RANGES"]
  }

  log_config {
    enable = true
    filter = var.nat_log_filter
  }
}
