output "server_id" {
  description = "Linode ID of the platform server"
  value       = linode_instance.devops_server.id
}

output "server_label" {
  description = "Name of the platform server"
  value       = linode_instance.devops_server.label
}

output "firewall_id" {
  description = "ID of the Cloud Firewall attached to the platform server"
  value       = linode_firewall.devops_server.id
}

output "ssh_hostname" {
  description = "SSH host name (through Cloudflare Tunnel and Access)"
  value       = local.ssh_hostname
}

output "k8s_hostname" {
  description = "Kubernetes API host name (cloudflared access tcp, owner only)"
  value       = local.k8s_hostname
}

output "whoami_hostname" {
  description = "Test page host name (owner only)"
  value       = local.whoami_hostname
}

output "access_client_id" {
  description = "Service token ID the GitHub runner uses to pass Cloudflare Access"
  value       = cloudflare_zero_trust_access_service_token.runner.client_id
  sensitive   = true
}

output "access_client_secret" {
  description = "Service token secret the GitHub runner uses to pass Cloudflare Access"
  value       = cloudflare_zero_trust_access_service_token.runner.client_secret
  sensitive   = true
}
