mock_provider "aws" {
  override_during = plan

  override_resource {
    target = aws_iam_openid_connect_provider.github
    values = {
      arn = "arn:aws:iam::111111111111:oidc-provider/token.actions.githubusercontent.com"
    }
  }

  override_data {
    target = data.aws_iam_openid_connect_provider.github
    values = {
      arn = "arn:aws:iam::111111111111:oidc-provider/token.actions.githubusercontent.com"
    }
  }
}

variables {
  scope             = "global"
  layer             = "00-bootstrap"
  project           = "foundation"
  aws_region        = "mx-central-1"
  aws_account_id    = "111111111111"
  github_repository = "example-user/foundation-infrastructure-terraform"
  apply_environments = {
    shared     = { state_prefixes = ["global", "regional"] }
    production = { state_prefixes = ["production"] }
  }
}

run "state_bucket_name_matches_the_makefile_convention" {
  command = plan

  assert {
    condition     = aws_s3_bucket.state.bucket == "foundation-tfstate-111111111111-mx-central-1"
    error_message = "State bucket must be <project>-tfstate-<account>-<region> (the Makefile derives the same name)."
  }
}

run "creates_the_oidc_provider_by_default" {
  command = plan

  assert {
    condition     = length(aws_iam_openid_connect_provider.github) == 1 && length(data.aws_iam_openid_connect_provider.github) == 0
    error_message = "With create_github_oidc_provider = true the provider must be created, not looked up."
  }
}

run "reuses_an_existing_oidc_provider" {
  command = plan

  variables {
    create_github_oidc_provider = false
  }

  assert {
    condition     = length(aws_iam_openid_connect_provider.github) == 0 && length(data.aws_iam_openid_connect_provider.github) == 1
    error_message = "With create_github_oidc_provider = false the existing provider must be looked up."
  }
}

run "apply_role_is_bound_to_its_github_environment" {
  command = plan

  assert {
    condition = jsondecode(module.apply_roles["production"].assume_role_policy).Statement[0].Condition.StringLike["token.actions.githubusercontent.com:sub"] == [
      "repo:example-user/foundation-infrastructure-terraform:environment:production",
    ]
    error_message = "The production apply role must only trust the production environment of this repo."
  }
}

run "plan_role_only_trusts_pull_requests_and_main" {
  command = plan

  assert {
    condition = jsondecode(module.plan_role.assume_role_policy).Statement[0].Condition.StringLike["token.actions.githubusercontent.com:sub"] == [
      "repo:example-user/foundation-infrastructure-terraform:pull_request",
      "repo:example-user/foundation-infrastructure-terraform:ref:refs/heads/main",
    ]
    error_message = "The plan role must only trust pull requests and main of this repo."
  }
}

run "rejects_the_repository_placeholder" {
  command = plan

  variables {
    github_repository = "TU_USUARIO/foundation-infrastructure-terraform"
  }

  expect_failures = [var.github_repository]
}

run "rejects_the_account_placeholder" {
  command = plan

  variables {
    aws_account_id = "TU_ACCOUNT_ID"
  }

  expect_failures = [var.aws_account_id]
}
