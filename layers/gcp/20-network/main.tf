# 20-network: VPC, subnets, Cloud NAT and private services access for one scope. Everything the
# next layers need is published as <scope>/network.json in the contract bucket, so they read it
# from there instead of from this layer's state.

locals {
  name = "${var.project}-${var.scope}"

  tiers = ["public", "private", "isolated"]
}

resource "google_project_service" "this" {
  for_each = toset(var.activate_apis)

  service = each.value

  # Destroying this layer must not switch off APIs that other things in the project may use.
  disable_on_destroy = false
}

module "network" {
  source = "../../../modules/gcp/network"

  name                    = local.name
  region                  = var.gcp_region
  cidr_block              = var.cidr_block
  nat_enabled             = var.nat_enabled
  nat_static_ip_count     = var.nat_static_ip_count
  private_google_access   = var.private_google_access
  private_services_access = var.private_services_access
  enable_flow_logs        = var.enable_flow_logs
  flow_log_sampling       = var.flow_log_sampling

  depends_on = [google_project_service.this]
}

module "contract" {
  source = "../../../modules/gcp/gcs-contract"

  bucket = local.contract_bucket
  path   = "${var.scope}/network"

  # Same relative names as the AWS network contract wherever the concept exists.
  string_parameters = merge(
    {
      "vpc/id"         = module.network.network_id
      "vpc/name"       = module.network.network_name
      "vpc/self-link"  = module.network.network_self_link
      "vpc/cidr-block" = module.network.cidr_block
      "vpc/region"     = var.gcp_region
    },
    # Only present when the network is peered with Google's service network.
    {
      for name, value in {
        "vpc/private-services/range-name" = module.network.private_services_range_name
        "vpc/private-services/cidr-block" = module.network.private_services_cidr_block
      } : name => value if var.private_services_access
    },
  )

  string_list_parameters = merge(
    { "vpc/availability-zones" = var.azs },
    { for tier in local.tiers : "vpc/subnets/${tier}/ids" => module.network.subnet_ids[tier] },
    { for tier in local.tiers : "vpc/subnets/${tier}/ipv4-cidr-blocks" => module.network.subnet_cidr_blocks[tier] },
  )
}
