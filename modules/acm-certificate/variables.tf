variable "domain_name" {
  description = "Primary name of the certificate, e.g. *.staging.example.com."
  type        = string
}

variable "subject_alternative_names" {
  description = "Extra names, e.g. the apex staging.example.com next to the wildcard."
  type        = list(string)
  default     = []
}

variable "zone_id" {
  description = "Route 53 hosted zone where the validation records are written."
  type        = string
}

variable "region" {
  description = "Region of the certificate. null = the provider region; us-east-1 for CloudFront."
  type        = string
  default     = null
}

variable "key_algorithm" {
  description = "Key algorithm."
  type        = string
  default     = "RSA_2048"
}

variable "tags" {
  description = "Extra tags (provider default_tags are merged automatically)."
  type        = map(string)
  default     = {}
}
