locals {
  environment = "prod"

  # keys must match var.role_groups in bootstrap/identity
  role_groups = {
    conditional-access-admin = { tier = "privileged", hours = 2 }
    user-admin               = { tier = "privileged", hours = 4 }
    security-reader          = { tier = "standard", hours = 8 }
  }

  foundation_groups = {
    break_glass = "ZT-BreakGlass"
    approvers   = "ZT-PIM-Approvers"
  }
}

data "azuread_group" "foundation" {
  for_each = local.foundation_groups

  display_name     = each.value
  security_enabled = true
}

data "azuread_group" "role" {
  for_each = local.role_groups

  display_name     = "ZT-PIM-${local.environment}-${each.key}"
  security_enabled = true

  lifecycle {
    postcondition {
      condition     = self.assignable_to_role
      error_message = "This group is not role-assignable, so it is not the protected group that bootstrap created."
    }
  }
}

data "azuread_user" "eligible" {
  for_each = var.eligible_admins

  user_principal_name = each.value.user_principal_name
}

module "conditional_access" {
  source = "../../modules/conditional-access"

  name_prefix                 = "ZT-PROD"
  break_glass_group_object_id = data.azuread_group.foundation["break_glass"].object_id
  scope                       = "tenant"
  trusted_ip_ranges           = var.trusted_ip_ranges

  # everything else stays report-only
  enforced_policies = ["CA001", "CA002", "CA006"]
}

module "pim_groups" {
  source = "../../modules/pim-groups"

  approver_group_object_id = data.azuread_group.foundation["approvers"].object_id

  groups = {
    for key, group in local.role_groups : key => {
      group_object_id          = data.azuread_group.role[key].object_id
      tier                     = group.tier
      maximum_activation_hours = group.hours
      eligible_user_object_ids = {
        for alias, admin in var.eligible_admins :
        alias => data.azuread_user.eligible[alias].object_id if contains(admin.groups, key)
      }
    }
  }
}
