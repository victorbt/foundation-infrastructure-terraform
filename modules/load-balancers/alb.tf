# Shared ALB. Default actions answer 404; application layers add host/path listener rules on top
# (the platform owns the ALB, services own their rules).

locals {
  https_enabled = var.enable_https

  alb_ingress_ports = local.https_enabled ? [80, 443] : [80]
  alb_ingress = {
    for pair in setproduct(local.alb_ingress_ports, var.alb_ingress_cidrs) : "${pair[0]}-${pair[1]}" => {
      port = pair[0]
      cidr = pair[1]
    }
  }
}

resource "aws_security_group" "alb" {
  name_prefix = "${var.name}-alb-"
  description = "Application Load Balancer of ${var.name}"
  vpc_id      = var.vpc_id

  tags = merge(var.tags, { Name = "${var.name}-alb" })

  lifecycle {
    create_before_destroy = true
  }
}

# Internet-facing ALB: accepting HTTP(S) from anywhere is its purpose (restrict alb_ingress_cidrs otherwise).
resource "aws_vpc_security_group_ingress_rule" "alb" {
  for_each = local.alb_ingress

  security_group_id = aws_security_group.alb.id
  description       = "HTTP${each.value.port == 443 ? "S" : ""} from ${each.value.cidr}"
  cidr_ipv4         = each.value.cidr
  from_port         = each.value.port
  to_port           = each.value.port
  ip_protocol       = "tcp"
}

resource "aws_vpc_security_group_egress_rule" "alb_to_vpc" {
  security_group_id = aws_security_group.alb.id
  description       = "To targets inside the VPC only"
  cidr_ipv4         = var.vpc_cidr_block
  ip_protocol       = "tcp"
  from_port         = 0
  to_port           = 65535
}

# Public entry point of the platform by design; set alb_internal = true for private-only setups.
#trivy:ignore:AVD-AWS-0053
resource "aws_lb" "alb" {
  name               = substr("${var.name}-alb", 0, 32)
  load_balancer_type = "application"
  internal           = var.alb_internal
  security_groups    = [aws_security_group.alb.id]
  subnets            = var.alb_internal ? var.private_subnet_ids : var.public_subnet_ids

  drop_invalid_header_fields = true
  preserve_host_header       = true
  idle_timeout               = var.alb_idle_timeout
  enable_deletion_protection = var.alb_deletion_protection

  tags = merge(var.tags, { Name = "${var.name}-alb" })
}

resource "aws_lb_listener" "https" {
  count = local.https_enabled ? 1 : 0

  load_balancer_arn = aws_lb.alb.arn
  port              = 443
  protocol          = "HTTPS"
  ssl_policy        = var.ssl_policy
  certificate_arn   = var.certificate_arn

  default_action {
    type = "fixed-response"

    fixed_response {
      content_type = "text/plain"
      status_code  = "404"
    }
  }
}

resource "aws_lb_listener" "http_redirect" {
  count = local.https_enabled ? 1 : 0

  load_balancer_arn = aws_lb.alb.arn
  port              = 80
  protocol          = "HTTP"

  default_action {
    type = "redirect"

    redirect {
      protocol    = "HTTPS"
      port        = "443"
      status_code = "HTTP_301"
    }
  }
}

# Only when there is no certificate yet (development/sandbox without a domain).
#trivy:ignore:AVD-AWS-0054
resource "aws_lb_listener" "http_only" {
  count = local.https_enabled ? 0 : 1

  load_balancer_arn = aws_lb.alb.arn
  port              = 80
  protocol          = "HTTP"

  default_action {
    type = "fixed-response"

    fixed_response {
      content_type = "text/plain"
      status_code  = "404"
    }
  }
}
