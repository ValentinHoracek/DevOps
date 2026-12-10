# Cloud Firewall (stateful: replies to allowed connections are let through).
# Inbound: no rules, everything dropped. All access (SSH, later Kubernetes API and web) goes through
# Cloudflare Tunnel, which the server opens outbound.
# Outbound: allow-list. Only what the server needs is allowed; anything else (malware calling home on odd ports) is dropped.
resource "linode_firewall" "devops_server" {
  label           = "${var.label}-fw"
  inbound_policy  = "DROP"
  outbound_policy = "DROP"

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

  # Cloudflare Tunnel: cloudflared uses QUIC (UDP) and falls back to HTTP/2 (TCP)
  outbound {
    label    = "allow-tunnel-udp"
    action   = "ACCEPT"
    protocol = "UDP"
    ports    = "7844"
    ipv4     = ["0.0.0.0/0"]
    ipv6     = ["::/0"]
  }

  outbound {
    label    = "allow-tunnel-tcp"
    action   = "ACCEPT"
    protocol = "TCP"
    ports    = "7844"
    ipv4     = ["0.0.0.0/0"]
    ipv6     = ["::/0"]
  }

  linodes = [linode_instance.devops_server.id]
}
