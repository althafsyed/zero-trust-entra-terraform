variable "eligible_admins" {
  description = "People who may activate admin groups. Keys are aliases, because they appear in plans and logs."
  type = map(object({
    user_principal_name = string
    groups              = set(string)
  }))
  default = {}

  validation {
    condition     = alltrue([for alias in keys(var.eligible_admins) : !strcontains(alias, "@")])
    error_message = "Use an alias as the key, not an email address."
  }

  validation {
    condition     = alltrue([for a in var.eligible_admins : length(setsubtract(a.groups, keys(local.role_groups))) == 0])
    error_message = "eligible_admins names a group that this environment does not define."
  }
}

variable "trusted_ip_ranges" {
  description = "Public IP ranges treated as trusted for security info registration."
  type        = set(string)
  default     = []
}
