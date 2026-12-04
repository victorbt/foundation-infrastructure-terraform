mock_provider "aws" {
  override_during = plan

  mock_data "aws_partition" {
    defaults = { partition = "aws" }
  }
}

variables {
  name           = "foundation-staging-postgresql"
  target_tags    = { SnapshotPolicy = "foundation-staging-postgresql" }
  retention_days = 7
}

run "daily_snapshots_of_tagged_volumes" {
  command = plan

  assert {
    condition     = aws_dlm_lifecycle_policy.this.policy_details[0].target_tags == tomap({ SnapshotPolicy = "foundation-staging-postgresql" })
    error_message = "The policy must target volumes by tag."
  }

  assert {
    condition     = aws_dlm_lifecycle_policy.this.policy_details[0].schedule[0].retain_rule[0].count == 7 && aws_dlm_lifecycle_policy.this.policy_details[0].schedule[0].create_rule[0].interval == 24
    error_message = "One snapshot per day, keeping retention_days of them."
  }
}

run "rejects_empty_target_tags" {
  command = plan

  variables {
    target_tags = {}
  }

  expect_failures = [var.target_tags]
}
