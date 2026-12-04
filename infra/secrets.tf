# Secretos del panel de administración (ADR-004). Los valores los genera
# Terraform y quedan en el estado, que está cifrado en S3 (ADR-002).
# Rotación (SEC-3): subir admin_secret_version en el .tfvars del ambiente
# reemplaza los dos valores. Ver docs/runbooks/rotacion-credenciales.md.
resource "random_password" "admin" {
  length           = 24
  override_special = "!#%*-_=+"

  keepers = {
    version = var.admin_secret_version
  }
}

resource "random_password" "admin_jwt" {
  length  = 48
  special = false

  keepers = {
    version = var.admin_secret_version
  }
}

resource "aws_secretsmanager_secret" "admin" {
  name        = "${local.name_prefix}/admin"
  description = "Credenciales y clave JWT del panel de administracion de Tero"

  # Laboratorio: se borra al instante con destroy, así se puede recrear con el mismo nombre
  recovery_window_in_days = 0
}

resource "aws_secretsmanager_secret_version" "admin" {
  secret_id = aws_secretsmanager_secret.admin.id
  secret_string = jsonencode({
    username   = "admin"
    password   = random_password.admin.result
    jwt_secret = random_password.admin_jwt.result
  })
}
