mock_provider "aws" {
  override_during = plan

  override_resource {
    target = aws_acm_certificate.this
    values = {
      arn = "arn:aws:acm:us-east-1:111111111111:certificate/00000000-0000-0000-0000-000000000000"
      domain_validation_options = [
        {
          domain_name           = "*.staging.example.com"
          resource_record_name  = "_abc.staging.example.com."
          resource_record_type  = "CNAME"
          resource_record_value = "_xyz.acm-validations.aws."
        },
        {
          domain_name           = "staging.example.com"
          resource_record_name  = "_abc.staging.example.com."
          resource_record_type  = "CNAME"
          resource_record_value = "_xyz.acm-validations.aws."
        },
      ]
    }
  }
}

variables {
  domain_name               = "*.staging.example.com"
  subject_alternative_names = ["staging.example.com"]
  zone_id                   = "Z0000000000000000000"
}

run "validates_wildcard_and_apex_with_shared_record" {
  command = plan

  assert {
    condition     = length(aws_route53_record.validation) == 2 && alltrue([for r in aws_route53_record.validation : r.allow_overwrite])
    error_message = "Wildcard and apex validation records must both be managed with allow_overwrite (they share a name)."
  }

  assert {
    condition     = aws_acm_certificate.this.validation_method == "DNS"
    error_message = "Certificates must use DNS validation."
  }
}

run "can_issue_in_us_east_1_for_cloudfront" {
  command = plan

  variables {
    region = "us-east-1"
  }

  assert {
    condition     = aws_acm_certificate.this.region == "us-east-1" && aws_acm_certificate_validation.this.region == "us-east-1"
    error_message = "Certificate and validation must be created in the requested region."
  }
}
