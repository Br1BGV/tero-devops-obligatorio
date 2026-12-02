variable "name_prefix" {
  description = "Prefijo de los nombres de recursos (tero-dev, tero-test, tero-prod)."
  type        = string
}

variable "private_subnet_ids" {
  description = "Subnets privadas donde van RDS y Redis (al menos dos zonas)."
  type        = list(string)
}

variable "rds_security_group_id" {
  description = "Security group de RDS (solo acepta PostgreSQL desde ECS)."
  type        = string
}

variable "redis_security_group_id" {
  description = "Security group de Redis (solo acepta Redis desde ECS)."
  type        = string
}

# --- PostgreSQL ---

variable "db_instance_class" {
  description = "Tamaño de la instancia de RDS."
  type        = string
}

variable "db_allocated_storage" {
  description = "Almacenamiento de RDS en GB."
  type        = number
  default     = 20
}

variable "db_engine_version" {
  description = "Versión mayor de PostgreSQL (la misma que en docker-compose)."
  type        = string
  default     = "16"
}

variable "db_name" {
  description = "Base que RDS crea al iniciar. Las otras (catalogdb, cartdb) se crean en IAC-8."
  type        = string
  default     = "orders"
}

variable "db_username" {
  description = "Usuario administrador de PostgreSQL. La contraseña la genera AWS (ADR-004)."
  type        = string
  default     = "retail_user"
}

variable "db_backup_retention_days" {
  description = "Días que se conservan los backups automáticos de RDS (0 los desactiva)."
  type        = number

  validation {
    condition     = var.db_backup_retention_days >= 0 && var.db_backup_retention_days <= 35
    error_message = "db_backup_retention_days debe estar entre 0 y 35."
  }
}

# --- Redis ---

variable "redis_node_type" {
  description = "Tamaño del nodo de ElastiCache Redis."
  type        = string
}

variable "redis_engine_version" {
  description = "Versión de Redis (la misma mayor que en docker-compose: 7)."
  type        = string
  default     = "7.1"
}
