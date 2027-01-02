#!/usr/bin/env bash
# Post-deploy smoke test: verifies that services are FUNCTIONAL, not just alive.
# Runs after `nh os switch` to catch silent failures like:
#   - Wrong package (monitor365 UI 404)
#   - Data-access blocked by hardening (crush-daily empty reports)
#   - Missing vHost configuration (service reachable but no Caddy route)
#
# Usage: nix run .#post-deploy-check
#        or: ./scripts/post-deploy-check.sh
#        ./scripts/post-deploy-check.sh --section-26-only   (the kdump capture contract alone)
#        ./scripts/post-deploy-check.sh --section-29-only   (the display telemetry sampler and Home Assistant's render of it)
#        ./scripts/post-deploy-check.sh --section-30-only   (Hydra: server, queue runner, evaluator, gauges, dump)
#        ./scripts/post-deploy-check.sh --section-31-only   (every timer the running generation wants is running)
#        ./scripts/post-deploy-check.sh --section-32-only   (Home Assistant: the dashboards in YAML mode, the Airspace card)
#        ./scripts/post-deploy-check.sh --section-33-only   (bank-sync NATS JetStream mesh seam publish verdict)
set -euo pipefail

DOMAIN="${SYSTEMNIX_DOMAIN:-home.lan}"
# vHost TLS probe budget: 20s is the FLOOR, sized for the slowest protected
# backend (mr-sync `/` rebuilds its data on a cache miss,
# docs/services/mr-sync.md) so a slow-but-alive backend is not misread as
# unreachable. That backend's Gatus check probes /favicon.ico instead
# (2026-11-25), so the floor is heritage, not a mirror of a Gatus timeout.
# The integration manifest RAISES it to max(client.timeout) across all
# checks when wider (plan T6 2026-11-08: single-sourced from eval truth,
# not a hand-synced global).
VHOST_PROBE_TIMEOUT=20
PASS=0
FAIL=0
SKIP=0
WARN=0
STORM_SUSPECT=0
STORM_IO_AVG60=""

# Every FAIL records a STABLE name (the text before the " - " detail
# separator) so the summary can diff this run's fail set against the
# previous run's baseline: failures already known from the previous deploy
# stay advisory, while NEW ones are this deploy's regression signal (exit 3).
SMOKE_FAIL_NAMES="$(mktemp)"
trap 'rm -f "$SMOKE_FAIL_NAMES"' EXIT
record_fail() {
  printf '%s\n' "${1%% - *}" >>"$SMOKE_FAIL_NAMES"
}

# Enable-gate: is the unit ENABLED in this generation (a .wants symlink
# exists for it or its same-name timer), not merely present? Extracted to
# scripts/lib/unit-enabled-probe.sh 2026-11-08 (fixture harness leg; the
# function contract lives there).
# shellcheck source=scripts/lib/unit-enabled-probe.sh disable=SC1091
source "$(dirname "${BASH_SOURCE[0]}")/lib/unit-enabled-probe.sh"
# Standing failures: the summary's count (scripts/lib/smoke-fail-streaks.sh).
# shellcheck source=scripts/lib/smoke-fail-streaks.sh disable=SC1091
source "$(dirname "${BASH_SOURCE[0]}")/lib/smoke-fail-streaks.sh"

# Colors
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[0;33m'
NC='\033[0m'

check() {
  local name="$1"
  local url="$2"
  local expect_status="${3:-200}"
  local expect_body="${4:-}"

  local response
  local status

  # --compressed: curl ≥8.2x advertises Accept-Encoding by default; servers then
  # gzip the body which an un-decoded grep can never match (phantom "unexpected response")
  response=$(curl -s --compressed -o /tmp/.smoke-body -w "%{http_code}" --max-time 10 "$url" 2>/dev/null || true)
  status="$response"

  if [ "$status" = "000" ]; then
    echo -e "${RED}FAIL${NC} $name - $url unreachable"
    FAIL=$((FAIL + 1))
    record_fail "$name - unreachable"
    return 1
  fi

  if [ "$status" != "$expect_status" ]; then
    echo -e "${RED}FAIL${NC} $name - expected HTTP $expect_status, got $status ($url)"
    FAIL=$((FAIL + 1))
    record_fail "$name - status $status"
    return 1
  fi

  # Read pattern directly from the body file instead of piping through echo.
  # With `set -o pipefail`, `echo "$body" | grep -q` on a large body (>64KB pipe
  # buffer) fails because grep exits at the first match, echo gets SIGPIPE (141)
  # writing the remainder, and pipefail makes the whole pipeline return 141.
  # `! 141` is then treated as success, producing a false FAIL. Reading the file
  # directly avoids the pipe entirely.
  if [ -n "$expect_body" ]; then
    if ! grep -qiE "$expect_body" /tmp/.smoke-body 2>/dev/null; then
      echo -e "${RED}FAIL${NC} $name - status OK ($status) but body mismatch: expected pattern '$expect_body' not found ($url)"
      echo -e "     first 100 chars: $(head -c 100 /tmp/.smoke-body 2>/dev/null)"
      FAIL=$((FAIL + 1))
      record_fail "$name - body mismatch"
      return 1
    fi
  fi

  echo -e "${GREEN}PASS${NC} $name ($status)"
  PASS=$((PASS + 1))
}

check_local() {
  local name="$1"
  local port="$2"
  local path="${3:-/}"
  local expect_status="${4:-200}"
  local expect_body="${5:-}"

  check "$name (localhost:$port)" "http://localhost:$port$path" "$expect_status" "$expect_body"
}

# --- Shared wait helpers ------------------------------------------------------
# Deploy-time warmup tolerance: this script runs seconds after
# switch-to-configuration restarts services, so one-shot probes race slow
# binders (model loads, DB backfills, engine restarts). Both helpers poll
# until a readiness signal holds; the caller's one-shot functional check
# still produces the verdict. Neither sleeps after the final attempt.

# wait_for_200 <url> <attempts> <interval-seconds>
# Poll until the URL answers HTTP 200. Returns 0 on success, 1 on timeout.
wait_for_200() {
  local url="$1" attempts="$2" interval="$3"
  local i
  for i in $(seq 1 "$attempts"); do
    if [ "$(curl -s -o /dev/null -w "%{http_code}" --max-time 5 "$url" 2>/dev/null || true)" = "200" ]; then
      return 0
    fi
    if [ "$i" -lt "$attempts" ]; then sleep "$interval"; fi
  done
  return 1
}

# wait_body_pattern <url> <pattern> <attempts> <interval-seconds>
# Poll until the URL's body matches the fixed-string pattern (BRE). Prints
# the LAST fetched body so callers can capture it for diagnostics; returns
# 0 on match, 1 on timeout. For endpoints whose success signal is content,
# not status (bank-sync dashboard). Bodies are grepped via herestring,
# NEVER `echo "$body" | grep -q`: under set -o pipefail a body larger than
# the 64KiB pipe buffer makes the echo writer die on SIGPIPE (141) the
# moment grep -q exits at its first match - a false "body lacks" FAIL
# (caught live 2026-08-19 when the templ dashboard grew to ~106KiB).
wait_body_pattern() {
  local url="$1" pattern="$2" attempts="$3" interval="$4"
  local body="" i
  for i in $(seq 1 "$attempts"); do
    body=$(curl -s --compressed --max-time 10 "$url" 2>/dev/null || true)
    if grep -q "$pattern" <<<"$body"; then
      printf '%s' "$body"
      return 0
    fi
    if [ "$i" -lt "$attempts" ]; then sleep "$interval"; fi
  done
  printf '%s' "$body"
  return 1
}

# Report helpers for non-HTTP checks (system state, timers, journals, etc.)
report_pass() {
  echo -e "${GREEN}PASS${NC} $1"
  PASS=$((PASS + 1))
}
report_fail() {
  echo -e "${RED}FAIL${NC} $1"
  FAIL=$((FAIL + 1))
  record_fail "$1"
}
report_skip() {
  echo -e "${YELLOW}SKIP${NC} $1"
  SKIP=$((SKIP + 1))
}
report_warn() {
  echo -e "${YELLOW}WARN${NC} $1"
  WARN=$((WARN + 1))
}

# ── §26 kdump capture contract (2026-11-25: two panics, zero evidence) ──
# kdump is configured (crashkernel=512M) and kexec_crash_loaded read 1 on
# every look, yet the 08:57:47 and 11:05:51 cuts captured NOTHING: the
# capture kernel applied the host sysctl bag (vm.min_free_kbytes=2097152)
# inside its 512M reservation and OOM-panicked, and the crashed kernel
# kexec'd BEFORE its kmsg dump. This battery never read the capture path
# (kexec_crash_loaded=1 was its only proof). The crash image is loaded ONCE
# per boot by the BOOTING generation, so a deploy STAGES a capture-path fix
# without making it live. The section (called at §26 below) asserts (1) the
# image is loaded, (2) the DEPLOYED generation carries the contract, (3) says
# when the fix is staged for the next boot, (4) surfaces fresh capture
# evidence, and prints one `kdump-capture:` summary line.
#
# The verdict table is pure and lives here (no scripts/lib/ twin to drift
# from). No fixture harness drives the section end to end (the
# scripts/test-post-deploy-kdump.sh this comment named from 2026-11-25 to
# 2026-12-02 never existed); `--section-26-only` runs it alone, and the
# surfaces it reads are env-overridable.
KDUMP_CURRENT_SYSTEM="${KDUMP_CURRENT_SYSTEM:-/run/current-system}"
# The BOOTING generation: the loaded crash image boots ITS capture-side
# units, so a deployed kdump-save or deadman is live only once the booted
# and the deployed generation carry the same ones.
KDUMP_BOOTED_SYSTEM="${KDUMP_BOOTED_SYSTEM:-/run/booted-system}"
KDUMP_CRASH_LOADED_FILE="${KDUMP_CRASH_LOADED_FILE:-/sys/kernel/kexec_crash_loaded}"
KDUMP_CMDLINE_FILE="${KDUMP_CMDLINE_FILE:-/proc/cmdline}"
KDUMP_CRASH_DIR="${KDUMP_CRASH_DIR:-/var/crash}"
KDUMP_PSTORE_DIR="${KDUMP_PSTORE_DIR:-/var/lib/systemd-pstore}"

# kdump_unit_has_condition <unit text> <condition line>
# True when the text carries the EXACT unit line (whitespace-normalized, so
# the systemd-accepted `Key = value` spacing counts too). Line-exact on
# purpose: ConditionPathExists=!/proc/vmcore and ConditionPathExists=/proc/vmcore
# are opposite verdicts, and a substring match would conflate them.
kdump_unit_has_condition() {
  local text="$1" want="$2" line
  local -a words
  while IFS= read -r line; do
    read -r -a words <<<"$line" || true
    [ "${#words[@]}" -gt 0 ] || continue
    line="${words[*]}"
    [ "${line// /}" = "$want" ] && return 0
  done <<<"$text"
  return 1
}

# kdump_unit_line_has <unit text> <key> <value>
# True when a `<Key>=...` line of the text lists <value> among its words
# (`Key=v1 v2` and `Key = v1 v2` are one line to systemd). A unit carries
# several Before=/WantedBy= entries on one line, so a whole-line compare
# cannot see one of them.
kdump_unit_line_has() {
  local text="$1" key="$2" value="$3" line w
  local -a words values
  while IFS= read -r line; do
    read -r -a words <<<"$line" || true
    [ "${#words[@]}" -gt 0 ] || continue
    case "${words[0]}" in
    "$key="*) values=("${words[0]#*=}" "${words[@]:1}") ;;
    "$key")
      case "${words[1]-}" in
      "=") values=("${words[@]:2}") ;;
      "="*) values=("${words[1]#=}" "${words[@]:2}") ;;
      *) continue ;;
      esac
      ;;
    *) continue ;;
    esac
    for w in "${values[@]}"; do
      [ "$w" = "$value" ] && return 0
    done
  done <<<"$text"
  return 1
}

# kdump_unit_bool <unit text> <key> <true|false>
# True when the text carries `<key>=<value>` with the boolean the key must
# have. systemd reads yes/true/1/on and no/false/0/off alike, and NixOS renders
# unitConfig booleans as true/false (VM-seen 2026-12-02: a `yes`-only leg
# failed against the real unit).
kdump_unit_bool() {
  local text="$1" key="$2" want="$3" line v
  local -a words
  while IFS= read -r line; do
    read -r -a words <<<"$line" || true
    [ "${#words[@]}" -gt 0 ] || continue
    case "${words[0]}" in
    "$key="*) v="${words[0]#*=}" ;;
    "$key")
      case "${words[1]-}" in
      "=") v="${words[2]-}" ;;
      "="*) v="${words[1]#=}" ;;
      *) continue ;;
      esac
      ;;
    *) continue ;;
    esac
    case "$v" in
    yes | true | 1 | on) v=true ;;
    no | false | 0 | off) v=false ;;
    *) return 1 ;;
    esac
    [ "$v" = "$want" ]
    return $?
  done <<<"$text"
  return 1
}

# kdump_capture_verdict <kernel-params text> <systemd-sysctl unit + drop-in text>
#                       <kdump-capture-boot-sysctl.service text> <kdump-save.service text>
#                       <kdump-capture-deadman.service text>
# Prints `disabled` when the kernel-params carry no crashkernel= (nothing to
# capture with, the contract does not apply), else the space-separated broken
# legs, else `ok`. An EMPTY unit text = the unit file is missing; an EMPTY
# kernel-params text = unreadable (its two legs are then not judged).
#
# Since 2026-12-02 (freeze #68) the contract also covers WHERE the save runs:
# a capture boot is a boot of the booting generation against the current
# disks, its mount chain can fail and isolate everything into emergency mode.
# kdump-save must be wanted by and ordered before local-fs.target, and both
# it and the deadman must survive that isolation (DefaultDependencies=no,
# IgnoreOnIsolate=yes); the deadman returns a capture boot that could not save.
kdump_capture_verdict() {
  local params="$1" sysctl_text="$2" capture_text="$3" save_text="$4" deadman_text="${5:-}" verdict=""
  if [ -n "$params" ]; then
    case " $params " in
    *" crashkernel="*) ;;
    *)
      echo disabled
      return 0
      ;;
    esac
    case " $params " in
    *" crash_kexec_post_notifiers "*) ;;
    *) verdict="no-post-notifiers" ;;
    esac
  fi
  kdump_unit_has_condition "$sysctl_text" 'ConditionPathExists=!/proc/vmcore' || verdict="$verdict no-sysctl-condition"
  kdump_unit_has_condition "$capture_text" 'ConditionPathExists=/proc/vmcore' || verdict="$verdict no-capture-sysctl-unit"
  if ! kdump_unit_has_condition "$save_text" 'ConditionPathExists=/proc/vmcore'; then
    verdict="$verdict no-save-unit"
  else
    kdump_unit_line_has "$save_text" WantedBy local-fs.target &&
      kdump_unit_line_has "$save_text" Before local-fs.target || verdict="$verdict save-not-early"
    kdump_unit_bool "$save_text" DefaultDependencies false &&
      kdump_unit_bool "$save_text" IgnoreOnIsolate true || verdict="$verdict save-stops-on-isolate"
  fi
  if [ -z "$deadman_text" ]; then
    verdict="$verdict no-deadman-unit"
  else
    kdump_unit_has_condition "$deadman_text" 'ConditionPathExists=/proc/vmcore' || verdict="$verdict deadman-condition"
    kdump_unit_bool "$deadman_text" DefaultDependencies false &&
      kdump_unit_bool "$deadman_text" IgnoreOnIsolate true || verdict="$verdict deadman-stops-on-isolate"
  fi
  verdict="${verdict# }"
  echo "${verdict:-ok}"
}

# kdump_evidence_verdict <newest /var/crash entry epoch|0> <capture-since epoch>
#                        <newest pstore archive epoch|0> <pstore-since epoch>
# Prints the evidence words: `capture` (a dump landed after the boot before
# this one started: kdump-save writes it in the CAPTURE boot, which ends with
# the reboot that starts the current one), `pstore` (systemd-pstore archived
# the crashed kernel's log into this boot), both, or `none`. An unparseable
# bound never invents evidence.
kdump_evidence_verdict() {
  local found=""
  [ "$1" -gt "$2" ] 2>/dev/null && found="capture"
  [ "$3" -gt "$4" ] 2>/dev/null && found="${found:+$found }pstore"
  echo "${found:-none}"
}

