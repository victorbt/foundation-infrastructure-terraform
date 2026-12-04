mock_provider "aws" {
  override_during = plan

  mock_data "aws_partition" {
    defaults = { partition = "aws" }
  }
}

variables {
  name                       = "foundation-production"
  vpc_id                     = "vpc-123"
  instance_subnet_ids        = ["subnet-a", "subnet-b", "subnet-c"]
  namespace_name             = "production.foundation.internal"
  min_size                   = 3
  max_size                   = 6
  target_capacity            = 100
  protect_from_scale_in      = true
  ingress_security_group_ids = { alb = "sg-alb", nlb = "sg-nlb" }
}

run "managed_scaling_and_protection_follow_the_inputs" {
  command = plan

  assert {
    condition     = aws_ecs_capacity_provider.instances.auto_scaling_group_provider[0].managed_termination_protection == "ENABLED" && aws_autoscaling_group.instances.protect_from_scale_in
    error_message = "Managed termination protection requires scale-in protection on the ASG."
  }

  assert {
    condition     = aws_ecs_capacity_provider.instances.auto_scaling_group_provider[0].managed_scaling[0].target_capacity == 100 && aws_ecs_capacity_provider.instances.auto_scaling_group_provider[0].managed_draining == "ENABLED"
    error_message = "Managed scaling must use the target capacity and drain instances before termination."
  }

  assert {
    condition     = [for s in aws_ecs_cluster_capacity_providers.this.default_capacity_provider_strategy : s.capacity_provider] == ["foundation-production-ec2"]
    error_message = "The EC2 capacity provider must be the default strategy."
  }
}

run "instances_are_hardened" {
  command = plan

  assert {
    condition     = aws_launch_template.instances.metadata_options[0].http_tokens == "required" && aws_launch_template.instances.metadata_options[0].http_put_response_hop_limit == 1
    error_message = "Container instances must require IMDSv2 and block containers from IMDS (hop limit 1)."
  }

  assert {
    condition     = aws_launch_template.instances.block_device_mappings[0].ebs[0].encrypted == "true"
    error_message = "Root volumes must be encrypted."
  }

  assert {
    condition     = length(aws_vpc_security_group_ingress_rule.instances_from_load_balancers) == 2
    error_message = "Each load balancer SG gets access to the dynamic port range."
  }
}

run "cluster_uses_the_namespace_for_service_connect" {
  command = plan

  assert {
    condition     = aws_service_discovery_private_dns_namespace.this.name == "production.foundation.internal"
    error_message = "Namespace name must come from the input."
  }
}

run "rejects_max_below_min" {
  command = plan

  variables {
    min_size = 3
    max_size = 2
  }

  expect_failures = [var.max_size]
}
