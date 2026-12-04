# Regional (servicios compartidos, p. ej. la VPN): 2 zonas y una IP de salida estable.
# Los bloques 10.10-10.13 no se traslapan con los de AWS (10.0-10.3).
cidr_block          = "10.10.0.0/16"
azs                 = ["northamerica-south1-a", "northamerica-south1-b"]
nat_static_ip_count = 1
