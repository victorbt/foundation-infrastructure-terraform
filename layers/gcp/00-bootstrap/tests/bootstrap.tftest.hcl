mock_provider "google" {
  override_during = plan

  # A real pool name, so the federated principals of the service accounts can be asserted.
  override_resource {
    target = google_iam_workload_identity_pool.github
    values = {
      name = "projects/123456789012/locations/global/workloadIdentityPools/github"
    }
  }
}

variables {
  scope             = "global"
  layer             = "00-bootstrap"
  project           = "foundation"
  gcp_project_id    = "example-project-123"
  gcp_region        = "northamerica-south1"
  github_repository = "example-user/foundation-infrastructure-terraform"
  apply_environments = {
    shared     = { state_prefixes = ["global", "regional"] }
    production = { state_prefixes = ["production"] }
  }
}

run "state_bucket_name_matches_the_makefile_convention" {
  command = plan

  assert {
    condition     = google_storage_bucket.state.name == "foundation-tfstate-example-project-123"
    error_message = "State bucket must be <project>-tfstate-<gcp_project_id> (the Makefile derives the same name)."
  }
}

run "state_bucket_is_private_versioned_and_in_the_region" {
  command = plan

  assert {
    condition     = google_storage_bucket.state.uniform_bucket_level_access && google_storage_bucket.state.public_access_prevention == "enforced"
    error_message = "The state bucket must use uniform bucket-level access and enforce public access prevention."
  }

  assert {
    condition     = google_storage_bucket.state.versioning[0].enabled
    error_message = "The state bucket must keep object versions."
  }

  assert {
    condition     = google_storage_bucket.state.location == "northamerica-south1" && google_kms_key_ring.state.location == "northamerica-south1"
    error_message = "The state bucket and its KMS key ring must live in gcp_region by default."
  }

  assert {
    condition     = google_storage_bucket.state.force_destroy == false
    error_message = "The state bucket must never be force-destroyed."
  }
}

run "kms_location_follows_a_multi_region_bucket" {
  command = plan

  variables {
    state_location = "US"
  }

  assert {
    condition     = google_storage_bucket.state.location == "US" && google_kms_key_ring.state.location == "us"
    error_message = "A multi-region bucket needs its key ring in the matching (lowercase) KMS location."
  }
}

run "identity_provider_only_accepts_this_repository" {
  command = plan

  assert {
    condition     = google_iam_workload_identity_pool_provider.github.attribute_condition == "assertion.repository == \"example-user/foundation-infrastructure-terraform\""
    error_message = "The provider must reject tokens of any other repository."
  }

  assert {
    condition     = google_iam_workload_identity_pool_provider.github.oidc[0].issuer_uri == "https://token.actions.githubusercontent.com"
    error_message = "The provider must trust GitHub's OIDC issuer."
  }

  assert {
    condition     = google_iam_workload_identity_pool_provider.github.attribute_mapping["google.subject"] == "assertion.sub"
    error_message = "google.subject must be the GitHub sub claim: the service accounts bind to it."
  }
}

run "apply_service_account_is_bound_to_its_github_environment" {
  command = plan

  assert {
    condition = module.apply_service_accounts["production"].workload_identity_members == tolist([
      "principal://iam.googleapis.com/projects/123456789012/locations/global/workloadIdentityPools/github/subject/repo:example-user/foundation-infrastructure-terraform:environment:production",
    ])
    error_message = "The production apply service account must only trust the production environment of this repo."
  }
}

run "plan_service_account_only_trusts_pull_requests_and_main" {
  command = plan

  assert {
    condition = module.plan_service_account.workload_identity_members == tolist([
      "principal://iam.googleapis.com/projects/123456789012/locations/global/workloadIdentityPools/github/subject/repo:example-user/foundation-infrastructure-terraform:pull_request",
      "principal://iam.googleapis.com/projects/123456789012/locations/global/workloadIdentityPools/github/subject/repo:example-user/foundation-infrastructure-terraform:ref:refs/heads/main",
    ])
    error_message = "The plan service account must only trust pull requests and main of this repo."
  }

  assert {
    condition     = module.plan_service_account.project_roles == tolist(["roles/iam.securityReviewer", "roles/viewer"])
    error_message = "The plan service account must be read-only on the project."
  }
}

