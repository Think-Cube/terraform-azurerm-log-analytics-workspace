variable "name" {
  description = "Name of the workspace. Changing it creates a new workspace."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[a-zA-Z0-9][a-zA-Z0-9-]{2,61}[a-zA-Z0-9]$", var.name))
    error_message = "The name must be 4-63 letters, digits or hyphens, and must not start or end with a hyphen."
  }
}

variable "resource_group_name" {
  description = "Name of the resource group to create the workspace in."
  type        = string
  nullable    = false
}

variable "location" {
  description = "Azure region of the workspace, such as `westeurope`."
  type        = string
  nullable    = false
}

variable "tags" {
  description = "Tags assigned to the workspace."
  type        = map(string)
  default     = {}
  nullable    = false
}

variable "sku" {
  description = "Pricing tier: `PerGB2018` (pay as you go), `CapacityReservation` (commitment tier, see `reservation_capacity_in_gb_per_day`) or `LACluster` (linked to a dedicated cluster)."
  type        = string
  default     = "PerGB2018"
  nullable    = false

  validation {
    condition     = contains(["PerGB2018", "CapacityReservation", "LACluster"], var.sku)
    error_message = "sku must be PerGB2018, CapacityReservation or LACluster."
  }
}

variable "reservation_capacity_in_gb_per_day" {
  description = "Commitment tier in GB per day, required when `sku` is `CapacityReservation`. Raising it starts a 31-day commitment."
  type        = number
  default     = null

  validation {
    # azurerm accepts the 50 GB tier only from 5.12, above this module's minimum.
    condition     = var.reservation_capacity_in_gb_per_day == null || contains([100, 200, 300, 400, 500, 1000, 2000, 5000, 10000, 25000, 50000], coalesce(var.reservation_capacity_in_gb_per_day, 0))
    error_message = "reservation_capacity_in_gb_per_day must be 100, 200, 300, 400, 500, 1000, 2000, 5000, 10000, 25000 or 50000."
  }

  validation {
    condition     = (var.sku == "CapacityReservation") == (var.reservation_capacity_in_gb_per_day != null)
    error_message = "Set reservation_capacity_in_gb_per_day exactly when sku is CapacityReservation."
  }
}

variable "retention_in_days" {
  description = "Interactive retention of the data in days, 30-730. Tables can keep data longer in their own settings."
  type        = number
  default     = 30
  nullable    = false

  validation {
    condition     = var.retention_in_days >= 30 && var.retention_in_days <= 730
    error_message = "retention_in_days must be between 30 and 730."
  }
}

variable "daily_quota_gb" {
  description = "Daily ingestion cap in GB; ingestion stops for the rest of the day once it is reached. `null` means no cap."
  type        = number
  default     = null

  validation {
    condition     = var.daily_quota_gb == null || coalesce(var.daily_quota_gb, 0) > 0
    error_message = "daily_quota_gb must be greater than 0, or null for no cap."
  }
}

variable "internet_ingestion_access_type" {
  description = "Public network access for ingestion: `Enabled`, `Disabled` (only through Azure Monitor Private Link Scope) or `SecuredByPerimeter`."
  type        = string
  default     = "Enabled"
  nullable    = false

  validation {
    condition     = contains(["Enabled", "Disabled", "SecuredByPerimeter"], var.internet_ingestion_access_type)
    error_message = "internet_ingestion_access_type must be Enabled, Disabled or SecuredByPerimeter."
  }
}

variable "internet_query_access_type" {
  description = "Public network access for queries: `Enabled`, `Disabled` (only through Azure Monitor Private Link Scope) or `SecuredByPerimeter`."
  type        = string
  default     = "Enabled"
  nullable    = false

  validation {
    condition     = contains(["Enabled", "Disabled", "SecuredByPerimeter"], var.internet_query_access_type)
    error_message = "internet_query_access_type must be Enabled, Disabled or SecuredByPerimeter."
  }
}

variable "local_authentication_enabled" {
  description = "Allow the workspace's shared keys besides Microsoft Entra ID. Off by default: the Azure Monitor Agent and diagnostic settings use Entra ID; only legacy agents need keys."
  type        = bool
  default     = false
  nullable    = false
}

variable "allow_resource_only_permissions" {
  description = "Let users read the data of resources they have access to without access to the whole workspace (resource-context access)."
  type        = bool
  default     = true
  nullable    = false
}

variable "cmk_for_query_forced" {
  description = "Require saved queries and query results to be kept in a linked storage account with customer-managed keys."
  type        = bool
  default     = null
}

variable "data_collection_rule_id" {
  description = "ID of the workspace transformation data collection rule, which filters or transforms data that no other rule handles."
  type        = string
  default     = null
}

