environment = "test"

vpc_cidr = "10.20.0.0/16"

public_subnets = {
  "us-east-1a" = "10.20.1.0/24"
  "us-east-1b" = "10.20.2.0/24"
}

private_subnets = {
  "us-east-1a" = "10.20.3.0/24"
  "us-east-1b" = "10.20.4.0/24"
}

db_instance_class        = "db.t3.micro"
db_backup_retention_days = 1
redis_node_type          = "cache.t3.micro"

service_desired_count = 1

# Subir en uno para rotar la contraseña y la clave JWT del admin (docs/runbooks/rotacion-credenciales.md)
admin_secret_version = 1

# Notificaciones (SRV-1). ECR es compartido: sus hallazgos se notifican solo desde dev
alert_email           = "brunogasso2@gmail.com"
alert_on_ecr_findings = false
