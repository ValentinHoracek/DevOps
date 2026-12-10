output "server_ip" {
  description = "Public IPv4 address of the platform server (sensitive: the repository and its run logs are public)"
  value       = one(linode_instance.devops_server.ipv4)
  sensitive   = true
}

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
