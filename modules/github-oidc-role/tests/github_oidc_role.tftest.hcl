mock_provider "aws" {}

variables {
  name              = "terraform-plan"
  oidc_provider_arn = "arn:aws:iam::111111111111:oidc-provider/token.actions.githubusercontent.com"
  subjects          = ["repo:example-user/foundation-infrastructure-terraform:pull_request"]
}

run "trust_policy_is_pinned_to_repo" {
  command = plan

  assert {
    condition     = jsondecode(aws_iam_role.this.assume_role_policy).Statement[0].Condition.StringLike["token.actions.githubusercontent.com:sub"][0] == "repo:example-user/foundation-infrastructure-terraform:pull_request"
    error_message = "sub condition must contain exactly the configured subject."
  }

  assert {
    condition     = jsondecode(aws_iam_role.this.assume_role_policy).Statement[0].Condition.StringEquals["token.actions.githubusercontent.com:aud"] == "sts.amazonaws.com"
    error_message = "aud condition must be sts.amazonaws.com."
  }
}

run "attaches_managed_and_inline_policies" {
  command = plan

  variables {
    managed_policy_arns = ["arn:aws:iam::aws:policy/ReadOnlyAccess"]
    inline_policies     = { state = "{\"Version\":\"2012-10-17\",\"Statement\":[]}" }
  }

  assert {
    condition     = length(aws_iam_role_policy_attachment.managed) == 1 && length(aws_iam_role_policy.inline) == 1
    error_message = "Expected one managed attachment and one inline policy."
  }
}

run "rejects_org_wide_wildcard" {
  command = plan

  variables {
    subjects = ["repo:*"]
  }

  expect_failures = [var.subjects]
}
