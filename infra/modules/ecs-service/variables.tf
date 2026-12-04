variable "name" {
  description = "Nombre del servicio (ui, admin, catalog, carts, checkout, orders)."
  type        = string
}

variable "name_prefix" {
  description = "Prefijo del ambiente (tero-dev, tero-test, tero-prod)."
  type        = string
}

variable "aws_region" {
  description = "Región, para la configuración de logs."
  type        = string
}

# --- Dónde corre ---

variable "cluster_arn" {
  description = "Cluster de ECS donde corre el servicio."
  type        = string
}

variable "subnet_ids" {
  description = "Subnets de las tareas (públicas, con IP pública: ADR-003)."
  type        = list(string)
}

variable "security_group_ids" {
  description = "Security groups de las tareas (ecs-sg)."
  type        = list(string)
}

variable "execution_role_arn" {
  description = "Rol con el que ECS baja la imagen, escribe logs y lee secretos (LabRole)."
  type        = string
}

variable "task_role_arn" {
  description = "Rol que usa el código dentro del contenedor (LabRole)."
  type        = string
}

# --- Qué corre ---

variable "image" {
  description = "Imagen completa: <registro>/tero/<servicio>:<SHA>."
  type        = string
}

variable "container_port" {
  description = "Puerto en el que escucha la aplicación."
  type        = number
  default     = 8080
}

variable "cpu" {
  description = "CPU de la tarea en unidades de Fargate (256 = 0,25 vCPU)."
  type        = number
  default     = 256
}

variable "memory" {
  description = "Memoria de la tarea en MB."
  type        = number
  default     = 512
}

variable "desired_count" {
  description = "Cantidad de tareas corriendo."
  type        = number
  default     = 1
}

variable "environment" {
  description = "Variables de entorno sin secretos: nombre => valor."
  type        = map(string)
  default     = {}
}

variable "secrets" {
  description = "Variables que salen de Secrets Manager: nombre => ARN con clave (<arn>:password::)."
  type        = map(string)
  default     = {}
}

# --- Cómo se lo encuentra ---

variable "service_discovery_namespace_id" {
  description = "Namespace de Cloud Map: el servicio queda como <name>.<namespace>."
  type        = string
}

variable "target_group_arn" {
  description = "Target group del ALB, solo para los servicios expuestos (ui y admin). null = sin ALB."
  type        = string
  default     = null
}

variable "log_retention_days" {
  description = "Días que se guardan los logs en CloudWatch."
  type        = number
  default     = 7
}
