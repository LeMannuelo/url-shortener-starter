output "frontend_url" {
  description = "URL pública de la aplicación (va en ENTREGA.yaml)"
  value       = google_cloud_run_v2_service.frontend.uri
}

output "backend_url" {
  description = "URL del backend (sin el secreto responde 401)"
  value       = google_cloud_run_v2_service.backend.uri
}

output "imagenes" {
  description = "Imágenes desplegadas"
  value       = local.imagen
}
