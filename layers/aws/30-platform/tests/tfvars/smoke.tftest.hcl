# `make tfvars-check`: plans this layer with every envs/aws/<scope>/30-platform.tfvars against a mock
# provider and a fake 20-network contract.
mock_provider "aws" {
  override_during = plan

  mock_data "aws_partition" {
    defaults = { partition = "aws" }
  }

  mock_data "aws_route53_zone" {
    defaults = { zone_id = "Z0000000000000000000" }
  }
}

override_data {
  target = data.aws_ssm_parameter.network["vpc/id"]
  values = { insecure_value = "vpc-123" }
}

override_data {
  target = data.aws_ssm_parameter.network["vpc/cidr-block"]
  values = { insecure_value = "10.9.0.0/16" }
}

override_data {
  target = data.aws_ssm_parameter.network["vpc/subnets/public/ids"]
  values = { insecure_value = "subnet-pub-a,subnet-pub-b,subnet-pub-c" }
}

override_data {
  target = data.aws_ssm_parameter.network["vpc/subnets/private/ids"]
  values = { insecure_value = "subnet-prv-a,subnet-prv-b,subnet-prv-c" }
}

override_data {
  target = data.aws_ssm_parameter.network["vpc/subnets/private/ipv4-cidr-blocks"]
  values = { insecure_value = "10.9.3.0/24,10.9.4.0/24,10.9.5.0/24" }
}

variables {
  aws_account_id = "111111111111"
}

run "plans_with_the_scope_tfvars" {
  command = plan
}
