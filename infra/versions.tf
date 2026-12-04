terraform {
  required_version = ">= 1.10"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
    # Contraseñas aleatorias para los secretos del admin (ADR-004)
    random = {
      source  = "hashicorp/random"
      version = "~> 3.6"
    }
  }

  # Configuración parcial: los datos concretos llegan con -backend-config=envs/<env>.backend.hcl
  backend "s3" {}
}
