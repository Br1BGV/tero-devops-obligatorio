provider "aws" {
  region = var.aws_region

  # Etiquetas automáticas en todos los recursos que las soportan
  default_tags {
    tags = {
      Project     = var.project
      Environment = "shared"
      ManagedBy   = "terraform"
    }
  }
}
