# 20-network: VPC, subnets, NAT and gateway endpoints for one scope. Everything the next layers
# need is published under /<project>/<scope>/network/... so they read it from SSM instead of from
# this layer's state.

locals {
  name       = "${var.project}-${var.scope}"
  ssm_prefix = "/${var.project}/${var.scope}/network"

  tiers = ["public", "private", "isolated"]
}

module "network" {
  source = "../../../modules/aws/network"

  name                    = local.name
  cidr_block              = var.cidr_block
  azs                     = var.azs
  nat_count               = var.nat_count
  nat_instance_type       = var.nat_instance_type
  nat_use_eip             = var.nat_use_eip
  gateway_endpoints       = var.gateway_endpoints
  enable_flow_logs        = var.enable_flow_logs
  flow_log_retention_days = var.flow_log_retention_days
}

module "contract" {
  source = "../../../modules/aws/ssm-contract"

  prefix = local.ssm_prefix

  string_parameters = {
    "vpc/id"         = module.network.vpc_id
    "vpc/arn"        = module.network.vpc_arn
    "vpc/cidr-block" = module.network.vpc_cidr_block
  }

  string_list_parameters = merge(
    { "vpc/availability-zones" = module.network.azs },
    { for tier in local.tiers : "vpc/subnets/${tier}/ids" => module.network.subnet_ids[tier] },
    { for tier in local.tiers : "vpc/subnets/${tier}/ipv4-cidr-blocks" => module.network.subnet_cidr_blocks[tier] },
    { for tier in local.tiers : "vpc/subnets/${tier}/route-table-ids" => module.network.route_table_ids[tier] },
  )
}
