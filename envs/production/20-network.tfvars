# Production: una NAT por AZ (si se cae una AZ no se pierde la salida de las demás), IP elástica
# estable para allowlists de terceros y flow logs.
cidr_block              = "10.1.0.0/16"
azs                     = ["mx-central-1a", "mx-central-1b", "mx-central-1c"]
nat_count               = 3
nat_instance_type       = "t4g.micro"
nat_use_eip             = true
enable_flow_logs        = true
flow_log_retention_days = 90
