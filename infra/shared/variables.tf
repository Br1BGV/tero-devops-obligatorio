variable "project" {
  description = "Nombre del proyecto; prefijo de los repositorios (tero/<servicio>)."
  type        = string
  default     = "tero"
}

variable "aws_region" {
  description = "Región de AWS donde se crean los repositorios."
  type        = string
  default     = "us-east-1"
}

variable "services" {
  description = "Servicios con imagen propia: se crea un repositorio de ECR por cada uno."
  type        = set(string)
  default     = ["ui", "admin", "catalog", "carts", "checkout", "orders"]
}

variable "images_to_keep" {
  description = "Cantidad de imágenes que conserva cada repositorio; las más viejas se borran solas."
  type        = number
  default     = 10

  validation {
    condition     = var.images_to_keep >= 1
    error_message = "images_to_keep debe ser al menos 1."
  }
}
