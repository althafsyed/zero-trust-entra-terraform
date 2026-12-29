locals {
  repository = var.github_repository
  subject_prefix = (
    var.use_immutable_subject
    ? "repo:${local.repository.owner}@${local.repository.owner_id}/${local.repository.name}@${local.repository.repository_id}"
    : "repo:${local.repository.owner}/${local.repository.name}"
  )

  read_permissions = [
    "Group.Read.All",
    "Policy.Read.All",
    "PrivilegedEligibilitySchedule.Read.AzureADGroup",
    "RoleManagementPolicy.Read.AzureADGroup",
    "User.Read.All",
  ]

  write_permissions = [
    "Group.Read.All",
    "Policy.Read.All",
    "Policy.ReadWrite.ConditionalAccess",
    "PrivilegedEligibilitySchedule.ReadWrite.AzureADGroup",
    "RoleManagementPolicy.ReadWrite.AzureADGroup",
    "User.Read.All",
  ]

  # plan = read-only, apply-* = write and only from a GitHub environment
  identities = merge(
    {
      plan = {
        permissions = local.read_permissions
        subjects = {
          pull-request = "${local.subject_prefix}:pull_request"
          main         = "${local.subject_prefix}:ref:refs/heads/main"
        }
      }
    },
    {
      for environment in keys(var.role_groups) : "apply-${environment}" => {
        permissions = local.write_permissions
        subjects = {
          environment = "${local.subject_prefix}:environment:${environment}"
        }
      }
    },
  )

  federated_credentials = merge([
    for identity, settings in local.identities : {
      for name, subject in settings.subjects : "${identity}/${name}" => {
        identity = identity
        name     = name
        subject  = subject
      }
    }
  ]...)

  permission_grants = merge([
    for identity, settings in local.identities : {
      for permission in settings.permissions : "${identity}/${permission}" => {
        identity   = identity
        permission = permission
      }
    }
  ]...)
}

data "azuread_application_published_app_ids" "well_known" {}

data "azuread_service_principal" "graph" {
  client_id = data.azuread_application_published_app_ids.well_known.result["MicrosoftGraph"]
}

# OIDC only, no client secrets
resource "azuread_application" "pipeline" {
  for_each = local.identities

  display_name            = "zt-github-${each.key}"
  description             = "GitHub Actions identity for ${local.repository.owner}/${local.repository.name}"
  sign_in_audience        = "AzureADMyOrg"
  prevent_duplicate_names = true

  required_resource_access {
    resource_app_id = data.azuread_service_principal.graph.client_id

    dynamic "resource_access" {
      for_each = each.value.permissions

      content {
        id   = data.azuread_service_principal.graph.app_role_ids[resource_access.value]
        type = "Role"
      }
    }
  }
}

resource "azuread_service_principal" "pipeline" {
  for_each = local.identities

  client_id = azuread_application.pipeline[each.key].client_id
}

resource "azuread_application_federated_identity_credential" "github" {
  # checkov:skip=CKV_AZURE_249:subject is computed, covered by tests/identity.tftest.hcl
  for_each = local.federated_credentials

  application_id = azuread_application.pipeline[each.value.identity].id
  display_name   = "github-${each.value.name}"
  issuer         = "https://token.actions.githubusercontent.com"
  audiences      = ["api://AzureADTokenExchange"]
  subject        = each.value.subject
}

# admin consent
resource "azuread_app_role_assignment" "graph" {
  for_each = local.permission_grants

  app_role_id         = data.azuread_service_principal.graph.app_role_ids[each.value.permission]
  principal_object_id = azuread_service_principal.pipeline[each.value.identity].object_id
  resource_object_id  = data.azuread_service_principal.graph.object_id
}
