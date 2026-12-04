mock_provider "aws" {
  override_during = plan

  mock_data "aws_partition" {
    defaults = { partition = "aws" }
  }

  mock_data "aws_region" {
    defaults = { region = "mx-central-1" }
  }

  mock_data "aws_caller_identity" {
    defaults = { account_id = "111111111111" }
  }
}

variables {
  name       = "foundation-development"
  cidr_block = "10.3.0.0/16"
  azs        = ["mx-central-1a", "mx-central-1b"]
  nat_count  = 1
}

run "allocates_subnets_like_cdk" {
  command = plan

  assert {
    condition = output.subnet_cidr_blocks == {
      public   = ["10.3.0.0/24", "10.3.1.0/24"]
      private  = ["10.3.2.0/24", "10.3.3.0/24"]
      isolated = ["10.3.4.0/24", "10.3.5.0/24"]
    }
    error_message = "Subnets must be allocated tier by tier, AZ by AZ (same layout as CDK ec2.Vpc)."
  }

  assert {
    condition     = alltrue([for s in aws_subnet.this : s.map_public_ip_on_launch == false])
    error_message = "No subnet may auto-assign public IPs."
  }
}

run "single_nat_is_shared_by_every_private_az" {
  # apply (against the mock) so route table IDs are known
  command = apply

  assert {
    condition     = length(aws_instance.nat) == 1 && output.private_nat_routes == tomap({ "mx-central-1a" = "mx-central-1a", "mx-central-1b" = "mx-central-1a" })
    error_message = "With nat_count = 1 both private AZs must route through the NAT in the first AZ."
  }

  assert {
    condition     = aws_instance.nat["mx-central-1a"].source_dest_check == false && aws_instance.nat["mx-central-1a"].metadata_options[0].http_tokens == "required"
    error_message = "NAT must disable source/dest check and require IMDSv2."
  }

  assert {
    condition     = length(aws_vpc_endpoint.gateway["s3"].route_table_ids) == 4
    error_message = "Gateway endpoints must attach to public, every private and the isolated route table."
  }
}

run "one_nat_per_az_with_elastic_ips" {
  command = plan

  variables {
    name        = "foundation-production"
    cidr_block  = "10.1.0.0/16"
    azs         = ["mx-central-1a", "mx-central-1b", "mx-central-1c"]
    nat_count   = 3
    nat_use_eip = true
  }

  assert {
    condition     = output.private_nat_routes == tomap({ "mx-central-1a" = "mx-central-1a", "mx-central-1b" = "mx-central-1b", "mx-central-1c" = "mx-central-1c" })
    error_message = "With one NAT per AZ every private AZ must use its own NAT."
  }

  assert {
    condition     = length(aws_eip.nat) == 3 && length(aws_eip_association.nat) == 3
    error_message = "Each NAT must get an Elastic IP."
  }

  assert {
    condition     = output.subnet_cidr_blocks.isolated == ["10.1.6.0/24", "10.1.7.0/24", "10.1.8.0/24"]
    error_message = "With 3 AZs isolated subnets start at the 7th /24."
  }
}

run "no_nat_means_no_private_egress" {
  command = plan

  variables {
    nat_count = 0
  }

  assert {
    condition     = length(aws_instance.nat) == 0 && length(aws_route.private_nat) == 0 && length(aws_security_group.nat) == 0
    error_message = "nat_count = 0 must not create NAT instances, routes or security groups."
  }
}

run "flow_logs_are_optional" {
  command = plan

  variables {
    enable_flow_logs = true
  }

  assert {
    condition     = length(aws_flow_log.this) == 1 && aws_cloudwatch_log_group.flow_logs[0].retention_in_days == 30
    error_message = "enable_flow_logs must create one flow log with the configured retention."
  }
}

run "rejects_more_nats_than_azs" {
  command = plan

  variables {
    nat_count = 3
  }

  expect_failures = [var.nat_count]
}
