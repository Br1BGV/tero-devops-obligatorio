# Logs del contenedor en CloudWatch: /<prefijo>/<servicio>, por ejemplo /tero-dev/catalog
resource "aws_cloudwatch_log_group" "this" {
  name              = "/${var.name_prefix}/${var.name}"
  retention_in_days = var.log_retention_days
}

# Cada request JSON (OBS-1) pasa a una métrica (OBS-2). El namespace lleva el ambiente
# para que dev y test no se mezclen: los dos están en la misma cuenta.
# CPU y memoria no salen de acá: las publica ECS (Container Insights).

resource "aws_cloudwatch_log_metric_filter" "requests" {
  name           = "${var.name}-requests"
  log_group_name = aws_cloudwatch_log_group.this.name
  pattern        = "{ $.message = \"request\" }"

  metric_transformation {
    name      = "Requests"
    namespace = "Tero/${var.name_prefix}"
    value     = "1"
    unit      = "Count"
    dimensions = {
      Service = "$.service"
    }
  }
}

resource "aws_cloudwatch_log_metric_filter" "errors" {
  name           = "${var.name}-errors"
  log_group_name = aws_cloudwatch_log_group.this.name
  pattern        = "{ ($.message = \"request\") && ($.status >= 400) }"

  metric_transformation {
    name      = "Errors"
    namespace = "Tero/${var.name_prefix}"
    value     = "1"
    unit      = "Count"
    dimensions = {
      Service = "$.service"
    }
  }
}

resource "aws_cloudwatch_log_metric_filter" "latency" {
  name           = "${var.name}-latency"
  log_group_name = aws_cloudwatch_log_group.this.name
  pattern        = "{ ($.message = \"request\") && ($.latency_ms = *) }"

  metric_transformation {
    name      = "Latency"
    namespace = "Tero/${var.name_prefix}"
    value     = "$.latency_ms"
    unit      = "Milliseconds"
    dimensions = {
      Service = "$.service"
    }
  }
}

# Qué corre: imagen, recursos, variables, secretos y logs
resource "aws_ecs_task_definition" "this" {
  family                   = "${var.name_prefix}-${var.name}"
  requires_compatibilities = ["FARGATE"]
  network_mode             = "awsvpc"
  cpu                      = var.cpu
  memory                   = var.memory
  execution_role_arn       = var.execution_role_arn
  task_role_arn            = var.task_role_arn

  runtime_platform {
    operating_system_family = "LINUX"
    cpu_architecture        = "X86_64"
  }

  container_definitions = jsonencode([
    {
      name      = var.name
      image     = var.image
      essential = true

      portMappings = [
        { containerPort = var.container_port, protocol = "tcp" }
      ]

      # Valores visibles en la task definition (sin secretos)
      environment = [for k, v in var.environment : { name = k, value = v }]

      # Solo el ARN: ECS busca el valor en Secrets Manager al arrancar (ADR-004)
      secrets = [for k, v in var.secrets : { name = k, valueFrom = v }]

      logConfiguration = {
        logDriver = "awslogs"
        options = {
          awslogs-group         = aws_cloudwatch_log_group.this.name
          awslogs-region        = var.aws_region
          awslogs-stream-prefix = var.name
        }
      }
    }
  ])
}

# Cuántas copias mantener corriendo, dónde y detrás de qué
resource "aws_ecs_service" "this" {
  name            = var.name
  cluster         = var.cluster_arn
  task_definition = aws_ecs_task_definition.this.arn
  desired_count   = var.desired_count
  launch_type     = "FARGATE"
  propagate_tags  = "SERVICE"

  network_configuration {
    subnets          = var.subnet_ids
    security_groups  = var.security_group_ids
    assign_public_ip = true # sin NAT: la IP pública permite bajar la imagen de ECR (ADR-003)
  }

  # ui y admin van en el ALB público; catalog, carts, checkout y orders en el interno (ADR-005)
  dynamic "load_balancer" {
    for_each = var.target_group_arn == null ? [] : [var.target_group_arn]
    content {
      target_group_arn = load_balancer.value
      container_name   = var.name
      container_port   = var.container_port
    }
  }

  health_check_grace_period_seconds = var.target_group_arn == null ? null : 60

  # Si la versión nueva no arranca, ECS vuelve solo a la anterior
  deployment_circuit_breaker {
    enable   = true
    rollback = true
  }
}
