# 40-postgresql: the PostgreSQL of one scope. Reads the network and platform contracts and
# publishes /<project>/<scope>/postgresql/... — host, ports, secret ARN — without any password:
# clients read the credentials secret.

locals {
  name            = "${var.project}-${var.scope}"
  network_prefix  = "/${var.project}/${var.scope}/network"
  platform_prefix = "/${var.project}/${var.scope}/platform"
  ssm_prefix      = "/${var.project}/${var.scope}/postgresql"

  ec2     = var.mode != "rds"
  patroni = var.mode == "patroni"
}

# --- Network and platform contracts --------------------------------------------------------------

data "aws_ssm_parameter" "network" {
  for_each = toset([
    "vpc/id",
    "vpc/availability-zones",
    "vpc/subnets/private/ids",
    "vpc/subnets/private/ipv4-cidr-blocks",
    "vpc/subnets/isolated/ids",
  ])

  name = "${local.network_prefix}/${each.key}"
}

data "aws_ssm_parameter" "platform" {
  for_each = toset(concat(
    ["cluster/instance-security-group-id"],
    local.ec2 ? ["service-discovery/namespace/id", "service-discovery/namespace/name"] : [],
    local.patroni ? [
      "load-balancers/network/arn",
      "load-balancers/network/dns-name",
      "load-balancers/network/security-group-id",
    ] : [],
  ))

  name = "${local.platform_prefix}/${each.key}"
}

locals {
  network  = { for k, p in data.aws_ssm_parameter.network : k => p.insecure_value }
  platform = { for k, p in data.aws_ssm_parameter.platform : k => p.insecure_value }

  azs                  = split(",", local.network["vpc/availability-zones"])
  private_subnet_ids   = split(",", local.network["vpc/subnets/private/ids"])
  private_subnet_cidrs = split(",", local.network["vpc/subnets/private/ipv4-cidr-blocks"])

  private_subnets = [
    for i, az in local.azs : { id = local.private_subnet_ids[i], availability_zone = az }
  ]
}

module "postgresql" {
  source = "../../../modules/aws/postgresql"

  name   = local.name
  mode   = var.mode
  vpc_id = local.network["vpc/id"]

  allowed_cidr_blocks        = var.allow_private_subnets ? local.private_subnet_cidrs : []
  allowed_security_group_ids = var.allow_ecs_instances ? { ecs = local.platform["cluster/instance-security-group-id"] } : {}

  private_subnets         = local.private_subnets
  namespace_id            = try(local.platform["service-discovery/namespace/id"], null)
  namespace_name          = try(local.platform["service-discovery/namespace/name"], null)
  node_instance_type      = var.node_instance_type
  node_volume_size        = var.node_volume_size
  disable_api_termination = var.disable_api_termination
  snapshot_retention_days = var.snapshot_retention_days
  credentials_version     = var.credentials_version

  nlb_enabled           = local.patroni
  nlb_arn               = try(local.platform["load-balancers/network/arn"], null)
  nlb_dns_name          = try(local.platform["load-balancers/network/dns-name"], null)
  nlb_security_group_id = try(local.platform["load-balancers/network/security-group-id"], null)

  isolated_subnet_ids       = split(",", local.network["vpc/subnets/isolated/ids"])
  rds_instance_class        = var.rds_instance_class
  rds_engine_version        = var.rds_engine_version
  rds_allocated_storage     = var.rds_allocated_storage
  rds_max_allocated_storage = var.rds_max_allocated_storage
  rds_multi_az              = var.rds_multi_az
  rds_backup_retention_days = var.rds_backup_retention_days
  rds_deletion_protection   = var.rds_deletion_protection
  rds_db_name               = var.rds_db_name
  rds_performance_insights  = var.rds_performance_insights
}

# --- PostgreSQL contract -------------------------------------------------------------------------

module "contract" {
  source = "../../../modules/aws/ssm-contract"

  prefix = local.ssm_prefix

  string_parameters = {
    "mode"                   = module.postgresql.mode
    "host"                   = module.postgresql.host
    "port"                   = tostring(module.postgresql.port)
    "read-host"              = module.postgresql.read_host
    "read-port"              = tostring(module.postgresql.read_port)
    "credentials-secret-arn" = module.postgresql.credentials_secret_arn
    "security-group-id"      = module.postgresql.security_group_id
  }

  # Node lists only exist for EC2 modes (a StringList cannot be empty).
  string_list_parameters = local.ec2 ? {
    "nodes/dns-names"    = module.postgresql.node_dns_names
    "nodes/instance-ids" = module.postgresql.node_instance_ids
  } : {}
}
