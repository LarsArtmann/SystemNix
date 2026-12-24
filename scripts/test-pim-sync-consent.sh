#!/usr/bin/env bash
# Offline regression test for scripts/pim-sync-consent.sh.
#
# One file folded from three sources:
#   - the 2026-12-07 hardening draft's consent scenarios: a stub pim-sync
#     prints a consent URL and drops a stub token, a stub curl answers the
#     two read-only Google account checks from the Bearer token, and the
#     sops file is a placeholder built by the stub sops inside the sandbox;
#   - the reseed fixture legs (1-6) as the second section;
#   - this item's additions: a production-path guard and three mutation
#     legs that prove the test still guards the 2026-12-07 hardening.
#
# The one stale expectation of the hardening draft is fixed here: the
# launcher prints "work and personal see the same contacts" ($name and
# $other), not "personal and work ...".
#
# Production-path guard, proven not assumed: every stub on the sandbox PATH
# (sops, sudo, curl, pim-sync, systemd-run, systemctl) records every
# path-like argument it receives into an access log and refuses to act on
# any path outside the test's mktemp sandbox or on a production path
# (platforms/nixos/secrets/pim-sync.yaml, /var/lib/pim-sync*). run_launcher
# audits that log after every run; a final sweep audits the union. The
# launcher always runs from a copy inside the sandbox (it cd's to that
# copy's repo root, so even a relative path would resolve inside), and the
# environment it runs under is scrubbed: DISPLAY/WAYLAND_DISPLAY unset,
# SOPS_CONFIG, SOPS_AGE_KEY_FILE, SOPS_AGE_KEY_CMD and
# SOPS_AGE_RECIPIENTS_FILE unset, PIM_SYNC_SOPS_FILE, PIM_SYNC_SEED_DIR,
# PIM_SYNC_TOKENS_DIR and XDG_RUNTIME_DIR pointed into the sandbox, and
# SOPS_AGE_KEY set to an obviously fake runtime-generated value (so the
# launcher never derives an identity from the host key). The launcher never
# calls the real sops, the real pim-sync or real sudo: everything goes
# through the stubs, so the test needs neither passwordless sudo nor the
# real secrets tooling.
#
# Mutation legs: the same consent scenario is run against a COPY of the
# launcher (in the sandbox, never the worktree file) in which one 2026-12-07
# hardening point is broken; the leg passes only because the mutation is
# detected, i.e. the outcome inverts against the hardened launcher:
#   a. the verify_grant call before ingest_json is removed: the scenario
#      whose Google verification fails (wrong-calendar) then STORES the
#      wrong grant and exits 0 instead of refusing;
#   b. open_url is regressed to a `systemd-run --wait` call: the stub
#      refuses --wait (a sandbox has no browser session, so a waiting
#      opener can only fail), so every grant prints the fallback line the
#      hardened launcher never needs;
#   c. the contact-set-difference check inside verify_grant is neutered
#      (die -> echo): the same-contacts scenario then stores the second
#      contacts grant and exits 0 instead of refusing.
#
# Usage:
#   bash scripts/test-pim-sync-consent.sh
#   LAUNCHER_OVERRIDE=<path> ...   test a different launcher copy
#   PIM_TEST_SOPS_FILE=<path> ...  negative-proof knob: must resolve inside
#                                  this run's sandbox; a production path is
#                                  refused before anything is created
#
# Prints PASS/FAIL per check and PASS leg N per leg; exit 0 only with
# "OK: N legs". Needs bash, jq, coreutils and trash; exit 77 when one is
# missing. No host-form port literal appears here (see
# modules/nixos/services/script-port-audit.nix); the stub consent URL is
# scheme and path only.
set -uo pipefail

repo=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
launcher=${LAUNCHER_OVERRIDE:-$repo/scripts/pim-sync-consent.sh}

failures=0
legs=0
leg_failures=0
rc=0
runs=0

pass() { echo "PASS $*"; }
fail() {
  echo "FAIL $*"
  failures=$((failures + 1))
}

refuse() { # harness-level refusal: nothing has been created, nothing will be
  echo "GUARD: $*" >&2
  exit 2
}

check() { # <description> <command...>
  local what=$1
  shift
  if "$@" >"$check_out" 2>&1; then
    pass "$what"
  else
    fail "$what: $(head -c 300 "$check_out" | tr '\n' ' ')"
    echo "  launcher's last lines: $(tail -n 4 "$log" | tr '\n' '|' | cut -c1-700)"
  fi
}

begin_leg() { leg_failures=$failures; }
end_leg() { # <name>: the leg counts as passed only when none of its checks failed
  if [ "$failures" -eq "$leg_failures" ]; then
    legs=$((legs + 1))
    echo "PASS leg $legs: $1"
  else
    echo "FAIL leg: $1"
  fi
}

for tool in jq mktemp trash sed awk grep sha256sum cut stat od head tr tee cmp install env find; do
  command -v "$tool" >/dev/null || {
    echo "SKIP: $tool is not on PATH"
    exit 77
  }
done

