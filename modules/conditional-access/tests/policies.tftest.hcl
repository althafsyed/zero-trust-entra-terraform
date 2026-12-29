mock_provider "azuread" {
  mock_data "azuread_group" {
    defaults = {
      object_id          = "00000000-0000-0000-0000-00000000b6b6"
      assignable_to_role = true
      members            = ["00000000-0000-0000-0000-0000000000a1", "00000000-0000-0000-0000-0000000000a2"]
    }
  }
}

variables {
  name_prefix                 = "TEST"
  break_glass_group_object_id = "00000000-0000-0000-0000-00000000b6b6"
  scope                       = "tenant"
}

run "everything_starts_report_only" {
  command = plan

  assert {
    condition     = alltrue([for p in azuread_conditional_access_policy.this : p.state == "enabledForReportingButNotEnforced"])
    error_message = "A policy is enforced without being listed in enforced_policies."
  }
}

run "break_glass_is_excluded_from_every_policy" {
  command = plan

  assert {
    condition = alltrue([
      for p in azuread_conditional_access_policy.this :
      contains(p.conditions[0].users[0].excluded_groups, var.break_glass_group_object_id)
    ])
    error_message = "A policy could lock out the emergency access accounts."
  }
}

run "only_listed_policies_are_enforced" {
  command = plan

  variables {
    enforced_policies = ["CA002"]
  }

  assert {
    condition     = [for k, p in azuread_conditional_access_policy.this : k if p.state == "enabled"] == ["CA002"]
    error_message = "Enforcement must follow enforced_policies exactly."
  }
}

run "controls_match_intent" {
  command = plan

  assert {
    condition = (
      azuread_conditional_access_policy.this["CA002"].grant_controls[0].built_in_controls == tolist(["block"]) &&
      azuread_conditional_access_policy.this["CA002"].conditions[0].client_app_types == tolist(["exchangeActiveSync", "other"])
    )
    error_message = "CA002 must block legacy clients only."
  }

  assert {
    condition     = endswith(azuread_conditional_access_policy.this["CA003"].grant_controls[0].authentication_strength_policy_id, "000000000004")
    error_message = "CA003 must require phishing-resistant MFA."
  }

  assert {
    condition     = contains(azuread_conditional_access_policy.this["CA003"].conditions[0].users[0].included_roles, "62e90394-69f5-4237-9190-012177145e10")
    error_message = "CA003 must cover Global Administrator."
  }

  assert {
    condition     = azuread_conditional_access_policy.this["CA005"].grant_controls[0].operator == "AND"
    error_message = "A risky user must pass MFA and change their password, not either one."
  }

  assert {
    condition = alltrue([
      for k in ["CA004", "CA005"] :
      azuread_conditional_access_policy.this[k].session_controls[0].sign_in_frequency_interval == "everyTime"
    ])
    error_message = "Risk policies must force a fresh sign-in."
  }

  assert {
    condition     = tolist(azuread_conditional_access_policy.this["CA006"].conditions[0].authentication_flow_transfer_methods) == tolist(["deviceCodeFlow"])
    error_message = "CA006 must be limited to device code flow. Without the condition it would block everything."
  }
}

run "pilot_scope_never_targets_the_tenant" {
  command = plan

  variables {
    scope                  = "pilot"
    pilot_group_object_ids = ["00000000-0000-0000-0000-0000000000f1"]
  }

  assert {
    condition = alltrue([
      for p in azuread_conditional_access_policy.this :
      p.conditions[0].users[0].included_groups == tolist(["00000000-0000-0000-0000-0000000000f1"]) &&
      try(length(p.conditions[0].users[0].included_users), 0) == 0 &&
      try(length(p.conditions[0].users[0].included_roles), 0) == 0
    ])
    error_message = "A pilot policy reaches users outside the pilot group."
  }
}

run "rejects_empty_pilot" {
  command = plan

  variables {
    scope = "pilot"
  }

  expect_failures = [var.pilot_group_object_ids]
}

run "rejects_unknown_policy_key" {
  command = plan

  variables {
    enforced_policies = ["CA999"]
  }

  expect_failures = [var.enforced_policies]
}

run "rejects_single_break_glass_account" {
  command = plan

  override_data {
    target = data.azuread_group.break_glass
    values = {
      assignable_to_role = true
      members            = ["00000000-0000-0000-0000-0000000000a1"]
    }
  }

  expect_failures = [data.azuread_group.break_glass]
}

run "rejects_unprotected_break_glass_group" {
  command = plan

  override_data {
    target = data.azuread_group.break_glass
    values = {
      assignable_to_role = false
      members            = ["00000000-0000-0000-0000-0000000000a1", "00000000-0000-0000-0000-0000000000a2"]
    }
  }

  expect_failures = [data.azuread_group.break_glass]
}
