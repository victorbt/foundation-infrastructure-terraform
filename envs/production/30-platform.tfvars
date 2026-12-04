# Production: 3-6 hosts sin margen ocioso (target 100) y protegidos contra scale-in con tareas
# corriendo, métricas de 1 minuto, ALB protegido contra borrado y WAF.
# Pon tu dominio para tener HTTPS (sin él el ALB queda solo en HTTP):
# domain_name      = "example.com"
# hosted_zone_name = "example.com"

alb_idle_timeout        = 300
alb_deletion_protection = true

# Sin NLB: PostgreSQL de producción es RDS (40-postgresql) y no pasa por él.
nlb_enabled = false

instance_type         = "t3.large"
min_size              = 3
max_size              = 6
target_capacity       = 100
protect_from_scale_in = true
detailed_monitoring   = true

waf_enabled    = true
waf_rate_limit = 2000