# --- startup guard: refuse production paths before anything is created ---
case ${LAUNCHER_OVERRIDE:-} in
"") ;;
/var/lib/pim-sync | /var/lib/pim-sync/* | /var/lib/pim-sync-seed | /var/lib/pim-sync-seed/* | *platforms/nixos/secrets/pim-sync.yaml)
  refuse "LAUNCHER_OVERRIDE points at a production path: ${LAUNCHER_OVERRIDE}"
  ;;
esac
pim_test_sops=${PIM_TEST_SOPS_FILE:-}
case $pim_test_sops in
"") ;;
/var/lib/pim-sync | /var/lib/pim-sync/* | /var/lib/pim-sync-seed | /var/lib/pim-sync-seed/* | *platforms/nixos/secrets/pim-sync.yaml)
  refuse "PIM_TEST_SOPS_FILE=$pim_test_sops is a production path; this test only runs against its own sandbox"
  ;;
esac

[ -f "$launcher" ] || refuse "the launcher under test is missing: $launcher"

sandbox=$(mktemp -d "${TMPDIR:-/tmp}/pim-sync-consent-test.XXXXXX") || {
  echo "SKIP: mktemp failed"
  exit 77
}
# trash, not rm: the sandbox holds only fake values, nothing that must not
# survive on disk.
# shellcheck disable=SC2329 # invoked via trap ... EXIT
cleanup() { trash "$sandbox" >/dev/null 2>&1 || true; }
trap cleanup EXIT

bin_dir="$sandbox/bin"
scripts_dir="$sandbox/scripts"
mutants_dir="$sandbox/mutants"
logs_dir="$sandbox/logs"
access_log="$logs_dir/access.log"
master_log="$logs_dir/access.master.log"
log="$logs_dir/run.log"
check_out="$logs_dir/check.out"
fixture="$sandbox/fixture.yaml"
lbin="$scripts_dir/pim-sync-consent.sh"
cur_fixture="$fixture"
case $pim_test_sops in
"") cur_sops_file="$sandbox/pim-sync.yaml" ;;
"$sandbox" | "$sandbox"/*) cur_sops_file="$pim_test_sops" ;;
*)
  refuse "PIM_TEST_SOPS_FILE=$pim_test_sops resolves outside the test sandbox $sandbox"
  ;;
esac
# Sandbox state dirs for the launcher (consent runs never touch the seeds,
# but the launcher reads the overrides at startup, so they must not point
# at /var/lib even then).
cur_seed_dir="$sandbox/reseed-seed"
cur_tokens_dir="$sandbox/reseed-tokens"
mkdir -m 700 "$bin_dir" "$scripts_dir" "$mutants_dir" "$logs_dir" "$cur_seed_dir" "$cur_tokens_dir"
: >"$master_log"
export PIM_TEST_SANDBOX="$sandbox" PIM_TEST_ACCESS_LOG="$access_log"

# All fixture secrets are runtime-generated and obviously fake.
stub_secret=$(head -c 12 /dev/urandom | od -An -tx1 | tr -d ' \n')
stub_nonce=$(head -c 8 /dev/urandom | od -An -tx1 | tr -d ' \n')
fake_age_key="AGE-SECRET-KEY-FAKE-$(head -c 12 /dev/urandom | od -An -tx1 | tr -d ' \n')"

audit_log_file() { # <access log> <expect-refusal true|false>
  local file=$1 expect=$2 p kind saw_bad=false saw_production=false
  while IFS= read -r p; do
    case $p in
    /dev/stdin | /dev/null | /dev/stdout | /dev/stderr | "$sandbox" | "$sandbox"/*) continue ;;
    esac
    saw_bad=true
    kind=outside
    case $p in
    /var/lib/pim-sync | /var/lib/pim-sync/* | /var/lib/pim-sync-seed | /var/lib/pim-sync-seed/* | *platforms/nixos/secrets/pim-sync.yaml) kind=production ;;
    esac
    if [ "$kind" = production ]; then
      saw_production=true
    fi
    if $expect; then
      continue
    fi
    if [ "$kind" = production ]; then
      fail "GUARD: the launcher touched a production path: $p"
    else
      fail "GUARD: the launcher reached outside the sandbox: $p"
    fi
  done <"$file"
  if $expect && ! $saw_production; then
    fail "GUARD: expected a stub refusal of a production path, but every recorded path stayed inside the sandbox"
    return 1
  fi
  if $saw_bad; then
    return 1
  fi
  return 0
}

run_launcher() { # [--expect-refusal] [--no-consent-flags] <launcher copy> <stub scenario> <launcher args...>
  # Consent runs get the three sandbox flags the launcher always needs; the
  # --reseed legs must not (the launcher refuses their combination).
  local expect_refusal=false consent_flags=true
  while [ "${1:-}" = "--expect-refusal" ] || [ "${1:-}" = "--no-consent-flags" ]; do
    case $1 in
    --expect-refusal) expect_refusal=true ;;
    --no-consent-flags) consent_flags=false ;;
    esac
    shift
  done
  local lpath=$1 scenario=$2
  shift 2
  case $cur_sops_file in
  "$sandbox" | "$sandbox"/*) cp "$cur_fixture" "$cur_sops_file" ;;
  *)
    echo "pim-test guard: not staging the sops fixture outside the sandbox: $cur_sops_file" >&2
    ;;
  esac
  runs=$((runs + 1))
  cur_run_dir="$sandbox/run.$runs"
  mkdir -m 700 "$cur_run_dir"
  : >"$access_log"
  rc=0
  local -a cmd=(
    env -u DISPLAY -u WAYLAND_DISPLAY
    -u SOPS_CONFIG -u SOPS_AGE_KEY_FILE -u SOPS_AGE_KEY_CMD -u SOPS_AGE_RECIPIENTS_FILE -u SOPS_GPG_EXEC
    STUB_SCENARIO="$scenario"
    STUB_NONCE="$stub_nonce"
    PATH="$bin_dir:$PATH"
    PIM_TEST_SANDBOX="$sandbox"
    PIM_TEST_ACCESS_LOG="$access_log"
    XDG_RUNTIME_DIR="$cur_run_dir"
    SOPS_AGE_KEY="$fake_age_key"
    PIM_SYNC_SOPS_FILE="$cur_sops_file"
    PIM_SYNC_SEED_DIR="$cur_seed_dir"
    PIM_SYNC_TOKENS_DIR="$cur_tokens_dir"
    PIM_SYNC_CONSENT_TIMEOUT=30
    "$lpath"
  )
  if $consent_flags; then
    cmd+=(--client-json "$sandbox/client.json" --secret-file "$sandbox/client.json" --pim-sync "$bin_dir/pim-sync")
  fi
  cmd+=("$@")
  "${cmd[@]}" >"$log" 2>&1 || rc=$?
  if audit_log_file "$access_log" "$expect_refusal"; then
    cat "$access_log" >>"$master_log"
  fi
}

stored() { # <scratch sops file>: the five Google-side keys, PLACEHOLDER or real
  local f=$1
  "$bin_dir/sops" -d --output-type json "$f" |
    jq -r '
      ["pim_sync_oauth_client_secret", "pim_sync_token_personal", "pim_sync_token_personal_calendar",
       "pim_sync_token_work", "pim_sync_token_work_calendar"] as $keys
      | to_entries | map(select(.key as $k | $keys | index($k))) | sort_by(.key)
      | .[] | "\(.key)=\(if (.value | test("PLACEHOLDER")) then "PLACEHOLDER" else "real" end)"' |
    tr '\n' ' ' | sed 's/ $//'
}

count() { grep -c -- "$1" "$log" || true; }
untouched() { # fingerprint of the three values the launcher must never touch
  "$bin_dir/sops" -d --output-type json "$1" |
    jq -j '.pim_sync_stalwart_dav_user, .pim_sync_stalwart_dav_pass, .pim_sync_ui_token' |
    sha256sum | cut -c1-16
}
# shellcheck disable=SC2329 # invoked by name through check
last_line_is_done() { tail -n 1 "$log" | grep -q -- '^pim-sync-consent: done\.'; }
launcher_work_dirs() { find "$cur_run_dir" -maxdepth 1 -name 'pim-sync-consent.[0-9]*' | wc -l; }

all_real='pim_sync_oauth_client_secret=real pim_sync_token_personal=real pim_sync_token_personal_calendar=real pim_sync_token_work=real pim_sync_token_work_calendar=real'

# --- stubs on the sandbox PATH ---
cat >"$bin_dir/common.sh" <<'STUB'
# Common preamble sourced by every pim-test stub: refuses to run outside the
# harness, records every path-like argument into the harness access log, and
# refuses to act on any path outside the test sandbox or on a production path
# (platforms/nixos/secrets/pim-sync.yaml, /var/lib/pim-sync*).
[ -n "${PIM_TEST_SANDBOX:-}" ] && [ -n "${PIM_TEST_ACCESS_LOG:-}" ] || {
  echo "pim-test stub invoked outside the test harness: $0" >&2
  exit 90
}
record() { # <path>: log it, then refuse to act unless it stays inside the sandbox
  printf '%s\n' "$1" >>"$PIM_TEST_ACCESS_LOG"
  case $1 in
  /dev/stdin | /dev/null | /dev/stdout | /dev/stderr) return 0 ;;
  "$PIM_TEST_SANDBOX" | "$PIM_TEST_SANDBOX"/*) return 0 ;;
  esac
  case $1 in
  /var/lib/pim-sync | /var/lib/pim-sync/* | /var/lib/pim-sync-seed | /var/lib/pim-sync-seed/* | *platforms/nixos/secrets/pim-sync.yaml)
    echo "pim-test guard: stub refused production path: $1" >&2
    ;;
  *)
    echo "pim-test guard: stub refused path outside the sandbox: $1" >&2
    ;;
  esac
  exit 91
}
record_pathlike() { # <arg>: record only arguments that look like filesystem paths
  case $1 in
  *"://"*) return 0 ;;
  "-"*) return 0 ;;
  esac
  case $1 in
  */*) record "$1" ;;
  esac
}
STUB

