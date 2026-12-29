locals {
  # built-in role template IDs
  # https://learn.microsoft.com/entra/identity/role-based-access-control/permissions-reference
  admin_role_template_ids = {
    "Application Administrator"               = "9b895d92-2cd3-44c7-9d02-a6ac2d5ea5c3"
    "Authentication Administrator"            = "c4e39bd9-1100-46d3-8c65-fb160da0071f"
    "Authentication Policy Administrator"     = "0526716b-113d-4c15-b2c8-68e3c22b9f80"
    "Billing Administrator"                   = "b0f54661-2d74-4c50-afa3-1ec803f12efe"
    "Cloud Application Administrator"         = "158c047a-c907-4556-b7ef-446551a6b5f7"
    "Conditional Access Administrator"        = "b1be1c3e-b65d-4f19-8427-f6fa0d97feb9"
    "Exchange Administrator"                  = "29232cdf-9323-42fd-ade2-1d097af3e4de"
    "Global Administrator"                    = "62e90394-69f5-4237-9190-012177145e10"
    "Helpdesk Administrator"                  = "729827e3-9c14-49f7-bb1b-9608f156bbb8"
    "Hybrid Identity Administrator"           = "8ac3fc64-6eca-42ea-9e69-59f4c7b60eb2"
    "Identity Governance Administrator"       = "45d8d3c5-c802-45c6-b32a-1d70b5e1e86e"
    "Intune Administrator"                    = "3a2c62db-5318-420d-8d74-23affee5d9d5"
    "Password Administrator"                  = "966707d0-3269-4727-9be2-8c3a10f19b9d"
    "Privileged Authentication Administrator" = "7be44c8a-adaf-4e2a-84d6-ab2649e08a13"
    "Privileged Role Administrator"           = "e8611ab8-c189-46e8-94e1-60213ab1f814"
    "Security Administrator"                  = "194ae4cb-b126-40b2-bd5b-6091b380977d"
    "SharePoint Administrator"                = "f28a1f50-f6e7-4571-818b-6a12f2af6b6c"
    "User Administrator"                      = "fe930be7-5e62-47db-91af-98c3a49a38b1"
  }

  # built-in "Phishing-resistant MFA" strength
  phishing_resistant_strength_id = "/policies/authenticationStrengthPolicies/00000000-0000-0000-0000-000000000004"

  policy_defaults = {
    audience            = "users" # or "admins"
    client_app_types    = ["all"]
    user_actions        = null
    device_code_flow    = false
    sign_in_risk        = null
    user_risk           = null
    exclude_trusted_ips = false
    grant               = null
    grant_operator      = "OR"
    auth_strength_id    = null
    reauth_every_time   = false
    sign_in_hours       = null
    never_persist       = false
  }

  policy_definitions = {
    CA001 = {
      title = "Require MFA for all users"
      grant = ["mfa"]
    }
    CA002 = {
      title            = "Block legacy authentication"
      client_app_types = ["exchangeActiveSync", "other"]
      grant            = ["block"]
    }
    CA003 = {
      title            = "Require phishing-resistant MFA for admins"
      audience         = "admins"
      auth_strength_id = local.phishing_resistant_strength_id
    }
    CA004 = {
      title             = "Require MFA on medium or high sign-in risk"
      sign_in_risk      = ["medium", "high"]
      grant             = ["mfa"]
      reauth_every_time = true
    }
    CA005 = {
      title             = "Require secure password change on high user risk"
      user_risk         = ["high"]
      grant             = ["mfa", "passwordChange"]
      grant_operator    = "AND"
      reauth_every_time = true
    }
    CA006 = {
      title            = "Block device code flow"
      device_code_flow = true
      grant            = ["block"]
    }
    CA007 = {
      title               = "Protect security info registration"
      user_actions        = ["urn:user:registersecurityinfo"]
      exclude_trusted_ips = true
      grant               = ["mfa"]
    }
    CA008 = {
      title         = "Limit admin session lifetime"
      audience      = "admins"
      sign_in_hours = var.admin_sign_in_frequency_hours
      never_persist = true
    }
  }

  policies = { for key, policy in local.policy_definitions : key => merge(local.policy_defaults, policy) }
}
