# Not managed by the pipeline: this needs RoleManagement.ReadWrite.Directory, which is effectively Global Admin.

resource "azuread_group" "break_glass" {
  display_name            = "ZT-BreakGlass"
  description             = "Emergency access accounts. Excluded from every Conditional Access policy."
  security_enabled        = true
  assignable_to_role      = true
  prevent_duplicate_names = true
  members                 = var.break_glass_user_object_ids

  lifecycle {
    prevent_destroy = true
  }
}

resource "azuread_group" "approvers" {
  display_name            = "ZT-PIM-Approvers"
  description             = "Approves just-in-time activation of privileged groups."
  security_enabled        = true
  assignable_to_role      = true
  prevent_duplicate_names = true
  members                 = var.approver_user_object_ids
}

# members are added manually
resource "azuread_group" "pilot" {
  display_name            = "ZT-Pilot-Users"
  description             = "Test users targeted by the dev Conditional Access policies."
  security_enabled        = true
  prevent_duplicate_names = true

  lifecycle {
    ignore_changes = [members]
  }
}

locals {
  role_groups = merge([
    for environment, groups in var.role_groups : {
      for key, role_id in groups : "${environment}-${key}" => role_id
    }
  ]...)
}

resource "azuread_group" "role" {
  for_each = local.role_groups

  display_name            = "ZT-PIM-${each.key}"
  description             = "Just-in-time admin access. Members are added only by PIM activation."
  security_enabled        = true
  assignable_to_role      = true
  prevent_duplicate_names = true

  lifecycle {
    # PIM changes membership on activation
    ignore_changes = [members]
  }
}

# Permanent assignment to an empty group. Access comes from PIM membership.
resource "azuread_directory_role_assignment" "role" {
  for_each = local.role_groups

  role_id             = each.value
  principal_object_id = azuread_group.role[each.key].object_id

  depends_on = [azuread_directory_role.this]
}

resource "azuread_directory_role" "this" {
  for_each = toset(values(local.role_groups))

  template_id = each.value
}