cat >"$bin_dir/pim-sync" <<'STUB'
#!/usr/bin/env bash
# Stub of `pim-sync auth` for the offline launcher test: prints a consent URL
# and drops a token whose access token names the account and the grant (the
# curl stub routes its Google answers by that token). The refresh token
# carries a runtime-generated nonce so no fixture value is a fixed string.
set -euo pipefail
. "${PIM_TEST_SANDBOX:?}/bin/common.sh"
account= calendar=false tokens=
while [ "$#" -gt 0 ]; do
  case $1 in
  --account) account=$2; shift 2 ;;
  --calendar) calendar=true; shift ;;
  --secret) record "$2"; shift 2 ;;
  --tokens-dir) tokens=$2; record "$2"; shift 2 ;;
  *) shift ;;
  esac
done
grant=contacts
suffix=.json
if [ "$calendar" = true ]; then grant=calendar; suffix=-calendar.json; fi
echo "account $account: token will be saved to $tokens/$account$suffix"
echo "Open this URL in a browser and grant access:"
echo
echo "https://accounts.google.com/o/oauth2/auth?client_id=stub-client-id&response_type=code&scope=stub&access_type=offline&prompt=consent"
echo
sleep 1
jq -n --arg access "stub-$account-$grant" --arg refresh "stub-refresh-${STUB_NONCE:?}" \
  '{access_token: $access, token_type: "Bearer", refresh_token: $refresh, expiry: "2026-12-01T00:00:00Z"}' \
  > "$tokens/$account$suffix"
echo "Token saved to $tokens/$account$suffix"
STUB

cat >"$bin_dir/curl" <<'STUB'
#!/usr/bin/env bash
# Stub of curl for the offline launcher test. Answers the launcher's two
# read-only Google calls from the Bearer token; STUB_SCENARIO picks the
# account mix the scenario needs.
set -euo pipefail
. "${PIM_TEST_SANDBOX:?}/bin/common.sh"
header= out= url=
while [ "$#" -gt 0 ]; do
  case $1 in
  --header) shift; header=${1#@}; record "$header" ;;
  --output) shift; out=$1; record "$out" ;;
  --max-time | --write-out) shift ;;
  -*) ;;
  *) url=$1 ;;
  esac
  shift
done
scenario=${STUB_SCENARIO:-ok}
[ "$scenario" != unreachable ] || exit 7
token=$(sed -n 's/^Authorization: Bearer //p' "$header")
case $token in
stub-personal-calendar)
  id=lartyhd@gmail.com
  [ "$scenario" != wrong-calendar ] || id=lars@helpless.ai
  printf '{"id":"%s","primary":true}' "$id" > "$out"
  echo 200
  ;;
stub-work-calendar)
  printf '{"id":"lars@helpless.ai","primary":true}' > "$out"
  echo 200
  ;;
