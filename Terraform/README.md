# Terraform

Creates the platform: a Linode server with a Cloud Firewall (no inbound ports; outbound allow-list), and the
Cloudflare Tunnel, DNS records and Access logins that are the only way in (SSH, Kubernetes API, Argo CD, status page, Grafana),
plus the Cloudflare OIDC app Argo CD logs in with.
Normally it runs from GitHub Actions ("up" / "down"); running it locally is optional.

## Files

| File | Content |
|---|---|
| `main.tf` | Terraform settings, Azure state backend, providers (Linode, Cloudflare, random), the server and its first-boot data |
| `cloud-init.yaml.tftpl` | First boot: host name, package upgrade, user `devops`, cloudflared (pinned, checksum checked via `scripts/install-cloudflared.sh`), the tunnel |
| `cloudflare.tf` | Tunnel (its secret made by Terraform, token built locally) and its routing (`ssh`, `k8s`, `argocd`, `status`, `grafana`, all to `127.0.0.1`), DNS records, service token for the runner, Access policies and applications, the OIDC app `<label>-argocd-sso` (Cloudflare logs you in to Argo CD; PKCE, no client secret) |
| `firewall.tf` | Cloud Firewall: inbound DROP (no rules); outbound DROP except TCP 80/443, DNS 53, NTP 123, tunnel 7844 TCP/UDP |
| `variables.tf` | Inputs (tokens, Cloudflare IDs, Access team name, allowed email, SSH key, server type, region, image, label, `keep_until`) |
| `outputs.tf` | `server_id`, `server_label`, `firewall_id`, `ssh_hostname`, `k8s_hostname`, `argocd_hostname`, `status_hostname`, `grafana_hostname`; sensitive: `access_client_id` / `access_client_secret`, `argocd_oidc_client_id` / `argocd_oidc_issuer`, `grafana_access_aud` |
| `.terraform.lock.hcl` | Exact provider version and checksums (updated by Renovate) |

## State

The state is stored in Azure Storage: account `stdevopstfstate8836a5`, container `tfstate`, blob `platform.tfstate`
(set up by hand, see [`bootstrap/README.md`](../bootstrap/README.md)). Access keys are disabled, so sign-in is
Entra ID only: GitHub Actions uses OIDC, locally you use `az login`.

## Variables

| Variable | Default | Set by |
|---|---|---|
| `linode_token` | – | secret `LINODE_TOKEN` of the GitHub environment |
| `ssh_public_key` | – | variable `SSH_PUBLIC_KEY` of the GitHub environment |
| `cloudflare_api_token` | – | secret `CLOUDFLARE_API_TOKEN` |
| `cloudflare_account_id`, `cloudflare_zone_id` | – | variables `CLOUDFLARE_ACCOUNT_ID`, `CLOUDFLARE_ZONE_ID` |
| `access_github_idp_id` | – | variable `ACCESS_GITHUB_IDP_ID` |
| `access_team_name` | – | variable `ACCESS_TEAM_NAME` (the `<name>` in `<name>.cloudflareaccess.com`) |
| `access_allowed_email` | – | secret `ACCESS_ALLOWED_EMAIL` |
| `domain` | `valentinhoracek.com` | – |
| `server_type` | `g6-standard-2` (4 GB, 2 vCPU) | – |
| `region` | `eu-central` | – |
| `image` | `linode/ubuntu24.04` | – |
| `label` | `devops-server` | – |
| `keep_until` | `""` | "up" workflow, when "skip tonight's destroy" is ticked (adds tag `keep-until-<date>`) |

## Running locally (optional)

You need the `Storage Blob Data Contributor` role on the state account (the owner has it), a Linode token and a
Cloudflare token, plus the Cloudflare IDs and email as `TF_VAR_*` (names in the table above).

```bash
az login
az account set --subscription devops
cd Terraform
export TF_VAR_linode_token='<token>'                     # never commit it
export TF_VAR_ssh_public_key="$(cat ~/.ssh/devops_platform_ed25519.pub)"
terraform init
terraform plan
```

Prefer the GitHub workflows for apply and destroy, so every change is logged in a run.

## Checks

Run on every push and pull request (`terraform-checks.yml`): `terraform fmt -check`, `terraform validate`, TFLint, Checkov.
Locally:

```bash
terraform fmt          # fix formatting
terraform init -backend=false && terraform validate
```

No Checkov check is skipped. Outbound traffic is an allow-list instead of "allow all", so `CKV_LIN_6` passes.
When something on the server needs a new outbound port, add a rule in `firewall.tf`.
Inbound ports are never opened: new services get a host name in the tunnel instead (`cloudflare.tf`).
