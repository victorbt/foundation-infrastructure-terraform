data "aws_region" "current" {}
data "aws_partition" "current" {}
data "aws_caller_identity" "current" {}

locals {
  tiers    = ["public", "private", "isolated"]
  az_count = length(var.azs)

  # Same allocation order as CDK's ec2.Vpc: tier by tier, AZ by AZ.
  # /16 with 2 AZs -> public .0/.1, private .2/.3, isolated .4/.5
  subnets = merge([
    for tier_index, tier in local.tiers : {
      for az_index, az in var.azs : "${tier}-${az}" => {
        tier = tier
        az   = az
        cidr = cidrsubnet(var.cidr_block, var.subnet_newbits, tier_index * local.az_count + az_index)
      }
    }
  ]...)

  subnets_by_tier = { for tier in local.tiers : tier => { for k, s in local.subnets : k => s if s.tier == tier } }

  nat_azs = slice(var.azs, 0, var.nat_count)

  # Each private AZ routes through its own NAT when it has one, otherwise through the first NAT.
  private_nat_az = var.nat_count == 0 ? {} : {
    for az in var.azs : az => (contains(local.nat_azs, az) ? az : local.nat_azs[0])
  }
}

resource "aws_vpc" "this" {
  cidr_block           = var.cidr_block
  enable_dns_support   = true
  enable_dns_hostnames = true

  tags = merge(var.tags, { Name = var.name })
}

# Equivalent of CDK's restrictDefaultSecurityGroup: the default SG keeps no rules, so nothing can
# rely on it by accident.
resource "aws_default_security_group" "this" {
  vpc_id = aws_vpc.this.id

  tags = merge(var.tags, { Name = "${var.name}-default-do-not-use" })
}

resource "aws_internet_gateway" "this" {
  vpc_id = aws_vpc.this.id

  tags = merge(var.tags, { Name = var.name })
}

# Public subnets do not auto-assign public IPs: only resources that ask for one (NAT, public load
# balancers) get it.
resource "aws_subnet" "this" {
  for_each = local.subnets

  vpc_id                  = aws_vpc.this.id
  availability_zone       = each.value.az
  cidr_block              = each.value.cidr
  map_public_ip_on_launch = false

  tags = merge(var.tags, {
    Name = "${var.name}-${each.key}"
    Tier = each.value.tier
  })
}

# --- Route tables -------------------------------------------------------------------------------

resource "aws_route_table" "public" {
  vpc_id = aws_vpc.this.id

  tags = merge(var.tags, { Name = "${var.name}-public" })
}

resource "aws_route" "public_internet" {
  route_table_id         = aws_route_table.public.id
  destination_cidr_block = "0.0.0.0/0"
  gateway_id             = aws_internet_gateway.this.id
}

resource "aws_route_table_association" "public" {
  for_each = local.subnets_by_tier.public

  subnet_id      = aws_subnet.this[each.key].id
  route_table_id = aws_route_table.public.id
}

resource "aws_route_table" "private" {
  for_each = toset(var.azs)

  vpc_id = aws_vpc.this.id

  tags = merge(var.tags, { Name = "${var.name}-private-${each.key}" })
}

resource "aws_route" "private_nat" {
  for_each = local.private_nat_az

  route_table_id         = aws_route_table.private[each.key].id
  destination_cidr_block = "0.0.0.0/0"
  network_interface_id   = aws_instance.nat[each.value].primary_network_interface_id
}

resource "aws_route_table_association" "private" {
  for_each = local.subnets_by_tier.private

  subnet_id      = aws_subnet.this[each.key].id
  route_table_id = aws_route_table.private[each.value.az].id
}

resource "aws_route_table" "isolated" {
  vpc_id = aws_vpc.this.id

  tags = merge(var.tags, { Name = "${var.name}-isolated" })
}

resource "aws_route_table_association" "isolated" {
  for_each = local.subnets_by_tier.isolated

  subnet_id      = aws_subnet.this[each.key].id
  route_table_id = aws_route_table.isolated.id
}

# --- Gateway endpoints (free; keep S3/DynamoDB traffic off the NAT) -------------------------------

resource "aws_vpc_endpoint" "gateway" {
  for_each = toset(var.gateway_endpoints)

  vpc_id            = aws_vpc.this.id
  service_name      = "com.amazonaws.${data.aws_region.current.region}.${each.key}"
  vpc_endpoint_type = "Gateway"
  route_table_ids = concat(
    [aws_route_table.public.id],
    [for az in var.azs : aws_route_table.private[az].id],
    [aws_route_table.isolated.id],
  )

  tags = merge(var.tags, { Name = "${var.name}-${each.key}" })
}
