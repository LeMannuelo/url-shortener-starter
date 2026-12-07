# Registro de imágenes y construcción con Cloud Build (no hace falta Docker local).

resource "google_artifact_registry_repository" "imagenes" {
  repository_id = "shortener"
  location      = var.region
  format        = "DOCKER"

  # Sin políticas de limpieza: las imágenes son pequeñas (Artifact Registry incluye 0,5 GB
  # gratis) y la regla "older_than" provoca un cambio fantasma en cada plan con este proveedor.

  depends_on = [google_project_service.apis]
}

# Bucket donde gcloud sube el código fuente antes de construir.
# Sin él, Cloud Build crearía por su cuenta un bucket que no estaría en Terraform.
resource "google_storage_bucket" "fuentes" {
  name                        = "${var.project_id}-fuentes-build"
  location                    = var.region
  uniform_bucket_level_access = true
  public_access_prevention    = "enforced"
  force_destroy               = true # terraform destroy lo borra aunque tenga archivos

  lifecycle_rule {
    condition {
      age = 1 # el código subido solo se necesita durante la construcción
    }
    action {
      type = "Delete"
    }
  }
}

# Cuenta de servicio propia para construir, con lo justo:
# leer el código del bucket, subir imágenes al registro y escribir logs.
resource "google_service_account" "build" {
  account_id   = "build-imagenes"
  display_name = "Cloud Build: construye las imágenes"
  depends_on   = [google_project_service.apis]
}

resource "google_storage_bucket_iam_member" "build_lee_fuentes" {
  bucket = google_storage_bucket.fuentes.name
  role   = "roles/storage.objectViewer"
  member = google_service_account.build.member
}

resource "google_artifact_registry_repository_iam_member" "build_sube_imagenes" {
  repository = google_artifact_registry_repository.imagenes.name
  location   = google_artifact_registry_repository.imagenes.location
  role       = "roles/artifactregistry.writer"
  member     = google_service_account.build.member
}

resource "google_project_iam_member" "build_escribe_logs" {
  project = var.project_id
  role    = "roles/logging.logWriter"
  member  = google_service_account.build.member
}

# Los permisos de IAM tardan un poco en propagarse: esperar antes de construir
resource "time_sleep" "propagar_iam_build" {
  create_duration = "60s"
  depends_on = [
    google_storage_bucket_iam_member.build_lee_fuentes,
    google_artifact_registry_repository_iam_member.build_sube_imagenes,
    google_project_iam_member.build_escribe_logs,
  ]
}

locals {
  servicios = toset(["backend", "frontend"])

  # Archivos que entran en la imagen (los mismos que deja pasar el .dockerignore)
  fuentes = {
    for s in local.servicios : s => sort([
      for f in fileset("${path.module}/../app/${s}", "**") : f
      if !startswith(f, "tests/") && !strcontains(f, "__pycache__") && !startswith(f, ".pytest_cache")
    ])
  }

  # Etiqueta = hash del código: si el código cambia, cambia la etiqueta y se reconstruye
  etiqueta = {
    for s in local.servicios : s => substr(sha256(join("\n", [
      for f in local.fuentes[s] : "${f}:${filesha256("${path.module}/../app/${s}/${f}")}"
    ])), 0, 12)
  }

  imagen = {
    for s in local.servicios :
    s => "${var.region}-docker.pkg.dev/${var.project_id}/${google_artifact_registry_repository.imagenes.repository_id}/${s}:${local.etiqueta[s]}"
  }
}

# Construye cada imagen con Cloud Build. Se vuelve a ejecutar solo si cambia la etiqueta.
resource "terraform_data" "imagen" {
  for_each = local.servicios

  triggers_replace = local.imagen[each.key]
  input            = local.imagen[each.key] # Cloud Run lee la imagen de aquí (y así espera al build)

  # Sin comillas en las rutas: en Windows, cmd se las pasaría a gcloud como parte del nombre.
  # (Las rutas del repositorio no tienen espacios.)
  provisioner "local-exec" {
    command = join(" ", [
      "gcloud builds submit ${path.module}/../app/${each.key}",
      "--project=${var.project_id}",
      "--config=${path.module}/cloudbuild.yaml",
      "--substitutions=_IMAGEN=${local.imagen[each.key]}",
      "--gcs-source-staging-dir=gs://${google_storage_bucket.fuentes.name}/fuentes",
      "--service-account=${google_service_account.build.id}",
      "--quiet",
    ])
  }

  depends_on = [time_sleep.propagar_iam_build]
}
