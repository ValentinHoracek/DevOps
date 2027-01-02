# Ansible

Configures the platform server after Terraform creates it. Runs in the `up` job **Configure**, through
Cloudflare Tunnel: the server has no open inbound port. Running it again changes nothing (idempotent).

## Structure

| Path | Content |
|---|---|
| `ansible.cfg` | Inventory, roles path, pipelining (fewer round trips through the tunnel) |
| `inventories/platform/` | The only host `ssh.valentinhoracek.com` (user `devops`); `group_vars`: timezone, domain |
| `playbooks/bootstrap.yml` | Applies roles `base`, `k3s`, `platform_prereqs` and `argocd` |
| `roles/base/` | OS check, base packages, timezone; SSH hardening; automatic security updates (the full upgrade runs at first boot, in cloud-init) |
| `roles/k3s/` | k3s (pinned version, secrets encryption), kubeconfig for `devops` |
| `roles/platform_prereqs/` | What Argo CD may not make: namespaces, RBAC and Secrets for the apps (monitoring, logging, status page) |
| `roles/argocd/` | Argo CD (k3s `HelmChart`), AppProjects, the root app `platform` that deploys the GitOps repo, and the wait for every app |

## What it does

- **SSH** (`roles/base/templates/10-hardening.conf.j2`): no root login, no passwords, listens only on `127.0.0.1`
  (only the tunnel needs it). Ubuntu 24.04 starts sshd through `ssh.socket`, so the handlers also reload systemd
  and restart the socket. Open sessions survive the restart.
- **Updates:** `unattended-upgrades` installs security updates daily, without reboots (the server lives one day at most).
- **k3s:** the official install script from the same tag as the version, run only when the installed version
  differs. Kubeconfig in `/home/devops/.kube/config` (server `https://127.0.0.1:6443`); `/etc/profile.d/kubeconfig.sh`
  sets `KUBECONFIG` to it at login, because the kubectl of k3s otherwise reads only `/etc/rancher/k3s/k3s.yaml`
  (root only). So `kubectl` works right after `ssh`; in a non-login shell (`ssh host kubectl ...`) add
  `KUBECONFIG=~/.kube/config`.
- **Platform prerequisites** (`roles/platform_prereqs/defaults/main.yml`), before Argo CD so they exist when it syncs:
  - **Namespaces** `monitoring`, `logging`, `status-page` (`platform_prereqs_namespaces`). Argo CD cannot create or
    delete namespaces; a new app's namespace goes here in the same PR as its AppProject destination.
  - **RBAC** for the charts' ServiceAccounts, from one list (`platform_prereqs_components`); the charts run with
    `rbac.create: false`. Names: `<namespace>:<component>` for ClusterRoles/bindings, `<component>` for
    Roles/bindings and ServiceAccounts; labels `app.kubernetes.io/managed-by: ansible`, `part-of`, `component`.
    Cut down from the charts: the Prometheus Operator writes only in `monitoring` (plus the Service `prometheus-kubelet`
    in `kube-system`); kube-state-metrics reads no Secrets or ConfigMaps; Grafana reads ConfigMaps in `monitoring` only.
    List everything: `kubectl get clusterroles,roles,secrets -A -l app.kubernetes.io/managed-by=ansible`.
    **A chart update that needs a new rule** shows `forbidden` in that pod's log: add the rule to the list.
  - **Secrets** in `monitoring`: `grafana-auth` (Grafana's Cloudflare JWT check, read by Grafana as files: the
    Access app's audience, the issuer, owner email -> Admin, nobody else gets in), `alertmanager-config` (no
    receivers yet). Grafana has no built-in admin account, so no admin Secret. Values reach kubectl on stdin, never
    on a command line or in a file, and only when they changed; Grafana is restarted when `grafana-auth` changed.
- **Argo CD:** a `HelmChart` in `/var/lib/rancher/k3s/server/manifests/argocd.yaml` (k3s installs the chart by
  itself; file mode 0600, it contains the admin email). Chart, Argo CD and Redis images pinned by version and digest;
  Dex, notifications and ApplicationSets off; requests/limits for every pod (measured: Argo CD uses ~190 MiB).
  Login only through the Cloudflare OIDC app (PKCE, no client secret), no local `admin`; RBAC: the owner's email
  is `role:admin`, everyone else gets nothing.
