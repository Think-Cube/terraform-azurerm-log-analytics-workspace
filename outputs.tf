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
  value       = var.managed_identities.system_assigned ? azurerm_log_analytics_workspace.this.identity[0].principal_id : null
}

output "resource" {
  description = "The whole `azurerm_log_analytics_workspace` resource. Sensitive, because it includes the shared keys."
  value       = azurerm_log_analytics_workspace.this
  sensitive   = true
}

output "table_ids" {
  description = "IDs of the configured tables, by table name."
  value       = { for key, table in azurerm_log_analytics_workspace_table.this : key => table.id }
}

output "data_export_rule_ids" {
  description = "IDs of the data export rules, by the keys of `data_export_rules`."
  value       = { for key, rule in azurerm_log_analytics_data_export_rule.this : key => rule.id }
}

output "saved_search_ids" {
  description = "IDs of the saved searches, by the keys of `saved_searches`."
  value       = { for key, search in azurerm_log_analytics_saved_search.this : key => search.id }
}

output "solution_ids" {
  description = "IDs of the solutions, by solution name."
  value       = { for key, solution in azurerm_log_analytics_solution.this : key => solution.id }
}

output "role_assignment_ids" {
  description = "IDs of the role assignments, by the keys of `role_assignments`."
  value       = { for key, assignment in azurerm_role_assignment.this : key => assignment.id }
}
