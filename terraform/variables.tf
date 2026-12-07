variable "project_id" {
  description = "ID del proyecto de Google Cloud"
  type        = string
  default     = "url-shortener-516820"
}

variable "region" {
  description = "Región donde se crean los recursos"
  type        = string
  default     = "us-central1"
}

variable "evaluador" {
  description = "Cuenta del evaluador (sección 5 del enunciado)"
  type        = string
  default     = "user:vdrestrepot@unal.edu.co"
}
