# DevOps

An on-demand platform on Linode: start it when I need CI/CD, deployment and monitoring for my applications,
destroy it when I'm done, so it costs nothing while unused. It is also my learning and showcase project
(Terraform, GitHub Actions, Ansible, and later Kubernetes with k3s, Helm, Jenkins, Argo CD and monitoring).

**Now:** one hardened Ubuntu 24.04 server running k3s (Kubernetes) and **Argo CD**, with **no open inbound port**.
Every way in (SSH, Kubernetes API, web) goes through Cloudflare Tunnel with my GitHub login in front. Created and
destroyed by GitHub Actions, configured by Ansible, Terraform state in Azure, nightly auto-destroy. What runs in the
cluster comes from git: Argo CD deploys my [GitOps repository](https://github.com/ValentinHoracek/GitOps) (GitOps).
**Next:** monitoring (Prometheus, Grafana, Loki), deployed the same way.

## Tools

[![Terraform](https://img.shields.io/badge/dynamic/json?url=https%3A%2F%2Fraw.githubusercontent.com%2FValentinHoracek%2FDevOps%2Fmain%2Fversions.json&query=%24.terraform.version&label=Terraform&color=623CE4&logo=terraform)](https://www.terraform.io/)
[![TFLint](https://img.shields.io/badge/dynamic/json?url=https%3A%2F%2Fraw.githubusercontent.com%2FValentinHoracek%2FDevOps%2Fmain%2Fversions.json&query=%24.tflint.version&label=TFLint&color=4F5D95&logo=terraform&logoColor=white)](https://github.com/terraform-linters/tflint)
[![Checkov](https://img.shields.io/badge/dynamic/json?url=https%3A%2F%2Fraw.githubusercontent.com%2FValentinHoracek%2FDevOps%2Fmain%2Fversions.json&query=%24.checkov.version&label=Checkov&color=0C0C0C)](https://www.checkov.io/)
[![actionlint](https://img.shields.io/badge/dynamic/json?url=https%3A%2F%2Fraw.githubusercontent.com%2FValentinHoracek%2FDevOps%2Fmain%2Fversions.json&query=%24.actionlint.version&label=actionlint&color=2088FF&logo=githubactions&logoColor=white)](https://github.com/rhysd/actionlint)
[![ansible-core](https://img.shields.io/badge/dynamic/json?url=https%3A%2F%2Fraw.githubusercontent.com%2FValentinHoracek%2FDevOps%2Fmain%2Fversions.json&query=%24.ansible_core.version&label=ansible-core&color=EE0000&logo=ansible)](https://www.ansible.com/)
[![ansible-lint](https://img.shields.io/badge/dynamic/json?url=https%3A%2F%2Fraw.githubusercontent.com%2FValentinHoracek%2FDevOps%2Fmain%2Fversions.json&query=%24.ansible_lint.version&label=ansible-lint&color=EE0000&logo=ansible)](https://github.com/ansible/ansible-lint)
[![cloudflared](https://img.shields.io/badge/dynamic/json?url=https%3A%2F%2Fraw.githubusercontent.com%2FValentinHoracek%2FDevOps%2Fmain%2Fversions.json&query=%24.cloudflared.version&label=cloudflared&color=F38020&logo=cloudflare&logoColor=white)](https://github.com/cloudflare/cloudflared)
[![k3s](https://img.shields.io/badge/dynamic/json?url=https%3A%2F%2Fraw.githubusercontent.com%2FValentinHoracek%2FDevOps%2Fmain%2Fversions.json&query=%24.k3s.version&label=k3s&color=FFC61C&logo=k3s&logoColor=black)](https://k3s.io/)
[![Argo CD](https://img.shields.io/badge/dynamic/json?url=https%3A%2F%2Fraw.githubusercontent.com%2FValentinHoracek%2FDevOps%2Fmain%2Fversions.json&query=%24.argocd.version&label=Argo%20CD&color=EF7B4D&logo=argo&logoColor=white)](https://argo-cd.readthedocs.io/)

The badges read [`versions.json`](versions.json), the single source of tool versions: the workflows use the same
file, so a badge always shows the version the pipeline really runs. Renovate keeps everything up to date by pull
request: `versions.json`, the Terraform providers ([`Terraform/.terraform.lock.hcl`](Terraform/.terraform.lock.hcl))
and the GitHub Actions (pinned to commit SHAs). Its pull requests get the read-only Terraform plan like any other.

## How to run the platform

All from **Actions** in GitHub, on branch `main`.

| I want to | Run | Notes |
|---|---|---|
| Start the platform | **up** | Creates the server, firewall, Cloudflare Tunnel and login; then Ansible hardens the server and installs k3s and Argo CD, which deploys the GitOps repo (about 8–12 min) |
| Start it and keep it overnight | **up (keep tonight)** | Skips only tonight's nightly destroy; the next night destroys it as usual |
| Stop the platform now | **down** | Destroys at once, also when the server is marked to keep tonight |

No workflow takes inputs when started by hand (Checkov `CKV_GHA_7`): the choice is which workflow to run. The nightly
logic is tested on every push by `scripts/nightly-gate.sh --self-test` (fake times and Linode answers); run it locally
the same way.

## Connect to the server

The server has no open inbound port. SSH goes through Cloudflare Tunnel; Cloudflare Access asks for the GitHub login
first and lets in only my email. Everything Cloudflare (tunnel, host names, login) exists only while the platform runs.

| Host name | What | Who |
|---|---|---|
| `ssh.valentinhoracek.com` | SSH as `devops` | me (GitHub login) and the GitHub runner (service token) |
| `k8s.valentinhoracek.com` | Kubernetes API | me |
| `argocd.valentinhoracek.com` | Argo CD web interface (one GitHub login, see GitOps below) | me |
| `status.valentinhoracek.com` | "platform is up" page, deployed by Argo CD from the GitOps repo | me |
| `grafana.valentinhoracek.com` | Grafana: metrics and logs of the cluster (Grafana reads the Cloudflare login, no second login) | me |

One-time setup in WSL:

```bash
# cloudflared, same pinned version and checksum check as the server
sudo bash scripts/install-cloudflared.sh "$(jq -r .cloudflared.version versions.json)"

# ~/.ssh/config
Host ssh.valentinhoracek.com
  User devops
  IdentityFile ~/.ssh/devops_platform_ed25519
  ProxyCommand cloudflared access ssh --hostname %h
```

Then `ssh ssh.valentinhoracek.com`. The first time (and after 24 h) cloudflared prints a login link: open it,
log in with GitHub, and the connection continues. Each `up` creates a new server, so SSH may warn that the host key
changed: remove the old one with `ssh-keygen -R ssh.valentinhoracek.com`.

### kubectl from WSL

One-time: install kubectl (`sudo snap install kubectl --classic`, or the binary from kubernetes.io).

After each `up` (every up is a new cluster with new certificates):

```bash
bash scripts/kubeconfig.sh          # copies the kubeconfig over SSH to ~/.kube/platform.yaml
```

Then, per session:

```bash
# terminal 1: keep it open (opens the GitHub login the first time)
cloudflared access tcp --hostname k8s.valentinhoracek.com --url 127.0.0.1:6443

# terminal 2
export KUBECONFIG=~/.kube/platform.yaml
kubectl get nodes
```

The kubeconfig points at `https://127.0.0.1:6443`: the tunnel in terminal 1 carries it to the server.

### Emergency

**Argo CD or its login broken:** the cluster is still reachable with kubectl (above). See the apps with
`kubectl -n argocd get applications`, or use the Argo CD CLI without its server: `argocd --core app list`
(it talks to the Kubernetes API with your kubeconfig). If the Cloudflare OIDC login (PKCE) itself fails, a client
secret can be switched on, see [`Ansible/README.md`](Ansible/README.md) ("Fallback login").

**Tunnel or login broken:** Linode Cloud Manager → the server → power off → **Reset Root Password** →
boot → **Launch LISH Console** → log in as root. The server has no password until you set one this way.

## GitOps: what runs in the cluster

Two repositories: this one builds the platform (server, k3s, Argo CD, Cloudflare); the
[GitOps repository](https://github.com/ValentinHoracek/GitOps) says what runs on it. Argo CD keeps the cluster equal
to its `main` branch: a change merged there is live within about 3 minutes, and a change made by hand in the
cluster is put back ("self-heal").

- **App of apps:** `up` creates one Argo CD app, `platform`, which reads `argocd/apps/` in the GitOps repo and
  creates one app per file there. Adding an app that fits an existing project = adding a file in GitOps.
- **Login:** `https://argocd.valentinhoracek.com`. Cloudflare Access asks for the GitHub login, then Cloudflare also
  logs me in to Argo CD (OIDC), so it is one login. Only my email is admin; there is no local `admin` account.
- **What Argo CD may deploy** (least privilege, set in this repository, not in GitOps):
  - only the kinds listed in `Ansible/roles/argocd/defaults/main.yml`, never Secrets, namespaces or RBAC;
  - per group of apps, an AppProject: `apps` (status page), `monitoring`, `logging`, each only into its own
    namespace and from its own chart repositories.

  Namespaces, RBAC and Secrets the apps need come from Ansible (`Ansible/roles/platform_prereqs`). A new kind of
  object or a new namespace is added here in the same change; otherwise the sync fails. Details in
  [`Ansible/README.md`](Ansible/README.md).
- **`up` checks it works:** it waits until every Argo CD app is `Synced` and `Healthy` and names the ones that are not.
- **Monitoring** (GitOps, namespaces `monitoring` and `logging`): Prometheus, Alertmanager, Grafana, Loki and Fluent
  Bit; data lives only as long as the server. Grafana at `https://grafana.valentinhoracek.com`: Cloudflare Access
  asks for the GitHub login and hands Grafana a signed token; Grafana checks it and makes only my email admin.

## What runs at night

- **Nightly destroy:** `down` runs every hour from 00:00 to 04:00 UTC. It destroys the server only inside
  **02:00–05:59 Prague time** (the hours shift between winter and summer time; the window does not),
  and only if the server has no skip mark for tonight. Several runs per night, so one dropped run
  cannot leave a server running; the extra runs do nothing once the server is gone.
- **Skip mark:** a tag `keep-until-<date>` on the server. "Tonight" means the current night before
  06:00 Prague and the coming night from 06:00.
- **Starting at night:** if you start the platform between 02:00 and 05:59 Prague with plain
  **up** (not *up (keep tonight)*), the next hourly run destroys it.
- **Watchdog:** daily at 11:00 UTC. The run fails (and GitHub emails you) if a server created before
  05:00 Prague today is still running without a skip mark.
- **Limits of GitHub schedules:** scheduled runs can start late or be dropped when GitHub is busy, and in a
  public repository they are disabled after 60 days without activity. **Linode Cloud Manager is the final check.**

## Cost

| Item | Cost |
|---|---|
| Linode 4 GB (`g6-standard-2`, 2 vCPU) | about $0.036 per hour while it exists ($24 per month cap) |
| Azure Storage for Terraform state | a few cents per month (budget alert at €5) |
| Cloudflare Tunnel, Access (Zero Trust Free), DNS | free |
| GitHub Actions | free (public repository) |

A forgotten server costs at most $24 per month, and the nightly destroy and watchdog are there so that does not happen.

## Where to see what exists

- **Run summary** of `up` / `down`: what was created or destroyed.
- **Linode Cloud Manager:** the server (`devops-server`) and its firewall (`devops-server-fw`).
- **Cloudflare:** Zero Trust → Networks → Tunnels (`devops-server`), Access → Applications (`devops-server-ssh`,
  `devops-server-k8s`, `devops-server-argocd`, `devops-server-status`, and the OIDC app `devops-server-argocd-sso`),
  service token `devops-server-runner`; DNS records `ssh`, `k8s`, `argocd`, `status`.
- **The cluster:** `kubectl get all -A` (see kubectl from WSL), or on the server `kubectl get all -A`.
- **The apps:** the Argo CD web interface, or `kubectl -n argocd get applications`.
- **Azure:** Terraform state in storage account `stdevopstfstate8836a5`, container `tfstate`, blob `platform.tfstate`
  (versioned, 14-day soft delete).

## Checks

On every push and pull request: Terraform checks (fmt, validate, TFLint, Checkov), Ansible checks
(syntax, ansible-lint, Checkov) and workflow lint (actionlint, Checkov for the workflows,
`scripts/check-image-pins.sh`: every container image pinned by digest, and the nightly gate self-test). On pull requests, a read-only Terraform plan is posted as a PR comment.
The Argo CD chart's own manifests are not part of these checks; what Checkov finds in them and why is in
[`Ansible/README.md`](Ansible/README.md).

## More

- [`bootstrap/README.md`](bootstrap/README.md): one-time Azure and GitHub setup (state storage, OIDC identities, credentials and their renewal)
- [`Terraform/README.md`](Terraform/README.md): Terraform files, variables, running locally
- [`Ansible/README.md`](Ansible/README.md): Ansible structure and checks
