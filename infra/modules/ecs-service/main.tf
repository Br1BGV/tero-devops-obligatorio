# Logs del contenedor en CloudWatch: /<prefijo>/<servicio>, por ejemplo /tero-dev/catalog
resource "aws_cloudwatch_log_group" "this" {
  name              = "/${var.name_prefix}/${var.name}"
  retention_in_days = var.log_retention_days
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

# Cómo lo encuentran los demás servicios: <servicio>.<namespace> (Cloud Map)
resource "aws_service_discovery_service" "this" {
  name          = var.name
  force_destroy = true

  dns_config {
    namespace_id   = var.service_discovery_namespace_id
    routing_policy = "MULTIVALUE"

    dns_records {
      type = "A"
      ttl  = 10
    }
  }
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

  service_registries {
    registry_arn = aws_service_discovery_service.this.arn
  }

  # Solo ui y admin se registran en el ALB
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
