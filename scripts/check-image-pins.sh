#!/bin/bash
# Fails when a container image in the workflows, scripts or Ansible templates is pinned by tag only, not by digest.
# Checks lines with "docker run" (the image must be on the same line), "uses: docker://" and "image:".
# A line passes when it contains "@sha256:", "@${" (workflow env variable) or "@{{" (Ansible variable);
# the variables carry the digest from versions.json.
# Usage: check-image-pins.sh [path...]     (default: .github scripts Ansible)
set -euo pipefail
paths=("$@")
if [ ${#paths[@]} -eq 0 ]; then paths=(.github scripts Ansible); fi

found="$(grep -rnE --include='*.yml' --include='*.yaml' --include='*.sh' --include='*.j2' \
  'docker run|uses: *docker://|^[[:space:]]*(- )?image:' "${paths[@]}" \
  | grep -v "$(basename "$0")" || true)"

bad="$(printf '%s\n' "$found" | grep -vE '@sha256:[a-f0-9]{64}|@\$\{|@\{\{' | grep -v '^$' || true)"

if [ -n "$bad" ]; then
  while IFS= read -r line; do
    file="${line%%:*}"
    rest="${line#*:}"
    echo "::error file=${file},line=${rest%%:*}::Container image without digest (use image:tag@\${..._DIGEST} from versions.json)"
    echo "$line"
  done <<< "$bad"
  exit 1
fi
echo "All container images are pinned by digest ($(printf '%s\n' "$found" | grep -vc '^$') checked)."
