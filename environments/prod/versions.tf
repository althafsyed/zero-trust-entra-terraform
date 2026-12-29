terraform {
  required_version = ">= 1.11, < 2.0"

  required_providers {
    azuread = {
      source  = "hashicorp/azuread"
      version = "~> 3.10"
    }
  }

  # rest of the config: backend.hcl locally, secrets in CI
  backend "azurerm" {
    use_azuread_auth = true
  }
}

provider "azuread" {}
