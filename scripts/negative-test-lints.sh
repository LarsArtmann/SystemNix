#!/usr/bin/env bash
# negative-test-lints.sh — nix-native negative tests for the trap-lint checks.
#
# Never trust an exit-0 check you wrote without proving it FAILS on the
# historical bug shape (binary-coverage-selftest in flake.nix is the in-tree
# precedent; this script generalizes it to the grep-over-source lints whose
# fixtures cannot live in-tree because the checks point at REAL files).
#
# Method (the round-2 harness of 2026-08-27, persisted):
#   1. Copy the git-tracked file set (working-tree contents) into a temp dir
#      WITHOUT .git — a plain-directory flake sees ALL files, no
#      tracked-files filtering, so mutations always take effect.
#   2. Apply ONE text mutation (append / sed) per case.
#   3. `nix build --impure` the check derivation FROM THE COPY and assert:
#        expect=fail  → build fails AND the log contains the lint's FAIL
#                       marker (an eval error does NOT count — that would be
#                       the mutation caught by accident, not by the lint)
#        expect=pass  → build succeeds (comment-immunity controls)
#
# Scope per run: green control on the pristine copy for every check touched,
# then every mutation. Runtime is eval-bound (~15-60s per case, warm cache).
#
# Usage:
#   bash scripts/negative-test-lints.sh            # all cases
#   CASES=gatus bash scripts/negative-test-lints.sh   # filter by case group
#   KEEP=1   bash scripts/negative-test-lints.sh    # keep workdir on exit
#                                                   # (self-expires: the
#                                                   # next start sweeps
#                                                   # workdirs older
#                                                   # than 48h)
set -uo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SYSTEM="$(uname -m)-linux"
# Scratch lives under XDG_CACHE, NOT /tmp — tmpfiles wipes lost harness runs
# mid-sequence twice on 2026-10-17 (the /tmp/e2-test class). KEEP=1 dirs are
# durable for triage; normal runs still trap-remove.
WORK="$(mktemp -d "${XDG_CACHE_HOME:-$HOME/.cache}/negative-test-lints.XXXXXX")"
[ "${KEEP:-0}" = "1" ] || trap 'rm -rf "$WORK"' EXIT

# Sweep stale workdirs from runs whose session died before the EXIT trap
# fired (KEEP=1 leftovers + killed runs — the 2026-11-03 `PR7oGL` 6.4G
# litter class). Scratch is rebuildable; a workdir older than 48h is past
# any triage window and no live run can own it (its own mtime is fresh),
# so the age gate is concurrency-safe for parallel sessions.
find "${XDG_CACHE_HOME:-$HOME/.cache}" -maxdepth 1 -type d \
  -name 'negative-test-lints.*' -mmin +2880 -exec rm -rf {} + 2>/dev/null

FILTER="${CASES:-}"

passed=0
failed=0

# Per-case log OUTSIDE the (trap-removed) WORK dir — /tmp is volatile on this
# box (2026-10-17 wipe class); failures must survive job-output truncation.
LOG="${CASES_LOG:-$HOME/.cache/negative-test-lints/cases.log}"
mkdir -p "$(dirname "$LOG")"
: >"$LOG"

say() {
  printf '%s\n' "$*"
  printf '%s\n' "$*" >>"$LOG"
}

# make_copy <name> — git-tracked set with working-tree contents, no .git.
make_copy() {
  local dir="$WORK/$1"
  mkdir -p "$dir"
  (cd "$REPO_ROOT" && git ls-files -z | rsync -a --files-from=- --from0 . "$dir/")
  printf '%s' "$dir"
}

# build_check <dir> <check> — builds <dir>'s check; logs to stdout+stderr.
build_check() {
  local dir="$1" check="$2"
  nix build --impure -L --no-link --print-out-paths \
    --expr "(builtins.getFlake \"path:$dir\").checks.$SYSTEM.$check" 2>&1
}

# show_failure <status> <output> — what a failed command said, for the
# marker-absent branches: its first error lines, or, when there is none, its
# exit status with the first lines of whatever it did print. An empty output
# and a signal death look the same without it (the homeassistant
# http-in-yaml leg of 2026-12-11 left nothing to read).
show_failure() {
  local errors
  errors=$(grep -m3 'error:' <<<"$2" || true)
  if [ -n "$errors" ]; then
    sed 's/^/    /' <<<"$errors"
  else
    say "    exit status $1 and no 'error:' line; first lines of the output:"
    head -5 <<<"$2" | cut -c1-300 | sed 's/^/    /'
  fi
}

# run_case <group> <name> <check> <expect: fail|pass> <marker-regex> <mutation...>
# Mutation words: append:<file>:<line> | appendg:<glob>:<line> | sed:<file>:<expr>
run_case() {
  local group="$1" name="$2" check="$3" expect="$4" marker="$5"
  shift 5

  if [ -n "$FILTER" ] && [[ ",$FILTER," != *",$group,"* ]]; then
    return 0
  fi

  local dir
  dir=$(make_copy "$group-$name")

  apply_mutations "$dir" "$@" || {
    failed=$((failed + 1))
    return 0
  }

  local out status=0
  out=$(build_check "$dir" "$check") || status=$?

  case "$expect" in
  fail)
    if [ "$status" -eq 0 ]; then
      say "FAIL [$group/$name]: mutation PASSED the $check build — phantom-green lint (marker: $marker)"
      failed=$((failed + 1))
    elif ! grep -qE "$marker" <<<"$out"; then
      say "FAIL [$group/$name]: build failed but marker '$marker' absent — caught by EVAL accident, not the lint:"
      show_failure "$status" "$out"
      failed=$((failed + 1))
    else
      say "PASS [$group/$name]: $check failed with the expected marker"
      passed=$((passed + 1))
    fi
    ;;
  pass)
    if [ "$status" -eq 0 ]; then
      say "PASS [$group/$name]: $check correctly stayed green"
      passed=$((passed + 1))
    else
      say "FAIL [$group/$name]: $check should have stayed green but failed:"
      grep -m3 -E 'error:|FAIL' <<<"$out" | sed 's/^/    /'
      failed=$((failed + 1))
    fi
    ;;
  *)
    say "FAIL [$group/$name]: harness bug — unknown expect value '$expect' (the 2026-10-18 silent fall-through class: an unknown value matched NO branch and the case counted nothing)"
    failed=$((failed + 1))
    ;;
  esac
}

# apply_mutations <dir> <mutation...> — shared by run_case (check builds) and
# eval_case (NixOS assertion audits). Returns 1 on harness bugs (bad target,
# invalid sed, unknown form) so the caller counts one failed case.
apply_mutations() {
  local dir="$1"
  shift
  local mut
  for mut in "$@"; do
    case "$mut" in
    appendg:*)
      # appendg:<glob>:<line> — append to the ONE file the glob matches; when
      # nothing matches yet, the file is created under the glob's literal
      # name (brackets stripped: zz-x[3].nix creates zz-x3.nix).
      # For nix-import-lint cases: a path spelled literally in this script is a
      # script mention and the linter counts a mention as a use (NIL002 on the
      # declared file). A glob with a bracket keeps the real name out of the
      # script text.
      local f pattern matched
      pattern="${mut#appendg:}"
      pattern="${pattern%%:*}"
      # compgen -G is programmable completion, compiled out of the plain bash
      # that runs this harness under nix flake check ("command not found", so
      # every appendg case silently took the no-match branch): expand the glob
      # with a loop instead, keeping only real files.
      local -a gmatches=()
      local g
      for g in "$dir"/$pattern; do
        [ -e "$g" ] && gmatches+=("$g")
      done
      matched=${#gmatches[@]}
      case "$matched" in
      0) f="$dir/${pattern//[\[\]]/}" ;;
      1) f="${gmatches[0]}" ;;
      *)
        echo "  harness: appendg glob '$pattern' matches $matched files in $dir, expected one" >&2
        return 1
        ;;
      esac
      printf '%s\n' "${mut#appendg:*:}" >>"$f"
      ;;
    append:*)
      local f="${mut#append:}"
      f="${dir}/${f%%:*}"
      local line="${mut#append:*:}"
      printf '%s\n' "$line" >>"$f"
      ;;
    sed:*)
      local rest="${mut#sed:}"
      local f="${rest%%:*}"
      local expr="${rest#*:}"
      local premut
      premut=$(mktemp)
      # A silent sed failure (missing file) OR a no-op sed (expr matched
      # nothing — exit 0!) leaves the copy UNMUTATED and the case reports
      # the lint phantom-green (the gatus anchor-decay class, 2026-09-15).
      # Detect BOTH: sed errors loudly, and a byte-identical file after a
      # substitution expr means nothing matched.
      if ! cp -- "$dir/$f" "$premut" 2>/dev/null; then
        say "HARNESS BUG: sed target missing: $f"
        rm -f "$premut"
        return 1
      fi
      if ! sed -i "$expr" "$dir/$f" 2>/dev/null; then
        say "HARNESS BUG: sed mutation failed (expr invalid): $expr on $f"
        rm -f "$premut"
        return 1
      fi
      if cmp -s -- "$premut" "$dir/$f"; then
        say "HARNESS BUG: sed mutation was a NO-OP (expr matched nothing): $expr on $f"
        rm -f "$premut"
        return 1
      fi
      rm -f "$premut"
      ;;
    jq:*)
      # JSON surgery for pretty-printed files (flake.lock): a sed on compact
      # key:value text silently no-ops there — the 2026-10-14 inputpin legs
      # premise-check caught exactly that. Same no-op detection as sed.
      local rest="${mut#jq:}"
      local f="${rest%%:*}"
      local filter="${rest#*:}"
      local premut
      premut=$(mktemp)
      if ! cp -- "$dir/$f" "$premut" 2>/dev/null; then
        say "HARNESS BUG: jq target missing: $f"
        rm -f "$premut"
        return 1
      fi
      if ! jq -e "$filter" "$dir/$f" >"$dir/$f.jqout" 2>/dev/null; then
        say "HARNESS BUG: jq mutation failed (filter invalid): $filter on $f"
        rm -f "$premut" "$dir/$f.jqout"
        return 1
      fi
      mv "$dir/$f.jqout" "$dir/$f"
      if cmp -s -- "$premut" "$dir/$f"; then
        say "HARNESS BUG: jq mutation was a NO-OP (filter matched nothing): $filter on $f"
        rm -f "$premut"
        return 1
      fi
      rm -f "$premut"
      ;;
    *)
      say "HARNESS BUG: unknown mutation [$mut]"
      return 1
      ;;
    esac
  done
}

# eval_toplevel <dir> — the enforcement surface of the NixOS ASSERTION
# audits (they have no check derivation): the evo-x2 toplevel eval, which
# `nix flake check` forces via its nixosConfigurations evaluation. stdout +
# stderr — the assertion throw text is what the marker greps.
eval_toplevel() {
  local dir="$1"
  nix eval --impure --raw --expr "(builtins.getFlake \"path:$dir\").nixosConfigurations.\"evo-x2\".config.system.build.toplevel" 2>&1
}

# eval_case <group> <name> <expect: fail|pass> <marker> <mutation...> —
# same contract as run_case, but against the toplevel eval instead of a
# check build. ~2min/case (full NixOS eval) — filter groups with CASES=.
eval_case() {
  local group="$1" name="$2" expect="$3" marker="$4"
  shift 4

  if [ -n "$FILTER" ] && [[ ",$FILTER," != *",$group,"* ]]; then
    return 0
  fi

  local dir
  dir=$(make_copy "$group-$name")
  apply_mutations "$dir" "$@" || {
    failed=$((failed + 1))
    return 0
  }

  local out status=0
  out=$(eval_toplevel "$dir") || status=$?

  case "$expect" in
  fail)
    if [ "$status" -eq 0 ]; then
      say "FAIL [$group/$name]: mutation PASSED the toplevel eval — audit did not fire (marker: $marker)"
      failed=$((failed + 1))
    elif ! grep -qE "$marker" <<<"$out"; then
      say "FAIL [$group/$name]: eval failed but marker '$marker' absent — caught by EVAL accident, not the audit:"
      show_failure "$status" "$out"
      failed=$((failed + 1))
    else
      say "PASS [$group/$name]: toplevel eval threw the audit marker"
      passed=$((passed + 1))
    fi
    ;;
  pass)
    if [ "$status" -eq 0 ]; then
      say "PASS [$group/$name]: toplevel eval correctly stayed green"
      passed=$((passed + 1))
    else
      say "FAIL [$group/$name]: toplevel eval should have stayed green but threw:"
      grep -m3 -E 'error:' <<<"$out" | sed 's/^/    /'
      failed=$((failed + 1))
    fi
    ;;
  *)
    say "FAIL [$group/$name]: harness bug — unknown expect value '$expect' (silent fall-through class)"
    failed=$((failed + 1))
    ;;
  esac
}

# eval_warnings <dir> — the enforcement surface of WARNING-class gates
# (config.warnings): eval must stay green, so the probe is the warnings
# LIST itself, rendered as JSON for marker grepping.
eval_warnings() {
  local dir="$1"
  nix eval --impure --json --expr "(builtins.getFlake \"path:$dir\").nixosConfigurations.\"evo-x2\".config.warnings" 2>&1
}

# warn_case <group> <name> <marker> <mutation...> — same contract as
# eval_case, but the gate WARNS instead of throwing: the eval must SUCCEED
# AND the warnings list must contain the marker. A green eval without the
# marker = phantom-quiet gate; a throw = the gate regressed to an error.
warn_case() {
  local group="$1" name="$2" marker="$3"
  shift 3

  if [ -n "$FILTER" ] && [[ ",$FILTER," != *",$group,"* ]]; then
    return 0
  fi

  local dir
  dir=$(make_copy "$group-$name")
  apply_mutations "$dir" "$@" || {
    failed=$((failed + 1))
    return 0
  }

  local out status=0
  out=$(eval_warnings "$dir") || status=$?

  if [ "$status" -ne 0 ]; then
    say "FAIL [$group/$name]: toplevel eval THREW instead of warning — gate regressed to an error:"
    show_failure "$status" "$out"
    failed=$((failed + 1))
  elif ! grep -qF "$marker" <<<"$out"; then
    say "FAIL [$group/$name]: eval green but warning marker '$marker' absent — gate phantom-quiet"
    failed=$((failed + 1))
  else
    say "PASS [$group/$name]: toplevel eval green with the expected warning"
    passed=$((passed + 1))
  fi
}

SIGNALERTS="modules/nixos/services/_signoz-alerts.nix"

# build_config_path <dir> <attr-path> — realize a config attribute whose
# value is a store path or a string with derivation context. The
# papdashboard icon BUILD gate's enforcement surface: PAP_ICONS_DIR carries
# the dashboardIcons derivation in its string context (the unit-env
# reference that makes the gate unskippable on a real deploy), so realizing
# it builds the pack copy and surfaces the missing-icon error.
build_config_path() {
  local dir="$1" attr="$2"
  nix build --impure -L --no-link --print-out-paths \
    --expr "(builtins.getFlake \"path:$dir\").nixosConfigurations.\"evo-x2\".$attr" 2>&1
}

# build_case <group> <name> <attr-path> <expect: fail|pass> <marker> <mutation...>
# Same contract as run_case/eval_case, but the enforcement surface is
# BUILDING a config attribute (a derivation whose failure IS the gate).
build_case() {
  local group="$1" name="$2" attr="$3" expect="$4" marker="$5"
  shift 5

  if [ -n "$FILTER" ] && [[ ",$FILTER," != *",$group,"* ]]; then
    return 0
  fi

  local dir
  dir=$(make_copy "$group-$name")
  apply_mutations "$dir" "$@" || {
    failed=$((failed + 1))
    return 0
  }

  local out status=0
  out=$(build_config_path "$dir" "$attr") || status=$?

  case "$expect" in
  fail)
    if [ "$status" -eq 0 ]; then
      say "FAIL [$group/$name]: mutation PASSED the $attr build — phantom-green gate (marker: $marker)"
      failed=$((failed + 1))
    elif ! grep -qE "$marker" <<<"$out"; then
      say "FAIL [$group/$name]: build failed but marker '$marker' absent — caught by EVAL accident, not the gate:"
      show_failure "$status" "$out"
      failed=$((failed + 1))
    else
      say "PASS [$group/$name]: $attr build failed with the expected marker"
      passed=$((passed + 1))
    fi
    ;;
  pass)
    if [ "$status" -eq 0 ]; then
      say "PASS [$group/$name]: $attr build correctly stayed green"
      passed=$((passed + 1))
    else
      say "FAIL [$group/$name]: $attr build should have stayed green but failed:"
      grep -m3 -E 'error:|FAIL' <<<"$out" | sed 's/^/    /'
      failed=$((failed + 1))
    fi
    ;;
  *)
    say "FAIL [$group/$name]: harness bug — unknown expect value '$expect' (silent fall-through class)"
    failed=$((failed + 1))
    ;;
  esac
}

# ── green controls: pristine copy, every touched check must build ──
if [ -z "$FILTER" ] || [[ ",$FILTER," == *,controls,* ]]; then
  for check in signoz-query-lint gatus-pattern-lint module-shape-lint binary-coverage-lint dead-guard-lint with-pkgs-lint journal-glob-lint gitleaks-coverage-selftest scrub-exit-contract bridge-exit-contract doc-counts research-index btrbk-data-gate-fixture nix-import-lint; do
    dir=$(make_copy "pristine-$check")
    out=$(build_check "$dir" "$check") || status=$? || true
    status=${status:-0}
    if [ "$status" -eq 0 ]; then
      say "PASS [controls]: $check green on pristine copy"
      passed=$((passed + 1))
    else
      say "FAIL [controls]: $check does not build on the pristine copy — fix the tree first:"
      grep -m3 -E 'error:|FAIL' <<<"$out" | sed 's/^/    /'
      failed=$((failed + 1))
    fi
    unset status
  done
fi

# Eval control for the assertion audits: their enforcement surface IS the
# toplevel eval, so the pristine copy must eval green. Also pulled in by
# CASES=memory / CASES=inputpin so the audit's group never runs without
# its control.
if [ -z "$FILTER" ] || [[ ",$FILTER," == *,controls,* ]] || [[ ",$FILTER," == *,memory,* ]] || [[ ",$FILTER," == *,inputpin,* ]] || [[ ",$FILTER," == *,tilecoverage,* ]] || [[ ",$FILTER," == *,iconfile,* ]] || [[ ",$FILTER," == *,vhostregistry,* ]] || [[ ",$FILTER," == *,caddy,* ]] || [[ ",$FILTER," == *,usertmpguard,* ]] || [[ ",$FILTER," == *,tcpcheck,* ]] || [[ ",$FILTER," == *,authlayer,* ]] || [[ ",$FILTER," == *,mediaatlasoidc,* ]] || [[ ",$FILTER," == *,rootredirect,* ]] || [[ ",$FILTER," == *,meshmaxpayload,* ]] || [[ ",$FILTER," == *,meshmaxpayload-control,* ]]; then
  dir=$(make_copy "pristine-toplevel-eval")
  out=$(eval_toplevel "$dir") || status=$? || true
  status=${status:-0}
  if [ "$status" -eq 0 ]; then
    say "PASS [controls]: evo-x2 toplevel eval green on pristine copy"
    passed=$((passed + 1))
  else
    say "FAIL [controls]: evo-x2 toplevel eval fails on the pristine copy — fix the tree first:"
    grep -m3 -E 'error:' <<<"$out" | sed 's/^/    /'
    failed=$((failed + 1))
  fi
  unset status
fi

# Build control for build_case (same discipline as the eval control): the
# PAP_ICONS_DIR pack copy must build green on the pristine copy. Also pulled
# in by CASES=tileicons so the group never runs without its control.
if [ -z "$FILTER" ] || [[ ",$FILTER," == *,controls,* ]] || [[ ",$FILTER," == *,tileicons,* ]]; then
  dir=$(make_copy "pristine-pap-icons")
  out=$(build_config_path "$dir" "config.systemd.services.papdashboard.environment.PAP_ICONS_DIR") || status=$? || true
  status=${status:-0}
  if [ "$status" -eq 0 ]; then
    say "PASS [controls]: PAP_ICONS_DIR pack copy builds green on pristine copy"
    passed=$((passed + 1))
  else
    say "FAIL [controls]: PAP_ICONS_DIR does not build on the pristine copy — fix the tree first:"
    grep -m3 -E 'error:' <<<"$out" | sed 's/^/    /'
    failed=$((failed + 1))
  fi
  unset status
fi

# Build controls for the home-assistant build-time derivations (pulled in
# by CASES=homeassistant so the group never runs without them): the
# pristine configuration.yaml must pass Home Assistant's own config check,
# and the HTTP settings store must render with Home Assistant's own code.
if [ -z "$FILTER" ] || [[ ",$FILTER," == *,controls,* ]] || [[ ",$FILTER," == *,homeassistant,* ]] || [[ ",$FILTER," == *,haairspace,* ]]; then
  dir=$(make_copy "pristine-home-assistant-config-check")
  out=$(build_config_path "$dir" "config.services.home-assistant.configCheck") || status=$? || true
  status=${status:-0}
  if [ "$status" -eq 0 ]; then
    say "PASS [controls]: home-assistant configCheck builds green on pristine copy"
    passed=$((passed + 1))
  else
    say "FAIL [controls]: home-assistant configCheck does not build on the pristine copy — fix the tree first:"
    grep -m3 -E 'error:|failed' <<<"$out" | sed 's/^/    /'
    failed=$((failed + 1))
  fi
  unset status
  out=$(build_config_path "$dir" "config.services.home-assistant.httpStore") || status=$? || true
  status=${status:-0}
  if [ "$status" -eq 0 ]; then
    say "PASS [controls]: home-assistant httpStore builds green on pristine copy"
    passed=$((passed + 1))
  else
    say "FAIL [controls]: home-assistant httpStore does not build on the pristine copy — fix the tree first:"
    grep -m3 -E 'error:|failed|Error' <<<"$out" | sed 's/^/    /'
    failed=$((failed + 1))
  fi
  unset status
fi

# ── signoz-query-lint: the 4 trap classes + comment immunity ──
run_case signoz job-matcher signoz-query-lint fail 'job= label matcher' \
  "append:$SIGNALERTS:EVIL_MUTATION job=\"gatus\""
run_case signoz histogram-underscore signoz-query-lint fail 'underscore histogram suffix' \
  "append:$SIGNALERTS:EVIL_MUTATION dnsblockd_dns_resolve_duration_ms_sum"
run_case signoz bare-up-selector signoz-query-lint fail 'bare up\{service_name=\.\.\.\} selector' \
  "append:$SIGNALERTS:EVIL_MUTATION up{service_name=\"dnsblockd\"} < 1"
run_case signoz dead-metric signoz-query-lint fail "dead metric '" \
  "append:$SIGNALERTS:EVIL_MUTATION node_amdgpu_gpu_temp_celsius"
run_case signoz comment-ignored signoz-query-lint pass '' \
  "append:$SIGNALERTS:# EVIL_MUTATION job=\"gatus\" (commented — must be ignored)"
# 2026-10-18 store-truth legs: standalone counters/gauges are stored verbatim
# UNDERSCORE (the allowlist must NOT let trap 2 flag them), and the DOTTED
# form of such a metric is the 0-series phantom (trap 4 must flag it).
run_case signoz underscore-allowlisted signoz-query-lint pass '' \
  "append:$SIGNALERTS:EVIL_MUTATION ai_meter_ttft_seconds_sum > 10"
run_case signoz dotted-phantom-dead signoz-query-lint fail "dead metric '" \
  "append:$SIGNALERTS:EVIL_MUTATION system_forgejo_mirror_sync_stale.count"
# Dashboard layout overlap (2026-09-16 incident shape): a panel moved onto an
# occupied grid cell must fail the lint the same way the SigNoz v2 validator
# 400s the provisioner. The mutation shifts a row-y so its rectangles collide.
run_case signoz dashboard-overlap signoz-query-lint fail 'dashboard layout overlap' \
  'sed:modules/nixos/services/dashboards/overview.json:s/"y": 24,/"y": 19,/'

# ── signoz-query-lint, dashboard rules (lib/signoz-dashboard-lint.nix) ──
# Each rule below was learned the hard way on 2026-11-25: a unit id the
# frontend prints literally behind the number, an overlap in the SECOND
# section that the old layouts[0]-only check could not see, a PromQL query on
# a table that the API rejects at deploy time, and a file without the keys
# SigNoz adds on store (caddy and gcp were re-PUT on every deploy for it).
# The mutations are jq surgery: the files are pretty-printed JSON. The
# unit/layout/dangling/orphan legs run against overview.json: the ai-meter
# dashboard ships from the ai-meter input now, its renderer and template
# carry their own negative coverage there (ai-meter scripts/negative-lints.sh,
# spend-promql group), and the host-rendered document is linted positively
# by signoz-query-lint itself.
run_case signozdash unit-unknown signoz-query-lint fail "unit id '\\{percent\\}' is unknown" \
  'jq:modules/nixos/services/dashboards/overview.json:(.spec.panels."00778ebc-855b-51b9-acb3-bb6b14670dcf".spec.plugin.spec.formatting.unit) = "{percent}"'
