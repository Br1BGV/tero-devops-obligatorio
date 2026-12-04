environment = "prod"

vpc_cidr = "10.30.0.0/16"

public_subnets = {
  "us-east-1a" = "10.30.1.0/24"
  "us-east-1b" = "10.30.2.0/24"
}

private_subnets = {
  "us-east-1a" = "10.30.3.0/24"
  "us-east-1b" = "10.30.4.0/24"
}

db_instance_class        = "db.t3.small"
db_backup_retention_days = 7
redis_node_type          = "cache.t3.small"

service_desired_count = 2

# Subir en uno para rotar la contraseña y la clave JWT del admin (docs/runbooks/rotacion-credenciales.md)
admin_secret_version = 1

# Notificaciones (SRV-1). ECR es compartido: sus hallazgos se notifican solo desde dev
alert_email           = "brunogasso2@gmail.com"
alert_on_ecr_findings = false
