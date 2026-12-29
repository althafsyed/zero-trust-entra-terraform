terraform {
  required_version = ">= 1.11, < 2.0"

  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "~> 5.16"
    }
  }
}

# Run locally. Needs ARM_SUBSCRIPTION_ID.
provider "azurerm" {
  storage_use_azuread = true

  features {}
}
