terraform {
  required_version = ">= 1.14"

  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "~> 5.0"
    }
  }
}

provider "azurerm" {
  features {}
}

data "azurerm_client_config" "current" {}

module "resource_group" {
  source = "git::https://github.com/Think-Cube/terraform-azurerm-resource-group.git?ref=v1.0.0"

  name     = "rg-monitoring-prod-weu"
  location = var.location
}

# A central workspace for a production environment: longer retention, a daily
# cap against runaway ingestion, cheaper container logs, seven years of security
# events, its own audit log and read access for operators.
module "log_analytics_workspace" {
  # Outside this repository:
  # source = "git::https://github.com/Think-Cube/terraform-azurerm-log-analytics-workspace.git?ref=v1.0.0"
  source = "../.."

  name                = "log-platform-prod-weu"
  resource_group_name = module.resource_group.name
  location            = var.location

  retention_in_days = 90
  daily_quota_gb    = 20

  tables = {
    ContainerLogV2 = { plan = "Basic" }
    SecurityEvent  = { total_retention_in_days = 2556 }
  }

  diagnostic_settings = {
    audit = {
      log_groups        = ["audit"]
      metric_categories = []
    }
  }

  lock = {
    kind  = "CanNotDelete"
    notes = "Central logs of the production environment."
  }

  role_assignments = {
    operators = {
      role_definition_id_or_name = "Log Analytics Reader"
      principal_id               = data.azurerm_client_config.current.object_id
    }
  }

  tags = {
    environment = "production"
  }
}
