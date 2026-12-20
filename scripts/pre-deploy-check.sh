#!/usr/bin/env bash
# Pre-deploy validation: catches boot-breaking issues BEFORE nixos-rebuild
# Run: nix run .#pre-deploy-check
set -euo pipefail

# Repo-anchoring: several checks below read repo-relative files
# (modules/nixos/services/gatus-config.nix, lib/ports.nix, flake.lock). Run
# from any other cwd those greps silently match nothing and the gate goes
# PHANTOM GREEN. Anchor to the repo checkout when this file is a checkout
# copy; for the store wrapper (no repo files next to the binary) require a
# repo-looking cwd and fail LOUD otherwise.
_BS_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
if [ -f "${_BS_DIR}/../flake.nix" ] && [ -d "${_BS_DIR}/../modules" ]; then
  cd "${_BS_DIR}/.."
elif [ ! -f flake.nix ] || [ ! -d modules ]; then
  echo "ERROR: run from the SystemNix repo (or via nix run .#pre-deploy-check with the repo as cwd) — repo-relative config files are unreachable from this cwd" >&2
  exit 2
fi

PASS=0
FAIL=0
WARN=0

pass() {
  echo "  ✓ $1"
  PASS=$((PASS + 1))
}
fail() {
  echo "  ✗ $1"
  FAIL=$((FAIL + 1))
}
warn() {
  echo "  ⚠ $1"
  WARN=$((WARN + 1))
}

# Shared §10 classifier (fixture-tested by scripts/test-pre-deploy-metrics.sh
# and the pre-deploy-metrics-selftest flake check — the WARN-vs-FAIL cascade
# decides deploy blocks, so it must not drift untested).
# shellcheck source=scripts/lib/metrics-gate.sh disable=SC1091
# SC2034 on the producer variables below is EXPECTED: they are read inside
# the sourced metrics-gate.sh, which shellcheck cannot follow when the
# sandboxed wrapper build analyzes the script in isolation — hence the
# per-site disable=SC2034 annotations.
source "$(dirname "${BASH_SOURCE[0]}")/lib/metrics-gate.sh"

# Shared offsite-borg §13 smoke logic (fixture-tested by
# scripts/test-offsite-borg-smoke.sh and the offsite-borg-smoke-selftest
# flake check — the go-live deploy BLOCKS on these verdicts).
# shellcheck source=scripts/lib/offsite-borg-smoke.sh disable=SC1091
source "$(dirname "${BASH_SOURCE[0]}")/lib/offsite-borg-smoke.sh"

# Shared storage-history §14 smoke logic (fixture-tested by
# scripts/test-storage-history-smoke.sh and the
# storage-history-smoke-selftest flake check).
# shellcheck source=scripts/lib/storage-history-smoke.sh disable=SC1091
source "$(dirname "${BASH_SOURCE[0]}")/lib/storage-history-smoke.sh"
# Verdict callbacks read indirectly inside the sourced lib (same SC2034
# reasoning as the metrics-gate producers above); ob_pre_skip is invoked
# only through "$OB_SKIP" dispatch.
# shellcheck disable=SC2034
OB_PASS=pass OB_FAIL=fail OB_SKIP=ob_pre_skip
# shellcheck disable=SC2034
STH_PASS=pass STH_FAIL=fail
# shellcheck disable=SC2329
ob_pre_skip() { echo "   $1"; }
# Shared §11 vendor-freshness FOD gate (fixture-tested by
# scripts/test-pre-deploy-vendor.sh and the pre-deploy-vendor-selftest
# flake check — the got-hash verdict blocks deploys).
# shellcheck source=scripts/lib/vendor-freshness.sh disable=SC1091
source "$(dirname "${BASH_SOURCE[0]}")/lib/vendor-freshness.sh"

# Shared §17 zombie-mount gate (fixture-tested by
# scripts/test-zombie-mount-gate.sh and the zombie-mount-gate-selftest
# flake check — the FAIL-path parity the 2026-10-21 batch owed: the gate
# shipped green-path-tested only, no zombie mount existed to trip it).
# shellcheck source=scripts/lib/zombie-mount-gate.sh disable=SC1091
source "$(dirname "${BASH_SOURCE[0]}")/lib/zombie-mount-gate.sh"

# Shared §9 port gate (fixture-tested by scripts/test-pre-deploy-port-gate.sh
# and the pre-deploy-port-gate-selftest flake check): every port the
# to-be-deployed registry assigns must be free or held by a unit a
# configuration declares. A squatter fails the deploy before the switch,
# where on 2026-12-19 paperless-facts met one at its first activation.
# shellcheck source=scripts/lib/port-gate.sh disable=SC1091
source "$(dirname "${BASH_SOURCE[0]}")/lib/port-gate.sh"

# §2 body, shared by the full battery and --section-9-only: the evo-x2 eval
# with its 12 h stamp. The JSON it emits holds the toplevel derivation path,
# the unit names (deploy.sh's race detector reads them) and the port list
# the §9 gate reads (enabled registry entries that carry a port).
PREDEPLOY_EVAL_JSON=""
PREDEPLOY_EVAL_EXPR='c:
  let
    integration = c.config.services.integration;
    withPort = builtins.filter
      (name: (integration.${name}.enable or false) && integration.${name}.port != null)
      (builtins.attrNames integration);
    ports = builtins.map
      (name: {
        port = integration.${name}.port;
        name = name;
        unit = if integration.${name}.unit != null then integration.${name}.unit else name;
      })
      withPort;
  in
  {
    drv = c.config.system.build.toplevel.drvPath;
    ports = ports;
    units = builtins.attrNames c.config.systemd.services;
  }'
predeploy_eval_failed() {
  # predeploy_eval_failed <stderr file> - the eval's own words, not a bare
  # "failed" (the 2026-12-16 class: a cause hidden behind 2>/dev/null).
  local shown=0 line
  while IFS= read -r line; do
    printf '      %s\n' "$line" | cut -c1-300
    shown=$((shown + 1))
    [ "$shown" -lt 12 ] || break
  done < <(grep -A 7 '^error' "$1" 2>/dev/null | grep -v '^ *$' | head -n 12)
  [ "$shown" -gt 0 ] || echo "      (the eval printed no error text)"
  fail "nixosConfigurations.evo-x2 evaluation failed"
}
predeploy_eval_system() {
  echo ""
  echo "2. Configuration evaluation"
  # Manifest fold (2026-10-17 eval-dedup): when deploy.sh expects a
  # race-detector manifest (fresh HEAD), harvest the unit-name list in THIS
  # eval instead of paying a second deep `nix eval` after the battery —
  # forcing toplevel.drvPath already forces every unit, so attrNames rides
  # along nearly free. Single-line JSON; deploy.sh parses it without jq
  # (its "units" key must stay the LAST key of the object).
  # Stamp (2026-10-17 evening, M13): the content-keyed skip the battery's
  # check #1 used before the whole-flake walk left it (2026-12-11). The
  # toplevel eval is the most expensive eval left, and the identical-tree
  # re-run path (failed deploy retried minutes later) paid it again. The
  # sidecar file keeps the whole JSON, so a hit also replays the port list.
  local evalcheck_stamp="" evalcheck_key evalcheck_sidecar evalcheck_err=""
  if command -v git >/dev/null 2>&1 && git rev-parse --is-inside-work-tree >/dev/null 2>&1; then
    evalcheck_key=$({
      git rev-parse HEAD 2>/dev/null
      git diff HEAD 2>/dev/null | sha256sum
    } | sha256sum | cut -c1-16)
    evalcheck_stamp="/tmp/systemnix-predeploy-evalcheck-${evalcheck_key}"
  fi
  evalcheck_sidecar="${evalcheck_stamp}.json"
  evalcheck_err="$(mktemp "${TMPDIR:-/tmp}/systemnix-predeploy-evalerr.XXXXXX" 2>/dev/null || echo /dev/null)"
  evalcheck_hit() {
    [ -n "$evalcheck_stamp" ] && [ -e "$evalcheck_stamp" ] && [ -z "$(find "$evalcheck_stamp" -mmin +720 2>/dev/null)" ]
  }
  if [ -n "${DEPLOY_UNIT_MANIFEST:-}" ]; then
    if evalcheck_hit && [ -s "$evalcheck_sidecar" ]; then
      cp "$evalcheck_sidecar" "$DEPLOY_UNIT_MANIFEST"
      PREDEPLOY_EVAL_JSON="$DEPLOY_UNIT_MANIFEST"
      pass "nixosConfigurations.evo-x2 evaluates (cached — identical tracked tree passed within 12h; race-detector unit manifest replayed)"
    elif nix eval --json .#nixosConfigurations.evo-x2 --apply "$PREDEPLOY_EVAL_EXPR" >"$DEPLOY_UNIT_MANIFEST" 2>"$evalcheck_err"; then
      PREDEPLOY_EVAL_JSON="$DEPLOY_UNIT_MANIFEST"
      pass "nixosConfigurations.evo-x2 evaluates (race-detector unit manifest emitted)"
      if [ -n "$evalcheck_stamp" ]; then
        : >"$evalcheck_stamp"
        cp "$DEPLOY_UNIT_MANIFEST" "$evalcheck_sidecar"
      fi
    else
      rm -f "$DEPLOY_UNIT_MANIFEST"
      predeploy_eval_failed "$evalcheck_err"
    fi
  elif evalcheck_hit && [ -s "$evalcheck_sidecar" ]; then
    PREDEPLOY_EVAL_JSON="$evalcheck_sidecar"
    pass "nixosConfigurations.evo-x2 evaluates (cached — identical tracked tree passed within 12h)"
  else
    PREDEPLOY_EVAL_JSON="$(mktemp "${TMPDIR:-/tmp}/systemnix-predeploy-eval.XXXXXX")"
    if nix eval --json .#nixosConfigurations.evo-x2 --apply "$PREDEPLOY_EVAL_EXPR" >"$PREDEPLOY_EVAL_JSON" 2>"$evalcheck_err"; then
      pass "nixosConfigurations.evo-x2 evaluates"
      if [ -n "$evalcheck_stamp" ]; then
        : >"$evalcheck_stamp"
        cp "$PREDEPLOY_EVAL_JSON" "$evalcheck_sidecar"
      fi
    else
      rm -f "$PREDEPLOY_EVAL_JSON"
      PREDEPLOY_EVAL_JSON=""
      predeploy_eval_failed "$evalcheck_err"
    fi
  fi
  rm -f "$evalcheck_err"
}

# §9 body: the port gate over the port list of the §2 eval.
predeploy_port_gate() {
  echo ""
  echo "9. Port availability for enabled services"
  if [ -z "$PREDEPLOY_EVAL_JSON" ] || [ ! -s "$PREDEPLOY_EVAL_JSON" ]; then
    warn "port gate skipped: no port list (the §2 eval did not run or failed; its line above says which)"
    return 0
  fi
  if ! command -v ss >/dev/null 2>&1; then
    warn "port gate skipped: ss (iproute) is not on the PATH of this run"
    return 0
  fi
  port_gate_run "$PREDEPLOY_EVAL_JSON"
}

echo "=== Pre-Deploy Validation ==="
echo ""

# --section-10-only (2026-09-15): cheap e2e testing of the §10 metric gate
# without paying for the flake check / vendorHash dry-runs — the gate that
# actually blocks deploys is the one that needs the most iterations when its
# classifiers change. Same summary/exit semantics as a full run.
# --section-11-only (2026-10-04): same pattern for the §11 vendorHash
# FOD gate (it realises and proves the FOD set; see
# scripts/lib/vendor-freshness.sh).
# --section-9-only (2026-12-20): the same pattern for the §9 port gate
# (the §2 eval that lists the registry's ports, then the live listeners).
SECTION9_ONLY=false
SECTION10_ONLY=false
SECTION11_ONLY=false
SECTION16_ONLY=false
SECTION18_ONLY=false
SECTION22_ONLY=false
for arg in "$@"; do
  case "$arg" in
  --section-9-only) SECTION9_ONLY=true ;;
  --section-10-only) SECTION10_ONLY=true ;;
  --section-11-only) SECTION11_ONLY=true ;;
  --section-16-only) SECTION16_ONLY=true ;;
  --section-18-only) SECTION18_ONLY=true ;;
  --section-22-only) SECTION22_ONLY=true ;;
  *)
    echo "unknown option: $arg" >&2
    exit 64
    ;;
  esac
done

