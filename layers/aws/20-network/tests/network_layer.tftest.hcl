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
  scope          = "development"
  layer          = "20-network"
  project        = "foundation"
  aws_region     = "mx-central-1"
  aws_account_id = "111111111111"
  cidr_block     = "10.3.0.0/16"
  azs            = ["mx-central-1a", "mx-central-1b"]
}

run "publishes_the_network_contract" {
  command = plan

  assert {
    condition     = output.ssm_parameters["vpc/id"] == "/foundation/development/network/vpc/id"
    error_message = "The VPC ID must be published at /<project>/<scope>/network/vpc/id."
  }

  assert {
    condition     = output.ssm_parameters["vpc/subnets/private/ids"] == "/foundation/development/network/vpc/subnets/private/ids"
    error_message = "Private subnet IDs must be published per tier."
  }

  # 3 strings (id, arn, cidr) + AZs + 3 tiers x (ids, cidrs, route tables)
  assert {
    condition     = length(output.ssm_parameters) == 13
    error_message = "The network contract must have exactly 13 parameters; update consumers if this changes."
  }
}

run "names_resources_after_project_and_scope" {
  command = plan

  assert {
    condition     = module.network.vpc_cidr_block == "10.3.0.0/16"
    error_message = "The layer must pass the scope CIDR to the module."
  }
}
