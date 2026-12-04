# PostgreSQL in one of three shapes behind the same contract (host, port, read host/port, secret):
#   standalone  1 EC2 node, Cloud Map name postgresql.<namespace>
#   patroni     1 EC2 node per AZ (postgresql-a/b/c), NLB 5432 -> primary, 5433 -> replicas
#               (target health comes from the Patroni REST API on 8008: /primary, /replica)
#   rds         Amazon RDS, password managed by RDS in Secrets Manager
#
# EC2 modes only prepare nodes and credentials; the engine (PostgreSQL / Patroni + etcd) is installed
# by configuration management, reading the password from the credentials secret.

locals {
  base = "${var.name}-postgresql"
  ec2  = var.mode != "rds"
  port = 5432

  node_subnets = var.mode == "standalone" ? slice(var.private_subnets, 0, 1) : (var.mode == "patroni" ? var.private_subnets : [])

  # Keyed by AZ letter: a, b, c.
  nodes = { for s in local.node_subnets : substr(s.availability_zone, -1, 1) => s }

  patroni_nlb = var.mode == "patroni" && var.nlb_enabled
}

# --- Security group ------------------------------------------------------------------------------

resource "aws_security_group" "this" {
  name_prefix = "${local.base}-"
  description = "PostgreSQL (${var.mode}) of ${var.name}"
  vpc_id      = var.vpc_id

  tags = merge(var.tags, { Name = local.base })

  lifecycle {
    create_before_destroy = true
  }
}

resource "aws_vpc_security_group_ingress_rule" "clients_cidr" {
  for_each = toset(var.allowed_cidr_blocks)

  security_group_id = aws_security_group.this.id
  description       = "PostgreSQL clients from ${each.value}"
  cidr_ipv4         = each.value
  ip_protocol       = "tcp"
  from_port         = local.port
  to_port           = local.port
}

resource "aws_vpc_security_group_ingress_rule" "clients_sg" {
  for_each = var.allowed_security_group_ids

  security_group_id            = aws_security_group.this.id
  description                  = "PostgreSQL clients (${each.key})"
  referenced_security_group_id = each.value
  ip_protocol                  = "tcp"
  from_port                    = local.port
  to_port                      = local.port
}

resource "aws_vpc_security_group_ingress_rule" "cluster" {
  for_each = var.mode == "patroni" ? { postgresql = 5432, patroni-api = 8008, etcd-client = 2379, etcd-peer = 2380 } : {}

  security_group_id            = aws_security_group.this.id
  description                  = "Between cluster nodes: ${each.key}"
  referenced_security_group_id = aws_security_group.this.id
  ip_protocol                  = "tcp"
  from_port                    = each.value
  to_port                      = each.value
}

resource "aws_vpc_security_group_ingress_rule" "nlb" {
  for_each = local.patroni_nlb ? { postgresql = 5432, patroni-api = 8008 } : {}

  security_group_id            = aws_security_group.this.id
  description                  = "NLB traffic and health checks: ${each.key}"
  referenced_security_group_id = var.nlb_security_group_id
  ip_protocol                  = "tcp"
  from_port                    = each.value
  to_port                      = each.value
}

# EC2 nodes install packages and pull images through the NAT. RDS gets no egress at all.
#trivy:ignore:AVD-AWS-0104
resource "aws_vpc_security_group_egress_rule" "nodes" {
  count = local.ec2 ? 1 : 0

  security_group_id = aws_security_group.this.id
  description       = "Packages, images and AWS APIs"
  cidr_ipv4         = "0.0.0.0/0"
  ip_protocol       = "-1"
}

# --- EC2 nodes -----------------------------------------------------------------------------------

module "node" {
  source   = "../stateful-node"
  for_each = local.nodes

  name                    = var.mode == "standalone" ? local.base : "${local.base}-${each.key}"
  subnet_id               = each.value.id
  availability_zone       = each.value.availability_zone
  security_group_ids      = [aws_security_group.this.id]
  instance_type           = var.node_instance_type
  ami_ssm_parameter       = var.node_ami_ssm_parameter
  data_volume_size        = var.node_volume_size
  disable_api_termination = var.disable_api_termination

  # The official postgres image runs as uid 999.
  data_directories = concat(
    [{ path = "postgresql", owner = "999:999", mode = "700" }],
    var.mode == "patroni" ? [{ path = "etcd", owner = "root:root", mode = "700" }] : [],
  )

  namespace_id   = var.namespace_id
  namespace_name = var.namespace_name
  service_name   = var.mode == "standalone" ? "postgresql" : "postgresql-${each.key}"

  volume_tags = var.snapshot_retention_days > 0 ? { SnapshotPolicy = local.base } : {}
  tags        = var.tags
}

module "snapshots" {
  source = "../ebs-snapshot-policy"
  count  = local.ec2 && var.snapshot_retention_days > 0 ? 1 : 0

  name           = local.base
  target_tags    = { SnapshotPolicy = local.base }
  retention_days = var.snapshot_retention_days
  tags           = var.tags
}

