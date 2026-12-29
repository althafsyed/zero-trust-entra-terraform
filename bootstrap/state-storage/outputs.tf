output "storage_account_name" {
  description = "Value for the TFSTATE_STORAGE_ACCOUNT secret."
  value       = azurerm_storage_account.state.name
}
