# IAC-8: tarea one-off que crea catalogdb, cartdb y cart_items en RDS.
# Se ejecuta con scripts/db-init.sh (aws ecs run-task) después del apply.

resource "aws_cloudwatch_log_group" "db_init" {
  name              = "/${local.name_prefix}/db-init"
  retention_in_days = 7
}

resource "aws_ecs_task_definition" "db_init" {
  family                   = "${local.name_prefix}-db-init"
  requires_compatibilities = ["FARGATE"]
  network_mode             = "awsvpc"
  cpu                      = 256
  memory                   = 512
  execution_role_arn       = data.aws_iam_role.lab.arn
  task_role_arn            = data.aws_iam_role.lab.arn

  container_definitions = jsonencode([
    {
      name      = "db-init"
      image     = "public.ecr.aws/docker/library/postgres:16-alpine"
      essential = true

      command = ["sh", "-c", "printf '%s\\n' \"$INIT_SQL\" | psql -v ON_ERROR_STOP=1"]

      environment = [
        { name = "PGHOST", value = module.data.db_address },
        { name = "PGPORT", value = "5432" },
        { name = "PGDATABASE", value = "orders" },
        { name = "INIT_SQL", value = file("${path.module}/db-init.sql") },
      ]

      secrets = [
        { name = "PGUSER", valueFrom = "${local.db_secret}:username::" },
        { name = "PGPASSWORD", valueFrom = "${local.db_secret}:password::" },
      ]

      logConfiguration = {
        logDriver = "awslogs"
        options = {
          awslogs-group         = aws_cloudwatch_log_group.db_init.name
          awslogs-region        = var.aws_region
          awslogs-stream-prefix = "db-init"
        }
      }
    }
  ])
}
