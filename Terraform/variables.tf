variable "linode_token" {
  description = "Linode API token (GitHub environment secret LINODE_TOKEN)"
  type        = string
  sensitive   = true
}

variable "ssh_public_key" {
  description = "Public part of the platform SSH key (GitHub environment variable SSH_PUBLIC_KEY)"
  type        = string
}

variable "cloudflare_api_token" {
  description = "Cloudflare API token (GitHub environment secret CLOUDFLARE_API_TOKEN)"
  type        = string
  sensitive   = true
}

variable "cloudflare_account_id" {
  description = "Cloudflare account ID (GitHub environment variable CLOUDFLARE_ACCOUNT_ID)"
  type        = string
}

variable "cloudflare_zone_id" {
  description = "Cloudflare zone ID of the domain (GitHub environment variable CLOUDFLARE_ZONE_ID)"
  type        = string
}

variable "access_github_idp_id" {
  description = "ID of the GitHub login method in Cloudflare Access (GitHub environment variable ACCESS_GITHUB_IDP_ID)"
  type        = string
}

variable "access_allowed_email" {
  description = "The only email allowed through Cloudflare Access (GitHub environment secret ACCESS_ALLOWED_EMAIL)"
  type        = string
  sensitive   = true
}

variable "access_team_name" {
  description = "Cloudflare Zero Trust team name: <name>.cloudflareaccess.com (GitHub environment variable ACCESS_TEAM_NAME)"
  type        = string

  validation {
    condition     = can(regex("^[a-z0-9-]+$", var.access_team_name))
    error_message = "Only the team name, e.g. \"myteam\" for myteam.cloudflareaccess.com."
  }
}

variable "domain" {
  description = "Domain for the platform host names (ssh.<domain>, ...)"
  type        = string
  default     = "valentinhoracek.com"
}

variable "server_type" {
  description = "Linode plan of the platform server (g6-standard-2 = Linode 4 GB, 2 vCPU)"
  type        = string
  default     = "g6-standard-2"
}

variable "region" {
  description = "Linode region"
  type        = string
  default     = "eu-central"
}

variable "image" {
  description = "Operating system image"
  type        = string
  default     = "linode/ubuntu24.04"
}

variable "label" {
  description = "Name of the platform server (also used for the tunnel and Access objects)"
  type        = string
  default     = "devops-server"
}

variable "keep_until" {
  description = "Date (YYYY-MM-DD) of the night the nightly destroy should skip; empty = no skip"
  type        = string
  default     = ""

  validation {
    condition     = can(regex("^(\\d{4}-\\d{2}-\\d{2})?$", var.keep_until))
    error_message = "The keep_until value must be empty or a date in the form YYYY-MM-DD."
  }
}
