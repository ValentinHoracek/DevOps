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

output "argocd_hostname" {
  description = "Argo CD host name (owner only)"
  value       = local.argocd_hostname
}

output "status_hostname" {
  description = "Status page host name (owner only)"
  value       = local.status_hostname
}

output "grafana_hostname" {
  description = "Grafana host name (owner only)"
  value       = local.grafana_hostname
}

# Sensitive only to keep it out of the public logs. New for every platform life (the Access app is made by up),
# stable within it; Ansible passes it to Grafana, which accepts only tokens for this audience.
output "grafana_access_aud" {
  description = "Audience tag of the Grafana Access app (the aud claim Grafana expects in Cf-Access-Jwt-Assertion)"
  value       = cloudflare_zero_trust_access_application.grafana.aud
  sensitive   = true
}

# Sensitive only to keep them out of the public logs: PKCE needs no secret, but nothing else needs to see them.
output "argocd_oidc_client_id" {
  description = "Client ID of the Cloudflare Access OIDC app Argo CD logs in with"
  value       = cloudflare_zero_trust_access_application.argocd_sso.saas_app.client_id
  sensitive   = true
}

output "argocd_oidc_issuer" {
  description = "OIDC issuer URL for Argo CD (Cloudflare Access team domain + client ID)"
  value       = "https://${var.access_team_name}.cloudflareaccess.com/cdn-cgi/access/sso/oidc/${cloudflare_zero_trust_access_application.argocd_sso.saas_app.client_id}"
  sensitive   = true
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
