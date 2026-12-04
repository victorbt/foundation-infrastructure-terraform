# Regional (servicios compartidos, p. ej. la VPN): 2 AZs, una NAT con IP elástica estable.
cidr_block        = "10.0.0.0/16"
azs               = ["mx-central-1a", "mx-central-1b"]
nat_count         = 1
nat_instance_type = "t4g.nano"
nat_use_eip       = true