# kdump_read_unit <systemd unit dir> <unit>
# The unit file plus every file of its <unit>.d/ drop-in dir as one text (a
# NixOS drop-in is where unitConfig lands). Prints nothing when the unit file
# itself is missing; an unreadable piece is skipped, never fatal.
kdump_read_unit() {
  local dir="$1" unit="$2" f part text=""
  [ -f "$dir/$unit" ] || return 0
  for f in "$dir/$unit" "$dir/$unit.d"/*; do
    [ -f "$f" ] || continue
    if part="$(cat "$f" 2>/dev/null)"; then
      text="$text$part"$'\n'
    fi
  done
  printf '%s' "$text"
}

# kdump_boot_epoch - start of the running boot (epoch seconds): now minus
# /proc/uptime. KDUMP_BOOT_EPOCH overrides it (fixture harness).
kdump_boot_epoch() {
  if [ -n "${KDUMP_BOOT_EPOCH:-}" ]; then
    echo "$KDUMP_BOOT_EPOCH"
    return 0
  fi
  echo $(($(date +%s) - $(cut -d. -f1 /proc/uptime 2>/dev/null || echo 0)))
}

# kdump_prev_boot_epoch - start of the boot BEFORE this one (the boot that
# panicked when a capture happened), from `journalctl --list-boots`; prints
# nothing when the journal cannot say (caller falls back to this boot's
# start). KDUMP_PREV_BOOT_EPOCH overrides it (fixture harness).
kdump_prev_boot_epoch() {
  local list
  local -a boots cols
  if [ -n "${KDUMP_PREV_BOOT_EPOCH:-}" ]; then
    echo "$KDUMP_PREV_BOOT_EPOCH"
    return 0
  fi
  list="$(journalctl --list-boots --no-pager 2>/dev/null </dev/null || true)"
  mapfile -t boots <<<"$list"
  [ "${#boots[@]}" -ge 2 ] || return 0
  read -r -a cols <<<"${boots[${#boots[@]} - 2]}" || true
  [ "${#cols[@]}" -ge 6 ] || return 0
  date -d "${cols[2]} ${cols[3]} ${cols[4]} ${cols[5]}" +%s 2>/dev/null || true
}

# kdump_newest_entry <dir> <crash|pstore> - "<epoch> <path>" of the newest
# entry below <dir> (/var/crash: its timestamp dirs and flat vmcore files;
# pstore: the archive dirs, one or two levels deep), nothing when there is
# none. find's output is drained through sort before a line is selected: a
# `find | head` pipeline SIGPIPEs find under pipefail (the §12 lesson).
kdump_newest_entry() {
  local dir="$1"
  local -a sel
  [ -d "$dir" ] || return 0
  if [ "$2" = "pstore" ]; then
    sel=(-mindepth 1 -maxdepth 2 -type d)
  elif [ "$2" = "deadman" ]; then
    sel=(-mindepth 1 -maxdepth 1 -name 'deadman-*.txt')
  else
    sel=(-mindepth 1 -maxdepth 1 \( -type d -o -name 'vmcore*' \))
  fi
  { find "$dir" "${sel[@]}" -printf '%T@ %p\n' 2>/dev/null || true; } | sort -rn | sed -n '1{s/^\([0-9]*\)\.[0-9]* /\1 /;p;}'
  return 0
}

kdump_capture_contract_section() {
  local unit_dir="$KDUMP_CURRENT_SYSTEM/etc/systemd/system"
  local params loaded_raw loaded=0 cmdline="" sysctl_text="" capture_text="" save_text="" deadman_text="" verdict="" reservation=""
  local boot_epoch crash_since crash_newest="" pstore_newest="" evidence="" deploy_ok=no staged=no
  local crash_epoch=0 pstore_epoch=0 crash_path="" pstore_path="" panic_lines="" panic_text=""
  local kdump_unit booted_dir same_units=yes
  local deadman_newest="" deadman_epoch=0 deadman_path=""
  local -a opts legs

  loaded_raw="$(cat "$KDUMP_CRASH_LOADED_FILE" 2>/dev/null || true)"
  loaded_raw="${loaded_raw//[[:space:]]/}"
  [ "$loaded_raw" != "1" ] || loaded=1
  params="$(cat "$KDUMP_CURRENT_SYSTEM/kernel-params" 2>/dev/null || true)"
  case " $params " in
  *" crashkernel="*) ;;
  *)
    if [ -r "$KDUMP_CURRENT_SYSTEM/kernel-params" ]; then
      report_skip "kdump capture contract - kdump disabled in the deployed generation (no crashkernel= in kernel-params), contract not applicable (crash image loaded=$loaded)"
      echo "kdump-capture: loaded=$loaded staged=no deploy_ok=n/a"
      return 0
    fi
    report_warn "kdump capture contract - $KDUMP_CURRENT_SYSTEM/kernel-params unreadable: cannot tell kdump enabled from disabled, the units are audited anyway"
    ;;
  esac

  # (1) the image: loaded once per boot by the booting generation.
  if [ "$loaded" = 1 ]; then
    report_pass "kdump crash image - loaded (/sys/kernel/kexec_crash_loaded=1)"
  else
    report_fail "kdump crash image - the crash image is NOT loaded (kexec_crash_loaded=${loaded_raw:-unreadable}): a panic will not be captured (the image is loaded once per boot by the booting generation: a deploy that enables kdump needs a reboot)"
  fi

  # (2) the DEPLOYED generation: what the next boot's crash image will boot into.
  sysctl_text="$(kdump_read_unit "$unit_dir" systemd-sysctl.service)"
  capture_text="$(kdump_read_unit "$unit_dir" kdump-capture-boot-sysctl.service)"
  save_text="$(kdump_read_unit "$unit_dir" kdump-save.service)"
  deadman_text="$(kdump_read_unit "$unit_dir" kdump-capture-deadman.service)"
  verdict="$(kdump_capture_verdict "$params" "$sysctl_text" "$capture_text" "$save_text" "$deadman_text")"
  read -r -a opts <<<"$params" || true
  for opt in "${opts[@]}"; do
    case "$opt" in
    crashkernel=*) reservation="${opt#crashkernel=}" ;;
    esac
  done
  read -r -a legs <<<"$verdict" || true
  for leg in "${legs[@]}"; do
    case "$leg" in
    no-post-notifiers)
      report_fail "kdump kernel cmdline - the deployed generation's kernel-params lack crash_kexec_post_notifiers: with a crash image loaded the kernel kexecs BEFORE its kmsg dump, so the panic text never reaches pstore (modules/nixos/services/kdump-capture-path.nix leg 2)"
      ;;
    no-sysctl-condition)
      if [ -z "$sysctl_text" ]; then
        report_fail "kdump sysctl condition - systemd-sysctl.service missing in $KDUMP_CURRENT_SYSTEM: the capture kernel would apply vm.min_free_kbytes=2097152 (a 2 GiB watermark) inside the ${reservation:-crash} kernel reservation and OOM-deadlock (leg 1)"
      else
        report_fail "kdump sysctl condition - systemd-sysctl.service (+ drop-ins) in $KDUMP_CURRENT_SYSTEM lacks ConditionPathExists=!/proc/vmcore: the capture kernel would apply vm.min_free_kbytes=2097152 (a 2 GiB watermark) inside the ${reservation:-512M} reservation and OOM-deadlock (leg 1; the 2026-11-25 zero-evidence cuts)"
      fi
      ;;
    no-capture-sysctl-unit)
      if [ -z "$capture_text" ]; then
        report_fail "kdump capture sysctl unit - kdump-capture-boot-sysctl.service missing in $KDUMP_CURRENT_SYSTEM: the capture kernel keeps kernel.panic=0 and a capture boot that panics itself never reboots on its own (leg 1)"
      else
        report_fail "kdump capture sysctl unit - kdump-capture-boot-sysctl.service in $KDUMP_CURRENT_SYSTEM lacks ConditionPathExists=/proc/vmcore: it is no longer selected for the capture boot and would also run in the normal one (leg 1)"
      fi
      ;;
    no-save-unit)
      if [ -z "$save_text" ]; then
        report_fail "kdump save unit - kdump-save.service missing in $KDUMP_CURRENT_SYSTEM: nothing writes /var/crash/<ts>/vmcore-dmesg.txt, a captured panic leaves no evidence"
      else
        report_fail "kdump save unit - kdump-save.service in $KDUMP_CURRENT_SYSTEM lacks ConditionPathExists=/proc/vmcore: nothing selects it for the capture boot, so the vmcore-dmesg evidence is never written"
      fi
      ;;
    save-not-early)
      report_fail "kdump save unit - kdump-save.service in $KDUMP_CURRENT_SYSTEM is no longer wanted by and ordered before local-fs.target: a capture boot whose mount chain fails never reaches the save (freeze #68, 2026-12-02: emergency mode until the power button)"
      ;;
    save-stops-on-isolate)
      report_fail "kdump save unit - kdump-save.service in $KDUMP_CURRENT_SYSTEM lacks DefaultDependencies=no or IgnoreOnIsolate=yes: an emergency isolation of the capture boot stops the save before it writes the dump"
      ;;
    no-deadman-unit)
      report_fail "kdump deadman - kdump-capture-deadman.service missing in $KDUMP_CURRENT_SYSTEM: nothing returns a capture boot that cannot save its dump, PID1 keeps petting the hardware watchdog from a rescue or emergency shell (freeze #68 sat 612 s in emergency mode)"
      ;;
    deadman-condition)
      report_fail "kdump deadman - kdump-capture-deadman.service in $KDUMP_CURRENT_SYSTEM lacks ConditionPathExists=/proc/vmcore: it would also run in a NORMAL boot and reboot it"
      ;;
    deadman-stops-on-isolate)
      report_fail "kdump deadman - kdump-capture-deadman.service in $KDUMP_CURRENT_SYSTEM lacks DefaultDependencies=no or IgnoreOnIsolate=yes: an emergency isolation of the capture boot stops the one unit that must return the box"
      ;;
    esac
  done
  if [ "$verdict" = "ok" ]; then
    deploy_ok=yes
    report_pass "kdump capture contract - deployed generation carries every leg (crash_kexec_post_notifiers, systemd-sysctl conditioned on !/proc/vmcore, capture-sysctl + save units conditioned on /proc/vmcore, save before local-fs.target, deadman present; both survive an emergency isolation)"
  fi

  # (3) live or staged: the RUNNING kernel decides whether the fix is already
  # in effect. "Staged" is claimed only when the deployed generation really
  # carries the fix (deploy_ok), otherwise the FAILs above own the verdict.
  if [ ! -r "$KDUMP_CMDLINE_FILE" ]; then
    report_warn "kdump capture path - $KDUMP_CMDLINE_FILE unreadable: cannot tell a live capture path from a staged one"
  else
    cmdline="$(cat "$KDUMP_CMDLINE_FILE" 2>/dev/null || true)"
    case " $cmdline " in
    *" crash_kexec_post_notifiers "*)
      report_pass "kdump capture path (kernel cmdline) - live in this boot (crash_kexec_post_notifiers on /proc/cmdline)"
      ;;
    *)
      if [ "$deploy_ok" = yes ]; then
        staged=yes
        report_warn "kdump capture path - /proc/cmdline lacks crash_kexec_post_notifiers: capture-path fix is staged, it becomes live at the next boot (the crash image is loaded once per boot by the booting generation) - until then a panic captures nothing"
      else
        report_warn "kdump capture path - /proc/cmdline lacks crash_kexec_post_notifiers and the deployed generation does not carry the fix either (FAILs above): the capture path is broken now AND after the next reboot"
      fi
      ;;
    esac
  fi

  # (3b) The capture-side units are the other half of "live", and the cmdline
  # above says nothing about them: the LOADED crash image boots the BOOTING
  # generation's kdump-save and deadman until the next reboot. Live only when
  # the booted generation carries the same unit texts as the deployed one.
  booted_dir="$KDUMP_BOOTED_SYSTEM/etc/systemd/system"
  if [ "$deploy_ok" != yes ]; then
    report_warn "kdump capture-side units - not judged: the deployed generation lacks the contract (FAILs above), so the booted generation cannot match it"
  elif [ ! -d "$booted_dir" ]; then
    report_warn "kdump capture-side units - $booted_dir unreadable: cannot tell whether the loaded crash image already boots the deployed kdump-save and deadman"
  else
    for kdump_unit in kdump-save.service kdump-capture-deadman.service; do
      [ "$(kdump_read_unit "$booted_dir" "$kdump_unit")" = "$(kdump_read_unit "$unit_dir" "$kdump_unit")" ] || same_units=no
    done
    if [ "$same_units" = yes ]; then
      report_pass "kdump capture-side units - live in this boot's crash image (booted and deployed generation carry the same kdump-save and kdump-capture-deadman)"
    else
      staged=yes
      report_warn "kdump capture-side units - STAGED: the loaded crash image still boots the booting generation's kdump-save and deadman, the deployed ones differ; live at the next boot (a deploy does not reload the crash image)"
    fi
  fi

  # (4) evidence, informational. A dump is written in the CAPTURE boot, which
  # ends with the reboot that starts the current one, so its bound is the
  # start of the boot BEFORE this one (this boot's start would never see a
  # capture). pstore is archived into THIS boot, so there its start is right.
  boot_epoch="$(kdump_boot_epoch)"
  crash_since="$(kdump_prev_boot_epoch)"
  [ -n "$crash_since" ] || crash_since="$boot_epoch"
  crash_newest="$(kdump_newest_entry "$KDUMP_CRASH_DIR" crash)"
  pstore_newest="$(kdump_newest_entry "$KDUMP_PSTORE_DIR" pstore)"
  [ -z "$crash_newest" ] || { read -r crash_epoch crash_path <<<"$crash_newest" || true; }
  [ -z "$pstore_newest" ] || { read -r pstore_epoch pstore_path <<<"$pstore_newest" || true; }
  evidence="$(kdump_evidence_verdict "$crash_epoch" "$crash_since" "$pstore_epoch" "$boot_epoch")"
  case "$evidence" in
  *capture*)
    if [ -r "$crash_path/vmcore-dmesg.txt" ]; then
      panic_lines="$(grep -m 3 -E 'Kernel panic|Oops|BUG:|general protection|soft lockup|hung_task|blocked for more than|Out of memory|Killed process' "$crash_path/vmcore-dmesg.txt" 2>/dev/null | cut -c1-200 || true)"
      panic_text="${panic_lines//$'\n'/ | }"
    fi
    report_warn "kdump capture evidence - NEW dump since the boot before this one: $crash_path; first panic lines: ${panic_text:-none readable in vmcore-dmesg.txt (vmcore-dmesg failed? pstore is the fallback)}; triage: scripts/crash-triage.sh"
    ;;
  esac
  case "$evidence" in
  *pstore*)
    report_warn "kdump pstore evidence - /var/lib/systemd-pstore gained an archive since this boot started (newest: $pstore_path); newest 3: $({ find "$KDUMP_PSTORE_DIR" -mindepth 1 -maxdepth 1 -printf '%T@ %f\n' 2>/dev/null || true; } | sort -rn | sed -n '1,3{s/^[0-9.]* //;p;}' | tr '\n' ' ')"
    ;;
  esac
  if [ "$evidence" = "none" ]; then
    report_pass "kdump evidence - no capture since the boot before this one (newest /var/crash entry: ${crash_path:-none}; no pstore archive since this boot)"
  fi
  # A deadman census is evidence too: the capture boot could not save its
  # dump and the deadman had to return the box.
  deadman_newest="$(kdump_newest_entry "$KDUMP_CRASH_DIR" deadman)"
  [ -z "$deadman_newest" ] || { read -r deadman_epoch deadman_path <<<"$deadman_newest" || true; }
  if [ "$deadman_epoch" -gt "$crash_since" ] 2>/dev/null; then
    report_warn "kdump deadman census - NEW since the boot before this one: $deadman_path (the capture boot could not save its dump; the deadman returned the box); triage: scripts/crash-triage.sh"
  fi
  echo "kdump-capture: loaded=$loaded staged=$staged deploy_ok=$deploy_ok"
}

# Section-only runner: `--section-26-only` runs ONE numbered section and
# exits with its own verdict. It sits above the first live probe on purpose:
# no storm gate, no battery-cooldown marker, no probe dir, and above all NO
# fail-baseline write (a one-section fail set must never replace the full
# battery's baseline). Any other --section-N-only is a loud error, never a
# silent full run.
case "${1:-}" in
--section-26-only)
  echo "=== §26 kdump capture contract (section-only run) ==="
  kdump_capture_contract_section
  echo ""
  echo -e "${GREEN}PASS: $PASS${NC}  ${RED}FAIL: $FAIL${NC}  ${YELLOW}SKIP: $SKIP${NC}  WARN: $WARN${NC}"
  if [ "$FAIL" -gt 0 ]; then exit 1; fi
  exit 0
  ;;
--section-29-only)
  # Sourced here as well as in the sources block below: that block sits
  # under the first live probe, on purpose above nothing.
  # shellcheck source=scripts/lib/display-telemetry-probe.sh disable=SC1091
  source "$(dirname "${BASH_SOURCE[0]}")/lib/display-telemetry-probe.sh"
  echo "=== §29 Display telemetry (section-only run) ==="
  display_telemetry_section
  echo ""
  echo -e "${GREEN}PASS: $PASS${NC}  ${RED}FAIL: $FAIL${NC}  ${YELLOW}SKIP: $SKIP${NC}  WARN: $WARN${NC}"
  if [ "$FAIL" -gt 0 ]; then exit 1; fi
  exit 0
  ;;
--section-30-only)
  # The manifest loader and the probe library are sourced here as well as
  # in the sources block below: that block sits under the first live probe,
  # and this section takes the two port variables from the loader and its
  # probes from the library.
  # shellcheck source=scripts/lib/integration-manifest-loader.sh disable=SC1091
  source "$(dirname "${BASH_SOURCE[0]}")/lib/integration-manifest-loader.sh"
  # shellcheck source=scripts/lib/hydra-probe.sh disable=SC1091
  source "$(dirname "${BASH_SOURCE[0]}")/lib/hydra-probe.sh"
  echo "=== §30 Hydra CI (section-only run) ==="
  hydra_section "$PORT_HYDRA" "$PORT_HYDRA_QUEUE_RUNNER"
  echo ""
  echo -e "${GREEN}PASS: $PASS${NC}  ${RED}FAIL: $FAIL${NC}  ${YELLOW}SKIP: $SKIP${NC}  WARN: $WARN${NC}"
  if [ "$FAIL" -gt 0 ]; then exit 1; fi
  exit 0
  ;;
--section-31-only)
  # The probe library is sourced here as well as in the sources block
  # below: that block sits under the first live probe.
  # shellcheck source=scripts/lib/wanted-timers-probe.sh disable=SC1091
  source "$(dirname "${BASH_SOURCE[0]}")/lib/wanted-timers-probe.sh"
  echo "=== §31 timers the generation wants (section-only run) ==="
  wanted_timers_section
  echo ""
  echo -e "${GREEN}PASS: $PASS${NC}  ${RED}FAIL: $FAIL${NC}  ${YELLOW}SKIP: $SKIP${NC}  WARN: $WARN${NC}"
  if [ "$FAIL" -gt 0 ]; then exit 1; fi
  exit 0
  ;;
--section-32-only)
  # The probe library is sourced here as well as in the sources block
  # below: that block sits under the first live probe.
  # shellcheck source=scripts/lib/home-assistant-dashboards-probe.sh disable=SC1091
  source "$(dirname "${BASH_SOURCE[0]}")/lib/home-assistant-dashboards-probe.sh"
  echo "=== §32 Home Assistant dashboards (section-only run) ==="
  home_assistant_dashboards_section
  echo ""
  echo -e "${GREEN}PASS: $PASS${NC}  ${RED}FAIL: $FAIL${NC}  ${YELLOW}SKIP: $SKIP${NC}  WARN: $WARN${NC}"
  if [ "$FAIL" -gt 0 ]; then exit 1; fi
  exit 0
  ;;
--section-33-only)
  # The probe library is sourced here as well as in the sources block
  # below: that block sits under the first live probe.
  # shellcheck source=scripts/lib/bank-sync-mesh-seam.sh disable=SC1091
  source "$(dirname "${BASH_SOURCE[0]}")/lib/bank-sync-mesh-seam.sh"
  echo "=== §33 bank-sync mesh seam (section-only run) ==="
  bank_sync_mesh_seam_section
  echo ""
  echo -e "${GREEN}PASS: $PASS${NC}  ${RED}FAIL: $FAIL${NC}  ${YELLOW}SKIP: $SKIP${NC}  WARN: $WARN${NC}"
  if [ "$FAIL" -gt 0 ]; then exit 1; fi
  exit 0
  ;;
--section-*-only)
  echo "no section-only runner for '$1' (supported: --section-26-only, --section-29-only, --section-30-only, --section-31-only, --section-32-only, --section-33-only)" >&2
  exit 2
  ;;
esac

# ── §22 pool-detached root-cause collapse (attic exit-4 class, sweep 2026-11-24) ──
# When /mnt/pool is unmounted, every pool-bound probe below fails for the
# SAME root cause; the battery used to print that as N unrelated FAILs.
# Report the root cause ONCE and let pool-bound probes degrade to SKIP so
# the report reads as one outage, not a cascade. The pool mounts nofail:
# this fires only while the pool is genuinely absent (the Gatus pool alert
# + pool-recovery own the outage itself).
POOL_DOWN_REASON=""
if ! findmnt -n /mnt/pool >/dev/null 2>&1; then
  POOL_DOWN_REASON="/mnt/pool unmounted (DAS detached?)"
  report_fail "ROOT CAUSE: ${POOL_DOWN_REASON} - pool-bound checks below collapse to SKIP (services down BY DESIGN; Gatus + pool-recovery own the outage)"
fi
pool_bound_skip() {
  if [ -n "$POOL_DOWN_REASON" ]; then
    report_skip "$1 - collapsed: ${POOL_DOWN_REASON}"
  fi
}

# ── §21 ordering-cycle deletion gate (2026-10-26 gitea-runner class) ──
# Any "deleted to break ordering cycle" journal line since the switch means
# systemd silently DROPPED a start job from the transaction — that unit is
# down and the next boot repeats it (runner dead ~11h 2026-10-25;
# geometrikks + crowdsec-bouncer-register at the gen-954 switch — a 24-PASS
# smoke shipped with the runner dead). Eval-time prevention:
# modules/nixos/services/ordering-cycle-audit.nix; this is the runtime tripwire.
_cycle_count="$(journalctl --since '-30min' --no-pager 2>/dev/null | grep -c 'deleted to break ordering cycle' || true)"
if [ "${_cycle_count:-0}" -gt 0 ]; then
  _cycle_first="$(journalctl --since '-30min' --no-pager 2>/dev/null | grep -m2 'Found ordering cycle' | cut -c1-160 | tr '\n' ';' || true)"
  report_fail "Ordering-cycle deletions - ${_cycle_count} start job(s) deleted in the switch window (-30min): ${_cycle_first} — the named unit(s) are DOWN; fix the ordering (wantedBy late-applications.target, never after=multi-user.target chains)"
else
  report_pass "Ordering-cycle deletions - none in the switch window (systemd start graph clean)"
fi

# The incident canary: the runner's start job was the cycle-breaker's
# favorite deletion target for ~8 days, and since 2026-11-03 it also has a
# mount-stop class (RequiresMountsFor=/mnt/buildcache/ci-runner-cache turns a
# buildcache recovery remount into a runner stop). Either way an inactive
# runner means CI is dark. Both unit names: the 2026-11-06 forgejo-runner
# module migration renamed the family — the old gitea-runner unit file only
# lingers on pre-migration boots (absent → skipped).
for _runner_unit in 'forgejo-runner-evo\x2dx2.service' 'gitea-runner-evo\x2dx2.service'; do
  if [ -e "/etc/systemd/system/$_runner_unit" ]; then
    if systemctl is-active --quiet "$_runner_unit"; then
      report_pass "Actions runner ($_runner_unit) - active (CI incident canary)"
    else
      report_fail "Actions runner ($_runner_unit) - INACTIVE: start job dropped (ordering cycle) or the unit was stopped by a mount/recovery stop (journalctl -u \"$_runner_unit\" --since -30min; eval gates: modules/nixos/services/ordering-cycle-audit.nix + services.buildcache.recoveryRestartUnits; the 5-min runner-ensure timer converges it)"
    fi
  fi
done

# Shared pressure-reporting logic (fixture-tested by
# scripts/test-post-deploy-pressure.sh + the post-deploy-pressure-selftest
# flake check - the WARN/PASS semantics must never call a storm healthy).
# shellcheck source=scripts/lib/pressure-report.sh disable=SC1091
source "$(dirname "${BASH_SOURCE[0]}")/lib/pressure-report.sh"
# Shared offsite-borg §16 smoke logic (fixture-tested by
# scripts/test-offsite-borg-smoke.sh and the offsite-borg-smoke-selftest
# flake check — the go-live smoke FAILs the post-deploy verdict on these.
# shellcheck source=scripts/lib/offsite-borg-smoke.sh disable=SC1091
source "$(dirname "${BASH_SOURCE[0]}")/lib/offsite-borg-smoke.sh"
# Shared runtime memory-throttle sweep §17 (fixture-tested by
# scripts/test-post-deploy-memory-throttle.sh + the
# post-deploy-memory-throttle-selftest flake check — a throttled unit must
# never go silent; first live run 2026-10-09 WARNed 10 units).
# shellcheck source=scripts/lib/memory-throttle-sweep.sh disable=SC1091
source "$(dirname "${BASH_SOURCE[0]}")/lib/memory-throttle-sweep.sh"
# shellcheck source=scripts/lib/service-sanity-sweep.sh disable=SC1091
source "$(dirname "${BASH_SOURCE[0]}")/lib/service-sanity-sweep.sh"
# Shared PapDashboard authenticated ingest probe (fixture-tested by
# scripts/test-post-deploy-probe-fixtures.sh + the post-deploy-probe-selftest
# flake check — the status matrix must map each non-2xx to its named
# diagnosis, not a bare "probe failed").
# shellcheck source=scripts/lib/pap-ingest-probe.sh disable=SC1091
source "$(dirname "${BASH_SOURCE[0]}")/lib/pap-ingest-probe.sh"
# Shared media-atlas auth gate probe (fixture-tested by the same fixture
# script): anonymous / must be the login page, anonymous /api/assets 401.
# The same lib carries the Pocket ID door probe (the sign-in button must
# redirect to Pocket ID with the registered client, and Pocket ID must
# accept the request).
# shellcheck source=scripts/lib/media-atlas-auth-gate-probe.sh disable=SC1091
source "$(dirname "${BASH_SOURCE[0]}")/lib/media-atlas-auth-gate-probe.sh"
# The polkit agent verdict of the desktop leg (is the declared agent unit
# active for the graphical session): one implementation with deploy.sh's heal
# and the collector. Fixture legs: scripts/test-polkit-agent.sh and Leg G of
# scripts/test-post-deploy-probe-fixtures.sh.
# shellcheck source=scripts/lib/polkit-agent.sh disable=SC1091
source "$(dirname "${BASH_SOURCE[0]}")/lib/polkit-agent.sh"
# Shared storage-history §19 smoke logic (fixture-tested by
# scripts/test-storage-history-smoke.sh and the
# storage-history-smoke-selftest flake check — the freshness verdicts feed
# the deploy smoke summary).
# shellcheck source=scripts/lib/storage-history-smoke.sh disable=SC1091
source "$(dirname "${BASH_SOURCE[0]}")/lib/storage-history-smoke.sh"
# shellcheck source=scripts/lib/browser-history-registration-smoke.sh disable=SC1091
source "$(dirname "${BASH_SOURCE[0]}")/lib/browser-history-registration-smoke.sh"
# Shared CRM OIDC readiness §20 smoke logic (fixture-tested by
# scripts/test-crm-oidc-smoke.sh + the crm-oidc-smoke-selftest flake check
# — the negative branches shipped unexercised: a live FAIL rehearsal
# would need Pocket ID actually down).
# shellcheck source=scripts/lib/crm-oidc-smoke.sh disable=SC1091
source "$(dirname "${BASH_SOURCE[0]}")/lib/crm-oidc-smoke.sh"
# Read by the sourced libs (sandbox shellcheck cannot follow them).
# shellcheck disable=SC2034
OB_PASS=report_pass OB_FAIL=report_fail OB_WARN=report_warn OB_SKIP=report_skip
# shellcheck disable=SC2034
STH_PASS=report_pass STH_FAIL=report_fail STH_WARN=report_warn
# shellcheck disable=SC2034
CRM_PASS=report_pass CRM_FAIL=report_fail CRM_WARN=report_warn CRM_SKIP=report_skip
# Shared dnsblockd CA-parity §22 smoke logic (fixture-tested by
# scripts/test-ca-parity-smoke.sh + the dnsblockd-ca-parity-selftest flake check
# — the FAIL branches need a mismatched CA pair, which a live rehearsal
# cannot produce without breaking real browser trust).
# shellcheck source=scripts/lib/ca-parity-smoke.sh disable=SC1091
source "$(dirname "${BASH_SOURCE[0]}")/lib/ca-parity-smoke.sh"
# shellcheck disable=SC2034
CA_PASS=report_pass CA_FAIL=report_fail CA_WARN=report_warn CA_SKIP=report_skip

# Storm-mode gate (2026-10-09 §f6 triage class): a parallel build saturating
# the disk false-FAILs the load-sensitive checks on every busy deploy, and
# the fail-baseline then absorbs the artifact as "known". Detected ONCE here
# (io PSI some avg60 > 20% = sustained thrash, not a blip); the named
# storm-sensitive legs below downgrade FAIL to STORM-SUSPECT - never a
# silent pass, never into the fail baseline.
systemnix_storm_mode=false
if storm_read="$(systemnix_io_storm_active)"; then
  systemnix_storm_mode=true
  STORM_IO_AVG60="$storm_read"
  echo "STORM MODE: io PSI some avg60=${storm_read}% > 20% - load-sensitive checks downgrade to STORM-SUSPECT (results unverified under load)"
  echo ""
fi

# Battery cooldown banner (2026-10-23): the battery itself is load (flm cold
# loads, chromium renders, model probes) - back-to-back runs on a storming box
# re-verify nothing and add PSI (the 2026-10-23 double-battery mistake).
# Record every run START in the state dir and surface the previous battery's
# age when it began <60 min ago. Advisory only: a deliberate re-run after a
# fix stays possible - the banner just makes the overlap visible at decision
# time instead of in the post-mortem.
battery_state_dir="${XDG_STATE_HOME:-$HOME/.local/state}/systemnix"
battery_marker="$battery_state_dir/post-deploy-last-run.epoch"
if [ -f "$battery_marker" ]; then
  _prev_battery_start="$(cat "$battery_marker" 2>/dev/null || echo 0)"
  if [ "${_prev_battery_start:-0}" -gt 0 ] 2>/dev/null; then
    _battery_age_min=$((($(date +%s) - _prev_battery_start) / 60))
    if [ "$_battery_age_min" -lt 60 ]; then
      echo -e "${YELLOW}NOTE${NC} another battery started ${_battery_age_min} min ago - load-sensitive results overlap that window (each run is itself load: flm cold loads, chromium renders); a fresh run adds storm, not signal"
      echo ""
    fi
  fi
fi
mkdir -p "$battery_state_dir"
date +%s >"$battery_marker"

# Storm-replacement verdict for a load-sensitive leg whose FAIL branch is
# being suppressed: counts and prints ONLY. Never touches FAIL or the fail
# set - the caller's if/elif structure simply never recorded a FAIL (the
# timeout body proved the app answered; the storm owns the slowness).
report_storm_suspect() {
  STORM_SUSPECT=$((STORM_SUSPECT + 1))
  echo -e "${YELLOW}STORM-SUSPECT${NC} $1"
}

echo "=== Post-Deploy Smoke Test ==="
echo "Domain: $DOMAIN"
echo ""

# Parallel probe batches (2026-10-17 evening, M14): adjacent independent
# status probes ran sequentially, so an outage window stacked their full
# --max-time budgets (30s in the entry trio, 50s in the cv trio). Same
# PROBE_DIR pattern as pre-deploy-check.sh: fire the curls concurrently,
# wait once, and the sequential verdict code reads the recorded codes.
# Verdict order and names unchanged (fail-baseline stability). Bodies for
# these probes still go to their original /tmp/.smoke-* paths so the
# verdict code below reads them exactly as before.
PROBE_DIR="$(mktemp -d /tmp/systemnix-postdeploy-probes.XXXXXX)"
trap 'rm -f "$SMOKE_FAIL_NAMES"; rm -rf "$PROBE_DIR"' EXIT

# Shared integration-manifest loader (fixture-tested by
# scripts/test-integration-manifest-loader.sh + the
# integration-manifest-loader-selftest flake check — the degrade/drift
# contract is pinned as fixtures, not just proven once live).
# shellcheck source=scripts/lib/integration-manifest-loader.sh disable=SC1091
source "$(dirname "${BASH_SOURCE[0]}")/lib/integration-manifest-loader.sh"

# SigNoz dashboard drift (the provisioner's own test, read for real after the
# switch; fixture-tested by scripts/test-post-deploy-signoz-dashboards.sh).
# shellcheck source=scripts/lib/signoz-dashboards-drift.sh disable=SC1091
source "$(dirname "${BASH_SOURCE[0]}")/lib/signoz-dashboards-drift.sh"

# llama-chat router catalogue (fixture-tested by
# scripts/test-llama-chat-catalogue.sh + the llama-chat-catalogue-selftest
# flake check).
# shellcheck source=scripts/lib/llama-chat-catalogue.sh disable=SC1091
source "$(dirname "${BASH_SOURCE[0]}")/lib/llama-chat-catalogue.sh"
# The failing and warning checks of the Health Hub's /readyz answer
# (fixture-tested by scripts/test-healthhub-ready-detail.sh and the
# healthhub-ready-detail-selftest flake check): the hub's line used to
# print a bare 503.
# shellcheck source=scripts/lib/healthhub-ready-detail.sh disable=SC1091
source "$(dirname "${BASH_SOURCE[0]}")/lib/healthhub-ready-detail.sh"
# The verdict for a forward-auth vHost that answers an anonymous request
# with a 4xx (scripts/test-auth-gateway-verdict.sh,
# auth-gateway-verdict-selftest): its own login or its missing root route
# is healthy, and is compared with the backend's own port.
# shellcheck source=scripts/lib/auth-gateway-verdict.sh disable=SC1091
source "$(dirname "${BASH_SOURCE[0]}")/lib/auth-gateway-verdict.sh"

# bank-sync sync-state verdict (fixture-tested by
# scripts/test-bank-sync-sync-state.sh + the bank-sync-sync-state-selftest
# flake check).
# shellcheck source=scripts/lib/bank-sync-sync-state.sh disable=SC1091
source "$(dirname "${BASH_SOURCE[0]}")/lib/bank-sync-sync-state.sh"

# Display telemetry sampler and Home Assistant's render of its file (§29;
# fixture-tested by scripts/test-post-deploy-display-telemetry.sh + the
# post-deploy-display-telemetry-selftest flake check).
# shellcheck source=scripts/lib/display-telemetry-probe.sh disable=SC1091
source "$(dirname "${BASH_SOURCE[0]}")/lib/display-telemetry-probe.sh"

# Hydra CI: server, queue runner, evaluator, gauges and dump (§30;
# fixture-tested by scripts/test-post-deploy-hydra.sh + the
# post-deploy-hydra-selftest flake check).
# shellcheck source=scripts/lib/hydra-probe.sh disable=SC1091
source "$(dirname "${BASH_SOURCE[0]}")/lib/hydra-probe.sh"

# Timers the generation wants: every one of them running (§31; a timer
# stopped by hand outlives its reason; fixture-tested by
# scripts/test-post-deploy-wanted-timers.sh + the
# post-deploy-wanted-timers-selftest flake check).
# shellcheck source=scripts/lib/wanted-timers-probe.sh disable=SC1091
source "$(dirname "${BASH_SOURCE[0]}")/lib/wanted-timers-probe.sh"

# Home Assistant's dashboards in YAML mode and the Airspace card (§32; the
# Airspace dashboard opened empty for a week behind a file no step linked;
# fixture-tested by scripts/test-post-deploy-home-assistant-dashboards.sh +
# the post-deploy-home-assistant-dashboards-selftest flake check).
# shellcheck source=scripts/lib/home-assistant-dashboards-probe.sh disable=SC1091
source "$(dirname "${BASH_SOURCE[0]}")/lib/home-assistant-dashboards-probe.sh"

# bank-sync NATS JetStream publish seam (§33; refused publishes stay
# invisible to /metrics and sync_errors_total; fixture-tested by
# scripts/test-post-deploy-bank-sync-mesh.sh + the
# post-deploy-bank-sync-mesh-selftest flake check).
# shellcheck source=scripts/lib/bank-sync-mesh-seam.sh disable=SC1091
source "$(dirname "${BASH_SOURCE[0]}")/lib/bank-sync-mesh-seam.sh"

# --- Infrastructure ---
check_local "Caddy metrics" "2019" "/metrics" "200" "" 2>/dev/null || true
check "Caddy HTTP redirect" "http://dash.$DOMAIN" "301" "" 2>/dev/null || true
# Storm-sensitive legs use an explicit probe + 3-way verdict (pass / storm
# suspect / fail) instead of check(), so the storm branch records NOTHING
# (check() would count the FAIL before any conversion could happen).
# Entry trio in ONE parallel batch: catch-all + Pocket ID healthz + the page
# fallback (all three independent — the page result is simply unused when
# healthz passes; probing it is harmless and removes the sequential
# dependency). Recorded names stay identical to the old check_local pair so
# the fail baseline does not churn. The SQLITE_BUSY journal scan below stays
# a FAIL under storm mode - lock contention text in the journal is evidence,
# not a timeout artifact.
curl -s -o /dev/null -w "%{http_code}" --max-time 10 "https://catchall-probe.$DOMAIN/" >"$PROBE_DIR/catchall.code" 2>/dev/null &
if [ -n "$PORT_POCKET_ID" ]; then
  curl -s -o /dev/null -w "%{http_code}" --max-time 10 "http://localhost:${PORT_POCKET_ID}/healthz" >"$PROBE_DIR/pocketid-healthz.code" 2>/dev/null &
  curl -s -o /dev/null -w "%{http_code}" --max-time 10 "http://localhost:${PORT_POCKET_ID}/" >"$PROBE_DIR/pocketid-page.code" 2>/dev/null &
fi
wait
_catchall_status="$(cat "$PROBE_DIR/catchall.code" 2>/dev/null || true)"
_pocketid_status="$(cat "$PROBE_DIR/pocketid-healthz.code" 2>/dev/null || true)"
_pocketid_page="$(cat "$PROBE_DIR/pocketid-page.code" 2>/dev/null || true)"
if [ "$_catchall_status" = "404" ]; then
  report_pass "Caddy catch-all 404 (probe answered 404)"
elif $systemnix_storm_mode; then
  report_storm_suspect "Caddy catch-all 404 - probe answered '${_catchall_status:-nothing}' under I/O storm (io some avg60=${STORM_IO_AVG60}%) - TLS/TCP handshakes starve with the disk; re-verify when calm"
else
  report_fail "Caddy catch-all 404 - probe answered '${_catchall_status:-nothing}' (expected 404; unreachable = Caddy/TLS chain down)"
fi

if [ -z "$PORT_POCKET_ID" ]; then
  report_skip "Pocket ID - manifest port unavailable (see manifest WARN above)"
elif [ "$_pocketid_status" = "204" ] || [ "$_pocketid_page" = "200" ]; then
  report_pass "Pocket ID (localhost:${PORT_POCKET_ID}, status ${_pocketid_status:-${_pocketid_page}})"
elif $systemnix_storm_mode; then
  report_storm_suspect "Pocket ID - health probes failed under I/O storm (io some avg60=${STORM_IO_AVG60}%; healthz '${_pocketid_status:-none}' / page '${_pocketid_page:-skipped}') - re-verify when calm"
else
  report_fail "Pocket ID (localhost:${PORT_POCKET_ID}) - health probes failed (healthz: '${_pocketid_status:-none}', page: '${_pocketid_page:-skipped}')"
fi

# Pocket ID: scan recent journal for SQLITE_BUSY or francis panics.
# Write to file then grep - avoids pipefail SIGPIPE trap on large journal output.
journalctl -u pocket-id.service --since "-30min" --no-pager 2>/dev/null >/tmp/.smoke-pocket-id || true
if grep -qEi "SQLITE_BUSY|panic" /tmp/.smoke-pocket-id 2>/dev/null; then
  report_fail "Pocket ID - SQLITE_BUSY or panic in recent journal (run: journalctl -u pocket-id --since -30min)"
else
  report_pass "Pocket ID - no SQLITE_BUSY or panics in recent journal"
fi

check_local "oauth2-proxy" "4180" "/ping" "200" 2>/dev/null || true

# Homepage-dashboard was merged into PapDashboard (2026-09-18): the old
# :8082 service no longer exists - the loopback check here false-FAILED on
# every deploy until removed. PapDashboard has its own loopback checks
# below and the external vHost check targets dash.$DOMAIN.

check_local "Gatus" "9410" "/" "200" "" 2>/dev/null || true

# T-007 (2026-10-24): the Discord alert gate must be up and answering —
# a dead relay silently drops every gatus Discord alert (gatus does not
# retry provider sends). "forwarded" in the body proves the JSON snapshot
# rendered, not just a bare 200.
check_local "Gatus Alert Relay" "9411" "/healthz" "200" "forwarded" 2>/dev/null || true

check_local "DNS Blocker" "9090" "/health" "200" "" 2>/dev/null || true
# A /health that does not answer 200 has had one cause since 2026-12-16:
# the tracking database of the daemon is read-only (its files were turned
# 0444 by an interactive command) and it logs that every 100 s. The
# daemon's own words go under the FAIL, so the line names the cause
# instead of a bare status (2026-12-20). The journal read is guarded: no
# matching line is an ordinary outcome, never an exit.
if [ "$(curl -s -o /dev/null -w '%{http_code}' --max-time 5 "http://localhost:9090/health" 2>/dev/null)" != "200" ]; then
  dnsblockd_cause="$(journalctl -u dnsblockd.service --since '-15 min' --no-pager -o cat 2>/dev/null | grep -E 'not writable|permission denied|read-only file system' | tail -n 1 || true)"
  if [ -n "${dnsblockd_cause:-}" ]; then
    echo "     ↳ the daemon's own journal (last 15 min): ${dnsblockd_cause:0:240}"
  fi
fi

# quotaboard (ALWAYS-ON user unit since 2026-11-25: it backs the
# quotaboard.home.lan vHost and the DMS bar widget, so a refusal here is a
# real regression, never an expected-down SSH-only state; the standing
# 2026-11-23 NEW-failure signal was the OLD session-scoped binding).
# The API body check is functional, not just alive: "generatedAt" proves
# the JSON envelope rendered (2026-11-04).
check_local "Quotaboard API" "8791" "/api/quotas" "200" '"generatedAt"' 2>/dev/null || true
check_local "Quotaboard health" "8791" "/health" "200" "" 2>/dev/null || true

# home-assistant: the frontend and its backend on the loopback port (the
# hass.home.lan vHost fronts it). / is a 302 to the onboarding or the
# dashboard page, which this script's probes do not follow, so the frontend
# is read through its manifest. /auth/providers answers 400 until the owner
# account exists (`onboarding_required`) and 200 after, so both pass and
# anything else is the failure. /api/ is never probed: an anonymous call
# there is logged as a failed login (docs/services/home-assistant.md).
check_local "Home Assistant" "8117" "/manifest.json" "200" 'Home Assistant' 2>/dev/null || true
ha_port=8117
ha_providers=$(curl -s -o /dev/null -w "%{http_code}" --max-time 10 "http://localhost:$ha_port/auth/providers" 2>/dev/null || true)
ha_onboarding=finished
if [ "$ha_providers" = 400 ]; then ha_onboarding=pending; fi
case "$ha_providers" in
400 | 200)
  echo -e "${GREEN}PASS${NC} Home Assistant backend ($ha_providers, onboarding $ha_onboarding)"
  PASS=$((PASS + 1))
  ;;
*)
  echo -e "${RED}FAIL${NC} Home Assistant backend - expected HTTP 400 or 200, got $ha_providers (http://localhost:$ha_port/auth/providers)"
  FAIL=$((FAIL + 1))
  record_fail "Home Assistant backend - status $ha_providers"
  ;;
esac
# The sign-in door. With Pocket ID sign-in deployed, Home Assistant's login
# page hands the browser to the sign-in: a 302 to the component's welcome
# route, which this probe does not follow. 200 is Home Assistant's own
# password page, the shape of an instance that is up but does not run the
# auth_oidc component (docs/services/home-assistant.md). A generation whose
# configuration.yaml has no auth_oidc keeps the password page and skips this.
if grep -q '^auth_oidc:' /etc/home-assistant/configuration.yaml 2>/dev/null; then
  ha_subdomain=$(jq -r '.services["home-assistant"].subdomain // empty' "$MANIFEST_PATH" 2>/dev/null)
  ha_origin="https://hass.$DOMAIN"
  [ -n "$ha_subdomain" ] && ha_origin="https://$ha_subdomain.$DOMAIN"
  # Sent the way Caddy sends it: the public name, and https. The listener
  # answers before the component has taken over the login page (4 to 7 s
  # after it), so the probe is read again inside a 30 s window instead of
  # judging the first answer, which is the password page for those seconds.
  ha_signin=""
  for ha_try in 1 2 3 4 5 6 7; do
    ha_signin=$(curl -s -o /dev/null -w '%{http_code} %{redirect_url}' --max-time 10 \
      -H "Host: ${ha_origin#https://}" -H 'X-Forwarded-Proto: https' \
      "http://localhost:$ha_port/auth/authorize?response_type=code&client_id=$(jq -rn --arg v "$ha_origin/" '$v|@uri')&redirect_uri=$(jq -rn --arg v "$ha_origin/" '$v|@uri')" 2>/dev/null || true)
    case "$ha_signin" in
    "302 "*"${ha_origin}/auth/oidc/welcome"?redirect_uri=*) break ;;
    esac
    if [ "$ha_try" -lt 7 ]; then sleep 5; fi
  done
  case "$ha_signin" in
  "302 "*"${ha_origin}/auth/oidc/welcome"?redirect_uri=*)
    echo -e "${GREEN}PASS${NC} Home Assistant sign-in (the login page hands the browser to Pocket ID)"
    PASS=$((PASS + 1))
    ;;
  *)
    echo -e "${RED}FAIL${NC} Home Assistant sign-in - expected 302 to $ha_origin/auth/oidc/welcome, got '$ha_signin'"
    FAIL=$((FAIL + 1))
    record_fail "Home Assistant sign-in - $ha_signin"
    ;;
  esac
fi

# home-assistant: every automation of the rendered configuration.yaml is
# an entity of the running instance. A file in the state directory that
# nothing includes reads as configured and runs nothing: the 2026-12-15
# "Toggle Monitor Power" sat in /var/lib/hass/automations.yaml with no
# automation key above it, and the tag scan did nothing for a day. The
# entity set is read from the recorder, which an anonymous API call cannot
# reach. The capture keeps its own exit status: a query that matches
# nothing is not an empty set here.
ha_cfg_automation=""
if grep -q '^automation:' /etc/home-assistant/configuration.yaml 2>/dev/null; then
  ha_cfg_automation="list"
fi
if [ -n "$ha_cfg_automation" ]; then
  ha_loaded_automations=$(sudo -n sqlite3 -readonly /var/lib/hass/home-assistant_v2.db \
    "select count(*) from states_meta where entity_id like 'automation.%'" 2>/dev/null || true)
  case "$ha_loaded_automations" in
  '' | *[!0-9]* | 0)
    echo -e "${RED}FAIL${NC} Home Assistant automations - configuration.yaml lists some and the running instance has none (read '$ha_loaded_automations')"
    FAIL=$((FAIL + 1))
    record_fail "Home Assistant automations - none loaded"
    ;;
  *)
    echo -e "${GREEN}PASS${NC} Home Assistant automations loaded ($ha_loaded_automations entity)"
    PASS=$((PASS + 1))
    ;;
  esac
fi

# DNS: verify local resolution via dnsblockd
if getent hosts "dash.$DOMAIN" >/dev/null 2>&1; then
  report_pass "DNS - dash.$DOMAIN resolves"
else
  report_fail "DNS - dash.$DOMAIN does not resolve (dnsblockd local zone misconfigured)"
fi

# DNS: dnsblockd memory must stay under its DEPLOYED MemoryMax (the module
# sets 4G since the 2026-10 storm-tuning; a hardcoded 2G here failed the
# 2026-10-23 deploy on a transient restart page-cache spike at 3276MB while
# the steady state sat at ~1G — memory.current counts FILE cache too).
_dns_max=$(systemctl show -p MemoryMax --value dnsblockd 2>/dev/null || true)
case "$_dns_max" in '' | *[^0-9]*) _dns_max=2147483648 ;; esac
[ "$_dns_max" -lt 2147483648 ] && _dns_max=2147483648
_dns_rss=$(systemctl show -p MemoryCurrent --value dnsblockd 2>/dev/null || echo "0")
if [ "$_dns_rss" -gt 0 ] 2>/dev/null && [ "$_dns_rss" -lt "$_dns_max" ]; then
  report_pass "DNS - dnsblockd memory $((_dns_rss / 1048576))MB (<$((_dns_max / 1048576))MB deployed limit)"
elif [ "$_dns_rss" -gt 0 ] 2>/dev/null; then
  report_fail "DNS - dnsblockd memory $((_dns_rss / 1048576))MB (exceeds deployed limit $((_dns_max / 1048576))MB)"
else
  report_skip "DNS - cannot determine dnsblockd memory"
fi

# DNS: deployed config must carry the allowlist/csrf/device-registry keys.
# The config path is extracted from the RUNNING unit's ExecStart so these
# greps test what is actually deployed (negative-proven 2026-09-30: every
# pattern misses the pre-f625cfe config p6s93ln6, hits 0ry4913f).
_dns_execstart=$(systemctl show -p ExecStart --value dnsblockd 2>/dev/null || true)
_dns_config=$(printf '%s\n' "$_dns_execstart" | grep -oE '/nix/store/[a-z0-9]+-dnsblockd-config\.yaml' | head -1 || true)
if [ -n "$_dns_config" ] && [ -r "$_dns_config" ]; then
  _dns_cfg_missing=""
  # allowlist persistence: without this key every restart drops manual
  # unblocks (the pre-2026-09-30 silent data-loss window)
  grep -q '"allowlist_path":"/var/lib/dnsblockd/allowlist"' "$_dns_config" ||
    _dns_cfg_missing="$_dns_cfg_missing allowlist_path"
  grep -q '"csrf_enabled":true' "$_dns_config" ||
    _dns_cfg_missing="$_dns_cfg_missing csrf_enabled"
  grep -q '"id":"evo-x2"' "$_dns_config" ||
    _dns_cfg_missing="$_dns_cfg_missing devices(evo-x2)"
  grep -q '"name":"Lars"' "$_dns_config" ||
    _dns_cfg_missing="$_dns_cfg_missing users(Lars)"
  grep -q '"dns_rate_limit_per_sec":50' "$_dns_config" ||
    _dns_cfg_missing="$_dns_cfg_missing rate_per_sec(50)"
  grep -q '"dns_rate_limit_burst":100' "$_dns_config" ||
    _dns_cfg_missing="$_dns_cfg_missing rate_burst(100)"
  grep -q '"log_sampling_threshold":500' "$_dns_config" ||
    _dns_cfg_missing="$_dns_cfg_missing log_sampling(500)"
  if [ -z "$_dns_cfg_missing" ]; then
    report_pass "DNS - deployed config carries allowlist/csrf/devices/users/rate keys"
  else
    report_fail "DNS - deployed config missing keys:$_dns_cfg_missing"
  fi

  # CSRF behavioral probe: a bare POST (no cookie, no token, no auth header)
  # must be rejected by the CSRF middleware with 403 BEFORE auth runs — the
  # middleware chain wraps csrf OUTSIDE requireAuth, so 401 would mean csrf
  # is off (config key ignored / wrong binary), 403 proves it is armed.
  # Do NOT probe the block page for csrf form fields instead: the page
  # template emits csrf_token fields even with csrf disabled.
  if [ -n "$PORT_DNSBLOCK_STATS" ]; then
    _dns_csrf_status=$(curl -s -o /tmp/.smoke-dns-csrf -w '%{http_code}' --max-time 10 \
      -X POST -H 'Content-Type: application/json' -d '{}' \
      "http://127.0.0.1:${PORT_DNSBLOCK_STATS}/api/allow" 2>/dev/null || true)
  else
    _dns_csrf_status=""
  fi
  if [ "$_dns_csrf_status" = "403" ]; then
    report_pass "DNS - csrf middleware armed (bare POST /api/allow -> 403)"
  elif [ "$_dns_csrf_status" = "401" ]; then
    report_fail "DNS - csrf middleware inactive (bare POST /api/allow -> 401; csrf_enabled not loaded)"
  else
    report_warn "DNS - csrf probe inconclusive (bare POST /api/allow -> ${_dns_csrf_status:-no answer})"
  fi
else
  report_skip "DNS - cannot locate dnsblockd config from running unit"
fi

# --- Application health endpoints ---
check_local "Forgejo" "3000" "/api/v1/version" "200" "" 2>/dev/null || true

check_local "Immich" "2283" "/api/server/ping" "200" "" 2>/dev/null || true

# DiscordSync: API server binds AFTER the thumb-hash backfill completes
# (~5-11 min after restart, depending on attachment count). Retry to distinguish
# "in startup backfill" (SKIP) from "crashed" (FAIL). Uses /healthz (fast) not
# /api/stats (can take 10+ seconds on a fully loaded instance).
if [ -n "$PORT_DISCORDSYNC" ]; then
  if wait_for_200 "http://localhost:${PORT_DISCORDSYNC}/healthz" 3 5; then
    echo -e "${GREEN}PASS${NC} DiscordSync (localhost:${PORT_DISCORDSYNC}) (200)"
    PASS=$((PASS + 1))
  elif pgrep -f discordsync >/dev/null 2>&1; then
    echo -e "${YELLOW}SKIP${NC} DiscordSync (localhost:${PORT_DISCORDSYNC}) - process alive but API not ready (startup backfill in progress)"
    SKIP=$((SKIP + 1))
  else
    echo -e "${RED}FAIL${NC} DiscordSync (localhost:${PORT_DISCORDSYNC}) - process not running and API unreachable"
    FAIL=$((FAIL + 1))
    record_fail "DiscordSync (localhost:${PORT_DISCORDSYNC})"
  fi
else
  report_skip "DiscordSync - manifest port unavailable (see manifest WARN above)"
fi

check_local "Crush Daily" "8081" "/api/health" "200" 2>/dev/null || true

check_local "Overview" "8083" "/" "200" "<html" 2>/dev/null || true

# --- Monitor365: the bug we fixed ---
# Monitor365 is intentionally disabled on evo-x2 (private-git-dep blocker - see
# configuration.nix). When its units are absent from systemd, SKIP instead of
# FAILing a deliberately-off service (red FAILs on known-off services breed alert fatigue).
m365_enabled=false
systemctl list-unit-files 'monitor365*' --no-legend 2>/dev/null | grep -q monitor365 && m365_enabled=true
# Manifest port gate (plan T3.4): the m365 probes are port-driven; missing
# port(s) degrade to the SAME skip-class as a disabled service — one WARN
# names the cause, and every m365_enabled branch below keeps its semantics.
if $m365_enabled && { [ -z "$PORT_M365_SERVER" ] || [ -z "$PORT_M365_METRICS" ]; }; then
  m365_enabled=false
  report_warn "Monitor365 - units enabled but manifest port(s) unavailable; probes degraded to SKIP (see manifest WARN above)"
fi

if $m365_enabled; then
  # Deploy-time warmup (2026-10-23): the deploy's switch restarts monitor365,
  # and /health answers non-200 for the first seconds while its DuckDB store
  # opens. A one-shot probe here turned an otherwise green deploy (154 PASS /
  # 6 FAIL / 12 WARN) into exit 3 via one "NEW vs baseline" failure while the
  # endpoint returned 200 continuously afterwards. Poll to readiness first,
  # then keep the one-shot functional verdict unchanged — same discipline as
  # the Pocket ID and bank-sync probes above.
  wait_for_200 "http://localhost:${PORT_M365_SERVER}/health" 3 2 || true
  check_local "Monitor365 API" "$PORT_M365_SERVER" "/health" "200" 2>/dev/null || true
  check_local "Monitor365 UI" "$PORT_M365_SERVER" "/ui/" "200" "<html" 2>/dev/null || true
else
  echo -e "${YELLOW}SKIP${NC} Monitor365 API/UI - service disabled (units absent from systemd)"
  SKIP=$((SKIP + 1))
fi

check_local "File Renamer" "8086" "/status" "200" "" 2>/dev/null || true

check_local "OpenSEO" "3002" "/" "200" "<html" 2>/dev/null || true

check_local "SearXNG" "8889" "/healthz" "200" 2>/dev/null || true

# SearXNG: functional search tests (HTML UI + JSON API, the latter enabled
# 2026-11-30 for agent consumption; a 403 here means formats reverted to html-only).
# Write to file then grep - avoids pipefail SIGPIPE trap on large bodies.
if [ -n "$PORT_SEARXNG" ] && curl -s --compressed --max-time 10 -o /tmp/.smoke-searx "http://localhost:${PORT_SEARXNG}/search?q=test" 2>/dev/null; then
  if grep -qi 'article\|<h4\|result-default' /tmp/.smoke-searx 2>/dev/null; then
    report_pass "SearXNG - functional search returns results"
  else
    report_fail "SearXNG - search returned no results (engine init may have failed at boot)"
  fi
  if curl -s --compressed --max-time 10 -o /tmp/.smoke-searx-json "http://localhost:${PORT_SEARXNG}/search?q=test&format=json" 2>/dev/null &&
    grep -q '"results"' /tmp/.smoke-searx-json 2>/dev/null; then
    report_pass "SearXNG - JSON API (format=json) returns results"
  else
    report_fail "SearXNG - JSON API failed (search.formats may have reverted to html-only)"
  fi
else
  report_skip "SearXNG - search endpoint not reachable"
fi

# FastFlowLM: FULL end-to-end through the public socket-activated port. This is
# the only check that can catch a dead :52625 (the 2026-08-18 incident: the
# proxy ExecStart'd a binary nixpkgs doesn't build → exit 127 → start-limit-hit
# → systemd deactivated the socket; endpoint refused connections for hours
# while all liveness checks stayed green). Gatus must NOT probe this port
# (every connection pins the 21.6 GB model for another keepAlive window), so
# this deploy-time smoke is the sole functional gate. First connection after
# idle-stop cold-loads the model (2-5 min) - max-time covers it.
flm_enabled=false
systemctl list-unit-files 'fastflowlm*' --no-legend 2>/dev/null | grep -q fastflowlm && flm_enabled=true

if $flm_enabled; then
  # Corpse gate (2026-09-04/07/11 class): a wedged flm leaves an unreapable
  # corpse holding :52626; every :52625 connection then re-requests a doomed
  # <1s start (EADDRINUSE -> start-limit-hit) and re-pays a 21.6 GB
  # cold-load attempt. Probe the machine-readable signal BEFORE connecting:
  # the system-health textfile publishes unit state computed as root
  # (post-deploy runs as a user, and journalctl for system units hangs in
  # that context - rc=124, zero output). Max staleness is the collector's
  # cadence (~2min); a corpse persists for hours, so that is fine.
  flm_prom=/var/lib/prometheus-node-exporter/textfile_collectors/system_health.prom
  # Guard-awareness (2026-10-23): the memory-emergency guard deliberately
  # stops fastflowlm(.socket) as its designated sacrifice on sustained
  # io/memory PSI (zone 4/5/6 trips). While the guard holds that state the
  # socket is EXPECTED dead and connecting would re-arm the exact 21.6 GB
  # cold-load churn the guard exists to prevent - so this is a WARN, never
  # a FAIL or a baseline entry. Attribution is conservative: the sacrifice
  # only explains the dead socket when the guard ALSO reports a trip within
  # the last 30 min or an exhausted restore budget; an unexplained dead
  # socket (guard quiet) falls through to the probe and fails honestly.
  # Same machine-readable source as the corpse gate above (journalctl for
  # system units hangs in this user context, rc=124, zero output).
  flm_guard_prom=/var/lib/prometheus-node-exporter/textfile_collectors/memory-emergency-guard.prom
  flm_guard_sacrifice=0
  flm_guard_capped=0
  if grep -q '^memory_emergency_guard_sacrifice_socket_active 0' "$flm_guard_prom" 2>/dev/null &&
    { grep -q '^memory_emergency_guard_restore_capped 1' "$flm_guard_prom" 2>/dev/null ||
      grep -q '^memory_emergency_guard_last_trip_recent 1' "$flm_guard_prom" 2>/dev/null; }; then
    flm_guard_sacrifice=1
    if grep -q '^memory_emergency_guard_restore_capped 1' "$flm_guard_prom" 2>/dev/null; then
      flm_guard_capped=1
    fi
  fi
  if grep -q 'system_service_start_limit_hit{service="fastflowlm"} 1' "$flm_prom" 2>/dev/null ||
    grep -q 'system_service_state_failed{service="fastflowlm"} 1' "$flm_prom" 2>/dev/null; then
    report_fail "FastFlowLM - unit failed/start-limit-hit per system_health.prom (corpse class: connecting would re-pay a 21.6 GB cold load into a doomed start) - reboot is the only clean recovery; :52625 probe skipped"
  elif [ "$flm_guard_sacrifice" = 1 ] && [ "$flm_guard_capped" = 1 ]; then
    report_warn "FastFlowLM - :52625 probe skipped: memory guard holds the sacrifice AND the daily restore budget is exhausted (restore_capped=1) - socket stays down until a manual restart or the midnight budget reset (owner handoff per the guard contract); guard by design, not a deploy regression"
  elif [ "$flm_guard_sacrifice" = 1 ]; then
    report_warn "FastFlowLM - :52625 probe skipped: memory guard sacrifice active (sustained io/memory PSI zone trip within the last 30 min) - socket self-restores once pressure clears past the guard margin; guard by design, not a deploy regression"
  elif curl -s --compressed --max-time 480 -o /tmp/.smoke-flm "http://127.0.0.1:52625/v1/models" 2>/dev/null; then
    # Assert the BOUND model id, not just a JSON envelope: a stale/wrong model
    # file (the v1.0.2 re-pull incident: old weights hash-mismatch the new
    # manifest) still answers with a "data" array. Expected id is derived from
    # the deployed unit's ExecStart so the check tracks config changes.
    flm_model=$(systemctl cat fastflowlm.service 2>/dev/null | sed -n 's/.*flm serve \([^ ]*\).*/\1/p' | head -1)
    if [ -n "$flm_model" ] && grep -q "\"$flm_model\"" /tmp/.smoke-flm 2>/dev/null; then
      report_pass "FastFlowLM - /v1/models serves bound model '$flm_model' through socket-activated :52625 (pinned ≤ keepAlive)"
    elif grep -q '"data"' /tmp/.smoke-flm 2>/dev/null; then
      report_fail "FastFlowLM - :52625 answered but /v1/models lacks bound model '${flm_model:-<derive-failed>}' - stale/wrong model serving (v1.0.2 re-pull class)"
    else
      report_fail 'FastFlowLM - :52625 answered but /v1/models body lacks "data" - proxy chain up, backend wrong'
    fi
  else
    report_fail "FastFlowLM - :52625 unreachable: socket dead or proxy/backend broken (journalctl -u 'fastflowlm*' -n 50)"
  fi
else
  report_skip "FastFlowLM - service disabled (units absent from systemd)"
fi

# CV server (cv module): the PDF export is the money path and the exact one
# that broke in production while every HTML/liveness check stayed green
# (2026-08-27: typst template vanished from the state dir → /export/pdf 404
# for hours). Gate deploys on liveness + a real PDF's magic bytes. Port is
# ports.cv (lib/ports.nix) - keep in sync.
cv_enabled=false
systemctl list-unit-files 'cv-server*' --no-legend 2>/dev/null | grep -q cv-server && cv_enabled=true

if $cv_enabled; then
  # Trio in ONE parallel batch (independent verdicts — liveness, a real PDF
  # compile, and the funnel-store check never gate each other). An outage
  # window stacked 10+30+10s sequentially; the batch's wall time is the
  # slowest single leg (the typst compile). Bodies land on the original
  # /tmp/.smoke-* paths the verdict code reads.
  rm -f /tmp/.smoke-cv-health /tmp/.smoke-cv-pdf /tmp/.smoke-cv-store
  curl -s --compressed -o /tmp/.smoke-cv-health -w "%{http_code}" --max-time 10 "http://127.0.0.1:8098/health/live" >"$PROBE_DIR/cv-healthlive.code" 2>/dev/null &
  # max-time 30: typst compile + first-render font cache on a fresh restart.
  curl -s --compressed -o /tmp/.smoke-cv-pdf --max-time 30 "http://127.0.0.1:8098/export/pdf" 2>/dev/null &
  curl -s --compressed --max-time 10 "http://127.0.0.1:8098/health" -o /tmp/.smoke-cv-store 2>/dev/null &
  wait
  cv_health="$(cat "$PROBE_DIR/cv-healthlive.code" 2>/dev/null || true)"
  if [ "$cv_health" = "200" ] && grep -q '"status":"pass"' /tmp/.smoke-cv-health 2>/dev/null; then
    cv_ver=$(sed -n 's/.*"version":"\([^"]*\)".*/\1/p' /tmp/.smoke-cv-health | head -1)
    report_pass "CV - /health/live pass (version ${cv_ver:-unknown})"
  else
    report_fail "CV - /health/live not passing (status '${cv_health:-none}') - cv-server down or unhealthy (journalctl -u cv-server -n 50)"
  fi
  if head -c 8 /tmp/.smoke-cv-pdf 2>/dev/null | grep -q '%PDF'; then
    report_pass "CV - /export/pdf compiles a real PDF (typst path, assets synced)"
  else
    report_fail "CV - /export/pdf broken: typst template missing from /var/lib/cv/assets or renderer failed (restart re-syncs assets; journalctl -u cv-server -n 50)"
  fi
  # Funnel DB health (upstream 2026-09-02; /health shape migrated to the
  # go-health rich format with the 2026-09-15 defense-portal bundle, ed8b92f):
  # checks are keyed by fully-qualified Go type (typetostring.GetType) and
  # the store check pings the SQLite event store the nightly cv-backup
  # protects. Requires a cv flake input >= the go-health migration: an
  # older deployed binary has the compact legacy key instead. NOTE: the
  # sibling "database" check is the optional Turso analytics DB (disabled
  # by design in prod): its "not configured" verdict is benign and
  # deliberately NOT asserted here.
  cv_store=$(grep -o 'eventstore.PipelineStore":{"status":"[a-z]*"' /tmp/.smoke-cv-store 2>/dev/null || true)
  case "$cv_store" in
  *'"status":"pass"'*)
    report_pass "CV - pipeline-store healthy (SQLite funnel store reachable)"
    ;;
  *)
    report_fail "CV - pipeline-store not healthy (${cv_store:-check absent from /health}) - deployed cv binary predates the go-health migration or the sqlite store is unreachable (journalctl -u cv-server -n 50)"
    ;;
  esac
  # Browser-level render check (cv repo, 2026-09-10): curl string pins pass
  # while a real render is broken (broken CSP, half-served stylesheet). One
  # headless-chromium pass asserting rendered DOM text on /cv + /admin.
  # SKIP-tolerant: needs the cv checkout + bun/chromium on the host; its
  # absence is a tooling gap (skip), a BROKEN render is a deploy failure.
  if [ -f /home/lars/projects/CV/scripts/render-smoke.ts ] && command -v bun >/dev/null 2>&1; then
    if bun /home/lars/projects/CV/scripts/render-smoke.ts http://127.0.0.1:8098 >/tmp/.smoke-cv-render.log 2>&1; then
      report_pass "CV - browser render smoke (cv + admin render real DOM text in chromium)"
    elif $systemnix_storm_mode; then
      report_storm_suspect "CV - browser render smoke failed under I/O storm (io some avg60=${STORM_IO_AVG60}%) - chromium rendering starves with the disk (see /tmp/.smoke-cv-render.log); re-verify when calm"
    else
      report_fail "CV - browser render smoke failed: pages load but do not RENDER (see /tmp/.smoke-cv-render.log) - string pins can pass while renders break"
    fi
    # Proxy-path leg (2026-09-28): the loopback leg above deliberately never
    # exercises the TLS proxy — which is why the dnsblockd leaf-only-chain
    # PDF failure sat invisible to deploys while browsers tolerated it. The
    # smoke auto-wires NODE_EXTRA_CA_CERTS from /run/secrets/dnsblockd_ca_cert
    # (re-exec) and skips its PDF leg with a reason when the CA is absent, so
    # a red here is a REAL proxy-path regression (render or export through
    # cv.home.lan), not a trust-environment artifact.
    if bun /home/lars/projects/CV/scripts/render-smoke.ts https://cv.home.lan >/tmp/.smoke-cv-render-proxy.log 2>&1; then
      report_pass "CV - proxy-path render smoke (cv.home.lan: renders + PDF export through the TLS proxy)"
    elif $systemnix_storm_mode; then
      report_storm_suspect "CV - proxy-path render smoke failed under I/O storm (io some avg60=${STORM_IO_AVG60}%) - re-verify when calm (see /tmp/.smoke-cv-render-proxy.log)"
    else
      report_fail "CV - proxy-path render smoke failed (see /tmp/.smoke-cv-render-proxy.log) - loopback is fine but the proxy path regressed"
    fi
  else
    report_skip "CV - browser render smoke (cv checkout or bun absent on host)"
  fi
  # Credentials-loop visibility (2026-11-09): the cv-credentials textfile
  # collector must be emitting — the SigNoz loop-unseeded rule reads exactly
  # this metric, so an absent .prom on a deployed collector is a blind
  # alert. First-window WARN: the deploy INTRODUCING the collector may run
  # post-deploy-check before its first timer window (trigger it or wait 6h).
  # An empty-but-readable store is GREEN (scrape_errors=0, zero series).
  if systemctl list-unit-files 'cv-credentials-metrics*' --no-legend 2>/dev/null | grep -q cv-credentials-metrics; then
    cv_prom=/var/lib/prometheus-node-exporter/textfile_collectors/cv-credentials.prom
    if [ -f "$cv_prom" ] && grep -q '^cv_credentials_scrape_errors' "$cv_prom"; then
      if grep -q '^cv_credentials_scrape_errors 1' "$cv_prom"; then
        report_fail "CV - credentials metrics scraping broken (cv_credentials_scrape_errors=1 in $cv_prom) - sealed store unreadable by the collector (journalctl -u cv-credentials-metrics -n 30)"
      else
        report_pass "CV - credentials metrics publishing (cv_stored_logins + cv_relogin_last_result textfile)"
      fi
    else
      report_warn "CV - credentials metrics absent ($cv_prom missing) - collector deployed but not yet emitted; run: systemctl start cv-credentials-metrics"
    fi
  fi
