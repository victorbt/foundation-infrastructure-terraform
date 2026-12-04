# Publishes a layer's outputs as one JSON object in the contract bucket, so later layers (and
# application repos, in any tool) read them by name instead of reaching into this layer's state.
# It is the GCP counterpart of the SSM contract on AWS and uses the same relative names.
#
# One object per contract instead of one parameter per value because Parameter Manager IDs cannot
# contain slashes, its versions are immutable and it has no "latest" alias; an object has a stable
# name and is overwritten in place.
#
# Values are non-secret by contract. Secrets never go through this module.

locals {
  values = merge(var.string_parameters, var.string_list_parameters)
}

resource "google_storage_bucket_object" "this" {
  bucket       = var.bucket
  name         = "${var.path}.json"
  content      = jsonencode(local.values)
  content_type = "application/json"
}
