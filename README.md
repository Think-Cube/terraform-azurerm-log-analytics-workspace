# terraform-azurerm-log-analytics-workspace

[![CI](https://github.com/Think-Cube/terraform-azurerm-log-analytics-workspace/actions/workflows/module.yml/badge.svg)](https://github.com/Think-Cube/terraform-azurerm-log-analytics-workspace/actions/workflows/module.yml)
[![Release](https://img.shields.io/github/v/release/Think-Cube/terraform-azurerm-log-analytics-workspace)](https://github.com/Think-Cube/terraform-azurerm-log-analytics-workspace/releases)
[![License](https://img.shields.io/github/license/Think-Cube/terraform-azurerm-log-analytics-workspace)](LICENSE)

Terraform module for an Azure Log Analytics workspace, with optional diagnostic settings, managed identity, management lock and role assignments. Other Think-Cube modules send their diagnostic logs to it through its `id` output.

## Usage

```hcl
module "log_analytics_workspace" {
  source = "git::https://github.com/Think-Cube/terraform-azurerm-log-analytics-workspace.git?ref=v1.0.0"

  name                = "log-platform-prod-weu"
  resource_group_name = "rg-monitoring-prod-weu"
  location            = "westeurope"

  retention_in_days = 90
  daily_quota_gb    = 20
}
```

Pin `ref` to a release tag. Dependabot's `terraform` ecosystem proposes new releases of modules sourced this way.

The module does not configure the `azurerm` provider; configure it in your root module.

### Defaults

- **Shared keys are off** (`local_authentication_enabled = false`). The Azure Monitor Agent, diagnostic settings and queries all use Microsoft Entra ID. Turn them on only for legacy agents.
- **Public network access is on** for ingestion and queries, which suits most projects. Set `internet_ingestion_access_type` and `internet_query_access_type` to `Disabled` when the workspace is reached through an Azure Monitor Private Link Scope.
- **Retention is 30 days**, which is included in the ingestion price. Longer retention and a daily cap are the usual cost controls.

### Diagnostic settings

A diagnostic setting without a destination sends the workspace's own logs to itself, which is enough to audit queries:

```hcl
  diagnostic_settings = {
    audit = {
      log_groups        = ["audit"]
      metric_categories = []
    }
  }
```

More in [examples](examples):

- [basic](examples/basic): a workspace with the defaults.
- [complete](examples/complete): a production workspace with longer retention, a daily cap, its audit log, a lock and a role assignment.

## Development

The module is tested with `terraform test` against a mocked `azurerm` provider, so no Azure subscription is needed:

```bash
terraform fmt -recursive
terraform init -backend=false
terraform test
terraform-docs .
```

Pull requests also run TFLint with the azurerm ruleset, a Trivy misconfiguration scan and the tests on the oldest and newest supported Terraform versions.

<!-- BEGIN_TF_DOCS -->
## Requirements

| Name | Version |
| ---- | ------- |
| terraform | >= 1.14 |
| azurerm | >= 5.0, < 6.0 |

## Providers

| Name | Version |
| ---- | ------- |
| azurerm | >= 5.0, < 6.0 |

## Resources

| Name | Type |
| ---- | ---- |
| [azurerm_log_analytics_workspace.this](https://registry.terraform.io/providers/hashicorp/azurerm/latest/docs/resources/log_analytics_workspace) | resource |
| [azurerm_management_lock.this](https://registry.terraform.io/providers/hashicorp/azurerm/latest/docs/resources/management_lock) | resource |
| [azurerm_monitor_diagnostic_setting.this](https://registry.terraform.io/providers/hashicorp/azurerm/latest/docs/resources/monitor_diagnostic_setting) | resource |
| [azurerm_role_assignment.this](https://registry.terraform.io/providers/hashicorp/azurerm/latest/docs/resources/role_assignment) | resource |

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| location | Azure region of the workspace, such as `westeurope`. | `string` | n/a | yes |
| name | Name of the workspace. Changing it creates a new workspace. | `string` | n/a | yes |
| resource_group_name | Name of the resource group to create the workspace in. | `string` | n/a | yes |
| allow_resource_only_permissions | Let users read the data of resources they have access to without access to the whole workspace (resource-context access). | `bool` | `true` | no |
| daily_quota_gb | Daily ingestion cap in GB; ingestion stops for the rest of the day once it is reached. `null` means no cap. | `number` | `null` | no |
| diagnostic_settings | Diagnostic settings of the workspace, keyed by any name that stays stable:<br/>- `name`: setting name; defaults to `diag-<key>`.<br/>- `workspace_resource_id`, `storage_account_resource_id`, `event_hub_authorization_rule_resource_id`, `event_hub_name`: destinations. Without any destination, the logs go to this workspace.<br/>- `log_categories`: log categories such as `Audit`; when empty, `log_groups` is used.<br/>- `log_groups`: log category groups; defaults to `allLogs`.<br/>- `metric_categories`: defaults to `AllMetrics`.<br/>- `log_analytics_destination_type`: `Dedicated` (resource-specific tables, the default) or `AzureDiagnostics`. | <pre>map(object({<br/>    name                                     = optional(string)<br/>    workspace_resource_id                    = optional(string)<br/>    storage_account_resource_id              = optional(string)<br/>    event_hub_authorization_rule_resource_id = optional(string)<br/>    event_hub_name                           = optional(string)<br/>    log_categories                           = optional(set(string), [])<br/>    log_groups                               = optional(set(string), ["allLogs"])<br/>    metric_categories                        = optional(set(string), ["AllMetrics"])<br/>    log_analytics_destination_type           = optional(string, "Dedicated")<br/>  }))</pre> | `{}` | no |
| internet_ingestion_access_type | Public network access for ingestion: `Enabled`, `Disabled` (only through Azure Monitor Private Link Scope) or `SecuredByPerimeter`. | `string` | `"Enabled"` | no |
| internet_query_access_type | Public network access for queries: `Enabled`, `Disabled` (only through Azure Monitor Private Link Scope) or `SecuredByPerimeter`. | `string` | `"Enabled"` | no |
| local_authentication_enabled | Allow the workspace's shared keys besides Microsoft Entra ID. Off by default: the Azure Monitor Agent and diagnostic settings use Entra ID; only legacy agents need keys. | `bool` | `false` | no |
| lock | Management lock on the workspace:<br/>- `kind`: `CanNotDelete` or `ReadOnly`.<br/>- `name`: lock name; defaults to `lock-<kind>`.<br/>- `notes`: why the lock exists. | <pre>object({<br/>    kind  = string<br/>    name  = optional(string)<br/>    notes = optional(string)<br/>  })</pre> | `null` | no |
| managed_identities | Managed identity of the workspace, used for example for customer-managed keys. A workspace takes one type, not both:<br/>- `system_assigned`: create a system-assigned identity.<br/>- `user_assigned_resource_ids`: IDs of user-assigned identities. | <pre>object({<br/>    system_assigned            = optional(bool, false)<br/>    user_assigned_resource_ids = optional(set(string), [])<br/>  })</pre> | `{}` | no |
| reservation_capacity_in_gb_per_day | Commitment tier in GB per day, required when `sku` is `CapacityReservation`. Raising it starts a 31-day commitment. | `number` | `null` | no |
| retention_in_days | Interactive retention of the data in days, 30-730. Tables can keep data longer in their own settings. | `number` | `30` | no |
| role_assignments | Role assignments on the workspace, keyed by any name that stays stable:<br/>- `role_definition_id_or_name`: built-in role name such as `Log Analytics Reader`, or a role definition ID starting with `/`.<br/>- `principal_id`: object ID of the user, group, service principal or managed identity.<br/>- `principal_type`: `User`, `Group` or `ServicePrincipal`. Set it for principals created in the same run to avoid replication delays.<br/>- `description`, `condition`, `condition_version`: optional description and ABAC condition.<br/>- `skip_service_principal_aad_check`: skip the Entra ID check for a service principal created in the same run.<br/>- `delegated_managed_identity_resource_id`: managed identity for cross-tenant scenarios. | <pre>map(object({<br/>    role_definition_id_or_name             = string<br/>    principal_id                           = string<br/>    principal_type                         = optional(string)<br/>    description                            = optional(string)<br/>    condition                              = optional(string)<br/>    condition_version                      = optional(string)<br/>    skip_service_principal_aad_check       = optional(bool, false)<br/>    delegated_managed_identity_resource_id = optional(string)<br/>  }))</pre> | `{}` | no |
| sku | Pricing tier: `PerGB2018` (pay as you go), `CapacityReservation` (commitment tier, see `reservation_capacity_in_gb_per_day`) or `LACluster` (linked to a dedicated cluster). | `string` | `"PerGB2018"` | no |
| tags | Tags assigned to the workspace. | `map(string)` | `{}` | no |

## Outputs

| Name | Description |
| ---- | ----------- |
| id | Resource ID of the workspace, for diagnostic settings of other resources. |
| name | Name of the workspace. |
| principal_id | Object ID of the system-assigned identity, or null without one. |
| resource | The whole `azurerm_log_analytics_workspace` resource. Sensitive, because it includes the shared keys. |
| role_assignment_ids | IDs of the role assignments, by the keys of `role_assignments`. |
| workspace_id | Workspace (customer) ID, the GUID that agents and queries use. |
<!-- END_TF_DOCS -->

## License

This project is licensed under the [MIT License](LICENSE).