else
  report_skip "CV - service disabled (units absent from systemd)"
fi

# llama.cpp RAG stack (llama-rag module): the /health endpoint proves the
# model loaded and the server is serving (llama-server exits nonzero when the
# GGUF is missing). The RAG endpoints themselves are exercised functionally
# below.
llama_rag_enabled=false
llama_rag_reranker=false
systemctl list-unit-files 'llama-*' --no-legend 2>/dev/null | grep -q llama-embeddings && llama_rag_enabled=true
# Reranker leg is optional since 2026-10-02 (consumerless, plan A13) —
# probe it only when the unit actually exists on this host.
systemctl list-unit-files 'llama-*' --no-legend 2>/dev/null | grep -q llama-reranker && llama_rag_reranker=true

if $llama_rag_enabled; then
  # Warmup tolerance: a deploy restart makes llama-server reload its GGUF
  # (~70s observed for the reranker on ROCm) and it answers /health with
  # 503 until the model is ready. Wait up to 2 min per port before the
  # one-shot checks below declare failure (Gatus covers continuous
  # health; this only needs to catch config regressions post-warmup).
  RAG_PORTS="8848"
  $llama_rag_reranker && RAG_PORTS="8848 8849"
  for port in $RAG_PORTS; do
    wait_for_200 "http://127.0.0.1:$port/health" 12 10 || true
  done
  check_local "llama.cpp Embeddings" "8848" "/health" "200" "ok" 2>/dev/null || true
  if $llama_rag_reranker; then
    check_local "llama.cpp Reranker" "8849" "/health" "200" "ok" 2>/dev/null || true
  fi
else
  report_skip "llama.cpp RAG - service disabled (units absent from systemd)"
fi

# llama-chat router catalogue (2026-12-06): the assertion lives in a
# sourced lib (scripts/lib/llama-chat-catalogue.sh) so its verdict legs are
# fixture-pinned by checks.llama-chat-catalogue-selftest instead of proven
# once on a live deploy. Reads the preset the RUNNING unit names, so it
# cannot drift from the config.
check_llama_chat_catalogue

# / redirects to the Pocket ID login (302) since OAuth2 is configured -
# probe /health instead, the same endpoint the agent's ExecStartPre gates on.
# 2026-09-28 verdict contract: /health DELIBERATELY degrades to 503 when
# agents are expected but silent > AgentFreshness (upstream api/handlers.go:
# the endpoint "doubles as the alert surface for zero agents sending data").
# Live 2026-09-27 21:27: agent silent under memory pressure -> honest 503 ->
# this leg FAILed the deploy (exit 3) while the app served fine. That
# degradation is a WARN here (the agent timer + agent-activity collector
# legs below own agent silence); only refused/DB-degraded is a FAIL.
_bh_code=""
if [ -n "$PORT_BROWSERHISTORY" ]; then
  _bh_code=$(curl -s --compressed -o /tmp/.smoke-bh-health -w "%{http_code}" --max-time 10 "http://localhost:${PORT_BROWSERHISTORY}/health" 2>/dev/null || true)
fi
if [ -z "$PORT_BROWSERHISTORY" ]; then
  report_skip "Browser History - manifest port unavailable (see manifest WARN above)"
elif [ "$_bh_code" = "200" ]; then
  report_pass "Browser History - /health 200 (server up, agents fresh)"
elif [ "$_bh_code" = "503" ] && grep -q '"db":"ok"' /tmp/.smoke-bh-health 2>/dev/null; then
  report_warn "Browser History - /health 503 = agent-freshness decay (by design; DB ok, app serving). Agent silence is covered by the agent legs below"
else
  report_fail "Browser History - /health unreachable or DB-degraded (status=${_bh_code:-none}, body: $(head -c 200 /tmp/.smoke-bh-health 2>/dev/null))"
fi

# Browser History: agent timer must be active for collection
if systemctl is-active browser-history-agent.timer >/dev/null 2>&1; then
  report_pass "Browser History - agent timer active"
else
  report_fail "Browser History - agent timer NOT active (history collection offline)"
fi

# Browser History: the agent-token provision oneshot must have converged.
# The agent's EnvironmentFile IS the provisioned agent.env - a dead
# provisioner means the agent starts with no DB token (or fails outright).
if unit_enabled browser-history-agent.service; then
  if systemctl is-active --quiet browser-history-agent-token-provision.service; then
    report_pass "Browser History - agent token provisioned (oneshot active)"
  else
    report_fail "Browser History - agent-token-provision NOT active (no DB token for the agent; check its journal)"
  fi
fi

# Browser History: agent-activity collector textfile must be fresh and clean
# (the "Browser History Agent Data" Gatus check pats browser_history_agents_active
# here). scrape_errors=1 or an absent active metric = collector broken - the
# zero-agents alert would be flying blind. deploy.sh runs the unit post-switch,
# so the textfile is fresh at this point (a stale file would mean the unit
# failed after that run).
_bham_prom=/var/lib/prometheus-node-exporter/textfile_collectors/browser-history-agent.prom
if systemctl cat browser-history-agent-metrics.service >/dev/null 2>&1; then
  if [ -f "$_bham_prom" ]; then
    if grep -q '^browser_history_agent_scrape_errors 0$' "$_bham_prom" &&
      grep -q '^browser_history_agents_active [0-9]' "$_bham_prom"; then
      report_pass "Browser History - agent-activity collector healthy ($(grep -E '^browser_history_agents_(active|last_ingest_age_seconds) ' "$_bham_prom" | tr '\n' ' '))"
    else
      report_fail "Browser History - agent-activity flags degraded in $_bham_prom: $(grep -E '^browser_history_agent_(scrape_errors|tokens_total|agents_active) ' "$_bham_prom" | tr '\n' ' ') - check journalctl -u browser-history-agent-metrics"
    fi
  else
    report_fail "Browser History - agent-activity textfile missing (browser-history-agent-metrics unit failing; the zero-agents alert is blind)"
  fi
else
  report_skip "Browser History - agent-activity collector not deployed (agentActivity disabled or old generation)"
fi

# Browser History: registration gate CSRF double-submit smoke (2026-10-15).
# The leg lives in scripts/lib/browser-history-registration-smoke.sh
# (fixture-tested by scripts/test-browser-history-registration-smoke.sh +
# the browser-history-registration-smoke-selftest flake check — the
# 400-open-gate regression branch is proven there against a stub server;
# extracted so the fixture exercises the SAME code this gate runs).
if unit_enabled browser-history.service && [ -n "$PORT_BROWSERHISTORY" ]; then
  BRS_URL="http://localhost:${PORT_BROWSERHISTORY}" \
    BRS_PASS=report_pass BRS_FAIL=report_fail BRS_WARN=report_warn \
    browser_history_registration_smoke || true
else
  report_skip "Browser History - registration-gate smoke skipped (service not deployed or manifest port unavailable)"
fi

