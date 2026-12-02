output "workspace_resource_id" {
  description = "Resource ID of the workspace, for diagnostic settings of other resources."
  value       = module.log_analytics_workspace.id
}