# 0. Running-vs-pinned rev audit (2026-10-23) — ADVISORY, never blocks, and
# it runs in EVERY mode (before the section-only gate) because it re-frames
# whatever the other sections report. Every gate below measures the PINNED
# builder graph; if the live system was built from a different nixpkgs, each
# hash verdict answers a question about a graph nobody is running. Four hours
# of the 2026-10-23 recovery went to exactly that mismatch. Cheap: two file
# reads plus jq.
echo "0. Running-vs-pinned rev audit (advisory)"
if lock_audit_out=$(scripts/flake-lock-audit.sh --advisory 2>&1); then
  if printf '%s' "$lock_audit_out" | grep -q "VERDICT: MISMATCH"; then
    warn "running nixpkgs != pinned nixpkgs — this battery probes the WRONG graph"
    printf '%s\n' "$lock_audit_out" | sed 's/^/     /'
  else
    pass "running nixpkgs == pinned nixpkgs (probes measure the live graph)"
  fi
else
  warn "running-vs-pinned audit could not run (non-fatal)"
fi

if [ "$SECTION9_ONLY" != true ] && [ "$SECTION10_ONLY" != true ] && [ "$SECTION11_ONLY" != true ] && [ "$SECTION16_ONLY" != true ] && [ "$SECTION18_ONLY" != true ]; then
  # 1. Flake syntax validation
  # Why the whole-flake walk (`flake check --no-build`) is no longer run here
  # (2026-12-11): step 2 below gates the deploy target; the walk cost 17-24
  # GiB for 8-28 min, never passed cleanly in 30 days, and blocked 29 deploy
  # attempts on check derivations alone (docs/agents/nix-flakes.md, "flake-
  # check memory profile"). The nightly flake-walk timer, the pre-commit
  # hook and CI own the walk.
  echo "1. Flake syntax validation"
  echo "  - covered by step 2 (the evo-x2 toplevel eval); the whole-flake walk runs off the deploy path since 2026-12-11 (flake-walk timer, pre-commit hook, CI)"

  # 1b. Tracked-files trap — flakes only see TRACKED files: a NEW module under
  # modules/ that is not staged via `git add` yet makes EVERY evo-x2 eval fail with
  # "attribute missing" while the file sits visibly on disk (aborted a deploy
  # 2026-08-27). Concurrent-session trees are especially prone: another agent
  # writes the module and imports it before staging it.
  echo ""
  echo "1b. Untracked files under modules/ (tracked-files trap)"
  if command -v git >/dev/null 2>&1 && git rev-parse --is-inside-work-tree >/dev/null 2>&1; then
    UNTRACKED_MODULES=$(git status --porcelain modules/ platforms/ 2>/dev/null | grep -E '^\?\?' || true)
    if [ -n "$UNTRACKED_MODULES" ]; then
      warn "untracked files invisible to flake evals — git add them or they break the NEXT eval that imports them:"
      while IFS= read -r line; do echo "      $line"; done <<<"$UNTRACKED_MODULES"
    else
      pass "no untracked files under modules/ or platforms/"
    fi
  else
    pass "not a git worktree (deploying from a copy) — check skipped"
  fi

  # 1c. Recent-commit ownership (T15/B6, 2026-09-27): the 2026-09-04
  # unpin/revert confusion was a PARALLEL session's commits riding a deploy
  # unnoticed — `nh os switch` deploys whatever HEAD is, including commits
  # another session authored seconds ago. Flag the recent commits whose
  # committer identity is not the configured git user (daemon + local
  # sessions all commit as the configured user, so a mismatch means a
  # foreign identity rode in, e.g. via a cherry-pick from elsewhere), and
  # list the newest commits so the operator can eyeball what is ABOUT to
  # deploy. DEPLOY_REQUIRE_CLEAN_OWNERSHIP=1 hardens the mismatch into an
  # abort instead of a warning.
  if command -v git >/dev/null 2>&1 && git rev-parse --is-inside-work-tree >/dev/null 2>&1; then
    echo ""
    echo "1c. Recent-commit ownership"
    # The known-identity set is the repo's OWN recent history (last 200
    # commits): local sessions, the auto-commit daemon (git@lars.software),
    # and the configured user.email all appear there, so a baseline of
    # user.email alone false-positives on every daemon commit (observed
    # first run 2026-09-27). An identity that appears in the last 5 commits
    # but NOWHERE in the 200-commit history is genuinely foreign.
    known_emails=$(git log -200 --pretty=format:'%ae' 2>/dev/null | LC_ALL=C sort -u || true)
    foreign=""
    while IFS=$'\t' read -r hash email subject; do
      if ! grep -qxF "$email" <<<"$known_emails"; then
        foreign+="${hash} ${email} ${subject}"$'\n'
      fi
    done < <(git log -5 --pretty=format:'%h%x09%ae%x09%s' 2>/dev/null || true)

    echo "      deploying HEAD: $(git log -1 --pretty=format:'%h %ae %s' 2>/dev/null || echo unknown)"
    if [ -n "$foreign" ]; then
      warn "recent commits by an identity unknown to this repo's recent history are about to deploy:"
      while IFS= read -r line; do [ -n "$line" ] && echo "        $line"; done <<<"$foreign"
      if [ "${DEPLOY_REQUIRE_CLEAN_OWNERSHIP:-0}" = "1" ]; then
        fail "DEPLOY_REQUIRE_CLEAN_OWNERSHIP=1 and foreign-authored commits present — aborting"
      fi
    else
      pass "last 5 commits all owned by known repo identities"
    fi
  fi

  # 2. Eval the system configuration
  echo ""
  echo "2. Configuration evaluation"
  # Manifest fold (2026-10-17 eval-dedup): when deploy.sh expects a
  # race-detector manifest (fresh HEAD), harvest the unit-name list in THIS
  # eval instead of paying a second deep `nix eval` after the battery —
  # forcing toplevel.drvPath already forces every unit, so attrNames rides
  # along nearly free. Single-line JSON; deploy.sh parses it without jq.
  # Stamp (2026-10-17 evening, M13): the content-keyed skip the battery's
  # check #1 used before the whole-flake walk left it (2026-12-11). The
  # toplevel eval is the most expensive eval left, and the identical-tree
  # re-run path (failed deploy retried minutes later) paid it again.
  # The manifest variant caches its own sidecar file: a hit copies it into
  # $DEPLOY_UNIT_MANIFEST so deploy.sh still gets its units list for free.
  evalcheck_stamp=""
  if command -v git >/dev/null 2>&1 && git rev-parse --is-inside-work-tree >/dev/null 2>&1; then
    evalcheck_key=$({
      git rev-parse HEAD 2>/dev/null
      git diff HEAD 2>/dev/null | sha256sum
    } | sha256sum | cut -c1-16)
    evalcheck_stamp="/tmp/systemnix-predeploy-evalcheck-${evalcheck_key}"
  fi
  evalcheck_hit() {
    [ -n "$evalcheck_stamp" ] && [ -e "$evalcheck_stamp" ] && [ -z "$(find "$evalcheck_stamp" -mmin +720 2>/dev/null)" ]
  }
  if [ -n "${DEPLOY_UNIT_MANIFEST:-}" ]; then
    evalcheck_manifest_cache="${evalcheck_stamp}.manifest"
    if evalcheck_hit && [ -s "$evalcheck_manifest_cache" ]; then
      cp "$evalcheck_manifest_cache" "$DEPLOY_UNIT_MANIFEST"
      pass "nixosConfigurations.evo-x2 evaluates (cached — identical tracked tree passed within 12h; race-detector unit manifest replayed)"
    elif nix eval --json .#nixosConfigurations.evo-x2 --apply 'c: { drv = c.config.system.build.toplevel.drvPath; units = builtins.attrNames c.config.systemd.services; }' >"$DEPLOY_UNIT_MANIFEST" 2>/dev/null; then
      pass "nixosConfigurations.evo-x2 evaluates (race-detector unit manifest emitted)"
      if [ -n "$evalcheck_stamp" ]; then
        : >"$evalcheck_stamp"
        cp "$DEPLOY_UNIT_MANIFEST" "$evalcheck_manifest_cache"
      fi
    else
      rm -f "$DEPLOY_UNIT_MANIFEST"
      fail "nixosConfigurations.evo-x2 evaluation failed"
    fi
  elif evalcheck_hit; then
    pass "nixosConfigurations.evo-x2 evaluates (cached — identical tracked tree passed within 12h)"
  elif nix eval .#nixosConfigurations.evo-x2.config.system.build.toplevel.drvPath >/dev/null 2>&1; then
    pass "nixosConfigurations.evo-x2 evaluates"
    if [ -n "$evalcheck_stamp" ]; then : >"$evalcheck_stamp"; fi
  else
    fail "nixosConfigurations.evo-x2 evaluation failed"
  fi

  # 3. Docker-reintroduction tripwire (Docker removed 2026-10-08)
  echo ""
  echo "3. Container runtime consistency"
  DOCKER_ENABLED=$(nix eval --raw .#nixosConfigurations.evo-x2.config.virtualisation.docker.enable 2>/dev/null || echo "false")
  if [ "$DOCKER_ENABLED" = "true" ]; then
    fail "Docker is enabled again — reintroduction tripwire (removed 2026-10-08; if deliberate, re-establish the image policy: pin tag+digest, never float, and see AGENTS.md)"
  else
    pass "No container runtime reintroduced (docker=$DOCKER_ENABLED)"
  fi

  # 4. Check mount options for nofail on non-critical mounts.
  # 2026-12-01: `noauto` is no longer accepted alone. With x-systemd.automount
  # the generated .automount unit is still wired Requires=local-fs.target, so
  # a refusing automount (an HM symlink at the mount point) fails local-fs.target
  # and the boot ends in emergency mode: nine such boots on 2026-11-30/12-01,
  # and this check passed all three generations carrying them. The eval-time
  # mount-boot-safety-audit is the primary gate; this is its deploy-time echo.
  echo ""
  echo "4. Mount safety (non-boot-critical mounts need nofail)"
  MOUNTS=$(nix eval .#nixosConfigurations.evo-x2.config.fileSystems --json 2>/dev/null | jq -r 'to_entries[] | select(.key != "/" and .key != "/boot" and .key != "/nix") | "\(.key)=\(.value.options | join(","))"' 2>/dev/null || echo "")
  if [ -z "$MOUNTS" ]; then
    warn "Could not evaluate mount options"
  else
    while IFS= read -r line; do
      MOUNT=$(echo "$line" | cut -d= -f1)
      OPTS=$(echo "$line" | cut -d= -f2-)
      if echo ",$OPTS," | grep -q ",nofail,"; then
        pass "$MOUNT has nofail"
      elif echo ",$OPTS," | grep -q ",noauto," && ! echo ",$OPTS," | grep -q ",x-systemd.automount,"; then
        pass "$MOUNT is noauto without automount (no boot unit is generated)"
      else
        fail "$MOUNT missing nofail — the mount (or its automount) is Requires=local-fs.target, so a failed mount means emergency mode at boot"
      fi
    done <<<"$MOUNTS"
  fi
  # 4a. Advisory on the RUNNING generation (never fails: a deploy is the way
  # out of that state). Its fstab may still Require non-nofail mounts, and a
  # symlink at one of them means the NEXT reboot is emergency mode
  # (2026-11-30/12-01: nine boots of generations 1034-1036 with HM symlinks
  # at their go-cache automount paths). `nix run .#pre-reboot-check` §14
  # blocks on that state before a planned reboot.
  RUNNING_FSTAB="/run/current-system/etc/fstab"
  if [ -r "$RUNNING_FSTAB" ]; then
    running_required=0
    while read -r _spec mp _fstype opts _rest; do
      [ -n "${mp:-}" ] || continue
      case ",${opts:-}," in *,nofail,*) continue ;; esac
      case "$mp" in / | /nix | /boot | /boot/*) continue ;; esac
      case ",${opts:-}," in *,x-initrd.mount,*) continue ;; esac
      running_required=$((running_required + 1))
      if [ -L "$mp" ]; then
        warn "running generation: symlink at REQUIRED mount point $mp — a reboot right now ends in emergency mode (the 2026-11-30 class); this deploy must replace the fstab before the next reboot, then run: nix run .#pre-reboot-check"
      fi
    done < <(awk '$0 !~ /^[[:space:]]*#/ && NF >= 4 { print $1, $2, $3, $4 }' "$RUNNING_FSTAB" 2>/dev/null || true)
    if [ "$running_required" -gt 0 ]; then
      warn "running generation still Requires $running_required non-boot-critical mount(s) (one failed mount = emergency mode); the tree under deploy carries mount-boot-safety-audit and none"
    fi
  fi

  # 4b. ClickHouse XFS data mount prerequisite: if the to-be-deployed config
  # declares fileSystems."/var/lib/clickhouse", the labeled fs must already
  # exist (created by scripts/migrate-clickhouse-xfs.sh prepare BEFORE the
  # deploy). A missing device means the deploy would leave the stack down by
  # design (nofail mount fails + ConditionPathIsMountPoint blocks clickhouse).
  echo ""
  echo "4b. ClickHouse XFS data mount prerequisite"
  HAS_CH_MOUNT=$(nix eval .#nixosConfigurations.evo-x2.config.fileSystems --json 2>/dev/null | jq -r 'has("/var/lib/clickhouse")' 2>/dev/null || echo "false")
  if [ "$HAS_CH_MOUNT" = "true" ]; then
    if [ -e /dev/disk/by-label/clickhouse ]; then
      pass "labeled XFS device /dev/disk/by-label/clickhouse present"
      if findmnt -no FSTYPE /var/lib/clickhouse 2>/dev/null | grep -qx xfs; then
        pass "/var/lib/clickhouse already mounted as xfs (migration complete)"
      fi
    elif findmnt -no FSTYPE /var/lib/clickhouse 2>/dev/null | grep -qx xfs; then
      pass "/var/lib/clickhouse already mounted as xfs (migration complete)"
    else
      fail "/dev/disk/by-label/clickhouse absent — run 'sudo bash scripts/migrate-clickhouse-xfs.sh prepare' BEFORE deploying, or the SigNoz stack stays down post-switch (by design: no root-fs contamination)"
    fi
  fi

  # 5. Check no ExecStart inside harden()
  echo ""
  echo "5. Service hardening validation"
  # Exclude comment lines (grep -vn ':\s*#') so documentation examples like
  # "#   BAD: harden {} // {Type = ...}" in service-defaults.nix don't trip it.
  # Exclude ./tests/ — negative-test fixtures (test-harden-lifecycle.nix)
  # DELIBERATELY contain these literals to prove the eval-time throw; the
  # throw itself makes the shapes impossible in real modules.
  HARDEN_USERS=$(grep -rn 'harden {' --include="*.nix" . 2>/dev/null | grep -vE ':[0-9]+:\s*#' | grep -vE '^\./tests/' | grep -E 'ExecStart|Type|RemainAfterExit' || true)
  if [ -n "$HARDEN_USERS" ]; then
    fail "ExecStart/Type found inside harden() — will be silently dropped:"
    echo "$HARDEN_USERS"
  else
    pass "No ExecStart/Type inside harden() calls"
  fi

  # 6. Check current system health (if running on target)
  echo ""
  echo "6. Current system health"
  if command -v systemctl &>/dev/null; then
    FAILED=$(systemctl --failed --no-pager --plain 2>/dev/null | tail -n +2 | grep -c "\.service" || true)
    FAILED=${FAILED:-0}
    if [ "$FAILED" -eq 0 ]; then
      pass "No failed units"
    else
      warn "$FAILED failed unit(s) — review before deploying"
      systemctl --failed --no-pager 2>/dev/null | head -10 || true
    fi
  fi

  # 7. DMS desktop shell health
  echo ""
  echo "7. DMS desktop shell health"
  if command -v dms &>/dev/null; then
    if dms doctor &>/dev/null; then
      pass "dms doctor passed"
    else
      warn "dms doctor reported issues — run 'dms doctor' for details"
    fi
  else
    pass "dms binary not in PATH (may not be deployed yet)"
  fi

  # 8. Disk space on root filesystem
  echo ""
  echo "8. Disk space"
  # Byte-based, not percentage: a % threshold scales absurdly on large disks —
  # 95% of the 723G root still leaves ~36G free, which cannot cause the
  # emergency-shell outcome this check guards against (activation needs ~1-2G).
  # FAIL < 5G (activation headroom + margin), WARN < 15G. Percentage shown for
  # context only. Learned 2026-08-17: snapshot-pinned data (btrbk @ retention)
  # cannot be freed by deletion anyway — only expiry reclaims it.
  ROOT_AVAIL_KB=$(df -Pk / 2>/dev/null | awk 'NR==2{print $4}' || echo "0")
  ROOT_PCT=$(df -P / 2>/dev/null | awk 'NR==2{gsub(/%/,""); print $5}' || echo "0")
  ROOT_AVAIL_GB=$((ROOT_AVAIL_KB / 1024 / 1024))
  BUILDS_DIR="/nix/var/nix/builds"
  STALE_BUILDS=0
  if [ -d "$BUILDS_DIR" ]; then
    STALE_BUILDS=$(find "$BUILDS_DIR" -maxdepth 1 -type d -name 'nix-*' -mmin +60 2>/dev/null | wc -l || echo 0)
  fi
  if [ "$ROOT_AVAIL_GB" -lt 5 ]; then
    fail "Root filesystem has only ${ROOT_AVAIL_GB}G free (${ROOT_PCT}%) — deploying risks emergency shell. Free space before deploying"
  elif [ "$ROOT_AVAIL_GB" -lt 15 ]; then
    warn "Root filesystem has only ${ROOT_AVAIL_GB}G free (${ROOT_PCT}%) — consider freeing space before deploying"
  else
    pass "Root filesystem usage ${ROOT_PCT}% (${ROOT_AVAIL_GB}G free)"
  fi
  if [ "$STALE_BUILDS" -gt 0 ]; then
    warn "$STALE_BUILDS stale build sandboxes in /nix/var/nix/builds — run 'sudo systemctl start nix-build-cleanup.service' (the same unit the 4h timer fires; removes only sandboxes untouched >1h — do NOT rm -rf blindly, live builds sit there)"
  fi

  # 9. Port availability — check that ports assigned to enabled services are free
  echo ""
  echo "9. Port availability for enabled services"
  CONFLICTED_PORTS=0
  # Check SearXNG port specifically (common conflict with OTel collector on 8888)
  SEARXNG_PORT=$(nix eval --raw .#nixosConfigurations.evo-x2.config.services.searx.settings.server.port 2>/dev/null || echo "")
  SEARXNG_ENABLED=$(nix eval --raw .#nixosConfigurations.evo-x2.config.services.searx.enable 2>/dev/null || echo "false")
  if [ "$SEARXNG_ENABLED" = "true" ] && [ -n "$SEARXNG_PORT" ]; then
    if ss -tlnH 2>/dev/null | grep -qE "127\.0\.0\.1:$SEARXNG_PORT\b|0\.0\.0\.0:$SEARXNG_PORT\b"; then
      fail "Port $SEARXNG_PORT (SearXNG) is already in use — searx.service will crash-loop"
      ss -tlnH "sport = :$SEARXNG_PORT" 2>/dev/null
      CONFLICTED_PORTS=$((CONFLICTED_PORTS + 1))
    else
      pass "Port $SEARXNG_PORT (SearXNG) is available"
    fi
  fi

# 10. Metric presence — verify Gatus pat() metric names actually appear in /metrics
fi # end of skip-when---section-10-only/---section-11-only (sections 1-9)

if [ "$SECTION11_ONLY" = true ]; then
  echo ""
  echo "11. vendorHash freshness (deploy FOD set realised + store-record audit)"
  # SC2034: callbacks are read inside the sourced vendor-freshness.sh
  # (same sourced-lib indirection as the OB_PASS producers above).
  # shellcheck disable=SC2034
  VENDOR_FRESHNESS_PASS=pass VENDOR_FRESHNESS_FAIL=fail
  # `|| true`: the gate returns non-zero on failure now, and this block's own
  # FAIL-count summary owns the exit (a set -e abort here would exit before
  # printing why).
  vendor_freshness_run_gate || true
  echo ""
  echo "=== Summary: $PASS passed, $WARN warnings, $FAIL failed ==="
  if [ "$FAIL" -gt 0 ]; then
    echo ""
    echo "❌ DEPLOY BLOCKED — fix failures above before deploying"
    exit 1
  fi
  echo ""
  echo "✅ §11-only run passed — safe (full gate still runs inside nix run .#deploy)"
  exit 0
fi

# §16 body shared by the --section-16-only cheap loop and the full battery
# (same extraction pattern as vendor_freshness_run_gate).
pap_section16() {
  echo ""
  echo "16. PapDashboard tile icons resolve in the pinned pack (coverage + existence)"
  PAP_EVAL_ERR=$(mktemp)
  # ONE lazy eval returns EVERY surface this gate reads: is the module
  # enabled, the unit's environment (the environment OPTION attrset and the
  # serviceConfig.Environment K=V list where the upstream module's
  # port/dbPath/iconsDir options land since the 2026-11-08 F3 delegation),
  # and the icon of every tile. Its failure is never interpreted: a probe
  # that failed is a FAILED gate with its raw error. Both earlier shapes
  # swallowed one (2026-12-02): a second eval died `|| echo '[]'` and a
  # healthy icon pack read as "not wired"; a probe whose error text merely
  # contained "does not provide attribute" read as "module disabled" and
  # skipped — a false green. "Disabled" is now a VALUE this eval returns.
  # Only these attr paths are forced (the config attrset stays lazy). The
  # eval keeps the flake reference `.#` (tracked-files view of this tree): a
  # relative `path:.` in builtins.getFlake is refused by this nix even under
  # --impure ("uses a relative path").
  local pap_json
  if ! pap_json=$(
    nix eval --json .#nixosConfigurations.evo-x2 --apply '
      n:
      let
        config = n.config;
        svc = config.services.papdashboard;
        unit = config.systemd.services.papdashboard or null;
        pairs = builtins.filter (e: builtins.match "[^=]+=.+" e != null) (unit.serviceConfig.Environment or [ ]);
      in {
        enable = svc.enable;
        environment = (unit.environment or { }) // builtins.listToAttrs (
          map (e: let m = builtins.match "([^=]+)=(.*)" e; in { name = builtins.elemAt m 0; value = builtins.elemAt m 1; }) pairs
        );
        icons = builtins.concatMap (g: map (t: t.icon or null) g.tiles) svc.dashboard.groups
          ++ map (t: t.icon or null) svc.extraTiles;
      }
    ' 2>"$PAP_EVAL_ERR"
  ); then
    fail "papdashboard §16 eval failed — refusing to blind-skip (raw error follows):"
    tail -8 "$PAP_EVAL_ERR"
    rm -f "$PAP_EVAL_ERR"
    return
  fi
  if [ "$(jq -r '.enable' <<<"$pap_json")" != "true" ]; then
    warn "papdashboard not rendered (services.papdashboard.enable is not true) — icon inventory skipped"
    rm -f "$PAP_EVAL_ERR"
    return
  fi
  rm -f "$PAP_EVAL_ERR"
  PAP_ICONS_DIR_VAL=$(jq -r '.environment.PAP_ICONS_DIR // empty' <<<"$pap_json")
  if [ -z "$PAP_ICONS_DIR_VAL" ]; then
    fail "papdashboard unit has NO PAP_ICONS_DIR — the icon pack is not wired into the to-be-deployed config (stale module? partial revert?)"
  elif [ ! -d "$PAP_ICONS_DIR_VAL" ]; then
    # Derived-but-never-realized class, FOURTH occurrence (2026-10-23,
    # 2026-10-27, 2026-11-05, 2026-11-12): eval derives the subset path but
    # no build has realized it (new tiles => new subset drv; the running
    # generation only anchors the OLD path). Realize it here instead of
    # blocking — it is a cheap runCommand (~40 file copies, seconds) — and
    # fail loudly only if the realize itself breaks (hash mismatch, broken
    # iconPackSrc). 2026-11-12 root cause of the realize failing on a
    # HEALTHY build: `nix build <bare out-path>` only works when the drv is
    # already registered in the store DB ("don't know how to build these
    # paths" otherwise); building the flake attrpath evaluates the drv and
    # realizes it in one step, regardless of registration state.
    if nix build --no-link .#nixosConfigurations.evo-x2.config.services.papdashboard.iconsDir >/dev/null 2>&1 && [ -d "$PAP_ICONS_DIR_VAL" ]; then
      warn "PAP_ICONS_DIR was derived but never realized — built the subset on the fly via the flake attr ($PAP_ICONS_DIR_VAL); recurring class, see 2026-11-05 + 2026-11-12 status"
    else
      fail "PAP_ICONS_DIR $PAP_ICONS_DIR_VAL does not exist as a directory (realize via .#nixosConfigurations.evo-x2.config.services.papdashboard.iconsDir failed — run that nix build by hand for the real error)"
    fi
  else
    # One stream entry per tile (its icon or null) — the line count IS the
    # tile count, and pack+URL == tiles is the deploy-time mirror of the
    # runtime icons_ok.
    PAP_ICON_NAMES=$(jq -r '.icons[]' <<<"$pap_json")
    pap_tiles_total=$(printf '%s\n' "$PAP_ICON_NAMES" | grep -c '.') || true
    pap_pack_total=0
    pap_url_total=0
    pap_missing=0
    while IFS= read -r pap_icon; do
      { [ -z "$pap_icon" ] || [ "$pap_icon" = "null" ]; } && continue
      case "$pap_icon" in
      http://* | https://*)
        pap_url_total=$((pap_url_total + 1))
        continue
        ;;
      esac
      pap_pack_total=$((pap_pack_total + 1))
      if [ ! -f "$PAP_ICONS_DIR_VAL/$pap_icon" ]; then
        fail "tile icon '$pap_icon' not in the pack subset $PAP_ICONS_DIR_VAL (build gate should have caught this — investigate the pin)"
        pap_missing=$((pap_missing + 1))
      fi
    done <<EOF
$PAP_ICON_NAMES
EOF
    pap_with_icon=$((pap_pack_total + pap_url_total))
    if [ "$pap_tiles_total" -eq 0 ]; then
      fail "rendered config carries ZERO tiles/icons — the tile-logo capability is dropped from the to-be-deployed config (the 2026-10-17 regression class this gate exists for)"
    elif [ "$pap_with_icon" -ne "$pap_tiles_total" ]; then
      fail "tile-icon coverage $pap_with_icon/$pap_tiles_total (pack $pap_pack_total + URL $pap_url_total) — $((pap_tiles_total - pap_with_icon)) tile(s) fall back to monograms; the capability is partially dropped (2026-10-17 class)"
    elif [ "$pap_pack_total" -eq 0 ] && [ "$pap_url_total" -eq 0 ]; then
      fail "rendered config carries ZERO tile icons — the tile-logo capability is dropped from the to-be-deployed config (the 2026-10-17 regression class this gate exists for)"
    elif [ "$pap_missing" -eq 0 ]; then
      pass "all $pap_tiles_total tiles carry icons ($pap_pack_total pack + $pap_url_total URL); all $pap_pack_total pack icons exist in $PAP_ICONS_DIR_VAL"
    fi
  fi
}

# §18 body shared by the --section-18-only cheap loop and the full battery
# (delegation pattern: same shape as §15's pre-vacuum-evidence-gate.sh).
shadow_split_section18() {
  echo ""
  echo "18. Shadow-split gate (hot-tier mount over a non-empty service data dir)"
  local ss_out ss_rc
  if ss_out=$(SS_HOST=evo-x2 bash scripts/shadow-split-gate.sh 2>&1); then
    ss_rc=0
  else
    ss_rc=$?
  fi
  if [ "$ss_rc" -eq 0 ]; then
    local ss_warns
    ss_warns=$(grep -c '^WARN:' <<<"$ss_out" || true)
    if [ "${ss_warns:-0}" -gt 0 ]; then
      warn "shadow-split gate: $ss_warns entry(ies) need eyes — degraded probes / parity bands / half-provisioned subvols (details below)"
    elif grep -q 'nothing to shadow-split' <<<"$ss_out"; then
      pass "shadow-split gate: no enabled hot-tier entries in the to-be-deployed config"
    else
      pass "shadow-split gate: every hot-tier entry verified — live mounts serve their declared subvols; unmounted shadows have prepared target subvols"
    fi
    grep -E '^(PASS|WARN):' <<<"$ss_out" | sed 's/^/    /' || true
  elif [ "$ss_rc" -eq 1 ]; then
    fail "shadow-split gate REFUSED — a hot-tier entry failed (wave-6 split over live data, a foreign mount over the service path, or a missing prepared copy; docs/status/2026-10-21_01-55_immich-wizard-pg-cluster-shadow-split.md). Run the wave's prepare/cutover step or investigate the mount first; never deploy over it:"
    printf '%s\n' "$ss_out" | sed 's/^/    /'
  else
    warn "shadow-split gate could not enumerate entries (nix eval / jq failed) — verify the hot-tier entries by hand before deploying"
  fi
}

if [ "$SECTION18_ONLY" = true ]; then
  shadow_split_section18
  echo ""
  echo "=== Summary: $PASS passed, $WARN warnings, $FAIL failed ==="
  if [ "$FAIL" -gt 0 ]; then
    echo ""
    echo "❌ DEPLOY BLOCKED — fix failures above before deploying"
    exit 1
  fi
  echo ""
  echo "✅ §18-only run passed — safe (full gate still runs inside nix run .#deploy)"
  exit 0
fi

if [ "$SECTION16_ONLY" = true ]; then
  pap_section16
  echo ""
  echo "=== Summary: $PASS passed, $WARN warnings, $FAIL failed ==="
  if [ "$FAIL" -gt 0 ]; then
    echo ""
    echo "❌ DEPLOY BLOCKED — fix failures above before deploying"
    exit 1
  fi
  echo ""
  echo "✅ §16-only run passed — safe (full gate still runs inside nix run .#deploy)"
  exit 0
fi

# §22 body shared by the --section-22-only cheap loop and the full battery
# (F2.2d, federation plan 2026-11-16 00-37). Proves the to-be-deployed
# evo-x2 config actually carries the PRIMARY posture end-to-end: option
# values, the rendered unit Environment (PAP_FED_*), and the
# LoadCredential→sops-secret pair — the "merge carried the values, dropped
# the feature" class §16 exists for, applied to federation. Same
# anti-blind-skip discipline: no eval failure is ever read as a SKIP.
pap_section22() {
  echo ""
  echo "22. PapDashboard federation wiring (primary posture, key delivery, peer shape)"
  local fed_json env_json lc_json sops_declared
  if ! fed_json=$(nix eval --json .#nixosConfigurations.evo-x2.config.services.papdashboard.federation \
    --apply 'f: { enable = f.enable; role = f.role; peerUrl = f.peerUrl; nodeId = f.nodeId; keyFile = f.keyFile; }' 2>"/tmp/pap-fed-eval.err"); then
    # No "module disabled" skip: services.papdashboard.federation is a
    # DECLARED option that evaluates while the module is off, so a failed
    # probe is exactly that (the text-matched skip §16 used to carry turned a
    # broken probe into a false green, 2026-12-02).
    fail "papdashboard federation eval failed — refusing to blind-skip (raw error follows):"
    sed 's/^/    /' "/tmp/pap-fed-eval.err"
    return
  fi
  local fed_enable fed_role fed_peer fed_node fed_keyfile
  fed_enable=$(jq -r '.enable' <<<"$fed_json")
  fed_role=$(jq -r '.role' <<<"$fed_json")
  fed_peer=$(jq -r '.peerUrl' <<<"$fed_json")
  fed_node=$(jq -r '.nodeId' <<<"$fed_json")
  fed_keyfile=$(jq -r '.keyFile' <<<"$fed_json")
  if [ "$fed_enable" != "true" ]; then
    fail "services.papdashboard.federation.enable is false on evo-x2 — the primary must forward (docs/services/papdashboard.md Federation)"
  else
    pass "federation.enable = true (primary forwards its event log)"
  fi
  if [ "$fed_role" != "primary" ]; then
    fail "federation.role = '$fed_role' — evo-x2 is the PRIMARY node (a role flip means the replica wiring landed on the wrong host)"
  else
    pass "federation.role = primary"
  fi
  # peerUrl shape: plain http against a NetBird CGNAT address (100.64/10).
  # TLS terminates at the mesh boundary by design (ADR-0011-class posture);
  # https or a public IP/host here means the posture drifted.
  if [[ "$fed_peer" =~ ^http://100\.(6[4-9]|[7-9][0-9]|1[0-1][0-9]|12[0-7])\.[0-9]{1,3}\.[0-9]{1,3}:[0-9]{4,5}/?$ ]]; then
    pass "peerUrl is mesh-CGNAT http ($fed_peer) — NetBird boundary posture intact"
  else
    fail "federation.peerUrl '$fed_peer' is not http://<100.64/10 mesh IP>:<port> — the replica must be reached over the NetBird mesh, not publicly (docs/services/papdashboard.md)"
  fi
  if [ -z "$fed_node" ] || [ "$fed_node" = "null" ]; then
    fail "federation.nodeId is empty — upstream asserts enable requires nodeId"
  else
    pass "federation.nodeId = $fed_node"
  fi
  # Rendered unit environment: the module must have carried the options
  # into PAP_FED_* (a stale module pin renders nothing and the forwarder
  # silently never starts).
  if ! env_json=$(nix eval --json .#nixosConfigurations.evo-x2.config.systemd.services.papdashboard.serviceConfig.Environment 2>/dev/null); then
    fail "papdashboard unit Environment eval failed — cannot verify PAP_FED_* rendering"
  else
    if jq -e --arg peer "$fed_peer" 'index("PAP_FED_ENABLED=true") and index("PAP_FED_KEY_FILE=%d/pap-fed-key") and (index("PAP_FED_PEER_URL=" + $peer) != null)' <<<"$env_json" >/dev/null; then
      pass "unit env renders PAP_FED_ENABLED/PEER_URL/KEY_FILE (forwarder will start)"
    else
      fail "unit Environment missing PAP_FED_* vars — stale papdashboard module pin? Expected PAP_FED_ENABLED=true, PAP_FED_PEER_URL=$fed_peer, PAP_FED_KEY_FILE=%d/pap-fed-key; got: $(jq -c 'map(select(startswith("PAP_FED")))' <<<"$env_json")"
    fi
  fi
  # LoadCredential ↔ keyFile ↔ declared sops secret: all three must name the
  # SAME secret, or the unit fails at boot with a missing credential.
  if ! lc_json=$(nix eval --json .#nixosConfigurations.evo-x2.config.systemd.services.papdashboard.serviceConfig.LoadCredential 2>/dev/null); then
    fail "papdashboard unit LoadCredential eval failed — cannot verify key delivery"
  else
    if jq -e --arg kf "$fed_keyfile" 'index("pap-fed-key:" + $kf) != null' <<<"$lc_json" >/dev/null; then
      pass "LoadCredential pap-fed-key ↔ federation.keyFile (key delivered, never in the store)"
    else
      fail "LoadCredential $(jq -c . <<<"$lc_json") does not carry 'pap-fed-key:$fed_keyfile' — the forwarder would 401 against the replica"
    fi
  fi
  if sops_declared=$(nix eval --json .#nixosConfigurations.evo-x2.config.sops.secrets --apply 's: s ? "papdashboard_federation_key"' 2>/dev/null); then
    if [ "$sops_declared" = "true" ]; then
      pass "sops secret papdashboard_federation_key declared (runtime file will exist at boot)"
    else
      fail "sops secret papdashboard_federation_key NOT declared — the unit's LoadCredential target will be missing at boot (§19 manifest class)"
    fi
  else
    warn "sops.secrets eval failed — verify the papdashboard_federation_key declaration by hand"
  fi
}

if [ "$SECTION22_ONLY" = true ]; then
  pap_section22
  echo ""
  echo "=== Summary: $PASS passed, $WARN warnings, $FAIL failed ==="
  if [ "$FAIL" -gt 0 ]; then
    echo ""
    echo "❌ DEPLOY BLOCKED — fix failures above before deploying"
    exit 1
  fi
  echo ""
  echo "✅ §22-only run passed — safe (full gate still runs inside nix run .#deploy)"
  exit 0
fi

echo ""
echo "10. Metric presence validation (phantom metric detection)"
GATUS_CONFIG="modules/nixos/services/gatus-config.nix"
NODE_EXPORTER_PORT=9400
MONITOR365_PORT=9421

# Static config traps (mirrors the flake.nix gatus-pattern-lint — defense in
# depth at deploy time: the working tree can carry a regression CI hasn't
# rejected yet, e.g. mid-race with the auto-commit daemon).
PHANTOM_PATTERNS=$(grep -v '^[[:space:]]*#' "$GATUS_CONFIG" | grep -nE 'pat\(\*[a-z_0-9]+ 1\*\)' || true)
if [ -n "$PHANTOM_PATTERNS" ]; then
  fail "bare pat(*<metric> 1*) matches the metric's own HELP comment (phantom green): ${PHANTOM_PATTERNS} — use the anchored form [BODY] != pat(*m 0\\n*) + [BODY] == pat(*\\nm *)"
else
  pass "no bare pat(*<metric> 1*) phantom-green conditions in gatus config"
fi
ESCAPED_PATTERNS=$(grep -v '^[[:space:]]*#' "$GATUS_CONFIG" | grep -nE 'pat\(.*\\\\n' || true)
if [ -n "$ESCAPED_PATTERNS" ]; then
  fail "pat() with literal backslash-n (nix source '\\\\n') can NEVER match — filepath.Match escapes it to the letter 'n'; write the real newline as single-backslash \\n"
else
  pass "no literal backslash-n escapes inside pat() in gatus config"
fi

# Extract metric-like names from gatus pat() patterns.
# Skips HTML checks (*<html*), text body checks, and comments. Body-text
# patterns like pat(*Paperless-ngx sign in*) extract a leading word that is
# NOT a metric — Prometheus metric names are lowercase by convention, so
# dropping any candidate containing uppercase keeps human-text checks out.
# `connected` (InboxClean /health JSON) and `email_state(s)` (InboxClean
# /health/projections JSON, 2026-08-30 — the LIVE projection is named
# "email_state", singular; the upstream test fixture says "email_states" and
# is NOT prod truth) are lowercase JSON FIELD assertions on non-/metrics
# endpoints — the extractor cannot tell them apart from metrics, and they
# never appear in any /metrics scrape. `oidc` (2026-09-02, paperless Layer 1
# SSO) is the same class: pat(*oidc/pocket-id*) asserts the allauth login
# BUTTON on the paperless HTML login page — a body-content pattern, not a
# metric; the slash-suffix is dropped by the [a-zA-Z0-9_]* extract.
# `forwarded` (2026-10-25) is the same class: pat(*forwarded*) asserts the
# Gatus Alert Relay /healthz BODY ("forwarded: N" counter text) — not a
# metric in any /metrics scrape. Only surfaced as a §10 hard-fail AFTER the
# textfile collector was fixed (scrape_error 1→0 removed the infra
# downgrade; live block on the gen-946 deploy attempt).
# `rsend`/`send` (2026-11-19, the gen-1017 attempt) are the DNS-body class:
# pat(*rsend-euw1.forge.rmta.net*) / pat(*send.forge.rmta.net*) assert the
# Resend CNAME VALUES in the two "Resend rsend/send CNAME" DNS checks —
# never metrics. They surfaced only one deploy AFTER those checks landed
# (the gen-1016 new-metric loan masked them for exactly one cycle).
extract_gatus_metrics() {
  # Also catch the anchored form pat(*\n<metric> — the leading real-newline
  # escape precedes the name there (2026-08-31: signoz-coverage checks were
  # invisible to phantom validation without this).
  # The name must be terminated by a NON-name character and that character
  # must not be '=' (2026-09-02: pat(*type="password"* — an HTML-attribute
  # body-content pattern from the paperless SSO check) extracted 'type' as a
  # metric and phantom-failed §10; name=value attribute tokens are never
  # metrics).
  grep -v '^[[:space:]]*#' "$GATUS_CONFIG" |
    grep -oE 'pat\(\*(\\n)?[a-zA-Z_][a-zA-Z0-9_]*[^a-zA-Z0-9_]' |
    grep -v '=$' |
    sed 's/pat(\*//;s/^\\n//;s/.$//' |
    sort -u |
    grep -vE '^<|connected|email_states?|oidc$|forwarded$|rsend$|send$|[A-Z]'
}