# Controls: a unit SigNoz renders itself and one built at run time both pass.
run_case signozdash unit-universal-ok signoz-query-lint pass '' \
  'jq:modules/nixos/services/dashboards/overview.json:(.spec.panels."00778ebc-855b-51b9-acb3-bb6b14670dcf".spec.plugin.spec.formatting.unit) = "{count}"'
run_case signozdash unit-runtime-ok signoz-query-lint pass '' \
  'jq:modules/nixos/services/dashboards/overview.json:(.spec.panels."00778ebc-855b-51b9-acb3-bb6b14670dcf".spec.plugin.spec.formatting.unit) = "currency:USD"'
# The Memory tile moves onto its left neighbour in the same row.
run_case signozdash second-section-overlap signoz-query-lint fail 'dashboard layout overlap' \
  'jq:modules/nixos/services/dashboards/overview.json:(.spec.layouts[0].spec.items[1].x) = 0'
# The last tile starts at column 11 and is two wide.
run_case signozdash grid-overflow signoz-query-lint fail 'exceeds grid width 12' \
  'jq:modules/nixos/services/dashboards/overview.json:(.spec.layouts[0].spec.items[16].x) = 11'
# The Table/Pie panel-kind legs keep their pure-Nix fixtures in the
# signoz-dashboard-lint-selftest (the only TablePanel/PieChartPanel lived in
# the ai-meter dashboard that moved to the input).
run_case signozdash dangling-reference signoz-query-lint fail "references unknown panel 'nope'" \
  'jq:modules/nixos/services/dashboards/overview.json:(.spec.layouts[0].spec.items[0].content["$ref"]) = "#/spec/panels/nope"'
# The first tile is removed from its row; its panel is never rendered.
run_case signozdash orphan-panel signoz-query-lint fail "is placed in no layout" \
  'jq:modules/nixos/services/dashboards/overview.json:del(.spec.layouts[0].spec.items[0])'
run_case signozdash missing-server-defaults signoz-query-lint fail 're-PUTs the dashboard on every deploy' \
  'jq:modules/nixos/services/dashboards/caddy.json:del(.spec.duration)'
# The selftest must fail when a rule leaves the validator: the overlap rule
# is replaced by a constant false, and its own leg goes red.
run_case signozdash selftest-overlap-rule-dropped signoz-dashboard-lint-selftest fail 'leg secondSectionOverlap is false' \
  'sed:lib/signoz-dashboard-lint.nix:s/(rectanglesOverlap (elemAt sound i).item (elemAt sound j).item)/false/'
# A tile two columns wide cuts its title past 17 characters at a 1280 px
# viewport (measured in headless renders, 2026-11-26 at 1500 px and
# 2026-11-28 at 1280 px); the four tiles of gcp.json had been cut since
# September. The Pool Drives SMART tile (two columns) is renamed past the
# limit.
run_case signozdash tile-title-cut signoz-query-lint fail 'the header cuts it with an ellipsis past 17' \
  'sed:modules/nixos/services/dashboards/overview.json:s/"name": "Pool Drives SMART"/"name": "Pool Drives SMART report"/'
run_case signozdash selftest-tile-title-rule-dropped signoz-dashboard-lint-selftest fail 'leg narrowTileTitleCut is false' \
  'sed:lib/signoz-dashboard-lint.nix:s/maxNarrowTileTitle = 17;/maxNarrowTileTitle = 400;/'
# A line chart spans every gap unless it is in threshold mode: the default drew
# an hour-long ramp where a model had no calls (2026-11-28), in every dashboard.
# The first chart of caddy.json loses the duration of its threshold.
run_case signozdash chart-spans-every-gap signoz-query-lint fail 'line chart spans every gap' \
  'sed:modules/nixos/services/dashboards/caddy.json:0,/"fillLessThan": "15m"/s//"fillLessThan": ""/'
run_case signozdash selftest-gap-rule-dropped signoz-dashboard-lint-selftest fail 'leg lineChartSpansEveryGap is false' \
  'sed:lib/signoz-dashboard-lint.nix:s/!(thresholdMode && duration != "")/false/'
# The post-deploy dashboard drift verdict must stay able to fail: a comparison
# blind to what the API serves, or to a dashboard it does not serve at all,
# is the green it exists to disprove (the hand-edited ai-meter dashboard of
# 2026-11-26 behind a green provisioner).
run_case signozdash selftest-dashboards-drift-blind post-deploy-signoz-dashboards-selftest fail 'edited names the dashboard' \
  'sed:scripts/lib/signoz-dashboards-drift.sh:s/\[ "\$dash_live" = "\$dash_want" \]/true/'
run_case signozdash selftest-dashboards-unserved-blind post-deploy-signoz-dashboards-selftest fail 'not served' \
  'sed:scripts/lib/signoz-dashboards-drift.sh:s/if \[ -z "\$dash_id" \]; then/if false; then/'

# ── with-pkgs-lint: the shadow trap + exemption/comment immunity ──
# The 2026-10-14 sweep removed all module/platform sites; the mutation
# re-introduces the exact shape the convention bans. Anchored on a module
# comment line so the mutation stays valid nix (append puts it inside the
# wrapper attrset as a stray expression — use sed on a comment instead).
run_case withpkgs bare-with-pkgs with-pkgs-lint fail "explicit pkgs. prefixes required" \
  'sed:modules/nixos/services/monitor365.nix:s|# Wired into the systemd service PATH by the upstream module.|# Wired into the systemd service PATH by the upstream module.\n      evilInputs = with pkgs; [ curl ];|'
run_case withpkgs with-pkgs-lib with-pkgs-lint fail "explicit pkgs. prefixes required" \
  'sed:modules/nixos/services/monitor365.nix:s|# Wired into the systemd service PATH by the upstream module.|# Wired into the systemd service PATH by the upstream module.\n      evilMeta = with pkgs.lib; { x = 1; };|'
run_case withpkgs exempt-ok with-pkgs-lint pass '' \
  'sed:modules/nixos/services/monitor365.nix:s|# Wired into the systemd service PATH by the upstream module.|# Wired into the systemd service PATH by the upstream module.\n      evilExempt = with pkgs; [ curl ]; # with-pkgs-ok|'

# ── gatus-pattern-lint: the 4 trap classes ──
# gatus-config.nix is an auto-discovered flake-parts wrapper and IS parsed
# during checks eval (VM-test module merging) — mutations must stay valid
# nix. Each replaces a `let`-body binding line with an equivalent let
# binding carrying the trap. Anchor note: the 2026-09-15 registry migration
# rewrote gatus-config.nix and SILENTLY no-op'd the old sed anchor (the
# harness reported the lint phantom-green); the nodePort let-binding is the
# current stable anchor — refresh it if this failure class reappears.
# (Anchor rules learned 2026-09-15: it MUST be a comment INSIDE the let body
# — a definition line breaks downstream references (undefined variable), a
# header comment sits outside the attrset (syntax error).)
run_case gatus regex-chars gatus-pattern-lint fail 'regex-only chars' \
  'sed:modules/nixos/services/gatus-config.nix:s|# Smart alerting: append a PapDashboard ingest alert .type .custom.. to|evilPattern = "pat(*metric_z?)";|'
run_case gatus phantom-one gatus-pattern-lint fail 'bare pat\(\*<metric> 1\*\)' \
  'sed:modules/nixos/services/gatus-config.nix:s|# Smart alerting: append a PapDashboard ingest alert .type .custom.. to|evilPattern = "pat(*metric_z 1*)";|'
run_case gatus literal-backslash-n gatus-pattern-lint fail 'literal backslash-n' \
  'sed:modules/nixos/services/gatus-config.nix:s|# Smart alerting: append a PapDashboard ingest alert .type .custom.. to|evilPattern = "pat(*m \\\\n*)";|'
# NB (backslash accounting, the trap IS the test): the sed replacement above
# carries FOUR backslashes -> sed emits TWO into the file -> double-quoted
# nix evals them to ONE literal backslash + n = the broken runtime shape the
# trap must catch. A single file backslash would be the CORRECT form.
run_case gatus lowercase-method gatus-pattern-lint fail 'lowercase HTTP method' \
  'sed:modules/nixos/services/gatus-config.nix:s|# Smart alerting: append a PapDashboard ingest alert .type .custom.. to|evilMethod.method = "post";|'

# ── scrub-exit-contract: the freeze-7 fix must resist drift ──
# Eval-guard class (offsite-borg-positive-render shape): the guard fires as
# a throwIfNot eval error, so the FAIL marker IS the guard's own message.
run_case scrub exit-widened scrub-exit-contract fail 'SuccessExitStatus != \[ 1 \]' \
  'sed:platforms/nixos/system/snapshots.nix:s|SuccessExitStatus = \[ 1 \];|SuccessExitStatus = [ 1 3 ];|'
run_case scrub catchup-restored scrub-exit-contract fail 'Persistent must be false' \
  'sed:platforms/nixos/system/snapshots.nix:s|Persistent = lib.mkForce false;|Persistent = lib.mkForce true;|'

# ── snapshots timer contract: the 2026-11-29 shallow-merge regression (freeze #67) ──
# Assertion class: both fire in the evo-x2 toplevel eval itself, so no deploy can
# carry a dropped timer or a catch-up scrub timer. The flake-check contract
# above was already red when the 2026-11-29 13:45 deploy went through.
eval_case scrub declared-timer-dropped fail 'timers this module declares are missing from the evaluated' \
  'sed:platforms/nixos/system/snapshots.nix:s|timers.root-prune-guard = {|timers.root-prune-guard-disabled = {|'
eval_case scrub scrub-persistent-restored fail 'the scrub timer must stay Persistent=false' \
  'sed:platforms/nixos/system/snapshots.nix:s|Persistent = lib.mkForce false;|Persistent = lib.mkForce true;|'

# ── bridge-exit-contract: the 2026-10-07 deploy-exit-4 fix must resist drift ──
# Eval-guard class (scrub-exit-contract shape): the guard fires as a throwIfNot
# eval error, so the FAIL marker IS the guard's own message. fastflowlm@ is
# enumerated in the check; llama-vlm-<name>@ is DERIVED from the module's
# servers attrset — one widening mutation per leg proves both paths.
run_case bridge fastflowlm-widened bridge-exit-contract fail 'SuccessExitStatus != \[ 143 \]' \
  'sed:modules/nixos/services/fastflowlm.nix:s|SuccessExitStatus = \[ 143 \];|SuccessExitStatus = [ 143 1 ];|'
run_case bridge vlm-widened bridge-exit-contract fail 'SuccessExitStatus != \[ 143 \]' \
  'sed:modules/nixos/services/llama-vlm.nix:s|SuccessExitStatus = \[ 143 \];|SuccessExitStatus = [ 143 1 ];|'
# Absent-list variant (2026-10-08): the queue contract said "widened OR absent
# must fail" — deleting the line leaves valid nix (empty line inside the
# attrset) so the eval GUARD fires, not a syntax accident; the merged default
# ([ ]) != [ 143 ] produces the same marker as the widened case.
run_case bridge fastflowlm-absent bridge-exit-contract fail 'SuccessExitStatus != \[ 143 \]' \
  'sed:modules/nixos/services/fastflowlm.nix:s|SuccessExitStatus = \[ 143 \];||'

# ── module-shape-lint: wrapper renamed away from the filename ──
# (A bare module ALSO breaks flake eval with a worse message — renaming the
# wrapper key keeps eval valid so the LINT is what fires.)
run_case shape renamed-wrapper module-shape-lint fail 'does not declare flake\.nixosModules' \
  'sed:modules/nixos/services/caddy.nix:s|flake\.nixosModules\.caddy|flake.nixosModules.caddy-mutant|'

# ── binary-coverage-lint: awk usage without a provider ──
# (_-prefixed = skipped by module auto-discovery, so eval never sees it; the
# scanner walks modules/ regardless — exactly the gap this lint guards.)
run_case coverage awk-without-gawk binary-coverage-lint fail "execs 'awk'" \
  "append:modules/nixos/services/_evil-coverage-fixture.nix:{ config, ... }: { systemd.services.evil.serviceConfig.ExecStart = \"/bin/sh -c 'df | awk NR==1'\"; }"

# ── gitleaks-coverage-selftest: the coverage claims are live invariants ──
# The selftest scans tests/fixtures/gitleaks/ against the real repo config.
# Mutations must produce shapes NO default rule catches (generic-api-key
# masks single-rule drift on high-entropy values — proven by the first
# harness run), so drift mutations also collapse entropy; the corrupt
# mutation swaps in a genuinely detectable token shape.
# Fixture mutations operate on the @HEX40@ TEMPLATE form (2026-09-15: the
# literal token shapes moved to templates — GitHub push protection
# pattern-matches raw blobs and ignores gitleaks allowlists, so no
# rule-matching literal may be tracked; scripts/audit-push-protection-literals.sh
# rejects them). Mutations run BEFORE the check's template expansion.
run_case gitleaks square-fixture-drift gitleaks-coverage-selftest fail 'did NOT detect' \
  'sed:tests/fixtures/gitleaks/positive-square.txt:s|sq0atp-@HEX40@|sq0atpX-aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa|'
run_case gitleaks sourcegraph-fixture-drift gitleaks-coverage-selftest fail 'did NOT detect' \
  'sed:tests/fixtures/gitleaks/positive-sourcegraph.txt:s|sgp_@HEX40@|sgpX_aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa|'
run_case gitleaks negative-fixture-corrupt gitleaks-coverage-selftest fail 'tripped gitleaks' \
  'sed:tests/fixtures/gitleaks/negative-bare-hex.txt:s|@HEX40@|sq0atp-@HEX40@|'

# ── dead-guard-lint: capture-then-guard under errexit ──
# The evil shape is a capture without `|| true` followed by a -z guard — the
# exact website-deploy-monitor bug. The exempt twin carries `# dead-guard-ok`
# and must stay green. _-prefixed file: skipped by module auto-discovery, so
# only the lint sees it (eval is unaffected).
run_case deadguard evil-capture-guard dead-guard-lint fail 'DEAD GUARD' \
  'append:modules/nixos/services/_evil-dead-guard.nix:x=$(curl --silent http://x.example)' \
  'append:modules/nixos/services/_evil-dead-guard.nix:if [ -z "$x" ]; then exit 0; fi'
run_case deadguard exempt-capture-guard dead-guard-lint pass 'never-match-marker' \
  'append:modules/nixos/services/_evil-dead-guard.nix:x=$(curl --silent http://x.example) # dead-guard-ok' \
  'append:modules/nixos/services/_evil-dead-guard.nix:if [ -z "$x" ]; then exit 0; fi'

# ── mount-gating-audit leg 2: dash-prefixed path under a declared mount ──
# The `-` prefix tolerates ENOENT only; under a FAILED mount the path
# resolves ENODEV and kills the WHOLE unit with 226/NAMESPACE (the
# 2026-11-03 buildcache-gc class: two days of dead GC via
# `-~/tmp/go-lint`). The mutation re-adds exactly that shape to the gc
# unit, anchored on a line that exists in the live ReadWritePaths list.
eval_case dashmount dash-path-under-mount fail 'dash-prefixed \(`-`\) path under a declared mount point' \
  'sed:modules/nixos/services/buildcache.nix:s|^\( *"\${homeDir}/\.cache/pnpm"\)$|\1\n                "-/mnt/buildcache/probe-dir"|'

# ── memory-watermark-audit: the llama-chat 410M throttle trap ──
# Assertion audit, no check derivation — enforced through the toplevel eval.
# The mutation recreates the 2026-10-08 shape in FINAL-config terms: an
# explicit sub-watermark riding an outside ceiling. The audit reads the
# merged unit (not the call site), so ANY author-divergence shape must fire.
eval_case memory llama-chat-trap fail 'memory-watermark-audit' \
  'sed:modules/nixos/services/llama-chat.nix:s|(harden { MemoryMax = cfg.memoryMax; })|{ MemoryMax = cfg.memoryMax; MemoryHigh = "4G"; }|'

# HM scope of the same audit: it also reads
# config.home-manager.users.*.systemd.user.services (Service accessor).
# Inject an incoherent pair into the REAL HM config; the toplevel eval
# must throw with the same marker — proves the HM leg actually fires
# (zero live HM memory knobs, so a mutation is the only way to exercise it).
eval_case memory hm-user-trap fail 'memory-watermark-audit' \
  'sed:platforms/nixos/users/home.nix:s|systemd.user.services.go-cqrs-nightly-bench = {|systemd.user.services.go-cqrs-nightly-bench.Service = { MemoryMax = "1G"; MemoryHigh = "1M"; }; systemd.user.services.go-cqrs-nightly-bench = {|'

# ── flake-input-pin-audit: hardcoded version pins in input URLs ──
# Eval guard in flake.nix allEvalGuards (no check derivation) — the
# toplevel eval IS the enforcement surface. Each mutation pins BOTH the
# declaration and the matching lock original: an original/declaration
# mismatch would force a re-resolution (network) and the resulting eval
# error would be an accident-catch, not the audit firing.
# Leg 1: incident shape of the 2026-10-14 rollback-pin class — a clean
# ?ref=master input flips to a 40-hex path rev.
eval_case inputpin sha-path-pin fail 'go-taskqueue: hard REV pin' \
  'sed:flake.nix:s|github:LarsArtmann/go-taskqueue?ref=master|github:LarsArtmann/go-taskqueue/aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa|' \
  'jq:flake.lock:.nodes["go-taskqueue"].original = {"owner":"LarsArtmann","repo":"go-taskqueue","rev":"aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa","type":"github"}'
# Leg 2: the lift-forcing teeth — a TAG-PINNED allowlisted input (qmd) is
# lifted in BOTH surfaces while its allowlist row remains; the stale row
# must fail eval (never let the allowlist rot silently). Anchor note: the
# original bank-sync anchor died 2026-10-16 when that pin was lifted
# FOR REAL (the case's own subject) — qmd is the current stable tag pin;
# refresh the anchor if this failure class reappears.
eval_case inputpin lifted-pin-stale-allowlist fail 'matches no live pin' \
  'sed:flake.nix:s|github:tobi/qmd/v2.9.0|github:tobi/qmd|' \
  'jq:flake.lock:.nodes["qmd"].original = {"owner":"tobi","repo":"qmd","type":"github"}'
# Leg 3: owner-repo doctrine (user directive 2026-11-14) — a LarsArtmann/*
# input pinned at a 40-hex rev must fail with the doctrine marker. The
# ownerPinViolations path sits OUTSIDE the allowlist filter, so even a
# row in lib/flake-input-pin-audit.nix could not register this class
# (structuring an allowlisted variant here would need lib surgery; the
# code path makes it structurally impossible — enforced, not just tested).
eval_case inputpin owner-repo-pin-refused fail 'LarsArtmann inputs are NEVER pinned' \
  'sed:flake.nix:s|url = "github:LarsArtmann/go-paperless";|url = "github:LarsArtmann/go-paperless/bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb";|' \
  'jq:flake.lock:.nodes["go-paperless"].original = {"owner":"LarsArtmann","repo":"go-paperless","rev":"bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb","type":"github"}'

# ── papdashboard tile-icon gates: the 2026-10-17 "logos went dark" class ──
# The module ships two gates; each leg mutates ONE tile icon in the
# built-in group defaults and proves the matching gate fires. Anchor note
# (2026-10-29): the original anchor was `"pocket-id.png"`; the tile moved to
# the integration registry (pocket-id.nix), which silently turned BOTH legs
# into no-ops — the harness's own NO-OP detector caught it. The Caddy tile
# is the current first in-module icon; refresh this anchor if it moves too.
# Gate 1 (FORM, eval assertion): a legacy homepage-era mdi-* name must
# throw the assertion that names the tile — the exact shape that survived
# the 2026-09-18 homepage merge unnoticed.
eval_case tileicons legacy-mdi-icon fail 'tile icon\(s\) must be a dashboard-icons pack file name' \
  'sed:modules/nixos/services/papdashboard.nix:s|"caddy.png"|"mdi-sitemap"|'
# Gate 2 (EXISTS, build gate): a FORM-VALID name the pack does not carry
# must pass the eval and fail the dashboardIcons copy — realized through
# PAP_ICONS_DIR's string context (the unit-env reference that makes the
# gate unskippable on a real deploy).
build_case tileicons pack-missing-icon 'config.systemd.services.papdashboard.environment.PAP_ICONS_DIR' fail "is not in the dashboard-icons pack" \
  'sed:modules/nixos/services/papdashboard.nix:s|"caddy.png"|"caddy-not-in-any-pack.png"|'

# ── integration tile-coverage audits: the 2026-10-25 class ──
# The 2026-09 homepage→PapDashboard merge silently DROPPED tiles (forgejo's
# comment claimed it "stays static in homepage.nix" — a deleted file;
# paperless + immich never carried one). integration.nix now enforces:
# web-facing (subdomain'd) entries MUST tile (hard assertion), and registry
# tiles without icons WARN (owner directive 2026-10-25: cosmetic gap, warn
# don't fail — §16 pre-deploy remains the hard monogram block), and the
# noDashboardTile opt-out must not coexist with a tile (hard assertion).
# All legs mutate miniflux.nix (a real subdomain'd entry).
# Leg 1: strip the whole homepage block → coverage assertion names miniflux.
eval_case tilecoverage tile-stripped fail 'without a dashboard tile' \
  'sed:modules/nixos/services/miniflux.nix:/^            homepage = {$/,/^            };$/d'
# Leg 2: strip only the icon line → eval stays GREEN with the warning.
warn_case tilecoverage icon-stripped 'without an icon (rendering monogram fallback)' \
  'sed:modules/nixos/services/miniflux.nix:s|^              icon = "miniflux.png";$|              # icon stripped|'
# Leg 3: opt-out + tile contradiction (2026-10-25 §f.6) — the flag is only
# consulted when homepage == null, so an entry carrying both must fail eval
# instead of silently rendering the tile beside a "no tile" justification.
eval_case tilecoverage optout-with-tile fail 'noDashboardTile = true AND a homepage tile' \
  'sed:modules/nixos/services/miniflux.nix:s|^            monitored = true;$|            monitored = true;\n            noDashboardTile = true;|'

# ── integration iconFile fan-out: the 2026-11-26 wiring ──
# homepage.iconFile was documented from 2026-10 but consumed nowhere; the
# registry now copies it into the icon pack under the tile's own icon name.
# Controls: a mark under its pack-style name stays green, and so do two
# tiles shipping the SAME file under one name. The legs mutate miniflux.nix
# (plus emeet-pixyd.nix for the shared name) with REAL repo files as the
# marks (a missing path would trip an eval error, which the harness rightly
# refuses to count as the audit firing). The null-icon leg pins the fan-out
# filter: copying the mark before the assertion runs aborted eval with a

# journal-glob-lint: a journalctl unit glob reads the journal for a minute or
# more on every call and returns nothing inside a sandboxed unit (both llama
# idle checks, 2026-11-26).
run_case journalglob glob-separated journal-glob-lint fail 'JOURNAL GLOB' \
  "append:modules/nixos/services/_evil-journal-glob.nix:  x=\$(journalctl -u 'llama-chat@*.service' --since \"1h ago\" -n 1)"
run_case journalglob glob-attached journal-glob-lint fail 'JOURNAL GLOB' \
  "append:scripts/lib/_evil-journal-glob.sh:lines=\$(journalctl --unit='llama-vlm-cap@*' -n 1)"
run_case journalglob glob-attached-short journal-glob-lint fail 'JOURNAL GLOB' \
  "append:scripts/lib/_evil-journal-glob.sh:lines=\$(journalctl -u'llama-vlm-cap@?service' -n 1)"
run_case journalglob hint-in-message journal-glob-lint pass 'JOURNAL GLOB' \
  "append:scripts/lib/_evil-journal-glob.sh:report_fail \"probe unreachable (journalctl -u 'x*' -n 50)\""
run_case journalglob exempt-line journal-glob-lint pass 'JOURNAL GLOB' \
  "append:scripts/lib/_evil-journal-glob.sh:journalctl -u 'x*' -n 1 # journal-glob-ok"
run_case journalglob exact-unit journal-glob-lint pass 'JOURNAL GLOB' \
  "append:scripts/lib/_evil-journal-glob.sh:journalctl -u llama-chat.service -n 1"
run_case journalglob quoted-command journal-glob-lint fail 'JOURNAL GLOB' \
  'append:scripts/lib/_evil-journal-glob.sh:out=$(bash -c "journalctl -u '"'"'x*'"'"' -n 1")'

# ── pathcoercion: the 2026-12-07 eval crash of the four nameHasSuffix lints ──
# lib.hasSuffix measures its second argument with builtins.stringLength, and a
# PATH value coerced to a string is copied to the store under its basename.
# When the darwin sublime-text assets landed ("Default (OSX).sublime-keymap"),
# every lint in flake/parts/checks/lint-static.nix that filters its file list
# with nameHasSuffix died at EVAL: each `nix flake check`, every pre-commit
# check leg and every deploy. The helper now matches on builtins.baseNameOf
# (no copy). Each leg reverts the helper on the copy and expects the check's
# own eval to crash naming the asset. That eval error IS the subject of this
# group: the one place the harness counts it as the lint firing.
run_case pathcoercion with-pkgs with-pkgs-lint fail \
  'is not a valid store path: name .Default \(OSX\)\.sublime-keymap. contains illegal character . .' \
  'sed:flake/parts/checks/lint-static.nix:s/lib\.hasSuffix suffix (builtins\.baseNameOf f)/lib.hasSuffix suffix f/'
