# One stateful EC2 node: instance + separate encrypted gp3 data volume (outlives the instance) +
# optional Cloud Map A record. Shared building block for self-managed MongoDB, PostgreSQL and
# Redis. The engine itself is installed by configuration management (e.g. Ansible over SSM);
# user data only prepares the disk.

data "aws_partition" "current" {}

locals {
  register = var.namespace_id != null && var.service_name != null

  user_data = <<-EOT
    #!/bin/bash
    set -euo pipefail

    DEVICE="/dev/xvdb"
    MOUNT_POINT="/mnt/external"

    # The volume is attached after the instance starts: wait up to 5 minutes for it.
    for i in $(seq 1 150); do
      [ -b "$DEVICE" ] && break
      echo "Waiting for $DEVICE ($i/150)"
      sleep 2
    done
    [ -b "$DEVICE" ] || { echo "FATAL: $DEVICE not found"; exit 1; }

    # Format only when empty: a replaced instance re-attaches the existing data untouched.
    blkid "$DEVICE" >/dev/null 2>&1 || mkfs.xfs -f "$DEVICE"
    UUID="$(blkid -s UUID -o value "$DEVICE")"
    [ -n "$UUID" ] || { echo "FATAL: no UUID on $DEVICE"; exit 1; }

    mkdir -p "$MOUNT_POINT"
    grep -q "UUID=$UUID " /etc/fstab || echo "UUID=$UUID $MOUNT_POINT xfs defaults,nofail 0 2" >> /etc/fstab
    mountpoint -q "$MOUNT_POINT" || mount "$MOUNT_POINT"

    %{for d in var.data_directories~}
    mkdir -p "$MOUNT_POINT/${d.path}"
    chown ${d.owner} "$MOUNT_POINT/${d.path}"
    chmod ${d.mode} "$MOUNT_POINT/${d.path}"
    %{endfor~}

    # Ansible's aws_ssm connection matches command markers as whole lines; the OSC title sequences
    # AL2023 bash prints through PROMPT_COMMAND break that.
    echo 'unset PROMPT_COMMAND' >> /etc/bashrc
  EOT
}

data "aws_ssm_parameter" "ami" {
  name = var.ami_ssm_parameter
}

resource "aws_iam_role" "this" {
  name_prefix = substr("${var.name}-", 0, 38)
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

resource "aws_iam_role_policy_attachment" "ssm" {
  role       = aws_iam_role.this.name
  policy_arn = "arn:${data.aws_partition.current.partition}:iam::aws:policy/AmazonSSMManagedInstanceCore"
}

resource "aws_iam_instance_profile" "this" {
  name_prefix = substr("${var.name}-", 0, 38)
  role        = aws_iam_role.this.name

  tags = var.tags
}

resource "aws_instance" "this" {
  ami                     = data.aws_ssm_parameter.ami.insecure_value
  instance_type           = var.instance_type
  subnet_id               = var.subnet_id
  availability_zone       = var.availability_zone
  vpc_security_group_ids  = var.security_group_ids
  iam_instance_profile    = aws_iam_instance_profile.this.name
  disable_api_termination = var.disable_api_termination
  user_data               = local.user_data

  metadata_options {
    http_endpoint               = "enabled"
    http_tokens                 = "required"
    http_put_response_hop_limit = 1
  }

  root_block_device {
    volume_type = "gp3"
    volume_size = var.root_volume_size
    encrypted   = true
  }

  tags = merge(var.tags, { Name = var.name })

  lifecycle {
    # A new AMI or user data must never replace a database node by surprise. Roll nodes on purpose:
    #   terraform apply -replace='<address of this aws_instance>'
    ignore_changes = [ami, user_data]
  }
}

# The data outlives any instance. Deleting it takes an explicit change (remove prevent_destroy or a
# `removed` block), never a routine apply.
resource "aws_ebs_volume" "data" {
  availability_zone = var.availability_zone
  type              = "gp3"
  size              = var.data_volume_size
  iops              = var.data_volume_iops
  throughput        = var.data_volume_throughput
  encrypted         = true

  tags = merge(var.tags, var.volume_tags, { Name = "${var.name}-data" })

  lifecycle {
    prevent_destroy = true
  }
}

resource "aws_volume_attachment" "data" {
  device_name                    = "/dev/xvdb"
  volume_id                      = aws_ebs_volume.data.id
  instance_id                    = aws_instance.this.id
  stop_instance_before_detaching = true
}

resource "aws_service_discovery_service" "this" {
  count = local.register ? 1 : 0

  name = var.service_name

  dns_config {
    namespace_id   = var.namespace_id
    routing_policy = "MULTIVALUE"

    dns_records {
      type = "A"
      ttl  = var.dns_ttl
    }
  }

  tags = var.tags
}

resource "aws_service_discovery_instance" "this" {
  count = local.register ? 1 : 0

  instance_id = var.name
  service_id  = aws_service_discovery_service.this[0].id

  attributes = {
    AWS_INSTANCE_IPV4 = aws_instance.this.private_ip
  }
}