- **GitOps hand-over:** after the CRDs and the Argo CD pods are ready, the AppProjects and then the root app
  `platform` are applied (`/etc/argocd-bootstrap/`). The root app reads `argocd/apps/` in the GitOps repo (`main`)
  and creates one app per file. The run waits up to 15 min until **every** app is `Synced`/`Healthy`, else it fails
  with a message that names the apps that are not.
- **Least privilege, two layers.** Both must allow a change, or Argo CD refuses it:
  1. **What Argo CD may touch at all** (Kubernetes RBAC): the kinds in `roles/argocd/defaults/main.yml`
     (`argocd_managed_resources`: created/changed/deleted; `argocd_observed_resources`: read only). The template
     builds the controller's and server's ClusterRoles and `resource.inclusions` (what the controller watches) from
     that one list, in place of the chart's default `*` on everything. Never in the list: Secrets, Namespaces and RBAC
     kinds; Ansible makes those, so Argo CD cannot read a Secret or give anything rights. CRDs: create, and change
     or delete only the Prometheus Operator's CRDs by name.
  2. **What each group of apps may do** (AppProjects, `argocd_projects`): `platform` (the root app: Application
     objects only), `apps` (namespace `status-page`), `monitoring` (namespace `monitoring`, chart repo
     prometheus-community, the only project allowed CRDs), `logging` (namespace `logging`, Grafana and Fluent chart
     repos). The built-in project `default` is emptied, so an app that names it deploys nothing. The projects live
     here, not in GitOps: whoever can write to GitOps cannot widen them.

  **When GitOps gets a new kind of object** (e.g. a CronJob), add it to `argocd_managed_resources` and to the
  project's `kinds` in the same PR; otherwise the sync fails ("forbidden" or "not permitted in project") and `up`
  stops at the Synced/Healthy check. All pods run as UID/GID 10999, with probes and limits.
- **Secrets and network:** the Redis password Secret (`argocd-redis`) is made by the role, once, on the server
  (`/dev/urandom`, never on a command line or in the log), in place of the chart's init Job. NetworkPolicies:
  default deny for incoming traffic in `argocd`; the server only from Traefik; the chart's own policies for
  controller, repo server and Redis (only Argo CD's pods reach Redis). Metrics of controller, server and repo
  server (ports 8082-8084, Services `argocd-*-metrics`) only from the Prometheus pods in namespace `monitoring`.
- **API tokens:** controller, server and ApplicationSet get their Kubernetes API token from our own projected
  volume (`argocd_api_token_seconds`, 1 h, renewed by the kubelet), not the automatic one: that one asks for 3607 s,
  which Kubernetes stretches to 1 year for old clients. Other Argo CD pods get no token.
- **Checkov on the rendered chart:** 4 findings left, all `CKV_K8S_35` (the chart gives the Redis password to the
  pods as an environment variable; no chart setting removes it). Accepted until Argo CD manages its own
  installation and can patch the chart's output; Redis is reachable only from Argo CD's pods.
- **Fallback login (off):** set `argocd_oidc_client_secret` (the Access app's client secret) to add the Secret
  `argocd-oidc` and `clientSecret` to the OIDC config, if PKCE without a secret ever fails.

Extra vars: `k3s_version`, `argocd_chart_version`, `argocd_version`, `argocd_digest`, `argocd_redis_version`,
`argocd_redis_digest` (from `versions.json`), `argocd_oidc_client_id`, `argocd_oidc_issuer` (Terraform outputs),
`argocd_admin_email` (secret `ACCESS_ALLOWED_EMAIL`), `grafana_access_aud` (Terraform output), `access_team_name`
(variable `ACCESS_TEAM_NAME`).

## Running it by hand

From WSL, with `ssh ssh.valentinhoracek.com` working (see the main README):

```bash
cd Ansible
ansible-playbook playbooks/bootstrap.yml -e @/path/to/vars.yml     # a file with the extra vars above, mode 0600
```

Keep the file outside the repo: it holds your email.

On `/mnt/c` Ansible ignores `ansible.cfg` (the folder looks world-writable): add `ANSIBLE_CONFIG=$PWD/ansible.cfg`.

## Checks

Run on every push and pull request (`.github/workflows/ansible-checks.yml`), with versions from `versions.json`:
syntax check of `playbooks/bootstrap.yml`, ansible-lint, Checkov.

Locally (Python 3.13+):

```bash
cd Ansible
uvx --from "ansible-lint==<version>" --with "ansible-core==<version>" ansible-lint
```
