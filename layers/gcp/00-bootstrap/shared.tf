# GENERATED from layers/gcp/_shared/shared.tf.tmpl by `make sync-shared`. Edit the template, not this file.
#
# Common to every GCP layer: Terraform/provider versions, the GCS backend (partial config filled in
# by the Makefile), the variables every layer receives, default labels and the Google provider.

terraform {
  required_version = ">= 1.11.0, < 2.0.0"

  required_providers {
    google = {
      source  = "hashicorp/google"
      version = "~> 8.0"
    }
  }

  backend "gcs" {}
}

variable "scope" {
  description = "Scope of this state: global, regional (shared services), development, staging or production. Set by the Makefile from ENV."
  type        = string

  validation {
    condition     = contains(["global", "regional", "development", "staging", "production"], var.scope)
    error_message = "scope must be one of: global, regional, development, staging, production."
  }
}

variable "layer" {
  description = "Layer name (folder under layers/gcp/). Set by the Makefile from LAYER."
  type        = string
}

variable "project" {
  description = "Short project name, used as a prefix for names, contract parameters and the state bucket. Not the GCP project ID."
  type        = string

  validation {
    condition     = can(regex("^[a-z][a-z0-9-]{1,19}$", var.project))
    error_message = "project must be 2-20 chars: lowercase letters, digits and hyphens, starting with a letter."
  }
}

variable "gcp_project_id" {
  description = "Only GCP project this configuration may touch: every resource is created in it."
  type        = string

  validation {
    condition     = can(regex("^[a-z][a-z0-9-]{4,28}[a-z0-9]$", var.gcp_project_id))
    error_message = "gcp_project_id must be a GCP project ID of 6-30 lowercase letters, digits and hyphens (replace the TU_PROJECT_ID placeholder in envs/gcp/common.tfvars)."
  }
}

variable "gcp_region" {
  description = "Primary GCP region."
  type        = string
}

variable "extra_labels" {
  description = "Extra default labels for every resource of this layer. GCP labels only allow lowercase letters, digits, hyphens and underscores."
  type        = map(string)
  default     = {}
}

locals {
  default_labels = merge(
    {
      managed-by  = "terraform"
      project     = var.project
      environment = var.scope
      layer       = var.layer
    },
    var.extra_labels,
  )

  # Where every layer publishes its contract as <scope>/<layer>.json (created by 00-bootstrap).
  contract_bucket = "${var.project}-contract-${var.gcp_project_id}"
}

provider "google" {
  project        = var.gcp_project_id
  region         = var.gcp_region
  default_labels = local.default_labels
}
