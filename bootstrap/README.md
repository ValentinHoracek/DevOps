# Bootstrap – manual steps

Everything in this repository is created by Terraform from GitHub Actions, with one exception: the steps on this page.
They are the **only allowed manual changes**, because they must exist before Terraform can run, or must outlive `down`
(an account to deploy into, a place for Terraform to store its state, a way for GitHub to sign in, and header
rules that also serve the portfolio).

Each step records **what** was done, **why**, **how** (exact commands), and **how it was verified**.
Identifiers (subscription ID, tenant ID, client IDs, object IDs) are left out on purpose, because this repository is public.
Section 9 shows how to look them up.

| # | Step | Date | Status |
|---|---|---|---|
| 1 | Azure subscription `devops` + budget | 2026-12-10 | ✅ |
| 2 | Terraform state storage | 2026-12-10 | ✅ |
| 3 | Protection: versioning + soft delete | 2026-12-10 | ✅ |
| 4 | GitHub → Azure sign-in (OIDC), two identities | 2026-12-10 | ✅ |
| 5 | Credentials (Linode, SSH, GitHub environments) | 2026-12-10 | ✅ |
| 6 | Create the empty state file | 2026-12-10 | ✅ |
| 7 | Cloudflare: GitHub login and pipeline tokens | 2026-12-10 | ✅ |
| 8 | Cloudflare: response header rules | 2026-12-31 | ✅ |

---

## 1. Azure subscription and budget

- **What:** a dedicated subscription `devops` (Microsoft Azure Plan, pay-as-you-go), in the same directory and on the
  same billing profile as the owner's other subscription. Budget `budget-devops-monthly`: **€5/month**, e-mail alerts at
  50 / 80 / 100 % of actual cost and 100 % of forecasted cost.
- **Why dedicated:** the cost of this project shows separately, and access can be scoped to it.
- **Why the budget:** it is a **detective** control (it alerts, it does not stop spending). Cost data lags by several hours.
- **Note:** the Azure account was upgraded from the free trial to pay-as-you-go first; a free account allows only one subscription.

```bash
az login                                   # with MFA
az account set --subscription devops
az provider register --namespace Microsoft.Storage
az provider show -n Microsoft.Storage --query registrationState -o tsv   # Registered
```

## 2. Terraform state storage

- **What:** resource group `rg-devops-tfstate` and storage account `stdevopstfstate8836a5` with container `tfstate`,
  in Sweden Central. Terraform keeps its state in blob `platform.tfstate`.
- **Why manual:** Terraform cannot create the storage that holds its own state.
- **Why Azure (not HCP Terraform):** GitHub signs in with OIDC, so no long-lived token is stored anywhere; locking is built in;
  versioning and soft delete give a backup. HCP Terraform, used before, reported unauthorized access on 2026-12-09.
- **Security settings:** shared key (access key) authorization **disabled**, so only Entra ID identities with a data role
  can read or write; public blob access disabled; minimum TLS 1.2.

```bash
LOCATION=swedencentral
RG=rg-devops-tfstate
SA=stdevopstfstate$(openssl rand -hex 3)   # result used: stdevopstfstate8836a5

az group create -n $RG -l $LOCATION
az storage account create -n $SA -g $RG -l $LOCATION \
  --sku Standard_LRS --kind StorageV2 --min-tls-version TLS1_2 \
  --allow-blob-public-access false --allow-shared-key-access false

# Owner needs a data role too (subscription Owner does not include data access).
# It also allows running Terraform locally.
ME=$(az ad signed-in-user show --query id -o tsv)
SA_ID=$(az storage account show -n $SA -g $RG --query id -o tsv)
az role assignment create --assignee-object-id $ME --assignee-principal-type User \
  --role "Storage Blob Data Contributor" --scope $SA_ID

# after 1-2 minutes (role propagation):
az storage container create --name tfstate --account-name $SA --auth-mode login
```

**Verified:** storage account `ProvisioningState: Succeeded`, `AllowSharedKeyAccess: False`, `AllowBlobPublicAccess: False`;
container `"created": true`.

