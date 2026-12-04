# Staging: 3 AZs (para probar servicios en HA) con una NAT compartida.
cidr_block        = "10.2.0.0/16"
azs               = ["mx-central-1a", "mx-central-1b", "mx-central-1c"]
nat_count         = 1
nat_instance_type = "t4g.nano"
