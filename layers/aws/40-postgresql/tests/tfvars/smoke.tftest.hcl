# `make tfvars-check`: plans this layer with every envs/aws/<scope>/40-postgresql.tfvars against a mock
# provider and fake network/platform contracts.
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
  aws_account_id = "111111111111"
}

run "plans_with_the_scope_tfvars" {
  command = plan
}
