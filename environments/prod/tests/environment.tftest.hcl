mock_provider "azuread" {
  mock_data "azuread_group" {
    defaults = {
      object_id          = "00000000-0000-0000-0000-00000000b6b6"
      assignable_to_role = true
      members            = ["00000000-0000-0000-0000-0000000000a1", "00000000-0000-0000-0000-0000000000a2"]
    }
  }

  mock_data "azuread_user" {
    defaults = {
      object_id = "00000000-0000-0000-0000-0000000000e1"
    }
  }
}

variables {
  eligible_admins = {
    alex = {
      user_principal_name = "alex.admin@example.onmicrosoft.com"
      groups              = ["conditional-access-admin"]
    }
  }
}

run "plans_policies_and_eligibility" {
  command = plan

  assert {
    condition     = length(output.policy_states) == 8
    error_message = "Expected eight Conditional Access policies."
  }

  assert {
    condition     = output.eligible_assignments == tolist(["conditional-access-admin/alex"])
    error_message = "Alex should be eligible for exactly one group."
  }
}

run "rejects_unknown_group" {
  command = plan

  variables {
    eligible_admins = {
      alex = {
        user_principal_name = "alex.admin@example.onmicrosoft.com"
        groups              = ["global-admin"]
      }
    }
  }

  expect_failures = [var.eligible_admins]
}

run "rejects_email_address_as_alias" {
  command = plan

  variables {
    eligible_admins = {
      "alex@example.com" = {
        user_principal_name = "alex.admin@example.onmicrosoft.com"
        groups              = []
      }
    }
  }

  expect_failures = [var.eligible_admins]
}
