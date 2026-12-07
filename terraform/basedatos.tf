# PostgreSQL en Cloud SQL, en el tamaño más pequeño (es un ejercicio, no una carga real).

# Google no deja reutilizar el nombre de una instancia borrada durante varios días:
# el sufijo al azar permite destruir y volver a crear todo sin choques de nombre.
resource "random_id" "db" {
  byte_length = 2
}

resource "google_sql_database_instance" "main" {
  name             = "shortener-db-${random_id.db.hex}"
  database_version = "POSTGRES_15"
  region           = var.region

  # Sin protección contra borrado: queremos poder hacer "terraform destroy"
  deletion_protection = false

  settings {
    tier              = "db-f1-micro" # núcleo compartido, el más barato
    edition           = "ENTERPRISE"  # db-f1-micro solo existe en la edición Enterprise
    availability_type = "ZONAL"       # sin réplica en otra zona
    disk_size         = 10
    disk_autoresize   = false

    deletion_protection_enabled = false

    backup_configuration {
      enabled = false
    }

    ip_configuration {
      # IP pública pero SIN redes autorizadas: nadie entra directo por la red.
      # Cloud Run se conecta por el conector de Cloud SQL, que exige permisos de IAM.
      ipv4_enabled = true
      ssl_mode     = "ENCRYPTED_ONLY"
    }
  }

  depends_on = [google_project_service.apis]
}

resource "google_sql_database" "app" {
  name     = "shortener"
  instance = google_sql_database_instance.main.name

  # El usuario es dueño de la tabla "links" y Postgres no deja borrar un usuario dueño de objetos.
  # Con esta dependencia, "terraform destroy" borra primero la base (con su tabla) y luego el usuario.
  depends_on = [google_sql_user.app]
}

resource "google_sql_user" "app" {
  name     = "shortener"
  instance = google_sql_database_instance.main.name

  # La misma contraseña efímera que va a Secret Manager (se generan en el mismo apply)
  password_wo         = ephemeral.random_password.db.result
  password_wo_version = local.version_db_password
}
