# Regional (servicios compartidos): host chico y NLB público para el STUN de la VPN (UDP 3478).
# domain_name      = "example.com"
# hosted_zone_name = "example.com"

nlb_enabled  = true
nlb_internal = false
nlb_ingress = [
  { port = 3478, protocol = "udp", cidr_blocks = ["0.0.0.0/0"], description = "VPN STUN" },
]

instance_type     = "t3.micro"
min_size          = 1
max_size          = 1
instance_az_count = 1
