output "policy_states" {
  description = "State of each Conditional Access policy, by policy key."
  value       = { for key, policy in azuread_conditional_access_policy.this : key => policy.state }
}
