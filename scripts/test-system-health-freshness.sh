#!/usr/bin/env bash
# Freshness-composite regression fixtures for the system-health collector's
# sibling-textfile freshness gauges
# (modules/nixos/services/system-health.nix):
#   system_memory_guard_metrics_fresh   (memory-emergency-guard.prom, 2026-09-15)
#   system_niri_metrics_fresh           (niri.prom, 2026-08-24)
#   system_thermal_guard_metrics_fresh  (thermal-pstate-guard.prom, 2026-10-19)
#   system_psi_metrics_fresh            (psi.prom, 2026-11-13)
#   system_sev1_bridge_metrics_fresh    (sev1-bridge.prom, 2026-12-08)
#
# WHY: every freshness composite shipped fixture-less (the thermal sibling
# was hand-tested at three states during the 2026-10-19 stability trio; the
# other three never). node_exporter serves a textfile's LAST content
# forever, so these mtime composites are the ONLY collector-death detector
# their consumers have — a semantics regression (<=/</age sign/missing-file
# default) silently re-opens the phantom-green class they exist to close
# (freeze #29's 3h20m starved-silent thermal guard is the costed precedent).
#
# What is pinned, per composite, by driving the REAL block extracted from
# the staged module (never a hand-copied twin — the ${textfileDir} seam is
# a plain shell var in the source, so the block runs unmodified):
#   fresh (mtime now)          → 1
#   boundary 300s exactly      → 1 (the budget is `-le 300`, inclusive)
#   boundary 301s              → 0
#   stale (400s)               → 0
#   missing file               → 0 (default-before-if; emission then omits the
#                                line entirely — gatus pat absence fails closed)
#   future mtime (age < 0)     → 0 (the `-ge 0` clock-skew guard: a file
#                                stamped ahead of wall time must NOT read fresh)
# Static wiring pins: each gauge name must stay present in the module, and
# each composite's OWN budget literal must stay in its OWN extracted block.
#
# Per-variable budget (2026-12-08): the boundary and stale legs are computed
# from BUDGET below, one value per composite. The first four keep B = 300
# (their six legs are unchanged: 300s / 301s / 400s); the sev1-bridge
# composite runs with B = 180 (10s tick, 18 missed runs): 180s / 181s / 280s.
#
# Fixture clock (2026-12-08): the block under test runs unmodified, but its
# own `date +%s` resolves to the SAME second the fixture mtime was derived
# from (run_block pins it through a date function). With two separate
# wall-clock reads a second boundary can fall in between and the "boundary
# exactly" leg reads B+1: 7 of 60 probe runs failed spuriously that way.
set -uo pipefail

MODULE="${1:?usage: test-system-health-freshness.sh <path/to/system-health.nix>}"

PASS_CNT=0
FAIL_CNT=0
ok() { PASS_CNT=$((PASS_CNT + 1)); }
bad() {
  echo "FAIL: $1" >&2
  FAIL_CNT=$((FAIL_CNT + 1))
}

WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

# ── Extract the REAL freshness blocks from the staged module ────────────
extract_block() { # extract_block <VAR=0-anchor> → dedented shell source on stdout
  local anchor=$1 block
  block="$(sed -n "/^          ${anchor}=0\$/,/^          fi\$/p" "$MODULE")"
  [ -n "$block" ] || {
    bad "wiring: freshness block for ${anchor%%_FRESH} not found in $(basename "$MODULE") — block moved, renamed, or refactored past extraction"
    return 1
  }
  printf '%s\n' "$block" | sed 's/^          //'
}

declare -A BLOCKS
declare -A FILES=(
  [GUARD_FRESH]=memory-emergency-guard.prom
  [NIRI_FRESH]=niri.prom
  [THERMAL_GUARD_FRESH]=thermal-pstate-guard.prom
  [PSI_FRESH]=psi.prom
  [SEV1_BRIDGE_FRESH]=sev1-bridge.prom
)
# Staleness budget per composite in seconds = the `-le N` literal of that
# composite's block (2026-12-08): 300 for the 30s/15s-tick collectors, 180
# for the sev1-bridge's 10s tick (18 missed runs).
declare -A BUDGET=( [GUARD_FRESH]=300 [NIRI_FRESH]=300 [THERMAL_GUARD_FRESH]=300 [PSI_FRESH]=300 [SEV1_BRIDGE_FRESH]=180 )
for var in GUARD_FRESH NIRI_FRESH THERMAL_GUARD_FRESH PSI_FRESH SEV1_BRIDGE_FRESH; do
  if BLOCKS[$var]="$(extract_block "$var")"; then
    ok
  fi