run_case pathcoercion dead-guard dead-guard-lint fail \
  'is not a valid store path: name .Default \(OSX\)\.sublime-keymap. contains illegal character . .' \
  'sed:flake/parts/checks/lint-static.nix:s/lib\.hasSuffix suffix (builtins\.baseNameOf f)/lib.hasSuffix suffix f/'
run_case pathcoercion journal-glob journal-glob-lint fail \
  'is not a valid store path: name .Default \(OSX\)\.sublime-keymap. contains illegal character . .' \
  'sed:flake/parts/checks/lint-static.nix:s/lib\.hasSuffix suffix (builtins\.baseNameOf f)/lib.hasSuffix suffix f/'
# gatus-pattern-lint walks modules/nixos only, where no tracked basename
# carries a character the store cannot name today, so a bare revert stays
# GREEN there (live 2026-12-07: rc=0 in 8 s). The second mutation plants the
# first such asset in the walked tree (a non-.nix file, a space in its name);
# the control after it proves the same file is harmless beside the fixed
# helper, so the crash is the revert's and nothing else's.
run_case pathcoercion gatus-pattern gatus-pattern-lint fail \
  'is not a valid store path: name .zz-pathcoercion \(negative test fixture\)\.txt. contains illegal character . .' \
  'sed:flake/parts/checks/lint-static.nix:s/lib\.hasSuffix suffix (builtins\.baseNameOf f)/lib.hasSuffix suffix f/' \
  'append:modules/nixos/zz-pathcoercion (negative test fixture).txt:created by harness'
run_case pathcoercion gatus-fixture-control gatus-pattern-lint pass '' \
  'append:modules/nixos/zz-pathcoercion (negative test fixture).txt:created by harness'

# ── aimodels: services.ai-models.paths is read-only by construction ──
# ai-models.nix derives every AI directory from baseDir and creates each
# one with a tmpfiles rule built from paths' own values, so `paths` is
# declared readOnly with a default. The module system counts that default
# as the first definition, and a second one throws at eval
# (lib/modules.nix throwReadOnly): the module's guarantee that no consumer
# can be pointed at a directory its tmpfiles rules do not create. The leg
# adds exactly that consumer beside the line that enables the module on
# evo-x2; the comment-only leg is the control. Both ride the full toplevel
# eval, the same one every deploy build runs. The throw names the option
# itself (`services.ai-models.paths', never the `gguf' leaf) and lists the
# module default beside the consumer's definition.
eval_case aimodels gguf-overridden fail 'The option .services\.ai-models\.paths. is read-only, but it.s set multiple times' \
  'sed:platforms/nixos/system/configuration.nix:s|^      ai-models.enable = true;$|      ai-models.enable = true;\n      ai-models.paths.gguf = "/tmp/not-created";|'
eval_case aimodels comment-control pass '' \
  'append:platforms/nixos/system/configuration.nix:# aimodels control'

# ── catalog: the second catalog cross-check warning (catalog.nix, 2026-12-07) ──
# An ENABLED integration entry that serves a subdomain while its same-name
# catalog entry says subdomain = null is the shape that let ai-meter.home.lan
# exist while the catalog, the source of the derived DNS records, said "no
# DNS presence". catalog.nix warns on it, and a warning-class gate that goes
# quiet is invisible: the leg puts the shape back on ai-meter and the
# warnings list must carry the message naming it, the toplevel eval staying
# green. The warning is absent on the pristine eval (2026-12-07), so the
# mutation is the only thing that makes it appear; the older ADR-008 warning
# ("integration subdomain(s) without catalog entries") fires beside it either
# way, hence the marker is the new message's own clause. Anchor note: the sed
# is bound to the 12-space line of the catalog `imports` block; the
# integration entry carries the same text two spaces deeper. The comment-only
# leg is the control.
warn_case catalog ai-meter-silent 'same-name catalog entry declares subdomain = null; the derived DNS records and every other catalog consumer omit the service: ai-meter (' \
  'sed:modules/nixos/services/ai-meter.nix:s|^            subdomain = "ai-meter";$|            subdomain = null;|'
eval_case catalog comment-control pass '' \
  'append:modules/nixos/services/ai-meter.nix:# catalog control'

# bare "expected a string but found null" that named no entry (2026-11-26).
eval_case iconfile mark-under-own-name pass - \
  'sed:modules/nixos/services/miniflux.nix:s|^              icon = "miniflux.png";$|              icon = "miniflux.png";\n              iconFile = ../../../assets/monitor365-logo.svg;|'
eval_case iconfile mark-without-icon-name fail 'homepage.iconFile without a pack-style homepage.icon' \
  'sed:modules/nixos/services/miniflux.nix:s|^              icon = "miniflux.png";$|              iconFile = ../../../assets/monitor365-logo.svg;|'
eval_case iconfile mark-under-url-icon fail 'homepage.iconFile without a pack-style homepage.icon' \
  'sed:modules/nixos/services/miniflux.nix:s|^              icon = "miniflux.png";$|              icon = "https://example.invalid/miniflux.svg";\n              iconFile = ../../../assets/monitor365-logo.svg;|'
eval_case iconfile two-marks-one-name fail 'share an icon name while shipping different iconFile marks' \
  'sed:modules/nixos/services/miniflux.nix:s|^              icon = "miniflux.png";$|              icon = "miniflux.png";\n              iconFile = ../../../assets/monitor365-logo.svg;|' \
  'sed:modules/nixos/services/emeet-pixyd.nix:s|^              icon = "camera-ui.png";$|              icon = "miniflux.png";\n              iconFile = ../../../assets/immich-logo.svg;|'
eval_case iconfile same-mark-shared pass - \
  'sed:modules/nixos/services/miniflux.nix:s|^              icon = "miniflux.png";$|              icon = "miniflux.png";\n              iconFile = ../../../assets/monitor365-logo.svg;|' \
  'sed:modules/nixos/services/emeet-pixyd.nix:s|^              icon = "camera-ui.png";$|              icon = "miniflux.png";\n              iconFile = ../../../assets/monitor365-logo.svg;|'

# ── integration tcp-check conditions: the 2026-11-15 Immich ML chronic-red class ──
# tcp:// probes never see an HTTP status; the registry's [STATUS] == 200
# conditions default therefore fails on EVERY result — the media-atlas
# Immich ML dependency check sat at 0/100 results for its whole life while
# the port answered CONNECTED all along (integration.nix eval gate now
# enforces the Mail Relay pattern). Leg: strip the explicit [CONNECTED]
# condition from the (18-space-indented) media-atlas check — mail-relay's
# 16-space line must survive — and the eval gate must name the entry.
eval_case tcpcheck connected-stripped fail 'tcp:// checks must carry explicit' \
  'sed:modules/nixos/services/media-atlas.nix:/^                  conditions = \[ "\[CONNECTED\] == true" \];$/d'

# ── integration forward-auth doctrine: one auth layer per subdomain
# (integration.nix, 2026-12-10) ──
# An entry that registers a Pocket ID client signs users in itself, so a
# `protected` vHost puts oauth2-proxy in front of the app's own login — two
# gates on one subdomain (immich and reports-system sat there until the
# owner ruled the gateway off native-OIDC apps, 2026-12-10). integration.nix
# asserts the pair apart. The leg puts a real native-OIDC entry (immich) back
# behind `protected`; the eval must name the assertion.
eval_case authlayer native-oidc-reprotected fail 'register a native OIDC client \(oidc\) behind vHost.layer = "protected"' \
  'sed:modules/nixos/services/immich.nix:s|^            vHost.layer = "plain";$|            vHost.layer = "protected";|'

# ── integration root redirect: a page the entry's own vHost serves
# (integration.nix, 2026-12-31) ──
# vHost.rootRedirect sends a vHost's root to a page on the same host (an
# API-only backend has no page at /). The registry refuses a target anywhere
# else — another host would turn every root into an open redirector — the
# slash alone (a loop), a token-breaking character, a static root and layer
# "none" (no vHost answers it). Each leg puts one refused form on the live
# paperless-facts entry; the eval must name the assertion. The layer-"none"
# leg is the isolated one: no other registry assertion reads that pair.
eval_case rootredirect off-origin fail 'vHost.rootRedirect must be a same-origin path' \
  'sed:modules/nixos/services/paperless-facts.nix:s|^              vHost.rootRedirect = "/api/census?format=text";$|              vHost.rootRedirect = "https://elsewhere.invalid/census";|'
eval_case rootredirect slash-alone fail 'vHost.rootRedirect must be a same-origin path' \
  'sed:modules/nixos/services/paperless-facts.nix:s|^              vHost.rootRedirect = "/api/census?format=text";$|              vHost.rootRedirect = "/";|'
eval_case rootredirect token-break fail 'vHost.rootRedirect must be a same-origin path' \
  'sed:modules/nixos/services/paperless-facts.nix:s|^              vHost.rootRedirect = "/api/census?format=text";$|              vHost.rootRedirect = "/api/census?format=text x";|'
eval_case rootredirect on-layer-none fail 'vHost.rootRedirect must be a same-origin path' \
  'sed:modules/nixos/services/paperless-facts.nix:s|^              vHost.layer = "protected";$|              vHost.layer = "none";|'

# ── hot-user-caches ⇄ disko cross-guard (2026-10-27 plan S20) ──
# A cache entry whose subvol is missing from the disko geometry would mount
# fine TODAY and strand the automount at the next Samsung re-provision —
# exactly the doctrine-“missing subvol = boot-time mount failure” class the
# hot-user-caches header warns about. Removing the /users/lars/tmp
# declaration must fail eval naming the tmp entry.
eval_case usertmpguard tmp-subvol-undeclared fail 'is not declared in disko/samsung-tlc.nix' \
  'sed:disko/samsung-tlc.nix:/^              "\/users\/lars\/tmp" = {$/,/^              };$/d'

# ── mount-boot-safety-audit (2026-12-01): every non-boot-critical mount is
# boot-optional (`nofail`). The motivating bug is the nine emergency-mode
# boots of 2026-11-30/12-01 on evo-x2: a non-nofail automount at
# /home/lars/.cache/go-build refused to start (an HM symlink sat at the
# path) and, being Requires=local-fs.target, took local-fs.target down:
# emergency.target instead of the Desktop.
# Leg 1 drops the `nofail` of every 8-space-indicated mount in snapshots.nix
# (@cache-home, /mnt/btrfs-root, the hermes home). Leg 2 is the exact hole
# the pre-deploy "mount safety" check had: `noauto` + `x-systemd.automount`
# WITHOUT `nofail` (the generated automount is still Required by
# local-fs.target). Leg 3 bypasses the mkFilesystem default by declaring a
# cache mount bootCritical. Leg 4 is the comment immunity control.
eval_case mountnofail nofail-dropped fail 'mount-boot-safety-audit: non-boot-critical fileSystems entry without' \
  'sed:platforms/nixos/system/snapshots.nix:/^        "nofail"$/d'
eval_case mountnofail noauto-automount-hole fail 'mount-boot-safety-audit' \
  'sed:platforms/nixos/system/snapshots.nix:/^        # nofail: boot-optional like cacheFileSystems above.$/{n;s/^        "nofail"$/        "x-systemd.device-timeout=5s"/}'
eval_case mountnofail boot-critical-misuse fail 'mount-boot-safety-audit' \
  'sed:modules/nixos/services/hot-user-caches.nix:s|^            inherit (cfg) device;$|            inherit (cfg) device;\n            bootCritical = true;|'
eval_case mountnofail comment-control pass '' \
  'append:platforms/nixos/system/snapshots.nix:# negative-test immunity control'

# ── home.nix: mount point vs HM buildcache symlink (2026-12-01) ──
# The other half of the nine emergency-mode boots: home.nix symlinks
# ~/.cache/{go-build,go-mod,golangci-lint} into /mnt/buildcache, and a
# fileSystems entry at (or below) one of those paths cannot coexist with it
# (systemd refuses an automount on a symlinked path; the deployed
# generations 1034-1036 still carried the retired go-cache mounts). The
# mutation re-adds the 2026-11-05 go-build entry to hot-user-caches: the
# toplevel eval must throw the collision. (The module's own disko cross-guard
# fires beside it, which is fine: this leg greps for the collision marker.)
eval_case hmsymlinkmount go-build-mount-readded fail 'shares its path with \(or sits below\) the home.nix buildcache symlink' \
  'sed:modules/nixos/services/hot-user-caches.nix:s|^\(            # ~/tmp (2026-10-26): agent scratch.*\)$|            go-build = {\n              subvol = "users/${primaryUser}/cache/go-build";\n              mountPoint = "/home/${primaryUser}/.cache/go-build";\n            };\n\1|'
eval_case hmsymlinkmount comment-control pass '' \
  'append:platforms/nixos/users/home.nix:# negative-test immunity control'

# ── browser policy shape audits: the 2026-12-06 class ──
# Two policies Helium reads from /etc/chromium/policies/managed/ were
# rendered for weeks in a shape Chromium 158 silently refuses. The
# KeePassXC-Browser passkey policy sat under a "policy" key, which the
# config-directory loader drops as one bogus policy
# (ConfigDirPolicyLoader::Merge3rdPartyPolicy reads every entry under
# "3rdparty".extensions.<id> as a policy itself). The Local Network Access
# override for the dnsblockd block IP was the bare "<ip>=public", which
# reads "Value doesn't match format". browser-policies.nix and
# dnsblockd-cert-trust.nix now assert both shapes at eval time; these legs
# put each old shape back and expect the toplevel eval to throw the marker.
eval_case passkeypolicy policy-wrapper-readded fail 'browser-policy-shape: a "policy" wrapper sits under' \
  'sed:platforms/nixos/system/configuration.nix:s|"oboonakemofpalcgghocfoadofidjkkk".settings = {|"oboonakemofpalcgghocfoadofidjkkk".policy.settings = {|'
eval_case passkeypolicy comment-control pass '' \
  'append:platforms/nixos/system/configuration.nix:# negative-test immunity control'
eval_case lnaformat bare-ip-readded fail 'dnsblockd-lna-shape: LocalNetworkAccessIpAddressSpaceOverrides entries Chromium 158 rejects' \
  'sed:platforms/nixos/system/dns-blocker-config.nix:s|"${blockIP}/32=public"|"${blockIP}=public"|'
eval_case lnaformat comment-control pass '' \
  'append:modules/nixos/services/dnsblockd-cert-trust.nix:# negative-test immunity control'

# ── browser policy guard check: legs no module assertion twins (2026-12-10) ──
# checks.x86_64-linux.browser-policy-guards reads what evo-x2 and the
# MacBook render. Its macOS parity leg and its KeePassXC ini leg have no
# twin among the module assertions, so a regression reaches only this check:
# a plist in another domain, a drifted value, the old "policy" wrapper, a
# lost or flipped vault key. The 2026-12-09 class: three toplevels evaluated
# green while the Linux ini had lost LockDatabaseScreenLock.
run_case policyguards darwin-domain-drift browser-policy-guards fail 'browser-policy-guards: the rendered browser policies are wrong' \
  'sed:platforms/darwin/programs/chrome.nix:s|heliumPolicyBundleId = "org.chromium.Chromium";|heliumPolicyBundleId = "net.imput.helium";|'
run_case policyguards darwin-value-drift browser-policy-guards fail 'browser-policy-guards: the rendered browser policies are wrong' \
  'sed:platforms/darwin/programs/chrome.nix:s|<string>\${builtins.toJSON keePassXcBrowserSettings}</string>|<string>{"passkeys":true,"passkeysFallback":false}</string>|'
run_case policyguards darwin-policy-wrapper browser-policy-guards fail 'browser-policy-guards: the rendered browser policies are wrong' \
  'sed:platforms/darwin/programs/chrome.nix:s|<key>settings</key>|<key>policy</key>|'
run_case policyguards linux-screenlock-pin-lost browser-policy-guards fail "the linux KeePassXC ini, \[Security\] lacks 'LockDatabaseScreenLock=true'" \
  'sed:platforms/common/programs/keepassxc.nix:s|LockDatabaseScreenLock = true;|LockDatabaseIdleSeconds = 3600;|'
run_case policyguards linux-idle-lock-back browser-policy-guards fail "the linux KeePassXC ini, \[Security\] lacks 'LockDatabaseIdle=false'" \
  'sed:platforms/nixos/desktop/niri-wrapped.nix:s|settings.Security.LockDatabaseIdle = false;|settings.Security.LockDatabaseIdle = true;|'
run_case policyguards darwin-idle-lock-off browser-policy-guards fail "the darwin KeePassXC ini, \[Security\] must not carry 'LockDatabaseIdle=false'" \
  'sed:platforms/common/programs/keepassxc.nix:s|LockDatabaseScreenLock = true;|LockDatabaseScreenLock = true;\n        LockDatabaseIdle = false;|'
run_case policyguards comment-control browser-policy-guards pass '' \
  'append:flake/parts/checks/browser-policy-guards.nix:# negative-test immunity control'

# ── keepassxc autostart unit: through the Wayland gate, with the vault (2026-12-15) ──
# The four home-manager assertions in platforms/nixos/desktop/niri-wrapped.nix
# reach the evo-x2 toplevel as "lars profile:" system assertions. A bare
# start (the shape until 2026-12-12) aborted with a core dump whenever the
# compositor was down and ran into the start limit on 2026-12-11; a start
# without the database path shows the welcome screen instead of the vault.
# ExecStart is ONE string (keepassxcExecStart in that file's let): three legs
# cut one word of that definition, and the last puts back the three-element
# list that shipped on 2026-12-15, when home-manager rendered one ExecStart=
# line per element and systemd refused the unit. The addresses are anchored
# on the definition line, so they cannot touch the assertions.
eval_case keepassxcunit bare-exec-start fail 'ExecStart must start through wayland-wait-gate' \
  'sed:platforms/nixos/desktop/niri-wrapped.nix:/^  keepassxcExecStart = / s|\${lib.getExe pkgs.wayland-wait-gate} ||'
eval_case keepassxcunit vault-missing fail 'ExecStart must name the vault' \
  'sed:platforms/nixos/desktop/niri-wrapped.nix:/^  keepassxcExecStart = / s| \${systemdExecArg keepassxcVault}||'
eval_case keepassxcunit keepassxc-missing fail 'ExecStart must run' \
  'sed:platforms/nixos/desktop/niri-wrapped.nix:/^  keepassxcExecStart = / s|\${lib.getExe pkgs.keepassxc} ||'
eval_case keepassxcunit list-instead-of-string fail 'ExecStart must render as ONE ExecStart= line' \
  'sed:platforms/nixos/desktop/niri-wrapped.nix:/^  keepassxcExecStart = / s|.*|  keepassxcExecStart = [ "${lib.getExe pkgs.wayland-wait-gate}" "${lib.getExe pkgs.keepassxc}" (systemdExecArg keepassxcVault) ];|'

# ── display-manager heal: the sddm PAM arg order and the follower wants (2026-12-18) ──
# The 2026-12-12 healer shipped `pam_exec.so <healBin> stdout ...`, so the
# script got `stdout` as $1 and exited 2 on every login; the assertion pins
# `stdout` first. focus-new-windows must not wants niri.service: with
# Restart=always that resurrected a headless compositor and blocked logins.
eval_case displaymanager pam-stdout-after-healer fail 'the sddm PAM rule must put `stdout` before the healer path' \
  'sed:modules/nixos/desktop/display-manager-heal.nix:/^            args = \[$/{N;N;s|"stdout"\n              healBin|healBin\n              "stdout"|}'
eval_case displaymanager focus-new-windows-wants-niri fail 'focus-new-windows.service must not wants niri.service' \
  'sed:modules/nixos/desktop/focus-new-windows.nix:/^          after = \[/s|.*|          wants = [ "niri.service" ];\n          after = [|'

# ── polkit reloads when its unit changes (2026-12-15) ──
# KeePassXC Quick Unlock's action is a policy file that the running polkitd
# reads at start and at a reload only; switch-to-configuration-ng reloads a
# changed unit only with X-ReloadIfChanged, and polkit is never restarted on
# a switch (2026-12-11: the action shipped and stayed unknown for a day). The
# assertions in modules/nixos/desktop/keepassxc-quick-unlock.nix pin the
# reload, the policy file as a trigger that changes the unit, and the absence
# of reloadTriggers beside it (nixpkgs warns on that pair).
eval_case polkitreload reload-off fail 'polkit must reload when its unit changes' \
  'sed:platforms/nixos/system/networking.nix:/^      polkit = {$/,/^      };$/ s|reloadIfChanged = true;|reloadIfChanged = false;|'
eval_case polkitreload policy-trigger-lost fail 'store path must be one of polkit' \
  'sed:modules/nixos/desktop/keepassxc-quick-unlock.nix:/^        systemd.services.polkit.restartTriggers = /d'
eval_case polkitreload reload-triggers-back fail 'must not carry reloadTriggers beside reloadIfChanged' \
  'sed:platforms/nixos/system/networking.nix:/^      polkit = {$/,/^      };$/ s|reloadTriggers = lib.mkForce \[ \];|reloadTriggers = lib.mkForce [ "probe" ];|'

# ── wayland-wait-gate: a compositor socket counts only under its runtime directory (2026-12-15) ──
# The gate that starts keepassxc.service waits for a LISTEN wayland-N socket
# under XDG_RUNTIME_DIR (find_display in pkgs/wayland-wait-gate.nix). Scenario
# 8 of its selftest plants listening sockets of that name in a subdirectory
# and in another directory and requires the gate to keep waiting; with the
# directory prefix dropped from the match, the gate admits one of them.
run_case waylandgate outside-runtime-dir wayland-wait-gate-selftest fail 'FAIL: selftest 8' \
  'sed:pkgs/wayland-wait-gate.nix:s|("^" dir "/wayland-|("wayland-|'

# ── vhost⇒registry blind-spot audit (2026-10-25 §f.3) ──
# A hand-rolled caddy vHost with no services.integration entry is
# invisible to every registry fan-out (tile/gatus/OIDC) — the class that
# kept pocket-id/openseo/taskchampion/dnsblockd off the dashboard. The
# mutation typos the alerts allowlist row (literal-only sed, no shell
# escapes): the alerts redirect vHost is suddenly covered by neither the
# allowlist nor the registry and the audit names it. The dns-local
# assertion stays quiet (alerts has a DNS entry) — single-failure
# attribution straight to THIS audit.
eval_case vhostregistry blind-vhost fail 'no services.integration entry' \
  'sed:modules/nixos/services/caddy.nix:s|^        "alerts"$|        "alerts-typo"|'

# ── ordering-cycle-audit: the deleted-start-job class (2026-10-26) ──
# Assertion audit (modules/nixos/services/ordering-cycle-audit.nix) over the
# composed systemd start graph (implicit target-membership edges + systemd's
# explicit-ordering suppression). Both legs re-introduce EXACT incident
# shapes from 2026-10-25/26; the eval must throw naming the cycle.
# Leg 1: the gitea-runner regression — flip the runner's wantedBy back to
# multi-user.target: multi-user waits runner → runner waits forgejo →
# forgejo (late-applications member) waits late-applications → waits
# multi-user. This was the ~11h-dead-runner class.
eval_case orderingcycle runner-wantedby-regression fail 'ordering-cycle-audit' \
  'sed:modules/nixos/services/forgejo.nix:s|^          wantedBy = lib.mkForce \[ "forgejo.service" \];$|          wantedBy = lib.mkForce [ "multi-user.target" ];|'
# Leg 2: the geometrikks/crowdsec regression — geometrikks back to
# multi-user membership drags the crowdsec chain (crowdsec-prereq DNS gate,
# now a late member) back into the boot transaction: cycle + boot-blocker.
eval_case orderingcycle geometrikks-multiuser-regression fail 'ordering-cycle-audit' \
  'sed:modules/nixos/services/geometrikks.nix:s|^              wantedBy = \[ "late-applications.target" \];$|              wantedBy = [ "multi-user.target" ];|'

# ── boot-contract-audit: the 2026-10-28 bless-timing armor ──
# Two assertions in platforms/nixos/system/boot.nix guard the auto-rollback
# contract: (1) NO unit may order After=boot-complete.target (an edge from a
# boot-transaction member recreates the boot-blocker class the drop-in
# removed); (2) bootCounting implies the end-of-boot drop-in. Both legs
# re-introduce the exact regression shapes.
# Leg 1: poison a unit with an after=boot-complete.target edge — the wait
# drags whatever reaches that unit out to end-of-boot (or cycles). The edge
# must be INJECTED INTO the existing after list: appending a second
# `after =` attribute is a duplicate-attr eval error, which fails the leg
# for the wrong reason (the audit never runs; live 2026-10-29).
eval_case bootcomplete after-edge-regression fail 'boot-contract-audit' \
  'sed:modules/nixos/services/geometrikks.nix:s|^                "geometrikks-oidc-env.service"$|                "geometrikks-oidc-env.service"\n                "boot-complete.target"|'
# Leg 2: delete the drop-in's ordering while keeping bootCounting on —
# silently restores the ~11s bless and the neutered rollback (the exact
# state the 2026-10-28 review found live).
eval_case bootcomplete dropin-deleted fail 'boot-contract-audit' \
  'sed:platforms/nixos/system/boot.nix:s|^      After = \[ "multi-user.target" \];$|      After = [ ];|'

