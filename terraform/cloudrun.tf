# Los dos servicios en Cloud Run, cada uno con su propia cuenta de servicio y
# solo los permisos que necesita (mínimo privilegio).

# ---------------------------------------------------------------- identidades

resource "google_service_account" "backend" {
  account_id   = "run-backend"
  display_name = "Cloud Run: backend"
  depends_on   = [google_project_service.apis]
}

resource "google_service_account" "frontend" {
  account_id   = "run-frontend"
  display_name = "Cloud Run: frontend"
  depends_on   = [google_project_service.apis]
}

# El backend lee los dos secretos; el frontend, solo el compartido.
# El permiso se da sobre cada secreto, no sobre todo el proyecto.
resource "google_secret_manager_secret_iam_member" "backend_db_password" {
  secret_id = google_secret_manager_secret.db_password.id
  role      = "roles/secretmanager.secretAccessor"
  member    = google_service_account.backend.member
}

resource "google_secret_manager_secret_iam_member" "backend_shared" {
  secret_id = google_secret_manager_secret.shared.id
  role      = "roles/secretmanager.secretAccessor"
  member    = google_service_account.backend.member
}

resource "google_secret_manager_secret_iam_member" "frontend_shared" {
  secret_id = google_secret_manager_secret.shared.id
  role      = "roles/secretmanager.secretAccessor"
  member    = google_service_account.frontend.member
}

# Conectarse a Cloud SQL por el conector
resource "google_project_iam_member" "backend_cloudsql" {
  project = var.project_id
  role    = "roles/cloudsql.client"
  member  = google_service_account.backend.member
}

# ---------------------------------------------------------------- backend

resource "google_cloud_run_v2_service" "backend" {
  name                = "shortener-backend"
  location            = var.region
  deletion_protection = false
  ingress             = "INGRESS_TRAFFIC_ALL"

  template {
    service_account = google_service_account.backend.email

    scaling {
      min_instance_count = 0 # escala a cero: sin tráfico no cobra
      max_instance_count = 2
    }

    # El conector de Cloud SQL expone la base como un socket Unix en /cloudsql
    volumes {
      name = "cloudsql"
      cloud_sql_instance {
        instances = [google_sql_database_instance.main.connection_name]
      }
    }

    containers {
      image = terraform_data.imagen["backend"].output

      resources {
        limits = {
          cpu    = "1"
          memory = "512Mi"
        }
        cpu_idle = true # CPU solo mientras atiende peticiones
      }

      volume_mounts {
        name       = "cloudsql"
        mount_path = "/cloudsql"
      }

      env {
        name  = "DB_HOST"
        value = "/cloudsql/${google_sql_database_instance.main.connection_name}"
      }
      env {
        name  = "DB_NAME"
        value = google_sql_database.app.name
      }
      env {
        name  = "DB_USER"
        value = google_sql_user.app.name
      }

      # Los secretos llegan desde Secret Manager, nunca como texto plano.
      # Se fija la versión: al rotar un secreto, Cloud Run despliega una revisión nueva.
      env {
        name = "DB_PASSWORD"
        value_source {
          secret_key_ref {
            secret  = google_secret_manager_secret.db_password.secret_id
            version = google_secret_manager_secret_version.db_password.version
          }
        }
      }
      env {
        name = "SHARED_SECRET"
        value_source {
          secret_key_ref {
            secret  = google_secret_manager_secret.shared.secret_id
            version = google_secret_manager_secret_version.shared.version
          }
        }
      }
    }
  }

  depends_on = [
    google_secret_manager_secret_iam_member.backend_db_password,
    google_secret_manager_secret_iam_member.backend_shared,
    google_project_iam_member.backend_cloudsql,
    google_sql_user.app,
  ]
}

# ---------------------------------------------------------------- frontend

resource "google_cloud_run_v2_service" "frontend" {
  name                = "shortener-frontend"
  location            = var.region
  deletion_protection = false
  ingress             = "INGRESS_TRAFFIC_ALL"

  template {
    service_account = google_service_account.frontend.email

    scaling {
      min_instance_count = 0
      max_instance_count = 2
    }

    containers {
      image = terraform_data.imagen["frontend"].output

      resources {
        limits = {
          cpu    = "1"
          memory = "512Mi"
        }
        cpu_idle = true
      }

      env {
        name  = "BACKEND_URL"
        value = google_cloud_run_v2_service.backend.uri
      }
      env {
        name = "SHARED_SECRET"
        value_source {
          secret_key_ref {
            secret  = google_secret_manager_secret.shared.secret_id
            version = google_secret_manager_secret_version.shared.version
          }
        }
      }
    }
  }

  depends_on = [google_secret_manager_secret_iam_member.frontend_shared]
}

# ---------------------------------------------------------------- acceso público

# El frontend es la cara pública de la aplicación.
resource "google_cloud_run_v2_service_iam_member" "frontend_publico" {
  name     = google_cloud_run_v2_service.frontend.name
  location = google_cloud_run_v2_service.frontend.location
  role     = "roles/run.invoker"
  member   = "allUsers"
}

# El backend también es alcanzable desde internet (decisión de diseño 2), pero
# la aplicación rechaza con 401 toda llamada que no traiga X-Shared-Secret.
resource "google_cloud_run_v2_service_iam_member" "backend_publico" {
  name     = google_cloud_run_v2_service.backend.name
  location = google_cloud_run_v2_service.backend.location
  role     = "roles/run.invoker"
  member   = "allUsers"
}
