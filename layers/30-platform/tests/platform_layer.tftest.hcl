mock_provider "aws" {
  override_during = plan

  mock_data "aws_partition" {
    defaults = { partition = "aws" }
  }

  mock_data "aws_route53_zone" {
    defaults = { zone_id = "Z0000000000000000000" }
  }
}

# The 20-network contract as it would be in SSM.
override_data {
  target = data.aws_ssm_parameter.network["vpc/id"]
  values = { insecure_value = "vpc-123" }
}

override_data {
  target = data.aws_ssm_parameter.network["vpc/cidr-block"]
  values = { insecure_value = "10.2.0.0/16" }
}

override_data {
  target = data.aws_ssm_parameter.network["vpc/subnets/public/ids"]
  values = { insecure_value = "subnet-pub-a,subnet-pub-b" }
}

override_data {
  target = data.aws_ssm_parameter.network["vpc/subnets/private/ids"]
  values = { insecure_value = "subnet-prv-a,subnet-prv-b" }
}

override_data {
  target = data.aws_ssm_parameter.network["vpc/subnets/private/ipv4-cidr-blocks"]
  values = { insecure_value = "10.2.2.0/24,10.2.3.0/24" }
}

override_resource {
  target          = module.certificate[0].aws_acm_certificate.this
  override_during = plan
  values = {
    arn = "arn:aws:acm:mx-central-1:111111111111:certificate/abc"
    domain_validation_options = [{
      domain_name           = "*.example.com"
      resource_record_name  = "_abc.example.com."
      resource_record_type  = "CNAME"
      resource_record_value = "_xyz.acm-validations.aws."
    }]
  }
}

variables {
  scope          = "staging"
  layer          = "30-platform"
  project        = "foundation"
  aws_region     = "mx-central-1"
  aws_account_id = "111111111111"
}

run "staging_without_domain_and_with_internal_nlb" {
  command = plan

  variables {
    nlb_enabled = true
    nlb_ingress = [
      { port = 5432, protocol = "tcp", from_private_subnets = true },
      { port = 5433, protocol = "tcp", from_private_subnets = true },
    ]
  }

  assert {
    condition     = module.load_balancers.https_enabled == false && contains(keys(output.ssm_parameters), "load-balancers/application/listeners/http/arn")
    error_message = "Without a domain the ALB is HTTP-only and publishes the http listener."
  }

  assert {
    condition     = contains(keys(output.ssm_parameters), "load-balancers/network/arn") && !contains(keys(output.ssm_parameters), "certificate/arn")
    error_message = "NLB parameters are published only when it exists; certificate only with a domain."
  }

  assert {
    condition     = output.namespace_name == "staging.foundation.internal"
    error_message = "Default namespace is <scope>.<project>.internal."
  }

  assert {
    condition     = output.ssm_parameters["cluster/name"] == "/foundation/staging/platform/cluster/name"
    error_message = "Platform contract lives under /<project>/<scope>/platform."
  }
}

run "production_with_domain_and_waf" {
  command = plan

  variables {
    scope            = "production"
    domain_name      = "example.com"
    hosted_zone_name = "example.com"
    waf_enabled      = true
  }

  assert {
    condition     = module.load_balancers.https_enabled && contains(keys(output.ssm_parameters), "load-balancers/application/listeners/https/arn")
    error_message = "With a domain the ALB serves HTTPS and publishes the https listener."
  }

  assert {
    condition     = contains(keys(output.ssm_parameters), "certificate/arn") && contains(keys(output.ssm_parameters), "waf/web-acl-arn")
    error_message = "Certificate and WAF must be part of the contract when enabled."
  }

  assert {
    condition     = module.certificate[0].domain_name == "*.example.com"
    error_message = "The certificate covers *.<domain> (plus the apex as SAN)."
  }
}

run "domain_requires_its_hosted_zone" {
  command = plan

  variables {
    domain_name = "staging.example.com"
  }

  expect_failures = [var.hosted_zone_name]
}
