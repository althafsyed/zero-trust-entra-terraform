mock_provider "azuread" {
  mock_data "azuread_application_published_app_ids" {
    defaults = {
      result = { MicrosoftGraph = "00000003-0000-0000-c000-000000000000" }
    }
  }

  mock_data "azuread_service_principal" {
    defaults = {
      client_id = "00000003-0000-0000-c000-000000000000"
      object_id = "00000000-0000-0000-0000-0000000000cc"
      app_role_ids = {
        "Group.Read.All"                                       = "00000000-0000-0000-0000-000000000011"
        "Policy.Read.All"                                      = "00000000-0000-0000-0000-000000000012"
        "PrivilegedEligibilitySchedule.Read.AzureADGroup"      = "00000000-0000-0000-0000-000000000013"
        "RoleManagementPolicy.Read.AzureADGroup"               = "00000000-0000-0000-0000-000000000014"
        "User.Read.All"                                        = "00000000-0000-0000-0000-000000000015"
        "Policy.ReadWrite.ConditionalAccess"                   = "00000000-0000-0000-0000-000000000016"
        "PrivilegedEligibilitySchedule.ReadWrite.AzureADGroup" = "00000000-0000-0000-0000-000000000017"
        "RoleManagementPolicy.ReadWrite.AzureADGroup"          = "00000000-0000-0000-0000-000000000018"
      }
    }
  }
}

variables {
  break_glass_user_object_ids = ["00000000-0000-0000-0000-000000000001", "00000000-0000-0000-0000-000000000002"]
  approver_user_object_ids    = ["00000000-0000-0000-0000-000000000003"]
  github_repository = {
    owner         = "contoso"
    owner_id      = 111
    name          = "identity"
    repository_id = 222
  }
}

run "pull_requests_get_a_read_only_identity" {
  command = plan

  assert {
    condition     = azuread_application_federated_identity_credential.github["plan/pull-request"].subject == "repo:contoso@111/identity@222:pull_request"
    error_message = "The pull request subject is wrong."
  }

  assert {
    condition     = length([for key in keys(azuread_app_role_assignment.graph) : key if startswith(key, "plan/") && strcontains(key, "Write")]) == 0
    error_message = "The plan identity can write."
  }
}

run "write_access_needs_a_github_environment" {
  command = plan

  assert {
    condition = alltrue([
      for key, credential in azuread_application_federated_identity_credential.github :
      strcontains(credential.subject, ":environment:") if startswith(key, "apply-")
    ])
    error_message = "An apply identity can be used without going through an environment."
  }
}

run "pipeline_cannot_assign_directory_roles" {
  command = plan

  assert {
    condition     = length([for key in keys(azuread_app_role_assignment.graph) : key if strcontains(key, "RoleManagement.ReadWrite.Directory") || strcontains(key, "AppRoleAssignment")]) == 0
    error_message = "The pipeline holds a permission that leads to Global Administrator."
  }
}

run "rejects_global_admin_in_a_pipeline_controlled_group" {
  command = plan

  variables {
    role_groups = { prod = { root = "62e90394-69f5-4237-9190-012177145e10" } }
  }

  expect_failures = [var.role_groups]
}

run "rejects_single_break_glass_account" {
  command = plan

  variables {
    break_glass_user_object_ids = ["00000000-0000-0000-0000-000000000001"]
  }

  expect_failures = [var.break_glass_user_object_ids]
}
