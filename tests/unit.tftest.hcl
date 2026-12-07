mock_provider "azurerm" {
  mock_resource "azurerm_log_analytics_workspace" {
    defaults = {
      id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-test-weu/providers/Microsoft.OperationalInsights/workspaces/log-test-weu"
    }
  }
}

variables {
  name                = "log-test-weu"
  resource_group_name = "rg-test-weu"
  location            = "westeurope"
}

run "defaults" {
  command = plan

  assert {
    condition     = azurerm_log_analytics_workspace.this.sku == "PerGB2018" && azurerm_log_analytics_workspace.this.retention_in_days == 30
    error_message = "The workspace must default to PerGB2018 and 30 days of retention."
  }

  assert {
    condition     = azurerm_log_analytics_workspace.this.local_authentication_enabled == false
    error_message = "Shared keys must be off by default."
  }

  assert {
    condition     = length(azurerm_log_analytics_workspace.this.identity) == 0
    error_message = "No identity may be created by default."
  }

  assert {
    condition     = length(azurerm_monitor_diagnostic_setting.this) == 0 && length(azurerm_management_lock.this) == 0 && length(azurerm_role_assignment.this) == 0
    error_message = "No diagnostic setting, lock or role assignment may be created by default."
  }
}

run "commitment_tier_and_identities" {
  command = plan

  variables {
    sku                                = "CapacityReservation"
    reservation_capacity_in_gb_per_day = 100
    retention_in_days                  = 90
    daily_quota_gb                     = 10
    managed_identities = {
      user_assigned_resource_ids = ["/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-test-weu/providers/Microsoft.ManagedIdentity/userAssignedIdentities/id-test"]
    }
  }

  assert {
    condition     = azurerm_log_analytics_workspace.this.reservation_capacity_in_gb_per_day == 100 && azurerm_log_analytics_workspace.this.daily_quota_gb == 10
    error_message = "The commitment tier and daily cap must be applied."
  }

  assert {
    condition     = azurerm_log_analytics_workspace.this.identity[0].type == "UserAssigned"
    error_message = "User-assigned identities must be attached."
  }

  assert {
    condition     = output.principal_id == null
    error_message = "principal_id must be null without a system-assigned identity."
  }
}

run "system_assigned_identity" {
  command = plan

  variables {
    managed_identities = { system_assigned = true }
  }

  assert {
    condition     = azurerm_log_analytics_workspace.this.identity[0].type == "SystemAssigned"
    error_message = "A system-assigned identity must be created."
  }
}

run "rejects_both_identity_types" {
  command = plan

  variables {
    managed_identities = {
      system_assigned            = true
      user_assigned_resource_ids = ["/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-test-weu/providers/Microsoft.ManagedIdentity/userAssignedIdentities/id-test"]
    }
  }

  expect_failures = [var.managed_identities]
}

run "diagnostic_settings" {
  command = apply

  variables {
    diagnostic_settings = {
      self = {}
      archive = {
        storage_account_resource_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-test-weu/providers/Microsoft.Storage/storageAccounts/sttest"
        log_categories              = ["Audit"]
        metric_categories           = []
      }
    }
  }

  assert {
    condition     = azurerm_monitor_diagnostic_setting.this["self"].name == "diag-self" && azurerm_monitor_diagnostic_setting.this["self"].log_analytics_workspace_id == azurerm_log_analytics_workspace.this.id
    error_message = "A setting without a destination must send the logs to the workspace itself."
  }

  assert {
    condition     = [for log in azurerm_monitor_diagnostic_setting.this["self"].enabled_log : log.category_group] == ["allLogs"]
    error_message = "A setting must default to the allLogs category group."
  }

  assert {
    condition     = azurerm_monitor_diagnostic_setting.this["archive"].log_analytics_workspace_id == null && [for log in azurerm_monitor_diagnostic_setting.this["archive"].enabled_log : log.category] == ["Audit"]
    error_message = "A setting with a destination must use only that destination and the given categories."
  }
}