run "plan_service_account_reads_state_and_only_writes_lock_files" {
  command = plan

  assert {
    condition     = google_storage_bucket_iam_member.plan_read_state.role == "roles/storage.objectViewer"
    error_message = "The plan service account must read the state."
  }

  assert {
    condition     = google_storage_bucket_iam_member.plan_lock_state.condition[0].expression == "resource.name.startsWith(\"projects/_/buckets/foundation-tfstate-example-project-123/objects/\") && resource.name.endsWith(\".tflock\")"
    error_message = "The plan service account must only be able to write .tflock objects."
  }
}

run "apply_service_account_only_writes_its_own_state_prefixes" {
  command = plan

  assert {
    condition     = google_storage_bucket_iam_member.apply_state["production"].condition[0].expression == "resource.name.startsWith(\"projects/_/buckets/foundation-tfstate-example-project-123/objects/production/\")"
    error_message = "The production apply service account must only read and write state under production/."
  }

  assert {
    condition     = google_storage_bucket_iam_member.apply_state["shared"].condition[0].expression == "resource.name.startsWith(\"projects/_/buckets/foundation-tfstate-example-project-123/objects/global/\") || resource.name.startsWith(\"projects/_/buckets/foundation-tfstate-example-project-123/objects/regional/\")"
    error_message = "The shared apply service account must only read and write state under global/ and regional/."
  }
}

run "apply_service_accounts_can_list_the_state_bucket_but_not_read_it" {
  command = plan

  assert {
    condition     = google_project_iam_custom_role.state_lister.permissions == toset(["storage.objects.list"])
    error_message = "The lister role must only list objects: reading state stays limited by prefix."
  }

  assert {
    condition     = length(google_storage_bucket_iam_member.apply_list_state) == 2
    error_message = "Every apply service account needs the lister role on the state bucket."
  }
}

run "contract_bucket_matches_the_shared_convention" {
  command = plan

  assert {
    condition     = google_storage_bucket.contract.name == "foundation-contract-example-project-123"
    error_message = "Contract bucket must be <project>-contract-<gcp_project_id> (shared.tf derives the same name for every layer)."
  }

  assert {
    condition     = google_storage_bucket.contract.uniform_bucket_level_access && google_storage_bucket.contract.public_access_prevention == "enforced" && google_storage_bucket.contract.versioning[0].enabled
    error_message = "The contract bucket must be private and versioned."
  }
}

run "contracts_are_readable_by_ci_and_writable_only_under_own_prefixes" {
  command = plan

  assert {
    condition     = google_storage_bucket_iam_member.plan_read_contract.role == "roles/storage.objectViewer" && google_storage_bucket_iam_member.apply_read_contract["production"].role == "roles/storage.objectViewer"
    error_message = "Plan and apply service accounts must read every contract."
  }

  assert {
    condition     = google_storage_bucket_iam_member.apply_write_contract["production"].condition[0].expression == "resource.name.startsWith(\"projects/_/buckets/foundation-contract-example-project-123/objects/production/\")"
    error_message = "The production apply service account must only write contracts under production/."
  }
}

run "rejects_the_repository_placeholder" {
  command = plan

  variables {
    github_repository = "TU_USUARIO/foundation-infrastructure-terraform"
  }

  expect_failures = [var.github_repository]
}

run "rejects_the_project_placeholder" {
  command = plan

  variables {
    gcp_project_id = "TU_PROJECT_ID"
  }

  expect_failures = [var.gcp_project_id]
}
