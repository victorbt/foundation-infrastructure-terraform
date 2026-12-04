output "object_name" {
  description = "Name of the contract object inside the bucket."
  value       = google_storage_bucket_object.this.name
}

output "url" {
  description = "gs:// URL of the contract object."
  value       = "gs://${var.bucket}/${google_storage_bucket_object.this.name}"
}

output "values" {
  description = "Everything published, keyed by relative name (the provider hides the object content in plans; this output shows it)."
  value       = local.values
}
