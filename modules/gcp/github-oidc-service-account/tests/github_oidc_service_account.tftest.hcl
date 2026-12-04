mock_provider "google" {
  override_during = plan
}

variables {
  project_id                  = "example-project-123"
  account_id                  = "terraform-plan"
  workload_identity_pool_name = "projects/123456789012/locations/global/workloadIdentityPools/github"
  subjects = [
    "repo:example-user/example-repo:pull_request",
    "repo:example-user/example-repo:ref:refs/heads/main",
  ]
  project_roles = ["roles/viewer"]
}

run "binds_each_subject_as_an_exact_principal" {
  command = plan

  assert {
    condition = output.workload_identity_members == tolist([
      "principal://iam.googleapis.com/projects/123456789012/locations/global/workloadIdentityPools/github/subject/repo:example-user/example-repo:pull_request",
      "principal://iam.googleapis.com/projects/123456789012/locations/global/workloadIdentityPools/github/subject/repo:example-user/example-repo:ref:refs/heads/main",
    ])
    error_message = "Each subject must become one principal:// binding on the service account."
  }

  assert {
    condition     = alltrue([for binding in google_service_account_iam_member.workload_identity_user : binding.role == "roles/iam.workloadIdentityUser"])
    error_message = "Federated principals must only get roles/iam.workloadIdentityUser on the service account."
  }
}

run "grants_only_the_requested_project_roles" {
  command = plan

  assert {
    condition     = output.project_roles == tolist(["roles/viewer"])
    error_message = "The service account must get exactly the project roles it was given."
  }

  assert {
    condition     = google_project_iam_member.this["roles/viewer"].project == "example-project-123"
    error_message = "Project roles must be granted in the given project."
  }
}

run "creates_no_project_roles_by_default" {
  command = plan

  variables {
    project_roles = []
  }

  assert {
    condition     = length(google_project_iam_member.this) == 0
    error_message = "Without project_roles the service account must not get any project role."
  }
}

run "rejects_wildcard_subjects" {
  command = plan

  variables {
    subjects = ["repo:example-user/example-repo:*"]
  }

  expect_failures = [var.subjects]
}

run "rejects_an_empty_subject_list" {
  command = plan

  variables {
    subjects = []
  }

  expect_failures = [var.subjects]
}

run "rejects_an_account_id_that_gcp_would_refuse" {
  command = plan

  variables {
    account_id = "terraform-apply-an-environment-name-that-is-too-long"
  }

  expect_failures = [var.account_id]
}
