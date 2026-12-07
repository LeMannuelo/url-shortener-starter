# APIs que usa el proyecto. Un proyecto nuevo viene con casi todas apagadas.
locals {
  apis = [
    "artifactregistry.googleapis.com",     # registro de imágenes Docker
    "cloudbuild.googleapis.com",           # construye las imágenes en la nube
    "cloudresourcemanager.googleapis.com", # leer y cambiar el IAM del proyecto
    "iam.googleapis.com",                  # cuentas de servicio
    "run.googleapis.com",                  # Cloud Run
    "secretmanager.googleapis.com",        # Secret Manager
    "sqladmin.googleapis.com",             # Cloud SQL
  ]
}

resource "google_project_service" "apis" {
  for_each = toset(local.apis)
  service  = each.value

  # Al destruir no se apagan las APIs: apagarlas es lento y puede romper otros recursos
  disable_on_destroy = false
}