# ── boot-splash contracts: the splash, the rescue shell, the kdump capture
# boot (platforms/nixos/system/boot-splash.nix) ──
# Assertion contracts (no check derivation): the toplevel eval is the
# enforcement surface. Leg 1 strips the system-side capture-boot guards: the
# kdump capture boot would start plymouth inside its 512 MiB kernel. Leg 2
# re-adds nixpkgs' unprefixed `plymouth quit --wait` in front of upstream's
# line: that form exits 1 with no daemon, and a failed ExecStartPre is a
# rescue shell that never starts (measured 2026-12-01, plymouth 26.134.222).
eval_case bootsplash guard-dropped fail 'boot-splash: a system plymouth unit lost its' \
  'sed:platforms/nixos/system/boot-splash.nix:s|^    { services = lib.genAttrs systemPlymouthUnits (_: skipInCaptureBoot); }$|    { services = { }; }|'
eval_case bootsplash unprefixed-quit-line fail 'boot-splash: rescue.service / emergency.service must run' \
  'sed:platforms/nixos/system/boot-splash.nix:s|^    serviceConfig.ExecStartPre = lib.mkForce \[$|    serviceConfig.ExecStartPre = lib.mkForce [ "/run/current-system/sw/bin/plymouth quit --wait"|'

# ── kdump-capture-path: where the capture boot saves, and that it always
# returns (modules/nixos/services/kdump-capture-path.nix, freeze #68,
# 2026-12-02) ──
# Assertion contracts: the evo-x2 toplevel eval is the enforcement surface.
# A capture boot is a boot of the BOOTING generation against the current
# disks; when its mount chain fails, emergency mode isolates the boot. Each
# leg breaks one pinned unit key of the capture-side units and must make the
# eval throw the assertion's text; the control proves the eval is green
# without a mutation.
eval_case kdumpcapture save-back-on-rescue-target fail 'kdump-capture-path: kdump-save must stay wanted by and ordered before local-fs.target' \
  'sed:modules/nixos/services/_kdump-capture-units.nix:s|wantedBy = \[ "local-fs.target" \];|wantedBy = [ "rescue.target" ];|'
eval_case kdumpcapture units-stop-on-isolate fail 'kdump-capture-path: kdump-capture-deadman must stay wanted by sysinit.target' \
  'sed:modules/nixos/services/_kdump-capture-units.nix:s|IgnoreOnIsolate = true;|IgnoreOnIsolate = false;|'
eval_case kdumpcapture capture-condition-lost fail 'kdump-capture-path: kdump-save must stay wanted by and ordered before local-fs.target' \
  'sed:modules/nixos/services/_kdump-capture-units.nix:s|ConditionPathExists = "/proc/vmcore";|ConditionPathExists = "/proc/vmcore2";|'
# The capture boot archives pstore before the save: drop the ordering and
# the records may never reach the dump (VM runs 13-19, 2026-12-03).
eval_case kdumpcapture save-races-pstore fail 'kdump-capture-path: kdump-save must stay wanted by and ordered before local-fs.target, after systemd-remount-fs.service and systemd-pstore.service' \
  'sed:modules/nixos/services/_kdump-capture-units.nix:s|"systemd-pstore.service"$|"systemd-tmpfiles-setup.service"|'
eval_case kdumpcapture comment-control pass '' \
  'sed:modules/nixos/services/_kdump-capture-units.nix:s|# kdump-retention above bounds what lands here.|# kdump-retention above bounds what lands here (control).|'

# ── pastebot-parity-audit: the clipboard/snippets picker surface ──
# Assertion audit (modules/nixos/desktop/pastebot-parity-audit.nix) — the
# enforcement surface is the toplevel eval. Legs mirror the real regression
# classes: bind KEY lost (both clipboard entrypoints), bind REPOINTED (key
# present, command drifted — subtler than absence), plugin registration
# dropped, and the manifest-id/registration-key coupling DMS needs to write
# its enabled flag.
# Leg 1: rename the snippets bind key — the picker entrypoint vanishes.
eval_case pastebot bind-key-lost fail 'pastebot-parity-audit: niri bind' \
  'sed:platforms/nixos/desktop/niri-wrapped.nix:s|"Mod+Shift+C".action.spawn = \[|"Mod+Shift+X".action.spawn = [|'
# Leg 2: keep the key, repoint the spawn at the calculator trigger —
# presence-only guards would pass; the audit compares the argv against the
# trigger the snippets plugin's OWN plugin.json declares.
eval_case pastebot bind-repointed fail 'pastebot-parity-audit: niri bind' \
  'sed:platforms/nixos/desktop/niri-wrapped.nix:s|^            ":s"$|            "="|'
# Leg 3: disable the dms-paste module (the home module registers the
# plugin) — the ':s' trigger dies while the Mod+Shift+C bind still points
# at it; only the plugin assertion catches this shape.
eval_case pastebot plugin-dropped fail 'pastebot-parity-audit: the .paste-snippets. DMS launcher plugin is not' \
  'sed:platforms/nixos/desktop/quickshell.nix:s|programs.dms-paste.enable = true;|programs.dms-paste.enable = false;|'
# Leg 4: drop the SECOND clipboard entrypoint (Alt+C) — the primary bind is
# untouched, so only a per-bind pin notices that one way into the picker died.
eval_case pastebot altc-key-lost fail 'pastebot-parity-audit: niri bind' \
  'sed:platforms/nixos/desktop/niri-wrapped.nix:s|"Alt+C".action.spawn = \[|"Alt+B".action.spawn = [|'
# Leg 5: keep the registration key but repoint its src at another plugin's
# source — the plugin is still registered, so a presence-only guard passes,
# while DMS would key the enabled flag by the OTHER manifest's id and never
# enable it. This leg proves the audit reads the registered manifest (id +
# trigger) instead of trusting the key or a literal.
eval_case pastebot plugin-src-repointed fail 'plugin.json declares id' \
  'sed:platforms/nixos/desktop/quickshell.nix:s|programs.dms-paste.enable = true;|programs.dms-paste.enable = true;\n    programs.dank-material-shell.plugins.paste-snippets.src = lib.mkForce ../../../pkgs/dms-plugins/systemnix-camera;|'

# ── boot-mirror-path-trigger: the 2026-10-17 gen-922 stale-boot class ──
# MOVED 2026-11-12 to the collection repo (tests/negative/run.sh, group
# `bootmirror`): the module source these legs mutated was delegated to
# inputs.nixos-modules (nixosModules.boot-mirror), so sed mutations can no
# longer reach it from THIS tree — a no-op mutation here is a phantom leg.
# The CHECK (selftests.nix boot-mirror-path-trigger) stays SystemNix-side:
# it evals the HOST config through the delegation, so a collection
# regression cannot slip past this lock unnoticed. The fail-on-bug-shape
# legs live with the module now.

say ""

# ── systemd-shape-audit class 7: unbounded boot-blocking oneshots ──
# The 2026-10-17 infinite-boot class (netbird-evox2-login held the boot
# transaction 55+ min). Mutation: rename a bounds-module list entry so a
# foreign-rendered unit (cpufreq) loses its floor — the audit must throw.
# The serviceOneshotDefaults mkDefault floor's own coverage is pinned by
# the ~25 helper-using units that would fire the same assertion if the
# lib default were dropped (any one of them suffices as the marker).
eval_case shapeaudit oneshot-unbounded fail 'boot-blocking Type=oneshot unit\(s\) with unbounded TimeoutStartSec' \
  'sed:modules/nixos/services/boot-oneshot-bounds.nix:s|      "cpufreq"|      "cpufreq-renamed"|'
# ── systemd-shape-audit class 8: OnFailure nested inside serviceConfig ──
# The visionreviewd no-op class (journal-proven "Unknown key 'OnFailure' in
# section [Service], ignoring" every boot, 2026-10-17). Mutation: push the
# landed unit-level onFailure back into serviceConfig — the audit must throw.
eval_case shapeaudit onfailure-in-serviceconfig fail 'OnFailure nested inside serviceConfig' \
  'sed:modules/nixos/services/visionreviewd.nix:s|systemd.services.visionreviewd.onFailure = onFailure;|systemd.services.visionreviewd.serviceConfig.OnFailure = onFailure;|'
# ── systemd-shape-audit class 9: [Service]-section keys inside unitConfig ──
# The nsfw-classifier class (switch-journal-proven "Unknown key
# 'TimeoutStartSec' in section [Unit], ignoring", 2026-11-05). Mutation:
# inject a [Service]-section key into a unitConfig that (a) exists on the
# eval host and (b) has no upstream null-clearing — the historical fixture
# unit went dark twice (unitConfig.TimeoutStartSec null-cleared by the
# 2026-11-08 upstream serviceConfig fix, then the whole module disabled in
# configuration.nix), both times turning the mutation into a silent
# no-op. btrbk-projects is plain-freeform and always armed on evo-x2. The
# brace is a bracket class: GNU sed 4.10 rejects `\{` as "Unmatched \{", and
# the leg read as a harness bug until 2026-12-16.
eval_case shapeaudit service-key-in-unitconfig fail '\[Service\]-section key\(s\) nested inside unitConfig' \
  'sed:platforms/nixos/system/snapshots.nix:s|^      btrbk-projects = lib.mkIf projectsSubvolArmed [{]$|      btrbk-projects = lib.mkIf projectsSubvolArmed {\n        unitConfig.TimeoutStartSec = "10min";|'
# ── systemd-shape-audit class 10: is-active probes vs oneshot units ──
# The scrub-guard false-red lesson (2026-08-31) + the guard churn-rearm
# dead-on-arrival lesson (2026-10-11): is-active reads "inactive" for a
# Type=oneshot unit without RemainAfterExit the moment its start job
# finishes — ran-fine, failed, and never-ran are indistinguishable.
# Mutation: repoint the monitor365 agent-watchdog + graphical-restart
# probes (legitimately aimed at the long-running agent) at the pool-copy
# ONESHOT — the audit must throw naming prober → target for both.
eval_case shapeaudit isactive-oneshot-probe fail 'is-active` probe\(s\) against Type=oneshot' \
  'sed:modules/nixos/services/monitor365.nix:s|is-active --quiet monitor365.service|is-active --quiet monitor365-pool-copy.service|'

# ── systemd-shape-audit class 12 (host side): several ExecStart= lines on a unit that is not oneshot ──
# One ExecStart= line is rendered per list element and systemd takes the LAST
# line as the command: keepassxc.service shipped with three on 2026-12-15 and
# systemd refused it (bad-setting). Leg 1 breaks a home-manager user unit, leg
# 2 a system unit; the [ "" "one line" ] reset idiom stays allowed. The
# patterns spell $ and { as bracket classes: escaped forms are ambiguous here.
eval_case shapeaudit user-unit-list-exec-start fail 'ExecStart of home-manager' \
  'sed:platforms/nixos/desktop/niri-wrapped.nix:/^  keepassxcExecStart = / s|.*|  keepassxcExecStart = [ "${lib.getExe pkgs.wayland-wait-gate}" "${lib.getExe pkgs.keepassxc}" (systemdExecArg keepassxcVault) ];|'
eval_case shapeaudit system-unit-list-exec-start fail 'ExecStart of systemd\.services\.[a-z-]+ is a list' \
  'sed:modules/nixos/services/dns-blocker.nix:/ExecStart = "[$][{]lib[.]getExe pkgs[.]dnsblockd[}] serve -c / s|ExecStart = "[$][{]lib[.]getExe pkgs[.]dnsblockd[}] serve -c [$][{]dnsblockdConfigFile[}]";|ExecStart = [ "${lib.getExe pkgs.dnsblockd}" "serve -c ${dnsblockdConfigFile}" ];|'

# ── io-tier-coverage-audit: boot-gated units must carry an IO tier ──
# The llama-chat/compsize class (untiered bulk boot I/O on the QLC). Leg 1
# strips a landed tier from a boot-gated unit; leg 2 removes an allowlist
# entry (gatus — steady daemon, justified exemption). Both must throw the
# audit marker; the legs also prove the audit module is imported by evo-x2
# auto-discovery (an absent module would let both PASS).
# Leg 1 retargeted 2026-11-12 from boot-mirror-sync (delegated to the
# collection — source no longer mutable from this tree) to
# bank-sync-storage-dir, the same boot-gated tiered-oneshot shape.
eval_case iotier tier-stripped fail 'boot-gated unit\(s\) without an IO tier' \
  'sed:modules/nixos/services/bank-sync.nix:s|^              ioTier.background$|              # tier stripped for negative test|'
eval_case iotier allowlist-entry-removed fail 'boot-gated unit\(s\) without an IO tier' \
  'sed:modules/nixos/services/io-tier-coverage-audit.nix:s|            "gatus"|            # "gatus" removed for negative test|'

# ── caddy-perhost-drift-audit (2026-10-25 caddy edge plan M14) ──
# Finding 1 of the deep dive: metrics per_host is the enabler for every
# per-vHost observability surface (dashboard by-host panels, the per-host
# 5xx alert). A refactor dropping the line must fail eval, not silently
# regress the edge to aggregate-only. The mutation comments the line out
# INSIDE the Caddyfile string (valid nix, valid Caddyfile) so the audit's
# own marker fires rather than an eval accident.
eval_case caddy perhost-drift fail 'caddy-perhost-drift-audit' \
  'sed:modules/nixos/services/caddy.nix:s|^              per_host$|              # per_host removed by drift test|'
# Leg 2 (M25): a vHost under a FOREIGN domain must fail the mint SAN
# coverage assertion at eval — today it would pass everything and die at
# its first TLS handshake hours later. The injected key stays out of the
# ghost-subdomain warning (not under ${domain}), so single-failure
# attribution lands on the SAN guard.
eval_case caddy mint-third-zone fail 'mint SAN coverage' \
  'sed:modules/nixos/services/caddy.nix:s|^                "alerts.${domain}" = {|                "https://foreign.example.test" = { };\n                "alerts.${domain}" = {|'

# ── portguard: the shared release-verified port guard (berth-patterns plan T2) ──
# The artifact check (tests/test-port-guard.nix) asserts seven decision paths
# against the SHIPPED guards; these legs mutate lib/port-guard.nix so the
# check's own legs must FAIL — proving it is not phantom-green. Both
# mutations keep eval valid (the harness rejects eval-accident catches).
# Leg 1: drop the start-time recheck — the pid-reuse leg must catch the
# recycled PID being signalled (berth identity regressed).
run_case portguard starttime-recheck-dropped port-guard-check fail 'pid-reuse: kill was called on a recycled pid' \
  'sed:lib/port-guard.nix:s|if _same_process "\$pid" "\$st0"; then|if true; then|g'
# Leg 2: break the owner-spare case dispatch — nothing ever matches the spare
# arms, so the guard would kill its OWN draining instance (the rc assertion
# fires first: owner listener becomes a BIND-BLOCKED foreign at verify).
run_case portguard owner-spare-broken port-guard-check fail 'owner-spared' \
  'sed:lib/port-guard.nix:s|case "\$cgroup" in|case "broken-for-negative-test" in|g'
# Green control on the pristine copy: the check must pass unmutated.
run_case portguard green-control port-guard-check pass 'never-matches' \
  'append:README.md:portguard green control ran'

# ── doc-counts: README/FEATURES asserted counts vs eval truth (16-43 plan T3) ──
# The 55-vs-131 drift class: a stale number in EITHER surface must fail the
# eval gate with its own marker (not an eval accident). The gate compares
# doc-extracted assertions against flake-eval truth — never assert-against-assert.
run_case doccounts readme-modules doc-counts fail 'doc-counts: README nixosModules asserts' \
  'sed:README.md:s|`nix eval .#nixosModules` → 141;|`nix eval .#nixosModules` → 140;|'
run_case doccounts features-packages doc-counts fail 'doc-counts: FEATURES packages asserts' \
  'sed:FEATURES.md:s|46 packages in|45 packages in|'
# Anchor-missing leg: a non-numeric stamp kills the anchor regex entirely —
# the "anchor missing" branch must fire (never silently pass).
run_case doccounts anchor-missing doc-counts fail 'doc-counts: README gatus endpoints assertion anchor missing' \
  'sed:README.md:s|` → 247;|` → two-hundred;|'

# ── researchindex: docs/research/ README-row coverage gate (misfiling class) ──
# BOTH directions must fail loudly with their own marker: an unindexed file
# (the 2026-11-05 misfiling class) and a row whose link target has vanished
# (stale-row rot). Mutations ADD a bad shape without removing coverage, so
# each case trips exactly one direction.
run_case researchindex unindexed-file research-index fail 'research-index: docs/research/zz-unindexed-negative-test.md has no README index row' \
  'append:docs/research/zz-unindexed-negative-test.md:created by harness'
run_case researchindex dangling-row research-index fail 'research-index: docs/research/README.md links to zz-dangling-negative-test.md which does not exist' \
  'append:docs/research/README.md:| [zz-dangling-negative-test.md](zz-dangling-negative-test.md) | — | dangling-row negative test | never |'

# ── metricnames: LIVE store-truth sweep (opt-in ONLY — CI has no store access) ──
# The nightly workflow sets no CASES, so this group never runs in CI: it needs
# the LAN ClickHouse store. Run it after any otel-collector lock bump, exporter
# TYPE change, or dashboard/alert query edit:
#   CASES=metricnames bash scripts/negative-test-lints.sh
# Leg 1 (pass): the real sweep green — every zero-series name in the tree sits
#   on the store-justified expected-absent allowlist.
# Leg 2 (fail): SWEEP_INJECT pushes a guaranteed-absent name through the SAME
#   extraction->CH-probe->classification path; the sweep must exit 1 naming it
#   (never trust an exit-0 gate you did not watch fail — probe-type edition).
if [[ ",${CASES:-}," == *,metricnames,* ]]; then
  if out=$(bash "$REPO_ROOT/scripts/metric-sweep.sh" 2>&1); then
    say "PASS [metricnames]: live store sweep green ($(grep -o '[0-9]* live' <<<"$out" | head -1))"
    passed=$((passed + 1))
  else
    say "FAIL [metricnames]: live store sweep found unallowlisted phantoms:"
    grep 'PHANTOM' <<<"$out" | sed 's/^/    /'
    failed=$((failed + 1))
  fi
  out=$(SWEEP_INJECT=sweep_selftest_phantom_probe bash "$REPO_ROOT/scripts/metric-sweep.sh" 2>&1) && status=1 || status=$?
  if [ "$status" -eq 1 ] && grep -q 'sweep_selftest_phantom_probe' <<<"$out"; then
    say "PASS [metricnames]: injected phantom FAILs the sweep (fail path proven end-to-end)"
    passed=$((passed + 1))
  else
    say "FAIL [metricnames]: injected phantom did not trip the sweep (exit=$status) — gate cannot catch phantoms"
    failed=$((failed + 1))
  fi
  unset status
fi

# ── shallowmerge: the `//`+mkIf source audit (pre-commit + CI leg) ──
# Not a flake check, so it runs directly against a disposable tree: the
# scanner derives REPO_ROOT from its own path, which lets a scratch tree
# hold exactly the one file under judgment. Positive case = the 2026-10-28
# dns-blocker.nix shape that removed EVERY dnsblockd unit while eval and
# every build stayed green.
if [ -z "$FILTER" ] || [[ ",$FILTER," == *",shallowmerge,"* ]]; then
  smdir="$WORK/shallowmerge-tree"
  mkdir -p "$smdir/scripts" "$smdir/modules"
  cp "$REPO_ROOT/scripts/audit-serviceconfig-merge.sh" "$smdir/scripts/"
  printf '%s\n' \
    '{ config, lib, ... }:' \
    '{' \
    '  systemd = { after = [ "a.service" ]; } // (lib.mkIf cfg.on { requires = [ "b" ]; });' \
    '  serviceConfig = harden { } // serviceDefaults { };' \
    '}' >"$smdir/modules/evil.nix"
  out=$(bash "$smdir/scripts/audit-serviceconfig-merge.sh" 2>&1) && status=0 || status=$?
  if [ "$status" -ne 0 ] &&
    grep -q 'mkIf inside a shallow // merge' <<<"$out" &&
    grep -q 'serviceConfig assigned with a shallow // merge' <<<"$out"; then
    say "PASS [shallowmerge]: both banned shapes fail the audit"
    passed=$((passed + 1))
  else
    say "FAIL [shallowmerge]: audit missed a banned shape (exit=$status):"
    printf '%s\n' "$out" | sed 's/^/    /'
    failed=$((failed + 1))
  fi
  # Comment-immunity control: prose naming the shape, plus the sanctioned
  # mkMerge form, must both stay green.
  rm -f "$smdir/modules/evil.nix"
  printf '%s\n' \
    '{ lib, ... }:' \
    '{' \
    '  # never write systemd = { x = 1; } // (lib.mkIf cond { }); — use mkMerge' \
    '  systemd = lib.mkMerge [ { after = [ "a.service" ]; } (lib.mkIf true { requires = [ "b" ]; }) ];' \
    '}' >"$smdir/modules/good.nix"
  out=$(bash "$smdir/scripts/audit-serviceconfig-merge.sh" 2>&1) && status=0 || status=$?
  if [ "$status" -eq 0 ]; then
    say "PASS [shallowmerge]: comment + mkMerge control stays green"
    passed=$((passed + 1))
  else
    say "FAIL [shallowmerge]: the control tripped the audit:"
    printf '%s\n' "$out" | sed 's/^/    /'
    failed=$((failed + 1))
  fi
  unset status
fi

# ── btrbk-data-gate: exclude-rot guard (T-02, 2026-11-03 storage-pareto plan) ──
# The fixture (fixtures-storage.nix) runs the REAL gate script against
# stubbed btrfs/btrbk. Leg 1: drift-strip one exclude name from the
# script's list — the eio+rot case expects the WARNING the mutated script
# no longer emits (fixture sensitivity to script content). Leg 2: drop
# the ExecStartPre wiring — the check's eval guard must throw (the
# stray-attrname class: an unwired gate guards nothing). Comment leg is
# the immunity control.
run_case datagate exclude-name-stripped btrbk-data-gate-fixture fail 'eio\+rot: exclude-rot WARNING expected' \
  'sed:scripts/btrbk-data-gate.sh:s|SteamLibrary|SteamLibraryX|'
run_case datagate execstartpre-dropped btrbk-data-gate-fixture fail 'must run the btrbk-data-gate script' \
  'sed:platforms/nixos/system/snapshots.nix:s|ExecStartPre = "${lib.getExe btrbkDataGate}";|# ExecStartPre dropped for negative test|'
run_case datagate comment-control btrbk-data-gate-fixture pass '' \
  'append:scripts/btrbk-data-gate.sh:# negative-test immunity control'

say ""

# ── monitor365 SSO identity classifier (checks.monitor365-sso-identity-selftest) ──
# The classifier's failure mode is inverted: a pattern it does NOT recognise
# exits the ExecStartPre non-zero and kills the unit it heals (2026-10-28
# 22:54 → restart loop → start-limit-hit, control plane dark). Both upstream
# duplicate wordings are removed here — the exact drift that caused it — and
# the fixture must go RED. The comment leg is the immunity control: editing
# prose next to the patterns must not trip anything.
run_case ssoclassify wording-drift monitor365-sso-identity-selftest fail 'leg3 wrong message' \
  'sed:scripts/monitor365-ensure-sso-identity.sh:s|"Duplicate key"|"never-matches-a"|' \
  'sed:scripts/monitor365-ensure-sso-identity.sh:s|"violates unique constraint"|"never-matches-b"|'
run_case ssoclassify comment-control monitor365-sso-identity-selftest pass '' \
  'append:scripts/monitor365-ensure-sso-identity.sh:# negative-test immunity control'

# ── script-port-audit (nix-native plan T5, 2026-11-08): host-form port
# literals in scripts/ must be lib/ports.nix values. The motivating bug is
# IN this group's DNA: verify-deployment.sh probed gatus at the retired
# 9110 for 12 days (band vacation drift). Leg 1 re-creates that exact bug
# shape and must fire; leg 2 is a fresh unregistered hardcode; leg 3 is
# the comment immunity control.
eval_case scriptport stale-port-regression fail 'script-port-audit: host-form port literal' \
  'sed:scripts/verify-deployment.sh:s|localhost:9410|localhost:9110|'
eval_case scriptport fresh-unregistered-hardcode fail 'script-port-audit: host-form port literal' \
  'append:scripts/io-psi-forensics.sh:curl -sf --max-time 5 http://localhost:59999/probe 2>/dev/null || true # negative-test fixture literal'
eval_case scriptport comment-control pass '' \
  'append:scripts/io-psi-forensics.sh:# negative-test immunity control'

# ── deploy-restart-audit (2026-11-14): the immich-api-key-provision
# converger class. switch-to-configuration NEVER restarts a
# oneshot+RemainAfterExit unit, so a converger missing from deploy.sh's
# provisioner loop is a deployed fix that silently never re-runs (the
# takeout-import key would never converge post-deploy). The mutation
# renames EVERY occurrence of the unit name in deploy.sh (the loop entry
# AND the explanatory comments — hasInfix would still match a surviving
# comment and the case would go phantom-green) to a name no unit carries;
# the toplevel eval must throw the audit. Comment leg is the immunity
# control.
eval_case deployrestart immich-key-provision-dropped fail 'deploy-restart-audit: converger oneshot\(s\) missing' \
  'sed:scripts/deploy.sh:s|immich-api-key-provision|immich-api-key-converge|g'
