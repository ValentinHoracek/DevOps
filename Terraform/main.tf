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
    cloudflare = {
      source  = "cloudflare/cloudflare"
      version = "~> 5.30"
    }
    random = {
      source  = "hashicorp/random"
      version = "~> 3.9"
    }
  }
}

provider "linode" {
  token = var.linode_token
}

provider "cloudflare" {
  api_token = var.cloudflare_api_token
}

locals {
  tags = concat(
    ["devops", "platform"],
    var.keep_until == "" ? [] : ["keep-until-${var.keep_until}"],
  )

  # Tool versions: versions.json is the single source (also used by the workflows and Renovate).
  versions         = jsondecode(file("${path.module}/../versions.json"))
  ssh_hostname     = "ssh.${var.domain}"
  k8s_hostname     = "k8s.${var.domain}"
  argocd_hostname  = "argocd.${var.domain}"
  status_hostname  = "status.${var.domain}"
  grafana_hostname = "grafana.${var.domain}"
}

resource "linode_instance" "devops_server" {
  label  = var.label
  image  = var.image
  region = var.region
  type   = var.server_type
  # Root keeps the key for emergencies only; SSH goes through the tunnel as user devops.
  authorized_keys = [var.ssh_public_key]
  tags            = local.tags

  # First boot: create user devops and start the tunnel (see cloud-init.yaml.tftpl).
  # Contains the tunnel token, so Terraform treats it as sensitive.
  metadata {
    user_data = base64encode(templatefile("${path.module}/cloud-init.yaml.tftpl", {
      hostname            = var.label
      ssh_public_key      = var.ssh_public_key
      tunnel_token        = local.tunnel_token
      cloudflared_version = local.versions.cloudflared.version
      install_script_b64  = filebase64("${path.module}/../scripts/install-cloudflared.sh")
    }))
  }
}
