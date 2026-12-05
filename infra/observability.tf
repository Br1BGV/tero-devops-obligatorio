# --- Observabilidad: dashboard (OBS-3) y alarmas (OBS-4) ---
# Las alarmas no tienen alarm_actions: la regla "alarmas" de EventBridge (SRV-1)
# toma cualquier alarma tero-<env>-* y la Lambda manda el mail con el link a
# docs/runbooks/alertas.md, al dispararse y al resolverse.

locals {
  service_names = sort(keys(local.services))
  app_namespace = "Tero/${local.name_prefix}"
  alb_dimension = aws_lb.this.arn_suffix
}

resource "aws_cloudwatch_dashboard" "this" {
  dashboard_name = local.name_prefix

  dashboard_body = jsonencode({
    widgets = [
      {
        type   = "text"
        x      = 0
        y      = 0
        width  = 24
        height = 2
        properties = {
          markdown = "## ${local.name_prefix}: operación\nInfraestructura (ECS y ALB público) arriba; métricas de aplicación (logs JSON, OBS-2) abajo. Alarmas: `${local.name_prefix}-ui-sin-hosts-sanos`, `${local.name_prefix}-alb-5xx` y `${local.name_prefix}-alb-latencia-p95` (runbook: docs/runbooks/alertas.md)."
        }
      },
      {
        type   = "metric"
        x      = 0
        y      = 2
        width  = 8
        height = 6
        properties = {
          title   = "CPU por servicio (%)"
          region  = var.aws_region
          view    = "timeSeries"
          stat    = "Average"
          period  = 60
          metrics = [for s in local.service_names : ["AWS/ECS", "CPUUtilization", "ClusterName", aws_ecs_cluster.this.name, "ServiceName", s]]
        }
      },
      {
        type   = "metric"
        x      = 8
        y      = 2
        width  = 8
        height = 6
        properties = {
          title   = "Memoria por servicio (%)"
          region  = var.aws_region
          view    = "timeSeries"
          stat    = "Average"
          period  = 60
          metrics = [for s in local.service_names : ["AWS/ECS", "MemoryUtilization", "ClusterName", aws_ecs_cluster.this.name, "ServiceName", s]]
        }
      },
      {
        type   = "metric"
        x      = 16
        y      = 2
        width  = 8
        height = 6
        properties = {
          title  = "Red por servicio (bytes/s, entrada y salida)"
          region = var.aws_region
          view   = "timeSeries"
          stat   = "Average"
          period = 60
          metrics = concat(
            [for s in local.service_names : ["ECS/ContainerInsights", "NetworkRxBytes", "ClusterName", aws_ecs_cluster.this.name, "ServiceName", s, { label = "${s} rx" }]],
            [for s in local.service_names : ["ECS/ContainerInsights", "NetworkTxBytes", "ClusterName", aws_ecs_cluster.this.name, "ServiceName", s, { label = "${s} tx" }]],
          )
        }
      },
      {
        type   = "metric"
        x      = 0
        y      = 8
        width  = 8
        height = 6
        properties = {
          title  = "ALB público: requests y 5xx"
          region = var.aws_region
          view   = "timeSeries"
          stat   = "Sum"
          period = 60
          metrics = [
            ["AWS/ApplicationELB", "RequestCount", "LoadBalancer", local.alb_dimension],
            ["AWS/ApplicationELB", "HTTPCode_Target_5XX_Count", "LoadBalancer", local.alb_dimension],
            ["AWS/ApplicationELB", "HTTPCode_ELB_5XX_Count", "LoadBalancer", local.alb_dimension],
          ]
        }
      },
      {
        type   = "metric"
        x      = 8
        y      = 8
        width  = 8
        height = 6
        properties = {
          title  = "ALB público: latencia (s)"
          region = var.aws_region
          view   = "timeSeries"
          period = 60
          metrics = [
            ["AWS/ApplicationELB", "TargetResponseTime", "LoadBalancer", local.alb_dimension, { stat = "p95", label = "p95" }],
            ["AWS/ApplicationELB", "TargetResponseTime", "LoadBalancer", local.alb_dimension, { stat = "Average", label = "promedio" }],
          ]
        }
      },
      {
        type   = "metric"
        x      = 16
        y      = 8
        width  = 8
        height = 6
        properties = {
          title  = "Hosts sanos (ui y admin)"
          region = var.aws_region
          view   = "timeSeries"
          stat   = "Minimum"
          period = 60
          metrics = [
            ["AWS/ApplicationELB", "HealthyHostCount", "TargetGroup", aws_lb_target_group.ui.arn_suffix, "LoadBalancer", local.alb_dimension, { label = "ui" }],
            ["AWS/ApplicationELB", "HealthyHostCount", "TargetGroup", aws_lb_target_group.admin.arn_suffix, "LoadBalancer", local.alb_dimension, { label = "admin" }],
          ]
        }
      },
      {
        type   = "metric"
        x      = 0
        y      = 14
        width  = 8
        height = 6
        properties = {
          title   = "App: requests por servicio"
          region  = var.aws_region
          view    = "timeSeries"
          stat    = "Sum"
          period  = 60
          metrics = [for s in local.service_names : [local.app_namespace, "Requests", "Service", s]]
        }
      },
      {
        type   = "metric"
        x      = 8
        y      = 14
        width  = 8
        height = 6
        properties = {
          title   = "App: errores (4xx y 5xx) por servicio"
          region  = var.aws_region
          view    = "timeSeries"
          stat    = "Sum"
          period  = 60
          metrics = [for s in local.service_names : [local.app_namespace, "Errors", "Service", s]]
        }
      },
      {
        type   = "metric"
        x      = 16
        y      = 14
        width  = 8
        height = 6
        properties = {
          title   = "App: latencia p95 por servicio (ms)"
          region  = var.aws_region
          view    = "timeSeries"
          stat    = "p95"
          period  = 60
          metrics = [for s in local.service_names : [local.app_namespace, "Latency", "Service", s]]
        }
      },
    ]
  })
}

