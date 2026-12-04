mock_provider "aws" {
  override_during = plan
}

variables {
  name               = "foundation-staging"
  vpc_id             = "vpc-123"
  vpc_cidr_block     = "10.2.0.0/16"
  public_subnet_ids  = ["subnet-pub-a", "subnet-pub-b"]
  private_subnet_ids = ["subnet-prv-a", "subnet-prv-b"]
}

run "http_only_without_certificate" {
  command = plan

  assert {
    condition     = length(aws_lb_listener.https) == 0 && length(aws_lb_listener.http_only) == 1 && length(aws_lb_listener.http_redirect) == 0
    error_message = "Without a certificate the ALB must only have the HTTP 404 listener."
  }

  assert {
    condition     = keys(aws_vpc_security_group_ingress_rule.alb) == ["80-0.0.0.0/0"]
    error_message = "Without a certificate only port 80 may be open."
  }

  assert {
    condition     = aws_lb.alb.drop_invalid_header_fields && aws_lb.alb.internal == false && aws_lb.alb.subnets == toset(["subnet-pub-a", "subnet-pub-b"])
    error_message = "Internet-facing ALB must sit in public subnets and drop invalid headers."
  }
}

run "https_with_redirect_when_there_is_a_certificate" {
  command = plan

  variables {
    enable_https    = true
    certificate_arn = "arn:aws:acm:mx-central-1:111111111111:certificate/abc"
  }

  assert {
    condition     = length(aws_lb_listener.https) == 1 && length(aws_lb_listener.http_redirect) == 1 && length(aws_lb_listener.http_only) == 0
    error_message = "With a certificate the ALB must serve HTTPS and redirect HTTP."
  }

  assert {
    condition     = aws_lb_listener.https[0].ssl_policy == "ELBSecurityPolicy-TLS13-1-2-2021-06"
    error_message = "HTTPS must use the TLS 1.3/1.2 policy."
  }

  assert {
    condition     = aws_lb_listener.http_redirect[0].default_action[0].redirect[0].status_code == "HTTP_301"
    error_message = "HTTP must permanently redirect to HTTPS."
  }
}

run "internal_nlb_only_opens_the_declared_ports" {
  command = plan

  variables {
    nlb_enabled = true
    nlb_ingress = [
      { port = 5432, protocol = "tcp", cidr_blocks = ["10.2.3.0/24", "10.2.4.0/24"] },
      { port = 5433, protocol = "tcp", cidr_blocks = ["10.2.3.0/24"] },
    ]
  }

  assert {
    condition     = length(aws_vpc_security_group_ingress_rule.nlb) == 3
    error_message = "One ingress rule per (port, cidr)."
  }

  assert {
    condition     = aws_lb.nlb[0].internal && aws_lb.nlb[0].subnets == toset(["subnet-prv-a", "subnet-prv-b"])
    error_message = "An internal NLB must live in the private subnets."
  }
}

run "no_nlb_by_default" {
  command = plan

  assert {
    condition     = length(aws_lb.nlb) == 0 && length(aws_security_group.nlb) == 0
    error_message = "The NLB is opt-in."
  }
}

run "rejects_unknown_nlb_protocol" {
  command = plan

  variables {
    nlb_enabled = true
    nlb_ingress = [{ port = 80, protocol = "http", cidr_blocks = ["10.0.0.0/8"] }]
  }

  expect_failures = [var.nlb_ingress]
}

run "https_requires_a_certificate" {
  command = plan

  variables {
    enable_https = true
  }

  expect_failures = [var.certificate_arn]
}
