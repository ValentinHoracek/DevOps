# Cloud Firewall (stateful: replies to allowed connections are let through).
# Inbound: everything dropped except SSH. SSH uses key-only login; in phase 2 access moves behind Cloudflare Tunnel.
# Outbound: allow-list. Only what the server needs is allowed; anything else (malware calling home on odd ports) is dropped.
# Phase 2 adds Cloudflare Tunnel (port 7844).
resource "linode_firewall" "devops_server" {
  label           = "${var.label}-fw"
  inbound_policy  = "DROP"
  outbound_policy = "DROP"

  inbound {
    label    = "allow-ssh"
    action   = "ACCEPT"
    protocol = "TCP"
    ports    = "22"
    ipv4     = ["0.0.0.0/0"]
    ipv6     = ["::/0"]
  }

  # apt (Ubuntu mirrors use HTTP), downloads, container images, GitHub
  outbound {
    label    = "allow-web"
    action   = "ACCEPT"
    protocol = "TCP"
    ports    = "80,443"
    ipv4     = ["0.0.0.0/0"]
    ipv6     = ["::/0"]
  }

  outbound {
    label    = "allow-dns-udp"
    action   = "ACCEPT"
    protocol = "UDP"
    ports    = "53"
    ipv4     = ["0.0.0.0/0"]
    ipv6     = ["::/0"]
  }

  outbound {
    label    = "allow-dns-tcp"
    action   = "ACCEPT"
    protocol = "TCP"
    ports    = "53"
    ipv4     = ["0.0.0.0/0"]
    ipv6     = ["::/0"]
  }

  # time sync (NTP)
  outbound {
    label    = "allow-ntp"
    action   = "ACCEPT"
    protocol = "UDP"
    ports    = "123"
    ipv4     = ["0.0.0.0/0"]
    ipv6     = ["::/0"]
  }

  linodes = [linode_instance.devops_server.id]
}