run "tables_and_data_export" {
  command = plan

  variables {
    tables = {
      ContainerLogV2 = { plan = "Basic", total_retention_in_days = 90 }
      SecurityEvent  = { retention_in_days = 90, total_retention_in_days = 2556 }
    }
    data_export_rules = {
      siem = {
        destination_resource_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-test-weu/providers/Microsoft.EventHub/namespaces/evhns-test"
        table_names             = ["SecurityEvent"]
      }
    }
    data_collection_rule_id                 = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-test-weu/providers/Microsoft.Insights/dataCollectionRules/dcr-test"
    immediate_data_purge_on_30_days_enabled = true
  }

  assert {
    condition     = azurerm_log_analytics_workspace_table.this["ContainerLogV2"].plan == "Basic" && azurerm_log_analytics_workspace_table.this["ContainerLogV2"].retention_in_days == null
    error_message = "A Basic table must keep its fixed retention."
  }

  assert {
    condition     = azurerm_log_analytics_workspace_table.this["SecurityEvent"].plan == "Analytics" && azurerm_log_analytics_workspace_table.this["SecurityEvent"].total_retention_in_days == 2556
    error_message = "Table plans and retention must be applied."
  }

  assert {
    condition     = azurerm_log_analytics_data_export_rule.this["siem"].name == "siem" && azurerm_log_analytics_data_export_rule.this["siem"].enabled
    error_message = "A data export rule must be named after its key and enabled by default."
  }

  assert {
    condition     = azurerm_log_analytics_workspace.this.immediate_data_purge_on_30_days_enabled == true && azurerm_log_analytics_workspace.this.data_collection_rule_id != null
    error_message = "The purge and data collection rule settings must be applied."
  }
}

run "rejects_retention_on_basic_table" {
  command = plan

  variables {
    tables = {
      ContainerLogV2 = { plan = "Basic", retention_in_days = 30 }
    }
  }

  expect_failures = [var.tables]
}

run "rejects_invalid_total_retention" {
  command = plan

  variables {
    tables = {
      SecurityEvent = { total_retention_in_days = 1000 }
    }
  }

  expect_failures = [var.tables]
}

run "rejects_purge_with_longer_retention" {
  command = plan

  variables {
    retention_in_days                       = 90
    immediate_data_purge_on_30_days_enabled = true
  }

  expect_failures = [var.immediate_data_purge_on_30_days_enabled]
}

run "linked_resources_searches_and_solutions" {
  command = plan

  variables {
    linked_storage_accounts = {
      Query = ["/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-test-weu/providers/Microsoft.Storage/storageAccounts/stqueries"]
    }
    linked_automation_account = { resource_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-test-weu/providers/Microsoft.Automation/automationAccounts/aa-test" }
    saved_searches = {
      failed-signins = {
        category       = "Security"
        display_name   = "Failed sign-ins"
        query          = "SigninLogs | where ResultType != 0"
        function_alias = "FailedSignins"
      }
    }
    solutions = {
      SecurityInsights = {}
    }
    diagnostic_settings = {
      partner = { partner_solution_resource_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-test-weu/providers/Microsoft.Datadog/monitors/dd-test" }
    }
  }

  assert {
    condition     = azurerm_log_analytics_linked_storage_account.this["Query"].data_source_type == "Query" && length(azurerm_log_analytics_linked_service.automation_account) == 1 && length(azurerm_log_analytics_linked_service.cluster) == 0
    error_message = "The linked storage account and Automation account must be created."
  }

  assert {
    condition     = azurerm_log_analytics_saved_search.this["failed-signins"].name == "failed-signins" && azurerm_log_analytics_saved_search.this["failed-signins"].function_alias == "FailedSignins"
    error_message = "A saved search must be named after its key and keep its function alias."
  }

  assert {
    condition     = azurerm_log_analytics_solution.this["SecurityInsights"].plan[0].product == "OMSGallery/SecurityInsights" && azurerm_log_analytics_solution.this["SecurityInsights"].plan[0].publisher == "Microsoft"
    error_message = "A solution must default to the Microsoft gallery product of its name."
  }

  assert {
    condition     = azurerm_monitor_diagnostic_setting.this["partner"].log_analytics_workspace_id == null && azurerm_monitor_diagnostic_setting.this["partner"].partner_solution_id != null
    error_message = "A setting with a partner solution must not also send the logs to the workspace."
  }
}

run "rejects_invalid_linked_storage_type" {
  command = plan

  variables {
    linked_storage_accounts = { Logs = ["/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-test-weu/providers/Microsoft.Storage/storageAccounts/st"] }
  }

  expect_failures = [var.linked_storage_accounts]
}

run "rejects_invalid_name" {
  command = plan

  variables {
    name = "log-"
  }

  expect_failures = [var.name]
}

run "rejects_reservation_without_commitment_tier" {
  command = plan

  variables {
    reservation_capacity_in_gb_per_day = 100
  }

  expect_failures = [var.reservation_capacity_in_gb_per_day]
}

run "rejects_commitment_tier_without_reservation" {
  command = plan

  variables {
    sku = "CapacityReservation"
  }

  expect_failures = [var.reservation_capacity_in_gb_per_day]
}

run "rejects_short_retention" {
  command = plan

  variables {
    retention_in_days = 7
  }

  expect_failures = [var.retention_in_days]
}
