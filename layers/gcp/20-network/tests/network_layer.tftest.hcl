mock_provider "google" {
  override_during = plan
}

variables {
  scope          = "development"
  layer          = "20-network"
  project        = "foundation"
  gcp_project_id = "example-project-123"
  gcp_region     = "northamerica-south1"
  cidr_block     = "10.13.0.0/16"
  azs            = ["northamerica-south1-a", "northamerica-south1-b"]
}

run "publishes_the_network_contract" {
  command = plan

  assert {
    condition     = output.contract_url == "gs://foundation-contract-example-project-123/development/network.json"
    error_message = "The contract must be published at <contract bucket>/<scope>/network.json."
  }

  # 5 strings + 2 private services + zones + 3 tiers x (ids, cidrs)
  assert {
    condition = sort(keys(output.contract)) == tolist([
      "vpc/availability-zones",
      "vpc/cidr-block",
      "vpc/id",
      "vpc/name",
      "vpc/private-services/cidr-block",
      "vpc/private-services/range-name",
      "vpc/region",
      "vpc/self-link",
      "vpc/subnets/isolated/ids",
      "vpc/subnets/isolated/ipv4-cidr-blocks",
      "vpc/subnets/private/ids",
      "vpc/subnets/private/ipv4-cidr-blocks",
      "vpc/subnets/public/ids",
      "vpc/subnets/public/ipv4-cidr-blocks",
    ])
    error_message = "The network contract changed; update its consumers and this list together."
  }

  assert {
    condition     = output.contract["vpc/cidr-block"] == "10.13.0.0/16" && output.contract["vpc/availability-zones"] == tolist(["northamerica-south1-a", "northamerica-south1-b"])
    error_message = "The contract must carry the scope CIDR and its zones."
  }

  assert {
    condition     = output.contract["vpc/subnets/private/ipv4-cidr-blocks"] == tolist(["10.13.16.0/20"])
    error_message = "Subnet CIDRs must be published per tier."
  }
}

run "omits_private_services_from_the_contract_when_disabled" {
  command = plan

  variables {
    private_services_access = false
  }

  assert {
    condition     = !contains(keys(output.contract), "vpc/private-services/range-name") && length(output.contract) == 12
    error_message = "Without private services access the contract must not advertise a range."
  }
}

run "names_resources_after_project_and_scope" {
  command = plan

  assert {
    condition     = module.network.network_name == "foundation-development"
    error_message = "The network must be named <project>-<scope>."
  }
}

run "enables_the_apis_it_needs_without_disabling_them_on_destroy" {
  command = plan

  assert {
    condition     = toset(keys(google_project_service.this)) == toset(["compute.googleapis.com", "servicenetworking.googleapis.com"])
    error_message = "The layer must enable Compute Engine and Service Networking."
  }

  assert {
    condition     = alltrue([for service in google_project_service.this : service.disable_on_destroy == false])
    error_message = "Destroying the layer must not disable APIs for the rest of the project."
  }
}

run "rejects_zones_of_another_region" {
  command = plan

  variables {
    azs = ["us-central1-a"]
  }

  expect_failures = [var.azs]
}
