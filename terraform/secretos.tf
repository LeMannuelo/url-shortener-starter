# Los dos secretos de la aplicación, generados al azar y guardados en Secret Manager.
#
# Ningún valor queda en el state:
#   - "ephemeral" genera la contraseña en memoria durante el apply y no la guarda.
#   - los atributos *_wo ("write-only") se envían a Google Cloud pero tampoco se guardan.
# Terraform solo recuerda el número de versión. Para rotar un secreto, súbelo en 1:
# en el siguiente apply se genera un valor nuevo y se envía a todos los que lo usan.
locals {
  version_db_password   = 1
  version_shared_secret = 1
}

ephemeral "random_password" "db" {
  length  = 32
  special = false # solo letras y números: nada que escapar en cadenas de conexión
}

ephemeral "random_password" "shared" {
  length  = 48
  special = false
}

resource "google_secret_manager_secret" "db_password" {
  secret_id = "db-password"
  replication {
    auto {}
  }
  depends_on = [google_project_service.apis]
}

resource "google_secret_manager_secret_version" "db_password" {
  secret                 = google_secret_manager_secret.db_password.id
  secret_data_wo         = ephemeral.random_password.db.result
  secret_data_wo_version = local.version_db_password
}

resource "google_secret_manager_secret" "shared" {
  secret_id = "shared-secret"
  replication {
    auto {}
  }
  depends_on = [google_project_service.apis]
}

resource "google_secret_manager_secret_version" "shared" {
  secret                 = google_secret_manager_secret.shared.id
  secret_data_wo         = ephemeral.random_password.shared.result
  secret_data_wo_version = local.version_shared_secret
}
