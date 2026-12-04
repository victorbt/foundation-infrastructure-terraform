variable "bucket" {
  description = "Contract bucket (created by 00-bootstrap)."
  type        = string
}

variable "path" {
  description = "Object path without extension, <scope>/<contract name>, e.g. development/network."
  type        = string

  validation {
    condition     = can(regex("^[a-z0-9][a-z0-9-]*(/[a-z0-9][a-z0-9-]*)+$", var.path))
    error_message = "path must be lowercase segments like development/network, without leading or trailing slash."
  }
}

variable "string_parameters" {
  description = "Map of relative name => value."
  type        = map(string)
  default     = {}

  validation {
    condition     = alltrue([for k in keys(var.string_parameters) : can(regex("^[a-z0-9][a-z0-9-]*(/[a-z0-9][a-z0-9-]*)*$", k))])
    error_message = "Parameter names must be lowercase relative paths like vpc/id."
  }
}

variable "string_list_parameters" {
  description = "Map of relative name => list of values (stored as JSON arrays)."
  type        = map(list(string))
  default     = {}

  validation {
    condition     = alltrue([for k in keys(var.string_list_parameters) : can(regex("^[a-z0-9][a-z0-9-]*(/[a-z0-9][a-z0-9-]*)*$", k))])
    error_message = "Parameter names must be lowercase relative paths like vpc/subnets/private/ids."
  }

  validation {
    condition     = length(setintersection(keys(var.string_parameters), keys(var.string_list_parameters))) == 0
    error_message = "A name cannot be both a string and a list parameter."
  }
}
