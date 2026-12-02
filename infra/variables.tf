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
