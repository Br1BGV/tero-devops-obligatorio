output "account_id" {
  description = "ID de la cuenta de AWS donde se desplegó la infraestructura."
  value       = data.aws_caller_identity.current.account_id
}

output "environment" {
  description = "Ambiente desplegado (dev, test o prod)."
  value       = var.environment
}

output "name_prefix" {
  description = "Prefijo usado en los nombres de los recursos de este ambiente."
  value       = local.name_prefix
}

output "lab_role_arn" {
  description = "ARN del LabRole que usan ECS y Lambda (el Learner Lab no permite crear roles)."
  value       = data.aws_iam_role.lab.arn
}

output "vpc_id" {
  description = "ID de la VPC del ambiente."
  value       = module.network.vpc_id
}

output "public_subnet_ids" {
  description = "Subnets públicas del ambiente (ALB y tareas de ECS)."
  value       = module.network.public_subnet_ids
}

output "private_subnet_ids" {
  description = "Subnets privadas del ambiente (RDS y Redis)."
  value       = module.network.private_subnet_ids
}

output "db_address" {
  description = "Hostname de RDS PostgreSQL del ambiente."
  value       = module.data.db_address
}

output "db_master_secret_arn" {
  description = "ARN del secreto de Secrets Manager con las credenciales de RDS (ADR-004)."
  value       = module.data.db_master_secret_arn
}

output "redis_url" {
  description = "URL de Redis para checkout."
  value       = module.data.redis_url
}

output "alb_url" {
  description = "URL pública de la tienda (ui). El admin está en el mismo host, puerto 8081."
  value       = "http://${aws_lb.this.dns_name}"
}

output "ecs_cluster_name" {
  description = "Cluster de ECS del ambiente (CI-3, runbooks y db-init)."
  value       = aws_ecs_cluster.this.name
}

output "ecs_security_group_id" {
  description = "Security group de las tareas (para tareas one-off como db-init)."
  value       = module.network.ecs_security_group_id
}

output "db_init_task_definition" {
  description = "Task definition de IAC-8 (crear catalogdb, cartdb y cart_items)."
  value       = aws_ecs_task_definition.db_init.family
}

output "alerts_topic_arn" {
  description = "Tópico de SNS de alertas del ambiente (SRV-1 y alarmas de OBS-4)."
  value       = module.notifications.topic_arn
}

output "notifier_function_name" {
  description = "Lambda notificadora, para probarla con aws lambda invoke (SRV-2)."
  value       = module.notifications.function_name
}

output "dashboard_url" {
  description = "Dashboard de operación del ambiente en CloudWatch (OBS-3)."
  value       = "https://${var.aws_region}.console.aws.amazon.com/cloudwatch/home?region=${var.aws_region}#dashboards/dashboard/${aws_cloudwatch_dashboard.this.dashboard_name}"
}

output "alarm_names" {
  description = "Alarmas del ambiente (OBS-4). Para la demo: aws cloudwatch set-alarm-state."
  value = [
    aws_cloudwatch_metric_alarm.ui_sin_hosts_sanos.alarm_name,
    aws_cloudwatch_metric_alarm.alb_5xx.alarm_name,
    aws_cloudwatch_metric_alarm.alb_latencia_p95.alarm_name,
  ]
}
