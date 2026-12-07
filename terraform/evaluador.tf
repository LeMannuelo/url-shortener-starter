# Acceso del evaluador (sección 5): exactamente estos dos roles, ni uno más.
# google_project_iam_member AGREGA un miembro a un rol sin tocar a los demás
# (a diferencia de google_project_iam_policy, que reemplazaría toda la política).
resource "google_project_iam_member" "evaluador" {
  for_each = toset([
    "roles/viewer",                         # leer la infraestructura y el state
    "roles/resourcemanager.projectDeleter", # borrar el proyecto al terminar
  ])

  project = var.project_id
  role    = each.value
  member  = var.evaluador

  depends_on = [google_project_service.apis]
}
