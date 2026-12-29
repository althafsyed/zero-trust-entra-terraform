output "eligible_assignments" {
  description = "Eligible assignments managed here, as group/person keys."
  value       = sort(keys(azuread_privileged_access_group_eligibility_schedule.member))
}
