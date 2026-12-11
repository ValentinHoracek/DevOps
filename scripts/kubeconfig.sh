#!/bin/bash
# Copies the platform's kubeconfig from the server (through the tunnel) to ~/.kube/platform.yaml.
# Run it after each "up": every up creates a new cluster with new certificates.
# Usage: bash scripts/kubeconfig.sh [ssh host]     (default ssh.valentinhoracek.com, as in ~/.ssh/config)
set -euo pipefail
host="${1:-ssh.valentinhoracek.com}"
domain="${host#ssh.}"
dest="${HOME}/.kube/platform.yaml"

tmp="$(mktemp)"
trap 'rm -f "$tmp"' EXIT

if ! ssh "$host" cat .kube/config > "$tmp"; then
  echo "Could not read .kube/config over SSH from ${host}. Is the platform up, and does 'ssh ${host}' work?" >&2
  exit 1
fi
if ! grep -q '^apiVersion:' "$tmp"; then
  echo "The kubeconfig from ${host} is empty or not valid. Did the Configure job of 'up' finish?" >&2
  exit 1
fi

# k3s names cluster, user and context "default"; "platform" is clearer next to other clusters
sed -i -E 's/^( *-? *(name|cluster|user|current-context): )default$/\1platform/' "$tmp"

install -d -m 700 "${HOME}/.kube"
install -m 600 "$tmp" "$dest"

cat <<EOF
Saved ${dest}

1. In a second terminal, keep the Kubernetes API tunnel open (the first time it opens the GitHub login):
   cloudflared access tcp --hostname k8s.${domain} --url 127.0.0.1:6443

2. Here:
   export KUBECONFIG=${dest}
   kubectl get nodes
EOF