# Paperless: the login page BODY proves the full Django + PostgreSQL + redis
# stack answers, not just the port. In the 2026-08-18 PG bootstrap incident a
# stale src-version file made the scheduler skip `migrate`, it crash-looped on
# "relation auth_user does not exist", and every paperless unit failed - a
# liveness probe alone cannot distinguish that from a slow boot. Tika and
# Gotenberg prove the Office/E-Mail consume sidecars are up. Ports from
# lib/ports.nix (paperless 2892, tika 9998, gotenberg 3199).
paperless_enabled=false
# paperless-web is enabled INDIRECTLY (paperless-scheduler `wants =` it — an
# in-unit dependency, not a filesystem wants symlink), so the unit-file gate
# stays OR'd in: the module is fully mkIf'd on services.paperless.enable,
# presence == enabled-intent here.
test -e /etc/systemd/system/paperless-web.service && paperless_enabled=true
unit_enabled paperless-web.service && paperless_enabled=true
if $paperless_enabled; then
  if [ -n "$POOL_DOWN_REASON" ]; then
    pool_bound_skip "Paperless stack (login/tika/gotenberg)"
  else
    # SSO-only mode (2026-09-02): the login page must carry the Pocket ID
    # provider form + the JS auto-submit (PAPERLESS_REDIRECT_LOGIN_TO_SSO is a
    # CLIENT-SIDE redirect - paperless's template auto-submits the first
    # provider form; there is no 302) and NO password input
    # (PAPERLESS_DISABLE_REGULAR_LOGIN). Both flags ride in the
    # paperless-oidc-setup env file, so a password form appearing = bridge
    # degraded = auto-break-glass serving. Every branch reports explicitly -
    # a silently-skipped check is a phantom green. --retry tolerates the
    # post-switch gunicorn restart window; keep curl semantics (python urllib
    # auto-follows redirects).
    if paperless_body=$(curl -s --compressed --max-time 10 --retry 5 --retry-delay 3 --retry-all-errors "http://127.0.0.1:2892/accounts/login/?next=/" 2>/dev/null); then
      paperless_sso_ok=true
      grep -q "oidc/pocket-id" <<<"$paperless_body" || paperless_sso_ok=false
      grep -q "getElementById" <<<"$paperless_body" || paperless_sso_ok=false
      grep -q 'type="password"' <<<"$paperless_body" && paperless_sso_ok=false
      if $paperless_sso_ok; then
        report_pass "Paperless - SSO-only login (Pocket ID auto-submit, no password form)"
      elif grep -q 'type="password"' <<<"$paperless_body"; then
        report_fail "Paperless - PASSWORD FORM is serving: the SSO env file did not reach the unit (bridge degraded or flags missing) - journalctl -u paperless-oidc-setup"
      else
        report_fail "Paperless - login page lacks the Pocket ID auto-submit flow (provider form or redirect script missing) - journalctl -u paperless-oidc-setup and paperless-scheduler"
      fi
    else
      report_fail "Paperless - :2892 unreachable (journalctl -u 'paperless-*' -n 30)"
    fi
    if systemctl is-active tika.service >/dev/null 2>&1; then
      report_pass "Paperless - Tika OCR sidecar active"
    else
      report_fail "Paperless - tika.service NOT active (attachment OCR dead)"
    fi
    # Active is not serving: from 2026-12-31 Tika 4.3.0 answered 404 on the
    # route paperless-ngx reads each Office and e-mail file with (POST
    # /tika/form/text), every such consume failed, and the line above passed.
    # The pairing (pkgs/tika-server-standard.nix) is proven by the flake check
    # paperless-tika-routes; this reads the server the generation runs.
    tika_route=$(curl -s -o /dev/null -w '%{http_code}' --max-time 20 -X POST -F "file=@/etc/hostname;type=text/plain" "http://127.0.0.1:9998/tika/form/text" || true)
    if [ "$tika_route" = 200 ]; then
      report_pass "Paperless - Tika reads a file through /tika/form/text (the route of Office and e-mail consume)"
    else
      report_fail "Paperless - Tika answers '$tika_route' on POST /tika/form/text: every Office and e-mail consume fails (the pairing of services.tika.package is broken; docs/services/paperless.md, 'The Tika pairing')"
    fi
    if curl -s --compressed --max-time 10 "http://127.0.0.1:3199/health" 2>/dev/null | grep -q .; then
      report_pass "Paperless - Gotenberg health endpoint answers"
    else
      report_fail "Paperless - :3199/health unreachable (Office conversion dead)"
    fi
    # Healthy is not usable: Gotenberg 9 (the lock wave of 2026-12-31) refuses
    # the `pdfa` form field paperless-ngx sends under its default output type
    # (HTTP 400, "Gotenberg 9 renamed it 'nativePdfA'"), so from then every
    # Office and e-mail consume failed at its archive rendition while both
    # lines above passed. Two reads: the task queue asks for plain PDF, and
    # paperless-ngx's own client converts a document through the running
    # Gotenberg with exactly the fields that output type implies. The coupling
    # of the two packages is an eval-time assertion in the module.
    pl_unit_env="$(systemctl show -p Environment --value paperless-task-queue.service 2>/dev/null || true)"
    if grep -qE 'PAPERLESS_OCR_OUTPUT_TYPE=pdf( |$)' <<<"$pl_unit_env"; then
      report_pass "Paperless - Office and e-mail renditions are plain PDF (Gotenberg 9 refuses the pdfa field)"
    else
      report_fail "Paperless - the task queue does not set PAPERLESS_OCR_OUTPUT_TYPE=pdf: Gotenberg answers 400 to every Office and e-mail rendition (docs/services/paperless.md, 'The Tika pairing')"
    fi
    # The package's own launcher (its bin/celery exports the PYTHONPATH of
    # every dependency, gotenberg-client among them) starts the replica in
    # place of celery.
    pl_celery="$(systemctl show -p ExecStart --value paperless-task-queue.service 2>/dev/null | grep -o 'path=[^ ;]*' | head -1 | cut -d= -f2)"
    pl_real="$(grep -o '^exec "[^"]*"' "$pl_celery" 2>/dev/null | head -1 | cut -d'"' -f2)"
    pl_python="$(sed -n '1s|^#!||p' "$(dirname "$pl_real")/.celery-wrapped" 2>/dev/null)"
    pl_gotenberg="$(tr ' ' '\n' <<<"$pl_unit_env" | sed -n 's/^PAPERLESS_TIKA_GOTENBERG_ENDPOINT=//p')"
    pl_output="$(tr ' ' '\n' <<<"$pl_unit_env" | sed -n 's/^PAPERLESS_OCR_OUTPUT_TYPE=//p')"
    pl_driver="$PROBE_DIR/pd-gotenberg-driver.py"
    pl_launch="$PROBE_DIR/pd-gotenberg-launch.sh"
    if [ -x "$pl_python" ] && [ -f "$pl_real" ] && [ -n "$pl_gotenberg" ] && [ -n "$pl_output" ]; then
      sed 's/^        //' <<'PD_DRIVER' >"$pl_driver"
        # The call of paperless-ngx's Tika parser (parsers/tika.py,
        # _convert_to_pdf): the LibreOffice route, updateIndexes off, and the
        # PDF/A format when the output type is a pdfa one. No document and no
        # database row: the proof is the rendition Gotenberg returns.
        import pathlib
        import sys
        import tempfile
        import zipfile

        from gotenberg_client import GotenbergClient
        from gotenberg_client.options import PdfAFormat

        host, output = sys.argv[1], sys.argv[2]
        work = pathlib.Path(tempfile.mkdtemp(prefix="pd-gotenberg-"))
        document = work / "probe.docx"
        with zipfile.ZipFile(document, "w") as archive:
            archive.writestr(
                "[Content_Types].xml",
                '<?xml version="1.0" encoding="UTF-8"?>'
                '<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">'
                '<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>'
                '<Default Extension="xml" ContentType="application/xml"/>'
                '<Override PartName="/word/document.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.document.main+xml"/>'
                "</Types>",
            )
            archive.writestr(
                "_rels/.rels",
                '<?xml version="1.0" encoding="UTF-8"?>'
                '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
                '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="word/document.xml"/>'
                "</Relationships>",
            )
            archive.writestr(
                "word/document.xml",
                '<?xml version="1.0" encoding="UTF-8"?>'
                '<w:document xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main">'
                "<w:body><w:p><w:r><w:t>Deploy probe</w:t></w:r></w:p></w:body></w:document>",
            )
        try:
            with GotenbergClient(host=host, timeout=180) as client, client.libre_office.to_pdf() as route:
                route.update_indexes(update_indexes=False)
                if output.startswith("pdfa"):
                    route.pdf_format(PdfAFormat.A2b)
                response = route.convert(document).run()
            body = response.content
            if response.status_code == 200 and body[:5] == b"%PDF-" and len(body) > 1000:
                print("OK %d bytes" % len(body))
                sys.exit(0)
            print("status %s, %d bytes, head %r" % (response.status_code, len(body), body[:20]))
            sys.exit(1)
        except Exception as err:
            # gotenberg-client wraps the transport's error; the answer is on
            # its response.
            response = getattr(err, "response", None)
            if response is not None:
                answer = getattr(response, "text", None)
                if answer is None:
                    answer = (getattr(response, "content", None) or b"")[:200]
                    if isinstance(answer, bytes):
                        answer = answer.decode("utf-8", "replace")
                print("HTTP %s: %s" % (response.status_code, answer))
            else:
                print("%s: %s" % (type(err).__name__, str(err)[:200]))
            sys.exit(1)
PD_DRIVER
      sed "s|^exec .*|exec \"$pl_python\" \"$pl_driver\" \"$pl_gotenberg\" \"$pl_output\" \"\$@\"|" "$pl_celery" >"$pl_launch"
      pl_verdict="$(timeout 240 bash "$pl_launch" 2>&1 | tail -n 3 | tr '\n' ' ' | cut -c1-240)"
      if [ "${pl_verdict%% *}" = OK ]; then
        report_pass "Paperless - its own client converts a document through Gotenberg as '$pl_output' (${pl_verdict#OK })"
      else
        report_fail "Paperless - Gotenberg refuses the conversion paperless-ngx asks for (output '$pl_output'): ${pl_verdict:-no answer in 240s} (docs/services/paperless.md, 'The Tika pairing')"
      fi
    else
      report_fail "Paperless - cannot run the Gotenberg replica (python '${pl_python:-none}', launcher '${pl_real:-none}', endpoint '${pl_gotenberg:-none}', output type '${pl_output:-none}')"
    fi
  fi
else
  report_skip "Paperless - service disabled (units absent from systemd)"
fi

# paperless-gpt (AI-max plan A10): the /api/filter-tag endpoint answers
# without auth (liveness), the loopback bind holds (the embedded UI has NO
# auth — a wildcard bind would be a security regression), and the minted
# token env file exists with the daemon user's ownership (the bank-sync
# runtime-mint pattern). Gate on unit-file PRESENCE like the other legs
# (Paperless/Miniflux/Hermes), never on is-active alone: a deployed-but-
# inactive unit must FAIL, not SKIP as "disabled" — 2026-10-04 the SKIP
# mislabeled a remount-killed daemon and the battery stayed near-green
# while the service was dark 20+ min.
if [ ! -e /etc/systemd/system/paperless-gpt.service ]; then
  report_skip "paperless-gpt - not deployed (unit absent from systemd)"
elif [ -n "$POOL_DOWN_REASON" ]; then
  pool_bound_skip "paperless-gpt"
elif ! systemctl is-active paperless-gpt.service >/dev/null 2>&1; then
  report_fail "paperless-gpt - unit deployed but NOT active (systemctl status paperless-gpt; remount-orphan class = check pool-recovery restartUnits)"
else
  if curl -s --compressed --max-time 10 "http://127.0.0.1:8106/api/filter-tag" 2>/dev/null | grep -q '"tag"'; then
    report_pass "paperless-gpt - /api/filter-tag answers (daemon + router alive)"
  else
    report_fail "paperless-gpt - :8106/api/filter-tag unreachable (journalctl -u paperless-gpt -n 30)"
  fi
  if ss -tln 2>/dev/null | grep -q '127.0.0.1:8106' && ! ss -tln 2>/dev/null | grep -qE '0\.0\.0\.0:8106|\[::\]:8106'; then
    report_pass "paperless-gpt - loopback-only bind on :8106"
  else
    report_fail "paperless-gpt - :8106 NOT loopback-only (the embedded UI has no auth — never expose)"
  fi
  if [ "$(stat -c '%U' /run/paperless-gpt/env 2>/dev/null)" = "paperless-gpt" ]; then
    report_pass "paperless-gpt - runtime-minted token file present (owned by daemon user)"
  else
    report_fail "paperless-gpt - /run/paperless-gpt/env missing or misowned (journalctl -u paperless-gpt-token -n 30)"
  fi
fi

# Bank-Sync: the dashboard BODY proves the templ stack + SQLite read models
# answer, /metrics proves the sync daemon wired its callback, and a nonzero
# profile count proves the first Wise sync actually wrote data (catches the
# empty-token/auth-failure class where the dashboard renders but nothing
# ever syncs). Port from lib/ports.nix (bank-sync 8097). Fresh deploys may
# see the profiles WARN while the initial 365d backfill sync is running.
banksync_enabled=false
unit_enabled bank-sync.service && banksync_enabled=true
if $banksync_enabled; then
  # Restart-race-proof fetch: activation may still be (re)starting
  # bank-sync when this runs - the 10s settle sleep in deploy.sh is not
  # always enough under post-build I/O contention, and a mid-restart
  # answer (connection refused / empty body / error page) must not
  # produce a FAIL. Retry up to 6x5s before declaring failure.
  banksync_body="$(wait_body_pattern "http://127.0.0.1:8097/" "Bank-Sync Dashboard" 6 5)" || true
  if grep -q "Bank-Sync Dashboard" <<<"$banksync_body"; then
    report_pass "Bank-Sync - dashboard answers (templ stack + read models)"
  elif [ -z "$banksync_body" ]; then
    report_fail "Bank-Sync - :8097 unreachable after 6 attempts (journalctl -u bank-sync -n 30)"
  else
    report_fail 'Bank-Sync - :8097 answered but the body lacks "Bank-Sync Dashboard"'
  fi
  if banksync_metrics=$(curl -s --compressed --max-time 10 "http://127.0.0.1:8097/metrics" 2>/dev/null); then
    if grep -q '^bank_sync_sync_total' <<<"$banksync_metrics"; then
      report_pass "Bank-Sync - /metrics answers"
    else
      report_fail "Bank-Sync - /metrics answered but lacks bank_sync_sync_total"
    fi
  else
    report_fail "Bank-Sync - /metrics unreachable"
  fi
  if grep -q '^bank_sync_profiles [1-9]' <<<"${banksync_metrics:-}"; then
    report_pass "Bank-Sync - Wise sync wrote data (profiles > 0)"
  else
    report_warn "Bank-Sync - bank_sync_profiles is 0: first sync may still be running, or the Wise token failed (journalctl -u bank-sync -n 50)"
  fi
  # Invisible-outage guard: the dashboard above can be green while every
  # sync cycle fails (2026-08: 129 consecutive sync errors, 0 transactions,
  # dashboard fine). Judged on the LIVE state (2026-12-16) by the sourced
  # bank_sync_sync_state (scripts/lib/bank-sync-sync-state.sh, fixture-pinned):
  # a deploy does not restart bank-sync, so the old "counter is process-fresh"
  # premise failed the next deploy after ONE storm-time failure (2026-12-16
  # 10:42: exit 3 on 4 errors, the service recovered by itself 30 min later).
  banksync_metrics="$(curl -s --compressed --max-time 10 "http://127.0.0.1:8097/metrics" 2>/dev/null || true)"
  # Every capture of a journalctl pipeline carries `|| true`: a pipeline
  # that matches nothing exits 1 and would end the battery under errexit.
  banksync_causes="$(journalctl -u bank-sync --since '-26 hours' --no-pager -o cat 2>/dev/null | grep -E 'caused by:' | tail -20 || true)"
  banksync_state="$(bank_sync_sync_state "$banksync_metrics" "$banksync_causes" || true)"
  case "$banksync_state" in
  clean)
    report_pass "Bank-Sync - sync cycles clean (sync_errors_total 0)"
    ;;
  storage-timeouts\ *)
    report_warn "Bank-Sync - ${banksync_state#storage-timeouts }"
    ;;
  recovered\ *)
    report_warn "Bank-Sync - ${banksync_state#recovered } (the since-start counter keeps the history until the next restart)"
    ;;
  failing\ *)
    report_fail "Bank-Sync - sync cycles failing: ${banksync_state#failing } (journalctl -u bank-sync -n 100)"
    ;;
  *)
    report_fail "Bank-Sync - sync state unreadable (${banksync_state:-no verdict}): journalctl -u bank-sync -n 100"
    ;;
  esac
  if grep -q '^bank_sync_last_sync_timestamp_seconds' <<<"${banksync_metrics:-}"; then
    report_pass "Bank-Sync - at least one sync succeeded (last-sync timestamp present)"
  else
    report_warn "Bank-Sync - no successful sync yet (last-sync timestamp absent): first cycle may still be running"
  fi
else
  report_skip "Bank-Sync - service disabled (units absent from systemd)"
fi

# tq agent pool (port from lib/ports.nix: 8100). The dashboard body proves
# the templ UI + journal tailer are live; the pool unit itself has NO HTTP
# surface by design (Gatus watches it via system_service_state_failed, dead
# letters alert through the PapDashboard bridge). The pool may legitimately
# be mid-drain after a deploy restart (in-flight agents, 45min stop window)
# - active state is enough, agent completions are async by nature.
tq_enabled=false
unit_enabled tq-agent-pool.service && tq_enabled=true
if $tq_enabled; then
  tq_body="$(wait_body_pattern "http://127.0.0.1:8100/" "Live, read-only projection of the tq task-queue journal" 6 5)" || true
  if grep -q "Live, read-only projection of the tq task-queue journal" <<<"$tq_body"; then
    report_pass "tq - dashboard answers (journal tailer + templ UI live)"
  elif [ -z "$tq_body" ]; then
    report_fail "tq - :8100 unreachable after 6 attempts (journalctl -u tq-serve -n 30)"
  else
    report_fail 'tq - :8100 answered but the body lacks the dashboard shell (journalctl -u tq-serve -n 30)'
  fi
  if systemctl is-active --quiet tq-agent-pool.service; then
    report_pass "tq - agent pool active (harvest + agents running)"
  else
    report_fail "tq - agent pool NOT active (systemctl status tq-agent-pool; common cause: pool.conf key typo fails loudly at start)"
  fi
  if test -f /mnt/pool/services/tq/tq.db; then
    report_pass "tq - journal exists on the pool (/mnt/pool/services/tq/tq.db)"
  else
    report_warn "tq - journal file absent: first start may still be creating it (or tq-storage-dir failed - check the DAS mount)"
  fi
else
  report_skip "tq - service disabled (units absent from systemd)"
fi

# Miniflux (port from lib/ports.nix: 8101). /healthcheck is Miniflux's own
# liveness endpoint (plain "OK"). The SIGN-IN PAGE is served at "/" for
# unauthenticated sessions - NOT at /login, which is the POST target only
# and answers 405 to GET (live-verified against miniflux 2.3.3, 2026-09-11
# deploy). Asserting "/oauth2/oidc/redirect" proves the UI renders AND the
# OIDC provider is wired: the href only appears when hasOAuth2Provider
# "oidc" is true (verified in the embedded login template) - a misconfigured
# OAUTH2_* env block renders the password-only form instead.
miniflux_enabled=false
unit_enabled miniflux.service && miniflux_enabled=true
if $miniflux_enabled; then
  miniflux_health="$(wait_body_pattern "http://127.0.0.1:8101/healthcheck" "OK" 6 5)" || true
  if [ "$(curl -s -o /dev/null -w "%{http_code}" --max-time 5 http://127.0.0.1:8101/healthcheck 2>/dev/null || true)" = "200" ]; then
    report_pass "Miniflux - /healthcheck answers 200 (app up)"
  elif [ -z "$miniflux_health" ]; then
    report_fail "Miniflux - :8101/healthcheck unreachable after 6 attempts (journalctl -u miniflux -n 30)"
  else
    report_fail "Miniflux - /healthcheck answered but the body is not OK"
  fi
  miniflux_login="$(wait_body_pattern "http://127.0.0.1:8101/" "/oauth2/oidc/redirect" 6 5)" || true
  if grep -q "/oauth2/oidc/redirect" <<<"$miniflux_login"; then
    report_pass "Miniflux - sign-in page renders with the OIDC sign-in route (Pocket ID wiring live)"
  elif [ -z "$miniflux_login" ]; then
    report_fail "Miniflux - :8101/ unreachable after 6 attempts (journalctl -u miniflux -n 30)"
  else
    report_fail "Miniflux - sign-in page lacks the OIDC redirect route (OAUTH2_* env not picked up - check systemctl cat miniflux)"
  fi
  if systemctl is-active --quiet miniflux.service; then
    report_pass "Miniflux - unit active"
  else
    report_fail "Miniflux - unit NOT active (common causes: sops admin-credentials template missing, LoadCredential OIDC secret absent)"
  fi
else
  report_skip "Miniflux - service disabled (unit absent from systemd)"
fi

# InboxClean (port from lib/ports.nix: 8099). /health proves the CQRS stack
# (SQLite + event store migrations ran); the dashboard body proves templ
# rendering. Per-account Gmail states: "main" must be connected; extra
# accounts (work) warn until their one-time OAuth runbook completes
# (see modules/nixos/services/inboxclean.nix header) - never fail on those.
inboxclean_enabled=false
unit_enabled inboxclean-web.service && inboxclean_enabled=true
if $inboxclean_enabled; then
  inboxclean_health="$(wait_body_pattern "http://127.0.0.1:8099/health" '"status": *"ok"' 6 5)" || true
  if grep -q '"status": *"ok"' <<<"$inboxclean_health"; then
    report_pass "InboxClean - /health ok (CQRS stack + migrations up)"
  elif [ -z "$inboxclean_health" ]; then
    report_fail "InboxClean - :8099/health unreachable after 6 attempts (journalctl -u inboxclean-web -n 30)"
  else
    inboxclean_health_status="$(jq -r '.status // "unparseable"' <<<"$inboxclean_health" 2>/dev/null)" || true
    if [ "$inboxclean_health_status" = "timeout" ]; then
      # A 'timeout' body proves the app is UP (it answered the probe) - the
      # handler budget expired, which under a detected storm is the box, not
      # the service (2026-10-06/09 class). Downgrade instead of FAIL.
      if $systemnix_storm_mode; then
        report_storm_suspect "InboxClean - /health exceeded its handler budget (status 'timeout') under I/O storm (io some avg60=${STORM_IO_AVG60}%) - the app answered; re-verify when calm"
      else
        report_fail "InboxClean - /health exceeded its handler budget (status 'timeout': box under load? cat /proc/pressure/io; the app itself may be fine - 2026-10-06 class, IO storm blew the 3s cap on every poll)"
      fi
    else
      report_fail "InboxClean - /health answered but status is '$inboxclean_health_status' (not ok)"
    fi
  fi
  inboxclean_body="$(wait_body_pattern "http://127.0.0.1:8099/" 'Dashboard' 6 5)" || true
  if grep -q 'Dashboard' <<<"$inboxclean_body"; then
    report_pass "InboxClean - dashboard renders (templ stack)"
  else
    report_fail "InboxClean - :8099 answered but the dashboard body lacks content"
  fi
  # Timeout bodies (and empty/unparseable ones) carry NO services object,
  # so the account-state and projections checks below would read "missing"
  # and blame binary age - on 2026-10-06 every poll answered
  # {"status":"timeout"} under an IO-storm window and both WARNs fired
  # with wrong premises. Only judge sub-fields when a services map exists.
  inboxclean_has_services=false
  jq -e '.services' <<<"${inboxclean_health:-}" >/dev/null 2>&1 && inboxclean_has_services=true
  # Per-account Gmail map: {"main":"connected","work":"connected",...}.
  inboxclean_main_state="$(jq -r '.services.gmail.main // "missing"' <<<"${inboxclean_health:-}" 2>/dev/null)" || true
  case "$inboxclean_main_state" in
  connected)
    report_pass "InboxClean - Gmail main connected (OAuth token active)"
    ;;
  missing)
    if [ "$inboxclean_has_services" = true ]; then
      report_warn "InboxClean - /health carries no services.gmail.main entry (binary predates multi-account?)"
    fi
    ;;
  *)
    report_warn "InboxClean - Gmail main '$inboxclean_main_state': complete the OAuth runbook (inboxclean.nix header) and enable services.inboxclean.sync"
    ;;
  esac
  # Extra accounts: WARN on any not-connected, FAIL only on transport errors
  # (already handled above).
  inboxclean_pending="$(jq -r '.services.gmail | to_entries | map(select(.key != "main" and .value != "connected") | .key) | join(", ")' <<<"${inboxclean_health:-}" 2>/dev/null)" || true
  if [ -n "$inboxclean_pending" ]; then
    report_warn "InboxClean - extra account(s) not connected: $inboxclean_pending (run 'inboxclean auth --account <name>')"
  fi
  inboxclean_extra_ok="$(jq -r '.services.gmail | to_entries | map(select(.key != "main" and .value == "connected") | .key) | join(", ")' <<<"${inboxclean_health:-}" 2>/dev/null)" || true
  if [ -n "$inboxclean_extra_ok" ]; then
    report_pass "InboxClean - extra account(s) connected: $inboxclean_extra_ok"
  fi
  # Projection readiness (binaries with /health/projections): FAIL on a
  # failed worker (exhausted restart budget - data is NOT converging),
  # WARN on draining (transient; Init drains before the port opens, so this
  # means the live subscription is racing), WARN-missing on old binaries.
  inboxclean_projections="$(jq -r '.services.projections // "missing"' <<<"${inboxclean_health:-}" 2>/dev/null)" || true
  case "$inboxclean_projections" in
  ready)
    report_pass "InboxClean - projections ready (journal drained, checkpoint current)"
    ;;
  failed)
    report_fail "InboxClean - projection FAILED (exhausted restarts; inspect /health/projections and dead-letters)"
    ;;
  draining)
    report_warn "InboxClean - projections still draining (unexpected post-Init; re-check /health/projections)"
    ;;
  missing)
    if [ "$inboxclean_has_services" = true ]; then
      report_warn "InboxClean - no services.projections field (binary predates projection readiness)"
    fi
    ;;
  esac
  # Convergence guard (2026-08-29 drift incident): the deployed InboxClean
  # binary must match the flake.lock input rev. The unit ExecStart embeds
  # the store path 'inboxclean-<rev-prefix>' for the github input; a
  # mismatch means the switch did not take (stale prod, silently).
  inboxclean_lock_rev="$(jq -r '.nodes.inboxclean.locked.rev // empty' flake.lock 2>/dev/null)" || true
  inboxclean_deployed_rev="$(grep -oP 'inboxclean-\K[0-9a-f]{7,40}' /etc/systemd/system/inboxclean-web.service 2>/dev/null | head -1)" || true
  if [ -n "$inboxclean_lock_rev" ] && [ -n "$inboxclean_deployed_rev" ]; then
    # The package version is self.shortRev (7 chars) while the lock carries
    # the full 40-char rev - compare at the DEPLOYED string's length. The
    # original `case "$deployed" in "$lock"*` glob can never match a 7-char
    # string against a 40-char pattern (pattern longer than the string), so
    # every legit shortRev deploy read as drift on first live run (2026-08-30).
    inboxclean_lock_prefix="${inboxclean_lock_rev:0:${#inboxclean_deployed_rev}}"
    if [ "$inboxclean_deployed_rev" = "$inboxclean_lock_prefix" ]; then
      report_pass "InboxClean - deployed binary matches flake.lock (${inboxclean_deployed_rev:0:10})"
    else
      report_fail "InboxClean - DRIFT: deployed ${inboxclean_deployed_rev:0:10} != flake.lock ${inboxclean_lock_rev:0:10} (switch did not take or lock moved post-eval)"
    fi
  fi
else
  report_skip "InboxClean - service disabled (units absent from systemd)"
fi

# InboxClean -> Paperless archiving (enable-gated via the sync unit's
# EnvironmentFile reference). The check runs as the invoking user, so it can
# NOT hold the token (root-owned sops template) - assert instead that the
# auth-required document list route is alive AND auth-enforced: 401
# unauthenticated is the healthy answer. The API root is deliberately
# avoided: paperless serves it as browsable HTML only, so curl's
# "Accept: */*" is answered 302 (login redirect) and any JSON Accept is
# answered 406 regardless of token (broke the InboxClean ping upstream,
# 2026-09-03). 200 would mean auth is off (misconfig); anything else means
# paperless is down or the route moved - but paperless has its own smoke
# checks, so WARN here.
if grep -q 'inboxclean-paperless-env' /etc/systemd/system/inboxclean-sync.service 2>/dev/null; then
  paperless_api_code="$(curl -s --compressed -o /dev/null -w '%{http_code}' --max-time 10 http://127.0.0.1:2892/api/documents/)" || true
  case "$paperless_api_code" in
  401)
    report_pass "InboxClean Paperless - document API alive, auth enforced (401 unauth; token check rides the Gatus auth check)"
    ;;
  200)
    report_fail "InboxClean Paperless - paperless /api/documents/ answered 200 WITHOUT a token (auth misconfigured on paperless?)"
    ;;
  *)
    report_warn "InboxClean Paperless - paperless /api/documents/ unreachable or unexpected code '$paperless_api_code' (paperless smoke section owns the failure path)"
    ;;
  esac
else
  report_skip "InboxClean Paperless - archiving not enabled (no env file on inboxclean-sync)"
fi

# Hermes: the read-only projects bind and the dubious-ownership gitconfig
# live ONLY inside the gateway's mount namespace - unit state and the unit
# file alone cannot prove they reached the running process. The gateway PID's
# mountinfo (world-readable) proves the ro bind; the deployed unit's
# Environment= lines prove GIT_CONFIG_GLOBAL shipped (systemd writes them
# verbatim into /etc/systemd/system/hermes.service). A missing GIT_CONFIG_GLOBAL
# would leave ALL git ops on the bind broken with "dubious ownership" -
# silent to every liveness probe (the D2 class).
hermes_enabled=false
unit_enabled hermes.service && hermes_enabled=true
if $hermes_enabled; then
  # Derive stateDir from the DEPLOYED unit file (module option) - never
  # hardcode /home/hermes; another host may set services.hermes.stateDir.
  hermes_state=$(grep -oP '^WorkingDirectory=\K.*' /etc/systemd/system/hermes.service)
  if [ -z "$hermes_state" ]; then
    report_fail "Hermes - cannot derive stateDir from deployed unit (WorkingDirectory missing)"
  elif hermes_pid=$(pgrep -f 'hermes gateway run' | head -1) && [ -n "$hermes_pid" ]; then
    if grep -q " ${hermes_state}/workspace/projects ro," "/proc/$hermes_pid/mountinfo" 2>/dev/null; then
      report_pass "Hermes - RO projects bind mounted in gateway namespace"
    else
      report_fail "Hermes - gateway is running WITHOUT the read-only projects bind (check BindReadOnlyPaths / journalctl -u hermes -n 30)"
    fi
    if grep -q '^Environment=GIT_CONFIG_GLOBAL=' /etc/systemd/system/hermes.service; then
      hermes_gitconfig=$(grep -oP "^Environment=GIT_CONFIG_GLOBAL=\K\S+" /etc/systemd/system/hermes.service)
      if test -f "$hermes_gitconfig" && git config --file "$hermes_gitconfig" --get-all safe.directory | grep -q 'workspace/projects'; then
        report_pass "Hermes - git dubious-ownership allow-list deployed"
      else
        report_fail "Hermes - GIT_CONFIG_GLOBAL set but the file is missing or lacks safe.directory"
      fi
    else
      report_fail "Hermes - GIT_CONFIG_GLOBAL missing from the deployed unit: git on the projects bind fails with dubious ownership"
    fi
    # The workspace AGENTS.md itself is unobservable from this user
    # (<stateDir> is 2770 hermes-only). The v2 install script logs
    # unconditionally on every start, proving the ExecStartPre ran and what
    # it decided (installed / upgraded / preserved). NOTE: journalctl's own
    # --grep, NOT a pipe - under `set -o pipefail` a `journalctl | grep -q`
    # on the multi-MB journal SIGPIPEs (141) and false-fails the check.
    if journalctl -u hermes -b --no-pager --grep "hermes-workspace:" >/dev/null 2>&1; then
      report_pass "Hermes - workspace AGENTS.md install ran this boot"
    else
      report_fail "Hermes - workspace doc ExecStartPre left no journal line this boot (journalctl -u hermes -b | grep hermes-workspace)"
    fi
    # Discord gateway connectivity (hermes has NO HTTP endpoint - the only
    # positive functional signal is the adapter's on_ready log line
    # "[Discord] Connected as <bot>" (plugins/platforms/discord/adapter.py).
    # Boot-scoped, not window-scoped: a line from any point this boot proves
    # the gateway reached Discord at least once; a window bound would
    # false-fail long-lived boots.
    if journalctl -u hermes -b --no-pager --grep '\[Discord\] Connected as' >/dev/null 2>&1; then
      report_pass "Hermes - Discord gateway connected this boot"
    else
      report_fail "Hermes - no Discord 'Connected as' line in this boot's journal (gateway never reached Discord? journalctl -u hermes -b | grep 'Connected as')"
    fi
  else
    report_fail "Hermes - gateway process not found (journalctl -u hermes -n 50)"
  fi
else
  report_skip "Hermes - service disabled (unit absent from systemd)"
fi