# Fetch metrics from each endpoint separately to avoid false-positive phantom
# failures when one endpoint is down but metrics from it are checked anyway.
METRICS_FILE=$(mktemp)
PROBE_DIR=$(mktemp -d)
trap 'rm -f "$METRICS_FILE"; rm -rf "$PROBE_DIR"' EXIT

# Read by the sourced metrics-gate.sh (sandbox shellcheck cannot follow it).
# shellcheck disable=SC2034
MONITOR365_UP=false

# cv /metrics is X-API-Key gated (verified live 2026-09-09: unauthenticated
# probes get 401, so this loop's curl can never append cv metrics to the
# body — the authenticated gatus check owns their visibility). Read by the
# sourced metrics-gate.sh.
# shellcheck disable=SC2034
CV_ENDPOINT_UP=false
# shellcheck disable=SC2034
CV_METRICS="cv_autoapply_passes cv_autoapply_pass_errors"

# Per-service /metrics endpoints that gatus pats() probe DIRECTLY (bank-sync
# :8097, discordsync-api :8085, …). Without fetching these, every gatus body
# check against a service's own /metrics registers as a phantom metric and
# blocks deploys even though the live service verifiably emits it (observed
# 2026-08-21: the bank-sync/discordsync gatus probes blocked all deploys).
# URLs in gatus-config.nix are Nix-interpolated (${toString ports.<name>}),
# so resolve each name against lib/ports.nix. Non-fatal per endpoint: a down
# service already fails its own health checks elsewhere.
# Registry refactor (2026-09-15): per-service /metrics pats live in the
# OWNING service module (discordsync.nix, bank-sync.nix, …), not only
# gatus-config.nix — scan ALL module files for both host forms. The `|| true`
# is load-bearing: under set -euo pipefail a zero-match grep (future URL-form
# drift) previously killed the whole gate mid-section with rc 1 and no
# summary (live 2026-09-15: silent deploy block, verdict never printed).
# Computed BEFORE the probe batch below — the batch launch iterates it.
# shellcheck disable=SC2034
GATUS_SERVICE_METRIC_PORTS=$(
  grep -rhoE '(localhost|127\.0\.0\.1):\$\{toString ports\.[a-zA-Z0-9_-]+\}/metrics' \
    modules/nixos/services/ modules/nixos/desktop/ 2>/dev/null |
    sed -E 's/.*ports\.([a-zA-Z0-9_-]+)\}.*/\1/' |
    sort -u || true
)

