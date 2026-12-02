output "db_address" {
  description = "Hostname de RDS (DB_HOST y equivalentes en catalog, carts, orders y admin)."
  value       = aws_db_instance.this.address
}

output "db_port" {
  description = "Puerto de PostgreSQL."
  value       = aws_db_instance.this.port
}

output "db_name" {
  description = "Base creada por RDS al iniciar (orders)."
  value       = aws_db_instance.this.db_name
}

output "db_master_secret_arn" {
  description = "ARN del secreto de Secrets Manager con username y password de RDS (lo lee ECS, ADR-004)."
  value       = aws_db_instance.this.master_user_secret[0].secret_arn
}

output "redis_address" {
  description = "Hostname del nodo de Redis."
  value       = aws_elasticache_cluster.this.cache_nodes[0].address
}

output "redis_url" {
  description = "URL de Redis para checkout (RETAIL_CHECKOUT_PERSISTENCE_REDIS_URL)."
  value       = "redis://${aws_elasticache_cluster.this.cache_nodes[0].address}:${aws_elasticache_cluster.this.port}"
}