eval_case deployrestart comment-control pass '' \
  'append:scripts/deploy.sh:# negative-test immunity control'

# ── backoff: the crash-loop backoff contract check (2026-11-15 review
# finding on the 2026-11-14 RestartSteps commit) ──
# selftests.nix crash-loop-backoff-contract pins RestartSteps=5 +
# RestartMaxDelaySec=15min on the llama-embeddings / llama-reranker /
# nsfw-classifier serviceConfigs (the flm x5 SIGABRT pile-driver class).
# These legs drop the lines per file so the check's own pins must FAIL —
# proving the gate is not phantom-green. run_case (check build), not
# eval_case: the gate is a checks.* derivation, not a config assertion.
run_case backoff rag-steps-dropped crash-loop-backoff-contract fail 'crash-loop-backoff-contract: llama-embeddings lost serviceConfig.RestartSteps' \
  'sed:modules/nixos/services/llama-rag.nix:s|^        RestartSteps = 5;$||'
run_case backoff rag-maxdelay-dropped crash-loop-backoff-contract fail 'crash-loop-backoff-contract: llama-embeddings lost serviceConfig.RestartMaxDelaySec' \
  'sed:modules/nixos/services/llama-rag.nix:s|^        RestartMaxDelaySec = "15min";$||'
run_case backoff nsfw-pair-dropped crash-loop-backoff-contract fail 'crash-loop-backoff-contract: nsfw-classifier' \
  'sed:modules/nixos/services/nsfw-classifier.nix:s|^                RestartSteps = 5;$||' \
  'sed:modules/nixos/services/nsfw-classifier.nix:s|^                RestartMaxDelaySec = "15min";$||'

# ── ragstart: the llama.cpp RAG start contract (2026-12-27 deploy triage:
# llama-embeddings read "active" with /health 503 for five days, 15 starts
# spinning in ROCr's code-object load) ──
# selftests.nix llama-rag-start-contract pins TimeoutStartSec=5min and an
# ExecStartPost that judges /health on the unit's own port with
# --retry-all-errors. These legs drop each line in the module so the check's
# own pins must FAIL. run_case (check build), not eval_case.
run_case ragstart rag-timeout-dropped llama-rag-start-contract fail 'llama-rag-start-contract: llama-embeddings lost serviceConfig\.TimeoutStartSec' \
  'sed:modules/nixos/services/llama-rag.nix:s|^        TimeoutStartSec = "5min";$||'
run_case ragstart rag-health-judge-dropped llama-rag-start-contract fail 'llama-rag-start-contract: llama-embeddings ExecStartPost does not judge' \
  'sed:modules/nixos/services/llama-rag.nix:s|^        ExecStartPost = "\${lib.getExe pkgs.curl} -sf --max-time 3 --retry 140 --retry-delay 2 --retry-all-errors http://\${cfg.host}:\${toString port}/health";$||'
# The vision backend (llama-vlm) carries the same judge on its backend port
# (2026-12-27: Type=exec behind the psi gate, a 25-min TimeoutStartSec that
# cannot fire under Type=exec, and no signal for a wedged load).
run_case ragstart vlm-health-judge-dropped llama-rag-start-contract fail 'llama-rag-start-contract: llama-vlm-[^ ]+ ExecStartPost does not judge' \
  'sed:modules/nixos/services/llama-vlm.nix:s|^                    ExecStartPost = "\${lib.getExe pkgs.curl} -sf --max-time 3 --retry 60 --retry-delay 10 --retry-all-errors http://127.0.0.1:\${toString s.backendPort}/health";$||'

# ── smokestanding: the battery's standing-failure count (2026-12-27 deploy
# triage: the fail baseline is loud ONCE per failure, so llama-embeddings
# read "matches the previous run's baseline" for ten batteries in a row) ──
# selftests.nix post-deploy-standing-fails-selftest runs the SAME
# scripts/lib/smoke-fail-streaks.sh post-deploy-check.sh sources and the
# battery's real summary block through four batteries. These legs drop each
# call, the summary field, the count and the line join so the selftest's own
# pins must FAIL. run_case (check build), not eval_case.
run_case smokestanding update-call-dropped post-deploy-standing-fails-selftest fail 'SELFTEST FAIL: wiring: .*streak update must run before the summary' \
  'sed:scripts/post-deploy-check.sh:/^STANDING="\$(smoke_fail_streaks_update /d'
run_case smokestanding report-call-dropped post-deploy-standing-fails-selftest fail 'SELFTEST FAIL: wiring: the report must sit between' \
  'sed:scripts/post-deploy-check.sh:/^  smoke_fail_streaks_report /d'
run_case smokestanding clear-call-dropped post-deploy-standing-fails-selftest fail 'SELFTEST FAIL: wiring: the clear must sit in the all-passed branch' \
  'sed:scripts/post-deploy-check.sh:/^  smoke_fail_streaks_clear /d'
run_case smokestanding summary-field-dropped post-deploy-standing-fails-selftest fail 'SELFTEST FAIL: wiring: the summary line no longer carries STANDING' \
  'sed:scripts/post-deploy-check.sh:s/  ${YELLOW}STANDING: [$]STANDING${NC}//'
# A command substitution strips the newline: without the one appended
# outside it two standing failures print as ONE line (leg 6 of the selftest).
run_case smokestanding count-never-grows post-deploy-standing-fails-selftest fail 'SELFTEST FAIL: leg 3: expected 1 standing, got 0' \
  'sed:scripts/lib/smoke-fail-streaks.sh:s/^      count=$((.*$/      count=1/'
run_case smokestanding report-joins-without-newline post-deploy-standing-fails-selftest fail 'SELFTEST FAIL: leg 6: the oldest failure was not listed first' \
  'sed:scripts/lib/smoke-fail-streaks.sh:s/^    lines+="\$(printf .  %3d batteries   %s. "\$count" "\$name")".*$/    lines+="$(printf "  %3d batteries   %s" "$count" "$name")"/'

# ── ragconsumer: the reranking leg serves hermes (2026-12-27). The leg was
# off from 2026-10-02 to 2026-12-26 and hermes's nightly mnemosyne reindex
# spawned its own llama-servers as the hermes user meanwhile. ──
# selftests.nix llama-rag-reranker-consumer pins the leg on evo-x2, the unit
# wiring, the three Gatus probes, the signoz rule and the rogue gauge in the
# REAL rendered leak collector. These legs drop one pin each so the check's
# own verdict must FAIL. run_case (check build), not eval_case. The control
# runs first: a red control is tree churn, not a verdict.
run_case ragconsumer control llama-rag-reranker-consumer pass '' \
  'append:modules/nixos/services/llama-rag.nix:# ragconsumer immunity control'
run_case ragconsumer leg-off llama-rag-reranker-consumer fail 'reranking leg is off on evo-x2' \
  'sed:platforms/nixos/system/configuration.nix:s|llama-rag.reranker.enable = true;|llama-rag.reranker.enable = false;|'
run_case ragconsumer rogue-gauge-dropped llama-rag-reranker-consumer fail 'leak collector no longer emits llama_rag_rogue_servers' \
  'sed:modules/nixos/services/llama-rag.nix:s|^            echo "llama_rag_rogue_servers \$rogues"$||'
run_case ragconsumer rogue-check-renamed llama-rag-reranker-consumer fail "expected exactly one Gatus check named 'llama.cpp Rogue Servers' under" \
  'sed:modules/nixos/services/llama-rag.nix:s|name = "llama.cpp Rogue Servers";|name = "llama.cpp Rogue Servers X";|'
run_case ragconsumer liveness-check-renamed llama-rag-reranker-consumer fail "expected exactly one Gatus check named 'llama.cpp Reranker' under" \
  'sed:modules/nixos/services/llama-rag.nix:s|name = "llama.cpp Reranker";|name = "llama.cpp Reranker X";|'
run_case ragconsumer signoz-rule-off llama-rag-reranker-consumer fail 'signoz rule llama-reranker-down.json is missing' \
  'sed:modules/nixos/services/signoz.nix:s|rerankerRules = config.services.llama-rag.reranker.enable or false;|rerankerRules = false;|'
# ── bootmetrics: transaction_open OPEN-path fixture nets (2026-10-17 TODO
# row + the 2026-10-18 status=127 regression the fixture is built around) ──
# checks.bootmetrics-openpath-selftest runs the REAL rendered boot-metrics-emit
# script against stubs (open + closed + 127-control legs). These legs mutate
# the unit so the fixture's own nets must TRIP — proving the fixture is not
# phantom-green: deleting the open_age_secs helper hits the control leg;
# forcing tx_open=0 under a refusing stub hits the open leg.
run_case bootmetrics open-age-fn-deleted bootmetrics-openpath-selftest fail \
  'open variant wrote no boot-metrics.prom' \
  'sed:modules/nixos/services/boot-metrics.nix:/^            open_age_secs() [{]$/,/^            [}]$/d'
run_case bootmetrics open-path-forced-closed bootmetrics-openpath-selftest fail \
  'open variant: transaction_open 1 missing' \
  'sed:modules/nixos/services/boot-metrics.nix:s|tx_open=1|tx_open=0|'

# ── ai-meter spend formulas: upstream-owned negative coverage ──────────────
# The dashboard template and its renderer moved to the ai-meter input with
# the local-tracking wave (SystemNix #151): the renderer legs below their
# day lived on `_ai-meter-dashboard.nix` and `dashboards/ai-meter.json`,
# both deleted here. The input's own scripts/negative-lints.sh (group
# spend-promql) carries the same mutations against its renderer and
# template — promql scaling, client grouping, the 24h window, the renamed
# panel, the dropped placeholder, the dot-as-escape class and the
# comment-control pair — and its CI runs them; checks.ai-meter-spend-promql
# here still guards the HOST side (fixture parity Go-vs-PromQL, panel
# presence, no leftover placeholder) on every evo-x2 eval.
# The Go-side mutation legs (a drifted cost formula, a neutered cost replay)
# were removed 2026-11-26 with the extraction: the Go source is the ai-meter
# flake input, a locked store path this harness cannot edit. The formula
# fixture is pinned in the repository's own suite (TestEstimateCost) and run
# from the locked input by checks.ai-meter-spend-promql; the replay is
# asserted positively by the ai-meter-vm leg.
# The failure-rate alert under admission control (2026-11-26): on the gate's
# first night it counted ai-meter's own 429 answers as failures and sat firing
# for 85 % of 30 hours. Each leg removes one property of the repaired rule
# (its own answers are not failures, per provider, above a volume floor, a
# plain 429 still is a failure); the promtool fixtures in
# checks.ai-meter-alert-promql must go red.
run_case aimeter alert-gate-blind-dropped ai-meter-alert-promql fail \
  'the failure-rate rule no longer tells' \
  'sed:modules/nixos/services/_signoz-alerts.nix:s/outcome=~"timeout|circuit"}\[10m\]))/outcome=~"none"}[10m]))/'
run_case aimeter alert-floor-lowered ai-meter-alert-promql fail \
  'the failure-rate rule no longer tells' \
  'sed:modules/nixos/services/_signoz-alerts.nix:s/floorCallsPerSecond = "0.0833333";/floorCallsPerSecond = "0.000001";/'
run_case aimeter alert-floor-raised ai-meter-alert-promql fail \
  'the failure-rate rule no longer tells' \
  'sed:modules/nixos/services/_signoz-alerts.nix:s/floorCallsPerSecond = "0.0833333";/floorCallsPerSecond = "5";/'
run_case aimeter alert-429-ignored ai-meter-alert-promql fail \
  'the failure-rate rule no longer tells' \
  'sed:modules/nixos/services/_signoz-alerts.nix:s/{code=~"4..|5.."}\[10m\]))/{code=~"5.."}[10m]))/'
run_case aimeter alert-providers-mixed ai-meter-alert-promql fail \
  'the failure-rate rule no longer tells' \
  'sed:modules/nixos/services/_signoz-alerts.nix:s/sum by (upstream) (rate/sum(rate/g'
run_case aimeter alert-comment-control ai-meter-alert-promql pass '' \
  'sed:modules/nixos/services/_signoz-alerts.nix:s|^        floorCallsPerSecond = "0.0833333";$|        floorCallsPerSecond = "0.0833333"; # control|'
# The embeddings rule (2026-11-27): llama-embeddings was active and listening
# and failed 387 of 424 calls in a day while every other layer stayed quiet.
# Each leg removes one property (two failed calls at least, half of the calls,
# the half-hour window, real failures only, llama-embeddings only); the
# promtool fixtures for it in checks.ai-meter-alert-promql must go red.
run_case aimeter embeddings-floor-lowered ai-meter-alert-promql fail \
  'the embeddings rule no longer tells' \
  'sed:modules/nixos/services/_signoz-alerts.nix:s/floorCalls = "4";/floorCalls = "1";/'
run_case aimeter embeddings-target-raised ai-meter-alert-promql fail \
  'the embeddings rule no longer tells' \
  'sed:modules/nixos/services/_signoz-alerts.nix:s/target = 49.5;/target = 95;/'
run_case aimeter embeddings-window-shortened ai-meter-alert-promql fail \
  'the embeddings rule no longer tells' \
  'sed:modules/nixos/services/_signoz-alerts.nix:s/llama-embeddings"}\[30m\]/llama-embeddings"}[5m]/;s/4..|5.."}\[30m\]/4..|5.."}[5m]/'
run_case aimeter embeddings-status-widened ai-meter-alert-promql fail \
  'the embeddings rule no longer tells' \
  'sed:modules/nixos/services/_signoz-alerts.nix:s/llama-embeddings",code=~"4..|5.."}\[30m\]/llama-embeddings",code=~".."}[30m]/'
run_case aimeter embeddings-upstream-dropped ai-meter-alert-promql fail \
  'the embeddings rule no longer tells' \
  'sed:modules/nixos/services/_signoz-alerts.nix:s/ai_meter_requests_total{upstream="llama-embeddings"}\[30m\]/ai_meter_requests_total[30m]/'
run_case aimeter embeddings-comment-control ai-meter-alert-promql pass '' \
  'sed:modules/nixos/services/_signoz-alerts.nix:s|^    # calls themselves are the signal. The denominator is clamped at four calls$|    # calls themselves are the signal. The denominator is clamped at four calls (control)|'

# The ai-meter module's four config assertions (2026-12-01) refuse at eval
# what the proxy would refuse at start. Each leg overrides ONE option on
# the VM node, on top of the full option set the node already sets, so the
# render checks in the test file stay green and the module's own message is
# the only failure.
# The assertion text is upstream's module since the split of 2026-12-21,
# which says maxConcurrency where the local copy said max_concurrency.
run_case aimeter reserve-past-concurrency ai-meter-vm fail \
  'interactiveReserve \(8\) must be between 0 and maxConcurrency-1' \
  'sed:tests/test-ai-meter.nix:s|^          newOptions;$|          (newOptions // { interactiveReserve = 8; });|'
# No leg for a negative reserve: the option's type (ints.unsigned) refuses
# it before any assertion runs; the assertion only ever sees 0 and up.
run_case aimeter stale-below-poll ai-meter-vm fail \
  'quotaSource.staleSeconds \(10\) must be at least pollSeconds' \
  'sed:tests/test-ai-meter.nix:s|^          newOptions;$|          (newOptions // { quotaSource = newOptions.quotaSource // { staleSeconds = 10; }; });|'
run_case aimeter provider-without-source ai-meter-vm fail \
  'needs services.ai-meter.quotaSource.enable = true' \
  'sed:tests/test-ai-meter.nix:s|^          newOptions;$|          (newOptions // { quotaSource = newOptions.quotaSource // { enable = false; }; });|'
# The per-upstream overlay is the wrapper option upstreamExtras.<name>
# (since the module split of 2026-12-21: upstream's own `upstreams` is the
# list and takes no per-name setting).
run_case aimeter provider-on-ungated-upstream ai-meter-vm fail \
  'only allowed on an upstream with an admission block' \
  'sed:tests/test-ai-meter.nix:s|^          newOptions;$|          (newOptions // { upstreamExtras = newOptions.upstreamExtras // { synthetic.quotaProvider = "zai"; }; });|'
# The llama-chat gate is derived from services.llama-chat.slots, never a
# literal: a hand-set count would leave the gate behind on a slots flip and
# move the queue into the server where nothing sees it. The mutation freezes
# the count at the fixture's 4, so the shape leg still passes and only the
# coupling leg fails, with its own marker.
run_case aimeter gate-ignores-slots ai-meter-vm fail 'the llama-chat gate must follow services.llama-chat.slots' \
  'sed:modules/nixos/services/ai-meter.nix:s|llamaChatSlots = if options ? services.llama-chat then config.services.llama-chat.slots else 1;|llamaChatSlots = 4;|'

# The crush routes (2026-12-21): the proxy meters only what is sent through
# it, and crush kept its `synthetic` provider on the direct URL for five
# weeks while the proxy carried that upstream for two other clients (55,283
# crush turns outside the ledger). services.ai-meter.crushRoutes is the
# table the crushrc's meter guard renders from, and two assertions bind it
# to the upstream list. Each leg overrides ONE option on the VM node, like
# the legs above.
run_case aimeter route-dropped ai-meter-vm fail \
  'a hosted upstream that no crush provider rides keeps that provider on its direct URL in crush, outside the ledger: synthetic' \
  'sed:tests/test-ai-meter.nix:s|^          newOptions;$|          (newOptions // { crushRoutes = { zai = "zai"; gemini = "gemini"; }; });|'
run_case aimeter route-typo ai-meter-vm fail \
  'crushRoutes / unroutedUpstreams names an upstream this module does not render; known: .*; set: synthetik' \
  'sed:tests/test-ai-meter.nix:s|^          newOptions;$|          (newOptions // { crushRoutes = { zai = "zai"; gemini = "gemini"; synthetic = "synthetik"; }; unroutedUpstreams = [ "synthetic" ]; });|'
# The escape hatch is a real one: an upstream named in unroutedUpstreams,
# with no route, passes both assertions.
run_case aimeter route-escape-accepted ai-meter-vm pass '' \
  'sed:tests/test-ai-meter.nix:s|^          newOptions;$|          (newOptions // { crushRoutes = { zai = "zai"; gemini = "gemini"; }; unroutedUpstreams = [ "synthetic" ]; });|'
# The price table is the catalog's: one row per model of every catwalk
# snapshot, each priced as its record. A misread record (the cached price
# dropped) fails the equality in the test file; a comment changes nothing.
run_case aimeter catalog-price-misread ai-meter-vm fail \
  'the default price table must be one row per model' \
  'sed:modules/nixos/services/ai-meter.nix:s|cachedInput = price.cache_hit or 0;|cachedInput = 0;|'
run_case aimeter catalog-comment-control ai-meter-vm pass '' \
  'sed:modules/nixos/services/ai-meter.nix:s|^      catalogCosts = lib.foldl|      # control\n      catalogCosts = lib.foldl|'

# The catalog's prices are definitions weaker than a host's, field by field.
# Around the whole table, the module system's default made one host row drop
# every other row (2026-12-22); at the priority of an option's own default a
# price conflicts with that default.
run_case aimeter catalog-host-price-dropped ai-meter-vm fail \
  'a host price must replace the catalog.s price of that model and field alone' \
  'sed:modules/nixos/services/ai-meter.nix:s|costs = lib.mapAttrs (_: catalogPriceDefaults) catalogCosts;|costs = lib.mkOptionDefault catalogCosts;|'
run_case aimeter catalog-price-default-conflict ai-meter-vm fail \
  'services\.ai-meter\.costs\..*has conflicting definition values' \
  'sed:modules/nixos/services/ai-meter.nix:s|lib.mkOverride 1200 value|lib.mkOptionDefault value|'

# The llama-rag leak collector's CAP_SYS_PTRACE (2026-11-29): the collector
# is root, the module's servers run as the primary user, and `ss -tlnp` maps
# a socket to its pid through /proc/<pid>/fd - unreadable across uids without
# the cap, so the healthy listener printed no pid and counted as a leak
# (Gatus "llama.cpp Leaked Instances" standing RED whenever the unit was up).
# The module pins the cap on the RENDERED unit: leg 1 strips it and the
# toplevel eval must throw the pin, leg 2 is the comment-only control.
eval_case ragleak cap-stripped fail 'CapabilityBoundingSet lost CAP_SYS_PTRACE' \
  'sed:modules/nixos/services/llama-rag.nix:s/CAP_DAC_OVERRIDE CAP_SYS_PTRACE/CAP_DAC_OVERRIDE/'
eval_case ragleak comment-control pass - \
  'append:modules/nixos/services/llama-rag.nix:# ragleak control'

# The geometrikks restart policy (2026-11-29 outage): the kernel OOM killer
# took one worker during a system-wide memory storm, OOMPolicy=stop stopped
# the unit, and Restart=no (the systemd default) left it dead for 1h46m
# until the next deploy (gatus "GeoMetrikks down", 22:19). The module pins
# Restart=always on the RENDERED unit: leg 1 drops the restart defaults and
# the toplevel eval must throw the pin, leg 2 is the comment-only control.
eval_case restartpolicy restart-defaults-dropped fail 'geometrikks.service: Restart must stay always' \
  'sed:modules/nixos/services/geometrikks.nix:s|^                (serviceDefaults { RestartSec = "10s"; })$||'
eval_case restartpolicy comment-control pass - \
  'append:modules/nixos/services/geometrikks.nix:# restartpolicy control'

# The miniflux-backup boot-settled trigger (2026-12-01 stale dump): the box
# was off across the 02:45 window, the Persistent catch-up fired at 03:49:36
# behind an unmounted pool, never started the service, and the stamp was
# consumed (26 h stale at 05:35). The module pins OnBootSec=10min on the
# RENDERED timer: leg 1 drops the line and the toplevel eval must throw the
# pin, leg 2 is the comment-only control.
eval_case minifluxbootsettle onbootsec-dropped fail 'miniflux-backup.timer: OnBootSec must stay 10min' \
  'sed:modules/nixos/services/miniflux.nix:s|^            OnBootSec = "10min";$||'
eval_case minifluxbootsettle comment-control pass - \
  'append:modules/nixos/services/miniflux.nix:# minifluxbootsettle control'

eval_case immichbootsettle onbootsec-dropped fail 'immich-db-backup.timer: OnBootSec must stay 10min' \
  'sed:modules/nixos/services/immich.nix:s|^              OnBootSec = "10min";$||'
eval_case immichbootsettle comment-control pass - \
  'append:modules/nixos/services/immich.nix:# immichbootsettle control'

# The btrbk catch-up timers' boot-settled offer (2026-12-01, stale pool leg):
# the box was off across the 23:45 slot, and after the 03:54 boot the first
# catch-up offer waited for the next wall-clock hour (04:45, 51 min). The
# module pins OnBootSec=10min on the RENDERED catch-up timers of every leg:
# leg 1 drops the line and the toplevel eval must throw the pin, leg 2 is the
# comment-only control.
eval_case btrbkcatchupbootsettle onbootsec-dropped fail 'must also render OnBootSec=10min' \
  'sed:platforms/nixos/system/snapshots.nix:s|^          OnBootSec = "10min";$||'
eval_case btrbkcatchupbootsettle comment-control pass - \
  'append:platforms/nixos/system/snapshots.nix:# btrbkcatchupbootsettle control'

# ── storage-collector option ranges (storage ledger budgets, 2026-12-03) ──
# The ledger options are guarded on the NixOS side by their TYPES alone
# (ints.positive in the collector's flake module), while the collector's
# module/CLI parity tests only prove that every flag and option EXISTS. The
# daemon's clap ranges are real (deployed 0.2.0 binary, live 2026-12-03:
# `--dir-size-per-root-secs 0` and `--dir-size-global-timeout-secs 0` exit 2
# "invalid value '0' ... is not in 1.."), so a type loosened to ints.int would
# pass the eval and the daemon would exit 2 into Restart=always at deploy.
# Legs 1-3 set each wall-clock budget to 0, leg 4 the refresh cadence: the
# toplevel eval must throw the option's own type error (marker = the option
# name plus the type text, never a bare option name). Leg 5 is the psi gate,
# which has NO clap range: the module is deliberately stricter there. Leg 6
# is the comment-only control.
eval_case storagedirsize per-root-zero fail 'dirSizePerRootSecs. is not of type .positive integer' \
  'sed:modules/nixos/services/storage-collector.nix:s|dirSizePerRootSecs = lib.mkDefault 60;|dirSizePerRootSecs = lib.mkDefault 0;|'
eval_case storagedirsize global-timeout-zero fail 'dirSizeGlobalTimeoutSecs. is not of type .positive integer' \
  'sed:modules/nixos/services/storage-collector.nix:s|dirSizeGlobalTimeoutSecs = lib.mkDefault 300;|dirSizeGlobalTimeoutSecs = lib.mkDefault 0;|'
eval_case storagedirsize interval-cycles-zero fail 'dirSizeIntervalCycles. is not of type .positive integer' \
  'sed:modules/nixos/services/storage-collector.nix:s|dirSizeIntervalCycles = lib.mkDefault 20;|dirSizeIntervalCycles = lib.mkDefault 0;|'
