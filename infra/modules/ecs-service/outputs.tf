output "service_name" {
  description = "Nombre del servicio de ECS (para aws ecs update-service en CI-3 y el runbook de rollback)."
  value       = aws_ecs_service.this.name
}

output "task_definition_arn" {
  description = "Revisión de la task definition desplegada."
  value       = aws_ecs_task_definition.this.arn
}

output "log_group_name" {
  description = "Log group de CloudWatch del servicio (OBS-1)."
  value       = aws_cloudwatch_log_group.this.name
}
