output "topic_arn" {
  description = "Tópico de SNS de alertas del ambiente (también lo usan las alarmas de OBS-4)."
  value       = aws_sns_topic.alerts.arn
}

output "function_name" {
  description = "Nombre de la Lambda notificadora, para probarla con aws lambda invoke."
  value       = aws_lambda_function.notifier.function_name
}

output "rule_names" {
  description = "Reglas de EventBridge que disparan la Lambda."
  value       = [for r in aws_cloudwatch_event_rule.this : r.name]
}
