# Development: 2 AZs, una NAT compartida, lo más barato posible.
cidr_block        = "10.3.0.0/16"
azs               = ["mx-central-1a", "mx-central-1b"]
nat_count         = 1
nat_instance_type = "t4g.nano"
