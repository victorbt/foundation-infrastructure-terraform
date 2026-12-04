# GENERATED from layers/aws/_shared/shared.tf.tmpl by `make sync-shared`. Edit the template, not this file.
#
# Common to every layer: Terraform/provider versions, the S3 backend (partial config filled in by the
# Makefile), the variables every layer receives, default tags and the AWS provider.

terraform {
  required_version = ">= 1.11.0, < 2.0.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
  }

  backend "s3" {}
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
  description = "Layer name (folder under layers/aws/). Set by the Makefile from LAYER."
  type        = string
}

variable "project" {
  description = "Short project name, used as a prefix for names, SSM paths and the state bucket."
  type        = string

  validation {
    condition     = can(regex("^[a-z][a-z0-9-]{1,19}$", var.project))
    error_message = "project must be 2-20 chars: lowercase letters, digits and hyphens, starting with a letter."
  }
}

variable "aws_region" {
  description = "Primary AWS region."
  type        = string
}

variable "aws_account_id" {
  description = "Only AWS account this configuration may touch (guards against using the wrong profile)."
  type        = string

  validation {
    condition     = can(regex("^[0-9]{12}$", var.aws_account_id))
    error_message = "aws_account_id must be a 12-digit account ID (replace the TU_ACCOUNT_ID placeholder in envs/aws/common.tfvars)."
  }
}

variable "extra_tags" {
  description = "Extra default tags for every resource of this layer."
  type        = map(string)
  default     = {}
}

locals {
  default_tags = merge(
    {
      ManagedBy   = "Terraform"
      Project     = var.project
      Environment = var.scope
      Layer       = var.layer
    },
    var.extra_tags,
  )
}

provider "aws" {
  region              = var.aws_region
  allowed_account_ids = [var.aws_account_id]

  default_tags {
    tags = local.default_tags
  }
}
