# --- Cluster y descubrimiento de servicios (IAC-3) ---

resource "aws_ecs_cluster" "this" {
  name = local.name_prefix

  # Métricas de CPU y memoria por servicio y tarea (base de OBS-2)
  setting {
    name  = "containerInsights"
    value = "enabled"
  }
}

# DNS privado de la VPC: cada servicio queda como <servicio>.tero-<env>.local
resource "aws_service_discovery_private_dns_namespace" "this" {
  name        = "${local.name_prefix}.local"
  description = "Descubrimiento de servicios de Tero (${var.environment})"
  vpc         = module.network.vpc_id
}

locals {
  registry     = "${data.aws_caller_identity.current.account_id}.dkr.ecr.${var.aws_region}.amazonaws.com"
  db_secret    = module.data.db_master_secret_arn
  db_endpoint  = "${module.data.db_address}:5432"
  admin_secret = aws_secretsmanager_secret.admin.arn

  # Reemplaza a http://catalog:8080 de docker-compose
  url = { for s in ["catalog", "carts", "checkout", "orders"] :
    s => "http://${s}.${aws_service_discovery_private_dns_namespace.this.name}:8080"
  }

  # Mismas variables que docker-compose.yml; las credenciales salen de Secrets Manager (ADR-004)
  services = {
    ui = {
      target_group = aws_lb_target_group.ui.arn
      environment = tomap({
        RETAIL_UI_ENDPOINTS_CATALOG  = local.url.catalog
        RETAIL_UI_ENDPOINTS_CARTS    = local.url.carts
        RETAIL_UI_ENDPOINTS_CHECKOUT = local.url.checkout
        RETAIL_UI_ENDPOINTS_ORDERS   = local.url.orders
      })
      secrets = tomap({})
    }
    admin = {
      target_group = aws_lb_target_group.admin.arn
      environment = tomap({
        DB_HOST = module.data.db_address
        DB_PORT = "5432"
      })
      secrets = tomap({
        DB_USER          = "${local.db_secret}:username::"
        DB_PASSWORD      = "${local.db_secret}:password::"
        ADMIN_USERNAME   = "${local.admin_secret}:username::"
        ADMIN_PASSWORD   = "${local.admin_secret}:password::"
        ADMIN_JWT_SECRET = "${local.admin_secret}:jwt_secret::"
      })
    }
    catalog = {
      target_group = null
      environment = tomap({
        GIN_MODE                            = "release"
        RETAIL_CATALOG_PERSISTENCE_PROVIDER = "postgres"
        RETAIL_CATALOG_PERSISTENCE_ENDPOINT = local.db_endpoint
        RETAIL_CATALOG_PERSISTENCE_DB_NAME  = "catalogdb"
      })
      secrets = tomap({
        RETAIL_CATALOG_PERSISTENCE_USER     = "${local.db_secret}:username::"
        RETAIL_CATALOG_PERSISTENCE_PASSWORD = "${local.db_secret}:password::"
      })
    }
    carts = {
      target_group = null
      environment = tomap({
        CART_PERSISTENCE_PROVIDER = "postgres"
        CART_POSTGRES_HOST        = module.data.db_address
        CART_POSTGRES_PORT        = "5432"
        CART_POSTGRES_DB          = "cartdb"
        PORT                      = "8080"
      })
      secrets = tomap({
        CART_POSTGRES_USER     = "${local.db_secret}:username::"
        CART_POSTGRES_PASSWORD = "${local.db_secret}:password::"
      })
    }
    orders = {
      target_group = null
      environment = tomap({
        GIN_MODE                           = "release"
        RETAIL_ORDERS_PERSISTENCE_ENDPOINT = local.db_endpoint
        RETAIL_ORDERS_PERSISTENCE_NAME     = "orders"
      })
      secrets = tomap({
        RETAIL_ORDERS_PERSISTENCE_USERNAME = "${local.db_secret}:username::"
        RETAIL_ORDERS_PERSISTENCE_PASSWORD = "${local.db_secret}:password::"
      })
    }
    checkout = {
      target_group = null
      environment = tomap({
        RETAIL_CHECKOUT_PERSISTENCE_PROVIDER  = "redis"
        RETAIL_CHECKOUT_PERSISTENCE_REDIS_URL = module.data.redis_url
        RETAIL_CHECKOUT_ENDPOINTS_ORDERS      = local.url.orders
      })
      secrets = tomap({})
    }
  }
}

# Un módulo, seis servicios
module "service" {
  source   = "./modules/ecs-service"
  for_each = local.services

  name        = each.key
  name_prefix = local.name_prefix
  aws_region  = var.aws_region

  cluster_arn                    = aws_ecs_cluster.this.arn
  subnet_ids                     = module.network.public_subnet_ids
  security_group_ids             = [module.network.ecs_security_group_id]
  execution_role_arn             = data.aws_iam_role.lab.arn
  task_role_arn                  = data.aws_iam_role.lab.arn
  service_discovery_namespace_id = aws_service_discovery_private_dns_namespace.this.id

  image            = "${local.registry}/tero/${each.key}:${var.image_tag}"
  desired_count    = var.service_desired_count
  environment      = each.value.environment
  secrets          = each.value.secrets
  target_group_arn = each.value.target_group
}
