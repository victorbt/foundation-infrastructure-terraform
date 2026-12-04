mock_provider "aws" {
  override_during = plan
}

variables {
  name         = "foundation-production"
  resource_arn = "arn:aws:elasticloadbalancing:mx-central-1:111111111111:loadbalancer/app/foundation-production-alb/abc"
}

run "managed_rules_then_rate_limit" {
  command = plan

  assert {
    condition     = length(aws_wafv2_web_acl.this.rule) == 5
    error_message = "Four managed rule groups plus the rate limit rule."
  }

  assert {
    condition     = one([for r in aws_wafv2_web_acl.this.rule : r.priority if r.name == "RateLimitPerIp"]) == 50
    error_message = "The rate limit rule must run after the managed groups."
  }

  assert {
    condition     = alltrue([for r in aws_wafv2_web_acl.this.rule : length(r.override_action[0].none) == 1 if r.name != "RateLimitPerIp"])
    error_message = "Managed groups must block (override none) by default."
  }
}

run "count_mode_for_tuning" {
  command = plan

  variables {
    managed_rules_count_only = true
  }

  assert {
    condition     = alltrue([for r in aws_wafv2_web_acl.this.rule : length(r.override_action[0].count) == 1 if r.name != "RateLimitPerIp"])
    error_message = "Count mode must switch every managed group to count."
  }
}

run "logs_to_a_waf_prefixed_group" {
  command = plan

  assert {
    condition     = aws_cloudwatch_log_group.this.name == "aws-waf-logs-foundation-production"
    error_message = "WAF only delivers to log groups prefixed aws-waf-logs-."
  }
}
