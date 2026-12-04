# 30-platform: shared entry point and compute of one scope: certificate, ALB/NLB, ECS cluster on
# EC2 + Fargate, Cloud Map and optional WAF.
#
# Reads the network from the 20-network SSM contract and publishes its own contract under
# /<project>/<scope>/platform/... for the data and application layers.

locals {
  name           = "${var.project}-${var.scope}"
  network_prefix = "/${var.project}/${var.scope}/network"
  ssm_prefix     = "/${var.project}/${var.scope}/platform"

  https          = var.domain_name != null
  namespace_name = coalesce(var.namespace_name, "${var.scope}.${var.project}.internal")
}

# --- Network contract (20-network) -------------------------------------------------------------

data "aws_ssm_parameter" "network" {
  for_each = toset([
    "vpc/id",
    "vpc/cidr-block",
    "vpc/subnets/public/ids",
    "vpc/subnets/private/ids",
    "vpc/subnets/private/ipv4-cidr-blocks",
  ])

  name = "${local.network_prefix}/${each.key}"
}

locals {
  network = { for k, p in data.aws_ssm_parameter.network : k => p.insecure_value }

  vpc_id               = local.network["vpc/id"]
  vpc_cidr_block       = local.network["vpc/cidr-block"]
  public_subnet_ids    = split(",", local.network["vpc/subnets/public/ids"])
  private_subnet_ids   = split(",", local.network["vpc/subnets/private/ids"])
  private_subnet_cidrs = split(",", local.network["vpc/subnets/private/ipv4-cidr-blocks"])

  instance_subnet_ids = var.instance_az_count == null ? local.private_subnet_ids : slice(local.private_subnet_ids, 0, var.instance_az_count)

  nlb_ingress = [
    for r in var.nlb_ingress : {
      port        = r.port
      protocol    = r.protocol
      description = r.description
      cidr_blocks = distinct(concat(r.cidr_blocks, r.from_private_subnets ? local.private_subnet_cidrs : []))
    }
  ]
}

# --- Certificate (only with a domain) ----------------------------------------------------------

data "aws_route53_zone" "this" {
  count = local.https ? 1 : 0

  name         = var.hosted_zone_name
  private_zone = false
}

module "certificate" {
  source = "../../../modules/aws/acm-certificate"
  count  = local.https ? 1 : 0

  domain_name               = "*.${var.domain_name}"
  subject_alternative_names = [var.domain_name]
  zone_id                   = data.aws_route53_zone.this[0].zone_id
}

# --- Load balancers, cluster, WAF --------------------------------------------------------------

module "load_balancers" {
  source = "../../../modules/aws/load-balancers"

  name               = local.name
  vpc_id             = local.vpc_id
  vpc_cidr_block     = local.vpc_cidr_block
  public_subnet_ids  = local.public_subnet_ids
  private_subnet_ids = local.private_subnet_ids

  alb_ingress_cidrs       = var.alb_ingress_cidrs
  alb_idle_timeout        = var.alb_idle_timeout
  alb_deletion_protection = var.alb_deletion_protection
  enable_https            = local.https
  certificate_arn         = local.https ? module.certificate[0].arn : null

  nlb_enabled  = var.nlb_enabled
  nlb_internal = var.nlb_internal
  nlb_ingress  = local.nlb_ingress
}

module "cluster" {
  source = "../../../modules/aws/ecs-cluster"

  name                  = local.name
  vpc_id                = local.vpc_id
  instance_subnet_ids   = local.instance_subnet_ids
  namespace_name        = local.namespace_name
  container_insights    = var.container_insights
  instance_type         = var.instance_type
  min_size              = var.min_size
  max_size              = var.max_size
  target_capacity       = var.target_capacity
  protect_from_scale_in = var.protect_from_scale_in
  detailed_monitoring   = var.detailed_monitoring

  ingress_security_group_ids = merge(
    { alb = module.load_balancers.alb_security_group_id },
    var.nlb_enabled ? { nlb = module.load_balancers.nlb_security_group_id } : {},
  )
}

module "waf" {
  source = "../../../modules/aws/waf"
  count  = var.waf_enabled ? 1 : 0

  name                     = local.name
  resource_arn             = module.load_balancers.alb_arn
  rate_limit               = var.waf_rate_limit
  managed_rules_count_only = var.waf_count_only
}

# --- Platform contract -------------------------------------------------------------------------

module "contract" {
  source = "../../../modules/aws/ssm-contract"

  prefix = local.ssm_prefix

  string_parameters = merge(
    {
      "load-balancers/application/arn"                      = module.load_balancers.alb_arn
      "load-balancers/application/arn-suffix"               = module.load_balancers.alb_arn_suffix
      "load-balancers/application/dns-name"                 = module.load_balancers.alb_dns_name
      "load-balancers/application/canonical-hosted-zone-id" = module.load_balancers.alb_zone_id
      "load-balancers/application/security-group-id"        = module.load_balancers.alb_security_group_id

      "cluster/arn"                        = module.cluster.cluster_arn
      "cluster/name"                       = module.cluster.cluster_name
      "cluster/capacity-provider/name"     = module.cluster.capacity_provider_name
      "cluster/autoscaling-group/name"     = module.cluster.autoscaling_group_name
      "cluster/instance-security-group-id" = module.cluster.instance_security_group_id

      "service-discovery/namespace/id"   = module.cluster.namespace_id
      "service-discovery/namespace/arn"  = module.cluster.namespace_arn
      "service-discovery/namespace/name" = module.cluster.namespace_name
    },
    {
      for listener, arn in module.load_balancers.alb_listener_arns :
      "load-balancers/application/listeners/${listener}/arn" => arn
    },
    var.nlb_enabled ? {
      "load-balancers/network/arn"                      = module.load_balancers.nlb_arn
      "load-balancers/network/arn-suffix"               = module.load_balancers.nlb_arn_suffix
      "load-balancers/network/dns-name"                 = module.load_balancers.nlb_dns_name
      "load-balancers/network/canonical-hosted-zone-id" = module.load_balancers.nlb_zone_id
      "load-balancers/network/security-group-id"        = module.load_balancers.nlb_security_group_id
    } : {},
    local.https ? {
      "certificate/arn" = module.certificate[0].arn
      "domain-name"     = var.domain_name
    } : {},
    var.waf_enabled ? {
      "waf/web-acl-arn" = module.waf[0].web_acl_arn
    } : {},
  )
}