probe_endpoint() {
  # $1 = probe id (filesystem-safe), $2 = port. Body + ok-marker per probe:
  # concurrent `>>` into ONE file interleaves mid-line; separate files keep
  # each body intact and the post-pass concatenation deterministic.
  # The HTTP status is recorded alongside: a 401 means the endpoint is UP
  # but auth-gated (cv by design) — distinguishable from a dead port only
  # by the code, not by curl's exit status alone.
  # $3 (optional) = budget in seconds (default 5; the node-exporter slow
  # retry below passes a longer one).
  local code
  code=$(curl -s --compressed --max-time "${3:-5}" -o "$PROBE_DIR/$1.body" -w '%{http_code}' "http://127.0.0.1:$2/metrics" 2>/dev/null) || code=000
  printf '%s\n' "$code" >"$PROBE_DIR/$1.code"
  case "$code" in
  # Mirror of the old `curl -sf`: no ok-marker on transport failure
  # (000) or HTTP error statuses (4xx/5xx).
  000 | [45][0-9][0-9]) ;;
  *) : >"$PROBE_DIR/$1.ok" ;;
  esac
}

# All endpoint probes run in ONE parallel batch (2026-10-17): these were
# sequential curls with --max-time 5, so every DEAD endpoint burned its full
# 5s — three dead endpoints (monitor365 ×2, cv, during the 2026-10-17
# control-plane outage window) cost 15+s of pure timeout before a single
# check ran. Loopback answers in milliseconds when alive, so the batch's
# wall time is max(single probe) ≈ 5s worst case. Verdicts, state vars, and
# output order are resolved in the sequential post-pass below — semantics
# identical to the old sequential loop.
# monitor365 (agent + server) is deliberately disabled since 2026-08-12
# (private-git-dep blocker — the wireguard-collector crate can't be fetched
# in the Nix sandbox; storage-collector covers storage trends meanwhile).
# Probe :9421 only when the DEPLOYED generation actually ships its units,
# else every deploy pays a permanent "not responding" warn for a service
# that cannot be up. One-deploy lag on re-enable is fine: the warn is
# non-fatal, and the re-enabling deploy's NEXT run sees the new units.
MONITOR365_DEPLOYED=false
if ls /run/current-system/etc/systemd/system/monitor365*.service >/dev/null 2>&1; then
  MONITOR365_DEPLOYED=true
