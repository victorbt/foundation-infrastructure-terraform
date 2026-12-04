# Equivalent of `cdk bootstrap` on GCP: the encrypted, versioned bucket that holds every layer's
# state (the GCS backend locks natively with a .tflock object) and the bucket where layers publish
# their contracts.

locals {
  # Must match STATE_BUCKET in the Makefile.
  state_bucket_name = coalesce(var.state_bucket_name, "${var.project}-tfstate-${var.gcp_project_id}")
  state_location    = coalesce(var.state_location, var.gcp_region)
}

resource "google_project_service" "this" {
  for_each = toset(var.activate_apis)

  service = each.value

  # Destroying this layer must not switch off APIs that other things in the project may use.
  disable_on_destroy = false
}

# --- Encryption key of the state and contract buckets --------------------------------------------

resource "google_kms_key_ring" "state" {
  name     = var.state_kms_key_ring
  location = lower(local.state_location)

  depends_on = [google_project_service.this]
}

resource "google_kms_crypto_key" "state" {
  name            = "terraform-state"
  key_ring        = google_kms_key_ring.state.id
  rotation_period = var.state_kms_rotation_period

  lifecycle {
    prevent_destroy = true
  }
}

# Cloud Storage encrypts with its own service agent, so that agent (not the people or the CI that
# read the state) is what needs access to the key.
data "google_storage_project_service_account" "this" {
  depends_on = [google_project_service.this]
}

resource "google_kms_crypto_key_iam_member" "storage" {
  crypto_key_id = google_kms_crypto_key.state.id
  role          = "roles/cloudkms.cryptoKeyEncrypterDecrypter"
  member        = data.google_storage_project_service_account.this.member
}

# --- State bucket --------------------------------------------------------------------------------

resource "google_storage_bucket" "state" {
  name     = local.state_bucket_name
  location = local.state_location

  uniform_bucket_level_access = true
  public_access_prevention    = "enforced"
  force_destroy               = false

  versioning {
    enabled = true
  }

  encryption {
    default_kms_key_name = google_kms_crypto_key.state.id
  }

  lifecycle_rule {
    condition {
      days_since_noncurrent_time = var.state_noncurrent_version_days
      with_state                 = "ARCHIVED"
    }

    action {
      type = "Delete"
    }
  }

  lifecycle_rule {
    condition {
      age = 7
    }

    action {
      type = "AbortIncompleteMultipartUpload"
    }
  }

  lifecycle {
    prevent_destroy = true

    precondition {
      condition     = can(regex("^[a-z0-9][a-z0-9-]{1,61}[a-z0-9]$", local.state_bucket_name))
      error_message = "State bucket name must be 3-63 chars of lowercase letters, digits and hyphens."
    }
  }

  # The bucket cannot use the key until the storage service agent is allowed to.
  depends_on = [google_kms_crypto_key_iam_member.storage]
}

# --- Contract bucket -----------------------------------------------------------------------------

# Each layer publishes what the next ones need as <scope>/<layer>.json here: the counterpart of the
# SSM contract on AWS. Values are non-secret by contract. It can be rebuilt by re-applying the
# layers, so unlike the state bucket it has no prevent_destroy.
resource "google_storage_bucket" "contract" {
  name     = local.contract_bucket
  location = local.state_location

  uniform_bucket_level_access = true
  public_access_prevention    = "enforced"
  force_destroy               = false

  versioning {
    enabled = true
  }

  encryption {
    default_kms_key_name = google_kms_crypto_key.state.id
  }

  lifecycle_rule {
    condition {
      days_since_noncurrent_time = var.state_noncurrent_version_days
      with_state                 = "ARCHIVED"
    }

    action {
      type = "Delete"
    }
  }

  depends_on = [google_kms_crypto_key_iam_member.storage]
}
