mock_provider "google" {
  override_during = plan
}

variables {
  name       = "foundation-staging"
  region     = "northamerica-south1"
  cidr_block = "10.12.0.0/16"
}

run "creates_a_custom_mode_network_with_one_subnet_per_tier" {
  command = plan

  assert {
    condition     = google_compute_network.this.auto_create_subnetworks == false
    error_message = "The network must be custom mode: no automatic subnets in every region."
  }

  assert {
    condition = tomap({ for tier, subnet in google_compute_subnetwork.this : tier => subnet.ip_cidr_range }) == tomap({
      public   = "10.12.0.0/20"
      private  = "10.12.16.0/20"
      isolated = "10.12.32.0/20"
    })
    error_message = "Each tier must get the next /20 of the block, in the order public, private, isolated."
  }

  assert {
    condition     = google_compute_subnetwork.this["private"].name == "foundation-staging-private" && google_compute_subnetwork.this["private"].region == "northamerica-south1"
    error_message = "Subnets must be named <name>-<tier> and live in the given region."
  }

  assert {
    condition     = alltrue([for subnet in google_compute_subnetwork.this : subnet.private_ip_google_access])
    error_message = "Private Google Access must be on by default."
  }
}

run "nat_only_serves_the_private_subnet" {
  # apply (against the mock provider) because subnet IDs only exist after creation.
  command = apply

  assert {
    condition     = google_compute_router_nat.this[0].source_subnetwork_ip_ranges_to_nat == "LIST_OF_SUBNETWORKS"
    error_message = "Cloud NAT must list its subnets explicitly instead of serving the whole network."
  }

  assert {
    condition     = [for s in google_compute_router_nat.this[0].subnetwork : s.name] == [google_compute_subnetwork.this["private"].id]
    error_message = "Cloud NAT must serve the private subnet only: public and isolated stay out of it."
  }
}

run "nat_ips_are_automatic_by_default" {
  command = plan

  assert {
    condition     = google_compute_router_nat.this[0].nat_ip_allocate_option == "AUTO_ONLY" && length(google_compute_address.nat) == 0
    error_message = "Without nat_static_ip_count, Google must allocate the NAT IPs."
  }
}

run "static_nat_ips_are_reserved_on_request" {
  command = plan

  variables {
    nat_static_ip_count = 2
  }

  assert {
    condition     = google_compute_router_nat.this[0].nat_ip_allocate_option == "MANUAL_ONLY" && length(google_compute_address.nat) == 2
    error_message = "nat_static_ip_count must reserve that many addresses and make the NAT use only them."
  }

  assert {
    condition     = google_compute_address.nat[1].name == "foundation-staging-nat-2"
    error_message = "Static NAT addresses must be named <name>-nat-<n>."
  }
}

run "nat_can_be_turned_off" {
  command = plan

  variables {
    nat_enabled         = false
    nat_static_ip_count = 1
  }

  assert {
    condition     = length(google_compute_router.this) == 0 && length(google_compute_router_nat.this) == 0 && length(google_compute_address.nat) == 0
    error_message = "With nat_enabled = false no router, NAT or address must be created."
  }
}

run "flow_logs_are_off_by_default" {
  command = plan

  assert {
    condition     = alltrue([for subnet in google_compute_subnetwork.this : length(subnet.log_config) == 0])
    error_message = "Flow logs must be opt-in."
  }
}

run "flow_logs_cover_every_subnet_when_enabled" {
  command = plan

  variables {
    enable_flow_logs  = true
    flow_log_sampling = 1
  }

  assert {
    condition     = alltrue([for subnet in google_compute_subnetwork.this : subnet.log_config[0].flow_sampling == 1])
    error_message = "enable_flow_logs must turn on flow logs, with the given sampling, on every subnet."
  }
}

run "reserves_the_next_range_for_google_managed_services" {
  command = plan

  assert {
    condition     = google_compute_global_address.private_services[0].address == "10.12.48.0" && google_compute_global_address.private_services[0].prefix_length == 20
    error_message = "The private services range must be the /20 right after the three subnets."
  }

  assert {
    condition     = google_compute_global_address.private_services[0].purpose == "VPC_PEERING" && google_service_networking_connection.private_services[0].service == "servicenetworking.googleapis.com"
    error_message = "The range must be peered with Google's service network."
  }

  assert {
    condition     = output.private_services_cidr_block == "10.12.48.0/20"
    error_message = "The module must expose the private services CIDR."
  }
}

run "private_services_access_can_be_turned_off" {
  command = plan

  variables {
    private_services_access = false
  }

  assert {
    condition     = length(google_compute_global_address.private_services) == 0 && length(google_service_networking_connection.private_services) == 0
    error_message = "With private_services_access = false nothing must be reserved or peered."
  }

  assert {
    condition     = output.private_services_cidr_block == null && output.private_services_range_name == null
    error_message = "Private services outputs must be null when the feature is off."
  }
}

run "rejects_an_invalid_cidr" {
  command = plan

  variables {
    cidr_block = "10.12.0.0"
  }

  expect_failures = [var.cidr_block]
}
