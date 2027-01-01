#!/bin/bash
# Fails when a container image in the workflows, scripts or Ansible templates is pinned by tag only, not by digest.
# Checks lines with "docker run" (the image must be on the same line), "uses: docker://" and "image:".
# When "image:" has no value (Helm values: repository and tag below it), the "tag:" line of that block is checked.
# A line passes when it contains "@sha256:", "@${" (workflow env variable) or "@{{" (Ansible variable);
# the variables carry the digest from versions.json.
# Usage: check-image-pins.sh [path...]     (default: .github scripts Ansible)
set -euo pipefail
paths=("$@")
if [ ${#paths[@]} -eq 0 ]; then paths=(.github scripts Ansible); fi

files="$(grep -rlE --include='*.yml' --include='*.yaml' --include='*.sh' --include='*.j2' \
  'docker run|uses: *docker://|^[[:space:]]*(- )?image:' "${paths[@]}" \
  | grep -v "$(basename "$0")" || true)"

# One "file:line:text" per image reference. An "image:" heading is replaced by the "tag:" line of its block
# (or by the heading itself when the block has no tag, so it fails).
found=""
if [ -n "$files" ]; then
  # shellcheck disable=SC2086 # file names in this repo have no spaces
  found="$(awk '
    function indent(s) { match(s, /^[[:space:]]*/); return RLENGTH }
    FNR == 1 { if (open) print head; open = 0 }
    open && NF > 0 && indent($0) <= base { print head; open = 0 }
    open && /^[[:space:]]*tag:/ { print FILENAME ":" FNR ":" $0; open = 0; next }
    /docker run|uses: *docker:\/\// { print FILENAME ":" FNR ":" $0; next }
    /^[[:space:]]*(- )?image:[[:space:]]*$/ { open = 1; base = indent($0); head = FILENAME ":" FNR ":" $0; next }
    /^[[:space:]]*(- )?image:/ { print FILENAME ":" FNR ":" $0 }
    END { if (open) print head }
  ' $files)"
fi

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
