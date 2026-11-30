output "id" {
  description = "Resource ID of the workspace, for diagnostic settings of other resources."
  value       = azurerm_log_analytics_workspace.this.id
}

output "name" {
  description = "Name of the workspace."
  value       = azurerm_log_analytics_workspace.this.name
}

output "workspace_id" {
  description = "Workspace (customer) ID, the GUID that agents and queries use."
  value       = azurerm_log_analytics_workspace.this.workspace_id
}

output "principal_id" {
  description = "Object ID of the system-assigned identity, or null without one."
  value       = try(azurerm_log_analytics_workspace.this.identity[0].principal_id, null)
}

output "resource" {
  description = "The whole `azurerm_log_analytics_workspace` resource. Sensitive, because it includes the shared keys."
  value       = azurerm_log_analytics_workspace.this
  sensitive   = true
}

output "role_assignment_ids" {
  description = "IDs of the role assignments, by the keys of `role_assignments`."
  value       = { for key, assignment in azurerm_role_assignment.this : key => assignment.id }
}