# PapDashboard: /api/health proves the hub answers (same URL Gatus probes);
# the unauthenticated /api/ingest POST is a ROUTE-EXISTS probe - the auth
# middleware runs BEFORE routing, so 401 = route + middleware alive, while
# 404 = the deployed binary predates the ingest route (the 2026-08-18 stale
# flake-pin class: 1076× 405/404 while every liveness check stayed green) and
# 405 = a method-token mismatch (the lowercase-"post" class). The journal
# check is the only end-to-end proof that gatus's own POSTs land: 401-only
# probes can never catch method/body bugs (WARN on absence - ingests only
# fire on alert transitions, a quiet 30 min is normal).
papdashboard_enabled=false
unit_enabled papdashboard.service && papdashboard_enabled=true
if $papdashboard_enabled; then
  if curl -s --compressed --max-time 10 --retry 5 --retry-delay 3 --retry-all-errors -o /dev/null "http://127.0.0.1:8088/api/health" 2>/dev/null; then
    report_pass "PapDashboard - /api/health answers"
  else
    report_fail "PapDashboard - :8088/api/health unreachable (journalctl -u papdashboard -n 30)"
  fi
  # curl ALWAYS prints the -w output (000) even when it fails - `|| echo 000`
  # would double-emit "000\n000" into the case; `|| true` keeps curl's own 000.
  pap_ingest_code=$(curl -s --max-time 10 -o /dev/null -w '%{http_code}' -X POST -H 'Content-Type: application/json' -d '{}' "http://127.0.0.1:8088/api/ingest" 2>/dev/null) || true
  case "$pap_ingest_code" in
  401) report_pass "PapDashboard - /api/ingest route exists (401 = auth gate hit before routing)" ;;
  404) report_fail "PapDashboard - /api/ingest 404: deployed binary lacks the ingest route (stale flake pin? nix flake lock --update-input papdashboard)" ;;
  405) report_fail 'PapDashboard - /api/ingest 405: method-token mismatch (check gatus-config.nix method = "POST")' ;;
  *) report_fail "PapDashboard - /api/ingest probe returned $pap_ingest_code (expected 401)" ;;
  esac
  # Authenticated end-to-end ingest probe (2026-08-18 sweep ask): the 401
  # route-exists probe dies at the auth middleware and can never catch
  # method/body bugs. This POSTs a VALID body with the real ingest key (the
  # same sops placeholder gatus's custom alerting provider carries) and
  # expects 2xx. A triggered+resolved pair for the synthetic aggregate
  # "postdeploy-smoke" leaves one benign RESOLVED alert in the dashboard.
  # The key is never echoed - only status codes are printed.
  pap_ingest_resolve_key
  if [ -z "$pap_ingest_key" ]; then
    report_skip "PapDashboard - authenticated ingest probe skipped (no readable rendered env with an ingest key)"
  else
    pap_auth_code=$(pap_ingest_post "http://127.0.0.1:8088/api/ingest" "$pap_ingest_key" triggered)
    pap_ingest_verdict "$pap_auth_code" report_pass report_fail
    pap_ingest_post "http://127.0.0.1:8088/api/ingest" "$pap_ingest_key" resolved >/dev/null || true
  fi
  # journalctl's own --grep (PCRE): a `journalctl | grep -q` pipe here would
  # SIGPIPE (141) under pipefail once the journal exceeds the pipe buffer.
  if journalctl -u papdashboard --since '-30min' --no-pager --grep 'path=/api/ingest status=200' >/dev/null 2>&1; then
    report_pass "PapDashboard - gatus ingest 200s visible in journal (end-to-end alert path)"
  else
    report_warn "PapDashboard - no ingest 200s in the last 30 min (normal when no alert transitioned; re-check after the next Gatus alert)"
  fi
  # Services surface (2026-09-18 homepage merge; auth model re-pinned upstream
  # 2026-10-08 by flake bump f12d5604 -> rev 81201c88): the browser read
  # surface (/api/services, /api/system, fragments, SSE) is PUBLIC AT THE APP
  # by upstream contract (middleware/auth.go publicPaths, pinned by
  # cmd/server/auth_invariants_integration_test.go) - SSE cannot carry headers,
  # so an in-app key gate can never cover the stream; UI access control is the
  # Caddy vHost (registry layer "protected"). The app-level key gate covers the
  # MACHINE surface only, so probe it there: GET /api/ingest without a key
  # must 401 (the auth middleware runs before routing, so 401 proves the gate
  # is armed; 404 = stale flake pin predating the ingest route). /api/services
  # must 200 with the enabled payload (404 = binary predates the merge or
  # PAP_SERVICES_CONFIG unset). The fragment is public by contract (same class
  # as /dashboard.js), so tile rendering is observable without secrets - and
  # it must never carry inline onclick handlers (the delegated data-action
  # rule, pinned at build time by cmd/server/no_inline_handlers_test.go).
  check "PapDashboard services surface live" "http://127.0.0.1:8088/api/services" "200" '"enabled": ?true'
  check "PapDashboard ingest gate armed" "http://127.0.0.1:8088/api/ingest" "401" ""
  check "PapDashboard host vitals live" "http://127.0.0.1:8088/api/system" "200" '"memTotalBytes":[1-9]'
  check "PapDashboard services fragment renders" "http://127.0.0.1:8088/api/fragments/services" "200" "services-group-heading"
  # /tmp/.smoke-body still holds the fragment body from the previous check.
  if grep -q "service-tile" /tmp/.smoke-body 2>/dev/null; then
    report_pass "PapDashboard - fragment carries rendered tiles"
  else
    report_fail "PapDashboard - fragment has group headings but ZERO tiles (registry fan-out empty? services.papdashboard.dashboard.groups)"
  fi
  if grep -qiE "onclick" /tmp/.smoke-body 2>/dev/null; then
    report_fail "PapDashboard - services fragment contains inline onclick (violates the data-action contract)"
  else
    report_pass "PapDashboard - fragment free of inline handlers"
  fi
  # Tile-icon pack (2026-10-17 icon-pack go-live). Both legs fail CLOSED:
  # zero `src="/icons/` refs = the deployed binary predates the icon feature
  # or PAP_ICONS_DIR is unset (the exact "capability dropped in a merge"
  # class that took the logos dark for a month), and a non-200 or broken
  # cache contract on the route = the pack dir is missing/broken on the
  # unit. The probed file is derived from the fragment itself, so the probe
  # tracks the config with no hardcoded icon name. sed (not head -1) closes
  # the pipe: under pipefail a head that exits early SIGPIPEs the grep.
  if grep -q 'src="/icons/' /tmp/.smoke-body 2>/dev/null; then
    pap_icon_imgs=$(grep -o 'src="/icons/' /tmp/.smoke-body | wc -l)
    report_pass "PapDashboard - fragment carries $pap_icon_imgs tile icon <img>s"
    pap_icon_path=$(grep -o 'src="/icons/[^"]*"' /tmp/.smoke-body | sed -n '1p' | sed 's/^src="//; s/"$//')
    pap_icon_url="http://127.0.0.1:8088${pap_icon_path}"
    pap_icon_code=$(curl -s --max-time 10 -o /dev/null -w '%{http_code}' "$pap_icon_url" 2>/dev/null) || true
    if [ "$pap_icon_code" = "200" ]; then
      report_pass "PapDashboard - /icons/ route serves the pack ($pap_icon_path)"
    else
      report_fail "PapDashboard - /icons/ route returned $pap_icon_code for $pap_icon_path (PAP_ICONS_DIR unset on the unit, or a stale flake pin predating the icon feature)"
    fi
    pap_icon_cache=$(curl -sI --max-time 10 "$pap_icon_url" 2>/dev/null | tr -d '\r' | grep -i '^cache-control:' | sed -n '1p')
    case "$pap_icon_cache" in
    *immutable*) report_pass "PapDashboard - /icons/ cache contract immutable ($pap_icon_cache)" ;;
    "") report_fail "PapDashboard - /icons/ response carries no Cache-Control header" ;;
    *) report_fail "PapDashboard - /icons/ cache contract broken: '$pap_icon_cache' (expected immutable)" ;;
    esac
  else
    report_fail 'PapDashboard - fragment has ZERO <img src="/icons/..."> tiles (icon pack not wired: stale flake pin predating the icon feature, or PAP_ICONS_DIR unset on the unit)'
  fi
else
  report_skip "PapDashboard - service disabled (units absent from systemd)"
fi

# SigNoz coverage audit (signoz-coverage.nix): deploy.sh restarts the
# collector post-switch, so the textfile gauges are FRESH here - assert the
# fail-closed summaries directly from node-exporter :9400. This gates trace-
# coverage regressions at DEPLOY time instead of up to 5 min later (gatus
# interval). grep -o (not -q): reads the whole stream, no SIGPIPE class on
# the large /metrics body.
signoz_coverage_enabled=false
unit_enabled signoz-coverage-metrics.service && signoz_coverage_enabled=true
if $signoz_coverage_enabled && [ -n "$PORT_NODEEXPORTER" ]; then
  # missing needs a retry window: OTel batching (~5s) + a just-restarted
  # service's first command mean the collector run immediately post-switch
  # can legitimately see missing=1 (e.g. a freshly-enforced registry entry's
  # first spans). The textfile only refreshes when the collector RUNS, so
  # each retry re-runs it (restart is synchronous for the oneshot). 3
  # attempts ≈ 45s; scrape_errors is instant-fail (no legit transient).
  cov_missing=absent
  cov_errors=absent
  coverage_metrics=""
  for _attempt in 1 2 3; do
    coverage_metrics=$(curl -s --compressed --max-time 15 "http://localhost:${PORT_NODEEXPORTER}/metrics" 2>/dev/null || true)
    if [ -n "$coverage_metrics" ]; then
      cov_missing=$(printf '%s\n' "$coverage_metrics" | grep -oP '^signoz_traces_missing \K[0-9]+' || echo absent)
      cov_errors=$(printf '%s\n' "$coverage_metrics" | grep -oP '^signoz_coverage_scrape_errors \K[0-9]+' || echo absent)
      [ "$cov_missing" = "0" ] && break
    fi
    sudo systemctl restart signoz-coverage-metrics.service 2>/dev/null || true
    sleep 10
  done
  if [ -n "$coverage_metrics" ]; then
    case "$cov_missing" in
    0) report_pass "SigNoz Coverage - traces_missing 0 (every enforced service sent spans in budget)" ;;
    absent) report_fail "SigNoz Coverage - signoz_traces_missing ABSENT from :9400 (collector never ran: journalctl -u signoz-coverage-metrics -n 20)" ;;
    *) report_fail "SigNoz Coverage - traces_missing $cov_missing after 90s retry window (service(s) dark; grep signoz_traces_reporting :9400/metrics)" ;;
    esac
    case "$cov_errors" in
    0) report_pass "SigNoz Coverage - collector scrape_errors 0" ;;
    absent) report_fail "SigNoz Coverage - signoz_coverage_scrape_errors ABSENT from :9400 (textfile stale/missing)" ;;
    *) report_fail "SigNoz Coverage - scrape_errors $cov_errors (ClickHouse queries failing: journalctl -u signoz-coverage-metrics)" ;;
    esac
  else
    report_fail "SigNoz Coverage - node-exporter :${PORT_NODEEXPORTER} unreachable"
  fi
else
  report_skip "SigNoz Coverage - module disabled (unit absent)"
fi

# Health Hub (health-dashboard.nix): the federated go-health hub at
# health.$DOMAIN. Liveness = /healthz; readiness = /readyz is the AGGREGATE
# across remotes (warn from any remote must NOT trip it — only fail verdicts
# or a dark remote do, mirroring the Gatus "Health Hub Federation" check).
# /readyz gets a generous timeout: merge-on-read fetches every remote
# synchronously (the Gatus check budgets 8s; give curl 15s). The bind address
# is derived from the deployed unit's Environment (flm model-derive pattern)
# with the lib/ports.nix value (health-dashboard = 8103) as fallback.
healthhub_enabled=false
# The .wants symlink is the enable signal — the bare unit file exists whenever
# the module is evaluated, enabled or not (2026-09-22: unit file present +
# wantedBy missing = a service that never starts + a permanently-FAILing smoke).
test -e /etc/systemd/system/multi-user.target.wants/health-dashboard.service && healthhub_enabled=true

if $healthhub_enabled; then
  healthhub_addr=$(systemctl show health-dashboard --property=Environment 2>/dev/null | grep -o 'HEALTH_HUB_ADDR=[^ "]*' | cut -d= -f2 | head -1)
  healthhub_addr="${healthhub_addr:-127.0.0.1:8103}"
  # Pair in ONE parallel batch (independent verdicts): liveness + readiness
  # aggregate never gate each other; an outage stacked 10+15s sequentially.
  curl -s --compressed -o /tmp/.smoke-healthhub -w "%{http_code}" --max-time 10 "http://$healthhub_addr/healthz" >"$PROBE_DIR/healthhub-live.code" 2>/dev/null &
  curl -s --compressed -o /tmp/.smoke-healthhub-ready -w "%{http_code}" --max-time 15 "http://$healthhub_addr/readyz" >"$PROBE_DIR/healthhub-ready.code" 2>/dev/null &
  wait
  healthhub_live="$(cat "$PROBE_DIR/healthhub-live.code" 2>/dev/null || true)"
  if [ "$healthhub_live" = "200" ]; then
    report_pass "Health Hub - /healthz 200 (hub process serving on $healthhub_addr)"
  else
    report_fail "Health Hub - /healthz status '${healthhub_live:-none}' on $healthhub_addr - hub down or bound elsewhere (systemctl status health-dashboard, journalctl -u health-dashboard -n 50)"
  fi
  healthhub_ready="$(cat "$PROBE_DIR/healthhub-ready.code" 2>/dev/null || true)"
  if [ "$healthhub_ready" = "200" ]; then
    report_pass "Health Hub - /readyz 200 (federation aggregate: no remote dark or failing; warn tolerated by design)"
  else
    # The answer names which remote fails and why (since 2026-12-20: the
    # bare "a remote is dark" sent the reader to fetch the body).
    healthhub_detail="$(healthhub_ready_detail /tmp/.smoke-healthhub-ready)"
    healthhub_why="${healthhub_detail:-a remote is dark or reporting fail}"
    report_fail "Health Hub - /readyz status '${healthhub_ready:-none}' - $healthhub_why (check HEALTH_HUB_REMOTES in the unit + the remote's own /health)"
  fi
else
  report_skip "Health Hub - module disabled (unit absent)"
fi

# --- Functional checks (not just liveness) ---
echo ""
echo "=== Functional Checks ==="

# Crush Daily: reports should exist after first collection.
# The API returns a JSON array of date strings: ["2026-07-19", "2026-07-18", ...]
if [ -n "$PORT_CRUSH_DAILY" ] && crush_reports=$(curl -s --compressed --max-time 5 "http://localhost:${PORT_CRUSH_DAILY}/api/reports" 2>/dev/null); then
  if echo "$crush_reports" | grep -qE '"[0-9]{4}-[0-9]{2}-[0-9]{2}"'; then
    echo -e "${GREEN}PASS${NC} Crush Daily has reports"
    PASS=$((PASS + 1))

    # Silent-zero-data guard: the most recent report must have >0 sessions.
    # Catches the entire class of bugs where the service is "healthy" but
    # collected nothing (cross-user /home ACLs, missing runAsUser, broken
    # crush CLI schema discovery, ...). Without this check, a backfill of
    # zero-data reports can sit silently for weeks.
    latest_date=$(echo "$crush_reports" | grep -oE '"[0-9]{4}-[0-9]{2}-[0-9]{2}"' | head -1 | tr -d '"')
    if [ -n "$latest_date" ] &&
      curl -s --compressed --max-time 5 -o /tmp/.smoke-crush-report "http://localhost:${PORT_CRUSH_DAILY}/api/reports/$latest_date" 2>/dev/null &&
      grep -qE '"session_count":[ ]*[1-9][0-9]*' /tmp/.smoke-crush-report; then
      echo -e "${GREEN}PASS${NC} Crush Daily latest report ($latest_date) has session_count >0"
      PASS=$((PASS + 1))
    elif [ -n "$latest_date" ]; then
      echo -e "${RED}FAIL${NC} Crush Daily latest report ($latest_date) shows 0 sessions - silent-zero-data regression"
      FAIL=$((FAIL + 1))
      record_fail "Crush Daily latest report shows 0 sessions"
    fi
  elif echo "$crush_reports" | grep -q '\[\]'; then
    echo -e "${YELLOW}WARN${NC} Crush Daily reports empty - collection may not have run yet"
    SKIP=$((SKIP + 1))
  else
    echo -e "${YELLOW}SKIP${NC} Crush Daily reports endpoint unexpected response"
    SKIP=$((SKIP + 1))
  fi
else
  echo -e "${YELLOW}SKIP${NC} Crush Daily not reachable"
  SKIP=$((SKIP + 1))
fi

# Crush Daily chat: the conversational assistant mounts only when chat is
# enabled AND the LLM key is present, so a 404 here is a configuration state,
# not a deployment failure — SKIP keeps hosts without chat green while the
# JSON snapshot proves the mounted stack is actually answering (a mounted
# chat whose hub/store are wedged would still 200 /api/health's chat probe
# only if they report healthy; this catches the "page there, API garbage" case).
if [ -n "$PORT_CRUSH_DAILY" ]; then
  chat_status=$(curl -s --compressed --max-time 5 -o /tmp/.smoke-crush-chat -w '%{http_code}' "http://localhost:${PORT_CRUSH_DAILY}/api/chat/stats" 2>/dev/null || echo "000")
  case "$chat_status" in
  200)
    if grep -q '"sessions"' /tmp/.smoke-crush-chat 2>/dev/null; then
      echo -e "${GREEN}PASS${NC} Crush Daily chat stats answers (chat mounted)"
      PASS=$((PASS + 1))
    else
      echo -e "${RED}FAIL${NC} Crush Daily chat stats returned 200 without a sessions key - chat stack answering garbage"
      FAIL=$((FAIL + 1))
      record_fail "Crush Daily chat stats body has no sessions key"
    fi
    ;;
  404)
    echo -e "${YELLOW}SKIP${NC} Crush Daily chat not mounted (needs chat.enabled + llm.api_key)"
    SKIP=$((SKIP + 1))
    ;;
  *)
    echo -e "${YELLOW}SKIP${NC} Crush Daily chat stats unreachable (HTTP $chat_status)"
    SKIP=$((SKIP + 1))
    ;;
  esac
fi

# DiscordSync: database should have tables.
# Write to file and grep from file - the /api/stats response can contain null
# bytes (embedded data) which bash command-substitution silently strips,
# corrupting the JSON and making grep miss the pattern. Use grep -a (treat
# binary as text) for the same reason.
if [ -n "$PORT_DISCORDSYNC" ] && curl -s --compressed --max-time 15 -o /tmp/.smoke-discordsync "http://localhost:${PORT_DISCORDSYNC}/api/stats" 2>/dev/null; then
  if grep -qa '"guilds"' /tmp/.smoke-discordsync 2>/dev/null; then
    echo -e "${GREEN}PASS${NC} DiscordSync API functional (stats endpoint returns data)"
    PASS=$((PASS + 1))
  else
    echo -e "${YELLOW}WARN${NC} DiscordSync stats unexpected response"
    SKIP=$((SKIP + 1))
  fi
else
  echo -e "${YELLOW}SKIP${NC} DiscordSync not reachable (may be in startup backfill - API binds after thumb-hash backfill completes)"
  SKIP=$((SKIP + 1))
fi

# DiscordSync Immich cross-archive verify: oneshot WITHOUT RemainAfterExit,
# so is-active is meaningless post-run. Classify on the unit's own SCRIPT
# lines (self-prefixed "discordsync-immich-verify:") from the journal — NOT
# the raw last journal line and NOT Result alone: systemd lifecycle noise
# ("Triggering OnFailure= dependencies", "Consumed ... CPU") interleaves,
# and deploy.sh's exit-4 global reset-failed resets Result WITHOUT a re-run,
# leaving Result=success against a stale failure trail (2026-11-03: 4
# same-day deploys reported "success but unexpected journal line" while the
# daily tick had actually failed 403). The last script line IS the last
# verification outcome. Skips hosts without the unit (immich integration
# disabled). The key itself is nix-managed since 2026-10-25
# (discordsync-immich-key-provision) — there is no placeholder state anymore.
if systemctl cat discordsync-immich-verify.service >/dev/null 2>&1; then
  _dsv_result=$(systemctl show -p Result --value discordsync-immich-verify.service 2>/dev/null || echo unknown)
  _dsv_state=$(systemctl show -p ActiveState --value discordsync-immich-verify.service 2>/dev/null || echo unknown)
  _dsv_line=$(journalctl -u discordsync-immich-verify.service -n 200 --no-pager -o cat 2>/dev/null | grep '^discordsync-immich-verify:' | tail -1 || true)
  if [ "$_dsv_state" = "activating" ]; then
    echo -e "${YELLOW}WARN${NC} DiscordSync Immich verify - re-run in flight (deploy no-block start); outcome lands in the next battery"
    SKIP=$((SKIP + 1))
  elif [ "$_dsv_result" != "success" ]; then
    echo -e "${RED}FAIL${NC} DiscordSync Immich verify - Result=$_dsv_result (Immich rejected the key — check scope asset.read+asset.upload / journal)"
    FAIL=$((FAIL + 1))
    record_fail "DiscordSync Immich verify - Result=$_dsv_result"
  elif [ -z "$_dsv_line" ]; then
    echo -e "${YELLOW}WARN${NC} DiscordSync Immich verify - no verification outcome journaled since the last reset/boot (daily timer owns the next run)"
    SKIP=$((SKIP + 1))
  elif echo "$_dsv_line" | grep -q "has not converged"; then
    echo -e "${YELLOW}WARN${NC} DiscordSync Immich verify - env file not rendered yet (check discordsync-immich-key-provision journal)"
    SKIP=$((SKIP + 1))
  elif echo "$_dsv_line" | grep -q "Immich unreachable"; then
    echo -e "${YELLOW}SKIP${NC} DiscordSync Immich verify - Immich unreachable (availability owned by the Gatus Immich check)"
    SKIP=$((SKIP + 1))
  elif echo "$_dsv_line" | grep -q "verified"; then
    echo -e "${GREEN}PASS${NC} DiscordSync Immich verify - API key verified ($_dsv_line)"
    PASS=$((PASS + 1))
  elif echo "$_dsv_line" | grep -q "FAIL"; then
    echo -e "${RED}FAIL${NC} DiscordSync Immich verify - last verification FAILED ($_dsv_line)"
    FAIL=$((FAIL + 1))
    record_fail "DiscordSync Immich verify - last verification failed ($_dsv_line)"
  else
    echo -e "${YELLOW}WARN${NC} DiscordSync Immich verify - success but unexpected journal line: $_dsv_line"
    SKIP=$((SKIP + 1))
  fi
fi

# ClickHouse XFS data mount: functional gate for the dedicated-partition
# migration. Gated on the DEPLOYED fstab declaring the mount. Do NOT gate on
# /etc/systemd/system/var-lib-clickhouse.mount - fileSystems entries render
# to /etc/fstab and their units are generated AT RUNTIME by
# systemd-fstab-generator into /run/systemd/generator/; the static path is
# never populated and the gate silently skips = phantom green (caught live
# 2026-08-22: the generator unit existed, the static one did not). If fstab
# declares the mount but it is NOT xfs (or not mounted), clickhouse.service
# refused to start by design - catch it here, not in an alert storm.
if awk '$1 !~ /^#/ && $2 == "/var/lib/clickhouse" { found = 1 } END { exit !found }' /etc/fstab 2>/dev/null; then
  CH_FSTYPE="$(findmnt -no FSTYPE /var/lib/clickhouse 2>/dev/null || true)"
  if [ "$CH_FSTYPE" = "xfs" ]; then
    echo -e "${GREEN}PASS${NC} ClickHouse data mount is XFS (/var/lib/clickhouse)"
    PASS=$((PASS + 1))
  else
    echo -e "${RED}FAIL${NC} /var/lib/clickhouse mounted as '${CH_FSTYPE:-nothing}' (expected xfs) - clickhouse.service is refusing to start by design (ConditionPathIsMountPoint). Check: systemctl status var-lib-clickhouse.mount, dmesg | grep -i xfs"
    FAIL=$((FAIL + 1))
    record_fail "/var/lib/clickhouse mount not xfs"
  fi
  if curl -sf --compressed --max-time 5 "http://127.0.0.1:8123/ping" 2>/dev/null | grep -q "Ok"; then
    echo -e "${GREEN}PASS${NC} ClickHouse answering /ping on :8123 (running on the XFS mount)"
    PASS=$((PASS + 1))
  else
    echo -e "${RED}FAIL${NC} ClickHouse not answering :8123/ping - stack down since the XFS migration deploy. Check: systemctl status clickhouse.service"
    FAIL=$((FAIL + 1))
    record_fail "ClickHouse not answering :8123/ping"
  fi
fi

# SigNoz: impersonation mode must be active (auth delegated to Caddy + Pocket ID)
if [ -n "$PORT_SIGNOZ" ] && signoz_config=$(curl -s --compressed --max-time 5 "http://localhost:${PORT_SIGNOZ}/api/v1/global/config" 2>/dev/null); then
  if echo "$signoz_config" | grep -q '"impersonation"'; then
    if echo "$signoz_config" | grep -q '"enabled": *true'; then
      echo -e "${GREEN}PASS${NC} SigNoz impersonation mode active (Pocket ID is sole auth boundary)"
      PASS=$((PASS + 1))
    else
      echo -e "${RED}FAIL${NC} SigNoz impersonation mode NOT enabled - service is exposed without auth"
      FAIL=$((FAIL + 1))
      record_fail "SigNoz impersonation mode NOT enabled"
    fi
  else
    echo -e "${YELLOW}WARN${NC} SigNoz config endpoint reachable but impersonation key missing"
    SKIP=$((SKIP + 1))
  fi
else
  echo -e "${YELLOW}SKIP${NC} SigNoz not reachable on localhost:${PORT_SIGNOZ:-?} (or manifest port unavailable)"
  SKIP=$((SKIP + 1))
fi

# SigNoz: alert rules must be provisioned (>15 rules expected)
if [ -n "$PORT_SIGNOZ" ] && signoz_rules=$(curl -s --compressed --max-time 5 "http://localhost:${PORT_SIGNOZ}/api/v3/rules?limit=100" 2>/dev/null); then
  RULE_COUNT=$(echo "$signoz_rules" | jq -r '.data.total // (.data.rules | length)' 2>/dev/null || echo "0")
  RULE_COUNT="${RULE_COUNT:-0}"
  if [ "$RULE_COUNT" -gt 15 ] 2>/dev/null; then
    echo -e "${GREEN}PASS${NC} SigNoz alert rules provisioned ($RULE_COUNT rules)"
    PASS=$((PASS + 1))
  elif [ "$RULE_COUNT" -gt 0 ] 2>/dev/null; then
    echo -e "${RED}FAIL${NC} SigNoz alert rules under-provisioned ($RULE_COUNT rules, expected >15) - re-trigger signoz-provision.service"
    FAIL=$((FAIL + 1))
    record_fail "SigNoz alert rules under-provisioned"
  else
    echo -e "${RED}FAIL${NC} SigNoz has ZERO alert rules - signoz-provision.service did not run or failed. Observability gap: no alerts will fire"
    FAIL=$((FAIL + 1))
    record_fail "SigNoz has ZERO alert rules"
  fi
else
  echo -e "${YELLOW}SKIP${NC} SigNoz rules endpoint not reachable"
  SKIP=$((SKIP + 1))
fi

# SigNoz: the provisioner must have CONVERGED on this deploy. A failed
# signoz-provision leaves STALE rules/dashboards in place, so the rule-count
# check above stays green off old state (2026-08-27: provisioner hard-failed
# on a dashboard layout $ref bug for ~18 min while the count check passed -
# a phantom green in this checker itself).
if systemctl list-unit-files 'signoz*' --no-legend 2>/dev/null | grep -q signoz-provision; then
  signoz_prov_result=$(systemctl show signoz-provision.service -p Result --value 2>/dev/null)
  case "$signoz_prov_result" in
  success)
    echo -e "${GREEN}PASS${NC} signoz-provision.service converged (Result=success - rules AND dashboards match nix)"
    PASS=$((PASS + 1))
    ;;
  "")
    echo -e "${YELLOW}WARN${NC} signoz-provision.service has no Result yet (never started since load?)"
    SKIP=$((SKIP + 1))
    ;;
  *)
    echo -e "${RED}FAIL${NC} signoz-provision.service Result=${signoz_prov_result} - rules/dashboards are STALE. Check: journalctl -u signoz-provision -n 50"
    FAIL=$((FAIL + 1))
    record_fail "signoz-provision.service stale"
    ;;
  esac
fi

# SigNoz dashboards: Result=success above says the provisioner exited 0, not
# that the API serves the files. This reads every live dashboard and compares
# it with its file, as the provisioner does before it skips one: a run that
# predates its files, or a dashboard edited by hand (the ai-meter dashboard
# was PUT by hand on 2026-11-26 while the running generation carried the
# older file), shows here.
if [ -n "$PORT_SIGNOZ" ]; then
  systemnix_signoz_dashboards_drift
else
  report_skip "SigNoz dashboards - manifest port unavailable (see manifest WARN above)"
fi

