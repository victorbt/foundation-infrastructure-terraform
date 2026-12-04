mock_provider "aws" {}

variables {
  prefix                 = "/foundation/development/network"
  string_parameters      = { "vpc/id" = "vpc-123" }
  string_list_parameters = { "vpc/subnets/private/ids" = ["subnet-a", "subnet-b"] }
}

run "publishes_under_the_prefix" {
  command = plan

  assert {
    condition     = aws_ssm_parameter.string["vpc/id"].name == "/foundation/development/network/vpc/id"
    error_message = "String parameter must live under the prefix."
  }

  assert {
    condition     = aws_ssm_parameter.string_list["vpc/subnets/private/ids"].insecure_value == "subnet-a,subnet-b"
    error_message = "StringList values must be stored comma-joined."
  }
}

run "rejects_trailing_slash_prefix" {
  command = plan

  variables {
    prefix = "/foundation/development/"
  }

  expect_failures = [var.prefix]
}

run "rejects_commas_inside_list_items" {
  command = plan

  variables {
    string_list_parameters = { "bad" = ["a,b"] }
  }

  expect_failures = [var.string_list_parameters]
}
