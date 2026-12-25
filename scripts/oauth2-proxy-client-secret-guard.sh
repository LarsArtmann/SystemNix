#!/usr/bin/env bash
#
# Start-time check of the client secret oauth2-proxy reads.
#
# oauth2-proxy reads its client secret file with os.ReadFile at use time and
# sends the bytes as they are, and systemd hands a LoadCredential the file's
# bytes as they are. A trailing whitespace byte, such as the newline the
# Pocket ID provisioner wrote until 2026-12-23, is sent as part of the
# secret. Pocket ID compares the bcrypt hash of the exact bytes: the sign-in
# passes and the token exchange fails with `invalid_client`, so every client
# outside the LAN lands on the error page of every forward-auth vHost while
# the unit itself is healthy. This check makes the unit refuse to start on
# such a credential, with the reason in its journal.
#
# The unit runs it as the service user, so it reads the credential copy
# (the `%d/client-secret` of ExecStart), which is what the process reads.
#
# Usage:
#   oauth2-proxy-client-secret-guard.sh          (run by the unit)
#   oauth2-proxy-client-secret-guard.sh selftest
#
# Exit codes:
#   0  the credential holds the secret alone
#   1  the credential is missing, empty, or ends in a whitespace byte
#   2  usage
set -euo pipefail

SELF_NAME="oauth2-proxy-client-secret-guard"
RUNBOOK="docs/services/pocket-id.md"

fail() {
  echo "oauth2-proxy: $*" >&2
  exit 1
}

# The file's last byte as two lowercase hex digits; empty for an empty file.
last_byte() {
  tail -c 1 -- "$1" | od -An -tx1 | tr -d '[:space:]'
}

check() {
  local file=$1 last
  if [ ! -f "$file" ]; then
    fail "the client secret credential is missing or unreadable ($file). The unit needs the credential client-secret, loaded from /var/lib/pocket-id/client-secrets/oauth2-proxy. Runbook: $RUNBOOK"
  fi
  if [ ! -s "$file" ]; then
    fail "the client secret credential is empty ($file). Runbook: $RUNBOOK"
  fi
  last=$(last_byte "$file")
  case "$last" in
  09 | 0a | 0b | 0c | 0d | 20)
    fail "the client secret credential ends in a whitespace byte (0x$last), and oauth2-proxy sends a credential's bytes as they are: Pocket ID answers invalid_client at the token exchange, the error page of every forward-auth vHost (2026-12-23). A client secret file holds exactly the secret. Fix: pocket-id-provision trims a trailing newline from its secret files when it starts, so restart it and then this unit; any other trailing byte is removed by hand in /var/lib/pocket-id/client-secrets/oauth2-proxy. Runbook: $RUNBOOK"
    ;;
  esac
  echo "oauth2-proxy: client secret credential holds $(stat -c %s -- "$file") bytes and no trailing whitespace"
}

# ── selftest (no Pocket ID, no systemd) ─────────────────────────────────────
if [ "${1:-}" = "selftest" ]; then
  selftest_fail() {
    echo "$SELF_NAME: selftest: FAIL: $*" >&2
    exit 1
  }
  scratch=$(mktemp -d)
  trap 'rm -rf "$scratch"' EXIT
  CREDENTIALS_DIRECTORY="$scratch/creds"
  export CREDENTIALS_DIRECTORY
  mkdir -p "$CREDENTIALS_DIRECTORY"
  secret="$CREDENTIALS_DIRECTORY/client-secret"

  # Runs the check the way the unit does and reports its exit code; stderr lands in $scratch/err.
  verdict() {
    local rc=0
    (check "$secret") >"$scratch/out" 2>"$scratch/err" || rc=$?
    printf '%s' "$rc"
  }
  expect_refusal() {
    local label=$1
    [ "$(verdict)" = "1" ] || selftest_fail "$label: the credential was accepted"
    grep -q "$2" "$scratch/err" || selftest_fail "$label: the message lacks '$2': $(cat "$scratch/err")"
  }

  printf 's3cr3t\n' >"$secret"
  [ "$(last_byte "$secret")" = "0a" ] || selftest_fail "the newline fixture does not end in a newline"
  expect_refusal "newline" "0x0a"
  grep -q 'invalid_client' "$scratch/err" || selftest_fail "the message does not name the symptom"
  grep -q 'pocket-id-provision' "$scratch/err" || selftest_fail "the message does not name the fix"
  grep -q "$RUNBOOK" "$scratch/err" || selftest_fail "the message does not name the runbook"

  printf 's3cr3t\r' >"$secret"
  expect_refusal "carriage return" "0x0d"
  printf 's3cr3t ' >"$secret"
  expect_refusal "space" "0x20"
  printf 's3cr3t\t' >"$secret"
  expect_refusal "tab" "0x09"

  : >"$secret"
  expect_refusal "empty" "empty"
  rm -f "$secret"
  expect_refusal "missing" "missing"

  printf 's3cr3t' >"$secret"
  [ "$(verdict)" = "0" ] || selftest_fail "a newline-free credential was refused: $(cat "$scratch/err")"
  grep -q 'holds 6 bytes and no trailing whitespace' "$scratch/out" || selftest_fail "the pass line lacks the byte count: $(cat "$scratch/out")"
  if grep -q 's3cr3t' "$scratch/out"; then
    selftest_fail "the pass line prints the secret"
  fi
  [ ! -s "$scratch/err" ] || selftest_fail "the pass prints to stderr: $(cat "$scratch/err")"

  rc=0
  (
    unset CREDENTIALS_DIRECTORY
    exec bash "$0"
  ) 2>"$scratch/env.err" || rc=$?
  [ "$rc" -eq 1 ] || selftest_fail "without CREDENTIALS_DIRECTORY the check must exit 1, got $rc"
  grep -q 'CREDENTIALS_DIRECTORY' "$scratch/env.err" || selftest_fail "the message does not name the missing variable"

  rc=0
  bash "$0" unexpected 2>/dev/null || rc=$?
  [ "$rc" -eq 2 ] || selftest_fail "an unknown argument must exit 2, got $rc"

  echo "$SELF_NAME selftest OK"
  exit 0
fi

# ── the unit's run ──────────────────────────────────────────────────────────
if [ $# -ne 0 ]; then
  echo "usage: $0 | selftest" >&2
  exit 2
fi
if [ -z "${CREDENTIALS_DIRECTORY:-}" ]; then
  fail "CREDENTIALS_DIRECTORY is not set: this check belongs in the ExecStartPre of a unit that loads the credential client-secret. Runbook: $RUNBOOK"
fi

check "$CREDENTIALS_DIRECTORY/client-secret"
