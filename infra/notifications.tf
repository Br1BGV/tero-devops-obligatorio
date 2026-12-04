# --- Notificaciones (SRV-1, ADR-006) ---
# EventBridge -> Lambda -> SNS (email): hallazgos de ECR, tareas de ECS
# detenidas por error y alarmas de CloudWatch del ambiente.

module "notifications" {
  source = "./modules/notifications"

  name_prefix          = local.name_prefix
  environment          = var.environment
  alert_email          = var.alert_email
  lambda_role_arn      = data.aws_iam_role.lab.arn
  cluster_arn          = aws_ecs_cluster.this.arn
  ecr_findings_enabled = var.alert_on_ecr_findings
}
