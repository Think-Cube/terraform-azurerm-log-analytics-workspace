locals {
  # A workspace takes one identity type, not both.
  identity_type = (
    var.managed_identities.system_assigned ? "SystemAssigned" :
    length(var.managed_identities.user_assigned_resource_ids) > 0 ? "UserAssigned" : ""
  )
}

resource "azurerm_log_analytics_workspace" "this" {
  name                = var.name
  resource_group_name = var.resource_group_name
  location            = var.location
  tags                = var.tags

  sku                                = var.sku
  reservation_capacity_in_gb_per_day = var.reservation_capacity_in_gb_per_day
  retention_in_days                  = var.retention_in_days
  daily_quota_gb                     = var.daily_quota_gb

  internet_ingestion_access_type  = var.internet_ingestion_access_type
  internet_query_access_type      = var.internet_query_access_type
  local_authentication_enabled    = var.local_authentication_enabled
  allow_resource_only_permissions = var.allow_resource_only_permissions

  cmk_for_query_forced                    = var.cmk_for_query_forced
  data_collection_rule_id                 = var.data_collection_rule_id
  immediate_data_purge_on_30_days_enabled = var.immediate_data_purge_on_30_days_enabled

  dynamic "identity" {
    for_each = local.identity_type == "" ? [] : [local.identity_type]

    content {
      type         = identity.value
      identity_ids = length(var.managed_identities.user_assigned_resource_ids) > 0 ? var.managed_identities.user_assigned_resource_ids : null
    }
  }
}

resource "azurerm_log_analytics_workspace_table" "this" {
  for_each = var.tables

  name                    = each.key
  workspace_id            = azurerm_log_analytics_workspace.this.id
  plan                    = each.value.plan
  retention_in_days       = each.value.retention_in_days
  total_retention_in_days = each.value.total_retention_in_days
}

resource "azurerm_log_analytics_data_export_rule" "this" {
  for_each = var.data_export_rules

  name                    = coalesce(each.value.name, each.key)
  resource_group_name     = var.resource_group_name
  workspace_resource_id   = azurerm_log_analytics_workspace.this.id
  destination_resource_id = each.value.destination_resource_id
  table_names             = each.value.table_names
  enabled                 = each.value.enabled
}

resource "azurerm_log_analytics_linked_storage_account" "this" {
  for_each = var.linked_storage_accounts

  data_source_type    = each.key
  resource_group_name = var.resource_group_name
  workspace_id        = azurerm_log_analytics_workspace.this.id
  storage_account_ids = each.value
}

resource "azurerm_log_analytics_linked_service" "automation_account" {
  count = var.linked_automation_account == null ? 0 : 1

  resource_group_name = var.resource_group_name
  workspace_id        = azurerm_log_analytics_workspace.this.id
  read_access_id      = var.linked_automation_account.resource_id
}

resource "azurerm_log_analytics_linked_service" "cluster" {
  count = var.linked_cluster == null ? 0 : 1

  resource_group_name = var.resource_group_name
  workspace_id        = azurerm_log_analytics_workspace.this.id
  write_access_id     = var.linked_cluster.resource_id
}

resource "azurerm_log_analytics_saved_search" "this" {
  for_each = var.saved_searches

  name                       = coalesce(each.value.name, each.key)
  log_analytics_workspace_id = azurerm_log_analytics_workspace.this.id
  category                   = each.value.category
  display_name               = each.value.display_name
  query                      = each.value.query
  function_alias             = each.value.function_alias
  function_parameters        = each.value.function_parameters
  tags                       = each.value.tags
}

resource "azurerm_log_analytics_solution" "this" {
  for_each = var.solutions

  solution_name         = each.key
  resource_group_name   = var.resource_group_name
  location              = var.location
  workspace_resource_id = azurerm_log_analytics_workspace.this.id
  workspace_name        = azurerm_log_analytics_workspace.this.name
  tags                  = coalesce(each.value.tags, var.tags)

  plan {
    publisher      = each.value.publisher
    product        = coalesce(each.value.product, "OMSGallery/${each.key}")
    promotion_code = each.value.promotion_code
  }
}

resource "azurerm_monitor_diagnostic_setting" "this" {
  for_each = var.diagnostic_settings

  name               = coalesce(each.value.name, "diag-${each.key}")
  target_resource_id = azurerm_log_analytics_workspace.this.id

  # Without any destination, the workspace audits itself.
  log_analytics_workspace_id = (
    each.value.workspace_resource_id == null &&
    each.value.storage_account_resource_id == null &&
    each.value.event_hub_authorization_rule_resource_id == null &&
    each.value.partner_solution_resource_id == null
  ) ? azurerm_log_analytics_workspace.this.id : each.value.workspace_resource_id
  log_analytics_destination_type = each.value.log_analytics_destination_type
  storage_account_id             = each.value.storage_account_resource_id
  eventhub_authorization_rule_id = each.value.event_hub_authorization_rule_resource_id
  eventhub_name                  = each.value.event_hub_name
  partner_solution_id            = each.value.partner_solution_resource_id

  dynamic "enabled_log" {
    for_each = each.value.log_categories

    content {
      category = enabled_log.value
    }
  }

  dynamic "enabled_log" {
    for_each = length(each.value.log_categories) > 0 ? [] : each.value.log_groups

    content {
      category_group = enabled_log.value
    }
  }

  dynamic "enabled_metric" {
    for_each = each.value.metric_categories

    content {
      category = enabled_metric.value
    }
  }
}

resource "azurerm_management_lock" "this" {
  count = var.lock == null ? 0 : 1

  name       = coalesce(var.lock.name, "lock-${var.lock.kind}")
  scope      = azurerm_log_analytics_workspace.this.id
  lock_level = var.lock.kind
  notes      = var.lock.notes

  # A ReadOnly lock blocks writes to everything under the workspace, so create
  # the lock last and remove it first.
  depends_on = [
    azurerm_log_analytics_workspace_table.this,
    azurerm_log_analytics_data_export_rule.this,
    azurerm_log_analytics_linked_storage_account.this,
    azurerm_log_analytics_linked_service.automation_account,
    azurerm_log_analytics_linked_service.cluster,
    azurerm_log_analytics_saved_search.this,
    azurerm_log_analytics_solution.this,
    azurerm_monitor_diagnostic_setting.this,
    azurerm_role_assignment.this,
  ]
}

resource "azurerm_role_assignment" "this" {
  for_each = var.role_assignments

  scope                                  = azurerm_log_analytics_workspace.this.id
  principal_id                           = each.value.principal_id
  principal_type                         = each.value.principal_type
  role_definition_id                     = startswith(each.value.role_definition_id_or_name, "/") ? each.value.role_definition_id_or_name : null
  role_definition_name                   = startswith(each.value.role_definition_id_or_name, "/") ? null : each.value.role_definition_id_or_name
  description                            = each.value.description
  condition                              = each.value.condition
  condition_version                      = each.value.condition_version
  skip_service_principal_aad_check       = each.value.skip_service_principal_aad_check
  delegated_managed_identity_resource_id = each.value.delegated_managed_identity_resource_id
}
