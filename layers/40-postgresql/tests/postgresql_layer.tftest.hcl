mock_provider "aws" {
  override_during = plan

  mock_data "aws_partition" {
    defaults = { partition = "aws" }
  }

  mock_resource "aws_db_instance" {
    defaults = {
      address = "foundation-production-postgresql.abc.mx-central-1.rds.amazonaws.com"
      master_user_secret = [{
        secret_arn    = "arn:aws:secretsmanager:mx-central-1:111111111111:secret:rds!db-abc"
        kms_key_id    = "alias/aws/secretsmanager"
        secret_status = "active"
      }]
    }
  }
}

# --- 20-network and 30-platform contracts as they would be in SSM --------------------------------

override_data {
  target = data.aws_ssm_parameter.network["vpc/id"]
  values = { insecure_value = "vpc-123" }
}

override_data {
  target = data.aws_ssm_parameter.network["vpc/availability-zones"]
  values = { insecure_value = "mx-central-1a,mx-central-1b,mx-central-1c" }
}

override_data {
  target = data.aws_ssm_parameter.network["vpc/subnets/private/ids"]
  values = { insecure_value = "subnet-prv-a,subnet-prv-b,subnet-prv-c" }
}

override_data {
  target = data.aws_ssm_parameter.network["vpc/subnets/private/ipv4-cidr-blocks"]
  values = { insecure_value = "10.2.3.0/24,10.2.4.0/24,10.2.5.0/24" }
}

override_data {
  target = data.aws_ssm_parameter.network["vpc/subnets/isolated/ids"]
  values = { insecure_value = "subnet-iso-a,subnet-iso-b,subnet-iso-c" }
}

override_data {
  target = data.aws_ssm_parameter.platform["cluster/instance-security-group-id"]
  values = { insecure_value = "sg-ecs" }
}

override_data {
  target = data.aws_ssm_parameter.platform["service-discovery/namespace/id"]
  values = { insecure_value = "ns-123" }
}

override_data {
  target = data.aws_ssm_parameter.platform["service-discovery/namespace/name"]
  values = { insecure_value = "staging.foundation.internal" }
}

override_data {
  target = data.aws_ssm_parameter.platform["load-balancers/network/arn"]
  values = { insecure_value = "arn:aws:elasticloadbalancing:mx-central-1:111111111111:loadbalancer/net/foundation-staging-nlb/abc" }
}

override_data {
  target = data.aws_ssm_parameter.platform["load-balancers/network/dns-name"]
  values = { insecure_value = "foundation-staging-nlb-abc.elb.mx-central-1.amazonaws.com" }
}

override_data {
  target = data.aws_ssm_parameter.platform["load-balancers/network/security-group-id"]
  values = { insecure_value = "sg-nlb" }
}

variables {
  scope          = "staging"
  layer          = "40-postgresql"
  project        = "foundation"
  aws_region     = "mx-central-1"
  aws_account_id = "111111111111"
}

run "patroni_reads_the_nlb_from_the_platform_contract" {
  command = plan

  variables {
    mode = "patroni"
  }

  assert {
    condition     = output.host == "foundation-staging-nlb-abc.elb.mx-central-1.amazonaws.com" && length(module.postgresql.node_instance_ids) == 3
    error_message = "patroni = 3 nodes and the NLB as endpoint."
  }

  assert {
    condition     = output.ssm_parameters["read-port"] == "/foundation/staging/postgresql/read-port" && contains(keys(output.ssm_parameters), "nodes/instance-ids")
    error_message = "Contract lives under /<project>/<scope>/postgresql and lists the nodes."
  }
}

run "standalone_is_reachable_by_service_discovery" {
  command = plan

  variables {
    mode = "standalone"
  }

  assert {
    condition     = output.host == "postgresql.staging.foundation.internal"
    error_message = "standalone endpoint is postgresql.<namespace>."
  }
}

run "rds_has_no_node_lists_and_no_password_in_the_contract" {
  command = plan

  variables {
    scope = "production"
    mode  = "rds"
  }

  assert {
    condition     = !contains(keys(output.ssm_parameters), "nodes/instance-ids") && contains(keys(output.ssm_parameters), "credentials-secret-arn")
    error_message = "RDS publishes the secret ARN and no node lists."
  }

  assert {
    condition     = length([for k in keys(output.ssm_parameters) : k if strcontains(k, "password") || strcontains(k, "url")]) == 0
    error_message = "No password or connection URL with credentials may be published in SSM."
  }
}
