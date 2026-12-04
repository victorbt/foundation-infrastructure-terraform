# CI roles assumed by GitHub Actions through OIDC.
#
# AWS allows a single OIDC provider per issuer URL per account: create it here, or reuse the one the
# account already has (create_github_oidc_provider = false).
locals {
  github_oidc_url = "https://token.actions.githubusercontent.com"
}

resource "aws_iam_openid_connect_provider" "github" {
  count = var.create_github_oidc_provider ? 1 : 0

  url            = local.github_oidc_url
  client_id_list = ["sts.amazonaws.com"]
}

data "aws_iam_openid_connect_provider" "github" {
  count = var.create_github_oidc_provider ? 0 : 1

  url = local.github_oidc_url
}

locals {
  github_oidc_provider_arn = var.create_github_oidc_provider ? aws_iam_openid_connect_provider.github[0].arn : data.aws_iam_openid_connect_provider.github[0].arn

  repo_subject = "repo:${var.github_repository}"
  state_bucket = aws_s3_bucket.state.arn
}

# Plan role: read-only on AWS, reads any state, may only create/delete lock files.
data "aws_iam_policy_document" "state_read_lock" {
  statement {
    sid       = "ListStateBucket"
    actions   = ["s3:ListBucket"]
    resources = [local.state_bucket]
  }

  statement {
    sid       = "ReadState"
    actions   = ["s3:GetObject"]
    resources = ["${local.state_bucket}/*"]
  }

  statement {
    sid       = "ManageLockFiles"
    actions   = ["s3:PutObject", "s3:DeleteObject"]
    resources = ["${local.state_bucket}/*.tflock"]
  }

  statement {
    sid       = "UseStateKey"
    actions   = ["kms:Decrypt", "kms:Encrypt", "kms:GenerateDataKey"]
    resources = [aws_kms_key.state.arn]
  }
}

# Apply roles: read/write only the state under their own prefixes.
data "aws_iam_policy_document" "state_read_write" {
  for_each = var.apply_environments

  statement {
    sid       = "ListStateBucket"
    actions   = ["s3:ListBucket"]
    resources = [local.state_bucket]
  }

  statement {
    sid       = "ReadWriteOwnState"
    actions   = ["s3:GetObject", "s3:PutObject", "s3:DeleteObject"]
    resources = [for prefix in each.value.state_prefixes : "${local.state_bucket}/${prefix}/*"]
  }

  statement {
    sid       = "UseStateKey"
    actions   = ["kms:Decrypt", "kms:Encrypt", "kms:GenerateDataKey"]
    resources = [aws_kms_key.state.arn]
  }
}

module "plan_role" {
  source = "../../../modules/aws/github-oidc-role"

  name              = "${var.role_name_prefix}-plan"
  description       = "Read-only terraform plan from pull requests and main of ${var.github_repository}"
  oidc_provider_arn = local.github_oidc_provider_arn
  subjects = [
    "${local.repo_subject}:pull_request",
    "${local.repo_subject}:ref:refs/heads/main",
  ]
  managed_policy_arns = var.plan_role_managed_policy_arns
  inline_policies = {
    terraform-state = data.aws_iam_policy_document.state_read_lock.json
  }
}

module "apply_roles" {
  source   = "../../../modules/aws/github-oidc-role"
  for_each = var.apply_environments

  name                = "${var.role_name_prefix}-apply-${each.key}"
  description         = "terraform apply for the ${each.key} GitHub Environment of ${var.github_repository}"
  oidc_provider_arn   = local.github_oidc_provider_arn
  subjects            = ["${local.repo_subject}:environment:${each.key}"]
  managed_policy_arns = each.value.managed_policy_arns
  inline_policies = {
    terraform-state = data.aws_iam_policy_document.state_read_write[each.key].json
  }
}
