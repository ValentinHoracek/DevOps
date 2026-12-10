# Ansible

Configures the platform server after Terraform creates it. Phase 1 keeps only a minimal, clean base;
phase 2 adds hardening (own user, no root login), k3s and the step in the "up" chain.

## Structure

| Path | Content |
|---|---|
| `ansible.cfg` | Local Ansible configuration |
| `inventories/devops/` | Which machines to manage (phase 2: filled with the server from Terraform) |
| `playbooks/bootstrap.yml` | Bootstrap of the platform server: applies role `base` |
| `roles/base/` | Checks the OS (Ubuntu 22.04 or newer), updates packages, installs basic tools |

## Checks

Run on every push and pull request (`.github/workflows/ansible-checks.yml`), with versions from `versions.json`:
syntax check of `playbooks/bootstrap.yml`, ansible-lint, Checkov.

Locally (Python 3.13+):

```bash
cd Ansible
uvx --from "ansible-lint==<version>" --with "ansible-core==<version>" ansible-lint
```
