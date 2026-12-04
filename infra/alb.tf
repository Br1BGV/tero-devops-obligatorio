# --- Application Load Balancer: única entrada desde internet (IAC-3) ---

resource "aws_lb" "this" {
  name               = "${local.name_prefix}-alb"
  load_balancer_type = "application"
  internal           = false
  security_groups    = [module.network.alb_security_group_id]
  subnets            = module.network.public_subnet_ids
}

# target_type = "ip": en Fargate el ALB apunta a la IP de cada tarea
resource "aws_lb_target_group" "ui" {
  name                 = "${local.name_prefix}-ui"
  port                 = 8080
  protocol             = "HTTP"
  target_type          = "ip"
  vpc_id               = module.network.vpc_id
  deregistration_delay = 10

  health_check {
    path                = "/health"
    matcher             = "200"
    interval            = 15
    healthy_threshold   = 2
    unhealthy_threshold = 3
  }
}

resource "aws_lb_target_group" "admin" {
  name                 = "${local.name_prefix}-admin"
  port                 = 8080
  protocol             = "HTTP"
  target_type          = "ip"
  vpc_id               = module.network.vpc_id
  deregistration_delay = 10

  health_check {
    path                = "/health"
    matcher             = "200"
    interval            = 15
    healthy_threshold   = 2
    unhealthy_threshold = 3
  }
}

# Tienda: http://<alb>/
resource "aws_lb_listener" "http" {
  load_balancer_arn = aws_lb.this.arn
  port              = 80
  protocol          = "HTTP"

  default_action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.ui.arn
  }
}

# Panel de administración: http://<alb>:8081/ (decisión 2b; mejora: limitar por IP)
resource "aws_lb_listener" "admin" {
  load_balancer_arn = aws_lb.this.arn
  port              = 8081
  protocol          = "HTTP"

  default_action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.admin.arn
  }
}

# --- ALB interno: los microservicios se llaman a través de él (ADR-005) ---
# Reemplaza a Cloud Map, que el Learner Lab no permite usar.

locals {
  # Puerto del ALB interno para cada servicio que llaman los demás
  internal_ports = {
    catalog  = 9001
    carts    = 9002
    checkout = 9003
    orders   = 9004
  }
}

resource "aws_lb" "internal" {
  name               = "${local.name_prefix}-internal"
  load_balancer_type = "application"
  internal           = true # solo tiene IP privada: no se alcanza desde internet
  security_groups    = [module.network.internal_alb_security_group_id]
  subnets            = module.network.public_subnet_ids
}

resource "aws_lb_target_group" "internal" {
  for_each = local.internal_ports

  name                 = "${local.name_prefix}-${each.key}"
  port                 = 8080
  protocol             = "HTTP"
  target_type          = "ip"
  vpc_id               = module.network.vpc_id
  deregistration_delay = 10

  health_check {
    path                = "/health"
    matcher             = "200"
    interval            = 15
    healthy_threshold   = 2
    unhealthy_threshold = 3
  }
}

# http://<alb interno>:<puerto> -> tareas del servicio en el 8080
resource "aws_lb_listener" "internal" {
  for_each = local.internal_ports

  load_balancer_arn = aws_lb.internal.arn
  port              = each.value
  protocol          = "HTTP"

  default_action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.internal[each.key].arn
  }
}
