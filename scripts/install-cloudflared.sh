#!/bin/bash
# Installs a pinned cloudflared version from its GitHub release and checks the SHA-256 published in that
# release's notes. Stops on any mismatch. Used by the server's first boot (cloud-init) and by the GitHub runner.
# Usage: install-cloudflared.sh <version>     (GITHUB_TOKEN, if set, avoids the API rate limit)
set -euo pipefail
version="${1:?usage: install-cloudflared.sh <version>}"
file="cloudflared-linux-amd64.deb"
auth=()
if [ -n "${GITHUB_TOKEN:-}" ]; then auth=(-H "Authorization: Bearer ${GITHUB_TOKEN}"); fi

cd "$(mktemp -d)"
curl -fsSL --retry 5 -o "$file" "https://github.com/cloudflare/cloudflared/releases/download/${version}/${file}"
sha="$(curl -fsSL --retry 5 "${auth[@]}" "https://api.github.com/repos/cloudflare/cloudflared/releases/tags/${version}" \
  | grep -oE "${file}: [0-9a-f]{64}" | head -n1 | cut -d' ' -f2)"
if [ -z "$sha" ]; then
  echo "No SHA-256 for ${file} in release ${version}" >&2
  exit 1
fi
echo "${sha}  ${file}" | sha256sum -c -
dpkg -i "$file"