eval_case storagedirsize psi-gate-zero fail 'dirSizePsiMaxBp. is not of type .positive integer' \
  'sed:modules/nixos/services/storage-collector.nix:s|dirSizePsiMaxBp = lib.mkDefault 1000;|dirSizePsiMaxBp = lib.mkDefault 0;|'
eval_case storagedirsize comment-control pass - \
  'append:modules/nixos/services/storage-collector.nix:# storagedirsize control'

# ── niximportlint: import-graph gate (pkgs/nix-import-lint, checks.nix-import-lint) ──
# Every rule the linter can see in a git-tracked copy must fail its own check
# with its NIL marker (never an eval accident). NIL006 (untracked .nix file)
# needs a .git directory, which the copy lacks: that rule is proven by the
# Go tests (internal/lint staged_test.go) and the pre-commit leg.
# Every mutation was dry-run against the binary on a scratch copy first
# (2026-12-02): each trips its own rule. The declaration and dangling-target
# legs build their own file under lib/ instead of editing a real declared one:
# a path spelled in a sed:/append: word below is a SCRIPT MENTION, and the
# linter counts a mention as a use (NIL002 on the declared file — the first
# version of this group did exactly that to the three real declarations).
# The file-building legs therefore create their file under a bracketed glob
# (appendg) and never spell its name.
run_case niximportlint orphan-part-file nix-import-lint fail 'NIL001 orphan-file' \
  'sed:flake.nix:s|^\(\s*\)\./flake/parts/checks/research-index\.nix$||'
run_case niximportlint declaration-on-used-file nix-import-lint fail 'NIL002 declaration-stale' \
  'append:lib/ports.nix:# nix-import-lint: intentional-orphan' \
  'append:lib/ports.nix:# reason: aaaaaaaaaaaaaaaaaaaaaaaaaa' \
  'append:lib/ports.nix:# lift: aaaaaaaaaaaaaaaaaa' \
  'append:lib/ports.nix:# since: 2026-01-01'
run_case niximportlint declaration-too-short-lift nix-import-lint fail 'NIL003 declaration-invalid' \
  'appendg:lib/zz-nil00[3].nix:{ }' \
  'appendg:lib/zz-nil00[3].nix:# nix-import-lint: intentional-orphan' \
  'appendg:lib/zz-nil00[3].nix:# reason: aaaaaaaaaaaaaaaaaaaaaaaaaa' \
  'appendg:lib/zz-nil00[3].nix:# lift: x' \
  'appendg:lib/zz-nil00[3].nix:# since: 2026-01-01'
run_case niximportlint declaration-expired nix-import-lint fail 'NIL004 declaration-expired' \
  'appendg:lib/zz-nil00[4].nix:# nix-import-lint: intentional-orphan' \
  'appendg:lib/zz-nil00[4].nix:# reason: aaaaaaaaaaaaaaaaaaaaaaaaaa' \
  'appendg:lib/zz-nil00[4].nix:# lift: aaaaaaaaaaaaaaaaaa' \
  'appendg:lib/zz-nil00[4].nix:# since: 2026-01-01' \
  'appendg:lib/zz-nil00[4].nix:# until: 2020-01-01'
run_case niximportlint dangling-import-target nix-import-lint fail 'NIL005 dangling-reference' \
  'append:lib/zz-nil005.nix:{ x = import ./zz-nil005-missing.nix; }'
run_case niximportlint discovery-rule-drifted nix-import-lint fail 'NIL007 discovery-stale' \
  'sed:.nix-import-lint.json:s|modules/nixos/desktop|modules/nixos/nothing|'
run_case niximportlint comment-control nix-import-lint pass - \
  'append:lib/ports.nix:# niximportlint control'
run_case niximportlint config-comment-control nix-import-lint pass - \
  'append:.nix-import-lint.json:// niximportlint control'

# ── gatetimeout: startup gate × TimeoutStartSec floor (gate-timeout-audit.nix) ──
# The audit existed since 2026-08-31 without one harness leg. A consumer
# whose TimeoutStartSec sits below its gate class's floor is killed by
# systemd MID-GATE on a slow boot. Leg 1: the WAN gate (900s budget, 18min
# floor) on forgejo-back-pull with a 5min ceiling; leg 2: the DNS gate class
# (4min floor) on discordsync with a 2min ceiling — the original 2026-08-31
# class; leg 3 is the comment-only control. Both seds are range-anchored on
# the unit's opening line so they cannot hit a neighbour's identical line.
eval_case gatetimeout wan-floor fail \
  'forgejo-back-pull has a startup gate \(-wait-wan\) but its TimeoutStartSec is .5min. — must be ≥ 18min' \
  'sed:modules/nixos/services/forgejo.nix:/services\.forgejo-back-pull = {/,/^          };/s|^                TimeoutStartSec = "30min";$|                TimeoutStartSec = "5min";|'
eval_case gatetimeout dns-floor fail \
  'discordsync has a startup gate \(-wait-dns\) but its TimeoutStartSec is .2min. — must be ≥ 4min' \
  'sed:modules/nixos/services/discordsync.nix:/systemd\.services\.discordsync = {/,/^        };/s|^              TimeoutStartSec = "6min";$|              TimeoutStartSec = "2min";|'
eval_case gatetimeout comment-control pass - \
  'append:modules/nixos/services/forgejo.nix:# gatetimeout control'

# ── llamachat: router-catalogue assertions (llama-chat.nix router mode, 2026-12-06) ──
# The router's model id IS the preset section name, so three shapes fail
# silently instead of loudly unless an assertion catches them: an extra model
# reusing the primary id (modelPresets joins with `//`, so the left side wins
# and the extra is never published while InboxClean's LLM_MODEL points at the
# wrong weights), a relative path (the router resolves it against the unit's
# working directory, not the model tree), and an empty id. All three are
# config.assertions, so the toplevel eval — the same one every deploy build
# runs — is where they fire. Mutations target the bonsai entry in
# configuration.nix; the fourth leg is the comment-only control. The id leg 1
# reuses is llama-chat.nix's default `alias`: a brain swap updates it here
# too (the preset pins in tests/test-llama-chat-accelerator.nix name the rest).
eval_case llamachat primary-id-reused fail 'must not reuse the primary model id' \
  'sed:platforms/nixos/system/configuration.nix:s|llama-chat\.router\.models\."bonsai-2\.5-27b-q2_0" = {|llama-chat.router.models."qwen4-35b-a3b-uncensored" = {|'
eval_case llamachat relative-path fail 'router\.models\.\*\.path must be absolute' \
  'sed:platforms/nixos/system/configuration.nix:s|path = "/data/models/llm/Ternary-Bonsai|path = "data/models/llm/Ternary-Bonsai|'
eval_case llamachat empty-model-id fail 'attribute names are the /v1/models ids and must be non-empty' \
  'sed:platforms/nixos/system/configuration.nix:s|llama-chat\.router\.models\."bonsai-2\.5-27b-q2_0" = {|llama-chat.router.models."" = {|'
eval_case llamachat comment-control pass - \
  'append:platforms/nixos/system/configuration.nix:# llamachat control'
# The brain swap's pins live in the render CHECK (tests/test-llama-chat-
# accelerator.nix): the load mode with its lazy reads, the MemoryMax floor,
# the router preset's id, shard-1 path, context and thinking switch, and the
# hard-coded copies of the id and path (two paperless fallbacks, the cold-load
# bench's fallback model). Each leg mutates ONE pin and must fail the check
# BUILD with that pin's own marker; the last leg builds the check with a
# comment-only mutation. A brain swap updates the pins and these mutations
# together.
run_case llamachat preset-id-stale llama-chat-accelerator fail 'the default brain id is' \
  'sed:modules/nixos/services/llama-chat.nix:s|default = "qwen4-35b-a3b-uncensored";|default = "qwen3.6-35b-a3b-aggressive";|'
run_case llamachat preset-shard2 llama-chat-accelerator fail 'the default brain path is' \
  'sed:modules/nixos/services/llama-chat.nix:s|-00001-of-00002\.gguf";|-00002-of-00002.gguf";|'
run_case llamachat ctx-below-gate llama-chat-accelerator fail 'the primary context is' \
  'sed:modules/nixos/services/llama-chat.nix:s|default = 204800;|default = 32768;|'
run_case llamachat loadmode-default-none llama-chat-accelerator fail 'lost the load mode' \
  'sed:modules/nixos/services/llama-chat.nix:s|default = "mmap";|default = "none";|'
run_case llamachat lazy-unconditional llama-chat-accelerator fail 'still carries --lazy-mode' \
  'sed:modules/nixos/services/llama-chat.nix:s|lib.optionalString (cfg.loadMode == "mmap") " --lazy-mode on"|" --lazy-mode on"|'
run_case llamachat memorymax-48g llama-chat-accelerator fail 'MemoryMax no longer clears' \
  'sed:modules/nixos/services/llama-chat.nix:s|default = "64G";|default = "48G";|'
run_case llamachat paperless-fallback-stale llama-chat-accelerator fail "no longer falls back to the brain's id" \
  'sed:modules/nixos/services/paperless-gpt.nix:s|or "qwen4-35b-a3b-uncensored"|or "qwen3.6-35b-a3b-aggressive"|'
run_case llamachat bench-fallback-stale llama-chat-accelerator fail "no longer names the brain's shard 1" \
  'sed:scripts/bench-cold-load.sh:s|Qwen4-35B-A3B-Uncensored-AD-Q5_K_M-00001-of-00002\.gguf|Qwen3.6-35B-A3B-Uncensored-HauhauCS-Aggressive-Q4_K_P.gguf|'
# The slot rendering (services.llama-chat.slots, 2026-12-11) is pinned in the
# same check: the router's explicit `--parallel N --no-kv-unified` on the
# default posture, slots x ctxSize in the generated preset (read at the
# artifact level), on the single-model command line and on a secondary model,
# and both cpu command lines free of those flags. One mutation per leg. The
# default-flip leg moves the option's default to 4 and must stop at the
# default pin: a flip through the default would ride every deploy. These pins
# take their expected contexts from the evals, so the ctx-below-gate leg
# above still fails with presetCheck's own marker. The last leg is the
# igpu-only assertion, on the evo-x2 toplevel eval.
run_case llamachat slots-auto-parallel llama-chat-accelerator fail 'lost --parallel 1 --no-kv-unified' \
  'sed:modules/nixos/services/llama-chat.nix:s|" --parallel [^"]* --no-kv-unified"|""|'
run_case llamachat slots-default-flip llama-chat-accelerator fail 'lost --parallel 1 --no-kv-unified' \
  'sed:modules/nixos/services/llama-chat.nix:/slots = lib\.mkOption {/,/^        };/s|default = 1;|default = 4;|'
run_case llamachat slots-preset-context llama-chat-accelerator fail "multi preset's primary context is not slots x ctxSize" \
  'sed:modules/nixos/services/llama-chat.nix:s|c = nSlots \* cfg.ctxSize;|c = cfg.ctxSize;|'
run_case llamachat slots-single-context llama-chat-accelerator fail 'single-model context is not slots x ctxSize' \
  'sed:modules/nixos/services/llama-chat.nix:s| --ctx-size ${toString (nSlots \* cfg.ctxSize)}| --ctx-size ${toString cfg.ctxSize}|'
run_case llamachat slots-extra-context llama-chat-accelerator fail "secondary model's context is not slots x ctxSize" \
  'sed:modules/nixos/services/llama-chat.nix:s|c = nSlots \* m.ctxSize;|c = m.ctxSize;|'
run_case llamachat slots-count-context-drift llama-chat-accelerator fail 'single-model context is not slots x ctxSize' \
  'sed:modules/nixos/services/llama-chat.nix:s|nSlots = if onIgpu then cfg.slots else 1;|nSlots = if onIgpu then cfg.slots + 1 else 1;|'
run_case llamachat slots-cpu-unified llama-chat-accelerator fail 'default single-model command line gained --parallel or --kv-unified' \
  'sed:modules/nixos/services/llama-chat.nix:s| --ctx-size ${toString (nSlots \* cfg.ctxSize)}| --ctx-size ${toString (nSlots * cfg.ctxSize)} --kv-unified|'
run_case llamachat slots-cpu-parallel llama-chat-accelerator fail 'cpu: ExecStart gained --parallel or --kv-unified' \
  'sed:modules/nixos/services/llama-chat.nix:s|lib.optionalString onIgpu ($|lib.optionalString true (|'
eval_case llamachat slots-on-cpu fail 'services\.llama-chat\.slots applies to accelerator' \
  'sed:platforms/nixos/system/configuration.nix:s|llama-chat\.accelerator = "igpu";|llama-chat.accelerator = "cpu"; llama-chat.slots = 4;|'
# ── llamathink: the crush thinking lens (llama-chat.nix + _llama-chat-crush.nix,
# 2026-12-13) ──
# Pinned in the llama-chat-accelerator check (its cases and crushLensCheck):
# the lens's enable_thinking extra body (without it the reasoning_effort crush
# sends for a record with levels is an HTTP 500 on llama-chat), its
# --thinking always (crush sends reasoning_effort only for a record that
# declares reasoning), the levels on its model line, and its default effort
# (a level the brain's template does not list is an HTTP 400 on every request,
# so llama-chat.nix asserts it first, together with a non-empty level list;
# those two halves are the eval legs, on the evo-x2 toplevel). The plain lens must stay free of every thinking field.
# One mutation per leg; its own group so the legs run alone
# (CASES=llamathink). A brain swap moves the default-effort legs with the
# template. The last leg is the comment-only control.
run_case llamathink lens-extra-body-off llama-chat-accelerator fail 'no longer lifts the server.s thinking default' \
  'sed:modules/nixos/services/_llama-chat-crush.nix:s|"enable_thinking":true|"enable_thinking":false|'
run_case llamathink lens-thinking-never llama-chat-accelerator fail 'thinking lens model line changed' \
  'sed:modules/nixos/services/_llama-chat-crush.nix:s|--thinking always|--thinking never|'
run_case llamathink lens-levels-unparsable llama-chat-accelerator fail 'thinking lens model line changed' \
  'sed:modules/nixos/services/_llama-chat-crush.nix:s|--reasoning-level|--reasoning-leve|'
run_case llamathink lens-default-effort-moved llama-chat-accelerator fail 'the lens.s default effort is no longer high' \
  'sed:modules/nixos/services/llama-chat.nix:s|default = "high";|default = "xhigh";|'
run_case llamathink plain-lens-thinks llama-chat-accelerator fail 'the plain lens carries a thinking field' \
  'sed:modules/nixos/services/_llama-chat-crush.nix:/^    model add llama-chat\//s|--default-max-tokens|--thinking always --default-max-tokens|'
eval_case llamathink lens-effort-outside-levels fail 'reasoningEffort \(.*\) must be one of the non-empty services\.llama-chat\.reasoningEfforts' \
  'sed:platforms/nixos/system/configuration.nix:s|llama-chat\.accelerator = "igpu";|llama-chat.accelerator = "igpu"; llama-chat.reasoningEffort = "max";|'
eval_case llamathink lens-no-levels fail 'reasoningEffort \(.*\) must be one of the non-empty services\.llama-chat\.reasoningEfforts \(\[\] \(empty\)\)' \
  'sed:platforms/nixos/system/configuration.nix:s|llama-chat\.accelerator = "igpu";|llama-chat.accelerator = "igpu"; llama-chat.reasoningEfforts = [];|'
run_case llamathink render-control llama-chat-accelerator pass '' \
  'append:modules/nixos/services/_llama-chat-crush.nix:# llamathink control'
run_case llamachat render-control llama-chat-accelerator pass '' \
  'append:modules/nixos/services/llama-chat.nix:# llamachat render control'

# ── llamammproj: the projector (lib/llama-mmproj.nix, llama-chat.nix,
# 2026-12-21) ──
# Owner directive: "--mmproj is always added for all llama models that support
# it". The option's defaults, the router's runtime preset and the wrapper's
# behaviour are pinned by checks.x86_64-linux.llama-mmproj; each leg mutates
# ONE of them and must fail that check's BUILD with its own marker (an eval
# error does not count), the last leg is the comment control. The host legs
# run the evo-x2 toplevel eval, where the extraArgs refusal fires (a projector
# flag there is stripped from every child; the last leg is the comment
# control).
run_case llamammproj brain-default-auto llama-mmproj fail 'the brain requires its projector by default' \
  'sed:modules/nixos/services/llama-chat.nix:s|libHelpers\.llamaMmproj\.option true "the primary model (modelPath)"|libHelpers.llamaMmproj.option null "the primary model (modelPath)"|'
run_case llamammproj catalogue-default-require llama-mmproj fail 'a catalogue model is text-only without a projector by default' \
  'sed:modules/nixos/services/llama-chat.nix:s|libHelpers\.llamaMmproj\.option null "this catalogue model (path)"|libHelpers.llamaMmproj.option true "this catalogue model (path)"|'
run_case llamammproj router-loads-template llama-mmproj fail 'loads the preset ExecStartPre writes' \
  'sed:modules/nixos/services/llama-chat.nix:s|--models-preset \${modelsRuntimeIni}|--models-preset ${modelsIni}|'
run_case llamammproj runtime-directory-moved llama-mmproj fail 'a runtime directory holds that preset' \
  'sed:modules/nixos/services/llama-chat.nix:s|RuntimeDirectory = lib\.mkIf cfg\.router\.enable modelsRuntimeDir;|RuntimeDirectory = lib.mkIf cfg.router.enable "llama-chat-elsewhere";|'
run_case llamammproj exec-wrapper-silent llama-mmproj fail 'llama-mmproj exec selftest FAILED' \
  'sed:lib/llama-mmproj.nix:s|set -- "\$@" --mmproj "\$projector"|set -- "$@"|'
run_case llamammproj require-never-refuses llama-mmproj fail 'llama-mmproj (exec|preset) selftest FAILED' \
  'sed:lib/llama-mmproj.nix:s|if \[ "\$mode" = require \]; then|if [ "$mode" = never ]; then|'
run_case llamammproj finder-ignores-magic llama-mmproj fail 'llama-mmproj exec selftest FAILED' \
  'sed:lib/llama-mmproj.nix:s|!= "GGUF" \]; then|= "GGUF" ]; then|'
run_case llamammproj preset-add-lost llama-mmproj fail 'the projector lines of the written preset differ' \
  'sed:lib/llama-mmproj.nix:s|if (inside && !have) print line|if (0 \&\& inside \&\& !have) print line|'
# The vision servers and kaby carry the same rule; their own checks pin it.
run_case llamammproj vlm-assertion-gone llama-vlm-accelerator fail 'a projector named as a path that is not there is not caught by an assertion' \
  'sed:modules/nixos/services/llama-vlm.nix:s|++ llamaMmproj\.assertions "services\.llama-vlm\.servers\.\\"\${name}\\"\.mmproj" s\.modelPath (mmprojOf s)|++ [ ]|'
run_case llamammproj kaby-assertion-gone kaby-config fail 'ai: a projector that is not there is not caught by an assertion' \
  'sed:platforms/nixos/kaby/default.nix:s|++ llamaMmproj\.assertions "kaby\.ai\.mmproj" (toString llamaModel) cfg\.ai\.mmproj;|++ [ ];|'
run_case llamammproj kaby-server-unwrapped kaby-config fail 'ai: the server starts through llama-mmproj-exec' \
  'sed:platforms/nixos/kaby/default.nix:s|ExecStart = llamaMmproj\.execStart mmprojBin cfg\.ai\.mmproj (toString llamaModel) (|ExecStart = (|'
run_case llamammproj control llama-mmproj pass '' \
  'append:lib/llama-mmproj.nix:# llamammproj control'
run_case llamammproj vlm-control llama-vlm-accelerator pass '' \
  'append:modules/nixos/services/llama-vlm.nix:# llamammproj vlm control'
run_case llamammproj kaby-control kaby-config pass '' \
  'append:platforms/nixos/kaby/default.nix:# llamammproj kaby control'
# The host names its llama-chat options one per line (llama-chat.<option>), so
# the projector flag is inserted after one of them with mkForce.
eval_case llamammprojhost extraargs-flag fail 'must not carry a projector flag' \
  'sed:platforms/nixos/system/configuration.nix:/^      llama-chat\.rocblasHipblaslt = true;$/a\      llama-chat.extraArgs = lib.mkForce [ "--mmproj /data/models/llm/x.gguf" ];'
eval_case llamammprojhost comment-control pass - \
  'append:platforms/nixos/system/configuration.nix:# llamammprojhost control'

# ── mediaatlasoidc: the hub's Pocket ID wiring assertions (media-atlas.nix,
# 2026-12-06) ──
# Three surfaces must describe ONE OAuth client or every sign-in fails at
# runtime with no eval symptom: the hub's --auth-oidc-* values, the secret
# file the provisioner writes, and the provisioned Pocket ID client row
# (id, PKCE, callback). The coherence assertion pins the row as LITERALS,
# so it must also catch a mutation that moves the shared binding (the drift
# the single-binding design exists to prevent). Legs: hub issuer drifted,
# client id renamed on BOTH sides, PKCE disabled on the row, provider key
# renamed (the callback path drifts with it), and the passkey-only posture
# (upstream ships it with open registration). All are config.assertions, so
# the toplevel eval is where they fire; the last leg is the comment control.
eval_case mediaatlasoidc issuer-drifted fail 'Pocket ID wiring is incoherent' \
  'sed:modules/nixos/services/media-atlas.nix:s|issuer = "https://auth\.|issuer = "https://id.example"; # "https://auth.|'
eval_case mediaatlasoidc client-id-renamed-both-sides fail 'Pocket ID wiring is incoherent' \
  'sed:modules/nixos/services/media-atlas.nix:s|oidcClientId = "media-atlas";|oidcClientId = "media-atlas-drifted";|'
eval_case mediaatlasoidc pkce-disabled fail 'Pocket ID wiring is incoherent' \
  'sed:modules/nixos/services/media-atlas.nix:s|^ *pkceEnabled = true;|                  pkceEnabled = false;|'
eval_case mediaatlasoidc provider-key-renamed fail 'Pocket ID wiring is incoherent' \
  'sed:modules/nixos/services/media-atlas.nix:s|oidcProviderKey = "pocket-id";|oidcProviderKey = "pocketid";|'
eval_case mediaatlasoidc hub-passkey-only fail 'needs Pocket ID provisioning' \
  'sed:modules/nixos/services/media-atlas.nix:s|(config.services.pocket-id-config.provision.enable or false);|false;|'
eval_case mediaatlasoidc comment-control pass - \
  'append:modules/nixos/services/media-atlas.nix:# mediaatlasoidc control'

# ── sdimage: the Pi's root partition grows itself (platforms/nixos/rpi3,
# 2026-12-06) ──
# nixpkgs' sd-image unit hands sfdisk a blank-padded partition number and
# every fresh card stayed at 2.4 GB; the Pi module forces a corrected
# ExecStart. The check is the unit's own rpi3-dns eval (never a toplevel):
# the script behind ExecStart must pipe the number through tr, keep the
# sfdisk/resize2fs grow steps and stay a oneshot. Leg 2 removes the tr pipe
# in a throwaway copy (the upstream shape) and the check must fail.
# The flake prints its input-pin trace on every eval: stderr stays out of
# the captured output or the path and JSON would be unparsable.
sdimage_check() {
  local dir="$1" path status=0
  # The flake prints its input-pin trace on every eval: stderr stays out of
  # the captured output or the path/JSON would be unparsable.
  path=$(nix build --impure --no-link --print-out-paths \
    --expr "(builtins.getFlake \"path:$dir\").nixosConfigurations.\"rpi3-dns\".config.systemd.services.expand-root-partition.serviceConfig.ExecStart" 2>/dev/null) || {
      say "FAIL [sdimage]: ExecStart script did not build/eval: $(grep -m2 -E 'error:' <<<"$path")"
      return 1
    }
  local script flat
  script=$(cat "$path")
  # The partNum pipeline spans three script lines: flatten before matching.
  flat=$(tr -s '\n' ' ' <<<"$script")
  if ! grep -q "MAJ:MIN.*gawk.*tr -d '\[:space:\]'" <<<"$flat"; then
    say "FAIL [sdimage]: expand-root-partition must strip blanks from the lsblk partition number"
    status=1
  fi
  if ! grep -qF 'sfdisk -N"$partNum" --no-reread "$bootDevice"' <<<"$script" ||
    ! grep -qF 'resize2fs "$rootPart"' <<<"$script" ||
    ! grep -qF 'set -e' <<<"$script" ||
    ! bash -n "$path" 2>/dev/null; then
    say "FAIL [sdimage]: expand-root-partition must still grow the partition and the filesystem"
    status=1
  fi
  local unit
  unit=$(nix eval --impure --json \
    --expr "let s = (builtins.getFlake \"path:$dir\").nixosConfigurations.\"rpi3-dns\".config.systemd.services.expand-root-partition; in [ s.serviceConfig.Type s.unitConfig.ConditionPathExists ]" 2>/dev/null) ||
    unit='["eval-error"]'
  if [ "$unit" != '["oneshot","/nix-path-registration"]' ]; then
    say "FAIL [sdimage]: expand-root-partition must stay upstream's oneshot (got $unit)"
    status=1
  fi
  return "$status"
}

