locals {
  eligibilities = merge([
    for group_key, group in var.groups : {
      for user_key, user_id in group.eligible_user_object_ids :
      "${group_key}/${user_key}" => {
        group_key     = group_key
        user_id       = user_id
        justification = group.eligibility_justification
      }
    }
  ]...)
}

resource "azuread_group_role_management_policy" "member" {
  for_each = var.groups

  group_id = each.value.group_object_id
  role_id  = "member"

  activation_rules {
    maximum_duration                   = "PT${each.value.maximum_activation_hours}H"
    require_multifactor_authentication = true
    require_justification              = true
    require_approval                   = each.value.tier == "privileged"

    dynamic "approval_stage" {
      for_each = each.value.tier == "privileged" ? [1] : []

      content {
        primary_approver {
          object_id = var.approver_group_object_id
          type      = "groupMembers"
        }
      }
    }
  }

  eligible_assignment_rules {
    expiration_required = true
    expire_after        = var.eligibility_duration
  }

  active_assignment_rules {
    expiration_required                = true
    expire_after                       = "P15D"
    require_justification              = true
    require_multifactor_authentication = true
  }

  notification_rules {
    eligible_activations {
      admin_notifications {
        notification_level    = "All"
        default_recipients    = true
        additional_recipients = []
      }
    }
  }
}

resource "azuread_privileged_access_group_eligibility_schedule" "member" {
  for_each = local.eligibilities

  group_id        = var.groups[each.value.group_key].group_object_id
  principal_id    = each.value.user_id
  assignment_type = "member"
  duration        = var.eligibility_duration
  justification   = each.value.justification

  # policy first, then eligibility
  depends_on = [azuread_group_role_management_policy.member]

  lifecycle {
    # Entra stores an end date instead of the duration, so every plan would show a change.
    # To change the duration or renew, replace the resource.
    ignore_changes = [duration]
  }
}