# SigNoz: surface alerts firing longer than 24h. WARN, not FAIL - an ongoing
# incident (e.g. DAS-dependent units through the pool outage) is a legitimate
# long-firing state; the point is VISIBILITY at every deploy: a rule that can
# never resolve is usually a broken query or an unacknowledged outage.
if [ -n "$PORT_SIGNOZ" ] && signoz_alerts_json=$(curl -s --compressed --max-time 5 "http://localhost:${PORT_SIGNOZ}/api/v1/alerts" 2>/dev/null) &&
  [ -n "$signoz_alerts_json" ]; then
  LONG_FIRING=$(echo "$signoz_alerts_json" | jq -r '
    .data[]?
    | select(.status.state == "active")
    | select(((now - (.startsAt | sub("\\.[0-9]+"; "") | fromdateiso8601)) / 86400) > 1)
    | .labels.alertname' 2>/dev/null | sort -u)
  if [ -n "$LONG_FIRING" ]; then
    echo -e "${YELLOW}WARN${NC} SigNoz alerts firing >24h (ongoing incidents or unresolvable rules): $(echo "$LONG_FIRING" | tr '\n' ' ')"
    SKIP=$((SKIP + 1))
  else
    echo -e "${GREEN}PASS${NC} no SigNoz alert firing longer than 24h"
    PASS=$((PASS + 1))
  fi
fi

# llama.cpp RAG stack functional probes (enable-gated like the liveness checks
# above). POST /v1/embeddings returns a 1024-dim vector; POST /v1/rerank must
# rank the correct document first. These catch a "healthy but wrong model"
# regression (model swapped without the alias changing).
if $llama_rag_enabled && [ -n "$PORT_LLM_EMBED" ]; then
  if curl -s --compressed --max-time 30 -o /tmp/.smoke-lmemb -w "%{http_code}" \
    -H "Content-Type: application/json" \
    -d '{"input":"test document"}' \
    "http://localhost:${PORT_LLM_EMBED}/v1/embeddings" 2>/dev/null | grep -q "200"; then
    if jq -e '.data[0].embedding | length == 1024' /tmp/.smoke-lmemb >/dev/null 2>&1; then
      report_pass "llama.cpp Embeddings - /v1/embeddings returns a 1024-dim vector"
    else
      report_fail "llama.cpp Embeddings - /v1/embeddings answered but embedding shape is wrong (expected 1024)"
    fi
  else
    report_fail "llama.cpp Embeddings - /v1/embeddings unreachable (journalctl -u llama-embeddings -n 30)"
  fi

  if $llama_rag_reranker && [ -n "$PORT_LLM_RERANK" ]; then
    if curl -s --compressed --max-time 30 -o /tmp/.smoke-lmrr -w "%{http_code}" \
      -H "Content-Type: application/json" \
      -d '{"model":"bge-reranker-v2-m3","query":"what is the capital of france","documents":["paris is the capital of france","london is the capital of england"]}' \
      "http://localhost:${PORT_LLM_RERANK}/v1/rerank" 2>/dev/null | grep -q "200"; then
      if jq -e '.results[0].index == 0' /tmp/.smoke-lmrr >/dev/null 2>&1; then
        report_pass "llama.cpp Reranker - /v1/rerank ranks the correct document first"
      else
        report_fail "llama.cpp Reranker - /v1/rerank answered but did not rank the correct document first"
      fi
    else
      report_fail "llama.cpp Reranker - /v1/rerank unreachable (journalctl -u llama-reranker -n 30)"
    fi
  fi
fi

# Monitor365: FULL agent↔server connectivity verification.
# Checks BOTH sides: (1) agent metrics endpoint responding (process alive),
# (2) server sees the agent as a connected device. If the agent is dead,
# attempts one restart before declaring failure.
echo ""
echo "--- Monitor365 Agent ↔ Server Connectivity ---"

m365_agent_ok=false
m365_server_ok=false

# Check 1: Agent metrics endpoint - verifies agent process is alive
if curl -sf -m 5 -o /dev/null "http://localhost:${PORT_M365_METRICS}/metrics" 2>/dev/null; then
  : # agent alive
elif ! $m365_enabled; then
  : # disabled - reported below, no restart attempt on absent units
else
  echo -e "${YELLOW}WARN${NC} Monitor365 agent metrics not responding - attempting restart"
  sudo systemctl reset-failed monitor365.service 2>/dev/null || true
  sudo systemctl start monitor365.service 2>/dev/null || true
  sleep 10
fi

# Check 2: Agent metrics endpoint
if curl -sf -m 5 -o /dev/null "http://localhost:${PORT_M365_METRICS}/metrics" 2>/dev/null; then
  echo -e "${GREEN}PASS${NC} Monitor365 agent metrics responding (localhost:${PORT_M365_METRICS})"
  m365_agent_ok=true
  PASS=$((PASS + 1))
elif ! $m365_enabled; then
  echo -e "${YELLOW}SKIP${NC} Monitor365 agent - service disabled (units absent from systemd)"
  SKIP=$((SKIP + 1))
else
  echo -e "${RED}FAIL${NC} Monitor365 agent metrics NOT responding (localhost:${PORT_M365_METRICS}) - agent may be crashed or circuit-breaker deadlocked"
  FAIL=$((FAIL + 1))
  record_fail "Monitor365 agent metrics NOT responding (localhost:${PORT_M365_METRICS})"
fi

# Check 3: Server reports agent as connected device.
# The agent takes 15-30s to connect after (re)start. When the server reports
# 0 devices, we retry after a grace period before declaring failure.
# This avoids false FAILs right after deploy (agent was just started).
m365_check_server() {
  local health
  health=$(curl -s --compressed --max-time 5 "http://localhost:${PORT_M365_SERVER}/health" 2>/dev/null) || return 3
  echo "$health" | grep -qE '"realtime":"connected \([1-9][0-9]* devices\)"' && return 0
  echo "$health" | grep -q '"realtime":"connected (0 devices)"' && return 1
  return 2
}

if m365_health=$(curl -s --compressed --max-time 5 "http://localhost:${PORT_M365_SERVER}/health" 2>/dev/null); then
  if echo "$m365_health" | grep -q '"realtime"'; then
    if echo "$m365_health" | grep -qE '"realtime":"connected \([1-9][0-9]* devices\)"'; then
      echo -e "${GREEN}PASS${NC} Monitor365 agent connected to server"
      m365_server_ok=true
      PASS=$((PASS + 1))
    elif echo "$m365_health" | grep -q '"realtime":"connected (0 devices)"'; then
      # Agent may still be connecting. Wait 20s and retry.
      echo -e "${YELLOW}WAIT${NC} Monitor365 server reports 0 devices - agent may still be connecting, waiting 20s..."
      sleep 20
      if m365_check_server; then
        echo -e "${GREEN}PASS${NC} Monitor365 agent connected to server (after grace period)"
        m365_server_ok=true
        PASS=$((PASS + 1))
      else
        echo -e "${RED}FAIL${NC} Monitor365 server reports 0 connected devices after grace period"
        FAIL=$((FAIL + 1))
        record_fail "Monitor365 server reports 0 connected devices"
      fi
    else
      echo -e "${YELLOW}WARN${NC} Monitor365 health reachable but unexpected realtime format"
      SKIP=$((SKIP + 1))
    fi
  else
    echo -e "${YELLOW}WARN${NC} Monitor365 health reachable but realtime field missing"
    SKIP=$((SKIP + 1))
  fi
else
  echo -e "${YELLOW}SKIP${NC} Monitor365 server not reachable on localhost:${PORT_M365_SERVER:-?}"
  SKIP=$((SKIP + 1))
fi

# Check 4: If agent is up but server still reports 0 devices after the grace
# period, check how long the agent has been running. If it was started <2min
# ago (e.g. by deploy), SKIP - the agent-watchdog timer will verify within 5min.
# If the agent has been running >2min with 0 devices, it's a real CB deadlock -
# restart to clear in-memory circuit breaker state.
if $m365_agent_ok && ! $m365_server_ok; then
  AGENT_UPTIME=$(sudo systemctl show -p ActiveEnterTimestamp --value monitor365.service 2>/dev/null)
  if [ -n "$AGENT_UPTIME" ]; then
    NOW_EPOCH=$(date +%s)
    STARTED_EPOCH=$(date -d "$AGENT_UPTIME" +%s 2>/dev/null || echo 0)
    if [ "$STARTED_EPOCH" -gt 0 ] && [ $((NOW_EPOCH - STARTED_EPOCH)) -lt 120 ]; then
      echo -e "${YELLOW}SKIP${NC} Monitor365 agent recently started ($((NOW_EPOCH - STARTED_EPOCH))s ago) - watchdog timer will verify connectivity within 5min"
      SKIP=$((SKIP + 1))
    else
      echo -e "${YELLOW}WARN${NC} Agent alive but not connected (CB deadlock) - restarting agent to clear circuit breaker"
      sudo systemctl restart monitor365.service 2>/dev/null || true
      sleep 30
      if m365_check_server; then
        echo -e "${GREEN}PASS${NC} Monitor365 agent reconnected after restart"
        PASS=$((PASS + 1))
      else
        echo -e "${RED}FAIL${NC} Monitor365 agent still not connected after restart - check API key or server logs"
        FAIL=$((FAIL + 1))
        record_fail "Monitor365 agent still not connected after restart"
      fi
    fi
  else
    echo -e "${YELLOW}SKIP${NC} Cannot determine agent uptime - skipping CB deadlock check"
    SKIP=$((SKIP + 1))
  fi
fi

# Monitor365: server-watchdog timer must be active (catches DuckDB pool deadlock)
if systemctl is-active monitor365-server-watchdog.timer >/dev/null 2>&1; then
  report_pass "Monitor365 - server-watchdog timer active"
elif ! $m365_enabled; then
  echo -e "${YELLOW}SKIP${NC} Monitor365 - server-watchdog timer absent (service disabled)"
  SKIP=$((SKIP + 1))
else
  report_fail "Monitor365 - server-watchdog timer NOT active (pool deadlock detection offline)"
fi

# Monitor365 mic collectors: recording is proven from cycle DURATIONS, never
# from collector_events_collected (2026-11-27). That counter also counts empty
# cycles, and for five days a collector whose every capture failed in 3 ms
# read as green on it. audio_stream records every cycle's duration: a real
# capture makes a cycle about 10 s, a failed one about 5 ms, so the cumulative
# average (sum/count) decides in one sample. The first cycle runs one interval
# (5 min) after an agent start: a deploy that restarted the agent finds no
# series yet and gets a SKIP with the re-run hint.
if $m365_enabled && [ -n "$PORT_M365_METRICS" ] && m365_metrics="$(curl -s --max-time 5 "http://localhost:${PORT_M365_METRICS}/metrics" 2>/dev/null)" && grep -q '^collector_collection_duration_count{collector="audio_stream"} ' <<<"$m365_metrics"; then
  m365_as_count="$(awk '$1 == "collector_collection_duration_count{collector=\"audio_stream\"}" { print int($2); exit }' <<<"$m365_metrics")"
  m365_as_sum="$(awk '$1 == "collector_collection_duration_sum{collector=\"audio_stream\"}" { print $2; exit }' <<<"$m365_metrics")"
  m365_as_avg="$(awk -v s="$m365_as_sum" -v c="$m365_as_count" 'BEGIN { printf "%.2f", (c > 0) ? s / c : 0 }')"
  if awk -v a="$m365_as_avg" 'BEGIN { exit (a >= 1) ? 0 : 1 }'; then
    report_pass "Monitor365 - audio_stream captures run (avg cycle ${m365_as_avg} s over ${m365_as_count} cycles)"
  else
    report_fail "Monitor365 - audio_stream cycles average ${m365_as_avg} s over ${m365_as_count} cycles - no capture is running (parecord failed or only idle cycles ran; see 'Audio stream' lines in the agent journal)"
  fi
else
  report_skip "Monitor365 - audio_stream series absent (agent started less than one interval ago, or collector disabled); re-run in 5 min to prove captures"
fi

# File Renamer: dashboard must show accumulated history, not a split-brain empty fork.
# The watcher and health service MUST share the same state files. A 200 with
# total_operations: 0 on a system that's been renaming for weeks means split-brain
# (watcher writing to ~/.renamer-history.json, dashboard reading dataDir/history.json).
if [ -n "$PORT_RENAMER" ] && renamer_status=$(curl -s --compressed --max-time 5 "http://localhost:${PORT_RENAMER}/status" 2>/dev/null); then
  total_ops=$(echo "$renamer_status" | grep -oE '"total_operations":[0-9]+' | grep -oE '[0-9]+$' || echo "0")
  if [ "$total_ops" -gt 0 ] 2>/dev/null; then
    echo -e "${GREEN}PASS${NC} File Renamer dashboard has real history ($total_ops operations)"
    PASS=$((PASS + 1))
  else
    echo -e "${YELLOW}WARN${NC} File Renamer dashboard shows 0 operations - possible split-brain or fresh install"
    SKIP=$((SKIP + 1))
  fi
else
  echo -e "${YELLOW}SKIP${NC} File Renamer dashboard not reachable on localhost:${PORT_RENAMER:-?} (or manifest port unavailable)"
  SKIP=$((SKIP + 1))
fi

# --- External vHost checks (from LAN) ---
echo ""
echo "=== External vHost Checks ==="

check "PapDashboard dash vHost (HTTPS)" "https://dash.$DOMAIN/" "200" "<html" 2>/dev/null || true
check "Forgejo (HTTPS)" "https://forgejo.$DOMAIN/api/v1/version" "200" "" 2>/dev/null || true
# Forgejo Catppuccin theme contract (2026-09-23): custom asset served,
# DEFAULT_THEME rendered into the anonymous landing head, title slogan
# (APP_SLOGAN) and ui.meta description live. Update these when the theme
# settings change.
check "Forgejo Catppuccin theme asset" "https://forgejo.$DOMAIN/assets/css/theme-catppuccin-auto.css" "200" "@import" 2>/dev/null || true
check "Forgejo default theme (landing)" "https://forgejo.$DOMAIN/" "200" "data-theme=.catppuccin-auto." 2>/dev/null || true
check "Forgejo slogan (title)" "https://forgejo.$DOMAIN/" "200" "Beyond coding. We forge." 2>/dev/null || true
check "Forgejo meta description" "https://forgejo.$DOMAIN/" "200" "Self-hosted git forge: code, mirrors, CI" 2>/dev/null || true
check "Status (HTTPS)" "https://status.$DOMAIN/" "200" "<html" 2>/dev/null || true
check "Immich (HTTPS)" "https://immich.$DOMAIN/api/server/ping" "200" "" 2>/dev/null || true
# Enable-gated via banksync_enabled (computed in the service-level section
# above): a disabled bank-sync leaves the Caddy vHost proxying to a dead
# port, which would false-FAIL every deploy until the service goes live.
$banksync_enabled && check "Bank-Sync (HTTPS)" "https://banksync.$DOMAIN/" "200" "Bank-Sync Dashboard" 2>/dev/null || true
# Cutover gate (2026-10-02 micro-plan T28): while twenty.service lives it
# owns the crm vHost; once the freeze removes it, crm-server claims the
# subdomain (vHost goes plain-layer in the same deploy). Probe whichever
# owns crm.$DOMAIN — the Kith CRM is Pocket-ID-OIDC-ONLY since 2026-10-17:
# unauthenticated /login 303s to /auth/oauth/pocket-id/begin, which 302s
# to the IdP with PKCE. The healthy signature is that handoff, not an HTML
# login page (the stale 200-on-/login expectation went red 2026-11-19 when
# the app began redirecting; assert the redirect TARGET, not the first hop).
if unit_enabled twenty.service; then
  check "Twenty CRM (HTTPS)" "https://crm.$DOMAIN/" "200" "<html" 2>/dev/null || true
elif unit_enabled crm-server.service; then
  crm_oidc_target=$(curl -s -o /dev/null -w '%{redirect_url}' --max-time 10 "https://crm.$DOMAIN/auth/oauth/pocket-id/begin" 2>/dev/null || true)
  if printf '%s' "$crm_oidc_target" | grep -q "^https://auth\.$DOMAIN/authorize?"; then
    echo -e "${GREEN}PASS${NC} Kith CRM (HTTPS) - OIDC handoff to auth.$DOMAIN/authorize"
    PASS=$((PASS + 1))
  else
    echo -e "${RED}FAIL${NC} Kith CRM (HTTPS) - expected 302 handoff to auth.$DOMAIN/authorize, got: ${crm_oidc_target:-no redirect}"
    FAIL=$((FAIL + 1))
    record_fail "Kith CRM - OIDC handoff broken"
  fi
fi
check "Overview (HTTPS)" "https://overview.$DOMAIN/" "200" "<html" 2>/dev/null || true

# Enable-gated review tools (LAN-only, no auth)
unit_enabled systemd-graph.service && check "systemd-graph (HTTPS)" "https://graph.$DOMAIN/" "200" "" 2>/dev/null || true
unit_enabled systemd-timer-monitor-audit.service && check "systemd-timer-monitor (HTTPS)" "https://timers.$DOMAIN/" "200" "<html" 2>/dev/null || true
# Health Hub is a Layer 2 protectedVHost: LAN bypass serves the hub directly
# (200). Probe /healthz — the hub binary has no route at / (404 by design).
# Enable-gate on the .wants symlink (same as the liveness block above).
test -e /etc/systemd/system/multi-user.target.wants/health-dashboard.service && check "Health Hub (HTTPS)" "https://health.$DOMAIN/healthz" "200" "" 2>/dev/null || true

# --- Auth gateway health (oauth2-proxy / forward-auth) ---
# Catches P9: oauth2-proxy returning 500 on protected vHosts.
# From LAN, protected vHosts should return 200 (LAN bypass) or redirect (302/303).
# A 500/502/503 means oauth2-proxy itself is broken - the exact SigNoz incident.
echo ""
echo "=== Auth Gateway Health ==="
# DERIVED vHost list: caddy.nix emits /etc/caddy/vhost-layers at eval time
# from the RENDERED virtualHosts set ("layer sub port", port = the vHost's
# first proxy target, "-" for static roots). The hand-maintained list below
# is only the FALLBACK for generations without the file — wrong names SKIP
# forever = phantom coverage, which is exactly what the derived list kills.
# A backend whose port is not listening is SKIPped (its own checks own that
# failure); 5xx with a LISTENING backend = auth-gateway/proxy regression.
AUTH_VHOSTS=()
PLAIN_VHOSTS=()
if [ -r /etc/caddy/vhost-layers ]; then
  while read -r layer sub port; do
    [ -n "$sub" ] || continue
    if [ "$layer" = "protected" ]; then
      AUTH_VHOSTS+=("$sub.$DOMAIN|$port")
    else
      PLAIN_VHOSTS+=("$sub.$DOMAIN|$port")
    fi
  done </etc/caddy/vhost-layers
  echo "protected vHosts derived from /etc/caddy/vhost-layers ($((${#AUTH_VHOSTS[@]})) entries)"
else
  echo -e "${YELLOW}WARN${NC} /etc/caddy/vhost-layers missing - hand-maintained fallback list in use"
  AUTH_VHOSTS=(
    "signoz.$DOMAIN|-"
    "logs.$DOMAIN|-"
    "search.$DOMAIN|-"
    "daily.$DOMAIN|-"
    "tasks.$DOMAIN|-"
  )
fi
# Health Hub is forward-auth gated (Layer 2) but its binary has no / route -
# probe /healthz instead of the derived root entry.
for i in "${!AUTH_VHOSTS[@]}"; do
  case "${AUTH_VHOSTS[$i]}" in
  "health.$DOMAIN|"*) AUTH_VHOSTS[i]="health.$DOMAIN/healthz|-" ;;
  esac
done
backend_listening() {
  local port="$1"
  if [ "$port" = "-" ] || [ -z "$port" ]; then
    return 0
  fi
  timeout 1 bash -c "exec 3<>/dev/tcp/127.0.0.1/$port" 2>/dev/null
}
for entry in "${AUTH_VHOSTS[@]}"; do
  vhost="${entry%%|*}"
  port="${entry#*|}"
  if ! backend_listening "$port"; then
    echo -e "${YELLOW}SKIP${NC} $vhost (backend :$port not listening)"
    SKIP=$((SKIP + 1))
    continue
  fi
  curl_rc=0
  status=$(curl -s -o /dev/null -w "%{http_code}" --max-time "$VHOST_PROBE_TIMEOUT" "https://$vhost" 2>/dev/null) || curl_rc=$?
  case "$status" in
  200 | 301 | 302 | 303)
    echo -e "${GREEN}PASS${NC} $vhost → $status (auth gateway healthy)"
    PASS=$((PASS + 1))
    ;;
  500 | 502 | 503)
    # Session-scoped backends answer 502 through the proxy while the auth
    # gateway itself is healthy: emeet-pixyd is a graphical-session user
    # unit (down whenever no niri session) — its session-aware gatus meta
    # check (system_emeet_pixyd_expected_down) owns that state, so a 5xx
    # here is expected-down, not an oauth2-proxy regression. Keep the FAIL
    # for every vhost NOT on this list (conservative default).
    case "$vhost" in
    "emeet-pixyd.$DOMAIN")
      echo -e "${YELLOW}SKIP${NC} $vhost → $status (expected-down backend: session-scoped user unit, gatus meta check owns it)"
      SKIP=$((SKIP + 1))
      ;;
    *)
      echo -e "${RED}FAIL${NC} $vhost → $status (auth gateway BROKEN - check oauth2-proxy)"
      FAIL=$((FAIL + 1))
      record_fail "$vhost → auth gateway broken"
      ;;
    esac
    ;;
  000)
    case $curl_rc in
    28) echo -e "${YELLOW}SKIP${NC} $vhost timeout >${VHOST_PROBE_TIMEOUT}s (backend processing, not down)" ;;
    6) echo -e "${YELLOW}SKIP${NC} $vhost DNS resolution failed" ;;
    7) echo -e "${YELLOW}SKIP${NC} $vhost connection refused (TLS edge down?)" ;;
    35 | 51 | 60) echo -e "${YELLOW}SKIP${NC} $vhost TLS handshake failed (curl rc $curl_rc)" ;;
    *) echo -e "${YELLOW}SKIP${NC} $vhost unreachable (curl rc $curl_rc)" ;;
    esac
    SKIP=$((SKIP + 1))
    ;;
  3*)
    # The backend answered through the gateway with a redirect of its own
    # (legal-graph: 307 from / to /legal-graph). The verdict compares it
    # with the backend's own port: scripts/lib/auth-gateway-verdict.sh
    # (fixture-tested by scripts/test-auth-gateway-verdict.sh).
    direct=""
    if [ "$port" != "-" ] && [ -n "$port" ]; then
      direct=$(curl -s -o /dev/null -w "%{http_code} %{redirect_url}" --max-time "$VHOST_PROBE_TIMEOUT" "http://127.0.0.1:$port/" 2>/dev/null) || direct=""
    fi
    direct_status="${direct%% *}"
    direct_path=""
    case "$direct" in
    *" "*) direct_path="${direct#*://*/}" && direct_path="/$direct_path" ;;
    esac
    IFS="$(printf '\t')" read -r auth_verdict auth_message <<<"$(auth_gateway_3xx_line "$vhost" "$status" "$port" "$direct_status" "$direct_path")"
    if [ "$auth_verdict" = "PASS" ]; then
      echo -e "${GREEN}PASS${NC} $auth_message"
      PASS=$((PASS + 1))
    else
      echo -e "${YELLOW}WARN${NC} $auth_message"
      SKIP=$((SKIP + 1))
    fi
    ;;
  4*)
    # The backend answered through the gateway with a refusal of its own
    # (401: its own login, 404: no root route). The verdict compares it
    # with the backend's own port: scripts/lib/auth-gateway-verdict.sh
    # (fixture-tested by scripts/test-auth-gateway-verdict.sh).
    direct=""
    if [ "$port" != "-" ] && [ -n "$port" ]; then
      direct=$(curl -s -o /dev/null -w "%{http_code}" --max-time "$VHOST_PROBE_TIMEOUT" "http://127.0.0.1:$port/" 2>/dev/null) || direct=""
    fi
    IFS="$(printf '\t')" read -r auth_verdict auth_message <<<"$(auth_gateway_4xx_line "$vhost" "$status" "$port" "$direct")"
    if [ "$auth_verdict" = "PASS" ]; then
      echo -e "${GREEN}PASS${NC} $auth_message"
      PASS=$((PASS + 1))
    else
      echo -e "${YELLOW}WARN${NC} $auth_message"
      SKIP=$((SKIP + 1))
    fi
    ;;
  *)
    echo -e "${YELLOW}WARN${NC} $vhost → $status (unexpected status)"
    SKIP=$((SKIP + 1))
    ;;
  esac
done

# --- Plain vHost TLS probe ---
# The auth block covers ONLY forward-auth vHosts; plain vHosts (native OIDC
# / LAN-only class: forgejo, paperless, rss, geo, auth...) had zero
# deploy-smoke coverage - a broken plain vHost (e.g. the 2026-09-30
# cert-mint cascade) was visible only via Gatus/Discord. One derived probe:
# any ANSWERED status counts (proves TLS termination + routing); 5xx with a
# listening backend is a real proxy regression.
echo ""
echo "=== Plain vHost TLS ==="
if [ "${#PLAIN_VHOSTS[@]}" -gt 0 ]; then
  entry="${PLAIN_VHOSTS[0]}"
  vhost="${entry%%|*}"
  port="${entry#*|}"
  if backend_listening "$port"; then
    curl_rc=0
    status=$(curl -sk -o /dev/null -w "%{http_code}" --max-time "$VHOST_PROBE_TIMEOUT" "https://$vhost" 2>/dev/null) || curl_rc=$?
    case "$status" in
    000)
      case $curl_rc in
      28) echo -e "${YELLOW}SKIP${NC} $vhost timeout >${VHOST_PROBE_TIMEOUT}s (backend processing, not down)" ;;
      6) echo -e "${YELLOW}SKIP${NC} $vhost DNS resolution failed" ;;
      7) echo -e "${YELLOW}SKIP${NC} $vhost connection refused (TLS edge down?)" ;;
      35 | 51 | 60) echo -e "${YELLOW}SKIP${NC} $vhost TLS handshake failed (curl rc $curl_rc)" ;;
      *) echo -e "${YELLOW}SKIP${NC} $vhost unreachable (curl rc $curl_rc)" ;;
      esac
      SKIP=$((SKIP + 1))
      ;;
    500 | 502 | 503)
      echo -e "${RED}FAIL${NC} $vhost → $status (plain vHost BROKEN - check caddy/backend)"
      FAIL=$((FAIL + 1))
      record_fail "$vhost → plain vHost TLS/routing broken"
      ;;
    *)
      echo -e "${GREEN}PASS${NC} $vhost → $status (plain vHost TLS + routing)"
      PASS=$((PASS + 1))
      ;;
    esac
  else
    echo -e "${YELLOW}SKIP${NC} $vhost (backend :$port not listening)"
    SKIP=$((SKIP + 1))
  fi
else
  echo -e "${YELLOW}SKIP${NC} no plain vHosts derived"
  SKIP=$((SKIP + 1))
fi

# --- media-atlas auth gate (2026-12-04 session-login switch) ---
# Why: the hub's own session login is the single auth gate on the plain map
# vHost (no forward-auth above it), so an open hub is the plan's risk R1: the
# machine API would answer anonymous callers. While the RUNNING hub is still
# the API-key build (a deploy that predates the switch) this block skips, so
# such a deploy cannot fail on it. The Pocket ID door probe follows the gate
# on a closed hub: a passkey-only hub answers the sign-in button with a 500
# (2026-12-06), which a closed gate alone does not show.
echo ""
echo "=== media-atlas auth gate ==="
media_atlas_port=""
for entry in "${PLAIN_VHOSTS[@]}"; do
  case "$entry" in
  "map.$DOMAIN|"*) media_atlas_port="${entry#*|}" ;;
  esac
done
if [ -z "$media_atlas_port" ]; then
  report_skip "media-atlas auth gate: no plain vHost map.$DOMAIN derived"
else
  if ! backend_listening "$media_atlas_port"; then
    report_skip "media-atlas auth gate: backend :$media_atlas_port not listening (hub still starting?)"
  else
    # The session-login build is the only one started with --auth-public-url;
    # the API-key build has no login page, so its verdict would be noise.
    media_atlas_exec=0
    media_atlas_exec_start="$(systemctl show media-atlas.service -p ExecStart --value)" || media_atlas_exec=$?
    if [ "$media_atlas_exec" -ne 0 ] || ! printf '%s' "$media_atlas_exec_start" | grep -q -- '--auth-public-url'; then
      report_skip "media-atlas auth gate: the running hub is still the API-key build (session-login switch not deployed)"
    else
      media_atlas_gate_rc=1
      # The probe sets the four media_atlas_auth_gate_* globals (SC2154).
      media_atlas_auth_gate_page_status=""
      media_atlas_auth_gate_verdict=""
      for media_atlas_attempt in 1 2 3; do
        media_atlas_gate_rc=0
        media_atlas_auth_gate_probe "https://map.$DOMAIN" "$VHOST_PROBE_TIMEOUT" || media_atlas_gate_rc=$?
        # Retry only while the hub answers nothing or a 5xx (post-restart
        # warm-up); a 3xx or a 2xx on the API path is wrong but final.
        case "$media_atlas_auth_gate_page_status" in
        000 | 5*)
          if [ "$media_atlas_attempt" -lt 3 ]; then
            echo "  attempt $media_atlas_attempt/3: login page $media_atlas_auth_gate_page_status, retrying in 20s (hub warm-up)"
            sleep 20
            continue
          fi
          ;;
        esac
        break
      done
      if [ "$media_atlas_gate_rc" -eq 0 ]; then
        report_pass "$media_atlas_auth_gate_verdict"
      else
        report_fail "$media_atlas_auth_gate_verdict"
      fi

      # The Pocket ID door (2026-12-07): the hub is a Layer 1 app whose ONLY
      # working sign-in is Pocket ID, so a closed gate is not enough — the
      # sign-in the owner clicks must work too. Only a hub started with
      # --auth-oidc-issuer renders it, and its verdict says something only
      # on a hub whose gate is closed (the probe would repeat the gate's
      # failure). The issuer is Pocket ID's address; the client id and the
      # provider key are the registry row the module provisions.
      if [ "$media_atlas_gate_rc" -ne 0 ]; then
        report_skip "media-atlas Pocket ID door: not probed while the auth gate fails (verdict above)"
      elif ! printf '%s' "$media_atlas_exec_start" | grep -q -- '--auth-oidc-issuer'; then
        report_skip "media-atlas Pocket ID door: the running hub has no --auth-oidc-issuer flag (the Pocket ID wiring is not in this generation)"
      else
        media_atlas_oidc_rc=0
        # The probe sets the nine media_atlas_oidc_* globals (SC2154).
        media_atlas_oidc_verdict=""
        media_atlas_oidc_probe "https://map.$DOMAIN" "$VHOST_PROBE_TIMEOUT" "https://auth.$DOMAIN" "media-atlas" "pocket-id" || media_atlas_oidc_rc=$?
        if [ "$media_atlas_oidc_rc" -eq 0 ]; then
          report_pass "$media_atlas_oidc_verdict"
        else
          report_fail "$media_atlas_oidc_verdict"
        fi
      fi
    fi
  fi
fi

# --- System & Desktop Checks ---
echo ""
echo "=== System & Desktop Checks ==="

# BTRFS: commit=300 on mounts (prevents WDT resets on QLC NAND)
if grep -q 'commit=300' /proc/mounts 2>/dev/null; then
  report_pass "BTRFS - commit=300 active on mounts"
else
  report_fail "BTRFS - commit=300 NOT found on any mount (WDT reset risk on QLC NAND)"
fi

# BTRFS: fstrim timer must be enabled (daily TRIM prevents SLC cache exhaustion)
if systemctl is-enabled fstrim.timer >/dev/null 2>&1; then
  report_pass "BTRFS - fstrim.timer enabled"
else
  report_fail "BTRFS - fstrim.timer not enabled (SLC cache exhaustion risk)"
fi

# Registry: nixpkgs must point to github, NOT tarball (lockfile regression guard)
if nix registry list 2>/dev/null | grep -qi 'nixpkgs.*github'; then
  report_pass "Registry - nixpkgs points to github (no tarball regression)"
elif nix registry list 2>/dev/null | grep -qi 'nixpkgs.*tarball'; then
  report_fail "Registry - nixpkgs is a tarball entry (run scripts/fix-nixpkgs-lock.sh)"
else
  report_skip "Registry - cannot determine nixpkgs registry state"
fi

# Shell: fish startup time (threshold 200ms when calm). Under deploy IO the
# same cold start measures 200ms-3.7s from page-cache/IO contention alone
# (measured decay series 460→366→250→218ms tracked one storm's decay;
# 60-70ms when calm), so a slow reading is attributed to IO pressure
# instead of being reported as an unexplained shell regression.
if command -v fish >/dev/null 2>&1; then
  # Same parser as deploy.sh's pressure gate (io PSI some avg10, decimal).
  _fish_io_psi=$(awk '/^some/ {split($2, a, "="); print a[2]}' /proc/pressure/io 2>/dev/null || echo 0)
  _fish_io_psi="${_fish_io_psi:-0}"
  # >=5% = the pressure-report.sh "elevated" floor; below it a slow start
  # is a REAL calm-baseline regression.
  _fish_under_pressure=$(awk -v p="$_fish_io_psi" 'BEGIN { print (p >= 5) ? 1 : 0 }')
  _fish_start=$(date +%s%N)
  fish -i -c exit >/dev/null 2>&1 || true
  _fish_end=$(date +%s%N)
  _fish_ms=$(((_fish_end - _fish_start) / 1000000))
  if [ "$_fish_ms" -lt 200 ]; then
    report_pass "Shell - fish startup ${_fish_ms}ms (io PSI avg10 ${_fish_io_psi}%)"
  elif [ "$_fish_under_pressure" -eq 1 ]; then
    report_warn "Shell - fish startup ${_fish_ms}ms UNDER IO PRESSURE (io PSI avg10 ${_fish_io_psi}% >= 5) — pressure-attributed, calm baseline is 60-70ms"
  else
    report_warn "Shell - fish startup ${_fish_ms}ms at io PSI avg10 ${_fish_io_psi}% (threshold 200ms, calm) — real regression, profile it"
  fi
else
  report_skip "Shell - fish not on PATH"
fi

# Shell: direnv smart-nix lib present
if [ -f "${HOME:-}/.config/direnv/lib/zz-smart-nix.sh" ]; then
  report_pass "Shell - direnv smart-nix lib present"
else
  report_skip "Shell - direnv smart-nix lib not found"
fi

# Desktop: DMS wallpaper IPC
if command -v dms >/dev/null 2>&1 && dms ipc call wallpaper get >/dev/null 2>&1; then
  report_pass "Desktop - DMS wallpaper IPC responding"
else
  report_skip "Desktop - DMS wallpaper IPC not responding (expected in non-graphical context)"
fi

# Desktop: quickshell-family journal errors (last 1h). The units are dms
# (the shell), shutdown-overlay, sev1-overlay — there is NO unit named
# "quickshell". -q suppresses the "-- No entries --" placeholder line that a
# bare `| wc -l` counted as exactly 1 error — the permanent phantom WARN since
# the check shipped (adb1301a, 2026-08-09).
export XDG_RUNTIME_DIR="${XDG_RUNTIME_DIR:-/run/user/$(id -u 2>/dev/null || echo 0)}"
# journalctl exits 1 when NO entries match (repo gotcha) - under pipefail that
# would kill the script mid-gate. `|| true` keeps wc's own output as the value.
_qs_errors=$(timeout 30 journalctl --user -q -u dms -u shutdown-overlay -u sev1-overlay --since "-1hour" --no-pager -p err 2>/dev/null | wc -l) || true
if [ "${_qs_errors:-0}" -eq 0 ]; then
  report_pass "Desktop - no errors in quickshell-family journal (last 1h)"
else
  report_warn "Desktop - ${_qs_errors} error line(s) in quickshell-family units (dms/shutdown-overlay/sev1-overlay) journal (last 1h)"
fi