## 3. Protection: versioning and soft delete

- **What:** blob versioning on; soft delete for blobs and containers, 14 days.
- **Why:** every change of the state file keeps the previous version, and a deleted file or container can be restored.
  This is the backup of the state; no second backend is needed.

```bash
az storage account blob-service-properties update -g $RG -n $SA \
  --enable-versioning true \
  --enable-delete-retention true --delete-retention-days 14 \
  --enable-container-delete-retention true --container-delete-retention-days 14

az storage account blob-service-properties show -g $RG -n $SA \
  --query "{versioning:isVersioningEnabled, blobDelete:deleteRetentionPolicy.days, containerDelete:containerDeleteRetentionPolicy.days}" -o table
az storage account show -n $SA --query allowSharedKeyAccess
```

**Verified:** `True  14  14`; `false`.

## 4. GitHub → Azure sign-in (OIDC)

- **What:** two app registrations, each trusting exactly one GitHub environment through a **federated credential**
  (no client secret exists):

| App registration | Trusts (subject) | Role on container `tfstate` | Used by |
|---|---|---|---|
| `gh-devops-terraform` | `repo:ValentinHoracek/DevOps:environment:platform` | Storage Blob Data **Contributor** | apply, destroy, nightly destroy (`main` only) |
| `gh-devops-terraform-plan` | `repo:ValentinHoracek/DevOps:environment:platform-plan` | Storage Blob Data **Reader** | plan on pull requests |

- **Why two:** pull requests run code that is not reviewed yet. The plan identity can read the state but never change it
  (plans run with `-lock=false`). Least privilege, same as the read-only Linode token for plans.
- **Why scoped to the container:** neither identity can touch anything else in Azure.

```bash
APP_ID=$(az ad app create --display-name gh-devops-terraform --query appId -o tsv)
az ad sp create --id $APP_ID
az ad app federated-credential create --id $APP_ID --parameters '{
  "name": "github-platform",
  "issuer": "https://token.actions.githubusercontent.com",
  "subject": "repo:ValentinHoracek/DevOps:environment:platform",
  "audiences": ["api://AzureADTokenExchange"]
}'
az role assignment create --assignee $APP_ID --role "Storage Blob Data Contributor" \
  --scope "$SA_ID/blobServices/default/containers/tfstate"

PLAN_APP_ID=$(az ad app create --display-name gh-devops-terraform-plan --query appId -o tsv)
az ad sp create --id $PLAN_APP_ID
az ad app federated-credential create --id $PLAN_APP_ID --parameters '{
  "name": "github-platform-plan",
  "issuer": "https://token.actions.githubusercontent.com",
  "subject": "repo:ValentinHoracek/DevOps:environment:platform-plan",
  "audiences": ["api://AzureADTokenExchange"]
}'
az role assignment create --assignee $PLAN_APP_ID --role "Storage Blob Data Reader" \
  --scope "$SA_ID/blobServices/default/containers/tfstate"
```

**Verified:**
- `gh-devops-terraform`: one federated credential (`github-platform`), one role (Storage Blob Data Contributor, scope `/containers/tfstate`).
- `gh-devops-terraform-plan`: one federated credential (`github-platform-plan`), one role (Storage Blob Data Reader).

## 5. Credentials

- **What:** all credentials were created new on 2026-12-10; the old ones (Linode token, Cloudflare DNS token, SSH keys,
  HCP Terraform token) were revoked or deleted. The repository has **no repository secrets**: everything lives in two
  GitHub **environments**.
- **Renamed** from `lab` / `lab-plan` to `platform` / `platform-plan` on 2026-12-10 (new environments, Linode tokens and
  federated credentials; the SSH key is the same, only its file name and comment changed).
- **Why environments:** `platform` is limited to the `main` branch, so only reviewed and merged code gets write access.
  `platform-plan` has no branch rule (plans run on pull requests) and gets read-only credentials only.

| Environment | Deployment branches | Required reviewers |
|---|---|---|
| `platform` | `main` only | none ("up" from `main` needs no click; review happens in the PR) |
| `platform-plan` | no restriction | none |

