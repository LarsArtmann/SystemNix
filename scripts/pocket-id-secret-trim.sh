#!/usr/bin/env bash
#
# Trims trailing newlines from the Pocket ID client secret files.
#
# A client secret file holds the secret and nothing else. systemd hands a
# credential's bytes as they are, and a reader that does not trim sends the
# newline as part of the secret: Pocket ID compares the bcrypt hash of the
# exact bytes and answers `invalid_client` (oauth2-proxy 7.15.6 reads its
# client secret file with os.ReadFile at use time; that was the forward-auth
# error page of every non-LAN client until 2026-12-23). The provisioner and
# the auto-rotation wrote every file with `printf '%s\n'`; they write the
# secret alone now, and the provisioner runs this script before every other
# step, so a file written before the fix, or restored from an old backup,
# cannot keep the newline.
#
# Per regular, non-hidden file of <secrets-dir>: while it ends in a newline
# and is longer than one byte, one byte is cut in place. The file keeps its
# inode, owner and mode, and its modification time is restored afterwards,
# because the rotation monitor and the regenerateSecretsFor guard read the
# file's age. A file without a trailing newline is not touched. A file that
# holds nothing but newlines is not a secret: it is left alone with a WARN.
#
# Usage:
#   pocket-id-secret-trim.sh <secrets-dir>
#   pocket-id-secret-trim.sh selftest
#
# Exit codes:
#   0  every file was examined; the trimmed ones are named on stdout
#   1  the directory is missing, or a file could not be trimmed
#   2  usage
set -euo pipefail

SELF_NAME="pocket-id-secret-trim"

log() { echo "$SELF_NAME: $*"; }
warn() { echo "$SELF_NAME: WARN: $*" >&2; }
die() {
  echo "$SELF_NAME: ERROR: $*" >&2
  exit 1
}

# The file's last byte as two lowercase hex digits; empty for an empty file.
last_byte() {
  tail -c 1 -- "$1" | od -An -tx1 | tr -d '[:space:]'
}

# Fails on its own: a caller may run it inside an `if`, where `set -e` is off.
trim_file() {
  local file=$1 stamp size name cut=0
  [ -f "$file" ] || return 0
  [ "$(last_byte "$file")" = "0a" ] || return 0
  size=$(stat -c %s -- "$file") || die "cannot read the size of $file"
  name=$(basename -- "$file")
  if [ "$size" -le 1 ]; then
    warn "$name holds nothing but a newline: not a secret, left alone"
    return 0
  fi
  stamp=$(stat -c %y -- "$file") || die "cannot read the time of $file"
  while [ "$(last_byte "$file")" = "0a" ] && [ "$(stat -c %s -- "$file")" -gt 1 ]; do
    truncate -s -1 -- "$file" || die "cannot trim $name"
    cut=$((cut + 1))
    [ "$cut" -lt "$size" ] || die "$name still ends in a newline after $cut cuts"
  done
  touch -d "$stamp" -- "$file" || die "cannot restore the time of $name"
  log "trimmed trailing newline: $name ($size bytes, now $(stat -c %s -- "$file"))"
}

