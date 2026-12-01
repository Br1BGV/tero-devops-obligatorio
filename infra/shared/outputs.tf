output "registry" {
  description = "Registro de ECR de la cuenta (para docker login en CI)."
  value       = "${data.aws_caller_identity.current.account_id}.dkr.ecr.${var.aws_region}.amazonaws.com"
}

output "repository_urls" {
  description = "URL de cada repositorio, por servicio (para docker tag y docker push)."
  value       = { for name, repo in aws_ecr_repository.this : name => repo.repository_url }
}
