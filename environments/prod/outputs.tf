# used by scripts/plan_guard.py
output "break_glass_group_object_id" {
  description = "Object ID of the emergency access group."
  value       = data.azuread_group.foundation["break_glass"].object_id
}

output "policy_states" {
  description = "State of each Conditional Access policy."
  value       = module.conditional_access.policy_states
}

output "eligible_assignments" {
  description = "Eligible assignments, as group/alias keys."
  value       = module.pim_groups.eligible_assignments
}
