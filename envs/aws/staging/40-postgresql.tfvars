# Staging: Patroni con un nodo por AZ detrás del NLB de 30-platform (5432 escritura, 5433 lectura).
mode                    = "patroni"
node_instance_type      = "t4g.small"
node_volume_size        = 80
snapshot_retention_days = 7
disable_api_termination = true
