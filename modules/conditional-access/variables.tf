variable "name_prefix" {
  description = "Prefix for every policy name, so environments sharing one tenant stay distinguishable."
  type        = string
}

variable "break_glass_group_object_id" {
  description = "Object ID of the role-assignable group that holds the emergency access accounts. It is excluded from every policy."
  type        = string
}

variable "scope" {
  description = "\"pilot\" limits every policy to pilot_group_object_ids. \"tenant\" targets all users, or all listed admin roles."
  type        = string
  default     = "pilot"

  validation {
    condition     = contains(["pilot", "tenant"], var.scope)
    error_message = "scope must be \"pilot\" or \"tenant\"."
  }
}

variable "pilot_group_object_ids" {
  description = "Groups targeted when scope is \"pilot\"."
  type        = set(string)
  default     = []

  validation {
    condition     = var.scope != "pilot" || length(var.pilot_group_object_ids) > 0
    error_message = "scope \"pilot\" needs at least one pilot group. An empty pilot must never silently widen to the whole tenant."
  }
}

variable "enforced_policies" {
  description = "Policy keys (such as CA002) that are enforced. Every other policy stays in report-only mode."
  type        = set(string)
  default     = []

  validation {
    condition = length(setsubtract(var.enforced_policies, [
      "CA001", "CA002", "CA003", "CA004", "CA005", "CA006", "CA007", "CA008",
    ])) == 0
    error_message = "enforced_policies contains an unknown policy key. Valid keys are CA001 to CA008."
  }
}

variable "trusted_ip_ranges" {
  description = "Public IP ranges, in CIDR form, from which users may register security info without existing MFA."
  type        = set(string)
  default     = []
}

variable "admin_sign_in_frequency_hours" {
  description = "How often administrators must sign in again."
  type        = number
  default     = 4

  validation {
    condition     = var.admin_sign_in_frequency_hours >= 1 && var.admin_sign_in_frequency_hours <= 12
    error_message = "admin_sign_in_frequency_hours must be between 1 and 12."
  }
}
