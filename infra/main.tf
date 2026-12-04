# Identidad de la cuenta con la que corre Terraform (para el ID de cuenta en outputs y nombres)
data "aws_caller_identity" "current" {}

# Lo van a usar las tareas de ECS (IAC-3) y la Lambda (semana 5).
data "aws_iam_role" "lab" {
  name = "LabRole"
}

locals {
  # Prefijo común para nombrar recursos: tero-dev, tero-test, tero-prod
  name_prefix = "${var.project}-${var.environment}"
}

# Red del ambiente: VPC, subnets públicas y privadas, security groups (IAC-2)
module "network" {
  source = "./modules/network"

  name_prefix     = local.name_prefix
  vpc_cidr        = var.vpc_cidr
  public_subnets  = var.public_subnets
  private_subnets = var.private_subnets

  # Un puerto por microservicio en el ALB interno (alb.tf)
  internal_lb_ports = {
    from = min(values(local.internal_ports)...)
    to   = max(values(local.internal_ports)...)
  }
}

# Próximos módulos:
# IAC-3: ECS Fargate, ECR y ALB (usan module.network.public_subnet_ids y los security groups)

# Datos del ambiente: RDS PostgreSQL y Redis en las subnets privadas (IAC-4)
module "data" {
  source = "./modules/data"

  name_prefix             = local.name_prefix
  private_subnet_ids      = module.network.private_subnet_ids
  rds_security_group_id   = module.network.rds_security_group_id
  redis_security_group_id = module.network.redis_security_group_id

  db_instance_class        = var.db_instance_class
  db_backup_retention_days = var.db_backup_retention_days
  redis_node_type          = var.redis_node_type
}