variable "immediate_data_purge_on_30_days_enabled" {
  description = "Purge data immediately after 30 days instead of keeping it until it is removed in the background. Only with the default 30-day retention."
  type        = bool
  default     = null

  validation {
    condition     = var.immediate_data_purge_on_30_days_enabled != true || var.retention_in_days == 30
    error_message = "immediate_data_purge_on_30_days_enabled needs retention_in_days of 30."
  }
}

variable "tables" {
  description = <<-EOT
    Settings of individual tables, keyed by table name such as `ContainerLogV2`. Removing a table here reverts it to the workspace retention:
    - `plan`: `Analytics` (default) or `Basic`, cheaper ingestion with limited queries for supported tables.
    - `retention_in_days`: interactive retention, 4-730 days; Basic tables have a fixed retention, so leave it unset.
    - `total_retention_in_days`: interactive plus long-term retention, 4-730 days, or a whole number of years up to 12 (1095, 1460, ... 4383).
  EOT
  type = map(object({
    plan                    = optional(string, "Analytics")
    retention_in_days       = optional(number)
    total_retention_in_days = optional(number)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for table in values(var.tables) : contains(["Analytics", "Basic"], coalesce(table.plan, "Analytics"))])
    error_message = "A table plan must be Analytics or Basic."
  }

  validation {
    condition = alltrue([
      for table in values(var.tables) :
      table.retention_in_days == null || (coalesce(table.plan, "Analytics") == "Analytics" && coalesce(table.retention_in_days, 0) >= 4 && coalesce(table.retention_in_days, 0) <= 730)
    ])
    error_message = "A table's retention_in_days must be 4-730, and must be unset for Basic tables."
  }

  validation {
    condition = alltrue([
      for table in values(var.tables) :
      table.total_retention_in_days == null || (coalesce(table.total_retention_in_days, 0) >= 4 && coalesce(table.total_retention_in_days, 0) <= 730) || contains([1095, 1460, 1826, 2191, 2556, 2922, 3288, 3653, 4018, 4383], coalesce(table.total_retention_in_days, 0))
    ])
    error_message = "A table's total_retention_in_days must be 4-730, or 1095, 1460, 1826, 2191, 2556, 2922, 3288, 3653, 4018 or 4383."
  }
}

variable "data_export_rules" {
  description = <<-EOT
    Continuous export of tables to a storage account or event hub, keyed by any name that stays stable:
    - `name`: rule name; defaults to the key.
    - `destination_resource_id`: ID of a storage account, an event hub namespace (one event hub per table is created) or an event hub.
    - `table_names`: tables to export, such as `SecurityEvent`.
    - `enabled`: defaults to `true`.
  EOT
  type = map(object({
    name                    = optional(string)
    destination_resource_id = string
    table_names             = set(string)
    enabled                 = optional(bool, true)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for rule in values(var.data_export_rules) : length(rule.table_names) > 0])
    error_message = "Every data export rule needs at least one table."
  }
}

variable "linked_storage_accounts" {
  description = "Storage accounts of your own for workspace data, keyed by data source type: `CustomLogs`, `AzureWatson`, `Query` (saved queries, needed with `cmk_for_query_forced`), `Alerts` or `Ingestion`. Each value is a set of storage account IDs."
  type        = map(set(string))
  default     = {}
  nullable    = false

  validation {
    condition     = alltrue([for type in keys(var.linked_storage_accounts) : contains(["CustomLogs", "AzureWatson", "Query", "Alerts", "Ingestion"], type)])
    error_message = "A linked storage account key must be CustomLogs, AzureWatson, Query, Alerts or Ingestion."
  }
}

# Objects rather than bare IDs, so whether a link exists is known at plan time
# even when the ID comes from a resource created in the same run.
variable "linked_automation_account" {
  description = "Automation account to link to the workspace, for Update Management and Change Tracking: `resource_id` of the account."
  type = object({
    resource_id = string
  })
  default = null
}

variable "linked_cluster" {
  description = "Dedicated Log Analytics cluster to link the workspace to, for customer-managed keys or commitment tiers shared across workspaces: `resource_id` of the cluster. Set `sku` to `LACluster` once linked."
  type = object({
    resource_id = string
  })
  default = null
}

variable "saved_searches" {
  description = <<-EOT
    Saved searches and functions in the workspace, keyed by any name that stays stable:
    - `category`, `display_name` and `query`.
    - `function_alias`: makes the search a function callable by this alias in queries; `function_parameters` such as `["start:datetime", "end:datetime"]`.
    - `name`: defaults to the key. `tags`.
  EOT
  type = map(object({
    category            = string
    display_name        = string
    query               = string
    name                = optional(string)
    function_alias      = optional(string)
    function_parameters = optional(list(string))
    tags                = optional(map(string))
  }))
  default  = {}
  nullable = false
}

