#!/usr/bin/env bash
# test-subvol-backup-freshness.sh — fixture selftest for
# subvol-backup-freshness.sh.
#
# The regression it pins (2026-11-29): `btrfs receive` writes into the FINAL
# subvolume name, so a partial receive carries a fresh mtime and thousands of
# entries within seconds. The projects Gatus endpoint therefore read fresh=1
# for projects.20261129T1328 while the stream was still running. Only a
# read-only subvolume counts as a completed receive.
#
# Run through nix (checks.x86_64-linux.subvol-backup-freshness-selftest) so
# the tested bytes are the ones the units execute; bash on the host also works.
set -euo pipefail

here=$(cd "$(dirname "$0")" && pwd)
script="$here/subvol-backup-freshness.sh"
scratch=$(mktemp -d)
trap 'rm -rf "$scratch"' EXIT

fail() {
  echo "test-subvol-backup-freshness: FAIL: $*" >&2
  exit 1
}
pass() { echo "PASS $*"; }

# btrfs stub: `property get -ts PATH ro` reads a sidecar <PATH>.ro (a file
# NEXT TO the subvolume, so it never counts as a tree entry). No sidecar =
# complete (ro=true), the shape a finished receive has.
# The stub needs an ABSOLUTE interpreter: a nix build sandbox has no
# /usr/bin/env (the check failed exactly there on 2026-11-29 — the stub
# would not run, every candidate read as incomplete, and the age assertion
# caught it). Pin this bash's own path into the shebang.
{
  printf '#!%s\n' "$(command -v bash)"
  cat <<'EOF'
[ "${1:-}" = property ] && [ "${2:-}" = get ] && [ "${3:-}" = -ts ] || {
  echo "stub-btrfs: unsupported argv" >&2
  exit 2
}
path=${4:?subvolume path}
if [ -e "$path.ro" ]; then
  printf 'ro=%s\n' "$(cat "$path.ro")"
else
  printf 'ro=true\n'
fi
EOF
} >"$scratch/btrfs"
chmod +x "$scratch/btrfs"

now=$(date +%s)

# subvol <target> <name> <age-seconds> <entries> [ro-value]
subvol() {
  local target=$1 name=$2 age=$3 entries=$4 ro=${5:-} i=0
  mkdir -p "$target/$name"
  while [ "$i" -lt "$entries" ]; do
    : >"$target/$name/entry.$i"
    i=$((i + 1))
  done
  touch -d "@$((now - age))" "$target/$name"
  if [ -n "$ro" ]; then
    printf '%s\n' "$ro" >"$target/$name.ro"
  fi
}

new_case() {
  case_dir=$(mktemp -d "$scratch/case.XXXXXX")
  target="$case_dir/target"
  tf="$case_dir/textfile"
  mkdir -p "$target" "$tf"
  prom="$tf/projects_subvol_backup.prom"
}

run_collector() {
  bash "$script" \
    --dir "$target" \
    --prefix projects \
    --max-age 129600 \
    --min-entries 50 \
    --textfile-dir "$tf" \
    --now "$now" \
    --btrfs "$scratch/btrfs"
}

expect_line() {
  grep -qxF -- "$1" "$prom" || fail "$2: expected '$1' in $prom"
}

expect_absent() {
  if grep -qxF -- "$1" "$prom"; then fail "$2: '$1' must not be present in $prom"; fi
}

# --- 1. a completed, fresh, populated receive is the backup -------------
new_case
subvol "$target" projects.20261116T2310 600 60
run_collector
expect_line "projects_subvol_backup_scrape_errors 0" "complete-receive"
expect_line "projects_subvol_backup_last_age_seconds 600" "complete-receive"
expect_line "projects_subvol_backup_top_level_entries 60" "complete-receive"
expect_line "projects_subvol_backup_fresh 1" "complete-receive"
expect_line "projects_subvol_backup_incomplete_receives 0" "complete-receive"
pass "complete receive is fresh (age/entries/incomplete)"

# --- 2. an in-flight receive never displaces the completed backup ------
new_case
subvol "$target" projects.20261116T2310 600 60
subvol "$target" projects.20261129T1328 5 200 false
run_collector
expect_line "projects_subvol_backup_last_age_seconds 600" "partial-newer"
expect_line "projects_subvol_backup_top_level_entries 60" "partial-newer"
expect_line "projects_subvol_backup_fresh 1" "partial-newer"
expect_line "projects_subvol_backup_incomplete_receives 1" "partial-newer"
pass "partial receive is counted, not described (the 2026-11-29 phantom)"

# --- 3. only a partial receive: no completed backup at all -------------
new_case
subvol "$target" projects.20261129T1328 5 200 false
run_collector
expect_line "projects_subvol_backup_last_age_seconds -1" "partial-only"
expect_line "projects_subvol_backup_fresh 0" "partial-only"
expect_line "projects_subvol_backup_incomplete_receives 1" "partial-only"
expect_absent "projects_subvol_backup_top_level_entries 200" "partial-only"
pass "partial-only target reports no completed backup"

# --- 4. partial + stale complete: still red, age from the complete one --
new_case
subvol "$target" projects.20261101T2310 200000 60
subvol "$target" projects.20261129T1328 5 200 false
run_collector
expect_line "projects_subvol_backup_last_age_seconds 200000" "partial-and-stale"
expect_line "projects_subvol_backup_fresh 0" "partial-and-stale"
pass "stale complete behind a partial stays red with the honest age"

# --- 5. content floor still applies (an empty completed tree) -----------
new_case
subvol "$target" projects.20261116T2310 600 10
run_collector
expect_line "projects_subvol_backup_top_level_entries 10" "content-floor"
expect_line "projects_subvol_backup_fresh 0" "content-floor"
pass "content floor rejects an empty completed receive"

# --- 6. missing target is a scrape error, never a phantom fresh ---------
new_case
rmdir "$target"
run_collector
expect_line "projects_subvol_backup_scrape_errors 1" "missing-target"
expect_absent "projects_subvol_backup_fresh 0" "missing-target"
expect_absent "projects_subvol_backup_fresh 1" "missing-target"
pass "missing target publishes scrape_errors 1 and no fresh metric"

# --- 7. no temp files left behind --------------------------------------
for leftover in "$tf"/.projects*; do
  [ -e "$leftover" ] || continue
  fail "collector left a hidden temp file in the textfile dir: $leftover"
done
pass "no hidden temp files left in the textfile dir"

# --- 8. usage contract --------------------------------------------------
usage_fails() {
  if bash "$script" "$@" >/dev/null 2>&1; then fail "expected usage exit 64 for: $*"; fi
}
usage_fails --prefix projects --max-age 1 --min-entries 1 --textfile-dir "$tf"
usage_fails --dir "$target" --prefix projects --max-age nope --min-entries 1 --textfile-dir "$tf"
usage_fails --dir "$target" --prefix projects --max-age 1 --min-entries -1 --textfile-dir "$tf"
usage_fails --dir "$target" --prefix projects --max-age 1 --min-entries 1 --textfile-dir "$tf" --bogus
pass "usage errors exit 64"

echo "test-subvol-backup-freshness: PASS"
