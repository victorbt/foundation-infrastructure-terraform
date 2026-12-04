# `make tfvars-check`: plans this layer with every envs/aws/<scope>/20-network.tfvars against a mock
# provider, so a typo or an invalid value in a tfvars file fails before anyone runs a real plan.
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
  # Overrides the TU_ACCOUNT_ID placeholder of envs/aws/common.tfvars; everything else comes from -var-file.
  aws_account_id = "111111111111"
}

run "plans_with_the_scope_tfvars" {
  command = plan
}