# Desktop: polkit dialog render sanity (2026-08-18 adwaita/fusion switch was
# never eyeballed post-deploy - an unresolvable QT_STYLE_OVERRIDE=kvantum
# silently beat the fusion setting from 2026-04-28 until 2026-09-02 because
# nothing ever checked the DEPLOYED env). The polkit agent host is the DMS
# quickshell instance (QuickAuthDialog.qml, QQC2). Checks the historical
# crash class without needing a GUI: every Qt style env var the deployed HM
# sets must RESOLVE, and the QQC2 "module ... is not installed" abort
# signature (the 49-restart polkit crash-loop) must be absent from the
# DEPLOYED polkit host units' journal (dms.service, niri-flake-polkit.service).
_desktop_user=$(id -un)
_hm_vars="/etc/profiles/per-user/${_desktop_user}/etc/profile.d/hm-session-vars.sh"
_qt_plugins="/etc/profiles/per-user/${_desktop_user}/lib/qt-6/plugins"
_qt_qml="/etc/profiles/per-user/${_desktop_user}/lib/qt-6/qml"
_polkit_problems=""
if [ -f "$_hm_vars" ]; then
  # 1. QT_STYLE_OVERRIDE must be empty or name a real QStyle: fusion/windows
  #    are qtbase built-ins; anything else needs a styles/ plugin deployed.
  _style=$(sed -n 's/^export QT_STYLE_OVERRIDE="\([^"]*\)".*/\1/p' "$_hm_vars")
  if [ -n "$_style" ] &&
    [ "$_style" != "fusion" ] && [ "$_style" != "windows" ] && [ "$_style" != "base" ] &&
    ! ls "${_qt_plugins}"/styles/lib*"${_style}"*.so >/dev/null 2>&1; then
    _polkit_problems="${_polkit_problems} QT_STYLE_OVERRIDE='${_style}' does not resolve (no styles plugin deployed);"
  fi
  # 2. QT_QUICK_CONTROLS_STYLE, if set, must have its QQC2 style module
  #    (Basic/Fusion/Imagine/Material/Universal ship with qtdeclarative).
  _controls=$(sed -n 's/^export QT_QUICK_CONTROLS_STYLE="\([^"]*\)".*/\1/p' "$_hm_vars")
  if [ -n "$_controls" ]; then
    case "$_controls" in
    Basic | Fusion | Imagine | Material | Universal) ;;
    *)
      if [ ! -d "${_qt_qml}/QtQuick/Controls.2/${_controls}" ]; then
        _polkit_problems="${_polkit_problems} QT_QUICK_CONTROLS_STYLE='${_controls}' has no QML module;"
      fi
      ;;
    esac
  fi
else
  _polkit_problems=" hm-session-vars.sh not found;"
fi
# Deployed polkit host units ONLY: an abort there is the 2026-08-18/2026-10-03
# crash-loop class. 'module ... is not installed' lines from OTHER processes
# (manual/repro QML runs, e.g. the 2026-11-24 ~/.cache/polkit-fusion-repro
# harness that false-FAILed the gen-1028 smoke) are reported as a separate
# non-blocking WARN below - they are not deploy health.
_qqc_all_lines=$(journalctl --user --since "-24 hours" --grep 'is not installed' --no-pager --output short-iso 2>/dev/null | grep 'module' || true)
_qqc_unit_lines=$(journalctl --user -u dms.service -u niri-flake-polkit.service --since "-24 hours" --grep 'is not installed' --no-pager --output short-iso 2>/dev/null | grep 'module' || true)
_qqc_unit_count=$(printf '%s' "$_qqc_unit_lines" | grep -c . || true)
if [ "${_qqc_unit_count:-0}" -gt 0 ]; then
  _qqc_last=$(printf '%s' "$_qqc_unit_lines" | tail -1)
  _polkit_problems="${_polkit_problems} ${_qqc_unit_count} 'module ... is not installed' abort(s) in deployed polkit host units (dms.service, niri-flake-polkit.service) in the last 24h; newest: ${_qqc_last};"
fi
if [ -z "$_polkit_problems" ]; then
  report_pass "Desktop - polkit dialog render sanity (Qt style env resolvable, no QQC2 aborts in deployed polkit host units)"
else
  report_fail "Desktop - polkit render:${_polkit_problems}"
fi
_qqc_other_count=$(($(printf '%s' "$_qqc_all_lines" | grep -c . || true) - ${_qqc_unit_count:-0}))
if [ "${_qqc_other_count:-0}" -gt 0 ]; then
  _qqc_note=""
  if [ "${_qqc_unit_count:-0}" -eq 0 ]; then
    _qqc_note="; newest: $(printf '%s' "$_qqc_all_lines" | tail -1)"
  fi
  report_warn "Desktop - polkit render: ${_qqc_other_count} 'module ... is not installed' journal line(s) OUTSIDE deployed polkit host units in the last 24h (manual/repro QML runs - not deploy health)${_qqc_note}"
fi

# Desktop: polkit agent REGISTRATION. The block that stood here looked for an
# owner of the session-bus name org.freedesktop.PolicyKit1.AuthenticationAgent
# and could not pass: libpolkit-agent registers the agent's listener object on
# the agent's SYSTEM bus connection and takes no session-bus name, so no
# standard agent owns it (19 FAIL, 3 SKIP, 0 PASS in the retained deploy logs
# of 2026-11-23 to 2026-12-16, through a registered agent; finding and pkcheck
# A/B of 2026-12-17 in scripts/lib/polkit-agent.sh). The verdict is that lib,
# one implementation for this battery, deploy.sh's heal and the collector: the
# agent unit this host declares is active, or not. Session-aware: no graphical
# session → no agent is legitimate (SSH-only periods). The bus socket stays
# the gate for "is there a desktop session at all".
_polkit_uid=$(id -u)
if [ ! -S "/run/user/${_polkit_uid}/bus" ]; then
  report_skip "Desktop - polkit agent probe (no user session bus — no desktop session)"
else
  polkit_agent_state "/run/user/${_polkit_uid}"
  case "$POLKIT_AGENT_STATE" in
  owned)
    report_pass "Desktop - polkit agent registered (${POLKIT_AGENT_UNIT} active)"
    ;;
  no-session)
    report_skip "Desktop - polkit agent probe (no graphical session — agent legitimately absent)"
    ;;
  unowned)
    report_fail "Desktop - graphical session ACTIVE but the polkit agent is not running (${POLKIT_AGENT_DETAIL}) — GUI auth has no agent (deploy.sh's heal restarts polkit.service and the agent unit; a re-login does too)"
    ;;
  undeclared)
    report_warn "Desktop - no polkit agent declared (/etc/systemnix/polkit-agent-unit missing or empty), so the probe cannot rule"
    ;;
  *)
    report_warn "Desktop - polkit agent probe unreadable (${POLKIT_AGENT_DETAIL})"
    ;;
  esac
fi # polkit agent probe

# System pressure (PSI I/O + memory + zram combined zone) - shared,
# fixture-tested logic (scripts/lib/pressure-report.sh +
# scripts/test-post-deploy-pressure.sh). 2026-09-02 T07: the old inline
# check printed PASS "healthy" while memory PSI avg10 ran 48-77% (a live
# storm) - semantics now mirror the deploy.sh blocking gate and can never
# call a storm healthy.
systemnix_report_pressure

# --- §12 Mail Relay ---
echo ""
echo "=== Mail Relay ==="
if [ -e /etc/systemd/system/postfix.service ]; then
  if systemctl is-active --quiet postfix; then
    report_pass "Mail relay - postfix active"
  else
    report_fail "Mail relay - postfix not active (outbound mail broken; journalctl -u postfix -n 50)"
  fi

  # SMTP banner through the public socket (loopback-only null client).
  # shellcheck disable=SC2016 # $_relay_line must expand INSIDE the inner bash
  _relay_banner=$(timeout 5 bash -c 'exec 3<>/dev/tcp/127.0.0.1/25 && read -t 3 -r _relay_line <&3 && printf %s "$_relay_line"' 2>/dev/null || true)
  case "$_relay_banner" in
  220*) report_pass "Mail relay - SMTP banner answering (220 greeting)" ;;
  "") report_fail "Mail relay - no SMTP banner on 127.0.0.1:25 (relay down or not loopback-bound)" ;;
  *) report_fail "Mail relay - unexpected SMTP banner: $_relay_banner" ;;
  esac

  # Go-live gate: the placeholder credential defers every send. Expected
  # WARN (not FAIL) until the user pastes the real Resend key and verifies
  # larsartmann.cloud. Same pattern as the google-sync config check.
  # NOTE: the rendered SASL map is 0400 postfix:postfix under the 0700 root
  # sops render dir, so this user-run smoke can NEVER read it directly. A
  # direct read is a permanent false "missing" WARN (live 2026-09-06 deploy,
  # with the real key already rendered). Derive the verdict from the
  # collector textfile instead: it probes the rendered map via the
  # interpolated sops template path and fail-closes through scrape_errors.
  # A missing textfile is reported by the collector block below.
  _relay_prom=/var/lib/prometheus-node-exporter/textfile_collectors/mail-relay.prom
  if [ -f "$_relay_prom" ]; then
    _relay_ph="$(sed -n 's/^mail_relay_credential_placeholder //p' "$_relay_prom" | tail -n1)"
    _relay_scrape="$(sed -n 's/^mail_relay_scrape_errors //p' "$_relay_prom" | tail -n1)"
    if [ "$_relay_scrape" = "1" ]; then
      report_fail "Mail relay: collector last scrape failed (rendered SASL map or queue probe broken; journalctl -u mail-relay-metrics -n 20)"
    else
      case "$_relay_ph" in
      0) report_pass "Mail relay: real upstream credential rendered (collector verdict)" ;;
      1) report_warn "Mail relay: sops credential still the PLACEHOLDER (go-live: sops-edit platforms/nixos/secrets/mail-relay.yaml with the SOPS_AGE_KEY pattern, redeploy; larsartmann.cloud must be verified in Resend first)" ;;
      *) report_fail "Mail relay: collector textfile carries no credential verdict (stale or partial output)" ;;
      esac
    fi
  fi

  # Paperless consumes the relay via PAPERLESS_* settings. The nixpkgs
  # module renders services.paperless.settings as Environment= directives
  # in the DEPLOYED UNIT FILE (verified live 2026-09-05) - it never writes
  # a paperless.conf; the old grep of /var/lib/paperless/paperless.conf was
  # a permanent phantom-FAIL against a file nothing generates (and a stale
  # pre-pool dataDir). Gate on the deployed unit, not systemctl is-enabled
  # (the requiredBy rc=1 trap); grep follows the store symlink.
  if [ -e /etc/systemd/system/paperless-web.service ]; then
    if grep -qE '^Environment="?PAPERLESS_EMAIL_HOST=' /etc/systemd/system/paperless-web.service; then
      report_pass "Paperless - mail wiring rendered into paperless-web.service (PAPERLESS_EMAIL_HOST set)"
    else
      report_fail "Paperless - PAPERLESS_EMAIL_HOST missing from deployed unit despite relay enabled (relay-gated settings block broke)"
    fi
  else
    report_skip "Paperless - not deployed (mail wiring check skipped)"
  fi

  if [ -e /etc/systemd/system/mail-relay-metrics.timer ]; then
    if [ -f /var/lib/prometheus-node-exporter/textfile_collectors/mail-relay.prom ]; then
      report_pass "Mail relay - queue/credential collector writing textfile"
    else
      report_fail "Mail relay - collector textfile missing (mail-relay-metrics unit failing; queue depth unmonitored)"
    fi
  else
    report_skip "Mail relay - metrics collector not deployed"
  fi
else
  report_skip "Mail relay - postfix not deployed (enable services.mail-relay)"
fi

# --- §13 Pool drive SMART collector ---
# deploy.sh restarts pool-smart-metrics post-switch; the textfile must carry
# the aggregate flags (Gatus "Pool Drives *" checks + SigNoz pool-storage
# dashboard read them). A stale/absent prom means the unit failed (caps, SAT)
# - fail loudly, never a phantom green.
echo ""
echo "=== Pool Drives SMART ==="
if systemctl cat pool-smart-metrics.service >/dev/null 2>&1; then
  _psm_prom=/var/lib/prometheus-node-exporter/textfile_collectors/pool-smart.prom
  if [ -f "$_psm_prom" ]; then
    if grep -q '^pool_smart_all_healthy 1$' "$_psm_prom" &&
      grep -q '^pool_smart_scrape_errors 0$' "$_psm_prom" &&
      grep -q '^pool_smart_media_flag 0$' "$_psm_prom"; then
      report_pass "Pool drives - SMART collector healthy (all_healthy=1, no scrape errors, media counters zero)"
    else
      report_fail "Pool drives - SMART flags degraded in $_psm_prom: $(grep -E '^pool_smart_(all_healthy|scrape_errors|media_flag|temp_over) ' "$_psm_prom" | tr '\n' ' ') - check journalctl -u pool-smart-metrics, then sudo bash scripts/hdd-vibration-check.sh"
    fi
  else
    report_fail "Pool drives - collector textfile missing (pool-smart-metrics unit failing; pool drive health unmonitored)"
  fi
else
  report_skip "Pool drives - SMART collector not deployed (enable services.pool-smart-metrics)"
fi

# --- §13 Projects Samsung subvol (2026-10-28 migration; mount-conditional) ---
# Fail-loud by design: a deployed-but-unmounted projects mount means the
# Samsung is detached or prepare never ran — every writer unit is down by
# their RequiresMountsFor (never shadow-writing), and this smoke says so.
# Fresh=0 in the collector prom is EXPECTED until the first 23:10 send
# post-cutover (WARN, not FAIL — the gatus check owns steady-state paging).
echo ""
echo "=== Projects Subvol ==="
if systemctl cat home-lars-projects.mount >/dev/null 2>&1; then
  if findmnt -n /home/lars/projects >/dev/null 2>&1; then
    _pj_uuid=$(findmnt -no UUID /home/lars/projects)
    _hot_uuid=$(findmnt -no UUID /mnt/hot 2>/dev/null || true)
    if [ -n "$_pj_uuid" ] && [ "$_pj_uuid" = "$_hot_uuid" ]; then
      report_pass "Projects subvol - mounted from the Samsung (fs uuid ${_pj_uuid}, $(findmnt -no SOURCE /home/lars/projects))"
    else
      report_fail "Projects subvol - mount fs uuid '${_pj_uuid:-none}' != Samsung /mnt/hot '${_hot_uuid:-none}' (wrong universe; the QLC shadow would be live data)"
    fi
    if systemctl is-enabled --quiet btrbk-projects.timer 2>/dev/null; then
      report_pass "Projects subvol - btrbk-projects timer enabled (23:10 ladder)"
    else
      report_fail "Projects subvol - btrbk-projects.timer not enabled (nightly send leg dead)"
    fi
    _pj_prom=/var/lib/prometheus-node-exporter/textfile_collectors/projects_subvol_backup.prom
    if grep -q '^projects_subvol_backup_scrape_errors 0$' "$_pj_prom" 2>/dev/null; then
      if grep -q '^projects_subvol_backup_fresh 1$' "$_pj_prom" 2>/dev/null; then
        report_pass "Projects subvol - backup freshness metric green"
      elif grep -q '^projects_subvol_backup_incomplete_receives [1-9]' "$_pj_prom" 2>/dev/null; then
        report_pass "Projects subvol - receive in flight (fresh=0 is honest until it completes; gatus pages if it stalls)"
      else
        _pj_age=$(sed -n 's/^projects_subvol_backup_last_age_seconds //p' "$_pj_prom" 2>/dev/null)
        report_warn "Projects subvol - no completed pool receive inside 36h (newest is ${_pj_age:-?}s old; journalctl -u btrbk-projects and -u projects-subvol-backup-metrics — gatus owns steady-state paging)"
      fi
    else
      report_fail "Projects subvol - collector textfile missing/degraded ($_pj_prom; check journalctl -u projects-subvol-backup-metrics — absent the first 5min post-switch, re-run then)"
    fi
  else
    report_fail "Projects subvol - mount unit deployed but /home/lars/projects NOT mounted (Samsung detached or prepare not run; writer units fail loud by RequiresMountsFor — never shadow-write)"
  fi
else
  report_skip "Projects subvol - mount not deployed (pre-migration)"
fi

# --- §14 Crush config (phase 2: crushrc + agent context, all HM-managed) ---
# The crushrc is executed at EVERY crush start; a bad statement aborts the
# whole config load. This smoke proves the deployed surface is the HM one
# (store symlinks, generated header) and that it still LOADS (isolated
# crush models) with model IDENTITY asserted (the 2026-08-31 lesson: never
# trust a reply/model list without knowing which entity served it).
echo ""
echo "=== Crush Config ==="
CRUSH_RC="${XDG_CONFIG_HOME:-$HOME/.config}/crush/crushrc"
if [ -e "$CRUSH_RC" ]; then
  # 1. The deployed config IS the HM one: store symlink, generated header.
  if [ -L "$CRUSH_RC" ] && [[ $(readlink "$CRUSH_RC") == /nix/store/* ]]; then
    report_pass "Crush - crushrc is a store symlink (HM-managed)"
  else
    report_fail "Crush - crushrc is NOT a store symlink (hand-edited or foreign install; HM activation is being shadowed)"
  fi

  if grep -q '^# Generated by programs.crush-config' "$CRUSH_RC"; then
    report_pass "Crush - crushrc carries the generated header"
  else
    report_fail "Crush - generated header missing from crushrc (stale or foreign rc)"
  fi

  # 2. Phase 2: the agent context (AGENTS.md + references/) is installed by
  # the module - store symlinks like the rc. A missing/real-file AGENTS.md
  # means the module install is not deployed (sessions silently lose the
  # global guidelines) or a tracked dotfiles-repo copy is shadowing HM.
  if [ -L "${XDG_CONFIG_HOME:-$HOME/.config}/crush/AGENTS.md" ] &&
    [[ $(readlink "${XDG_CONFIG_HOME:-$HOME/.config}/crush/AGENTS.md") == /nix/store/* ]]; then
    report_pass "Crush - AGENTS.md installed from the repo (store symlink)"
  else
    report_fail "Crush - AGENTS.md is not a store symlink (phase-2 module install missing or shadowed by the old dotfiles copy)"
  fi

  if [ -d "${XDG_CONFIG_HOME:-$HOME/.config}/crush/references" ] &&
    [ -L "${XDG_CONFIG_HOME:-$HOME/.config}/crush/references/architecture.md" ]; then
    report_pass "Crush - references/ installed from the repo (store symlinks)"
  else
    report_fail "Crush - references/ not installed as store symlinks (phase-2 module install missing)"
  fi

  # 3. Isolated load + model identity (crushrc statement errors abort the
  # ENTIRE config load - all providers/LSPs/MCPs vanish).
  smoke_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
  # --expect-live, not --expect-model: the catalog lists a disabled
  # provider's models too, so the old assertion passed with zai disabled
  # (found 2026-11-27). glm-5.4 joined the catalog with catwalk #794
  # (2026-12-01; delivered by the provider cache, crush v0.104.0 embeds
  # v3.4.6 without it), so its listing no longer proves the declaration
  # either: it only proves the model exists for zai, which keeps a lost
  # declaration (slot falls back to glm-5.2) visible.
  if bash "$smoke_dir/crush-rc-test.sh" --expect-live zai --expect-live gemini --expect-model zai/glm-5.4 >/tmp/.smoke-crush-rc.log 2>&1; then
    report_pass "Crush - isolated rc load OK, zai + gemini configured, glm-5.4 listed"
  else
    report_fail "Crush - isolated rc load FAILED (see /tmp/.smoke-crush-rc.log tail: $(tail -3 /tmp/.smoke-crush-rc.log | tr '\n' ' '))"
  fi

  # 4. The real interpreter and the wire. crush-rc-test.sh proves the rc
  # LOADS; these two prove what it DOES: the embedded-shell key and
  # version-gate matrix (42 checks), and the request glm-5.3-flash sends
  # from the large slot (thinking enabled, effort max: the catalog gives
  # that model reasoning levels). Both run against a scratch config and a
  # loopback mock; nothing reaches a provider. They live in crush-config
  # (one source for every consumer), so they run only when a checkout is
  # at hand: $CRUSH_CONFIG_SRC, the sibling of this repo (a run from a
  # checkout), or the fleet checkout under $HOME/projects. The battery runs
  # from the store on a deploy, where "the sibling of this repo" resolves
  # to /nix/store/crush-config: with that as the only default the leg
  # printed its SKIP on every deploy from its birth on 2026-12-13 until the
  # 20:26 status report of that day read the deploy logs.
  crush_config_src="${CRUSH_CONFIG_SRC:-}"
  if [[ -z $crush_config_src ]]; then
    for _crush_config_cand in "$(cd "$smoke_dir/.." && pwd)/../crush-config" "${PROJECTS_DIR:-$HOME/projects}/crush-config"; do
      if [[ -x $_crush_config_cand/scripts/crush-rc-live-test.sh ]]; then
        crush_config_src="$_crush_config_cand"
        break
      fi
    done
    crush_config_src="${crush_config_src:-$(cd "$smoke_dir/.." && pwd)/../crush-config}"
  fi
  if [[ -x $crush_config_src/scripts/crush-rc-live-test.sh ]]; then
    if bash "$crush_config_src/scripts/crush-rc-live-test.sh" "$CRUSH_RC" >/tmp/.smoke-crush-live.log 2>&1; then
      report_pass "Crush - live rc matrix OK: $(tail -1 /tmp/.smoke-crush-live.log)"
    else
      report_fail "Crush - live rc matrix FAILED (see /tmp/.smoke-crush-live.log tail: $(tail -3 /tmp/.smoke-crush-live.log | tr '\n' ' '))"
    fi
    if bash "$crush_config_src/scripts/crush-wire-capture.sh" --rc "$CRUSH_RC" --model zai/glm-5.3-flash --expect-thinking enabled --expect-effort max >/tmp/.smoke-crush-wire.log 2>&1; then
      report_pass "Crush - wire: glm-5.3-flash sends thinking enabled at effort max"
    else
      report_fail "Crush - wire capture missed its expectation (see /tmp/.smoke-crush-wire.log tail: $(tail -3 /tmp/.smoke-crush-wire.log | tr '\n' ' '))"
    fi
  else
    report_skip "Crush - live rc matrix and wire capture (no crush-config checkout at $crush_config_src)"
  fi

  # 5. Every crush model record that declares reasoning levels over a brain
  # (the llama-chat thinking lens) names levels the brain's chat template
  # accepts (2026-12-13). Sourced lib (scripts/lib/llama-chat-catalogue.sh),
  # fixture-pinned by legs 10 to 27 of the llama-chat-catalogue-selftest.
  # Reads the deployed rc and the file the running unit's preset names; it
  # touches no endpoint, so it cannot wake the brain.
  check_llama_chat_thinking_levels
else
  report_skip "Crush - no crushrc deployed (programs.crush-config not enabled)"
fi

# --- §15 Architecture Catalog (catalog.<domain>) ---
# Enable-gated on the sync unit file. Until the owner completes the Forgejo
# setup (scripts/setup-forgejo.sh in the hub repo + sops token paste) there
# is NO dist generation: WARN, never FAIL (pre-go-live by design — the Gatus
# checks carry the standing red signal). Once current/ exists: prove the full
# serving path (dnsblockd TLS + caddy + static root + LAN bypass) and the
# freshness stamp.
echo ""
echo "=== Architecture Catalog ==="
if systemctl cat architecture-catalog-sync.service >/dev/null 2>&1; then
  _cat_root=/var/lib/architecture-catalog/current
  if [ -f "$_cat_root/index.html" ]; then
    check "Architecture Catalog (HTTPS)" "https://catalog.$DOMAIN/" "200" "" 2>/dev/null || true
    if grep -q '<title>LarsArtmann Architecture Catalog' "$_cat_root/index.html"; then
      report_pass "Architecture Catalog - served index carries the EventCatalog title marker"
    else
      report_fail "Architecture Catalog - served index.html lacks the EventCatalog title marker (dist branch content drift — probe which entity served it: curl -sk https://catalog.$DOMAIN/ | head -20)"
    fi
    _acm_prom=/var/lib/prometheus-node-exporter/textfile_collectors/architecture-catalog.prom
    if [ -f "$_acm_prom" ]; then
      if grep -q '^architecture_catalog_scrape_errors 0$' "$_acm_prom" &&
        grep -q '^architecture_catalog_fresh 1$' "$_acm_prom"; then
        report_pass "Architecture Catalog - freshness collector healthy (fresh=1, no scrape errors)"
      else
        # Name the stale leg instead of offering both. Every successful sync
        # writes a generation named for its own start time (YYYYMMDD-HHMMSSmmm,
        # local time), so a generation under 3h old proves the sync leg (hourly
        # timer) and leaves the hub CI build as the stale one. The sync journal
        # was green through the 2026-11-03 (6 days) and 2026-12-09 (19 days)
        # outages; the CI leg is read with the hub repo's scripts/ci-log.sh.
        _cat_gen_dir=${_cat_root%/*}/generations
        _cat_newest=$(find "$_cat_gen_dir" -mindepth 1 -maxdepth 1 -printf '%f\n' 2>/dev/null | sort | tail -1) || _cat_newest=""
        _cat_leg="sync leg unproven (no serving generation readable under $_cat_gen_dir) - check journalctl -u architecture-catalog-sync, then the hub CI"
        if [ -n "$_cat_newest" ] &&
          _cat_gen_epoch=$(date -d "${_cat_newest:0:8} ${_cat_newest:9:2}:${_cat_newest:11:2}:${_cat_newest:13:2}" +%s 2>/dev/null); then
          _cat_gen_age=$((($(date +%s) - _cat_gen_epoch) / 3600))
          if [ "$_cat_gen_age" -lt 3 ]; then
            _cat_leg="sync leg green (generation $_cat_newest is under 3h old), so the hub CI build is the stale one - read it with scripts/ci-log.sh --list, then --why <run>, in the eventcatalog-hub checkout"
          else
            _cat_leg="sync leg stale too (newest generation $_cat_newest is ${_cat_gen_age}h old; the timer is hourly) - check journalctl -u architecture-catalog-sync first, then the hub CI with scripts/ci-log.sh"
          fi
        fi
        report_warn "Architecture Catalog - freshness flags degraded in $_acm_prom: $(grep -E '^architecture_catalog_(fresh|stamp_age|scrape_errors)' "$_acm_prom" | tr '\n' ' ') - $_cat_leg"
      fi
    else
      report_warn "Architecture Catalog - collector textfile missing (first run pending; timer fires within 5 min)"
    fi
  else
    report_warn "Architecture Catalog - no dist generation yet (pre-go-live: run scripts/setup-forgejo.sh in the eventcatalog-hub repo + paste the sync token; the Gatus checks stay red until then by design)"
  fi
else
  report_skip "Architecture Catalog - not deployed (enable services.architecture-catalog)"
fi

# --- §15b Knowledge Graph (knowledge.<domain>) ---
# Static Layer 2 vHost served straight from the Nix store path of the site
# derivation: no unit, no sync, no freshness collector. Staleness equals the
# flake lock rev, so the only thing to prove is the serving path (DNS +
# Caddy file_server + the baked title marker). Gated on DNS because the
# module carries no unit file to gate on.
echo ""
echo "=== Knowledge Graph ==="
if getent hosts "knowledge.$DOMAIN" >/dev/null 2>&1; then
  if curl -s --compressed --max-time 10 "https://knowledge.$DOMAIN/" 2>/dev/null | grep -q '<title>Knowledge Graph</title>'; then
    report_pass "Knowledge Graph - served index carries the Knowledge Graph title marker"
  else
    report_fail "Knowledge Graph - served index lacks the title marker (probe which path served it: curl -sk https://knowledge.$DOMAIN/ | head -20)"
  fi
else
  report_skip "Knowledge Graph - not deployed (enable services.knowledge-graph)"
fi

# --- §16 Offsite Borg (dormant until go-live; services.offsite-borg) ---
# The units only exist once the owner flips enable; gate on the deployed
# unit file. Verifies the wiring surfaces the monitoring chain rides: the
# go-live tripwire, the .last_success freshness marker (cv-backup
# silent-no-op class), the borg-env sops override, the ioTier.background
# IO tier (best-effort/6 grep on the deployed unit — nixpkgs' idle class
# starves on this box), and the backup-coordination row landing in the
# textfile (backup_ever_succeeded distinguishes never-worked from stale). The PLACEHOLDER verdict itself is
# deliberately NOT re-derived here: the rendered borg-env is root-only 0400
# under the 0700 sops dir (mail-relay lesson - a user-run probe cannot read
# it), and a user-run tripwire execution would exit 0 on the unreadable
# grep, phantom-greening the exact check it exists for. The root-run
# tripwire inside the unit owns that verdict (fails the job with the
# checklist pointer; OnFailure pages).
echo ""
echo "=== Offsite Borg ==="
ob_post_deploy /etc/systemd/system/borgbackup-job-hetzner.service /var/lib/prometheus-node-exporter/textfile_collectors/backups.prom

# --- §17 Runtime memory throttle sweep (memory.events `high` counters) ---
# The eval gate (memory-watermark-audit.nix) kills the High<<Max CONFIG
# shape for NEW units; this leg is the runtime net over DEPLOYED units —
# the kernel counts every reclaim pass under MemoryHigh in `high`
# (llama-chat 2026-10-08: 46k events while active (running), silent, green).
# First live run 2026-10-09: TEN units throttling, worst
# mr-sync-dashboard 149k / inboxclean-web 136k / clickhouse 94k — the
# "throttle non-stop and never know" class the sweep exists for (coherent
# High/Max pairs, so invisible to the eval audit — budget triage queued on
# docs/todo/monitoring.md). WARN-only advisory: counters reset on restart
# (restarted units read 0 by construction) and a pre-existing throttle is
# not this deploy's regression.
echo ""
echo "=== §17 Runtime memory throttle sweep ==="
systemnix_memory_throttle_sweep

echo "=== §18 Service sanity (CPU + journal-rate, the DiscordSync hotloop class) ==="
systemnix_service_sanity_sweep

# --- §19 Storage history restic (restic-backups-storage-history) ---
# Pre-deploy §14's runtime counterpart. Unlike offsite-borg this ships
# ENABLED in the config (no enable gate), so a MISSING deployed unit is a
# FAIL, not a skip — enabled+absent means the switch did not carry it (the
# §16 enable-blind-SKIP bug class). Live freshness is read from the
# world-readable backups.prom (backup_ever_succeeded distinguishes
# never-worked from stale): the repo + .last_success marker are root-only
# 0700 (mail-relay lesson — a user-run probe cannot read them), and on the
# LANDING deploy the first 04:20 window may not have elapsed yet, so
# never-worked grades WARN with the re-check pointer, not FAIL.
echo ""
echo "=== §19 Storage history (restic-storage-history) ==="
# Paths are env-overridable with host defaults so the fixture harness
# (scripts/test-storage-history-smoke.sh) drives the REAL lib, not a copy.
STH_UNIT="${STH_UNIT:-/etc/systemd/system/restic-backups-storage-history.service}"
STH_TIMER="${STH_TIMER:-/etc/systemd/system/restic-backups-storage-history.timer}"
STH_PROM="${STH_PROM:-/var/lib/prometheus-node-exporter/textfile_collectors/backups.prom}"
sh_post_deploy "$STH_UNIT" "$STH_TIMER" "$STH_PROM"

# --- §20 Kith CRM OIDC readiness (the silent passkey-degrade class) ---
# 2026-10-10→10-12: crm-server's one-shot OIDC discovery degraded to
# passkey-only on every boot/deploy DNS race and NOTHING caught it — the
# deploy smoke checked liveness (200 = "fixed", report §d.4) while the
# headline feature stayed off. crm.nix now gates starts on local DNS; a
# remaining "disabled" line after that gate means Pocket ID itself failed
# discovery (true positive, not a race). Since 2026-10-17 (-passkeys=false)
# there is NO passkey fallback: a failed discovery is BOOT-FATAL, so the
# realistic bad state is a missing line + restart-looping unit (WARN below
# → check the journal tail). The LAST oidc line since boot is the verdict:
# enabled → PASS, disabled → FAIL (restart hint; legacy binaries only), no
# line with OIDC flags deployed → WARN, OIDC not provisioned → SKIP.
echo ""
echo "=== §20 Kith CRM OIDC readiness (crm-server) ==="
# The unit path is env-overridable so the fixture harness
# (scripts/test-crm-oidc-smoke.sh) drives the REAL lib, not a copy.
CRM_UNIT_FILE="${CRM_UNIT_FILE:-/etc/systemd/system/crm-server.service}"
crm_oidc_smoke "$CRM_UNIT_FILE"

# --- §22 dnsblockd CA parity: the trust anchor vs the CA the proxy serves ---
# Same-CA-in-two-places, enforced by nothing until 2026-10-28: the PEM inlined
# into security.pki.certificates and the sops secret the block-page proxy
# terminates with. A one-sided rotation silently breaks browser trust and the
# ADR-0018 scoped filter-proxy that depends on it. Logic lives in the sourced
# lib so the fixture harness drives the REAL verdicts (see
# scripts/test-ca-parity-smoke.sh + the dnsblockd-ca-parity-selftest check).
echo ""
echo "=== §22 dnsblockd CA parity (trust anchor vs served CA) ==="
dnsblockd_ca_parity_smoke

# --- §23 dnsblockd scoped filter proxy (ADR-0018) contract ---
# Four proxy keys changed 2026-10-08 (proxy_tls_passthrough,
# proxy_inject_strip_csp added; proxy_filter_domains deliberately absent so
# the "scoped lie" stays OFF) and no deploy check ever looked at them: the
# feature's whole blast radius is DNS answers for opted-in domains, so a
# render regression is invisible until a device cannot reach a filtered site.
# Read-only probe of the RENDERED config the running unit was started with
# (never the module source — the source can be right while the deploy is old).
# Env override FILTER_PROXY_CONFIG drives a fixture.
echo ""
echo "=== §23 dnsblockd filter-proxy contract (ADR-0018) ==="
_fp_cfg="${FILTER_PROXY_CONFIG:-}"
if [ -z "$_fp_cfg" ]; then
  _fp_exec="$(systemctl show -p ExecStart --value dnsblockd 2>/dev/null || true)"
  # The value is the structured form
  # "{ path=… ; argv[]=… serve -c /nix/store/<hash>-dnsblockd-config.yaml ; … }",
  # so take the token after "-c " and stop at the field separator.
  _fp_cfg="$(printf '%s\n' "$_fp_exec" | sed -n 's/.* -c \([^ ;]*\).*/\1/p' | head -1)"
fi
if [ -z "$_fp_cfg" ] || [ ! -r "$_fp_cfg" ]; then
  report_skip "dnsblockd filter-proxy - rendered config unreadable (${_fp_cfg:-no ExecStart path})"
else
  _fp_missing=""
  for _k in proxy_enabled proxy_tls_passthrough proxy_inject_strip_csp; do
    grep -q "\"$_k\"" "$_fp_cfg" || _fp_missing="$_fp_missing $_k"
  done
  if [ -n "$_fp_missing" ]; then
    report_fail "dnsblockd filter-proxy - rendered config lost${_fp_missing} (the 2026-10-08 wiring regressed; a filtered domain would fall back to whatever the old render did)"
  elif grep -q '"proxy_filter_domains"' "$_fp_cfg"; then
    report_warn "dnsblockd filter-proxy - proxy_filter_domains is RENDERED: the scoped lie is armed for those domains (owner opt-in feature — expected only when deliberately enabled)"
  elif ! systemctl is-active --quiet dnsblockd 2>/dev/null; then
    report_fail "dnsblockd filter-proxy - config carries the proxy keys but the unit is NOT active"
  else
    report_pass "dnsblockd filter-proxy - 3 proxy keys rendered, no filter domains armed, unit active"
  fi
fi

# Gateway-mode (ADR-0011) legs on the same rendered config: the lie must
# point at the address the block-page/splice listener answers on, and the
# DoH bypass preset must ride every armed render (a render without it
# silently lets configured devices route encrypted DNS around the capture).
# The PASS line deliberately surfaces that household capture is LIVE — the
# runtime off-switch (POST /api/gateway/off, drains; hard-off kills) is the
# documented disarm drill (docs/services/dnsblockd.md gateway section).
if [ -n "$_fp_cfg" ] && [ -r "$_fp_cfg" ] && grep -q '"gateway_enabled"' "$_fp_cfg"; then
  _gw_ipv4="$(sed -n 's/^ *"gateway_ipv4": *"\([^"]*\)".*/\1/p' "$_fp_cfg" | head -1)"
  _gw_block="$(sed -n 's/^ *"dns_block_ip": *"\([^"]*\)".*/\1/p' "$_fp_cfg" | head -1)"
  if [ -n "$_gw_ipv4" ] && [ "$_gw_ipv4" != "$_gw_block" ]; then
    report_fail "dnsblockd gateway - lie address $_gw_ipv4 != block page $_gw_block (the splice listener answers only on the block IP; the lie would land where nothing listens)"
  elif ! grep -q '"gateway_block_external_doh"' "$_fp_cfg"; then
    report_warn "dnsblockd gateway - armed WITHOUT the external-DoH bypass preset (devices can route encrypted DNS around the capture)"
  elif ! systemctl is-active --quiet dnsblockd 2>/dev/null; then
    report_fail "dnsblockd gateway - config arms the lie but the unit is NOT active"
  else
    report_pass "dnsblockd gateway - armed on ${_gw_ipv4:-?}, DoH preset on, unit active (household capture LIVE — off-switch: POST /api/gateway/off)"
  fi
fi

# --- §24 every ENABLED unit renders a start command ---
# The 2026-10-28 dns-blocker defect (`systemd = { …resolver units… } //
# (lib.mkIf cfg.allowlistBackup.enable { … })`) left an ENABLED
# dnsblockd.service with NO ExecStart on evo-x2 and no unit at all on
# rpi3-dns, while eval and every build stayed green, because `//` is shallow
# and a mkIf operand makes the whole attribute conditional. Nothing in the
# smoke battery read the RENDERED unit files, so the only tripwire was a
# parallel session's readiness gate. This section is that tripwire: it walks
# the generation's own wants graph (the is-enabled truth, not file presence —
# NixOS writes unit files for disabled modules too) and requires an
# ExecStart= in every enabled service unit.
#
# Deliberate exceptions: a unit whose file resolves to /dev/null is MASKED
# (wireplumber / network-local-commands under niri) and is counted, not
# failed. Description= is deliberately NOT asserted: five enabled units from
# upstream modules carry none (mandb, prometheus-node-exporter,
# taskchampion-sync-server, netbird-evox2-login, linger-users), so asserting
# it would fire on every deploy for reasons unrelated to this class.
echo ""
echo "=== §24 enabled units render a start command ==="
_un_root="/run/current-system/etc/systemd/system"
if [ ! -d "$_un_root" ]; then
  report_skip "unit-shape - no rendered systemd tree at $_un_root"
else
  _un_enabled=0
  _un_masked=0
  _un_broken=""
  # Both wants-dir shapes: target-owned (*.wants/x.service) and unit-owned
  # (x.service.wants/y.service). Env override UNIT_SHAPE_ROOT drives a fixture.
  while IFS= read -r _un_link; do
    _un_name="$(basename "$_un_link")"
    case "$_un_name" in
    *.service) ;;
    *) continue ;;
    esac
    _un_file="$(readlink -f "$_un_link" 2>/dev/null || true)"
    if [ -z "$_un_file" ] || [ ! -r "$_un_file" ]; then
      _un_broken="$_un_broken ${_un_name}(dangling)"
      continue
    fi
    if [ "$_un_file" = "/dev/null" ]; then
      _un_masked=$((_un_masked + 1))
      continue
    fi
    _un_enabled=$((_un_enabled + 1))
    grep -q '^ExecStart=' "$_un_file" || _un_broken="$_un_broken ${_un_name}"
  done <<EOF_UNITS
$(ls "${UNIT_SHAPE_ROOT:-$_un_root}"/*.wants/*.service "${UNIT_SHAPE_ROOT:-$_un_root}"/*/*.wants/*.service 2>/dev/null || true)
EOF_UNITS

  if [ -n "$_un_broken" ]; then
    report_fail "unit-shape - enabled unit(s) with no start command:${_un_broken} (a shallow // merge that swallowed the unconditional half renders like this)"
  elif [ "$_un_enabled" -eq 0 ]; then
    report_skip "unit-shape - no enabled service units found under $_un_root (enumeration broken?)"
  else
    report_pass "unit-shape - $_un_enabled enabled service unit(s) all render ExecStart ($_un_masked masked)"
  fi
  unset _un_root _un_link _un_name _un_file _un_broken _un_enabled _un_masked
fi

# --- §24 cvagent (scan freshness, dashboard liveness, mesh export) ---
# 2026-11-15 CV health check: the dashboard's per-request read-scan made
# renders 17-44s, flapped /health 503 via the engines-check 5s deadline, and
# logged 8.6M MemoryHigh trips in 44h — while this battery never looked at
# cvagent at all. The leg closes the blind spot: dashboard unit liveness, a
# fresh clean scan (daily 05:53 timer + 10m jitter, ~100min runtime), the
# mesh export line's target freshness, and a loopback /health answer. Port
# comes from the eval-truth manifest (degrade contract: absent manifest =
# registry-constant fallback, never a FAIL).
echo ""
echo "=== §24 cvagent (scan freshness, dashboard liveness, mesh export) ==="
_cv_port="$(python3 -c 'import json;print(json.load(open("/etc/systemnix/integration-manifest.json"))["ports"]["cvagent-dashboard"])' 2>/dev/null || echo "8787")"

if systemctl is-active --quiet cvagent.service 2>/dev/null; then
  report_pass "cvagent - dashboard unit active"
else
  report_fail "cvagent - dashboard unit not active (journalctl -u cvagent -n 50)"
fi

# Scan freshness: the combined scan+mesh unit must have converged once in
# the last 26h (the timer window plus the ~100min runtime budget).
# Both reads of the scan's journal end in `|| true`: journalctl exits 1
# when its --grep matches nothing (systemd 262), and under errexit and
# pipefail that status ended this battery at the next line. Six deploys,
# 2026-12-15 08:45 to 23:05, printed "cvagent - dashboard unit active" and
# then nothing: no §25 to §29, no summary, and a FAIL that was written to
# be seen ("no done line in 26h") never printed. A read that may be empty
# is guarded; the verdict below says what the emptiness means.
_cv_scan_done="$(journalctl -u cvagent-scan.service --since '-26 hours' --grep 'done: scanned=' -o cat 2>/dev/null | tail -n1 || true)"
if [ -n "$_cv_scan_done" ]; then
  _cv_failed="$(printf '%s' "$_cv_scan_done" | sed -n 's/.*failed=\([0-9]*\).*/\1/p')"
  _cv_scanned="$(printf '%s' "$_cv_scan_done" | sed -n 's/.*scanned=\([0-9]*\).*/\1/p')"
  if [ "${_cv_scanned:-0}" -eq 0 ]; then
    report_warn "cvagent scan - last run scanned=0 repositories (discovery empty or search paths broken)"
  elif [ "${_cv_failed:-1}" -gt 0 ]; then
    report_warn "cvagent scan - last run had per-repo failures ($_cv_scan_done; the WARN lines above it name them)"
  else
    report_pass "cvagent scan - fresh clean run ($_cv_scan_done)"
  fi
else
  # The last ERROR line of the scan says why (2026-12-20: every
  # repository scan failed on an AI extractor without quota, and the bare
  # FAIL sent the reader to the journal). Guarded like the read above.
  _cv_scan_error="$(journalctl -u cvagent-scan.service --since '-26 hours' --grep 'ERROR:' -o cat 2>/dev/null | tail -n1 || true)"
  report_fail "cvagent scan - no 'done: scanned=' line in 26h (nightly never converged${_cv_scan_error:+ - last ERROR line of the scan: ${_cv_scan_error:0:240}}; journalctl -u cvagent-scan.service --since '-26 hours' | tail -50)"
fi

# Mesh export: the export line names the CV checkout; some artifact under
# it must be younger than the same 26h window.
_cv_mesh_dir="$(journalctl -u cvagent-scan.service --since '-26 hours' --grep 'exported variant patch' -o cat 2>/dev/null | tail -n1 | sed -n 's/.*to //p' || true)"
if [ -n "$_cv_mesh_dir" ] && [ -d "$_cv_mesh_dir" ]; then
  if [ -n "$(find "$_cv_mesh_dir" -type f -mmin '-1560' -print -quit 2>/dev/null)" ]; then
    report_pass "cvagent mesh export - artifacts fresh under $_cv_mesh_dir"
  else
    report_warn "cvagent mesh export - target exists but nothing younger than 26h ($_cv_mesh_dir)"
  fi
else
  report_warn "cvagent mesh export - no export line in 26h or target dir missing (${_cv_mesh_dir:-none}; is mesh.runWithScan on?)"
fi

# Dashboard loopback answer: /health must answer 200 (warn bodies stay 200
# per the go-health mapping; a 503 = the engines-check fail flap class).
# The port rides an env var so the single-quoted inner bash sees it (the
# §12 banner idiom with a dynamic port).
# shellcheck disable=SC2016 # $_cv_p must expand INSIDE the inner bash
_cv_health_code="$(timeout 8 env _cv_p="$_cv_port" bash -c 'exec 3<>"/dev/tcp/127.0.0.1/$_cv_p" && printf "GET /health HTTP/1.1\r\nHost: localhost\r\nConnection: close\r\n\r\n" >&3 && head -n1 <&3' 2>/dev/null | tr -d '\r' || true)"
case "$_cv_health_code" in
*" 200"*) report_pass "cvagent dashboard - /health answers 200 on loopback :$_cv_port" ;;
"") report_fail "cvagent dashboard - no HTTP answer on 127.0.0.1:$_cv_port (unit active but dark)" ;;
*) report_fail "cvagent dashboard - /health unexpected answer: $_cv_health_code" ;;
esac

# Dead-letter sentinel: the CRM-mirror health signal also rides the
# cv-server journal line (the X-API-Key-gated endpoint is agent-unreadable
# by design, the journal line carries the same signal).
if journalctl -u cv-server.service --since '-26 hours' --grep 'dead-letter' -o cat 2>/dev/null | grep -q .; then
  report_warn "cv-server - dead-letter lines in 26h (CRM mirror dropped writes; journalctl -u cv-server.service --since '-26 hours' | grep -i dead-letter)"
else
  report_pass "cv-server - no dead-letter lines in 26h (CRM mirror clean)"
fi
unset _cv_port _cv_scan_done _cv_failed _cv_scanned _cv_mesh_dir _cv_health_code

# --- §25 Takeout Immich key converger + dedup preflight ---
# 2026-11-17: the Immich keys are machine-minted by the root converger
# immich-api-key-provision (services.immich.apiKeys.*) — but nothing in this
# battery asserted its output, so a converger that stopped converging (DB
# restore, schema drift, a dead postgres) would surface only when an import
# script failed mid-run. The leg asserts the takeout-import consumer end-to-end:
# rendered env file (0400, non-empty, key line present), the api_key DB row
# with its declared permission count, the convergence journal markers (a fresh
# "minted" line = key minted this deploy), and the takeout-dedup balance
# --preflight gate per registry staging root (the honest "nothing to import
# yet" check). DB probes need postgres peer-auth via sudo+setpriv; without
# working sudo they degrade to WARN-skip (the battery must stay runnable on
# unprivileged shells), never silent.
echo ""
echo "=== §25 Takeout Immich key converger + dedup preflight ==="

if systemctl is-active --quiet immich-api-key-provision.service 2>/dev/null; then
  report_pass "Takeout Immich converger - unit active (immich-api-key-provision)"
else
  report_fail "Takeout Immich converger - unit not active (journalctl -u immich-api-key-provision -n 50)"
fi

_takeout_env="/var/lib/immich-api-keys/takeout-import.env"
if [ ! -f "$_takeout_env" ]; then
  report_fail "Takeout Immich key - env file missing: $_takeout_env (rm + restart immich-api-key-provision to mint)"
elif [ "$(stat -c %a "$_takeout_env" 2>/dev/null)" != "400" ]; then
  report_fail "Takeout Immich key - env file not 0400: $(stat -c %a "$_takeout_env" 2>/dev/null) ($_takeout_env)"
elif ! grep -q '^IMMICH_API_KEY=.' "$_takeout_env" 2>/dev/null; then
  report_fail "Takeout Immich key - env file has no IMMICH_API_KEY line ($_takeout_env)"
else
  report_pass "Takeout Immich key - env file 0400 with key material ($_takeout_env)"
fi

if sudo -n true 2>/dev/null; then
  _tk_row="$(sudo -n setpriv --reuid postgres --regid postgres --init-groups -- psql -d immich -At -c "SELECT count(*) || '/' || coalesce(max(array_length(permissions, 1)), 0) FROM api_key WHERE name = 'takeout-import (nix-managed)'" 2>/dev/null || echo "")"
  case "$_tk_row" in
  "1/16") report_pass "Takeout Immich key - api_key row present with 16 permissions (takeout-import (nix-managed))" ;;
  "") report_warn "Takeout Immich key - DB probe unavailable (sudo ok but psql failed; is the immich DB up?)" ;;
  *) report_fail "Takeout Immich key - api_key row/count/permissions wrong: '$_tk_row' (expected 1 row / 16 permissions; converger re-converges via systemctl restart immich-api-key-provision)" ;;
  esac
  unset _tk_row
