#!/usr/bin/env bash
# shellcheck shell=bash
# scripts/lib/dns-blocker-single-label-gate.sh — the whole-TLD gate over
# dnsblockd's processed mapping.
#
#   dns-blocker-single-label-gate.sh <mapping.json> <allowlist.tsv>
#
# Fails (exit 1) when a key of the processed mapping has no dot and is not on
# the allowlist. dnsblockd strips one leading `www.` from every list row and
# its matcher walks up the labels, so one row (`www.be`) was stored as `be`
# and answered the block IP for every `.be` name (2026-12-19). The lists are
# fetched at eval time and the mapping is built from them, so the gate runs in
# the mapping's own build: the next such row fails that build, named with its
# list.
#
# The allowlist is TAB-separated, one `key<TAB>reason` per line. A mapping
# without a single key is refused too (the gate cannot read it).
#
# Used by the mapping's build (modules/nixos/services/dns-blocker.nix) and by
# checks.x86_64-linux.dnsblockd-single-label-gate, which drives it with the
# real processor over tiny fixture lists.
set -euo pipefail

usage='usage: dns-blocker-single-label-gate.sh <mapping.json> <allowlist.tsv>'
mapping=${1:?"$usage"}
allowlist=${2:?"$usage"}
jq_bin=${JQ:-jq}

total=$("$jq_bin" 'length' "$mapping")
if [ "$total" -eq 0 ]; then
  echo "ERROR: single-label-gate: '$mapping' holds no key — the gate cannot read the mapping" >&2
  exit 1
fi

single=$("$jq_bin" -r 'keys[] | select(contains(".") | not)' "$mapping" | LC_ALL=C sort -u)

if [ -z "$single" ]; then
  echo "single-label-gate: none of the $total mapping keys is without a dot"
  exit 0
fi

allowed=$(cut -f1 "$allowlist" | LC_ALL=C sort -u)
unexpected=$(comm -23 <(printf '%s\n' "$single") <(printf '%s\n' "$allowed") | grep -v '^$' || true)

if [ -z "$unexpected" ]; then
  echo "single-label-gate: $(printf '%s\n' "$single" | wc -l) of the $total mapping keys are without a dot, each on the allowlist: $(tr '\n' ' ' <<<"$single")"
  exit 0
fi

echo "ERROR: single-label-gate: a mapping key without a dot matches every name under it, and these are not on services.dns-blocker.singleLabelKeys:" >&2
while IFS= read -r key; do
  list=$("$jq_bin" -r --arg key "$key" '.[$key]' "$mapping")
  echo "ERROR: single-label-gate: '$key' (list: $list)" >&2
done <<<"$unexpected"
cat >&2 <<'EOF'
Every device that asks for a name under one of these keys gets the block IP
(the row `www.be` became the key `be` and blocked the whole .be TLD on
2026-12-19). Keep the suffix blocked: add the key with its reason to
services.dns-blocker.singleLabelKeys. Unblock it: whitelist the list row
(services.dns-blocker.whitelist; the permanent rows sit in
platforms/common/dns-blocklists.nix). Runbook: docs/services/dnsblockd.md,
"Blocked-domain triage".
EOF
exit 1
