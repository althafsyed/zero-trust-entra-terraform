variable "groups" {
  description = <<-EOT
    Role-assignable groups to put under Privileged Identity Management.
    tier "privileged" always needs approval and activates for at most 4 hours.
    tier "standard" activates without approval for at most 8 hours.
  EOT
  type = map(object({
    group_object_id           = string
    tier                      = string
    maximum_activation_hours  = optional(number, 2)
    eligible_user_object_ids  = optional(map(string), {})
    eligibility_justification = optional(string, "Managed by Terraform")
  }))

  validation {
    condition     = alltrue([for g in var.groups : contains(["privileged", "standard"], g.tier)])
    error_message = "tier must be \"privileged\" or \"standard\"."
  }

  validation {
    condition = alltrue([
      for g in var.groups :
      floor(g.maximum_activation_hours) == g.maximum_activation_hours &&
      g.maximum_activation_hours >= 1 &&
      g.maximum_activation_hours <= (g.tier == "privileged" ? 4 : 8)
    ])
    error_message = "Activation must be a whole number of hours: at most 4 for privileged groups and 8 for standard groups."
  }
}

variable "approver_group_object_id" {
  description = "Group whose members approve activations of privileged groups."
  type        = string
}

variable "eligibility_duration" {
  description = "How long an eligible assignment lasts before someone must renew it."
  type        = string
  default     = "P90D"

  validation {
    condition     = contains(["P15D", "P30D", "P90D", "P180D"], var.eligibility_duration)
    error_message = "eligibility_duration must be P15D, P30D, P90D or P180D."
  }
}
