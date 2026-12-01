# Un repositorio de ECR por servicio, compartido por dev, test y prod.
# La imagen se construye una vez (tag = SHA del commit) y se promueve sin reconstruir.
resource "aws_ecr_repository" "this" {
  for_each = var.services

  name = "${var.project}/${each.key}"

  # Un tag no se puede volver a usar: el SHA identifica siempre la misma imagen
  image_tag_mutability = "IMMUTABLE"

  # Escaneo básico de vulnerabilidades al subir cada imagen (complementa a Trivy en CI)
  image_scanning_configuration {
    scan_on_push = true
  }

  encryption_configuration {
    encryption_type = "AES256"
  }

  # Permite destruir el repositorio aunque tenga imágenes (entorno de laboratorio)
  force_delete = true
}

# Limpieza automática: controla el costo de almacenamiento en el Learner Lab
resource "aws_ecr_lifecycle_policy" "this" {
  for_each = aws_ecr_repository.this

  repository = each.value.name

  policy = jsonencode({
    rules = [
      {
        rulePriority = 1
        description  = "Borrar imágenes sin tag después de 1 día"
        selection = {
          tagStatus   = "untagged"
          countType   = "sinceImagePushed"
          countUnit   = "days"
          countNumber = 1
        }
        action = { type = "expire" }
      },
      {
        rulePriority = 2
        description  = "Conservar solo las últimas ${var.images_to_keep} imágenes"
        selection = {
          tagStatus   = "any"
          countType   = "imageCountMoreThan"
          countNumber = var.images_to_keep
        }
        action = { type = "expire" }
      }
    ]
  })
}

# Cuenta con la que corre Terraform: arma la dirección del registro en los outputs
data "aws_caller_identity" "current" {}
