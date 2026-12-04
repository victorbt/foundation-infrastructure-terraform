# Production: 3 zonas, dos IPs de salida estables para allowlists de terceros y flow logs.
cidr_block          = "10.11.0.0/16"
azs                 = ["northamerica-south1-a", "northamerica-south1-b", "northamerica-south1-c"]
nat_static_ip_count = 2
enable_flow_logs    = true
