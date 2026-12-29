output "client_ids" {
  description = "Application (client) IDs for the GitHub secrets."
  value       = { for key, app in azuread_application.pipeline : key => app.client_id }
}

output "principal_object_ids" {
  description = "Service principal object IDs. Input for bootstrap/state-storage."
  value       = { for key, sp in azuread_service_principal.pipeline : key => sp.object_id }
}
