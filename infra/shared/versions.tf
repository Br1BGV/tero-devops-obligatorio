terraform {
  required_version = ">= 1.10"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
  }

  # Configuración parcial: los datos llegan con -backend-config=../envs/shared.backend.hcl
  backend "s3" {}
}