fi

probe_endpoint node-exporter "${NODE_EXPORTER_PORT}" &
if [ "$MONITOR365_DEPLOYED" = true ]; then
  probe_endpoint monitor365 "${MONITOR365_PORT}" &
fi
for port_name in $GATUS_SERVICE_METRIC_PORTS; do
  port_num=$(sed -nE "s/^[[:space:]]*${port_name} = ([0-9]+);.*/\1/p" lib/ports.nix | head -1)
  printf '%s\n' "${port_num:-}" >"$PROBE_DIR/svc-$port_name.port"
  if [ -n "$port_num" ]; then
    probe_endpoint "svc-$port_name" "$port_num" &
  fi
done
wait

NODE_EXPORTER_RUNNING_ADDR=""
NODE_EXPORTER_VALIDATED_VIA=""
if [ ! -e "$PROBE_DIR/node-exporter.ok" ]; then
  # Port-migration shadow (2026-10-27 band vacation): the tree port moves
  # with the sweep, but the RUNNING generation serves the old address until
  # the deploy lands — probing only the tree port read every node-exporter
  # metric as ABSENT and blocked the sweep's own carry-deploy (deploy #6,
  # 56 phantom fails). Metric VOCABULARY is port-independent: fall back to
  # the running prometheus-node-exporter's --web.listen-address so the
  # phantom gate validates against the live collector. One-deploy lag
  # doctrine (same shape as the monitor365 re-enable gate above);
  # self-cleaning — once the tree port is live the primary probe answers
  # and this branch never runs.
  NODE_EXPORTER_RUNNING_ADDR=$(sed -nE 's/.*--web\.listen-address[= ]([^ \\]+).*/\1/p' \
    /run/current-system/etc/systemd/system/prometheus-node-exporter.service 2>/dev/null | head -1)
  case "$NODE_EXPORTER_RUNNING_ADDR" in
  127.0.0.1:* | "[::1]:"*)
    if [ "${NODE_EXPORTER_RUNNING_ADDR##*:}" != "${NODE_EXPORTER_PORT}" ]; then
      probe_endpoint node-exporter "${NODE_EXPORTER_RUNNING_ADDR##*:}"
      [ -e "$PROBE_DIR/node-exporter.ok" ] && NODE_EXPORTER_VALIDATED_VIA=running
    fi
    ;;
  esac
fi

# Slow retry (2026-12-11): the 5s probe measures latency, not liveness. In
# an I/O storm the 15h46 battery's node-exporter probe timed out while the
# exporter was alive, and §10 blocked the deploy with 77 "ABSENT" metrics
# that were all present minutes later. One 60s retry separates slow from
# down; a refused port answers at once, so only a hanging exporter pays the
# budget.
NODE_EXPORTER_SLOW_RETRY=false
node_exporter_retry_port="${NODE_EXPORTER_PORT}"
if [ ! -e "$PROBE_DIR/node-exporter.ok" ]; then
  if [ -n "$NODE_EXPORTER_RUNNING_ADDR" ]; then
    node_exporter_retry_port="${NODE_EXPORTER_RUNNING_ADDR##*:}"
  fi
  probe_endpoint node-exporter "$node_exporter_retry_port" 60
  if [ -e "$PROBE_DIR/node-exporter.ok" ]; then
    NODE_EXPORTER_SLOW_RETRY=true
  fi
fi

# Read by the sourced metrics-gate.sh: false downgrades every absent metric
# to a WARN, the doctrine of the discordsync/bank-sync down-endpoint branches.
# shellcheck disable=SC2034
NODE_EXPORTER_UP=false
if [ -e "$PROBE_DIR/node-exporter.ok" ]; then
  if [ -n "$NODE_EXPORTER_VALIDATED_VIA" ]; then
    warn "Node exporter: tree port ${NODE_EXPORTER_PORT} dark — vocabulary validated against the RUNNING collector at ${NODE_EXPORTER_RUNNING_ADDR} (port migration in flight, one-deploy lag)"
  elif [ "$NODE_EXPORTER_SLOW_RETRY" = true ]; then
    pass "Node exporter (port ${node_exporter_retry_port}) responding on the slow retry (the 5s probe timed out under load, the 60s budget answered)"
  else
    pass "Node exporter (port ${NODE_EXPORTER_PORT}) responding"
  fi
  cat "$PROBE_DIR/node-exporter.body" >>"$METRICS_FILE"
  # shellcheck disable=SC2034
  NODE_EXPORTER_UP=true
else
  warn "Node exporter (port ${node_exporter_retry_port}) not responding (5s and 60s probes): the metrics it serves are UNVERIFIED, their absences below are downgraded to warnings (infrastructure signal, never a phantom verdict)"
fi

if [ -e "$PROBE_DIR/monitor365.ok" ]; then
  pass "Monitor365 metrics (port ${MONITOR365_PORT}) responding"
  # shellcheck disable=SC2034
  MONITOR365_UP=true
  cat "$PROBE_DIR/monitor365.body" >>"$METRICS_FILE"
elif [ "$MONITOR365_DEPLOYED" = true ]; then
  warn "Monitor365 metrics (port ${MONITOR365_PORT}) not responding — monitor365 metrics will be skipped"
fi

