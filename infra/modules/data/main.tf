# --- PostgreSQL (RDS) ---

# En qué subnets puede vivir la base: las privadas del ambiente (dos zonas, lo exige RDS)
resource "aws_db_subnet_group" "this" {
  name       = "${var.name_prefix}-db"
  subnet_ids = var.private_subnet_ids

  tags = {
    Name = "${var.name_prefix}-db"
  }
}

# Configuración del motor. rds.force_ssl = 0 porque catalog, orders y admin
# se conectan sin SSL (riesgo aceptado: tráfico solo dentro de la VPC, ver README)
resource "aws_db_parameter_group" "this" {
  name   = "${var.name_prefix}-postgres${var.db_engine_version}"
  family = "postgres${var.db_engine_version}"

  parameter {
    name  = "rds.force_ssl"
    value = "0"
  }
}

resource "aws_db_instance" "this" {
  identifier     = "${var.name_prefix}-postgres"
  engine         = "postgres"
  engine_version = var.db_engine_version
  instance_class = var.db_instance_class

  allocated_storage = var.db_allocated_storage
  storage_type      = "gp3"
  storage_encrypted = true

  db_name  = var.db_name
  username = var.db_username
  # La contraseña la genera RDS y la guarda en Secrets Manager (ADR-004)
  manage_master_user_password = true

  db_subnet_group_name   = aws_db_subnet_group.this.name
  vpc_security_group_ids = [var.rds_security_group_id]
  parameter_group_name   = aws_db_parameter_group.this.name
  publicly_accessible    = false
  multi_az               = false

  backup_retention_period = var.db_backup_retention_days

  # Entorno de laboratorio: se puede destruir sin snapshot final ni protección
  skip_final_snapshot = true
  deletion_protection = false
  apply_immediately   = true
}

# --- Redis (ElastiCache) ---

resource "aws_elasticache_subnet_group" "this" {
  name       = "${var.name_prefix}-redis"
  subnet_ids = var.private_subnet_ids
}

# Un solo nodo: checkout lo usa para guardar el carrito durante la compra
resource "aws_elasticache_cluster" "this" {
  cluster_id           = "${var.name_prefix}-redis"
  engine               = "redis"
  engine_version       = var.redis_engine_version
  node_type            = var.redis_node_type
  num_cache_nodes      = 1
  port                 = 6379
  parameter_group_name = "default.redis7"

  subnet_group_name  = aws_elasticache_subnet_group.this.name
  security_group_ids = [var.redis_security_group_id]

  apply_immediately = true
}