| Name | Kind | Environment | Purpose / scope | Created | Expires | Renew |
|---|---|---|---|---|---|---|
| `AZURE_CLIENT_ID` | variable | `platform` | app `gh-devops-terraform` (state read/write) | 2026-12-10 | – | – |
| `AZURE_CLIENT_ID` | variable | `platform-plan` | app `gh-devops-terraform-plan` (state read only) | 2026-12-10 | – | – |
| `AZURE_TENANT_ID`, `AZURE_SUBSCRIPTION_ID` | variable | both | sign-in target (subscription `devops`) | 2026-12-10 | – | – |
| `SSH_PUBLIC_KEY` | variable | both | public part of the platform SSH key, put on the server | 2026-12-10 | – | with the key |
| `SSH_PRIVATE_KEY` | secret | `platform` | platform SSH key `devops_platform_ed25519` (ed25519, no passphrase: used by workflows), for Ansible from phase 2 | 2026-12-10 | – | new key: `ssh-keygen`, update both entries |
| `LINODE_TOKEN` | secret | `platform` | Linode token `devops-platform`: Linodes read/write, Firewalls read/write, Events read only | 2026-12-10 | **2027-06-10** | Linode → API Tokens → create new, replace secret, revoke old |
| `LINODE_TOKEN` | secret | `platform-plan` | Linode token `devops-platform-plan`: Linodes read only, Firewalls read only | 2026-12-10 | **2027-06-10** | same |
| `CLOUDFLARE_API_TOKEN` | secret | `platform` | Cloudflare token `devops-platform` (section 7) | 2026-12-10 | **2027-06-10** | Cloudflare → My Profile → API Tokens → Roll, replace secret |
| `CLOUDFLARE_API_TOKEN` | secret | `platform-plan` | Cloudflare token `devops-platform-plan` (section 7, read only) | 2026-12-10 | **2027-06-10** | same |
| `ACCESS_ALLOWED_EMAIL` | secret | both | the only email Cloudflare Access lets in (a secret so logs mask it) | 2026-12-10 | – | – |
| `CLOUDFLARE_ACCOUNT_ID`, `CLOUDFLARE_ZONE_ID`, `ACCESS_GITHUB_IDP_ID` | variable | both | Cloudflare account, zone `valentinhoracek.com`, GitHub login method (section 7) | 2026-12-10 | – | – |
| `ACCESS_TEAM_NAME` | variable | both | Zero Trust team name (`<name>.cloudflareaccess.com`), for the Argo CD login (OIDC issuer) and Grafana (JWT issuer) | 2027-01-01 | – | – |

The Azure sign-in uses OIDC (section 4): there is no Azure secret to store or renew.

The private SSH key also exists only on the owner's PC (`~/.ssh/devops_platform_ed25519`). If it is lost, create a new key;
nothing else depends on it.

**Verified:** Settings → Secrets and variables → Actions shows "This repository has no secrets"; environment secrets:
`SSH_PRIVATE_KEY` (`platform`), `LINODE_TOKEN` (`platform`), `LINODE_TOKEN` (`platform-plan`); 4 variables in each environment
(before the Cloudflare items of section 7).

## 6. Create the empty state file

The read-only plan identity (`gh-devops-terraform-plan`) cannot create the state file. Without it, the PR plan fails
on `terraform init` with `403 AuthorizationPermissionMismatch` ... `404 The specified blob does not exist`.
Create it once, as the owner (Storage Blob Data Contributor, section 2):

```bash
cd Terraform
az login
az account set --subscription devops
terraform init
```

Check: `az storage blob list --account-name stdevopstfstate8836a5 --container-name tfstate --auth-mode login --query "[].name" -o tsv`
shows `platform.tfstate`. `down` keeps the file (with no resources in it), so this is needed only once.

## 7. Cloudflare: GitHub login and pipeline tokens

Permanent, set up once. Everything else in Cloudflare (tunnel, DNS records, Access applications, service token)
is created by `up` and removed by `down`.