# Alarma 1: la tienda no tiene ninguna tarea sana detrás del ALB.
# Sin datos cuenta como problema: si no hay métrica, no hay tienda.
resource "aws_cloudwatch_metric_alarm" "ui_sin_hosts_sanos" {
  alarm_name          = "${local.name_prefix}-ui-sin-hosts-sanos"
  alarm_description   = "La tienda (ui) no tiene tareas sanas en el ALB público. Runbook: docs/runbooks/alertas.md"
  namespace           = "AWS/ApplicationELB"
  metric_name         = "HealthyHostCount"
  statistic           = "Minimum"
  period              = 60
  evaluation_periods  = 2
  threshold           = 1
  comparison_operator = "LessThanThreshold"
  treat_missing_data  = "breaching"

  dimensions = {
    LoadBalancer = local.alb_dimension
    TargetGroup  = aws_lb_target_group.ui.arn_suffix
  }
}

# Alarma 2: los servicios detrás del ALB público devuelven errores 5xx.
# Sin tráfico no hay datos, y eso no es un problema.
resource "aws_cloudwatch_metric_alarm" "alb_5xx" {
  alarm_name          = "${local.name_prefix}-alb-5xx"
  alarm_description   = "Más de 5 respuestas 5xx de los servicios en 5 minutos en el ALB público. Runbook: docs/runbooks/alertas.md"
  namespace           = "AWS/ApplicationELB"
  metric_name         = "HTTPCode_Target_5XX_Count"
  statistic           = "Sum"
  period              = 300
  evaluation_periods  = 1
  threshold           = 5
  comparison_operator = "GreaterThanThreshold"
  treat_missing_data  = "notBreaching"

  dimensions = {
    LoadBalancer = local.alb_dimension
  }
}

# Alarma 3 (rendimiento): la tienda responde, pero lenta.
# p95 del tiempo de respuesta de los targets del ALB público, en segundos.
resource "aws_cloudwatch_metric_alarm" "alb_latencia_p95" {
  alarm_name          = "${local.name_prefix}-alb-latencia-p95"
  alarm_description   = "El p95 del tiempo de respuesta del ALB público supera 1 segundo durante 5 minutos. Runbook: docs/runbooks/alertas.md"
  namespace           = "AWS/ApplicationELB"
  metric_name         = "TargetResponseTime"
  extended_statistic  = "p95"
  period              = 300
  evaluation_periods  = 1
  threshold           = 1
  comparison_operator = "GreaterThanThreshold"
  treat_missing_data  = "notBreaching"

  dimensions = {
    LoadBalancer = local.alb_dimension
  }
}
