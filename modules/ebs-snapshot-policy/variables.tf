variable "name" {
  description = "Policy name (e.g. foundation-staging-postgresql)."
  type        = string
}

variable "target_tags" {
  description = "Volumes with all of these tags are snapshotted."
  type        = map(string)

  validation {
    condition     = length(var.target_tags) > 0
    error_message = "target_tags cannot be empty (it would select no volume)."
  }
}

variable "retention_days" {
  description = "Daily snapshots to keep."
  type        = number
  default     = 7

  validation {
    condition     = var.retention_days >= 1 && var.retention_days <= 1000
    error_message = "retention_days must be 1-1000."
  }
}

variable "time_utc" {
  description = "Daily start time in UTC (HH:MM)."
  type        = string
  default     = "08:00"

  validation {
    condition     = can(regex("^([01][0-9]|2[0-3]):[0-5][0-9]$", var.time_utc))
    error_message = "time_utc must be HH:MM."
  }
}

variable "tags" {
  description = "Extra tags (provider default_tags are merged automatically)."
  type        = map(string)
  default     = {}
}