stub-personal-contacts)
  printf '{"connections":[{"resourceName":"people/p1"},{"resourceName":"people/p2"}]}' > "$out"
  echo 200
  ;;
stub-work-contacts)
  case $scenario in
  same-contacts) printf '{"connections":[{"resourceName":"people/p2"},{"resourceName":"people/p1"}]}' > "$out" ;;
  empty-contacts) printf '{"connections":[]}' > "$out" ;;
  *) printf '{"connections":[{"resourceName":"people/w1"}]}' > "$out" ;;
  esac
  echo 200
  ;;
*)
  printf '{"error":{"message":"stub: unknown token"}}' > "$out"
  echo 401
  ;;
esac
STUB

cat >"$bin_dir/systemd-run" <<'STUB'
#!/usr/bin/env bash
# Stub of systemd-run for the offline launcher test (agent-shell path). It
# never runs a unit; the URL file argument is only recorded. --wait is
# refused: the sandbox has no browser session, so a waiting opener can only
# fail, which is exactly the pre-hardening behavior the launcher must not
# fall back to.
set -euo pipefail
. "${PIM_TEST_SANDBOX:?}/bin/common.sh"
for a in "$@"; do record_pathlike "$a"; done
[ "${STUB_SCENARIO:-}" != agent-run-fails ] || exit 1
for a in "$@"; do
  if [ "$a" = --wait ]; then
    echo "pim-test systemd-run stub: --wait refused: no browser session in the sandbox" >&2
    exit 7
  fi
done
exit 0
STUB

cat >"$bin_dir/systemctl" <<'STUB'
#!/usr/bin/env bash
# Stub of `systemctl --user` for the offline launcher test: answers the one
# property the launcher reads.
set -euo pipefail
. "${PIM_TEST_SANDBOX:?}/bin/common.sh"
if [ "${STUB_SCENARIO:-}" = agent-opener-failed ]; then echo failed; else echo active; fi
exit 0
STUB

cat >"$bin_dir/sudo" <<'STUB'
#!/usr/bin/env bash
# Stub of sudo for the offline launcher test: the launcher needs it for the
# reseed legs (the token files belong to pim-sync in production). The stub
# runs the command UNPRIVILEGED as the test user, drops the ownership flags,
# and never touches anything outside the sandbox (a host-key read via
# `sudo -n cat /etc/ssh/...` is refused like any other outside path).
set -euo pipefail
. "${PIM_TEST_SANDBOX:?}/bin/common.sh"
[ "${1:-}" = -n ] || {
  echo "pim-test sudo stub: only 'sudo -n' is emulated" >&2
  exit 91
}
shift
case ${1:-} in
true) exit 0 ;;
esac
args=()
skip=false
for a in "$@"; do
  if $skip; then skip=false; continue; fi
  case $a in
  -o | -g) skip=true ;;
  --) ;;
  *) args+=("$a") ;;
  esac
done
for a in "${args[@]}"; do record_pathlike "$a"; done
exec "${args[@]}"
STUB

cat >"$bin_dir/sops" <<'STUB'
#!/usr/bin/env bash
# Stub of sops for the offline launcher test: a lossless stand-in codec for
# the exact shapes the launcher exchanges (single-line `key: "json string"`
# YAML data plus a fixed fake sops metadata block). No crypto, no config
# file, no network: the test never calls the real sops and needs no real age
# key. decrypt (data lines parsed as JSON) and encrypt (data lines verbatim
# plus metadata) are exact inverses, which is all the launcher's hash and
# shape proofs need. The --filename-override value is a rule-selector string
# sops never opens as a file, so it is skipped, not recorded.
set -euo pipefail
. "${PIM_TEST_SANDBOX:?}/bin/common.sh"
action=
files=()
skip_value=false
for a in "$@"; do
  if $skip_value; then skip_value=false; continue; fi
  case $a in
  --filename-override) skip_value=true ;;
  --output-type) skip_value=true ;;
  -d | --decrypt) action=d ;;
  -e | --encrypt) action=e ;;
  *) files+=("$a") ;;
  esac
done
for a in "${files[@]}"; do record_pathlike "$a"; done
case $action in
d)
  [ "${#files[@]}" -ge 1 ] || {
    echo "pim-test sops stub: decrypt needs a file argument" >&2
    exit 2
  }
  jq -Rs '
    (rtrimstr("\n") | split("\n")) as $lines
    | (($lines | index("sops:")) // ($lines | length)) as $cut
    | $lines[:$cut]
    | map(select(length > 0))
    | map(capture("^(?<k>[^:]+): (?<v>.*)$") | {(.k): (.v | fromjson)})
    | add // {}
  ' "${files[0]}"
  ;;
e)
  input=$(cat)
  printf '%s\n' "$input"
  cat <<'META'
sops:
    age:
        - recipient: age1PIMTESTSTUB000000000000000000000000000000000000000000000
          enc: |
            -----BEGIN AGE ENCRYPTED FILE----- STUB, NOT A REAL KEY -----
    unencrypted_suffix: ^_pim_test_stub_unencrypted_
    mac: ENC[STUB-FAKE-MAC]
META
  ;;
*)
  echo "pim-test sops stub: pass -d or -e" >&2
  exit 2
  ;;
esac
STUB

cat >"$bin_dir/nix" <<'STUB'
#!/usr/bin/env bash
# Guard stub: the launcher may only get the pim-sync binary via --pim-sync
# in the sandbox; a flake eval here would leave the sandbox.
echo "pim-test nix stub: refusing: pass --pim-sync <sandbox path> to the launcher" >&2
exit 91
STUB

