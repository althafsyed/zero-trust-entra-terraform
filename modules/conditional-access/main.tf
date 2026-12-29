data "azuread_group" "break_glass" {
  object_id = var.break_glass_group_object_id

  lifecycle {
    postcondition {
      condition     = self.assignable_to_role
      error_message = "The break-glass group must be role-assignable. Otherwise any Groups Administrator could join it and bypass every policy."
    }

    postcondition {
      condition     = length(self.members) >= 2
      error_message = "The break-glass group needs at least two emergency access accounts."
    }
  }
}

resource "azuread_named_location" "trusted" {
  count = length(var.trusted_ip_ranges) > 0 ? 1 : 0

  display_name = "${var.name_prefix} Trusted locations"

  ip {
    ip_ranges = sort(var.trusted_ip_ranges)
    trusted   = true
  }
}

resource "azuread_conditional_access_policy" "this" {
  for_each = local.policies

  display_name = "${var.name_prefix} ${each.key} ${each.value.title}"
  state        = contains(var.enforced_policies, each.key) ? "enabled" : "enabledForReportingButNotEnforced"

  conditions {
    client_app_types                     = each.value.client_app_types
    sign_in_risk_levels                  = each.value.sign_in_risk
    user_risk_levels                     = each.value.user_risk
    authentication_flow_transfer_methods = each.value.device_code_flow ? ["deviceCodeFlow"] : null

    applications {
      included_applications = each.value.user_actions == null ? ["All"] : null
      included_user_actions = each.value.user_actions
    }

    users {
      included_users  = var.scope == "tenant" && each.value.audience == "users" ? ["All"] : null
      included_roles  = var.scope == "tenant" && each.value.audience == "admins" ? sort(values(local.admin_role_template_ids)) : null
      included_groups = var.scope == "pilot" ? sort(var.pilot_group_object_ids) : null
      excluded_groups = [data.azuread_group.break_glass.object_id]
    }

    dynamic "locations" {
      for_each = each.value.exclude_trusted_ips && length(var.trusted_ip_ranges) > 0 ? [1] : []

      content {
        included_locations = ["All"]
        excluded_locations = [azuread_named_location.trusted[0].object_id]
      }
    }
  }

  dynamic "grant_controls" {
    for_each = each.value.grant != null || each.value.auth_strength_id != null ? [1] : []

    content {
      operator                          = each.value.grant_operator
      built_in_controls                 = each.value.grant
      authentication_strength_policy_id = each.value.auth_strength_id
    }
  }

  dynamic "session_controls" {
    for_each = each.value.reauth_every_time || each.value.sign_in_hours != null || each.value.never_persist ? [1] : []

    content {
      sign_in_frequency_interval = each.value.reauth_every_time ? "everyTime" : "timeBased"
      sign_in_frequency          = each.value.sign_in_hours
      sign_in_frequency_period   = each.value.sign_in_hours == null ? null : "hours"
      persistent_browser_mode    = each.value.never_persist ? "never" : null
    }
  }
}
