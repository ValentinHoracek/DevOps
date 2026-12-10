terraform {
  required_version = ">= 1.12"

  # State lives in Azure Storage (see bootstrap/README.md).
  # Sign-in: Entra ID only (access keys are disabled on the account).
  # GitHub Actions sets ARM_USE_OIDC=true; locally `az login` is used.
  backend "azurerm" {
    resource_group_name  = "rg-devops-tfstate"
    storage_account_name = "stdevopstfstate8836a5"
    container_name       = "tfstate"
    key                  = "platform.tfstate"
    use_azuread_auth     = true
  }

  required_providers {
    linode = {
      source  = "linode/linode"
      version = "~> 3.14.1"
    }
  }
}

provider "linode" {
  token = var.linode_token
}

locals {
  tags = concat(
    ["devops", "platform"],
    var.keep_until == "" ? [] : ["keep-until-${var.keep_until}"],
  )
}

resource "linode_instance" "devops_server" {
  label           = var.label
  image           = var.image
  region          = var.region
  type            = var.server_type
  authorized_keys = [var.ssh_public_key]
  tags            = local.tags
}
