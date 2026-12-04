# Staging: 2 hosts, NLB interno para PostgreSQL en HA (5432 escritura, 5433 lectura).
# domain_name      = "staging.example.com"
# hosted_zone_name = "example.com"

alb_idle_timeout = 300

nlb_enabled  = true
nlb_internal = true
nlb_ingress = [
  { port = 5432, protocol = "tcp", from_private_subnets = true, description = "PostgreSQL write" },
  { port = 5433, protocol = "tcp", from_private_subnets = true, description = "PostgreSQL read" },
]

instance_type   = "t3.large"
min_size        = 2
max_size        = 2
target_capacity = 75
