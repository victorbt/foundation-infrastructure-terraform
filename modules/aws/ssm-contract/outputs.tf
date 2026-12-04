output "parameter_names" {
  description = "Full names of every parameter published, keyed by relative name."
  value = merge(
    { for k, p in aws_ssm_parameter.string : k => p.name },
    { for k, p in aws_ssm_parameter.string_list : k => p.name },
  )
}
