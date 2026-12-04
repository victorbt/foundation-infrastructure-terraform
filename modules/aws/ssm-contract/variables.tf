variable "prefix" {
  description = "Path prefix, e.g. /foundation/development/network. No trailing slash."
  type        = string

  validation {
    condition     = can(regex("^(/[a-z0-9][a-z0-9-]*)+$", var.prefix))
    error_message = "prefix must be an absolute path of lowercase segments without a trailing slash."
  }
}

variable "string_parameters" {
  description = "Map of relative name => value (String parameters)."
  type        = map(string)
  default     = {}

  validation {
    condition     = alltrue([for k in keys(var.string_parameters) : can(regex("^[a-z0-9][a-z0-9-]*(/[a-z0-9][a-z0-9-]*)*$", k))])
    error_message = "Parameter names must be lowercase relative paths like vpc/id."
  }
}

variable "string_list_parameters" {
  description = "Map of relative name => list of values (StringList parameters, stored comma-joined)."
  type        = map(list(string))
  default     = {}

  validation {
    condition     = alltrue([for k in keys(var.string_list_parameters) : can(regex("^[a-z0-9][a-z0-9-]*(/[a-z0-9][a-z0-9-]*)*$", k))])
    error_message = "Parameter names must be lowercase relative paths like vpc/subnets/private/ids."
  }

  validation {
    condition     = alltrue([for v in values(var.string_list_parameters) : alltrue([for item in v : !strcontains(item, ",")])])
    error_message = "StringList values cannot contain commas."
  }
}

variable "tags" {
  description = "Extra tags (provider default_tags are merged automatically)."
  type        = map(string)
  default     = {}
}
