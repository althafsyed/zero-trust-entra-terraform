locals {
  environments = toset(["dev", "prod"])
}

resource "azurerm_resource_group" "state" {
  name     = "rg-zero-trust-tfstate"
  location = var.location
}

resource "azurerm_storage_account" "state" {
  # checkov:skip=CKV_AZURE_59:GitHub-hosted runners have no fixed IP
  # checkov:skip=CKV2_AZURE_33:would need self-hosted runners
  # checkov:skip=CKV_AZURE_33:queue service not used
  # checkov:skip=CKV2_AZURE_1:Microsoft-managed keys are fine for a lab
  name                            = var.storage_account_name
  resource_group_name             = azurerm_resource_group.state.name
  location                        = azurerm_resource_group.state.location
  account_tier                    = "Standard"
  account_replication_type        = "GRS"
  min_tls_version                 = "TLS1_2"
  allow_nested_items_to_be_public = false
  shared_access_key_enabled       = false # Entra ID auth only

  blob_properties {
    versioning_enabled = true

    delete_retention_policy {
      days = 30
    }

    container_delete_retention_policy {
      days = 30
    }
  }

  lifecycle {
    prevent_destroy = true
  }
}

resource "azurerm_storage_container" "state" {
  # checkov:skip=CKV2_AZURE_21:no Log Analytics workspace yet
  for_each = local.environments

  name                  = "tfstate-${each.key}"
  storage_account_id    = azurerm_storage_account.state.id
  container_access_type = "private"
}

resource "azurerm_role_assignment" "plan" {
  for_each = local.environments

  scope                = azurerm_storage_container.state[each.key].id
  role_definition_name = "Storage Blob Data Reader"
  principal_id         = var.principal_object_ids["plan"]
  principal_type       = "ServicePrincipal"
}

resource "azurerm_role_assignment" "apply" {
  for_each = local.environments

  scope                = azurerm_storage_container.state[each.key].id
  role_definition_name = "Storage Blob Data Contributor"
  principal_id         = var.principal_object_ids["apply-${each.key}"]
  principal_type       = "ServicePrincipal"
}
