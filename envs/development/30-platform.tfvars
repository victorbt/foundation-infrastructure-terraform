# Development: un solo host grande en una AZ, sin NLB. Sin dominio = ALB solo HTTP.
# domain_name      = "development.example.com"
# hosted_zone_name = "example.com"

alb_idle_timeout = 300

instance_type     = "t3.xlarge"
min_size          = 1
max_size          = 1
instance_az_count = 1
