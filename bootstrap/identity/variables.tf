variable "break_glass_user_object_ids" {
  description = "Object IDs of the emergency access accounts. Create them first (docs/setup.md, step 1), so no credential reaches Terraform state."
  type        = set(string)

  validation {
    condition     = length(var.break_glass_user_object_ids) >= 2
    error_message = "Provide at least two emergency access accounts."
  }
}

variable "approver_user_object_ids" {
  description = "Object IDs of the people who approve privileged activations."
  type        = set(string)

  validation {
    condition     = length(var.approver_user_object_ids) >= 1
    error_message = "Provide at least one approver. Nobody can approve their own request, so use two in real life."
  }
}

variable "role_groups" {
  description = "Just-in-time admin groups per environment, and the directory role template ID each one holds."
  type        = map(map(string))
  default = {
    dev = {
      reports-reader = "4a5d8f65-41da-4de4-8968-e035b65339cf"
    }
    prod = {
      conditional-access-admin = "b1be1c3e-b65d-4f19-8427-f6fa0d97feb9"
      user-admin               = "fe930be7-5e62-47db-91af-98c3a49a38b1"
      security-reader          = "5d6b6bb7-de71-4623-b4af-96380a352509"
    }
  }

  validation {
    condition = length(setintersection(flatten([for groups in var.role_groups : values(groups)]), [
      "62e90394-69f5-4237-9190-012177145e10", # Global Administrator
      "e8611ab8-c189-46e8-94e1-60213ab1f814", # Privileged Role Administrator
      "7be44c8a-adaf-4e2a-84d6-ab2649e08a13", # Privileged Authentication Administrator
    ])) == 0
    error_message = "These groups are controlled by the pipeline, so they must not hold a role that can take over the tenant."
  }
}

variable "github_repository" {
  description = "The repository allowed to sign in. IDs: gh api repos/OWNER/REPO --jq '{owner_id: .owner.id, repository_id: .id}'"
  type = object({
    owner         = string
    owner_id      = number
    name          = string
    repository_id = number
  })
}

variable "use_immutable_subject" {
  description = "Match GitHub's ID-based OIDC subject. Repositories created since 15 July 2026 use it by default."
  type        = bool
  default     = true
}