cat >"$bin_dir/xdg-open" <<'STUB'
#!/usr/bin/env bash
# Guard stub: the launcher opens browsers directly only when DISPLAY or
# WAYLAND_DISPLAY is set, which the sandbox runs never are. If this fires,
# the environment scrub leaked a graphical session into the run.
echo "pim-test xdg-open stub: refusing: DISPLAY/WAYLAND_DISPLAY leaked into the sandbox run" >&2
exit 91
STUB
# A nix build sandbox has no working /usr/bin/env (this test also runs as
# checks.x86_64-linux.pim-sync-consent-launcher-selftest), so every stub
# runs under the bash that runs this test: the same program the env
# shebang finds on a host.
for stub in "$bin_dir"/*; do
  sed -i "1s|^#!/usr/bin/env bash\$|#!$BASH|" "$stub"
done
chmod 700 "$bin_dir/"*

# The launcher always runs from a copy inside the sandbox: it cd's to that
# copy's repo root, so even its relative default paths would resolve inside.
cp "$launcher" "$lbin"
# The same shebang rewrite for the launcher copy; the mutation legs are
# derived from this copy and inherit it.
sed -i "1s|^#!/usr/bin/env bash\$|#!$BASH|" "$lbin"
chmod 700 "$lbin"

# --- fixtures (precondition, not a leg): a Desktop client JSON with a
# throwaway secret, and the placeholder sops file built by the stub sops ---
jq -n --arg secret "$stub_secret" '{installed: {
  client_id: "000000000000-aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa.apps.googleusercontent.com",
  project_id: "pim-sync-prod-larsartmann",
  auth_uri: "https://accounts.google.com/o/oauth2/auth",
  token_uri: "https://oauth2.googleapis.com/token",
  client_secret: $secret,
  redirect_uris: ["http://localhost"]
}}' >"$sandbox/client.json"
# The shape a Web client has: the launcher must refuse it before writing.
jq '.installed as $i | {web: $i}' "$sandbox/client.json" >"$sandbox/client-web.json"

{
  for key in pim_sync_oauth_client_secret pim_sync_token_personal pim_sync_token_work \
    pim_sync_token_personal_calendar pim_sync_token_work_calendar \
    pim_sync_stalwart_dav_user pim_sync_stalwart_dav_pass pim_sync_ui_token; do
    printf '%s: "%s"\n' "$key" "PLACEHOLDER"
  done
} >"$sandbox/plain.yaml"
"$bin_dir/sops" -e /dev/stdin <"$sandbox/plain.yaml" >"$fixture" 2>"$logs_dir/fixture.err" || {
  echo "FAIL cannot build the placeholder sops fixture: $(head -c 300 "$logs_dir/fixture.err" | tr '\n' ' ')"
  exit 1
}
"$bin_dir/sops" -d --output-type json "$fixture" >"$sandbox/fixture.json" 2>/dev/null || {
  echo "FAIL the stub sops cannot decrypt its own fixture"
  exit 1
}
check "the fixture holds eight string values" test "$(jq 'length' "$sandbox/fixture.json")" -eq 8
check "every fixture value is a string" jq -e 'all(.[]; type == "string")' "$sandbox/fixture.json"
check "the fixture carries the stub sops metadata shape" grep -q 'recipient: age1' "$fixture"
pass "placeholder fixtures built inside the sandbox ($sandbox)"

echo "== scenario ok: four grants on the right accounts"
begin_leg
run_launcher "$lbin" ok --no-browser
check "exit 0" test "$rc" -eq 0
check "both personal consent URLs pin the personal account" test "$(count 'login_hint=lartyhd%40gmail.com')" -eq 2
check "both work consent URLs pin the work account" test "$(count 'login_hint=lars%40helpless.ai')" -eq 2
check "no URL without login_hint" test "$(grep 'open in a browser' "$log" | grep -vc 'login_hint=' || true)" -eq 0
check "four account checks passed" test "$(count 'pim-sync-consent: verified:')" -eq 4
check "five writes into the scratch file only" test "$(count 'verified by hash, value not shown')" -eq 5
check "client JSON and four tokens stored" test "$(stored "$cur_sops_file")" = "$all_real"
check "the other three values of the file are untouched" test "$(untouched "$cur_sops_file")" = "$(untouched "$cur_fixture")"
check "ends with done" last_line_is_done
check "work dir removed" test "$(launcher_work_dirs)" -eq 0
check "no token or secret value in the output" test "$(grep -c -e "$stub_secret" -e "stub-refresh-$stub_nonce" "$log" || true)" -eq 0
end_leg "scenario ok"

echo "== scenario wrong-calendar: the personal calendar grant made by the work account"
begin_leg
run_launcher "$lbin" wrong-calendar --no-browser
check "exit 1" test "$rc" -eq 1
check "names the granting account and the expected one" grep -q -- "refusing to store pim_sync_token_personal_calendar: the consent was granted by 'lars@helpless.ai', expected lartyhd@gmail.com" "$log"
check "the wrong grant was NOT stored, the earlier grant stays, later grants never ran" \
  test "$(stored "$cur_sops_file")" = "pim_sync_oauth_client_secret=real pim_sync_token_personal=real pim_sync_token_personal_calendar=PLACEHOLDER pim_sync_token_work=PLACEHOLDER pim_sync_token_work_calendar=PLACEHOLDER"
end_leg "scenario wrong-calendar"

echo "== scenario same-contacts: both contacts grants made by one account"
begin_leg
run_launcher "$lbin" same-contacts --no-browser
check "exit 1" test "$rc" -eq 1
check "names both accounts" grep -q -- "refusing to store pim_sync_token_work: work and personal see the same contacts, so one account granted both" "$log"
check "the second contacts grant was NOT stored" \
  test "$(stored "$cur_sops_file")" = "pim_sync_oauth_client_secret=real pim_sync_token_personal=real pim_sync_token_personal_calendar=real pim_sync_token_work=PLACEHOLDER pim_sync_token_work_calendar=PLACEHOLDER"
end_leg "scenario same-contacts"

echo "== scenario unreachable: Google cannot be asked"
begin_leg
run_launcher "$lbin" unreachable --no-browser
check "exit 1" test "$rc" -eq 1
check "says it cannot verify and stores nothing" grep -q -- "cannot verify which account granted pim_sync_token_personal: Google answered 000; NOT stored" "$log"
check "only the client JSON was written" \
  test "$(stored "$cur_sops_file")" = "pim_sync_oauth_client_secret=real pim_sync_token_personal=PLACEHOLDER pim_sync_token_personal_calendar=PLACEHOLDER pim_sync_token_work=PLACEHOLDER pim_sync_token_work_calendar=PLACEHOLDER"
end_leg "scenario unreachable"

echo "== scenario empty-contacts: an account without contacts has nothing to compare"
begin_leg
run_launcher "$lbin" empty-contacts --no-browser
check "exit 0" test "$rc" -eq 0
check "says so" grep -q -- "verified: the work contacts grant sees no contacts, nothing to compare" "$log"
check "all stored" test "$(stored "$cur_sops_file")" = "$all_real"
end_leg "scenario empty-contacts"

echo "== a Web client JSON is refused before anything is written"
begin_leg
run_launcher "$lbin" ok --no-browser --client-json "$sandbox/client-web.json"
check "exit 1" test "$rc" -eq 1
check "names the cause" grep -q -- "is not a GCP Desktop client JSON" "$log"
"$bin_dir/sops" -d --output-type json "$cur_sops_file" >"$sandbox/scratch.json" 2>/dev/null
check "scratch file untouched" test "$(jq '[to_entries[] | select(.value | test("PLACEHOLDER"))] | length' "$sandbox/scratch.json")" -eq 8
end_leg "web client refused"

echo "== agent shell, systemd-run fails: the URL is printed instead"
begin_leg
run_launcher "$lbin" agent-run-fails
check "exit 0" test "$rc" -eq 0
check "fallback line for each of the four grants" test "$(count 'could not open a browser from this shell')" -eq 4
check "all stored" test "$(stored "$cur_sops_file")" = "$all_real"
end_leg "agent shell, systemd-run fails"

echo "== agent shell, the opener failed at once: the URL is printed instead"
begin_leg
run_launcher "$lbin" agent-opener-failed
check "exit 0" test "$rc" -eq 0
check "fallback line for each of the four grants" test "$(count 'could not open a browser from this shell')" -eq 4
check "all stored" test "$(stored "$cur_sops_file")" = "$all_real"
end_leg "agent shell, opener failed"

echo "== agent shell, the opener is still running: no fallback, the launcher does not wait for it"
begin_leg
run_launcher "$lbin" agent-opener-running
check "exit 0" test "$rc" -eq 0
check "no fallback line" test "$(count 'could not open a browser from this shell')" -eq 0
check "all stored" test "$(stored "$cur_sops_file")" = "$all_real"
end_leg "agent shell, opener running"

echo "== guard: the launcher pointed at a production sops path is refused"
begin_leg
guard_sops=/var/lib/pim-sync/seed.yaml
cur_sops_file=$guard_sops
run_launcher --expect-refusal "$lbin" ok --no-browser
cur_sops_file="$sandbox/pim-sync.yaml"
check "the run exits non-zero" test "$rc" -ne 0
check "the stub names the refused production path" grep -q -- "stub refused production path: /var/lib/pim-sync/seed.yaml" "$log"
check "the launcher reports the refusal" grep -q -- "cannot decrypt /var/lib/pim-sync/seed.yaml" "$log"
check "nothing was created under /var/lib/pim-sync" test ! -e /var/lib/pim-sync/seed.yaml
check "no scratch tmp file leaked into /var/lib/pim-sync" \
  test "$(find /var/lib/pim-sync -maxdepth 1 -name 'seed.yaml.tmp.*' 2>/dev/null | wc -l)" -eq 0
end_leg "guard: production sops path refused"

echo "== mutation a: the verify_grant call before ingest_json is removed"
begin_leg
mut_a="$mutants_dir/no-verify.sh"
sed 's/^  verify_grant /  : verify-grant-removed /' "$lbin" >"$mut_a"
chmod 700 "$mut_a"
check "the copy really lacks the call" test "$(grep -c 'verify-grant-removed' "$mut_a" || true)" -eq 1
check "the copy keeps no verify_grant call" test "$(grep -c '^  verify_grant ' "$mut_a" || true)" -eq 0
run_launcher "$lbin" wrong-calendar --no-browser
check "control: the hardened launcher refuses the wrong grant (exit 1)" test "$rc" -eq 1
run_launcher "$mut_a" wrong-calendar --no-browser
check "mutated: the launcher exits 0" test "$rc" -eq 0
check "mutated: the wrong grant got stored, which the hardened launcher refuses" test "$(stored "$cur_sops_file")" = "$all_real"
check "mutated: no grant was verified at all" test "$(count 'pim-sync-consent: verified:')" -eq 0
end_leg "mutation a detected: verify_grant removed inverts wrong-calendar from refuse to store"

echo "== mutation b: open_url regressed to a systemd-run --wait call"
begin_leg
mut_b="$mutants_dir/wait-opener.sh"
sed 's/--user --quiet --unit=/--user --wait --quiet --unit=/' "$lbin" >"$mut_b"
chmod 700 "$mut_b"
check "the hardened launcher has no waiting systemd-run call" test "$(grep -c 'systemd-run --user --wait' "$lbin" || true)" -eq 0
check "the copy really re-added --wait" test "$(grep -c 'systemd-run --user --wait' "$mut_b" || true)" -eq 1
run_launcher "$lbin" ok
check "control: the hardened opener needs no fallback" test "$(count 'could not open a browser from this shell')" -eq 0
run_launcher "$mut_b" ok
check "mutated: the run still exits 0 via the fallback" test "$rc" -eq 0
check "mutated: every grant fell back, which the hardened launcher never does" test "$(count 'could not open a browser from this shell')" -eq 4
check "mutated: all grants still stored" test "$(stored "$cur_sops_file")" = "$all_real"
end_leg "mutation b detected: systemd-run --wait makes every grant print the fallback"

echo "== mutation c: the contact-set-difference check inside verify_grant is neutered"
begin_leg
mut_c="$mutants_dir/no-contact-diff.sh"
# shellcheck disable=SC2016 # the \$ are literal sed patterns: the copy must keep the launcher's variables
sed 's/die "refusing to store \$key: \$name and \$other see the same contacts/echo "mutation: contact-difference-check-neutered: \$name and \$other see the same contacts/' "$lbin" >"$mut_c"
chmod 700 "$mut_c"
check "the copy really neutered the check" test "$(grep -c 'contact-difference-check-neutered' "$mut_c" || true)" -eq 1
run_launcher "$lbin" same-contacts --no-browser
check "control: the hardened launcher refuses the equal contact sets (exit 1)" test "$rc" -eq 1
run_launcher "$mut_c" same-contacts --no-browser
check "mutated: the launcher exits 0" test "$rc" -eq 0
check "mutated: the second contacts grant got stored, which the hardened launcher refuses" test "$(stored "$cur_sops_file")" = "$all_real"
end_leg "mutation c detected: neutered contact check inverts same-contacts from refuse to store"

echo "== reseed section: --reseed against the sandbox fixture"
cur_fixture="$sandbox/reseed/fixture.yaml"
cur_sops_file="$sandbox/reseed/pim-sync.yaml"
cur_seed_dir="$sandbox/reseed/seed"
cur_tokens_dir="$sandbox/reseed/tokens"
mkdir -m 700 "$sandbox/reseed" "$cur_seed_dir" "$cur_tokens_dir"
reseed_names=(personal.json work.json personal-calendar.json work-calendar.json)
declare -A reseed_key=(
  ["personal.json"]=pim_sync_token_personal
  ["work.json"]=pim_sync_token_work
  ["personal-calendar.json"]=pim_sync_token_personal_calendar
  ["work-calendar.json"]=pim_sync_token_work_calendar
)
reseed_nonce=$(head -c 8 /dev/urandom | od -An -tx1 | tr -d ' \n')
jq -n \
  --arg p "{\"refresh_token\":\"fake-$reseed_nonce-personal\"}" \
  --arg w "{\"refresh_token\":\"fake-$reseed_nonce-work\"}" \
  --arg pc "{\"refresh_token\":\"fake-$reseed_nonce-personal-calendar\"}" \
  --arg wc "{\"refresh_token\":\"fake-$reseed_nonce-work-calendar\"}" \
  '{pim_sync_token_personal: $p, pim_sync_token_work: $w, pim_sync_token_personal_calendar: $pc, pim_sync_token_work_calendar: $wc}' \
  >"$sandbox/reseed/plain.json"
jq -r 'to_entries[] | "\(.key): \(.value|tojson)"' "$sandbox/reseed/plain.json" >"$sandbox/reseed/plain.yaml"
"$bin_dir/sops" -e /dev/stdin <"$sandbox/reseed/plain.yaml" >"$cur_fixture" 2>"$logs_dir/reseed-fixture.err" || {
  echo "FAIL cannot build the reseed sops fixture: $(head -c 300 "$logs_dir/reseed-fixture.err" | tr '\n' ' ')"
  exit 1
}
pass "reseed fixture built (token values are runtime-generated fakes)"

echo "1. --reseed refuses the consent flags"
begin_leg
run_launcher --no-consent-flags "$lbin" ok --reseed --account personal
check "exit 1" test "$rc" -eq 1
check "the flag combination is named" grep -q 'takes none of the consent flags' "$log"
end_leg "reseed 1: consent flags refused"

echo "2. a rendered seed that differs from sops is refused, nothing is copied"
begin_leg
for n in "${reseed_names[@]}"; do printf '{"refresh_token":"stale"}\n' >"$cur_seed_dir/$n"; done
run_launcher --no-consent-flags "$lbin" ok --reseed
check "exit 1" test "$rc" -eq 1
check "the undeployed-seed cause is named" grep -q 'has not deployed the latest consent yet' "$log"
check "nothing was copied onto the stale seeds" test -z "$(ls -A "$cur_tokens_dir")"
end_leg "reseed 2: stale seed refused before any copy"

echo "3. fresh seeds, empty runtime dir: four copies, right mode and bytes"
begin_leg
for n in "${reseed_names[@]}"; do
  jq -j --arg key "${reseed_key[$n]}" '.[$key]' "$sandbox/reseed/plain.json" >"$cur_seed_dir/$n"
done
run_launcher --no-consent-flags "$lbin" ok --reseed
check "exit 0" test "$rc" -eq 0
check "four copies re-seeded" test "$(count ': re-seeded ')" -eq 4
check "the summary says 4 of 4" grep -q '4 of 4 token files re-seeded' "$log"
for n in "${reseed_names[@]}"; do
  check "$n byte-equals its seed" cmp -s "$cur_seed_dir/$n" "$cur_tokens_dir/$n"
  check "$n has mode 600" test "$(stat -c '%a' "$cur_tokens_dir/$n")" = "600"
done
check "no token value reached the output" test "$(grep -c "fake-$reseed_nonce" "$log" || true)" -eq 0
end_leg "reseed 3: four files re-seeded, 0600, byte-equal, no value printed"

echo "4. a second run changes nothing"
begin_leg
run_launcher --no-consent-flags "$lbin" ok --reseed
check "exit 0" test "$rc" -eq 0
check "all four already match" test "$(count 'already matches its seed')" -eq 4
check "the summary says 0 of 4" grep -q '0 of 4 token files re-seeded' "$log"
end_leg "reseed 4: idempotent"

echo "5. one drifted runtime copy is replaced, the other three are left alone"
begin_leg
printf '{"refresh_token":"rotated"}\n' >"$cur_tokens_dir/work.json"
run_launcher --no-consent-flags "$lbin" ok --reseed
check "exit 0" test "$rc" -eq 0
check "exactly one copy re-seeded" test "$(count ': re-seeded ')" -eq 1
check "the summary says 1 of 4" grep -q '1 of 4 token files re-seeded' "$log"
check "work.json byte-equals its seed again" cmp -s "$cur_seed_dir/work.json" "$cur_tokens_dir/work.json"
end_leg "reseed 5: drifted copy replaced"

echo "6. a missing seed file is named and stops the run"
begin_leg
mv "$cur_seed_dir/work-calendar.json" "$sandbox/reseed/away.json"
run_launcher --no-consent-flags "$lbin" ok --reseed
check "exit 1" test "$rc" -eq 1
check "the missing seed is named" grep -q 'seed missing: .*work-calendar.json' "$log"
end_leg "reseed 6: missing seed named"

echo "== restore section: --from-sops against the sandbox fixture (stale seeds, as on a host that cannot deploy)"
mv "$sandbox/reseed/away.json" "$cur_seed_dir/work-calendar.json"
for n in "${reseed_names[@]}"; do printf '{"refresh_token":"stale"}\n' >"$cur_seed_dir/$n"; done

echo "1. --from-sops refuses the consent flags, and --reseed beside it"
begin_leg
run_launcher --no-consent-flags "$lbin" ok --from-sops --account work
check "exit 1" test "$rc" -eq 1
check "the flag combination is named" grep -q 'takes none of the consent flags' "$log"
run_launcher --no-consent-flags "$lbin" ok --from-sops --reseed
check "exit 1 with --reseed beside it" test "$rc" -eq 1
check "the two modes are named" grep -q 'one of --reseed or --from-sops' "$log"
end_leg "restore 1: consent flags and --reseed refused"

echo "2. stale seeds, empty runtime dir: four copies from sops, right mode and bytes"
begin_leg
find "$cur_tokens_dir" -depth -delete
mkdir -m 700 "$cur_tokens_dir"
run_launcher --no-consent-flags "$lbin" ok --from-sops
check "exit 0" test "$rc" -eq 0
check "four copies restored" test "$(count ': restored ')" -eq 4
check "the summary says 4 of 4" grep -q '4 of 4 token files restored' "$log"
for n in "${reseed_names[@]}"; do
  check "$n byte-equals what sops holds" cmp -s <(jq -j --arg key "${reseed_key[$n]}" '.[$key]' "$sandbox/reseed/plain.json") "$cur_tokens_dir/$n"
  check "$n has mode 600" test "$(stat -c '%a' "$cur_tokens_dir/$n")" = "600"
done
check "no token value reached the output" test "$(grep -c "fake-$reseed_nonce" "$log" || true)" -eq 0
end_leg "restore 2: four files restored, 0600, byte-equal, no value printed"

echo "3. a second run changes nothing"
begin_leg
run_launcher --no-consent-flags "$lbin" ok --from-sops
check "exit 0" test "$rc" -eq 0
check "all four already match" test "$(count 'already matches sops')" -eq 4
check "the summary says 0 of 4" grep -q '0 of 4 token files restored' "$log"
end_leg "restore 3: idempotent"

echo "4. one dead runtime copy is replaced, the other three are left alone"
begin_leg
printf '{"refresh_token":"expired-or-revoked"}\n' >"$cur_tokens_dir/personal-calendar.json"
run_launcher --no-consent-flags "$lbin" ok --from-sops
check "exit 0" test "$rc" -eq 0
check "exactly one copy restored" test "$(count ': restored ')" -eq 1
check "the summary says 1 of 4" grep -q '1 of 4 token files restored' "$log"
check "personal-calendar.json equals what sops holds again" cmp -s <(jq -j --arg key "${reseed_key[personal-calendar.json]}" '.[$key]' "$sandbox/reseed/plain.json") "$cur_tokens_dir/personal-calendar.json"
end_leg "restore 4: dead copy replaced"

echo "5. --reseed still refuses the stale seed; with the seed a deploy renders it reads 'already matches'"
begin_leg
run_launcher --no-consent-flags "$lbin" ok --reseed
check "exit 1 on the stale seed" test "$rc" -eq 1
check "the undeployed-seed cause is named" grep -q 'has not deployed the latest consent yet' "$log"
for n in "${reseed_names[@]}"; do
  jq -j --arg key "${reseed_key[$n]}" '.[$key]' "$sandbox/reseed/plain.json" >"$cur_seed_dir/$n"
done
run_launcher --no-consent-flags "$lbin" ok --reseed
check "exit 0 with the rendered seeds" test "$rc" -eq 0
check "all four already match their seed" test "$(count 'already matches its seed')" -eq 4
end_leg "restore 5: a later --reseed sees nothing to do"

echo "6. a sops file without one token is named and nothing is copied"
begin_leg
jq 'del(.pim_sync_token_work_calendar)' "$sandbox/reseed/plain.json" |
  jq -r 'to_entries[] | "\(.key): \(.value|tojson)"' >"$sandbox/reseed/nocalendar.yaml"
"$bin_dir/sops" -e /dev/stdin <"$sandbox/reseed/nocalendar.yaml" >"$sandbox/reseed/nocalendar.fixture.yaml" 2>"$logs_dir/nocalendar.err" || {
  fail "cannot build the fixture without the calendar token: $(head -c 300 "$logs_dir/nocalendar.err" | tr '\n' ' ')"
}
cur_fixture="$sandbox/reseed/nocalendar.fixture.yaml"
find "$cur_tokens_dir" -depth -delete
mkdir -m 700 "$cur_tokens_dir"
run_launcher --no-consent-flags "$lbin" ok --from-sops
check "exit 1" test "$rc" -eq 1
check "the missing token is named" grep -q 'holds no token for pim_sync_token_work_calendar: nothing was copied' "$log"
check "nothing was copied" test -z "$(ls -A "$cur_tokens_dir")"
end_leg "restore 6: incomplete sops file named, nothing copied"

echo
audit_log_file "$master_log" false
if [ "$failures" -eq 0 ]; then
  echo "OK: $legs legs"
  exit 0
fi
echo "test-pim-sync-consent: $failures check(s) failed across $legs leg(s) passed"
exit 1
