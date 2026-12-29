mock_provider "azuread" {}

variables {
  approver_group_object_id = "00000000-0000-0000-0000-0000000000aa"
  groups = {
    ca-admin = {
      group_object_id          = "00000000-0000-0000-0000-000000000001"
      tier                     = "privileged"
      eligible_user_object_ids = { alex = "00000000-0000-0000-0000-0000000000e1" }
    }
    security-reader = {
      group_object_id          = "00000000-0000-0000-0000-000000000002"
      tier                     = "standard"
      maximum_activation_hours = 8
    }
  }
}

run "privileged_groups_need_approval" {
  command = plan

  assert {
    condition = (
      azuread_group_role_management_policy.member["ca-admin"].activation_rules[0].require_approval &&
      one(azuread_group_role_management_policy.member["ca-admin"].activation_rules[0].approval_stage[0].primary_approver).object_id == var.approver_group_object_id
    )
    error_message = "Privileged activation must be approved by the approver group."
  }

  assert {
    condition     = !azuread_group_role_management_policy.member["security-reader"].activation_rules[0].require_approval
    error_message = "Standard groups should not wait for approval."
  }
}

run "every_activation_needs_mfa_and_a_reason" {
  command = plan

  assert {
    condition = alltrue([
      for p in azuread_group_role_management_policy.member :
      p.activation_rules[0].require_multifactor_authentication && p.activation_rules[0].require_justification
    ])
    error_message = "Activation is possible without MFA or without a justification."
  }
}

run "nothing_is_permanent" {
  command = plan

  assert {
    condition = alltrue([
      for p in azuread_group_role_management_policy.member :
      p.eligible_assignment_rules[0].expiration_required && p.active_assignment_rules[0].expiration_required
    ])
    error_message = "An assignment could last forever."
  }

  assert {
    condition     = azuread_privileged_access_group_eligibility_schedule.member["ca-admin/alex"].duration == "P90D"
    error_message = "Eligibility must expire."
  }
}

run "rejects_long_privileged_activation" {
  command = plan

  variables {
    groups = {
      ca-admin = {
        group_object_id          = "00000000-0000-0000-0000-000000000001"
        tier                     = "privileged"
        maximum_activation_hours = 8
      }
    }
  }

  expect_failures = [var.groups]
}