done

run_block() { # run_block <VAR> <mtime offset in seconds from now|missing> -> prints the gauge value
  local var=$1 offset=$2 fx prom now
  fx="$WORK/state$$"
  prom="$fx/${FILES[$var]}"
  rm -rf "$fx"
  mkdir -p "$fx"
  now=$(date +%s)
  case "$offset" in
  missing) ;;
  *)
    echo dummy >"$prom"
    touch -d "@$((now + offset))" "$prom"
    ;;
  esac
  # The block must read the SAME now its fixture mtime was derived from, so
  # `date +%s` inside it is pinned to NOW; nothing else is faked.
  textfileDir="$fx" NOW="$now" bash -c 'date() { if [ "$*" = "+%s" ]; then echo "$NOW"; else command date "$@"; fi; }
    '"${BLOCKS[$var]}"'
    echo "$'"$var"'"
  '
}

assert_val() { # assert_val <desc> <got> <want>
  if [ "$2" = "$3" ]; then ok; else bad "$1: got '$2', want '$3'"; fi
}

for var in GUARD_FRESH NIRI_FRESH THERMAL_GUARD_FRESH PSI_FRESH SEV1_BRIDGE_FRESH; do
  [ -n "${BLOCKS[$var]:-}" ] || continue
  budget=${BUDGET[$var]}
  assert_val "$var fresh (mtime now)" "$(run_block "$var" 0)" 1
  assert_val "$var boundary ${budget}s exactly (inclusive budget)" "$(run_block "$var" "-$budget")" 1
  assert_val "$var boundary $((budget + 1))s" "$(run_block "$var" "-$((budget + 1))")" 0
  assert_val "$var stale ($((budget + 100))s)" "$(run_block "$var" "-$((budget + 100))")" 0
  assert_val "$var missing file" "$(run_block "$var" "missing")" 0
  assert_val "$var future mtime (clock-skew guard)" "$(run_block "$var" 120)" 0
done

# ── Static wiring pins: gauge names + per-composite budgets stay in the module ──
# The gauge pin is the EMISSION line (`echo "<gauge> ''${VAR}`), never the
# bare name: each of these names also sits in a Gatus condition, so a bare
# name grep stayed green after the emission was renamed (2026-12-08).
for gauge in system_memory_guard_metrics_fresh system_niri_metrics_fresh \
  system_thermal_guard_metrics_fresh system_psi_metrics_fresh \
  system_sev1_bridge_metrics_fresh; do
  if grep -qF "echo \"${gauge} ''" "$MODULE"; then ok; else bad "wiring: emission line of gauge $gauge missing from module"; fi
done
# One budget pin per composite, matched against that composite's OWN block
# with a digit boundary: a module-wide `grep -q -- "-le 180"` is satisfied
# by a mutated `-le 1800` (substring) and by any sibling's `-le 300`, so it
# could never fail for the right reason (2026-12-08).
for var in GUARD_FRESH NIRI_FRESH THERMAL_GUARD_FRESH PSI_FRESH SEV1_BRIDGE_FRESH; do
  [ -n "${BLOCKS[$var]:-}" ] || continue
  if printf '%s\n' "${BLOCKS[$var]}" | grep -Eq -- "-le ${BUDGET[$var]}([^0-9]|\$)"; then
    ok
  else
    bad "wiring: the ${BUDGET[$var]}s freshness budget literal vanished from the ${var} block"
  fi
done

echo "$PASS_CNT passed, $FAIL_CNT failed"
[ "$FAIL_CNT" -eq 0 ] || exit 1
