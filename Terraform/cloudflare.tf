# Cloudflare Tunnel and Access. Everything here is created by "up" and destroyed by "down".
# Permanent (set up by hand, see bootstrap/README.md): the API tokens and the GitHub login method.

# The tunnel's secret, made here (new at every up, kept only in the private state).
resource "random_bytes" "tunnel_secret" {
  length = 32
}

# The tunnel: the server connects out to Cloudflare; nothing connects in.
resource "cloudflare_zero_trust_tunnel_cloudflared" "server" {
  account_id    = var.cloudflare_account_id
  name          = var.label
  config_src    = "cloudflare"
  tunnel_secret = random_bytes.tunnel_secret.base64
}

# Token the server's cloudflared uses to run this tunnel (passed in at first boot). Built here from
# account, tunnel and secret, the same format Cloudflare uses: reading it from the API needs edit rights,
# which the read-only PR plan does not have.
locals {
  tunnel_token = base64encode(jsonencode({
    a = var.cloudflare_account_id
    t = cloudflare_zero_trust_tunnel_cloudflared.server.id
    s = random_bytes.tunnel_secret.base64
  }))
}

# Which host name goes where on the server. The last rule answers everything else with 404.
# Targets use 127.0.0.1, not localhost: sshd listens only on 127.0.0.1 (Ansible), and localhost
# could resolve to ::1 first.
resource "cloudflare_zero_trust_tunnel_cloudflared_config" "server" {
  account_id = var.cloudflare_account_id
  tunnel_id  = cloudflare_zero_trust_tunnel_cloudflared.server.id

  config = {
    ingress = [
      {
        hostname = local.ssh_hostname
        service  = "ssh://127.0.0.1:22"
      },
      {
        hostname = local.k8s_hostname
        service  = "tcp://127.0.0.1:6443"
      },
      {
        # Traefik (k3s) chooses the app by the Host header
        hostname = local.argocd_hostname
        service  = "http://127.0.0.1:80"
        origin_request = {
          http_host_header = local.argocd_hostname
        }
      },
      {
        hostname = local.status_hostname
        service  = "http://127.0.0.1:80"
        origin_request = {
          http_host_header = local.status_hostname
        }
      },
      {
        hostname = local.grafana_hostname
        service  = "http://127.0.0.1:80"
        origin_request = {
          http_host_header = local.grafana_hostname
        }
      },
      {
        service = "http_status:404"
      },
    ]
  }
}

resource "cloudflare_dns_record" "ssh" {
  zone_id = var.cloudflare_zone_id
  name    = local.ssh_hostname
  type    = "CNAME"
  content = "${cloudflare_zero_trust_tunnel_cloudflared.server.id}.cfargotunnel.com"
  proxied = true
  ttl     = 1
  comment = "DevOps platform: SSH through Cloudflare Tunnel (created by up, removed by down)"
}

resource "cloudflare_dns_record" "k8s" {
  zone_id = var.cloudflare_zone_id
  name    = local.k8s_hostname
  type    = "CNAME"
  content = "${cloudflare_zero_trust_tunnel_cloudflared.server.id}.cfargotunnel.com"
  proxied = true
  ttl     = 1
  comment = "DevOps platform: Kubernetes API through Cloudflare Tunnel (created by up, removed by down)"
}

resource "cloudflare_dns_record" "argocd" {
  zone_id = var.cloudflare_zone_id
  name    = local.argocd_hostname
  type    = "CNAME"
  content = "${cloudflare_zero_trust_tunnel_cloudflared.server.id}.cfargotunnel.com"
  proxied = true
  ttl     = 1
  comment = "DevOps platform: Argo CD through Cloudflare Tunnel (created by up, removed by down)"
}

resource "cloudflare_dns_record" "status" {
  zone_id = var.cloudflare_zone_id
  name    = local.status_hostname
  type    = "CNAME"
  content = "${cloudflare_zero_trust_tunnel_cloudflared.server.id}.cfargotunnel.com"
  proxied = true
  ttl     = 1
  comment = "DevOps platform: status page through Cloudflare Tunnel (created by up, removed by down)"
}

resource "cloudflare_dns_record" "grafana" {
  zone_id = var.cloudflare_zone_id
  name    = local.grafana_hostname
  type    = "CNAME"
  content = "${cloudflare_zero_trust_tunnel_cloudflared.server.id}.cfargotunnel.com"
  proxied = true
  ttl     = 1
  comment = "DevOps platform: Grafana through Cloudflare Tunnel (created by up, removed by down)"
}

# Login for machines: the GitHub runner uses it to reach SSH (Ansible). New at every up.
resource "cloudflare_zero_trust_access_service_token" "runner" {
  account_id = var.cloudflare_account_id
  name       = "${var.label}-runner"
}

