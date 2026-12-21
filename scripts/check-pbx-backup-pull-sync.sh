#!/usr/bin/env bash
# Verify the pbx-backup-pull script embedded in the SystemNix module is still
# verbatim the upstream pbx-artmann file. Host-only tripwire: when the
# pbx-artmann checkout is absent (CI sandbox), it SKIPs without failing.
#
# Usage: scripts/check-pbx-backup-pull-sync.sh [upstream-script]
set -euo pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
module="$root/modules/nixos/services/pbx-backup-pull.nix"
upstream="${1:-${PBX_BACKUP_PULL_UPSTREAM:-/home/lars/projects/pbx-artmann/backups/evo-x2/pbx-backup-pull.sh}}"

if [ ! -f "$upstream" ]; then
  echo "pbx-backup-pull sync: SKIP (upstream script absent: $upstream)"
  exit 0
fi

tmp="$(mktemp "${TMPDIR:-/tmp}/pbx-backup-pull-sync.XXXXXX")"
trap 'rm -- "$tmp" 2>/dev/null || true' EXIT

# The module embeds the script in a Nix '' string indented by ten spaces.
# Nix interpolation is escaped as ''${ in the module; unescape it before the
# comparison.
awk '
  /^        text = \047\047$/ { intext = 1; next }
  intext && /^        \047\047;$/ { exit }
  intext { print }
' "$module" |
  sed 's/^          //' |
  sed "s/''\\\${/\${/g" > "$tmp"

if ! diff -u "$upstream" "$tmp"; then
  echo "pbx-backup-pull sync: DRIFT between $upstream and the embedded script in $module" >&2
  echo "pbx-backup-pull sync: update modules/nixos/services/pbx-backup-pull.nix or the upstream script, escaping Nix \${ as ''\${" >&2
  exit 1
fi

echo "pbx-backup-pull sync: OK ($upstream matches the embedded script)"
