variable "project" {
  description = "Nombre del proyecto; prefijo de los nombres de recursos."
  type        = string
  default     = "tero"
}

variable "environment" {
  description = "Ambiente a desplegar (dev, test o prod)."
  type        = string

  validation {
    condition     = contains(["dev", "test", "prod"], var.environment)
    error_message = "environment debe ser dev, test o prod."
  }
}

variable "aws_region" {
  description = "Región de AWS donde se despliega."
  type        = string
  default     = "us-east-1"
}

variable "vpc_cidr" {
  description = "Rango de direcciones de la VPC del ambiente."
  type        = string
}

variable "public_subnets" {
  description = "Subnets públicas del ambiente: zona de disponibilidad => CIDR."
  type        = map(string)
}

variable "private_subnets" {
  description = "Subnets privadas del ambiente: zona de disponibilidad => CIDR."
  type        = map(string)
}

variable "db_instance_class" {
  description = "Tamaño de la instancia de RDS del ambiente."
  type        = string
}

variable "db_backup_retention_days" {
  description = "Días de backups automáticos de RDS del ambiente."
  type        = number
}

variable "redis_node_type" {
  description = "Tamaño del nodo de Redis del ambiente."
  type        = string
}

variable "image_tag" {
  description = "Tag de las imágenes a desplegar: SHA del commit (lo pasa el pipeline desde SSM /tero/<env>/image_tag)."
  type        = string

  validation {
    condition     = can(regex("^[0-9a-f]{40}$", var.image_tag))
    error_message = "image_tag debe ser el SHA completo de un commit (40 caracteres hexadecimales). Nunca latest."
  }
}

variable "service_desired_count" {
  description = "Tareas por servicio en el ambiente."
  type        = number
}

variable "admin_secret_version" {
  description = "Versión de los secretos del admin. Subirla en uno rota la contraseña y la clave JWT (SEC-3)."
  type        = number

  validation {
    condition     = var.admin_secret_version >= 1 && floor(var.admin_secret_version) == var.admin_secret_version
    error_message = "admin_secret_version debe ser un entero mayor o igual a 1."
  }
}

variable "alert_email" {
  description = "Email que recibe las alertas del ambiente (SRV-1). Hay que confirmar la suscripción de SNS una vez."
  type        = string

  validation {
    condition     = can(regex("^[^@ ]+@[^@ ]+\\.[^@ ]+$", var.alert_email))
    error_message = "alert_email debe ser una dirección de email."
  }
}

variable "alert_on_ecr_findings" {
  description = "Notificar hallazgos CRITICAL o HIGH del escaneo de ECR. ECR es compartido: true en un solo ambiente (dev)."
  type        = bool
}