if [ -z "$FILTER" ] || [[ ",$FILTER," == *,sdimage,* ]]; then
  dir=$(make_copy "sdimage-pristine")
  if out=$(sdimage_check "$dir" 2>&1); then
    say "PASS [sdimage/override-present]: Pi expand-root-partition strips the partition number blanks and still grows"
    passed=$((passed + 1))
  else
    say "FAIL [sdimage/override-present]: the override's contract is not met:"
    sed 's/^/    /' <<<"$out"
    failed=$((failed + 1))
  fi
  dir=$(make_copy "sdimage-tr-dropped")
  if apply_mutations "$dir" \
    "sed:platforms/nixos/rpi3/default.nix:s#^      | \${lib.getExe' pkgs.coreutils \"tr\"} -d '\[:space:\]')\$#      )#"; then
    if out=$(sdimage_check "$dir" 2>&1); then
      say "FAIL [sdimage/tr-dropped]: check stayed green without the tr pipe (marker: must strip blanks from the lsblk partition number)"
      failed=$((failed + 1))
    elif grep -q 'must strip blanks from the lsblk partition number' <<<"$out"; then
      say "PASS [sdimage/tr-dropped]: check failed with the expected marker"
      passed=$((passed + 1))
    else
      say "FAIL [sdimage/tr-dropped]: check failed but without the blank-stripping marker:"
      sed 's/^/    /' <<<"$out"
      failed=$((failed + 1))
    fi
  else
    failed=$((failed + 1))
  fi
fi

# parca: the eBPF agent's sandbox contract, pinned by config.assertions in
# parca.nix. Transient-unit trials on evo-x2 (2026-12-09) showed each of the
# three settings alone stops the tracer at start ("open /proc/kallsyms:
# permission denied", "unable to read kallsyms addresses"). The audit reads
# the merged unit, so any author shape must fire.
eval_case parca agent-kernel-logs-masked fail 'services.parca-agent must keep' \
  'sed:modules/nixos/services/parca.nix:s|ProtectKernelLogs = false;|ProtectKernelLogs = true;|'
eval_case parca agent-kernel-tunables-masked fail 'services.parca-agent must keep' \
  'sed:modules/nixos/services/parca.nix:s|ProtectKernelTunables = false;|ProtectKernelTunables = true;|'
eval_case parca agent-syslog-dropped fail 'services.parca-agent must keep' \
  'sed:modules/nixos/services/parca.nix:s|CAP_IPC_LOCK CAP_SYSLOG|CAP_IPC_LOCK|'
# The server's state directory is the hot-db mountpoint: DynamicUser would
# replace it with a symlink (the 2026-12-01 emergency-boot class).
eval_case parca server-dynamic-user fail 'services.parca: the server must not use DynamicUser' \
  'sed:modules/nixos/services/parca.nix:s|User = "parca";|User = "parca"; DynamicUser = true;|'
# Transient-unit probes of the unit shapes (2026-12-09, same day). The
# server resolves its default --storage-path ("data") against a working
# directory of /, and its network edge is the unit, not its flags. The
# storage-path pattern is line-anchored: the plain string also sits inside
# the assertion it is meant to trip, and an unanchored sed rewrites both.
eval_case parca server-storage-path-dropped fail 'services.parca: ExecStart must pass --storage-path' \
  'sed:modules/nixos/services/parca.nix:s|^ *"--storage-path=.*|        "--storage-path=/tmp"|'
eval_case parca server-network-opened fail 'services.parca: the server must keep IPAddressDeny=any' \
  'sed:modules/nixos/services/parca.nix:s|IPAddressDeny = "any";|IPAddressDeny = "none";|'
# Green control (own group so it runs beside the fail legs): a comment-only
# mutation must leave the toplevel eval green.
eval_case parca-control comment-control pass '' \
  'sed:modules/nixos/services/parca.nix:1s|^# Runbook: docs/services/parca.md$|# Runbook: docs/services/parca.md (control)|'

# hydra: the sign-in layer and the DNS name, pinned by integration.nix's
# assertions (a native OIDC client behind a forward-auth vHost is the
# double-auth loop; a name absent from dns-local.nix is served by neither
# resolver), and the IO-tier census entry of the pool-leaf creator.
eval_case hydra oidc-behind-forward-auth fail 'register a native OIDC client .oidc. behind vHost.layer' \
  'sed:modules/nixos/services/hydra.nix:s|vHost.layer = "plain";|vHost.layer = "protected";|'
eval_case hydra dns-name-dropped fail 'subdomain.s. missing from platforms/common/dns-local.nix' \
  'sed:platforms/common/dns-local.nix:/^    "hydra"$/d'
eval_case hydra backup-dir-tier-census-dropped fail 'io-tier-coverage-audit: boot-gated unit.s. without an IO tier' \
  'sed:modules/nixos/services/io-tier-coverage-audit.nix:/^            "hydra-backup-dir"$/d'
eval_case hydra builder-floor-negative fail 'storeFreePercentFloor. is not of type .nonnegative integer' \
  'sed:modules/nixos/services/hydra.nix:s|^            default = 3.0;$|            default = -1.0;|'
# Green control: a comment-only mutation must leave the toplevel eval green.
eval_case hydra-control comment-control pass '' \
  'sed:modules/nixos/services/hydra.nix:1s|^# Runbook: docs/services/hydra.md$|# Runbook: docs/services/hydra.md (control)|'

# home-assistant: the network edge and the purpose of the deployment,
# pinned by config.assertions in home-assistant.nix (scratch boots
# 2026-12-11). The trusted_proxies pattern is indentation-anchored: the
# bare "::1" also sits in the assertion's own loopback allowlist.
eval_case homeassistant bind-widened fail 'services.home-assistant: http.server_host must stay' \
  'sed:modules/nixos/services/home-assistant.nix:s|server_host = "127.0.0.1";|server_host = "0.0.0.0";|'
eval_case homeassistant lan-trusted-as-proxy fail 'services.home-assistant: http.trusted_proxies must list loopback addresses only' \
  'sed:modules/nixos/services/home-assistant.nix:s|^          "::1"$|          "::1" "192.168.1.0/24"|'
eval_case homeassistant port-decoupled fail 'services.home-assistant: http.server_port must be the registered port' \
  'sed:modules/nixos/services/home-assistant.nix:s|server_port = port;|server_port = 8118;|'
eval_case homeassistant shelly-dropped fail 'services.home-assistant: extraComponents must carry' \
  'sed:modules/nixos/services/home-assistant.nix:/^            "shelly"$/d'
eval_case homeassistant xiaomi-ble-dropped fail 'extraComponents must carry "xiaomi_ble"' \
  'sed:modules/nixos/services/home-assistant.nix:/^            "xiaomi_ble"$/d'
# The way the monitor is read (mode and interval) must reach the unit of
# Home Assistant: the library reads it from the environment when imported.
# The second leg sets an interval on evo-x2 first, because the tree leaves
# the option at its default and a default hands no line to the unit.
eval_case homeassistant monitor-settings-dropped fail 'does not hand the mode to Home Assistant' \
  'sed:modules/nixos/services/home-assistant.nix:/XIAOMI_BLE_LYWSD03MMC_MODE=/d'
eval_case homeassistant monitor-interval-dropped fail 'does not hand the poll interval to Home Assistant' \
  'sed:platforms/nixos/system/configuration.nix:s|xiaomiMonitor.enable = true;|xiaomiMonitor.enable = true;\n            xiaomiMonitor.pollIntervalSeconds = 300;|' \
  'sed:modules/nixos/services/home-assistant.nix:/XIAOMI_BLE_LYWSD03MMC_INTERVAL=/d'
# The HTTP settings belong in the store the unit seeds, never in YAML: an
# http block in configuration.yaml is staged as a trial that restarts the
# server onto the default bind five minutes later (Home Assistant 2026.12).
eval_case homeassistant http-in-yaml fail 'services.home-assistant.config must not carry an http block' \
  'sed:modules/nixos/services/home-assistant.nix:s|config = haConfig;|config = haConfig // { http = { server_host = "0.0.0.0"; }; };|'
# The coordinates of the home are sops secrets: this repository is public.
eval_case homeassistant location-in-yaml fail 'services.home-assistant.config must not carry latitude or longitude under homeassistant' \
  'sed:modules/nixos/services/home-assistant.nix:s|country = "PL";|country = "PL"; latitude = 52.0; longitude = 21.0;|'
# The GPS zones are one sops secret: this repository is public.
eval_case homeassistant zone-in-yaml fail 'services.home-assistant.config must not carry a zone block' \
  'sed:modules/nixos/services/home-assistant.nix:s|config = haConfig;|config = haConfig // { zone = [ { name = "Gym"; latitude = 52.0; longitude = 21.0; } ]; };|'
# The build-time gate, one leg per class Home Assistant's check reports a
# rejected config in (read the module header), each pinned to the report line
# of that class: a rejection it only logs (an unknown key in a template
# sensor), a warning keyed by the component (a utility_meter cycle that does
# not exist) and a collected error (a country code that does not exist; the
# NixOS option type stops a bad unit_system before the gate). The last leg
# restores Home Assistant's exact package pins inside the gate: utility_meter
# is then skipped silently again (nixpkgs ships cronsim at another version),
# and only the gate's own "names this component" rule can fail the build.
build_case homeassistant logged-rejection 'config.services.home-assistant.configCheck' fail "homeassistant.config \(ERROR\): Invalid config for 'template'" \
  'sed:modules/nixos/services/home-assistant.nix:s|unit_of_measurement = "W";|unit_of_measurment = "W";|'
build_case homeassistant component-warning 'config.services.home-assistant.configCheck' fail "utility_meter: Invalid config for 'utility_meter' at configuration.yaml" \
  'sed:modules/nixos/services/home-assistant.nix:s|"monthly"|"fortnightly"|'
build_case homeassistant collected-error 'config.services.home-assistant.configCheck' fail "homeassistant: Invalid config for 'homeassistant' at configuration.yaml" \
  'sed:modules/nixos/services/home-assistant.nix:s|country = "PL";|country = "XX";|'
build_case homeassistant named-unvalidated 'config.services.home-assistant.configCheck' fail 'utility_meter: configuration.yaml names this component and the config check did not validate it' \
  'sed:modules/nixos/services/home-assistant.nix:s|"is_installed", present_at_any_version|"is_installed", exact_pin_met|'
# Pocket ID sign-in (2026-12-13). Four halves must stay together: the YAML
# key the auth_oidc component reads, the component in the unit, the Pocket ID
# client the registry entry registers (id, callback, public, PKCE) and the
# password provider whose account the Pocket ID identity links to. Pocket ID
# refuses a client it does not know at sign-in, with an error page, so a
# dropped registration is an assertion here, not a failed sign-in at the
# owner's next visit.
eval_case homeassistant pocket-id-client-dropped fail 'services.home-assistant: Pocket ID sign-in is on, but the Pocket ID client it needs is not registered' \
  'sed:modules/nixos/services/home-assistant.nix:s|              if cfg.pocketId.enable then|              if false then|'
eval_case homeassistant oidc-callback-drift fail 'services.home-assistant: Pocket ID sign-in is on, but the Pocket ID client it needs is not registered' \
  'sed:modules/nixos/services/home-assistant.nix:s|callbackURLs = \[ "${url}/auth/oidc/callback" \];|callbackURLs = [ "${url}/auth/oidc/callbac" ];|'
eval_case homeassistant oidc-client-split fail 'the registry entry must register the client configuration.yaml names' \
  'sed:modules/nixos/services/home-assistant.nix:s|          client_id = cfg.pocketId.clientId;|          client_id = "home-assistant-2";|'
eval_case homeassistant oidc-component-dropped fail 'services.home-assistant.customComponents must carry auth_oidc while Pocket ID sign-in is on' \
  'sed:modules/nixos/services/home-assistant.nix:s|customComponents = lib.optionals cfg.pocketId.enable \[|customComponents = lib.optionals false [|'
eval_case homeassistant password-login-dropped fail 'must not name auth_providers under homeassistant while Pocket ID sign-in is on' \
  'sed:modules/nixos/services/home-assistant.nix:s|          name = "Home";|          auth_providers = [ { type = "command_line"; } ]; name = "Home";|'
# The rollback lever: with the sign-in off the module must still evaluate
# (password login only: the registry entry carries no client, the package
# carries no component). An empty set where the client was failed the eval
# here on 2026-12-13.
eval_case homeassistant pocket-id-off pass '' \
  'sed:modules/nixos/services/home-assistant.nix:s|default = true;|default = false;|'
# The config gate must see the custom component: without the link in the
# gate's scratch config dir, Home Assistant's check cannot validate the
# auth_oidc key and fails the build.
build_case homeassistant oidc-component-unlinked 'config.services.home-assistant.configCheck' fail 'auth_oidc' \
  'sed:modules/nixos/services/home-assistant.nix:/ln -s "\$customComponentsDir" config\/custom_components/d'
# An integration the owner adds in the UI is loaded the way a config flow
# loads it, in the module path the unit gets. apple_tv is known to the
# package but pyatv is not in the unit's path (cast is, with announcements).
build_case homeassistant unloadable-flow 'config.services.home-assistant.configCheck' fail "apple_tv: Home Assistant cannot load it" \
  'sed:modules/nixos/services/home-assistant.nix:s|                for domain in domains:$|                for domain in domains + ["apple_tv"]:|'
# A template on integration_entities() renders once and never follows a plug
# added in the UI afterwards (2026-12-13: 0.0 W for as long as the instance ran).
build_case homeassistant template-on-integration-entities 'config.services.home-assistant.configCheck' fail 'integration_entities\(' \
  'sed:modules/nixos/services/home-assistant.nix:s|{% set sensors = states.sensor |{% set sensors = integration_entities("shelly") + states.sensor |'
# The dashboard may only name entities this module defines: a typo would be
# a card reading "Entity not found" and no error anywhere at build time.
eval_case homeassistant dashboard-unknown-entity fail 'the Energy cost dashboard names an entity' \
  'sed:modules/nixos/services/home-assistant.nix:s|tile "sensor.metered_plug_power" "Power now"|tile "sensor.metered_plug_powers" "Power now"|'
# The gate proves every service a script action names against the deployed
# package (2026-12-16): Home Assistant's own check stays green on a service
# the package does not have, and the script then fails on every call.
build_case homeassistant action-unknown 'config.services.home-assistant.configCheck' fail 'script.announce -> tts.speakx: not a service of Home Assistant' \
  'sed:modules/nixos/services/home-assistant.nix:s|action = "tts.speak";|action = "tts.speakx";|'
# The gate proves every card feature the dashboard names against the deployed
# frontend's registry (2026-12-16: a "text-input" feature rendered as a red
# "Configuration error" chip on the live view while every gate was green).
build_case homeassistant feature-unknown 'config.services.home-assistant.configCheck' fail 'dashboard feature type \\?"?text-input\\?"?: not a card feature of the deployed frontend' \
  'sed:modules/nixos/services/home-assistant.nix:s|name = "Text to say";|name = "Text to say";\n                    features = [ { type = "text-input"; } ];|'
# The Airspace dashboard (2026-12-21). The gate loads the custom component
# the way the integration's config flow will (flightradar24 has no YAML
# key), and proves that the `custom:` card the dashboard names is defined by
# a resource this configuration registers: a typo there is "Custom element
# doesn't exist" in the browser and nothing at build time. The component
# legs: a package with an empty manifest in its place must fail the gate;
# dropping it while the dashboard is on must fail eval; coordinates in the
# card must fail eval (this repository is public); and the dashboard off
# must still evaluate.
build_case haairspace airspace-component-broken 'config.services.home-assistant.configCheck' fail 'flightradar24: Home Assistant cannot load it' \
  'sed:modules/nixos/services/home-assistant.nix:s|\[ pkgs.home-assistant-custom-components.flightradar24 \];|[ ((pkgs.writeTextDir "custom_components/flightradar24/manifest.json" "{}") // { isHomeAssistantComponent = true; domain = "flightradar24"; }) ];|'
build_case haairspace airspace-card-unregistered 'config.services.home-assistant.configCheck' fail 'no Lovelace resource of this configuration provides it' \
  'sed:modules/nixos/services/home-assistant.nix:s|card = "airspace-3d-card";|card = "airspace-3d-cardx";|'
build_case haairspace airspace-card-typo 'config.services.home-assistant.configCheck' fail 'no Lovelace resource of this configuration provides it' \
  'sed:modules/nixos/services/home-assistant.nix:s|type = "custom:airspace-3d-card";|type = "custom:airspace-3d-car";|g'
eval_case haairspace airspace-component-dropped fail 'must carry flightradar24 while the Airspace dashboard is on' \
  'sed:modules/nixos/services/home-assistant.nix:s|++ lib.optionals cfg.airspace.enable \[ pkgs.home-assistant-custom-components.flightradar24 \];|++ lib.optionals false [ pkgs.home-assistant-custom-components.flightradar24 ];|'
eval_case haairspace airspace-coordinates-in-card fail 'must not carry latitude or longitude' \
  'sed:platforms/nixos/system/configuration.nix:s|airspace.enable = true;|airspace.enable = true;\n            airspace.card.latitude = 52.0;|'
eval_case haairspace airspace-off pass '' \
  'sed:platforms/nixos/system/configuration.nix:s|airspace.enable = true;|airspace.enable = false;|'
# Green control (own group so it runs beside the fail legs): a comment-only
# mutation must leave the toplevel eval green.
eval_case haairspace-control comment-control pass '' \
  'sed:modules/nixos/services/home-assistant.nix:1s|^# Runbook: docs/services/home-assistant.md$|# Runbook: docs/services/home-assistant.md (control).|'
# The Grimmory integration (services.grimmory): the config gate loads its
# config flow, the service's switch installs the component, and the unit
# carries the root step that seeds its config entry from the sops admin
# account. A broken package must fail the gate; dropping the component or the
# seeding step must fail eval; Grimmory off must still evaluate.
build_case hagrimmory component-broken 'config.services.home-assistant.configCheck' fail 'grimmory: Home Assistant cannot load it' \
  'sed:modules/nixos/services/home-assistant.nix:s|(pkgs.callPackage ../../../pkgs/home-assistant-grimmory.nix { })|((pkgs.writeTextDir "custom_components/grimmory/manifest.json" "{}") // { isHomeAssistantComponent = true; domain = "grimmory"; })|'
eval_case hagrimmory component-dropped fail 'must carry grimmory while services.grimmory is enabled' \
  'sed:modules/nixos/services/home-assistant.nix:s|++ lib.optionals grimmoryEnabled \[|++ lib.optionals false [|'
eval_case hagrimmory entry-step-dropped fail 'the unit does not carry the root step that seeds the Grimmory config entry' \
  'sed:modules/nixos/services/home-assistant.nix:s|(lib.mkIf grimmoryEntryEnabled {|(lib.mkIf false {|'
eval_case hagrimmory grimmory-off pass '' \
  'sed:platforms/nixos/system/configuration.nix:s|grimmory.enable = true;|grimmory.enable = false;|'
eval_case hagrimmory-control comment-control pass '' \
  'sed:modules/nixos/services/home-assistant.nix:1s|^# Runbook: docs/services/home-assistant.md$|# Runbook: docs/services/home-assistant.md (control).|'
# The display sensors read the display-telemetry sampler's file: without the
# sampler they would be unavailable for good and nothing would say why
# (2026-12-14). The mutation turns the sampler off where evo-x2 enables it.
eval_case homeassistant displays-without-sampler fail 'services.home-assistant.displays needs services.display-telemetry' \
  'sed:platforms/nixos/system/configuration.nix:/^      display-telemetry = {$/{n;s|enable = true;|enable = false;|}'
# A `//` on the top-level config replaces a whole key: joining the display
# sensors to haConfig that way dropped template.sensor with it, every metered
# plug sensor gone, and the config gate stayed green (2026-12-14, the freeze
# #67 shallow-merge class). The dashboard assertion is what names it.
eval_case homeassistant display-sensors-replace-plug-sensors fail 'the Energy cost dashboard names an entity' \
  'sed:modules/nixos/services/home-assistant.nix:s|^        sensor = hoursSensors;$|        sensor = hoursSensors; template = { binary_sensor = [ plugLoadSensor ]; };|'
# The sampler reads DDC/CI through the i2c group that hardware.i2c.enable
# creates; without it no unprivileged process on the host can open /dev/i2c-*.
eval_case homeassistant ddc-without-i2c-group fail 'services.display-telemetry: a display with ddc = true needs hardware.i2c.enable' \
  'sed:platforms/nixos/system/configuration.nix:s|hardware.i2c.enable = true;|hardware.i2c.enable = false;|'
# The watchdog ping is a forked systemd-notify: a merge that drops
# NotifyAccess to "exec" brings back the kill loop of generation 1055
# (2026-12-15).
eval_case homeassistant sampler-notify-access-dropped fail 'services.display-telemetry: the unit sets WatchdogSec and pings from a forked child' \
  'sed:modules/nixos/services/display-telemetry.nix:s|NotifyAccess = "all";|NotifyAccess = "exec";|'
# "is startswith" is a filter written as a Jinja test: every structural
# check passes it and the first render fails (monitor_state read unknown
# for ten hours, 2026-12-15). The mutation restores that line.
eval_case homeassistant filter-as-jinja-test fail 'services.home-assistant: a template sensor uses a filter as a Jinja test' \
  'sed:modules/nixos/services/home-assistant.nix:s|default("")).startswith("DisplayPort")|default("")) is startswith("DisplayPort")|'
# Spoken announcements (2026-12-15). The module adds two components and
# script.announce calls them: cast makes the speaker a media player and
# wyoming loads the speech server's entity. A refactor that drops either
# from the list must fail eval, not the owner's first announcement.
eval_case homeassistant announce-cast-dropped fail 'extraComponents must carry "cast" and "wyoming" while announcements are on' \
  'sed:modules/nixos/services/home-assistant.nix:s|^            "cast"$|            # "cast"|'
eval_case homeassistant announce-wyoming-dropped fail 'extraComponents must carry "cast" and "wyoming" while announcements are on' \
  'sed:modules/nixos/services/home-assistant.nix:s|^            "wyoming"$|            # "wyoming"|'
# The speaker fetches every clip from the address in internal_url, and it
# resolves no LAN name and trusts no private certificate: a URL that is not
# the clip address must fail eval here, not at the first announcement.
eval_case homeassistant announce-internal-url-drift fail 'homeassistant.internal_url must be the clip address' \
  'sed:modules/nixos/services/home-assistant.nix:s|          internal_url = if speech.enable then clipAddress else url;|          internal_url = "http://127.0.0.1:8123";|'
# The site at the clip address is the speaker's only path to a clip, and
# only Caddy serves it: switching Caddy off on the host must fail eval.
eval_case homeassistant announce-without-caddy fail 'announcements needs services.caddy' \
  'sed:platforms/nixos/system/configuration.nix:s|caddy.enable = true;|caddy.enable = false;|'
# The speech server is reached on loopback only. Its network edge lives in
# the unit, so a later override that opens it must fail eval: with the
# network open, a voice file missing from the store is fetched into the
# state directory instead of failing the request.
eval_case homeassistant announce-speech-net-open fail 'the speech server must keep IPAddressDeny=any with IPAddressAllow=localhost' \
  'sed:modules/nixos/services/home-assistant.nix:s|              IPAddressAllow = "localhost";|              IPAddressAllow = "0.0.0.0/0";|'
# The clip address is plain HTTP by declaration: a Google Cast device trusts
# no private certificate. An https:// address (the option is read-only, so it
# can only change in the module) is a TLS site for Caddy and must fail eval.
eval_case homeassistant announce-https-clip-address fail 'caddy mint SAN coverage' \
  'sed:modules/nixos/services/home-assistant.nix:s|      clipAddress = "http://${lanIP}:${toString ports.home-assistant-media}";|      clipAddress = "https://192.168.1.150:8120";|'
# Green control (own group so it runs beside the fail legs): a comment-only
# mutation must leave the toplevel eval green.
eval_case homeassistant-control comment-control pass '' \
  'sed:modules/nixos/services/home-assistant.nix:1s|^# Runbook: docs/services/home-assistant.md$|# Runbook: docs/services/home-assistant.md (control)|'

# home-assistant health and backup (home-assistant-health.nix and
# home-assistant-backup.nix, both on for evo-x2): the Health dashboard may only
# name entities its module defines or reads from the phone (the energy
# dashboard's rule; the phone prefix ends in the underscore, so a neighbouring
# slug is still a typo); Home Assistant's own config check rejects an unknown
# key and a characteristic the statistics platform does not know; the
# pool-resident timer must keep its boot-settled trigger; the height helper
# must keep a floor of 0 and NO initial (with initial set Home Assistant never
# restores a value set in the UI and resets it to initial at every start;
# without it the helper restores the last value and falls back to its minimum,
# which must be 0 so the body mass index does not divide by it); the database
# copy must run as the database's owner (as root it failed on the first live
# run, 2026-12-15).
eval_case hahealth dashboard-unknown-entity fail 'the Health dashboard names an entity' \
  'sed:modules/nixos/services/home-assistant-health.nix:s|tile "sensor.body_mass_index" "Body mass index"|tile "sensor.body_mass_indx" "Body mass index"|'
eval_case hahealth dashboard-neighbouring-phone-slug fail 'the Health dashboard names an entity' \
  'sed:modules/nixos/services/home-assistant-health.nix:s|tile "sensor.body_water" "Body water"|tile "sensor.motorola_edge_60x_weight" "Body water"|'