# Only the owner, logged in with GitHub.
resource "cloudflare_zero_trust_access_policy" "owner" {
  account_id = var.cloudflare_account_id
  name       = "${var.label}-owner"
  decision   = "allow"

  include = [
    {
      email = {
        email = var.access_allowed_email
      }
    },
  ]
}

# The GitHub runner, with the service token above.
resource "cloudflare_zero_trust_access_policy" "runner" {
  account_id = var.cloudflare_account_id
  name       = "${var.label}-runner"
  decision   = "non_identity"

  include = [
    {
      service_token = {
        token_id = cloudflare_zero_trust_access_service_token.runner.id
      }
    },
  ]
}

resource "cloudflare_zero_trust_access_application" "ssh" {
  account_id                = var.cloudflare_account_id
  name                      = "${var.label}-ssh"
  domain                    = local.ssh_hostname
  type                      = "self_hosted"
  session_duration          = "24h"
  allowed_idps              = [var.access_github_idp_id]
  auto_redirect_to_identity = true
  app_launcher_visible      = false

  policies = [
    {
      id         = cloudflare_zero_trust_access_policy.owner.id
      precedence = 1
    },
    {
      id         = cloudflare_zero_trust_access_policy.runner.id
      precedence = 2
    },
  ]
}

# Kubernetes API: owner only. No service token until a pipeline needs the cluster.
resource "cloudflare_zero_trust_access_application" "k8s" {
  account_id                = var.cloudflare_account_id
  name                      = "${var.label}-k8s"
  domain                    = local.k8s_hostname
  type                      = "self_hosted"
  session_duration          = "24h"
  allowed_idps              = [var.access_github_idp_id]
  auto_redirect_to_identity = true
  app_launcher_visible      = false

  policies = [
    {
      id         = cloudflare_zero_trust_access_policy.owner.id
      precedence = 1
    },
  ]
}

# Argo CD web interface: owner only (login in front of the host name).
resource "cloudflare_zero_trust_access_application" "argocd" {
  account_id                = var.cloudflare_account_id
  name                      = "${var.label}-argocd"
  domain                    = local.argocd_hostname
  type                      = "self_hosted"
  session_duration          = "24h"
  allowed_idps              = [var.access_github_idp_id]
  auto_redirect_to_identity = true
  app_launcher_visible      = false

  policies = [
    {
      id         = cloudflare_zero_trust_access_policy.owner.id
      precedence = 1
    },
  ]
}

# Status page (GitOps test app): owner only.
resource "cloudflare_zero_trust_access_application" "status" {
  account_id                = var.cloudflare_account_id
  name                      = "${var.label}-status"
  domain                    = local.status_hostname
  type                      = "self_hosted"
  session_duration          = "24h"
  allowed_idps              = [var.access_github_idp_id]
  auto_redirect_to_identity = true
  app_launcher_visible      = false

  policies = [
    {
      id         = cloudflare_zero_trust_access_policy.owner.id
      precedence = 1
    },
  ]
}

# Grafana: owner only. Grafana itself logs the owner in from the token Cloudflare adds to every request
# (Cf-Access-Jwt-Assertion): it checks the signature against the team's public keys and that the token's audience
# is this app (output grafana_access_aud). No OIDC app, no secret.
resource "cloudflare_zero_trust_access_application" "grafana" {
  account_id                = var.cloudflare_account_id
  name                      = "${var.label}-grafana"
  domain                    = local.grafana_hostname
  type                      = "self_hosted"
  session_duration          = "24h"
  allowed_idps              = [var.access_github_idp_id]
  auto_redirect_to_identity = true
  app_launcher_visible      = false

  policies = [
    {
      id         = cloudflare_zero_trust_access_policy.owner.id
      precedence = 1
    },
  ]
}

# Login INTO Argo CD: Cloudflare acts as the OIDC identity provider for Argo CD, so Argo CD gets the owner's
# email in an ID token (no Dex, no GitHub OAuth app). PKCE: argocd-server proves it started the login itself
# (the verifier stays in a browser cookie until the callback), so no client secret is needed (Argo CD keeps no
# secret; the secret Cloudflare makes stays unused in the state). Argo CD 3.x logs in on the server and returns to
# /auth/callback; the old browser-side /pkce/verify address is no longer used.
resource "cloudflare_zero_trust_access_application" "argocd_sso" {
  account_id                = var.cloudflare_account_id
  name                      = "${var.label}-argocd-sso"
  type                      = "saas"
  session_duration          = "24h"
  allowed_idps              = [var.access_github_idp_id]
  auto_redirect_to_identity = true
  app_launcher_visible      = false

  saas_app = {
    auth_type                        = "oidc"
    redirect_uris                    = ["https://${local.argocd_hostname}/auth/callback"]
    grant_types                      = ["authorization_code_with_pkce"]
    scopes                           = ["openid", "email", "profile"]
    allow_pkce_without_client_secret = true
  }

  policies = [
    {
      id         = cloudflare_zero_trust_access_policy.owner.id
      precedence = 1
    },
  ]
}