# Read by the sourced metrics-gate.sh.
# shellcheck disable=SC2034
DISCORDSYNC_API_UP=false
BANKSYNC_UP=false
for port_name in $GATUS_SERVICE_METRIC_PORTS; do
  port_num=$(cat "$PROBE_DIR/svc-$port_name.port" 2>/dev/null || echo "")
  if [ -n "$port_num" ] && [ -e "$PROBE_DIR/svc-$port_name.ok" ]; then
    pass "Service metrics '${port_name}' (port ${port_num}) responding"
    cat "$PROBE_DIR/svc-$port_name.body" >>"$METRICS_FILE"
    if [ "${port_name}" = "discordsync-api" ]; then
      # shellcheck disable=SC2034
      DISCORDSYNC_API_UP=true
    fi
    if [ "${port_name}" = "cv" ]; then
      # shellcheck disable=SC2034
      CV_ENDPOINT_UP=true
    fi
    if [ "${port_name}" = "bank-sync" ]; then
      # shellcheck disable=SC2034
      BANKSYNC_UP=true
    fi
  elif
    [ "${port_name}" = "cv" ] &&
      [ "$(cat "$PROBE_DIR/svc-cv.code" 2>/dev/null || true)" = "401" ]
  then
    # cv /metrics is X-API-Key gated by design: 401 proves the endpoint (and
    # service) is UP — the authenticated gatus check owns metric visibility.
    # Without this branch every deploy paid a false "not responding" warn
    # for a healthy auth-gated service (observed on every run since the
    # 2026-09-09 gating).
    pass "Service metrics 'cv' (port ${port_num}) auth-gated: 401 — endpoint UP, gatus X-API-Key check owns visibility"
  else
    warn "Service metrics '${port_name}' (port ${port_num:-unresolved}) not responding — its gatus pats will flag absent"
  fi
done

# Metrics known to come from Monitor365's endpoint (not node exporter textfile).
# When Monitor365 is down, these are absent for infrastructure reasons, not
# because they're phantom metrics in the config.
# Read by the sourced metrics-gate.sh.
# shellcheck disable=SC2034
MONITOR365_METRICS="collector_cycles collector_events_collected cloud_sync_cycle_duration_count cloud_sync_upload_backlog_size"