variable "solutions" {
  description = <<-EOT
    Log Analytics solutions, keyed by solution name such as `SecurityInsights` or `ContainerInsights`:
    - `publisher`: defaults to `Microsoft`.
    - `product`: defaults to `OMSGallery/<solution name>`.
    - `promotion_code` and `tags`.
  EOT
  type = map(object({
    publisher      = optional(string, "Microsoft")
    product        = optional(string)
    promotion_code = optional(string)
    tags           = optional(map(string))
  }))
  default  = {}
  nullable = false
}

variable "managed_identities" {
  description = <<-EOT
    Managed identity of the workspace, used for example for customer-managed keys. A workspace takes one type, not both:
    - `system_assigned`: create a system-assigned identity.
    - `user_assigned_resource_ids`: IDs of user-assigned identities.
  EOT
  type = object({
    system_assigned            = optional(bool, false)
    user_assigned_resource_ids = optional(set(string), [])
  })
  default  = {}
  nullable = false

  validation {
    condition     = !(var.managed_identities.system_assigned && length(var.managed_identities.user_assigned_resource_ids) > 0)
    error_message = "A workspace takes either a system-assigned identity or user-assigned identities, not both."
  }
}

variable "diagnostic_settings" {
  description = <<-EOT
    Diagnostic settings of the workspace, keyed by any name that stays stable:
    - `name`: setting name; defaults to `diag-<key>`.
    - `workspace_resource_id`, `storage_account_resource_id`, `event_hub_authorization_rule_resource_id`, `event_hub_name`, `partner_solution_resource_id`: destinations. Without any destination, the logs go to this workspace.
    - `log_categories`: log categories such as `Audit`; when empty, `log_groups` is used.
    - `log_groups`: log category groups; defaults to `allLogs`.
    - `metric_categories`: defaults to `AllMetrics`.
    - `log_analytics_destination_type`: `Dedicated` (resource-specific tables, the default) or `AzureDiagnostics`.
  EOT
  type = map(object({
    name                                     = optional(string)
    workspace_resource_id                    = optional(string)
    storage_account_resource_id              = optional(string)
    event_hub_authorization_rule_resource_id = optional(string)
    event_hub_name                           = optional(string)
    partner_solution_resource_id             = optional(string)
    log_categories                           = optional(set(string), [])
    log_groups                               = optional(set(string), ["allLogs"])
    metric_categories                        = optional(set(string), ["AllMetrics"])
    log_analytics_destination_type           = optional(string, "Dedicated")
  }))
  default  = {}
  nullable = false

  validation {
    condition = alltrue([
      for setting in values(var.diagnostic_settings) :
      contains(["Dedicated", "AzureDiagnostics"], coalesce(setting.log_analytics_destination_type, "Dedicated"))
    ])
    error_message = "log_analytics_destination_type must be Dedicated or AzureDiagnostics."
  }
}

variable "lock" {
  description = <<-EOT
    Management lock on the workspace:
    - `kind`: `CanNotDelete` or `ReadOnly`.
    - `name`: lock name; defaults to `lock-<kind>`.
    - `notes`: why the lock exists.
  EOT
  type = object({
    kind  = string
    name  = optional(string)
    notes = optional(string)
  })
  default = null

  validation {
    condition     = var.lock == null || contains(["CanNotDelete", "ReadOnly"], try(var.lock.kind, ""))
    error_message = "lock.kind must be CanNotDelete or ReadOnly."
  }
}

variable "role_assignments" {
  description = <<-EOT
    Role assignments on the workspace, keyed by any name that stays stable:
    - `role_definition_id_or_name`: built-in role name such as `Log Analytics Reader`, or a role definition ID starting with `/`.
    - `principal_id`: object ID of the user, group, service principal or managed identity.
    - `principal_type`: `User`, `Group` or `ServicePrincipal`. Set it for principals created in the same run to avoid replication delays.
    - `description`, `condition`, `condition_version`: optional description and ABAC condition.
    - `skip_service_principal_aad_check`: skip the Entra ID check for a service principal created in the same run.
    - `delegated_managed_identity_resource_id`: managed identity for cross-tenant scenarios.
  EOT
  type = map(object({
    role_definition_id_or_name             = string
    principal_id                           = string
    principal_type                         = optional(string)
    description                            = optional(string)
    condition                              = optional(string)
    condition_version                      = optional(string)
    skip_service_principal_aad_check       = optional(bool, false)
    delegated_managed_identity_resource_id = optional(string)
  }))
  default  = {}
  nullable = false

  validation {
    condition = alltrue([
      for assignment in values(var.role_assignments) :
      assignment.principal_type == null || contains(["User", "Group", "ServicePrincipal"], coalesce(assignment.principal_type, "-"))
    ])
    error_message = "principal_type must be User, Group or ServicePrincipal."
  }
}
