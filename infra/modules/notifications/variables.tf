variable "name_prefix" {
  description = "Prefijo del ambiente (tero-dev, tero-test, tero-prod)."
  type        = string
}

variable "environment" {
  description = "Ambiente (dev, test o prod), para el asunto de los mensajes."
  type        = string
}

variable "alert_email" {
  description = "Email que recibe las alertas. Hay que confirmar la suscripción una vez."
  type        = string
}

variable "lambda_role_arn" {
  description = "Rol de ejecución de la Lambda (LabRole: el Learner Lab no permite crear roles)."
  type        = string
}

variable "cluster_arn" {
  description = "Cluster de ECS cuyas tareas fallidas se notifican."
  type        = string
}

variable "ecr_findings_enabled" {
  description = "Notificar hallazgos CRITICAL o HIGH del escaneo de ECR. ECR es compartido: activarlo en un solo ambiente."
  type        = bool
  default     = false
}

variable "runbook_url" {
  description = "URL base de los runbooks, para el link del procedimiento de respuesta en cada alarma."
  type        = string
  default     = "https://github.com/Br1BGV/tero-devops-obligatorio/blob/main/docs/runbooks"
}

variable "log_retention_days" {
  description = "Días que se guardan los logs de la Lambda."
  type        = number
  default     = 7
}
