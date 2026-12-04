# `make tfvars-check`: plans this layer with every envs/gcp/<scope>/20-network.tfvars against a mock
# provider, so a typo or an invalid value in a tfvars file fails before anyone runs a real plan.
mock_provider "google" {
  override_during = plan
}

variables {
  # Overrides the TU_PROJECT_ID placeholder of envs/gcp/common.tfvars; everything else comes from -var-file.
  gcp_project_id = "example-project-123"
}

run "plans_with_the_scope_tfvars" {
  command = plan
}