trim_dir() {
  local dir=$1 f
  [ -d "$dir" ] || die "not a directory: $dir"
  for f in "$dir"/*; do
    [ -f "$f" ] || continue
    trim_file "$f"
  done
}

# ── selftest (no Pocket ID, no root) ────────────────────────────────────────
if [ "${1:-}" = "selftest" ]; then
  fail() {
    echo "$SELF_NAME: selftest: FAIL: $*" >&2
    exit 1
  }
  # The file's bytes as a string, trailing newlines included.
  bytes() {
    local got
    got=""
    IFS= read -r -d '' got < "$1" || true
    printf '%s' "$got"
  }
  scratch=$(mktemp -d)
  trap 'rm -rf "$scratch"' EXIT
  dir="$scratch/secrets"
  mkdir -p "$dir/subdir"
  # A fixed, sub-second time, written in a zone-independent form; the
  # assertions compare the file's own read-back, since `stat` shows it in
  # the zone of whoever runs the selftest (CET on the host, UTC in the build).
  fixed='2026-07-22 10:11:12.123456789 UTC'

  printf 's3cr3t-A\n' >"$dir/one-lf"
  chmod 640 "$dir/one-lf"
  touch -d "$fixed" "$dir/one-lf"
  printf 's3cr3t-B\n\n\n' >"$dir/many-lf"
  printf 'line-one\nline-two\n' >"$dir/interior-lf"
  printf 's3cr3t-C' >"$dir/no-lf"
  touch -d "$fixed" "$dir/no-lf"
  printf '\n' >"$dir/only-lf"
  : >"$dir/empty"
  printf 'x\n' >"$dir/.secret.client.AbC123"
  printf 'y\n' >"$dir/subdir/nested"

  # Control: the fixtures carry the defect this script exists for.
  [ "$(last_byte "$dir/one-lf")" = "0a" ] || fail "fixture one-lf does not end in a newline"
  [ "$(last_byte "$dir/no-lf")" = "43" ] || fail "fixture no-lf is not newline-free"

  before_inode=$(stat -c %i -- "$dir/one-lf")
  before_mtime=$(stat -c %y -- "$dir/one-lf")
  before_no_lf=$(stat -c '%s %y' -- "$dir/no-lf")
  out=$(trim_dir "$dir" 2>"$scratch/first.err")
  err=$(cat "$scratch/first.err")

  # One newline, several newlines, and a newline after an interior one: the secret alone remains.
  [ "$(bytes "$dir/one-lf")" = "s3cr3t-A" ] || fail "one-lf: content is not the secret alone"
  [ "$(bytes "$dir/many-lf")" = "s3cr3t-B" ] || fail "many-lf: content is not the secret alone"
  [ "$(bytes "$dir/interior-lf")" = $'line-one\nline-two' ] || fail "interior-lf: interior newline lost or trailing one kept"

  # In place: same inode, same mode, same modification time to the nanosecond.
  [ "$(stat -c %i -- "$dir/one-lf")" = "$before_inode" ] || fail "one-lf: inode changed"
  [ "$(stat -c %a -- "$dir/one-lf")" = "640" ] || fail "one-lf: mode changed"
  [ "$(stat -c %y -- "$dir/one-lf")" = "$before_mtime" ] || fail "one-lf: modification time changed"

  # Untouched: newline-free, newline-only, empty, hidden, nested.
  [ "$(stat -c '%s %y' -- "$dir/no-lf")" = "$before_no_lf" ] || fail "no-lf: a newline-free file was touched"
  [ "$(last_byte "$dir/only-lf")" = "0a" ] || fail "only-lf: changed"
  [ "$(stat -c %s -- "$dir/empty")" -eq 0 ] || fail "empty: changed"
  [ "$(stat -c %s -- "$dir/.secret.client.AbC123")" -eq 2 ] || fail "hidden temp file: changed"
  [ "$(stat -c %s -- "$dir/subdir/nested")" -eq 2 ] || fail "nested file: changed"

  # The report names exactly the trimmed files, with their byte counts.
  [ "$(printf '%s\n' "$out" | grep -c 'trimmed trailing newline: ')" -eq 3 ] || fail "report names not exactly three files: $out"
  printf '%s\n' "$out" | grep -q 'trimmed trailing newline: one-lf (9 bytes, now 8)' || fail "report lacks the byte counts: $out"
  if printf '%s\n' "$out" | grep -q 'only-lf'; then
    fail "report names a file that was not trimmed: $out"
  fi
  printf '%s\n' "$err" | grep -q 'WARN: only-lf holds nothing but a newline' || fail "the newline-only file is not named in a warning: $err"

  # Idempotent: a second run trims nothing and changes no time.
  out=$(trim_dir "$dir" 2>"$scratch/second.err")
  [ -z "$out" ] || fail "second run trimmed again: $out"
  [ "$(stat -c %y -- "$dir/one-lf")" = "$before_mtime" ] || fail "second run changed a time"

  # A file that cannot be written fails the run and is named.
  if [ "$(id -u)" -ne 0 ]; then
    printf 's3cr3t-D\n' >"$dir/blocked"
    chmod 444 "$dir/blocked"
    if (trim_dir "$dir") 2>"$scratch/blocked.err"; then
      fail "an unwritable file did not fail the run"
    fi
    grep -q 'blocked' "$scratch/blocked.err" || fail "the unwritable file is not named in the error"
  fi

  # A missing directory, and the usage errors.
  if (trim_dir "$scratch/missing") 2>"$scratch/missing.err"; then
    fail "a missing directory is not an error"
  fi
  grep -q 'not a directory' "$scratch/missing.err" || fail "the missing directory is not named in the error"
  rc=0
  bash "$0" 2>"$scratch/usage.err" || rc=$?
  [ "$rc" -eq 2 ] || fail "a call without arguments must exit 2, got $rc"
  grep -q 'usage:' "$scratch/usage.err" || fail "the usage error names no usage"
  rc=0
  bash "$0" a b 2>/dev/null || rc=$?
  [ "$rc" -eq 2 ] || fail "a call with two arguments must exit 2, got $rc"

  echo "$SELF_NAME selftest OK"
  exit 0
fi

# ── argument handling ───────────────────────────────────────────────────────
if [ $# -ne 1 ]; then
  echo "usage: $0 <secrets-dir> | selftest" >&2
  exit 2
fi
[ -d "$1" ] || die "not a directory: $1"

trim_dir "$1"
