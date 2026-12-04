mock_provider "aws" {
  override_during = plan

  mock_data "aws_partition" {
    defaults = { partition = "aws" }
  }

  mock_resource "aws_db_instance" {
    defaults = {
      address = "foundation-production-postgresql.abc.mx-central-1.rds.amazonaws.com"
      master_user_secret = [{
        secret_arn    = "arn:aws:secretsmanager:mx-central-1:111111111111:secret:rds!db-abc"
        kms_key_id    = "alias/aws/secretsmanager"
        secret_status = "active"
      }]
    }
  }
}

variables {
  name   = "foundation-staging"
  vpc_id = "vpc-123"
  private_subnets = [
    { id = "subnet-a", availability_zone = "mx-central-1a" },
    { id = "subnet-b", availability_zone = "mx-central-1b" },
    { id = "subnet-c", availability_zone = "mx-central-1c" },
  ]
  isolated_subnet_ids        = ["subnet-iso-a", "subnet-iso-b", "subnet-iso-c"]
  namespace_id               = "ns-123"
  namespace_name             = "staging.foundation.internal"
  allowed_cidr_blocks        = ["10.2.3.0/24", "10.2.4.0/24", "10.2.5.0/24"]
  allowed_security_group_ids = { ecs = "sg-ecs" }
}

run "standalone_is_one_node_named_postgresql" {
  command = plan

  variables {
    mode = "standalone"
  }

  assert {
    condition     = length(module.node) == 1 && output.host == "postgresql.staging.foundation.internal" && output.port == 5432
    error_message = "standalone = one node reachable at postgresql.<namespace>:5432."
  }

  assert {
    condition     = length(aws_secretsmanager_secret.credentials) == 1 && length(aws_db_instance.this) == 0 && length(aws_lb_target_group.patroni) == 0
    error_message = "standalone stores its own credentials secret and creates no RDS or NLB targets."
  }

  assert {
    condition     = aws_secretsmanager_secret_version.credentials[0].secret_string_wo_version == 1
    error_message = "The password is sent write-only, versioned by credentials_version."
  }

  assert {
    condition     = length(module.snapshots) == 1 && length(aws_vpc_security_group_ingress_rule.clients_cidr) == 3 && length(aws_vpc_security_group_ingress_rule.clients_sg) == 1
    error_message = "Daily snapshots on, and 5432 open to the given CIDRs and security groups."
  }
}

run "patroni_is_one_node_per_az_behind_the_nlb" {
  command = plan

  variables {
    mode                  = "patroni"
    nlb_enabled           = true
    nlb_arn               = "arn:aws:elasticloadbalancing:mx-central-1:111111111111:loadbalancer/net/foundation-staging-nlb/abc"
    nlb_dns_name          = "foundation-staging-nlb-abc.elb.mx-central-1.amazonaws.com"
    nlb_security_group_id = "sg-nlb"
  }

  assert {
    condition     = output.node_dns_names == ["postgresql-a.staging.foundation.internal", "postgresql-b.staging.foundation.internal", "postgresql-c.staging.foundation.internal"]
    error_message = "patroni = one node per AZ, named postgresql-<az letter>."
  }

  assert {
    condition     = aws_lb_target_group.patroni["write"].health_check[0].path == "/primary" && aws_lb_target_group.patroni["read"].health_check[0].path == "/replica" && aws_lb_target_group.patroni["write"].health_check[0].port == "8008"
    error_message = "Write targets only the primary and read only replicas, through the Patroni REST API."
  }

  assert {
    condition     = aws_lb_listener.patroni["write"].port == 5432 && aws_lb_listener.patroni["read"].port == 5433 && length(aws_lb_target_group_attachment.patroni) == 6
    error_message = "NLB 5432 -> write, 5433 -> read, every node attached to both."
  }

  assert {
    condition     = output.host == "foundation-staging-nlb-abc.elb.mx-central-1.amazonaws.com" && output.read_port == 5433
    error_message = "Clients use the NLB: 5432 for writes, 5433 for reads."
  }

  assert {
    condition     = length(aws_vpc_security_group_ingress_rule.cluster) == 4 && length(aws_vpc_security_group_ingress_rule.nlb) == 2
    error_message = "Nodes talk to each other (5432, 8008, 2379, 2380) and the NLB reaches 5432 and 8008."
  }
}

run "rds_uses_isolated_subnets_and_managed_password" {
  command = plan

  variables {
    name                  = "foundation-production"
    mode                  = "rds"
    rds_allocated_storage = 100
  }

  assert {
    condition     = aws_db_instance.this[0].manage_master_user_password && aws_db_instance.this[0].storage_encrypted && aws_db_instance.this[0].storage_type == "gp3" && !aws_db_instance.this[0].publicly_accessible
    error_message = "RDS must be private, encrypted gp3 with an RDS-managed password."
  }

  assert {
    condition     = aws_db_subnet_group.this[0].subnet_ids == toset(["subnet-iso-a", "subnet-iso-b", "subnet-iso-c"])
    error_message = "RDS lives in the isolated subnets (no route to the internet)."
  }

  assert {
    condition     = aws_db_parameter_group.this[0].family == "postgres17" && contains([for p in aws_db_parameter_group.this[0].parameter : "${p.name}=${p.value}"], "rds.force_ssl=1")
    error_message = "Parameter group must match the major version and force TLS."
  }

  assert {
    condition     = length(module.node) == 0 && length(aws_secretsmanager_secret.credentials) == 0 && length(aws_vpc_security_group_egress_rule.nodes) == 0
    error_message = "RDS mode creates no EC2 nodes, no own secret and no egress."
  }

  assert {
    condition     = output.credentials_secret_arn == "arn:aws:secretsmanager:mx-central-1:111111111111:secret:rds!db-abc" && output.node_dns_names == []
    error_message = "The contract points at the RDS-managed secret."
  }
}

run "patroni_needs_three_azs" {
  command = plan

  variables {
    mode                  = "patroni"
    nlb_enabled           = true
    nlb_arn               = "arn:aws:elasticloadbalancing:mx-central-1:111111111111:loadbalancer/net/x/abc"
    nlb_dns_name          = "x-abc.elb.mx-central-1.amazonaws.com"
    nlb_security_group_id = "sg-nlb"
    private_subnets       = [{ id = "subnet-a", availability_zone = "mx-central-1a" }, { id = "subnet-b", availability_zone = "mx-central-1b" }]
  }

  expect_failures = [var.private_subnets]
}

run "nlb_needs_its_security_group" {
  command = plan

  variables {
    mode         = "patroni"
    nlb_enabled  = true
    nlb_arn      = "arn:aws:elasticloadbalancing:mx-central-1:111111111111:loadbalancer/net/x/abc"
    nlb_dns_name = "x-abc.elb.mx-central-1.amazonaws.com"
  }

  expect_failures = [var.nlb_security_group_id]
}

run "patroni_needs_the_nlb" {
  command = plan

  variables {
    mode = "patroni"
  }

  expect_failures = [var.nlb_enabled]
}

run "rds_needs_two_isolated_subnets" {
  command = plan

  variables {
    mode                = "rds"
    isolated_subnet_ids = ["subnet-iso-a"]
  }

  expect_failures = [var.isolated_subnet_ids]
}