else
  report_warn "Takeout Immich key - DB row probe skipped (sudo unavailable in this shell; run the battery from the deploy terminal for the api_key check)"
fi

# Journal markers: a fresh "minted takeout-import" line means THIS deploy
# window minted the key (restartUnits fired); otherwise a mint/converge line
# inside 30h (daily timer + 6h RandomizedDelaySec = worst-case 30h gap)
# proves the last convergence pass saw file+row consistent. Patterns avoid
# regex metacharacters — an unescaped paren made the converged probe match
# nothing (live 2026-11-17, caught by the pre-commit live probe).
if journalctl -u immich-api-key-provision.service --since='-2 hours' --grep='minted takeout-import' -o cat 2>/dev/null | grep -q .; then
  report_pass "Takeout Immich key - minted THIS deploy window (journal marker, <2h)"
elif journalctl -u immich-api-key-provision.service --since='-30 hours' --grep='takeout-import: key file' -o cat 2>/dev/null | grep -q .; then
  report_pass "Takeout Immich key - converged/minted clean (<30h; file + api_key row consistent)"
else
  report_warn "Takeout Immich key - no mint/converge journal line in 30h (daily timer + 6h jitter may simply not have fired yet; systemctl start immich-api-key-provision to force)"
fi

# balance --preflight per registry staging root: PASS = zips reconcile
# (extracted products match byte-for-byte, cold products allowed); FAIL =
# mismatch (reconcile before any import); no zips yet = SKIP.
_tk_dedup="$(dirname "${BASH_SOURCE[0]}")/takeout-dedup.sh"
_tk_registry="$(dirname "${BASH_SOURCE[0]}")/takeout-accounts.tsv"
if [ ! -f "$_tk_registry" ] || [ ! -f "$_tk_dedup" ]; then
  report_warn "Takeout dedup preflight - registry or dedup script missing (skipped)"
else
  while IFS=$'\t' read -r _tk_acct _tk_mode _tk_root _tk_rest; do
    case $_tk_acct in '' | '#'*) continue ;; esac
    [ "$_tk_acct" = "account" ] && continue
    if [ ! -d "$_tk_root/zips" ] || ! ls "$_tk_root"/zips/*.zip >/dev/null 2>&1; then
      report_skip "Takeout dedup preflight ($_tk_acct) - no zips downloaded yet at $_tk_root (G1 outstanding; the preflight gate owns import-time honesty, download completeness is G2's)"
      continue
    fi
    _tk_cycle="$(basename "$_tk_root" | grep -oE '[0-9]{4}-[0-9]{2}-[0-9]{2}$' || true)"
    if [ -z "$_tk_cycle" ] && [ -f "${TAKEOUT_LEDGER:-/mnt/pool/archive/google-takeout/.ledger/ledger.tsv}" ]; then
      # No date suffix on the staging root: fall back to the LATEST cycle the
      # ledger holds for this account. A bare "unknown" filters the ledger to
      # zero rows and balance reports a VACUOUS PASS (the empty-side lie
      # balance itself guards against; same fix as takeout-status.sh,
      # 2026-11-17 — the battery leg initially shipped WITHOUT it).
      _tk_cycle="$(awk -F'\t' -v a="$_tk_acct" 'NR > 1 && $4 == a && $5 > latest { latest = $5 } END { print latest }' "${TAKEOUT_LEDGER:-/mnt/pool/archive/google-takeout/.ledger/ledger.tsv}")"
    fi
    _tk_cycle="${_tk_cycle:-unknown}"
    if _tk_out="$(bash "$_tk_dedup" balance --staging "$_tk_root" --account "$_tk_acct" --cycle "$_tk_cycle" --preflight 2>&1)"; then
      report_pass "Takeout dedup preflight ($_tk_acct) - $(printf '%s' "$_tk_out" | tail -n1)"
    else
      report_fail "Takeout dedup preflight ($_tk_acct) - $(printf '%s' "$_tk_out" | tail -n1)"
    fi
  done <"$_tk_registry"
  unset _tk_acct _tk_mode _tk_root _tk_rest _tk_cycle _tk_out _tk_dedup _tk_registry
fi

# --- §26 kdump capture contract ---
# Definitions and the pure verdict table sit next to the report helpers
# (they double as the --section-26-only runner). kdump is on, the crash
# image was loaded, and a panic still captured nothing from 2026-11-17 to
# 2026-11-25: the capture path itself was broken and nothing asserted it.
echo ""
echo "=== §26 kdump capture contract ==="
kdump_capture_contract_section

# --- §27 Infra health bridge (services.infra-health) ---
# The bridge proves that PostgreSQL and every Redis instance answer their
# protocol (SSLRequest, PING). Gatus and the dashboard dots read it, so a
# bridge that cannot reach a target turns checks and dots red while the
# databases may be fine. The 503 body names the failing target; it is
# printed with the FAIL so the deploy log carries the diagnosis.
echo ""
echo "=== §27 Infra health bridge ==="
if unit_enabled infra-health.service; then
  if [ -n "$PORT_INFRA_HEALTH" ]; then
    if systemctl is-active --quiet infra-health; then
      report_pass "Infra health bridge unit - active"
    else
      report_fail "Infra health bridge unit - not active (PostgreSQL and Redis checks and dots read red until it returns; journalctl -u infra-health -n 50)"
    fi
    for _ih_route in /healthz /postgres /redis; do
      _ih_answer="$(curl -s --max-time 10 -w '\n%{http_code}' "http://localhost:${PORT_INFRA_HEALTH}${_ih_route}" 2>/dev/null || true)"
      _ih_status="${_ih_answer##*$'\n'}"
      _ih_body="${_ih_answer%$'\n'*}"
      # Drop the body's own line terminator; each remaining line is one failing target.
      _ih_body="${_ih_body%$'\n'}"
      if [ "$_ih_status" = "200" ]; then
        report_pass "Infra health bridge ${_ih_route} - answers 200 (every target behind it answered)"
      else
        report_fail "Infra health bridge ${_ih_route} - answers ${_ih_status:-000}: ${_ih_body:-no body} (the body line names the failing target; a 000 or an empty 503 means the bridge itself is down)"
      fi
    done
    unset _ih_route _ih_answer _ih_status _ih_body
  else
    report_skip "Infra health bridge - port name 'infra-health' not in this generation's manifest (probe skipped)"
  fi
else
  report_skip "Infra health bridge - not deployed (enable services.infra-health)"
fi

# --- §28 Parca continuous profiling (services.parca) ---
# Two moving parts, each able to die alone: the server (UI, query API,
# store) and the eBPF sampler. The stored profile type outlives a dead
# agent, so the API alone cannot tell a sampling host from a blind one; the
# agent's own listener can (it serves /metrics and has no /healthz). That
# listener comes up with its store connection, hence the bounded retries.
echo ""
echo "=== §28 Parca continuous profiling ==="
if unit_enabled parca.service && [ -n "$PORT_PARCA" ]; then
  _pr_answer="$(curl -s --max-time 10 -w '\n%{http_code}' "http://localhost:${PORT_PARCA}/healthz" 2>/dev/null || true)"
  _pr_status="${_pr_answer##*$'\n'}"
  if systemctl is-active --quiet parca && [ "$_pr_status" = "200" ]; then
    report_pass "Parca server - active and /healthz answers 200"
  else
    report_fail "Parca server - unit not active or /healthz answers ${_pr_status:-000} (profiles can be neither stored nor queried; journalctl -u parca -n 50; runbook docs/services/parca.md)"
  fi
  _pr_ok=no
  for _pr_try in 1 2 3 4 5 6; do
    _pr_body="$(curl -s --max-time 10 "http://localhost:${PORT_PARCA}/api/profiles/types" 2>/dev/null || true)"
    case "$_pr_body" in
    *parca_agent*)
      _pr_ok=yes
      break
      ;;
    esac
    sleep 5
  done
  if [ "$_pr_ok" = yes ]; then
    report_pass "Parca query API - /api/profiles/types names parca_agent"
  else
    report_fail "Parca query API - /api/profiles/types does not name parca_agent after 30s (profiles cannot be read; body: ${_pr_body:-empty})"
  fi
  if [ -n "$PORT_PARCA_AGENT" ]; then
    _pr_ok=no
    for _pr_try in 1 2 3 4 5 6; do
      _pr_body="$(curl -s --max-time 10 "http://localhost:${PORT_PARCA_AGENT}/metrics" 2>/dev/null || true)"
      case "$_pr_body" in
      *parca_agent_num_cpu*)
        _pr_ok=yes
        break
        ;;
      esac
      sleep 5
    done
    if systemctl is-active --quiet parca-agent && [ "$_pr_ok" = yes ]; then
      report_pass "Parca agent - active and /metrics answers on its own port"
    else
      report_fail "Parca agent - unit not active or /metrics silent after 30s (no CPU samples are collected; journalctl -u parca-agent -n 50; runbook docs/services/parca.md)"
    fi
  else
    report_skip "Parca agent - port name 'parca-agent' not in this generation's manifest (probe skipped)"
  fi
  unset _pr_answer _pr_status _pr_body _pr_ok _pr_try
else
  report_skip "Parca - not deployed, or port name 'parca' missing from this generation's manifest (enable services.parca)"
fi

# --- §29 Display telemetry (services.display-telemetry, services.home-assistant.displays) ---
# The sampler feeds the display sensors of the energy dashboard, and two
# deploys in a row passed with its data path dead: a unit its watchdog
# killed about sixty times a night, an i2c bus the sampler could not open,
# a template that fails at render. Every one of those is visible in the
# unit, the published sample or Home Assistant's journal, so that is what
# this section reads (lib/display-telemetry-probe.sh).
echo ""
echo "=== §29 Display telemetry ==="
display_telemetry_section

# --- §30 Hydra CI (services.hydra-ci) ---
# A web interface that stays up says nothing about the build chain behind
# it: the queue runner can be dead, an evaluation can fail on every
# attempt, the collector can stop writing its gauges. The first night of
# the service passed with a jobset that failed each evaluation and nothing
# looked at it. This section reads the units, both listeners, the
# evaluator's journal since the switch, its mount namespace, the gauges
# file and the newest dump (lib/hydra-probe.sh).
echo "=== §30 Hydra CI ==="
hydra_section "$PORT_HYDRA" "$PORT_HYDRA_QUEUE_RUNNER"

# --- §31 timers the generation wants ---
# Nothing starts a timer again that a session stopped by hand: not a boot
# that is still to come, not a switch that leaves its unit as it is, not the
# deploy that carries what the stop contained. The watch of the television's
# boot hook was off from 2026-12-22 07:21 past noon while its fix was in the
# tree at 08:09. The section reads
# each wanted timer's state and names what is not running (lib/
# wanted-timers-probe.sh); it starts nothing and fails nothing.
echo ""
echo "=== §31 timers the generation wants ==="
wanted_timers_section

# --- §32 Home Assistant dashboards (services.home-assistant) ---
# A dashboard in YAML mode is a file the unit links into its state
# directory before every start. Home Assistant names no cause when the
# file is missing: the page is one empty card (the Airspace dashboard,
# from generation 1080 to 2026-12-29). The section reads every declared
# file's link, then what the Airspace card needs beside it
# (lib/home-assistant-dashboards-probe.sh).
echo ""
echo "=== §32 Home Assistant dashboards ==="
home_assistant_dashboards_section

# --- §33 bank-sync mesh seam (services.bank-sync) ---
# bank-sync publishes each balance's transactions to NATS JetStream at the end
# of every sync cycle. Refused publishes do not move /metrics; they appear
# only in bank-sync's journal (lib/bank-sync-mesh-seam.sh).
echo ""
echo "=== §33 bank-sync mesh seam ==="
bank_sync_mesh_seam_section

# --- Summary ---
echo ""
# Standing failures of the battery (2026-12-27, scripts/lib/smoke-fail-streaks.sh):
# the fail baseline below is loud ONCE per failure, so a service that stays
# broken leaves the regression signal after one deploy (llama-embeddings
# failed eleven batteries in a row from 2026-12-22 to 2026-12-27). The
# streak file counts, per FAIL name, the consecutive batteries it has
# failed; the summary line carries the number that are at least
# SMOKE_STANDING_MIN (3) old, and the FAIL block below lists them with
# their age. Print-only: verdicts and exit codes stay the baseline's.
state_dir="${XDG_STATE_HOME:-$HOME/.local/state}/systemnix"
STANDING="$(smoke_fail_streaks_update "$SMOKE_FAIL_NAMES" "$state_dir" "$state_dir/smoke-fail-baseline.txt" 2>/dev/null || printf '0\n')"
echo "=== Summary ==="
echo -e "${GREEN}PASS: $PASS${NC}  ${RED}FAIL: $FAIL${NC}  ${YELLOW}SKIP: $SKIP${NC}  WARN: $WARN${NC}  ${YELLOW}STORM-SUSPECT: $STORM_SUSPECT${NC}  ${YELLOW}STANDING: $STANDING${NC}"
if [ "$STORM_SUSPECT" -gt 0 ]; then
  echo -e "${YELLOW}Storm mode was active (io PSI some avg60=${STORM_IO_AVG60}% > 20%): $STORM_SUSPECT load-sensitive check(s) downgraded from FAIL to STORM-SUSPECT - treat those as UNVERIFIED and re-run when the box is calm${NC}"
fi

write_smoke_verdict() {
  if [[ -n ${SYSTEMNIX_SMOKE_RECEIPT:-} ]]; then
    printf '%s\n' "$1" >"$SYSTEMNIX_SMOKE_RECEIPT"
  fi
}

if [ "$FAIL" -gt 0 ]; then
  echo ""
  echo -e "${RED}❌ $FAIL check(s) failed - investigate before proceeding${NC}"

  # Fail-set baseline diff: failures already seen in the previous run are
  # known-unrelated context (advisory, exit 1); anything NEW is this run's
  # regression signal and exits 3 so automation can distinguish without
  # reading logs. The baseline self-updates every run - a persistent outage
  # is loud ONCE, then advisory, exactly so deploys stay possible while the
  # fix ships. Missing baseline (first run ever) adopts silently.
  state_dir="${XDG_STATE_HOME:-$HOME/.local/state}/systemnix"
  baseline_file="$state_dir/smoke-fail-baseline.txt"
  mkdir -p "$state_dir"
  LC_ALL=C sort -u "$SMOKE_FAIL_NAMES" -o "$SMOKE_FAIL_NAMES"
  new_fails=""
  had_baseline=0
  if [ -f "$baseline_file" ]; then
    had_baseline=1
    # comm MUST run under the same C collation as both sorts - under the
    # ambient en_US.UTF-8 locale its merge order diverges from the sorted
    # files ("comm: file N is not in sorted order") and a genuinely new
    # fail line can be silently mis-merged out of the regression signal
    # (2026-09-17 smoke warnings).
    new_fails="$(LC_ALL=C comm -13 <(LC_ALL=C sort -u "$baseline_file") "$SMOKE_FAIL_NAMES" || true)"
  fi
  cp "$SMOKE_FAIL_NAMES" "$baseline_file"
  # Before the NEW-failure verdict, so every failing run prints it: the
  # block names the failures the verdict below does not.
  smoke_fail_streaks_report "$state_dir" || true

  if [ -n "$new_fails" ]; then
    echo ""
    echo -e "${RED}NEW failures vs the previous run's baseline (regression signal, exit 3):${NC}"
    printf '  - %s\n' "$new_fails"
    write_smoke_verdict regression
    exit 3
  fi
  if [ "$had_baseline" -eq 1 ]; then
    echo "All FAILs match the previous run's baseline - advisory (exit 1). Baseline: $baseline_file"
  else
    echo "First run with a fail baseline - adopting this run's FAIL set (advisory, exit 1). Baseline: $baseline_file"
  fi
  write_smoke_verdict advisory
  exit 1
else
  echo ""
  echo -e "${GREEN}✅ All checks passed${NC}"
  smoke_fail_streaks_clear "$state_dir" || true
  write_smoke_verdict passed
  exit 0
fi
