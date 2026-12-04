# NAT instances (cheap alternative to NAT Gateway, same approach as CDK's NatInstanceProviderV2).
# One per AZ in local.nat_azs; private route tables without their own NAT use the first one.

locals {
  create_nat = var.nat_count > 0

  nat_user_data = <<-EOT
    #!/bin/bash
    set -euo pipefail
    dnf install -y iptables-services
    systemctl enable --now iptables
    echo "net.ipv4.ip_forward = 1" > /etc/sysctl.d/90-nat.conf
    sysctl -p /etc/sysctl.d/90-nat.conf
    IFACE="$(ip -o -4 route show to default | awk '{print $5}' | head -n1)"
    iptables -t nat -A POSTROUTING -o "$IFACE" -j MASQUERADE
    iptables -F FORWARD
    iptables-save > /etc/sysconfig/iptables
  EOT
}

data "aws_ssm_parameter" "nat_ami" {
  count = local.create_nat ? 1 : 0

  name = var.nat_ami_ssm_parameter
}

resource "aws_security_group" "nat" {
  count = local.create_nat ? 1 : 0

  name_prefix = "${var.name}-nat-"
  description = "NAT instances: all traffic from private subnets, all egress"
  vpc_id      = aws_vpc.this.id

  tags = merge(var.tags, { Name = "${var.name}-nat" })

  lifecycle {
    create_before_destroy = true
  }
}

resource "aws_vpc_security_group_ingress_rule" "nat_from_private" {
  for_each = local.create_nat ? local.subnets_by_tier.private : {}

  security_group_id = aws_security_group.nat[0].id
  description       = "All traffic from ${each.key} (the NAT only translates; each service SG controls its own egress)"
  cidr_ipv4         = each.value.cidr
  ip_protocol       = "-1"
}

# A NAT exists to reach the internet, so unrestricted egress is its job.
#trivy:ignore:AVD-AWS-0104
resource "aws_vpc_security_group_egress_rule" "nat_all" {
  count = local.create_nat ? 1 : 0

  security_group_id = aws_security_group.nat[0].id
  description       = "Internet egress for translated traffic"
  cidr_ipv4         = "0.0.0.0/0"
  ip_protocol       = "-1"
}

# Session Manager access instead of SSH keys or open ports.
resource "aws_iam_role" "nat" {
  count = local.create_nat ? 1 : 0

  name_prefix = "${var.name}-nat-"
  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Action    = "sts:AssumeRole"
      Principal = { Service = "ec2.amazonaws.com" }
    }]
  })

  tags = var.tags
}

resource "aws_iam_role_policy_attachment" "nat_ssm" {
  count = local.create_nat ? 1 : 0

  role       = aws_iam_role.nat[0].name
  policy_arn = "arn:${data.aws_partition.current.partition}:iam::aws:policy/AmazonSSMManagedInstanceCore"
}

resource "aws_iam_instance_profile" "nat" {
  count = local.create_nat ? 1 : 0

  name_prefix = "${var.name}-nat-"
  role        = aws_iam_role.nat[0].name

  tags = var.tags
}

resource "aws_instance" "nat" {
  for_each = toset(local.nat_azs)

  ami                         = data.aws_ssm_parameter.nat_ami[0].insecure_value
  instance_type               = var.nat_instance_type
  subnet_id                   = aws_subnet.this["public-${each.key}"].id
  vpc_security_group_ids      = [aws_security_group.nat[0].id]
  iam_instance_profile        = aws_iam_instance_profile.nat[0].name
  associate_public_ip_address = true
  source_dest_check           = false

  user_data                   = local.nat_user_data
  user_data_replace_on_change = true

  metadata_options {
    http_endpoint               = "enabled"
    http_tokens                 = "required"
    http_put_response_hop_limit = 1
  }

  root_block_device {
    volume_type = "gp3"
    encrypted   = true
  }

  tags = merge(var.tags, { Name = "${var.name}-nat-${each.key}" })

  lifecycle {
    # A new AMI must not silently replace the NAT (it cuts egress for the AZ). Roll it on purpose:
    #   terraform apply -replace='module.network.aws_instance.nat["<az>"]'
    ignore_changes = [ami]
  }
}

resource "aws_eip" "nat" {
  for_each = var.nat_use_eip ? toset(local.nat_azs) : toset([])

  domain = "vpc"

  tags = merge(var.tags, { Name = "${var.name}-nat-${each.key}" })
}

resource "aws_eip_association" "nat" {
  for_each = aws_eip.nat

  allocation_id = each.value.id
  instance_id   = aws_instance.nat[each.key].id
}