# Superuser password: generated as an ephemeral value and sent write-only, so it never lands in the
# Terraform state or plan. Bump credentials_version to rotate.
ephemeral "random_password" "master" {
  count = local.ec2 ? 1 : 0

  length  = 32
  special = false
}

resource "aws_secretsmanager_secret" "credentials" {
  count = local.ec2 ? 1 : 0

  name_prefix             = "${local.base}-credentials-"
  description             = "PostgreSQL superuser of ${local.base} (generated by Terraform, not stored in state)"
  recovery_window_in_days = 7

  tags = var.tags
}

resource "aws_secretsmanager_secret_version" "credentials" {
  count = local.ec2 ? 1 : 0

  secret_id = aws_secretsmanager_secret.credentials[0].id
  secret_string_wo = jsonencode({
    engine   = "postgres"
    username = var.master_username
    password = ephemeral.random_password.master[0].result
  })
  secret_string_wo_version = var.credentials_version
}

# --- Patroni behind the NLB ----------------------------------------------------------------------

locals {
  patroni_target_groups = local.patroni_nlb ? {
    write = { listener_port = 5432, health_path = "/primary" }
    read  = { listener_port = 5433, health_path = "/replica" }
  } : {}

  patroni_attachments = {
    for pair in setproduct(keys(local.patroni_target_groups), keys(local.nodes)) :
    "${pair[0]}-${pair[1]}" => { target_group = pair[0], node = pair[1] }
  }
}

resource "aws_lb_target_group" "patroni" {
  for_each = local.patroni_target_groups

  name        = "${substr(local.base, 0, 25)}-${each.key}"
  port        = local.port
  protocol    = "TCP"
  target_type = "instance"
  vpc_id      = var.vpc_id

  # Close connections to a node that stops being primary so clients reconnect to the new one.
  deregistration_delay   = 10
  connection_termination = true

  health_check {
    protocol            = "HTTP"
    port                = "8008"
    path                = each.value.health_path
    matcher             = "200"
    interval            = 5
    timeout             = 4
    healthy_threshold   = 2
    unhealthy_threshold = 2
  }

  tags = merge(var.tags, { Name = "${local.base}-${each.key}" })
}

resource "aws_lb_target_group_attachment" "patroni" {
  for_each = local.patroni_attachments

  target_group_arn = aws_lb_target_group.patroni[each.value.target_group].arn
  target_id        = module.node[each.value.node].instance_id
  port             = local.port
}

resource "aws_lb_listener" "patroni" {
  for_each = local.patroni_target_groups

  load_balancer_arn = var.nlb_arn
  port              = each.value.listener_port
  protocol          = "TCP"

  default_action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.patroni[each.key].arn
  }

  tags = var.tags
}

# --- RDS -----------------------------------------------------------------------------------------

resource "aws_db_subnet_group" "this" {
  count = var.mode == "rds" ? 1 : 0

  name_prefix = "${local.base}-"
  description = "Isolated subnets of ${local.base}"
  subnet_ids  = var.isolated_subnet_ids

  tags = var.tags
}

resource "aws_db_parameter_group" "this" {
  count = var.mode == "rds" ? 1 : 0

  name_prefix = "${local.base}-"
  family      = "postgres${split(".", var.rds_engine_version)[0]}"
  description = "Parameters of ${local.base}"

  dynamic "parameter" {
    for_each = merge(
      {
        "rds.force_ssl"              = "1"
        "log_min_duration_statement" = "1000"
      },
      var.rds_parameters,
    )

    content {
      name         = parameter.key
      value        = parameter.value
      apply_method = "pending-reboot"
    }
  }

  tags = var.tags

  lifecycle {
    create_before_destroy = true
  }
}

resource "aws_db_instance" "this" {
  count = var.mode == "rds" ? 1 : 0

  identifier     = local.base
  engine         = "postgres"
  engine_version = var.rds_engine_version
  instance_class = var.rds_instance_class

  allocated_storage     = var.rds_allocated_storage
  max_allocated_storage = var.rds_max_allocated_storage
  storage_type          = "gp3"
  storage_encrypted     = true

  db_name                     = var.rds_db_name
  username                    = var.master_username
  manage_master_user_password = true
  port                        = local.port

  db_subnet_group_name   = aws_db_subnet_group.this[0].name
  vpc_security_group_ids = [aws_security_group.this.id]
  parameter_group_name   = aws_db_parameter_group.this[0].name
  publicly_accessible    = false

  multi_az                = var.rds_multi_az
  backup_retention_period = var.rds_backup_retention_days
  backup_window           = var.rds_backup_window
  maintenance_window      = var.rds_maintenance_window
  copy_tags_to_snapshot   = true

  deletion_protection       = var.rds_deletion_protection
  skip_final_snapshot       = false
  final_snapshot_identifier = "${local.base}-final"

  auto_minor_version_upgrade          = true
  allow_major_version_upgrade         = false
  iam_database_authentication_enabled = true
  enabled_cloudwatch_logs_exports     = ["postgresql", "upgrade"]
  performance_insights_enabled        = var.rds_performance_insights

  tags = merge(var.tags, { Name = local.base })

  lifecycle {
    prevent_destroy = true
  }
}
