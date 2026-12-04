# Publishes a layer's outputs as SSM parameters under one prefix, so later layers (and application
# repos, in any IaC tool) read them by name instead of reaching into this layer's state.
#
# Values are non-secret by contract: they are written with insecure_value so plans show them.
# Secrets never go through this module.

resource "aws_ssm_parameter" "string" {
  for_each = var.string_parameters

  name           = "${var.prefix}/${each.key}"
  type           = "String"
  insecure_value = each.value
  description    = "Managed by Terraform (contract of ${var.prefix})"

  tags = var.tags
}

resource "aws_ssm_parameter" "string_list" {
  for_each = var.string_list_parameters

  name           = "${var.prefix}/${each.key}"
  type           = "StringList"
  insecure_value = join(",", each.value)
  description    = "Managed by Terraform (contract of ${var.prefix})"

  tags = var.tags
}
