# Optional NLB with a security group (only the ports in nlb_ingress get in). Listeners and target
# groups belong to the layers that own the targets (e.g. a database layer adds 5432/5433).

locals {
  nlb_ingress = var.nlb_enabled ? merge([
    for r in var.nlb_ingress : {
      for cidr in r.cidr_blocks : "${r.protocol}-${r.port}-${cidr}" => {
        port        = r.port
        protocol    = r.protocol
        cidr        = cidr
        description = coalesce(r.description, "${upper(r.protocol)} ${r.port} from ${cidr}")
      }
    }
  ]...) : {}
}

resource "aws_security_group" "nlb" {
  count = var.nlb_enabled ? 1 : 0

  name_prefix = "${var.name}-nlb-"
  description = "Network Load Balancer of ${var.name}"
  vpc_id      = var.vpc_id

  tags = merge(var.tags, { Name = "${var.name}-nlb" })

  lifecycle {
    create_before_destroy = true
  }
}

# Sources are explicit per port; a public CIDR here is a deliberate choice (e.g. UDP STUN for a VPN).
resource "aws_vpc_security_group_ingress_rule" "nlb" {
  for_each = local.nlb_ingress

  security_group_id = aws_security_group.nlb[0].id
  description       = each.value.description
  cidr_ipv4         = each.value.cidr
  from_port         = each.value.port
  to_port           = each.value.port
  ip_protocol       = each.value.protocol
}

resource "aws_vpc_security_group_egress_rule" "nlb_to_vpc" {
  count = var.nlb_enabled ? 1 : 0

  security_group_id = aws_security_group.nlb[0].id
  description       = "To targets inside the VPC only"
  cidr_ipv4         = var.vpc_cidr_block
  ip_protocol       = "-1"
}

#trivy:ignore:AVD-AWS-0053
resource "aws_lb" "nlb" {
  count = var.nlb_enabled ? 1 : 0

  name               = substr("${var.name}-nlb", 0, 32)
  load_balancer_type = "network"
  internal           = var.nlb_internal
  security_groups    = [aws_security_group.nlb[0].id]
  subnets            = var.nlb_internal ? var.private_subnet_ids : var.public_subnet_ids

  enable_cross_zone_load_balancing = true

  tags = merge(var.tags, { Name = "${var.name}-nlb" })
}
