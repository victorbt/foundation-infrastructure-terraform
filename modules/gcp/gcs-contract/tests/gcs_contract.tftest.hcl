mock_provider "google" {
  override_during = plan
}

variables {
  bucket = "foundation-contract-example-project-123"
  path   = "development/network"
  string_parameters = {
    "vpc/id" = "projects/example-project-123/global/networks/foundation-development"
  }
  string_list_parameters = {
    "vpc/availability-zones" = ["northamerica-south1-a", "northamerica-south1-b"]
  }
}

run "writes_one_json_object_per_contract" {
  command = plan

  assert {
    condition     = google_storage_bucket_object.this.bucket == "foundation-contract-example-project-123" && google_storage_bucket_object.this.name == "development/network.json"
    error_message = "The contract must be written to <bucket>/<scope>/<name>.json."
  }

  assert {
    condition     = google_storage_bucket_object.this.content_type == "application/json"
    error_message = "The contract must be served as JSON."
  }

  assert {
    condition     = output.url == "gs://foundation-contract-example-project-123/development/network.json"
    error_message = "The module must expose the gs:// URL of the contract."
  }
}

run "stores_strings_and_lists_under_their_relative_names" {
  command = plan

  assert {
    condition     = jsondecode(google_storage_bucket_object.this.content)["vpc/id"] == "projects/example-project-123/global/networks/foundation-development"
    error_message = "String parameters must be stored as JSON strings."
  }

  assert {
    condition     = jsondecode(google_storage_bucket_object.this.content)["vpc/availability-zones"] == ["northamerica-south1-a", "northamerica-south1-b"]
    error_message = "List parameters must be stored as JSON arrays, in order."
  }
}

run "rejects_a_name_used_as_string_and_list" {
  command = plan

  variables {
    string_list_parameters = {
      "vpc/id" = ["a"]
    }
  }

  expect_failures = [var.string_list_parameters]
}

run "rejects_parameter_names_that_are_not_relative_paths" {
  command = plan

  variables {
    string_parameters = {
      "/vpc/Id" = "x"
    }
  }

  expect_failures = [var.string_parameters]
}

run "rejects_a_path_without_scope" {
  command = plan

  variables {
    path = "network"
  }

  expect_failures = [var.path]
}