# Textfile-collector breakage on the RUNNING system (2026-09-02, live twice):
# a collector emitting a value-less line ("metric " + empty var) makes
# node_exporter reject the ENTIRE textfile — every system_* metric goes dark
# at once and this gate hard-blocked the very deploy carrying the collector
# fix (chicken-and-egg). node_textfile_scrape_error=1 is the POSITIVE
# infra-down signal: absent textfile metrics are then an infrastructure
# signal, not config phantoms — WARN, never block (same doctrine as the
# monitor365/discordsync down-endpoint exceptions).
# Read by the sourced metrics-gate.sh.
# shellcheck disable=SC2034
TEXTFILE_SCRAPE_ERROR=false
if [ -s "$METRICS_FILE" ] && grep -qE '^node_textfile_scrape_error 1' "$METRICS_FILE"; then
  # shellcheck disable=SC2034
  TEXTFILE_SCRAPE_ERROR=true
  warn "node_textfile_scrape_error=1 — the RUNNING system's textfile collector is broken (a .prom file is being rejected whole). Absent textfile metrics below are downgraded to warnings; deploying the collector fix is the remedy. Inspect: ls /var/lib/prometheus-node-exporter/textfile_collectors/ + journalctl -u '*-metrics' -n 30"
  # Surface the offending lines directly — a metric line with a name but no
  # value is the exact syntax node_exporter rejects.
  for pf in /var/lib/prometheus-node-exporter/textfile_collectors/*.prom; do
    if [ -r "$pf" ] && bad_lines=$(grep -nE '^[a-zA-Z_:][a-zA-Z0-9_:]*(\{[^}]*\})?[[:space:]]*$' "$pf" 2>/dev/null); then
      warn "value-less metric lines in $pf (rejects the whole file): $(echo "$bad_lines" | head -3 | tr '\n' ';')"
    fi
  done
fi

# Same doctrine for discordsync's OWN :8085 endpoint metrics (2026-08-31
# 00:10 live block: the user deliberately STOPPED discordsync to relieve IO
# pressure — its endpoint vanished and the phantom-metric gate hard-failed
# EVERY subsequent deploy, including deploys unrelated to discordsync. A
# stopped/failed service's endpoint metrics are an infrastructure signal,
# not a config bug: WARN, never block. The gatus checks for discordsync go
# red on their own while it is down — that is the correct visibility.)
# Read by the sourced metrics-gate.sh.
# shellcheck disable=SC2034
DISCORDSYNC_METRICS="discordsync_projection_dlq_legacy_depth discordsync_projection_dlq_legacy_unchanged discordsync_turso_local_only_mode"

# Same doctrine for bank-sync's OWN :8097 endpoint metrics (2026-09-14 live
# block: a boot-time mnt-pool.mount job cancellation left bank-sync INACTIVE
# for the whole boot — enabled, not failed, nothing converged it — and its
# gatus-patted sync metrics went absent, hard-failing §10 on every deploy,
# including deploys unrelated to bank-sync. A down service's endpoint metrics
# are an infrastructure signal, not a config bug: WARN, never block. The
# gatus Bank-Sync checks go red on their own while it is down — that is the
# correct visibility; pool-usb-recovery now converges the inactive class.)
# Read by the sourced metrics-gate.sh.
# shellcheck disable=SC2034
BANKSYNC_METRICS="bank_sync_last_sync_timestamp_seconds bank_sync_sync_consecutive_failures"

# Forgejo mirror journal-scan metrics: the collector emits the errors_30m/
# erroring pair ONLY when its bounded journalctl scan succeeds — on scan
# failure (timeout under IO pressure) it reports
# system_forgejo_mirror_scrape_errors=1 and the pair is ABSENT BY DESIGN
# (fail-closed, 2026-09-02 fix). Keyed on the POSITIVE signal, not a name
# list: when the running system itself reports the scan failed, absence is
# an infrastructure signal, not a config phantom.
# Read by the sourced metrics-gate.sh.
# shellcheck disable=SC2034
FORGEJO_SCAN_FAILED=false
if [ -s "$METRICS_FILE" ] && grep -qE '^system_forgejo_mirror_scrape_errors 1' "$METRICS_FILE"; then
  # shellcheck disable=SC2034
  FORGEJO_SCAN_FAILED=true
fi

# Same doctrine for the pocket-id SQLITE_BUSY scan (2026-09-02): the busy
# events/over-threshold pair is emitted ONLY on scan success; on failure
# system_pocket_id_busy_scrape_errors=1 and the pair is absent BY DESIGN.
# Read by the sourced metrics-gate.sh.
# shellcheck disable=SC2034
POCKET_ID_SCAN_FAILED=false
if [ -s "$METRICS_FILE" ] && grep -qE '^system_pocket_id_busy_scrape_errors 1' "$METRICS_FILE"; then
  # shellcheck disable=SC2034
  POCKET_ID_SCAN_FAILED=true
fi

if [ -s "$METRICS_FILE" ]; then
  MISSING_METRICS=0
  # Metrics not yet emitted by the RUNNING system (pre-deploy). These metrics
  # exist in the to-be-deployed config but not in the currently running system.
  # Remove entries after deploy verification confirms them in /metrics.
  #
  # 2026-08-24 sweep (docs/status 2026-08-2* harvest): verified live against
  # the textfile collectors in /var/lib/prometheus-node-exporter/textfile_collectors
  # and REMOVED — 21 entries retired: system_zram_* (5), system_lan_nic_present,
  # system_das_link_present, system_current_system_profiled,
  # system_forgejo_mirror_* (3), node_psi_memory_warning/_some_avg60,
  # system_crush_sessions(_over_threshold), system_cgroup_mem_{,anon_,shmem_,
  # unevictable_}bytes (4), sev1_bridge_{alerts_active,runs_total}.
  # clickhouse_xfs_* were retired earlier (2026-08-22 XFS session).
  # discordsync_projection_dlq_legacy_depth (2026-08-21): RETIRED from this
  # list 2026-08-25 — the input bump to 2862b613 landed the metric live
  # (11,404 frozen rows, truthful). The gatus check now asserts the companion
  # discordsync_projection_dlq_legacy_unchanged flag (growth detector) — that
  # one is NEW in the same deploy, listed below; remove after this deploy
  # confirms it in :8085/metrics (expected 1 = stable backlog).
  # discordsync_projection_dlq_legacy_unchanged (2026-08-25): emitted by the
  # discordsync rev 2862b613 gauge added for the "Legacy DLQ Stable" check.
  # bank_sync_* (2026-08-22): the gatus "Bank-Sync Sync Health" probe
  # (2026-08-21 session) references the sync_errors/last_sync metrics from
  # bank-sync's own :8097/metrics exporter. UNVERIFIABLE while the DAS is
  # detached (bank-sync dataDir lives on /mnt/pool → service dependency-down):
  # the locked flake input (5d7866f) verifiably emits both
  # (internal/server/metrics.go:257,299 — verified against the locked rev
  # 2026-08-22). Remove after the first post-DAS-recovery deploy confirms
  # them (post-deploy-check.sh Bank-Sync section asserts :8097/metrics).
  # system_dnsblockd_metrics_fresh (2026-08-28): new wedge tripwire from the
  # monitoring-hardening round — the running generation's collector doesn't
  # emit it yet, so pre-deploy sees absence. Remove after the first deploy
  # confirms it in the textfile collector output.
  # system_oomd_kills_scrape_errors (2026-08-31): REMOVED same day — the
  # deploy that introduced it confirmed the metric live in the textfile
  # (scrape_errors 0, collector runs 1.3s flat after the bounding fix).
  # 2026-08-31 sweep (follow-up session): retired 10 entries after probing
  # the live endpoints — signoz_traces_{missing,reporting},
  # signoz_coverage_scrape_errors, signoz_logs_pipeline_stale,
  # system_user_units_{failed,scrape_errors}, system_dnsblockd_metrics_fresh
  # (all :9400 textfile) + discordsync_projection_dlq_legacy_unchanged,
  # discordsync_turso_local_only_mode (:8085) + bank_sync_sync_errors_total,
  # bank_sync_last_sync_timestamp_seconds (:8097, DAS back). Every entry in
  # this list must die the moment its metric is confirmed live — the list is
  # a one-deploy loan, not a museum.
  # signoz_traces_upstream_gaps_over_threshold (2026-08-31): gap-budget
  # ratchet metric from the same session — appears with the deploy that adds
  # the "SigNoz Trace Gap Budget" gatus check. Remove after confirmation.
  # pool_usb_recovery_members_present / _device_errors (2026-08-31): added by
  # the pool-recovery session (545a102b, healthy-members gatus check); the
  # pool-recovery-metrics collector carrying them is a NEW unit in this same
  # deploy — the running system cannot serve them pre-switch. Remove after
  # this deploy confirms them in the textfile.
  # 2026-09-02 sweep: RETIRED the three entries above (signoz gap budget +
  # both pool_usb_recovery gauges) — the 2026-09-02 pre-deploy run confirmed
  # all three present in :9400/metrics.
  # system_local_dns_resolves (2026-09-02): RETIRED same day — confirmed
  # live in the system_health textfile (value 1) by the follow-up session.
  # system_pma_commit_* trio + niri_aw_* pair (2026-09-02/03): RETIRED
  # 2026-09-03 12:5x — all five confirmed LIVE in :9400/metrics on the
  # h4w1yz17 generation (pocket-id pair retired earlier the same day).
  # The list is empty; re-add ONLY when a deploy introduces metrics the
  # running generation's collector cannot yet emit.
  # system_stuck_dstate_processes (2026-09-04): RETIRED 2026-09-09 — this
  # gate's own run confirmed it live in :9400/metrics (nonzero until the
  # owed reboot clears the amdxdna corpse pile).
  # cv_autoapply_passes / cv_autoapply_pass_errors (2026-09-09): RETIRED same
  # day — all five cv_autoapply_* gauges confirmed LIVE via the authenticated
  # probe (X-API-Key, --compressed); the gate's unauthenticated probe can
  # never see them (401), so they are handled by the CV_ENDPOINT_UP branch
  # in metrics-gate.sh, not by this one-deploy loan.
  # The list is empty; re-add ONLY when a deploy introduces metrics the
  # running generation's collector cannot yet emit.
  # Read by the sourced metrics-gate.sh.
  # Loan-list history: 2026-09-12 pool-smart quartile (first deploy of
  # pool-smart-metrics.service) + 2026-09-13 btrfs canary trio
  # (btrfs_root_snapshots / btrfs_rescue_snapshots / btrfs_rescue_append_only
  # — new block in the EXISTING btrfs-health-metrics collector; same-collector
  # btrfs_scrub_error_free stayed present, proving version-skew not phantom).
  # BOTH sets confirmed live in their textfiles post-switch on 2026-09-13 —
  # retired same day. The list is empty; re-add ONLY when a deploy introduces
  # metrics the running generation's collector cannot yet emit.
  # 2026-10-17: signoz_logs_pipeline_stale — loaned while it was added to
  # the EXISTING signoz-coverage collector and its gatus check was ALREADY
  # deployed (the running gatus.yaml references it), so the gatus-config-diff
  # auto-loan cannot see it (no config delta) and the running collector
  # cannot emit it yet — version-skew class.
  # RETIRED 2026-10-18: §10 reports the metric present in /metrics (the
  # loan's own self-cleaning branch flagged it as stale), so keeping it
  # would only mask a phantom regression under that name.
  # shellcheck disable=SC2034
  KNOWN_NEW_METRICS=""
  # Auto-derivation (2026-09-13, replaces the error-prone manual loan):
  # metrics referenced by the TO-BE-DEPLOYED gatus config but ABSENT from
  # the RUNNING generation's config cannot be visible to the running system
  # yet — exactly the "new in this deploy" class — so they get the WARN
  # loan automatically, derived from the config diff instead of a
  # hand-maintained list. The self-cleaning branch in metrics-gate.sh warns
  # on any loan entry already present in /metrics, so stale loans (the
  # 11-entry 2026-08-30 backlog) surface on every run until retired.
  # Locator: nixpkgs' gatus module passes the config via the GATUS_CONFIG_PATH
  # env var (verified live 2026-09-13); --config.file is the upstream-CLI
  # fallback. tr -d '"' strips the systemd Environment quoting.
  DEPLOYED_GATUS_CFG=$(systemctl cat gatus 2>/dev/null | grep -oE 'GATUS_CONFIG_PATH=[^[:space:]]+' | head -1 | cut -d= -f2- | tr -d '"' || true)
  if [ -z "$DEPLOYED_GATUS_CFG" ]; then
    DEPLOYED_GATUS_CFG=$(systemctl cat gatus 2>/dev/null | grep -oE -- '--config\.file[= ][^[:space:]]+' | awk '{print $NF}' | head -1 || true)
  fi
  if [ -n "$DEPLOYED_GATUS_CFG" ] && [ -r "$DEPLOYED_GATUS_CFG" ]; then
    DEPLOYED_METRICS=$(GATUS_CONFIG="$DEPLOYED_GATUS_CFG" extract_gatus_metrics || true)
    # The TO-BE-DEPLOYED side must be the RENDERED settings (nix eval), never
    # the default GATUS_CONFIG (.nix source): the source carries enable-gated
    # lib.optionals blocks (monitor365, disabled since 2026-08-12) whose pat()
    # tokens never reach the deployed YAML — source-vs-deployed diffing fired
    # a permanent false loan for cloud_sync_* / collector_events_collected on
    # EVERY deploy (observed live 2026-09-14; rendered-vs-deployed diff is
    # empty both ways). gsub re-escapes real newlines inside condition strings
    # back to the literal \n the anchored-form extractor matches.
    TOBE_GATUS_CFG=$(mktemp)
    if nix --extra-experimental-features 'nix-command flakes' eval --json \
      '.#nixosConfigurations.evo-x2.config.services.gatus.settings' 2>/dev/null |
      jq -r '.. | strings | gsub("\n"; "\\n")' >"$TOBE_GATUS_CFG" && [ -s "$TOBE_GATUS_CFG" ]; then
      AUTO_NEW_METRICS=$(comm -23 <(GATUS_CONFIG="$TOBE_GATUS_CFG" extract_gatus_metrics) <(printf '%s\n' "$DEPLOYED_METRICS" | sort -u) || true)
    else
      warn "Could not eval the to-be-deployed gatus settings — auto-loan fell back to the .nix source (enable-gated blocks may produce false loans)"
      AUTO_NEW_METRICS=$(comm -23 <(extract_gatus_metrics) <(printf '%s\n' "$DEPLOYED_METRICS" | sort -u) || true)
    fi
    rm -f "$TOBE_GATUS_CFG"
    if [ -n "$AUTO_NEW_METRICS" ]; then
      warn "Auto-derived new-metric loan from the gatus-config diff (absent from the running generation's config): $(echo "$AUTO_NEW_METRICS" | tr '\n' ' ')"
      KNOWN_NEW_METRICS="$KNOWN_NEW_METRICS $AUTO_NEW_METRICS"
    else
      pass "gatus-config diff: no new metrics vs the running generation (no loan needed)"
    fi
  else
    warn "Could not read the running generation's gatus config — new-metric auto-derivation skipped (manual KNOWN_NEW_METRICS still applies)"
  fi
  for metric in $(extract_gatus_metrics); do
    metrics_gate_classify_absence "$metric" || MISSING_METRICS=$((MISSING_METRICS + 1))
  done
  if [ "$MISSING_METRICS" -gt 0 ]; then
    warn "$MISSING_METRICS phantom metric/metrics — check if the emitting service is running or if the metric name changed"
  fi
else
  warn "No metrics endpoints responding — cannot validate phantom metrics"
fi

# Stale-loan aggregation (2026-09-15): with >3 self-cleaning WARNs the
# per-metric lines are noise — one summary line carries the retirement list.
metrics_gate_stale_loan_summary

if [ "$SECTION10_ONLY" = true ]; then
  echo ""
  echo "=== Summary: $PASS passed, $WARN warnings, $FAIL failed ==="
  if [ "$FAIL" -gt 0 ]; then
    echo ""
    echo "❌ DEPLOY BLOCKED — fix failures above before deploying"
    exit 1
  fi
  echo ""
  echo "✅ §10-only run passed — safe (full gate still runs inside nix run .#deploy)"
  exit 0
fi

# 11. vendorHash freshness — the deploy build's FOD set, realised and proven
# The toplevel --dry-run previews what `nh os switch` builds on this commit
# (a preview that cannot eval FAILs: 2026-11-25, the 01:35 deploy died on
# a stale library-policy vendorHash the gate never previewed; only the
# known-benign nix error classes are read past). When anything is built
# locally, the gate walks every *-go-modules.drv of the toplevel's
# derivation closure in two legs over one enumeration:
#   1. `nix-store --realise --keep-going` on each FOD whose output is not
#      valid, which is what the deploy build would build or fetch itself,
#      so a stale vendorHash fails here with every got-hash in hand
#      instead of ~12 minutes into the build;
#   2. the store's own record of every FOD: deriver == current drv is
#      proof, anything else is re-verified with `nix-store --realise
#      --check`, and an output still not valid after a "successful"
#      realise FAILs.
# rc 0 is not a build: until 2026-11-27 leg 1 ran `nix build <drv>`, which
# returns 0 without touching the output on this nix, so every "N uncached
# FODs built clean" line since 2026-10-04 was unproven while deploys died
# on FODs it had called clean. A CACHED FOD is not proof either: a
# fixed-output path is keyed by the SPECIFIED hash, so a lock float that
# moves a package's source while the vendorHash literal stays makes nix
# reuse the OLD module tree and the deploy dies at compile time
# (go-taskqueue + journal, the 12:0x deploy). One FAIL per stale FOD with
# its got-hash: feed this log to scripts/fod-hash-diff.sh --apply.
# Mechanics + fixtures: scripts/lib/vendor-freshness.sh.
echo ""
echo "11. vendorHash freshness (deploy FOD set realised + store-record audit)"
# SC2034: callbacks are read inside the sourced vendor-freshness.sh.
# shellcheck disable=SC2034
VENDOR_FRESHNESS_PASS=pass VENDOR_FRESHNESS_FAIL=fail
# `|| true`: the gate returns non-zero on failure now, and §12-§22 must still
# run (one battery gives the whole picture); the final summary exits on FAIL.
vendor_freshness_run_gate || true

# 12. ExecStart executables exist — 203/EXEC prevention
# A unit whose ExecStart path doesn't exist fails instantly with status=203/EXEC,
# restarts to start-limit-hit, and blocks activation with exit 4 (seen live with
# fastflowlm 2026-08-17: package had flat layout, unit referenced bin/flm).
# Eval can't check store-path existence — this catches it pre-deploy.
echo ""
echo "12. ExecStart executable existence (203/EXEC prevention)"
EXECSTARTS=$(nix eval --json .#nixosConfigurations.evo-x2.config.systemd.services --apply '
  builtins.mapAttrs (name: svc:
    let
      es = svc.serviceConfig.ExecStart or null;
      lines = if es == null then [] else if builtins.isList es then es else [ es ];
    in map (line: { unit = name; line = builtins.toString line; }) lines
  )' 2>/dev/null | jq -r '.[] | .[] | "\(.unit)\t\(.line)"' 2>/dev/null || echo "")
if [ -z "$EXECSTARTS" ]; then
  warn "Could not evaluate ExecStart lines — skipping 203/EXEC check"
else
  EXECSTART_MISSING=0
  while IFS=$'\t' read -r unit line; do
    # Strip systemd prefix modifiers (-, :, +, !) and take the first token.
    bin=$(echo "$line" | sed 's/^[-:+!]*//' | awk '{print $1}')
    # Skip lines with runtime expansion (%H, $VAR, ${...}) or non-absolute paths.
    case "$bin" in
    /*) ;;
    *) continue ;;
    esac
    case "$bin" in
    *%* | *'$'*) continue ;;
    esac
    if [ ! -x "$bin" ]; then
      case "$bin" in
      /nix/store/*)
        outRoot=$(echo "$bin" | cut -d/ -f1-4)
        if [ -d "$outRoot" ]; then
          fail "$unit: ExecStart binary missing inside BUILT output: $bin (203/EXEC — package layout bug, path can never exist)"
          EXECSTART_MISSING=$((EXECSTART_MISSING + 1))
        else
          warn "$unit: ExecStart binary not built yet: $bin (verify layout after build)"
        fi
        ;;
      *)
        fail "$unit: ExecStart binary missing: $bin (would fail 203/EXEC)"
        EXECSTART_MISSING=$((EXECSTART_MISSING + 1))
        ;;
      esac
    fi
  done <<<"$EXECSTARTS"
  TOTAL_LINES=$(echo "$EXECSTARTS" | wc -l)
  if [ "$EXECSTART_MISSING" -eq 0 ]; then
    pass "All $TOTAL_LINES ExecStart binaries exist"
  fi
fi

# 13. Offsite Borg go-live wiring (enable-gated; dormant until go-live)
# services.offsite-borg ships disabled and the units only render when the
# owner flips enable, so this fires on the GO-LIVE deploy itself: the
# tripwire + marker + sops-env wiring must land in the SAME change that
# enables the job, as must the ioTier.background IO tier (best-effort/6 —
# nixpkgs' idle class starves on this box; a starved nightly job pages
# stale with no path to green). Without the tripwire a PLACEHOLDER repo
# dies in an opaque ssh error instead of the checklist pointer; without
# the ExecStartPost marker backup-coordination pages stale forever with
# no path to green (the cv-backup silent-no-op class).
echo ""
echo "13. Offsite Borg go-live wiring"
# The disabled shape IS an eval error (mkIf cfg.enable hides the job from
# systemd.services, so nix fails "does not provide attribute ..."), which is
# why the old `|| echo ""` + empty-check silently skipped ANY eval failure —
# daemon restarts, store hiccups, real config errors all read as "disabled".
# Classify the raw stderr instead (the §1 block-level attribution pattern):
# only the exact borgbackup-job-hetzner attribute-missing shape means
# disabled → SKIP; anything else FAILS LOUD with the raw error so the gate
# cannot blind-skip the go-live deploy it exists to gate.
BORG_EVAL_ERR=$(mktemp)
BORG_SVC=""
BORG_SVC=$(nix eval --json .#nixosConfigurations.evo-x2.config.systemd.services.borgbackup-job-hetzner.serviceConfig 2>"$BORG_EVAL_ERR") || true
if [ -n "$BORG_SVC" ]; then
  ob_pre_deploy "$BORG_SVC"
elif [ "$(ob_classify_eval_error "$BORG_EVAL_ERR")" = "disabled" ]; then
  ob_pre_deploy ""
else
  fail "offsite-borg §13 eval failed — NOT the known disabled shape; refusing to blind-skip the go-live gate (raw error follows):"
  tail -20 "$BORG_EVAL_ERR"
fi
rm -f "$BORG_EVAL_ERR"

# 14. restic storage-history wiring (storage-collector indefinite history tier)
# Landed 2026-10-12 (a4ab0f82): nightly restic archive of the REAL
# StateDirectory (/var/lib/private/storage-collector) to
# /mnt/pool/backups/restic-storage-history with NO pruneOpts — indefinite
# retention IS the design (the year-scale trend record; a pruneOpts addition
# silently destroys it). Assertions live in scripts/lib/storage-history-smoke.sh
# (sh_pre_deploy — fixture-tested, never a drifted copy). Catches the cv-backup
# silent-no-op class at wiring level: the ExecStartPost .last_success marker
# (backup-coordination freshness + the aggregate "All Backups Healthy" Gatus
# check), RequiresMountsFor=/mnt/pool (no shadow-dir writes on a detached DAS),
# the ioTier.background tier, and the 04:20 timer shape. Same anti-blind-skip
# discipline as §13: only the exact attribute-missing shape (storage-collector
# module disabled ⇒ the units are absent from systemd.services) may SKIP; any
# other eval failure (daemon restart, store hiccup, real config error) FAILS
# LOUD instead of skipping the gate.
echo ""
echo "14. restic storage-history wiring"
SH_EVAL_ERR=$(mktemp)
SH_SVC=""
SH_SVC=$(nix eval --json .#nixosConfigurations.evo-x2.config.systemd.services.restic-backups-storage-history.serviceConfig 2>"$SH_EVAL_ERR") || true
if [ -n "$SH_SVC" ]; then
  SH_OPTS=$(nix eval --json .#nixosConfigurations.evo-x2.config.services.restic.backups.storage-history 2>/dev/null || echo "")
  SH_UNIT=$(nix eval --json .#nixosConfigurations.evo-x2.config.systemd.services.restic-backups-storage-history.unitConfig 2>/dev/null || echo "")
  SH_SETUP=$(nix eval --json .#nixosConfigurations.evo-x2.config.systemd.services.restic-storage-history-setup.serviceConfig 2>/dev/null || echo "")
  if [ -z "$SH_OPTS" ] || [ -z "$SH_UNIT" ] || [ -z "$SH_SETUP" ]; then
    fail "storage-history §14 secondary eval returned empty (opts/unit/setup) — refusing to assert against a half-read config"
  else
    sh_pre_deploy "$SH_OPTS" "$SH_SVC" "$SH_UNIT" "$SH_SETUP"
  fi
elif [ "$(sh_classify_eval_error "$SH_EVAL_ERR")" = "disabled" ]; then
  warn "storage-history tier not rendered (storage-collector disabled in the to-be-deployed config) — skipped"
else
  fail "storage-history §14 eval failed — NOT the known disabled shape; refusing to blind-skip (raw error follows):"
  tail -20 "$SH_EVAL_ERR"
fi
rm -f "$SH_EVAL_ERR"

# 15. Pre-vacuum journal evidence gate
# journald auto-vacuums at SystemMaxUse (8G); three autopsies (10-03 triage,
# freeze-27, freeze-28) were won-or-lost on whether an evidence pull landed
# before the vacuum ate the boot. The gate refuses when an exposed boot still
# on disk has NO committed evidence file AND an open stability row cites its
# window. Fixture-tested by checks.pre-vacuum-gate-selftest.
echo ""
echo "15. Pre-vacuum journal evidence gate"
if PVG_OUT=$(bash scripts/pre-vacuum-evidence-gate.sh 2>&1); then
  pass "pre-vacuum evidence gate: every exposed boot with an open stability row has committed evidence"
  echo "$PVG_OUT" | grep -E 'vacuum clock|unpulled' | sed 's/^/    /' || true
else
  fail "pre-vacuum evidence gate REFUSED — pull the listed boot(s) into docs/status/ before deploying (journal vacuum can erase them any time):"
  # printf not echo: shellcheck SC2001 flags the echo|sed indent form
  # (parameter expansion cannot anchor per-line, so the lint is a false
  # positive here — printf sidesteps the pattern without suppressing it).
  printf '%s\n' "$PVG_OUT" | sed 's/^/    /'
fi

# 16. PapDashboard tile-icon inventory (2026-10-17 icon-pack go-live)
# Every pack-relative icon in the to-be-deployed rendered config must exist
# in the pack subset the unit will serve (PAP_ICONS_DIR). The eval gates in
# papdashboard.nix catch icon FORM (assertion) and build-time existence
# (dashboardIcons runCommand); this leg re-verifies the pair end-to-end
# against the config about to switch, so a half-wired icon surface cannot
# ship (the "merge carried the values, dropped the feature" class that left
# the dashboard monogram-only for a month). A config with ZERO pack icons
# also fails: that shape is the capability dropped, not a choice. Same
# anti-blind-skip discipline as §13/§14: only the exact attribute-missing
# shape (module disabled) may SKIP; any other eval failure fails LOUD.
# 2026-10-18: coverage arm added — icons < tiles fails (deploy-time mirror
# of the runtime icons_ok). Body lives in pap_section16() above so
# --section-16-only can loop it cheaply.
pap_section16

# 17. Zombie-mount detector (2026-08-16 buildcache class; status report
# 2026-08-16_19-12 §f.13). A USB hot-unplug/replug reassigns the device
# letter without clearing the VFS mount entry: findmnt still reports the
# OLD /dev/sdX (gone from lsblk), every I/O on the mount fails EIO, and
# df serves stale superblock numbers — the phantom-green class that kept
# Gatus green through a 9-flap storm. This gate crosschecks every live
# /mnt/* mount's device against sysfs and runs a real-IO probe; either
# trip blocks the deploy (buildcache-init's EIO chown would block
# activation anyway) with the documented recovery hint. Verdict logic
# lives in scripts/lib/zombie-mount-gate.sh (the §10/§11/§13/§14/§15/§16
# extraction pattern); the negative-path fixture selftest is
# scripts/test-zombie-mount-gate.sh → checks.zombie-mount-gate-selftest.
echo ""
echo "17. Zombie-mount detector"
# Verdict producers read inside the sourced zombie-mount-gate.sh (same
# SC2034 reasoning as the metrics-gate/OB producers above).
# shellcheck disable=SC2034
ZM_PASS=pass ZM_FAIL=fail
zm_scan

# 18. Shadow-split gate (2026-10-26 wave-6 class; storage.md ready row 1).
# A hot-tier mount landing over a NON-empty service data dir must be caught
# BEFORE the switch: wave 6 mounted an EMPTY /hot/postgres over live
# /var/lib/postgresql and four co-tenant DBs ran empty 2.5 days. Since
# 2026-11-14 the gate is mount-state aware: a shadow path that is ALREADY
# a live mountpoint is judged by its mount (fsroot must equal the declared
# subvol — content probes through a live mount read the subvol through
# the mount and compare it to itself, which made every steady-state line
# a self-comparison PASS that read like "data on both disks"); foreign
# mounts FAIL (data) / WARN (cache); only NOT-yet-mounted shadows run the
# content ladder (empty-subvol-over-nonempty-shadow = wave-6 signature
# FAIL, PG_VERSION presence parity FAIL, prepared-copy parity bands +
# EACCES degradation WARN). Body lives in shadow_split_section18() above
# so --section-18-only can loop it cheaply.
# Fixture-tested by scripts/test-predeploy-shadow-split.sh via the
# `shadow-split-gate-selftest` flake check (42 cases: verdict ladders +
# STRICT legs + the 0700-parent hidden-shadow class — ticketless degrade
# WARN vs privileged real verdict, 2026-11-13 — and the mount-state
# prelude: live-mounted PASS with the content ladder skipped, foreign
# FAIL/WARN, automount resolved/unresolved, 2026-11-14).
shadow_split_section18

# 19. Sops manifest check-mode (pipeline.md superb-v3 S-0002; source:
# docs/status/archived/2026-08-18_20-38_issue-138-twenty-v2.32-upgrade-self-review.md §e.1).
# The 20:03 class: a key declared in sops.nix but absent from the encrypted
# yaml killed a deploy at BUILD time while pre-deploy-check was green. The
# eval-time sops-key/recipient audits catch the static shape, but the
# manifest's own sopsfile check (pre-build, via its checkPhase), live-host-key
# recipient binding, and a full decrypt smoke only run HERE. Delegation
# pattern: §15/§18 (standalone gate script, fixture-tested by
# scripts/test-predeploy-sops.sh).
echo ""
echo "19. Sops manifest check-mode (secrets drift fails BEFORE switch)"
sops_gate_out=""
sops_gate_rc=0
sops_gate_out=$(bash scripts/sops-predeploy-gate.sh 2>&1) || sops_gate_rc=$?
if [ "$sops_gate_rc" -eq 0 ]; then
  sops_gate_warns=$(grep -c '^WARN:' <<<"$sops_gate_out" || true)
  if [ "${sops_gate_warns:-0}" -gt 0 ]; then
    warn "sops gate: green with $sops_gate_warns visible skip(s) — decrypt coverage reduced, details below"
  else
    pass "sops gate: manifest sopsfile check green + live host key bound + full decrypt smoke green"
  fi
  grep -E '^(PASS|WARN):' <<<"$sops_gate_out" | sed 's/^/    /' || true
else
  fail "sops gate REFUSED — secret wiring is broken (missing key / host-key recipient drift / decrypt failure); the deploy would die at build or ACTIVATION (after a full build, the worst moment). Fix BEFORE deploying:"
  printf '%s\n' "$sops_gate_out" | sed 's/^/    /'
fi

# 20. Parked-trash size warning (storage.md "make parked-trash size
# observable" row; 2026-11-06). 55G sat invisible in ~/.local/share/Trash
# for a month (2026-10-08 →) — trash burns down via the trash-prune user
# timer (30d age expiry), but a deploy window is the right moment to surface
# a large parked Trash: it inflates the snapshot pin window on the home
# subvol until emptied. WARN-only by design — trash never blocks a deploy.
# The trash_size_bytes textfile metric (trash-metrics service) is the
# continuous leg; this is the deploy-time backstop.
echo ""
echo "20. Parked-trash size (home Trash threshold warning)"
TRASH_WARN_BYTES=$((10 * 1024 * 1024 * 1024)) # 10 GiB
trash_dir="/home/lars/.local/share/Trash"
if [ -d "$trash_dir" ]; then
  trash_bytes=$(du -sb "$trash_dir" 2>/dev/null | cut -f1)
  trash_bytes=${trash_bytes:-0}
  if [ "$trash_bytes" -ge "$TRASH_WARN_BYTES" ]; then
    trash_h=$(numfmt --to=iec "$trash_bytes" 2>/dev/null || echo "${trash_bytes}B")
    warn "home Trash holds $trash_h (≥10 GiB) — extents pin through every snapshot until emptied; run trash-empty or wait for the trash-prune timer (30d expiry); continuous metric: trash_size_bytes{path=\"$trash_dir\"}"
  else
    pass "home Trash under threshold ($(numfmt --to=iec "$trash_bytes" 2>/dev/null || echo "${trash_bytes}B"))"
  fi
else
  pass "no home Trash dir"
fi

# 21. Contact-registry drift (advisory; T19, the 2026-11-13 contacts
# data-architecture plan). The registry in docs/agents/data-ownership.md
# is the ONE classification of every contacts surface; this leg surfaces
# silent drift (a banned DAV server family entering an eval module, a
# registry row lost) at the deploy window, WARN-first — promotion to a
# blocker is an owner decision after a quarantine window.
echo ""
echo "21. Contact-registry drift (advisory)"
if [ -f "${_BS_DIR}/check-contact-registry-drift.sh" ]; then
  if ! drift_out=$("${_BS_DIR}/check-contact-registry-drift.sh" 2>&1); then
    warn "contact-registry drift check failed: $drift_out"
  elif echo "$drift_out" | grep -q "drift: [1-9]"; then
    warn "contact-registry drift (advisory): $drift_out"
  else
    pass "contact registry clean"
  fi
else
  warn "check-contact-registry-drift.sh missing (degrade: WARN, never FAIL)"
fi

# 22. PapDashboard federation wiring (F2.2d, plan 2026-11-16 00-37).
# Proves the to-be-deployed PRIMARY posture end-to-end: federation option
# values (enable/role/nodeId), the peerUrl mesh-CGNAT shape, the rendered
# PAP_FED_* unit environment, and the LoadCredential↔sops-secret pair —
# the §16 anti-blind-skip discipline applied to the forwarder. Body lives
# in pap_section22() above so --section-22-only can loop it cheaply.
pap_section22

# Summary
echo ""
echo "=== Summary: $PASS passed, $WARN warnings, $FAIL failed ==="

if [ "$FAIL" -gt 0 ]; then
  echo ""
  echo "❌ DEPLOY BLOCKED — fix failures above before deploying"
  exit 1
fi

echo ""
echo "✅ Pre-deploy checks passed — safe to deploy"
exit 0
