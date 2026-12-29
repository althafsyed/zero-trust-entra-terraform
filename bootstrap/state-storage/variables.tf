variable "storage_account_name" {
  description = "Globally unique storage account name."
  type        = string

  validation {
    condition     = can(regex("^[a-z0-9]{3,24}$", var.storage_account_name))
    error_message = "Use 3 to 24 lowercase letters and digits."
  }
}

variable "location" {
  description = "Azure region."
  type        = string
  default     = "westeurope"
}

variable "principal_object_ids" {
  description = "The principal_object_ids output of bootstrap/identity."
  type        = map(string)

  validation {
    condition     = length(setsubtract(["plan", "apply-dev", "apply-prod"], keys(var.principal_object_ids))) == 0
    error_message = "principal_object_ids needs the keys plan, apply-dev and apply-prod."
  }
}