1. **Zero Trust:** Zero Trust Free plan ($0, up to 50 users; Cloudflare asks for a payment method even for Free).
   Team domain `valentinhoracek.cloudflareaccess.com`.
2. **GitHub OAuth app** `Cloudflare Access` (owner's GitHub → Settings → Developer settings → OAuth Apps):
   homepage `https://valentinhoracek.cloudflareaccess.com`, redirect URI
   `https://valentinhoracek.cloudflareaccess.com/cdn-cgi/access/callback`; wildcard, device flow and token expiry off.
   GitHub grants read-only access to email and organizations.
3. **Login method:** Zero Trust → Integrations → Identity providers → GitHub (client ID and secret from step 2),
   finish setup, **Test** shows the owner's email. Its ID (end of the edit page address) is `ACCESS_GITHUB_IDP_ID`.
   Access applications allow only this login and redirect straight to it (no email PIN).
4. **API tokens** (My Profile → API Tokens → Custom token), valid 2026-12-10 to 2027-06-10, no IP filter:

   | Token | Account policy | Zone policy (`valentinhoracek.com` only) | Secret in |
   |---|---|---|---|
   | `devops-platform` | Cloudflare Tunnel: Edit; Access: Apps and Policies: Edit; Access: Service Tokens: Edit; Access: Organizations, Identity Providers, and Groups: Read | DNS: Edit | `platform` |
   | `devops-platform-plan` | the same four, all Read | DNS: Read | `platform-plan` |

5. **GitHub:** variables and secrets as in section 5.

**Verified:** Test of the GitHub login shows the owner's email; `platform` 4 secrets + 7 variables,
`platform-plan` 3 secrets + 7 variables. From 2027-01-01 (phase 3): 8 variables in each, with `ACCESS_TEAM_NAME`.

## 8. Cloudflare: response header rules

Permanent, set up by hand: the rules belong to the whole zone, portfolio included, and `down` must never remove them.
Rules → Transform Rules → Response Header Transform Rules (2 of 10 used):

| Rule | Filter (expression) | Headers |
|---|---|---|
| `Security headers` (portfolio) | `(http.host in {"valentinhoracek.com" "www.valentinhoracek.com"})` | strict CSP for the static portfolio, X-Frame-Options, COOP, Referrer-Policy, Permissions-Policy; removes Access-Control-Allow-Origin |
| `Platform app headers` | `(http.host in {"argocd.valentinhoracek.com" "status.valentinhoracek.com" "grafana.valentinhoracek.com"})` | `Referrer-Policy: strict-origin-when-cross-origin`, `Permissions-Policy: camera=(), microphone=(), geolocation=()` |

- **Why two rules:** the portfolio's CSP (`default-src 'none'`, no scripts) would break Argo CD's web interface and the
  status page's inline style. The platform rule has **no CSP**.
- HSTS and `X-Content-Type-Options: nosniff` come for every host from SSL/TLS → Edge Certificates → HSTS.
- **When the status page is removed** (it is a test app): take `status.` out of the `Platform app headers` filter.
  If a CSP is ever added for platform hosts, the status page needs a stylesheet file or `style-src 'unsafe-inline'`.
- **New platform web host:** add it to the `Platform app headers` filter (`grafana.` added 2027-01-01, phase 4).

**Verified (2026-12-31):** the portfolio's headers (apex 200, www 301) are identical before and after; the platform
rule is checked when the platform is up.

## 9. Looking up the identifiers

They are not secret (nobody can sign in with them), but they stay out of this public repository.

```bash
az account set --subscription devops
az ad app list --display-name gh-devops-terraform      --query "[0].appId" -o tsv   # AZURE_CLIENT_ID for environment platform
az ad app list --display-name gh-devops-terraform-plan --query "[0].appId" -o tsv   # AZURE_CLIENT_ID for environment platform-plan
az account show --query tenantId -o tsv                                              # AZURE_TENANT_ID
az account show --query id -o tsv                                                    # AZURE_SUBSCRIPTION_ID
```

Portal: Microsoft Entra ID → App registrations (client and tenant ID); Subscriptions → `devops` (subscription ID).
