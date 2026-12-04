# Notificador de Tero (SRV-1, ADR-006): EventBridge -> Lambda -> SNS (email).
# Una sola Lambda arma mensajes legibles para tres tipos de evento:
# hallazgos del escaneo de ECR, tareas de ECS detenidas por error y alarmas de CloudWatch.

resource "aws_sns_topic" "alerts" {
  name = "${var.name_prefix}-alertas"
}

# AWS manda un mail de confirmación: la suscripción queda pendiente hasta que se acepta
resource "aws_sns_topic_subscription" "email" {
  topic_arn = aws_sns_topic.alerts.arn
  protocol  = "email"
  endpoint  = var.alert_email
}

# --- Lambda ---

# El zip queda en build/ (ignorado por git). El workflow de Terraform lo guarda
# junto con el plan, porque el apply corre en otro job.
data "archive_file" "notifier" {
  type        = "zip"
  source_file = "${path.module}/lambda/notifier.py"
  output_path = "${path.module}/build/notifier.zip"
}

resource "aws_cloudwatch_log_group" "notifier" {
  name              = "/aws/lambda/${var.name_prefix}-notifier"
  retention_in_days = var.log_retention_days
}

resource "aws_lambda_function" "notifier" {
  function_name    = "${var.name_prefix}-notifier"
  description      = "Notificaciones de ECR, ECS y alarmas hacia SNS (SRV-1)"
  role             = var.lambda_role_arn
  runtime          = "python3.12"
  handler          = "notifier.handler"
  filename         = data.archive_file.notifier.output_path
  source_code_hash = data.archive_file.notifier.output_base64sha256
  timeout          = 10
  memory_size      = 128

  environment {
    variables = {
      TOPIC_ARN   = aws_sns_topic.alerts.arn
      ENVIRONMENT = var.environment
      RUNBOOK_URL = var.runbook_url
    }
  }

  depends_on = [aws_cloudwatch_log_group.notifier]
}

# --- Reglas de EventBridge ---

locals {
  rules = merge(
    {
      # Tareas de un servicio que no arrancan o se caen (no los reemplazos normales de un deploy)
      ecs-tareas-fallidas = {
        description = "Tareas de ECS de ${var.name_prefix} detenidas por error"
        pattern = {
          source        = ["aws.ecs"]
          "detail-type" = ["ECS Task State Change"]
          detail = {
            clusterArn = [var.cluster_arn]
            group      = [{ prefix = "service:" }]
            lastStatus = ["STOPPED"]
            stopCode   = ["TaskFailedToStart", "EssentialContainerExited"]
          }
        }
      }
      # Alarmas del ambiente (OBS-4), al dispararse y al resolverse
      alarmas = {
        description = "Cambios de estado de las alarmas de ${var.name_prefix}"
        pattern = {
          source        = ["aws.cloudwatch"]
          "detail-type" = ["CloudWatch Alarm State Change"]
          detail = {
            alarmName = [{ prefix = "${var.name_prefix}-" }]
            state     = { value = ["ALARM", "OK"] }
          }
        }
      }
    },
    # ECR es compartido por los tres ambientes: esta regla se activa en uno solo
    var.ecr_findings_enabled ? {
      ecr-hallazgos = {
        description = "Escaneos de ECR de las imagenes tero/*"
        pattern = {
          source        = ["aws.ecr"]
          "detail-type" = ["ECR Image Scan"]
          detail = {
            "scan-status"     = ["COMPLETE"]
            "repository-name" = [{ prefix = "tero/" }]
          }
        }
      }
    } : {}
  )
}

resource "aws_cloudwatch_event_rule" "this" {
  for_each = local.rules

  name          = "${var.name_prefix}-${each.key}"
  description   = each.value.description
  event_pattern = jsonencode(each.value.pattern)
}

resource "aws_cloudwatch_event_target" "this" {
  for_each = local.rules

  rule = aws_cloudwatch_event_rule.this[each.key].name
  arn  = aws_lambda_function.notifier.arn
}

resource "aws_lambda_permission" "events" {
  for_each = local.rules

  statement_id  = "eventbridge-${each.key}"
  action        = "lambda:InvokeFunction"
  function_name = aws_lambda_function.notifier.function_name
  principal     = "events.amazonaws.com"
  source_arn    = aws_cloudwatch_event_rule.this[each.key].arn
}