build_case hahealth unknown-template-key 'config.services.home-assistant.configCheck' fail "homeassistant.config \(ERROR\): Invalid config for 'template'" \
  'sed:modules/nixos/services/home-assistant-health.nix:s|unit_of_measurement = "kg";|unit_of_measuremnt = "kg";|'
build_case hahealth unknown-statistic 'config.services.home-assistant.configCheck' fail 'not supported for the configured source sensor' \
  'sed:modules/nixos/services/home-assistant-health.nix:s|state_characteristic = "change";|state_characteristic = "changes";|'
eval_case hahealth timer-without-boot-trigger fail 'home-assistant-backup.timer: OnBootSec must stay 10min' \
  'sed:modules/nixos/services/home-assistant-backup.nix:s|                  OnBootSec = "10min";|                  OnBootSec = "5min";|'
eval_case hahealth height-helper-with-initial fail 'input_number.body_height needs min = 0 and no initial' \
  'sed:modules/nixos/services/home-assistant-health.nix:s|^        min = 0;$|        min = 0;\n        initial = 0;|'
eval_case hahealth height-helper-floor-at-50 fail 'input_number.body_height needs min = 0 and no initial' \
  'sed:modules/nixos/services/home-assistant-health.nix:s|^        min = 0;$|        min = 50;|'
eval_case hahealth db-copy-as-root fail 'home-assistant-backup.service must run as the database.s owner' \
  'sed:modules/nixos/services/home-assistant-backup.nix:s|{ User = dbOwner; }|{ User = "root"; }|'
# Green control (own group so it runs beside the fail legs): a comment-only
# mutation must leave the toplevel eval green.
eval_case hahealth-control comment-control pass '' \
  'sed:modules/nixos/services/home-assistant-health.nix:1s|^# Runbook: docs/services/home-assistant.md$|# Runbook: docs/services/home-assistant.md (control)|'
# Home Assistant sleep (CASES=hasleep so the group never runs without its
# control): the dashboard may name only the module's entities; the
# confirmation must be longer than the settle minutes and the sleep
# confidence above the awake confidence; the Jinja file must keep every
# macro the templates call (a renamed macro passes every gate and fails at
# the first minute of the night) and must not read the text of a macro as a
# condition (a "False" is true to an if: 2026-12-20); the config gate must
# refuse an unknown trigger key.
eval_case hasleep dashboard-unknown-entity fail 'the Sleep dashboard names an entity' \
  'sed:modules/nixos/services/home-assistant-sleep.nix:s|(tile "sensor.${person}_wake_time" "Wake-up")|(tile "sensor.${person}_wake_tim" "Wake-up")|'
eval_case hasleep confirm-not-longer fail 'confirmMinutes \(20\) must be greater than settleMinutes \(20\)' \
  'sed:modules/nixos/services/home-assistant-sleep.nix:/confirmMinutes = lib.mkOption {/,/};/s/default = 30;/default = 20;/'
eval_case hasleep confidence-not-above-awake fail 'confidence \(20\) must be greater than awake \(30\)' \
  'sed:modules/nixos/services/home-assistant-sleep.nix:s|          default = 70;|          default = 20;|'
eval_case hasleep arousal-too-short fail 'arousalMinutes \(1\) must be at least 3' \
  'sed:modules/nixos/services/home-assistant-sleep.nix:/arousalMinutes = lib.mkOption {/,/};/s/default = 10;/default = 1;/'
eval_case hasleep missing-macro fail 'home-assistant-sleep.jinja lacks a macro' \
  'sed:modules/nixos/services/home-assistant-sleep.jinja:s|{% macro tick(|{% macro tickx(|'
eval_case hasleep bare-macro-call fail 'home-assistant-sleep.jinja reads the text of a macro as a condition' \
  'sed:modules/nixos/services/home-assistant-sleep.jinja:s#{% elif minutes(t, used_since) | int >= p.arousal %}#{% elif minutes(t, used_since) >= p.arousal %}#'
build_case hasleep unknown-trigger-key 'config.services.home-assistant.configCheck' fail 'failed to setup triggers and has been disabled' \
  'sed:modules/nixos/services/home-assistant-sleep.nix:s|              minutes = "/1";|              minute = "/1";|'
# The phone's figure belongs to its period alone (2026-12-24): the sensor
# and the wake-up message read the phone's segment through one macro. A
# reader that drops the macro shows a segment from another day again.
eval_case hasleep measured-sensor-without-the-macro fail 'the measured sleep sensor and the wake-up message must both read the' \
  'sed:modules/nixos/services/home-assistant-sleep.nix:s|state = importSleep + measuredSleepState;|state = timestampOf bedtimeHelper;|'
eval_case hasleep measured-message-without-the-macro fail 'the measured sleep sensor and the wake-up message must both read the' \
  'sed:modules/nixos/services/home-assistant-sleep.nix:s|measured = measuredAtWake;|measured = "-1";|'
eval_case hasleep-control comment-control pass '' \
  'sed:modules/nixos/services/home-assistant-sleep.nix:1s|^# Runbook: docs/services/home-assistant.md$|# Runbook: docs/services/home-assistant.md (control)|'

# ── home-assistant labs preview features (labsPreviewFeatures) ──
# A feature id the deployed package does not register must fail the config
# gate: the labs component prunes unknown keys from its store silently at
# the next start, so a typo would be a declaration that never applies and
# no error anywhere. The green control proves the clean declaration (zone.
# improved_presence_detection) passes the same gate.
build_case halabs unknown-feature 'config.services.home-assistant.configCheck' fail 'the deployed package has no such preview feature' \
  'sed:platforms/nixos/system/configuration.nix:s|"zone.improved_presence_detection"|"zone.improved_presense_detection"|'
build_case halabs-control comment-control 'config.services.home-assistant.configCheck' pass '' \
  'sed:platforms/nixos/system/configuration.nix:s|^      home-assistant = {$|      home-assistant = { # control|'

# ── home-assistant Overview (services.home-assistant.overview) ──
# A tile, a label or a shortcut path that names something this configuration
# does not define must fail the eval: each is a bare entity id or path in a
# store no check of Home Assistant reads, so a typo would be a tile that never
# appears, a name nobody sees or a shortcut to an empty page, and no error
# anywhere. The green control is the leg that makes the fail legs mean
# something: a fail leg passes on any eval failure that carries its marker,
# and on 2026-12-17 all three passed while the clean tree threw the same
# assertion (a statistics sensor of the health module was missing from the
# known entities). Read the control first.
# The tile list is anchored without its indentation: the pinned formatter
# sets it by the length of the binding (10 spaces on 2026-12-17, 8 after the
# sleep tile joined and the file was formatted), and a no-op sed is a harness
# bug, not a pass.
eval_case haoverview unknown-tile fail 'the Overview names an entity this module does not define' \
  'sed:modules/nixos/services/home-assistant.nix:s|^ *"sensor.metered_plug_cost_today"$|          "sensor.metered_plug_cost_tomorrow"|'
eval_case haoverview unknown-label fail 'the Overview labels an entity this module does not define' \
  'sed:modules/nixos/services/home-assistant.nix:s|^        "sensor.body_weight".name = "Weight";$|        "sensor.body_wieght".name = "Weight";|'
eval_case haoverview unknown-dashboard fail 'the Overview has a shortcut to a path no dashboard' \
  'sed:modules/nixos/services/home-assistant.nix:s|path = "/energy-cost/speaker";|path = "/energy-cst/speaker";|'
# The sleep flag under the name no module declares (the defect of 2026-12-18 to
# 2026-12-23): false, so the tile, the label and the shortcut are dropped and
# no list names an unknown entity. The assertion on the flag is what throws.
eval_case haoverview sleep-flag-another-name fail 'the sleep module is on and the Overview does not carry' \
  'sed:modules/nixos/services/home-assistant.nix:s|sleepEnabled = config.services.home-assistant.sleep.enable or false;|sleepEnabled = config.services.home-assistant-sleep.enable or false;|'
eval_case haoverview-control comment-control pass '' \
  'sed:modules/nixos/services/home-assistant.nix:s|^      # Nix adds and sets, it never removes: a declared tile or shortcut$|      # Nix adds and sets, it never removes (control): a declared tile or shortcut|'

# ── home-assistant dashboards in YAML mode (the Airspace dashboard's empty week) ──
# A dashboard declared in YAML mode is a file a module renders under
# /etc/home-assistant and the unit's pre-start links into its state
# directory. The Airspace dashboard was declared from generation 1080
# (2026-12-22) and its file was rendered, but no step linked it: Home
# Assistant answered config_not_found to every request and the page was one
# empty card for a week, with no cause named anywhere. The assertion makes a
# declared dashboard whose file nothing renders fail the evaluation, and the
# pre-start links every declared file from one list (the four per-module link
# lines are gone). A fail leg passes on ANY eval failure that carries its
# marker: the control leg is what makes it mean something; read it first.
eval_case hadashlink orphan-dashboard fail 'a dashboard in YAML mode names a file nothing renders under /etc/home-assistant' \
  'sed:modules/nixos/services/home-assistant.nix:s|^        // (lib.optionalAttrs cfg.airspace.enable {$|        // { "orphan" = { mode = "yaml"; filename = "orphan.yaml"; title = "Orphan"; show_in_sidebar = true; }; } // (lib.optionalAttrs cfg.airspace.enable {|'
eval_case hadashlink-control comment-control pass '' \
  'sed:modules/nixos/services/home-assistant.nix:s|^      dashboardFilesNotRendered = builtins.filter ($|      dashboardFilesNotRendered = builtins.filter ( # control|'

# ── the cause of the failure toast (notify-failure@) has its mask ──────────
# The toast quotes a line of the failed unit's journal and masks it with the
# redaction program of the crush-config input. Without that program the toast
# says "failed" and nothing else (22 such toasts on 2026-12-21 and 22), and
# nothing fails: on 2026-12-23 the first version read evo-x2's inputs from a
# place the module system never puts them, the VM test passed, and only a dry
# run of the built script on the host showed the empty program. The assertion
# in the module makes the eval fail instead. Read the control first: a fail
# leg passes on any eval failure that carries its marker.
eval_case toastcause inputs-unread fail 'the failure toast of this host has no redaction program' \
  'sed:platforms/nixos/system/scheduled-tasks.nix:s|if moduleArgs ? inputs then|if false then|'
eval_case toastcause input-missing fail 'the failure toast of this host has no redaction program' \
  'sed:platforms/nixos/system/scheduled-tasks.nix:s|flakeInputs ? crush-config|flakeInputs ? crush-config-absent|'
eval_case toastcause-control comment-control pass '' \
  'sed:platforms/nixos/system/scheduled-tasks.nix:s|^  # journal line can carry an argument that is a secret. A host without$|  # journal line can carry an argument that is a secret (control). A host without|'

# ── television browser remote: the 2026-12-21 module home-assistant-television-browser ──
# Pure-eval contract: the remote needs the pairing module (it reads the key of
# Home Assistant's pairing record and sends through its media player); its
# dashboard names only entities the module defines (a mistyped name is a card
# that runs nothing); a custom card it names is one a registered file defines
# (the touchpad of 2026-12-30; the page says "Custom element doesn't exist"
# and nothing fails otherwise); and a conditional card carries its conditions
# as a list (the notice of a set that is off showed on no state for a week in
# the shape of one bare object). A fail leg passes on ANY eval failure that
# carries its marker: the control leg is what makes them mean something.
eval_case hatv needs-pairing fail 'home-assistant.television-browser needs' \
  'sed:platforms/nixos/system/configuration.nix:s|^        television.enable = true;$|        television.enable = false;|'
eval_case hatv unknown-dashboard-entity fail 'browser remote names an entity' \
  'sed:modules/nixos/services/home-assistant-television-browser.nix:s|^            "input_text.television_browser_text"$|            "input_text.television_browser_texxt"|'
eval_case hatv unregistered-card fail 'browser remote names a custom' \
  'sed:modules/nixos/services/home-assistant-television-browser.nix:s|^            type = webosPointer.passthru.card;$|            type = "webos-touchpad-absent";|'
eval_case hatv conditional-one-object fail 'browser remote carries its' \
  'sed:modules/nixos/services/home-assistant-television-browser.nix:s|^        conditions = \[$|        conditions.head = [|'
eval_case hatv-control comment-control pass '' \
  'sed:modules/nixos/services/home-assistant-television-browser.nix:s|^      dashboardId = "tv-browser";$|      dashboardId = "tv-browser"; # control|'

# ── tq-agent-pool storm re-pull: the 2026-12-08 "tq Agent Pool Service" regression ──
# Pure-eval contract (tests/test-tq-agent-pool.nix): the pool's entry gate
# is an ExecCondition SKIP through the admission wrapper (a failing start
# spent the start budget and paged on every long storm), it must record
# refusals where the re-pull leg reads them, the timer must stay armed at
# the retry cadence, and the heal must stay gated (same PSI band) and
# stamp-guarded. The stamp contract itself lives in the gate's own selftest
# build.
run_case tqpoolrepull stamp-dropped tq-agent-pool fail 'tq-agent-pool house wiring regression: .*pool-entry-gate-records-refusals' \
  'sed:modules/nixos/services/tq-agent-pool.nix:s| --refusal-stamp ${entryGateStamp}||'
run_case tqpoolrepull gate-back-to-failing-start tq-agent-pool fail 'tq-agent-pool house wiring regression: .*pool-entry-gate-is-exec-condition' \
  'sed:modules/nixos/services/tq-agent-pool.nix:s|ExecCondition = "\${lib.getExe tqPoolAdmission}|ExecStartPre = "\${lib.getExe tqPoolAdmission}|'
run_case tqpoolrepull admission-wrapper-bypassed tq-agent-pool fail 'tq-agent-pool house wiring regression: .*pool-entry-gate-is-exec-condition' \
  'sed:modules/nixos/services/tq-agent-pool.nix:s|tqPoolAdmission} --name tq-agent-pool --psi-max|pkgs.maintenance-entry-gate} --name tq-agent-pool --psi-max|'
run_case tqpoolrepull timer-recalibrated tq-agent-pool fail 'tq-agent-pool house wiring regression: .*repull-timer-armed' \
  'sed:modules/nixos/services/tq-agent-pool.nix:s|OnCalendar = "\*:0/1";|OnCalendar = "*:0/7";|'
run_case tqpoolrepull heal-ungated tq-agent-pool fail 'tq-agent-pool house wiring regression: .*repull-is-gate-and-stamp-guarded' \
  'sed:modules/nixos/services/tq-agent-pool.nix:s|--name tq-agent-pool-repull --psi-max ${toString psiGatePercent}|--name tq-agent-pool-repull --psi-max 5|'
run_case tqpoolrepull stamp-guard-bypassed tq-agent-pool fail 'tq-agent-pool house wiring regression: .*repull-is-gate-and-stamp-guarded' \
  'sed:modules/nixos/services/tq-agent-pool.nix:s| --unit tq-agent-pool.service --stamp ${entryGateStamp}| --unit tq-agent-pool.service --stamp /nonexistent|'
run_case tqpoolrepull gate-refusal-unstamped maintenance-entry-gate-selftest fail 'FAIL: selftest 11 refusal must write the stamp' \
  'sed:pkgs/maintenance-entry-gate.nix:s|if ! : >"$REFUSAL_STAMP" 2>/dev/null; then|if ! true; then|'
run_case tqpoolrepull gate-admit-keeps-stamp maintenance-entry-gate-selftest fail 'FAIL: selftest 11b admit must clear the stamp' \
  'sed:pkgs/maintenance-entry-gate.nix:s|        rm -f "$REFUSAL_STAMP" 2>/dev/null [|][|] true|        :|'

# ── healthsweep: the health hub's drift sweep never connects to a port a
# systemd socket unit listens on (2026-12-12: its run 15 minutes after boot
# reached both llama-vlm sockets, and three 3-second probes per socket
# cold-loaded 18 GB off the root disk). The tripwire reads the socket units
# and the script's input through no shared helper: breaking the candidate
# filter or emptying the socket port list must fail the eval, not merely
# widen the sweep.
eval_case healthsweep filter-dropped fail 'health-dashboard-rediscover: candidate [a-z0-9-]+=[0-9]+ is a port a systemd socket unit listens on' \
  'sed:modules/nixos/services/health-dashboard.nix:s| && !(isSocketPort port)||'
eval_case healthsweep socket-list-emptied fail 'health-dashboard-rediscover: candidate [a-z0-9-]+=[0-9]+ is a port a systemd socket unit listens on' \
  'sed:modules/nixos/services/health-dashboard.nix:s|lib.mapAttrsToList (_: socket: map listenPort socket.listenStreams) config.systemd.sockets|[]|'
# Green control: a comment-only mutation must leave the toplevel eval green.
# Bare parentheses in the pattern: `\(` opens a group in a sed BRE.
eval_case healthsweep-control comment-control pass '' \
  'sed:modules/nixos/services/health-dashboard.nix:2s|^# health-dashboard .* federated go-health hub (health.home.lan).$|# health-dashboard: federated go-health hub (control).|'

# ── dnssinglelabel: the whole-TLD gate over dnsblockd's processed mapping
# (2026-12-19: the list row `www.be` was stored as the key `be` and every
# `.be` name answered the block IP). The gate runs in the mapping's own
# build, and checks.dnsblockd-single-label-gate drives the real script with
# the real processor over tiny fixture lists. Leg 1 neuters the script (the
# planted row then passes), leg 2 unwires it from the mapping's builder (the
# check reads the wiring at eval level), legs 3 and 4 put the two shapes on
# the allowlist that the module's assertion refuses at eval.
# Leg 2: `$`, `{` and `}` are literal in a sed BRE; only the dots and the
# closing backslash of the continued line are escaped.
run_case dnssinglelabel comment-control dnsblockd-single-label-gate pass '' \
  'append:scripts/lib/dns-blocker-single-label-gate.sh:# negative-test immunity control'
run_case dnssinglelabel gate-neutered dnsblockd-single-label-gate fail 'the planted row www.xx passed the gate' \
  'sed:scripts/lib/dns-blocker-single-label-gate.sh:s|^exit 1$|exit 0|'
run_case dnssinglelabel gate-unwired dnsblockd-single-label-gate fail 'no longer carries scripts/lib/dns-blocker-single-label-gate.sh' \
  'sed:modules/nixos/services/dns-blocker.nix:s|bash \${../../../scripts/lib/dns-blocker-single-label-gate\.sh} \\|true #|'
eval_case dnssinglelabel allowlist-key-with-dot fail 'services.dns-blocker.singleLabelKeys: every key must be one label without a dot' \
  'sed:modules/nixos/services/dns-blocker.nix:s|^            broadcasthost = "kept:|"be.example" = "a key with a dot";\n            broadcasthost = "kept:|'
eval_case dnssinglelabel allowlist-reason-empty fail 'dns-blocker.singleLabelKeys.sex. is not of type .non-empty string.' \
  'sed:modules/nixos/services/dns-blocker.nix:s|^            sex = "kept.*$|            sex = "";|'

# ── driveingest: the Drive → Paperless/Immich ingest fixture (2026-10-19
# §f.1, legs added 2026-12-26). checks.drive-ingest-fixture drives the REAL
# rendered ingest script against a stub API and reads the module's own
# assertions from the assertion lists of its images eval (Immich on) and of
# that eval with Immich switched off: NixOS throws the failed messages of
# that list where the system derivation is asked for. Legs 1 and 2 prove
# the immich assertion (ingestImages without services.immich.enable):
# neutered, the fixture's off-eval pin must trip; switched off in the
# fixture's own images eval, the assertion must fail. Legs 3 and 4 prove
# the two fixture legs of the dead ping and the status=duplicate answer: a
# script that skips the ping, or refuses the duplicate, must trip them.
# The marker is a grep -E pattern: its parentheses are escaped.
run_case driveingest comment-control drive-ingest-fixture pass '' \
  'append:scripts/test-drive-paperless.sh:# negative-test immunity control'
run_case driveingest immich-assertion-neutered drive-ingest-fixture fail \
  'ingestImages without services.immich.enable must fail the eval assertion' \
  'sed:modules/nixos/services/drive-paperless.nix:s|assertion = immichPresent && config.services.immich.enable;|assertion = true;|'
run_case driveingest immich-switched-off drive-ingest-fixture fail \
  "the images configuration's own assertions must hold: drive-paperless.ingestImages requires services.immich.enable" \
  'sed:flake/parts/checks/fixtures-drive-ingest.nix:s|services.immich.enable = true;|services.immich.enable = false;|'
run_case driveingest ping-preflight-dropped drive-ingest-fixture fail \
  'leg7d: a dead Immich ping must exit 1' \
  'sed:modules/nixos/services/drive-paperless.nix:s|if ! curl -fsS --max-time 10 "\$IMMICH_URL/api/server/ping" >/dev/null 2>&1; then|if ! true; then|'
run_case driveingest duplicate-refused drive-ingest-fixture fail \
  'leg7e: a duplicate answer \(HTTP 200\) must not fail the run' \
  'sed:modules/nixos/services/drive-paperless.nix:s|^            curl -fsS -H "x-api-key: \$IMMICH_API_KEY" "\$@"$|if ! body="$(curl -fsS -H "x-api-key: $IMMICH_API_KEY" "$@")"; then return 1; fi; case "$body" in *duplicate*) return 1;; esac; printf "%s" "$body"|'

# Legs 5 to 7 prove the journal lookup and the compaction of the ingest
# (2026-12-27): a run that ignores the sorted journal re-uploads everything
# (leg 1b trips); a compaction that drops a line missing once loses the
# file that comes back (leg 9 trips); a walk error that is not counted
# keeps the run green (leg 10 trips).
run_case driveingest journal-lookup-ignored drive-ingest-fixture fail \
  'leg1b: expected uploaded=0' \
  'sed:modules/nixos/services/drive-paperless.nix:s|comm -23 "$work/inv.${src.tag}" "$view" >"$work/pending.${src.tag}"|comm -23 "$work/inv.${src.tag}" /dev/null >"$work/pending.${src.tag}"|'
run_case driveingest compaction-first-sight drive-ingest-fixture fail \
  'leg9: a file missing at one pass only must stay journaled' \
  'sed:modules/nixos/services/drive-paperless.nix:s#comm -12 "$work/absent-now" "$absent_log" >"$work/confirmed" || true#cp "$work/absent-now" "$work/confirmed"#'
run_case driveingest walk-error-uncounted drive-ingest-fixture fail \
  'leg10: a walk that reports errors must fail the run' \
  'sed:modules/nixos/services/drive-paperless.nix:s|walk_errors=$((walk_errors + 1))|true|'

# ── Grimmory dump script (grimmory-backup) ──
# Every command of the nightly dump is a store path: the PATH of a system
# unit holds coreutils, findutils, grep, sed and systemd alone, and the
# first live run died `gzip: command not found` (127) with no dump
# (2026-12-29 18:02; "Backup Freshness: grimmory" paged 18:17 to 18:47)
# while the grimmory eval check was green. Leg 1 puts the bare gzip back,
# leg 2 a bare retention find: the module's own assertion must throw both.
# Read the control first: a fail leg passes on any eval failure that
# carries its marker. A `$` in the pattern is written `\$` and a brace
# stays bare (in a BRE `\{` opens an interval).
eval_case grimmorydump bare-gzip fail 'grimmory-backup: name every command by its store path' \
  'sed:modules/nixos/services/grimmory.nix:s#| \${pkgs.gzip}/bin/gzip -c > "$tmp"#| gzip -c > "$tmp"#'
eval_case grimmorydump bare-find fail 'grimmory-backup: name every command by its store path' \
  'sed:modules/nixos/services/grimmory.nix:s#\${pkgs.findutils}/bin/find \${backupDir}#find \${backupDir}#'
eval_case grimmorydump-control comment-control pass '' \
  'sed:modules/nixos/services/grimmory.nix:s|^      # The nightly dump as text\. Every command is a store path: the PATH of$|      # The nightly dump as text (control). Every command is a store path: the PATH of|'

# ── journal-mesh NATS max_payload seam (2027-01-01) ──
# Both producers declare 16 MiB (bank-sync meshMaxMsgSize and journal
# defaultMaxMsgSize), while the server default is 1 MiB (refusing one
# balance's envelope on every sync cycle from 2027-01-01). Leg 1 removes
# settings.max_payload (falling back to the 1 MiB default); leg 2 sets it
# to 1048576 (1 MiB). The module's own assertion must throw both.
# Run meshmaxpayload-control first: a fail leg passes on any eval failure
# that carries its marker.
eval_case meshmaxpayload-control comment-control pass '' \
  'sed:modules/nixos/services/journal-mesh.nix:1s|^# Runbook: docs/services/journal.md$|# Runbook: docs/services/journal.md (control)|'
eval_case meshmaxpayload setting-removed fail 'mesh seam max_payload' \
  'sed:modules/nixos/services/journal-mesh.nix:/^              settings\.max_payload = minMaxPayload;$/d'
eval_case meshmaxpayload setting-1mib fail 'mesh seam max_payload' \
  'sed:modules/nixos/services/journal-mesh.nix:s|^              settings\.max_payload = minMaxPayload;$|              settings.max_payload = 1048576;|'

say "=== negative-test-lints: $passed passed, $failed failed (case log: $LOG) ==="
[ "$failed" -eq 0 ]
