# Ansible

Configures the platform server after Terraform creates it. Runs in the `up` job **Configure**, through
Cloudflare Tunnel: the server has no open inbound port. Running it again changes nothing (idempotent).

## Structure

| Path | Content |
|---|---|
| `ansible.cfg` | Inventory, roles path, pipelining (fewer round trips through the tunnel) |
| `inventories/platform/` | The only host `ssh.valentinhoracek.com` (user `devops`); `group_vars`: timezone, domain |
| `playbooks/bootstrap.yml` | Applies roles `base` and `k3s` |
| `roles/base/` | OS check, base packages, timezone; SSH hardening; automatic security updates (the full upgrade runs at first boot, in cloud-init) |
| `roles/k3s/` | k3s (pinned version, secrets encryption), kubeconfig for `devops`, whoami test page |

## What it does

- **SSH** (`roles/base/templates/10-hardening.conf.j2`): no root login, no passwords, listens only on `127.0.0.1`
  (only the tunnel needs it). Ubuntu 24.04 starts sshd through `ssh.socket`, so the handlers also reload systemd
  and restart the socket. Open sessions survive the restart.
- **Updates:** `unattended-upgrades` installs security updates daily, without reboots (the server lives one day at most).
- **k3s:** the official install script from the same tag as the version, run only when the installed version
  differs. Kubeconfig in `/home/devops/.kube/config` (server `https://127.0.0.1:6443`).
- **whoami:** a manifest in `/var/lib/rancher/k3s/server/manifests/` (k3s applies it): namespace `whoami`,
  image pinned by tag and digest, non-root, read-only filesystem, resource limits, and a NetworkPolicy that
  lets in only Traefik.

Versions come from `versions.json` as extra vars: `k3s_version`, `whoami_version`, `whoami_digest`.

## Running it by hand

From WSL, with `ssh ssh.valentinhoracek.com` working (see the main README):

```bash
cd Ansible
ansible-playbook playbooks/bootstrap.yml \
  -e "k3s_version=$(jq -r .k3s.version ../versions.json)" \
  -e "whoami_version=$(jq -r .whoami.version ../versions.json)" \
  -e "whoami_digest=$(jq -r .whoami.digest ../versions.json)"
```

On `/mnt/c` Ansible ignores `ansible.cfg` (the folder looks world-writable): add `ANSIBLE_CONFIG=$PWD/ansible.cfg`.

## Checks

Run on every push and pull request (`.github/workflows/ansible-checks.yml`), with versions from `versions.json`:
syntax check of `playbooks/bootstrap.yml`, ansible-lint, Checkov.

Locally (Python 3.13+):

```bash
cd Ansible
uvx --from "ansible-lint==<version>" --with "ansible-core==<version>" ansible-lint
```
