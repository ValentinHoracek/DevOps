# Terraform

Creates the platform server on Linode: one instance plus a Cloud Firewall (inbound: only SSH; outbound: allow-list).
Normally it runs from GitHub Actions ("up" / "down"); running it locally is optional.

## Files

| File | Content |
|---|---|
| `main.tf` | Terraform settings, Azure state backend, Linode provider, the server |
| `firewall.tf` | Cloud Firewall: inbound DROP except TCP 22; outbound DROP except TCP 80/443, DNS 53, NTP 123 |
| `variables.tf` | Inputs (token, SSH key, server type, region, image, label, `keep_until`) |
| `outputs.tf` | `server_ip`, `server_id`, `server_label`, `firewall_id` |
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
| `server_type` | `g6-nanode-1` | – |
| `region` | `eu-central` | – |
| `image` | `linode/ubuntu24.04` | – |
| `label` | `devops-server` | – |
| `keep_until` | `""` | "up" workflow, when "skip tonight's destroy" is ticked (adds tag `keep-until-<date>`) |

## Running locally (optional)

You need the `Storage Blob Data Contributor` role on the state account (the owner has it) and a Linode token.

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
When something on the server needs a new outbound port, add a rule in `firewall.tf` (phase 2: Cloudflare Tunnel, port 7844).
