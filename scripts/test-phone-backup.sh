#!/usr/bin/env bash
# Selftest of scripts/phone-backup.sh, the tool that copies a phone's shared
# storage to the HDD pool over adb and then proves what landed.
#
# The verdicts ARE the product. A copy that calls a file whole that is not,
# that leaves the rest of a directory behind because one file in it was
# refused, that waits forever on a transfer that stopped writing or on a
# listing that says nothing, that hard links a changed file to an old copy,
# or that calls a run clean while files are missing looks exactly like a
# good run on the terminal. So every
# leg asserts what the script DID (the tree on the "pool", the files it
# leaves, the exit code) and what it WROTE (its output), and the mutation
# legs at the end remove one guard each and prove that the case built for it
# then fails.
#
# Run: bash scripts/test-phone-backup.sh [case ...]
#   "mutations" runs the mutation legs and the control alone (they prove
#   something only over cases that are green).
#   No phone, no pool and no root: a fake adb answers over a fixture tree
#   with the calls the script makes (devices, get-state, shell, exec-out,
#   pull; for the tables the shell may read, content query and settings
#   list over pipe-separated tables of the case). The "phone" is a
#   directory behind a symlink, as /sdcard is on a
#   phone (read on a Motorola edge 60: find follows a path it was given only
#   when it ends in a slash); two wrappers around the host's find and stat
#   play the paths Android keeps from adb. One leg needs a
#   directory the user may not write to and is skipped when the suite runs
#   as root.
set -uo pipefail

REPO_ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
# PHONE_BACKUP_SCRIPT and the case arguments let the mutation legs run ONE
# case against a mutated copy of the script.
BACKUP_SCRIPT="${PHONE_BACKUP_SCRIPT:-$REPO_ROOT/scripts/phone-backup.sh}"

WORK="$(mktemp -d "${TMPDIR:-/tmp}/phone-backup-selftest.XXXXXX")"
# PHONE_BACKUP_SELFTEST_KEEP=1 leaves the work directory (the fixture phones,
# every run's output) behind for a look at what a failing assertion saw.
if [ -z "${PHONE_BACKUP_SELFTEST_KEEP:-}" ]; then
  trap 'rm -rf "$WORK"' EXIT
fi

TEST_FAILURES=0

fail() {
  echo "  FAIL $*"
  TEST_FAILURES=$((TEST_FAILURES + 1))
}

expect_eq() {
  local got="$1" want="$2" desc="$3"
  if [ "$got" = "$want" ]; then
    echo "  ok   $desc"
  else
    fail "$desc"
    echo "       want: [$want]"
    echo "       got:  [$got]"
  fi
}

expect_ne() {
  if [ "$1" != "$2" ]; then
    echo "  ok   $3"
  else
    fail "$3 (both: [$1])"
  fi
}

expect_file() {
  if [ -e "$1" ] || [ -L "$1" ]; then echo "  ok   $2"; else fail "$2 (missing: $1)"; fi
}

expect_no_file() {
  if [ -e "$1" ] || [ -L "$1" ]; then fail "$2 (present: $1)"; else echo "  ok   $2"; fi
}

# A fixed string inside a file. These read the file itself, never a pipe, so
# no match can be lost to SIGPIPE under pipefail.
file_has() {
  if grep -qF -- "$1" "$2" 2>/dev/null; then echo "  ok   $3"; else fail "$3 ($2 does not contain: $1)"; fi
}

file_lacks() {
  if grep -qF -- "$1" "$2" 2>/dev/null; then fail "$3 ($2 contains: $1)"; else echo "  ok   $3"; fi
}

# The output of the last run.
out_has() {
  file_has "$1" "$CASE_OUT" "$2"
}

out_lacks() {
  file_lacks "$1" "$CASE_OUT" "$2"
}

# The regular files under a directory, relative and sorted.
tree_files() {
  (cd -- "$1" && find . -type f | sed 's|^\./||' | LC_ALL=C sort)
}

# How many lines of a file start with a word.
count_starting() {
  local total=0 line
  while IFS= read -r line; do
    case "$line" in
    "$1"*) total=$((total + 1)) ;;
    esac
  done <"$2"
  printf '%s\n' "$total"
}

# The state the verdict gives one file.
verdict_state() {
  local state rel
  while IFS=$'\t' read -r state _ _ rel; do
    if [ "$rel" = "$2" ]; then
      printf '%s\n' "$state"
      return 0
    fi
  done <"$1/_meta/verdict.tsv"
  printf 'not-in-the-verdict\n'
  return 0
}

expect_le() {
  if [ "$1" -le "$2" ]; then echo "  ok   $3"; else fail "$3 (got: $1, at most: $2)"; fi
}

# Two files with the same bytes.
expect_same() {
  if cmp -s -- "$1" "$2"; then echo "  ok   $3"; else fail "$3 ($1 and $2 differ)"; fi
}

# What arrived before a run stopped is on the pool and in its journal: some
# of the phone, not all of it. Which files arrived depends on the order the
# phone lists them in, so the count is read here, not fixed; it lands in
# ARRIVED for the assertions that follow.
expect_arrived() {
  ARRIVED=$(count_files "$1/files")
  if [ "$ARRIVED" -ge 1 ] && [ "$ARRIVED" -lt "${#BASE_FILES[@]}" ]; then
    echo "  ok   what arrived before the stop is on the pool ($ARRIVED file(s))"
  else
    fail "what arrived before the stop is on the pool (got: $ARRIVED of ${#BASE_FILES[@]})"
  fi
  expect_eq "$(count_lines "$1/_meta/done.tsv")" "$ARRIVED" "the journal names exactly those"
}

# The regular files under a directory, by count (a name with a newline is
# one file).
count_files() {
  local total=0
  while IFS= read -r -d '' _; do
    total=$((total + 1))
  done < <(find "$1" -type f -print0 2>/dev/null)
  printf '%s\n' "$total"
}

# How many lines of a file end with ": OK", what sha256sum -c prints for a
# file whose bytes are the ones its manifest names.
count_ok() {
  local total=0 line
  while IFS= read -r line; do
    case "$line" in
    *": OK") total=$((total + 1)) ;;
    esac
  done <"$1"
  printf '%s\n' "$total"
}

# ---- the fake adb ----

make_fake_adb() {
  local fake="$WORK/fake"
  mkdir -p "$fake/bin" "$fake/devbin"
  cat >"$fake/bin/adb" <<'ADB'
#!/usr/bin/env bash
# fake adb: the calls scripts/phone-backup.sh makes, answered over a directory.
set -uo pipefail
root="${FAKE_PHONE_ROOT:?}"
cfg="${FAKE_PHONE_DIR:?}"
devbin=$(dirname "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)")/devbin

is_listed() {  # list file, a path relative to the phone tree
  [ -s "$1" ] || return 1
  grep -cxF -- "$2" "$1" >/dev/null 2>&1
}

# Counts a call in a file and prints the new count.
nth_call() {
  local count
  count=$(( $(cat "$1" 2>/dev/null || echo 0) + 1 ))
  echo "$count" >"$1"
  printf '%s\n' "$count"
}

state() {
  if [ -f "$cfg/state" ]; then
    while IFS= read -r line; do
      printf '%s\n' "$line"
    done <"$cfg/state"
  else
    echo device
  fi
}

# /sdcard/x -> <phone tree>/x, /data/app/x -> <cfg>/data-app/x
to_path() {
  case "$1" in
  /sdcard/*) printf '%s/%s\n' "$root" "${1#/sdcard/}" ;;
  /data/app/*) printf '%s/data-app/%s\n' "$cfg" "${1#/data/app/}" ;;
  *) printf '%s\n' "$1" ;;
  esac
}

# A path the script gave, relative to where it starts (sdcard, data/app or apk).
to_rel() {
  case "$1" in
  /sdcard/*) printf '%s\n' "${1#/sdcard/}" ;;
  /data/app/*) printf 'apk:%s\n' "${1#/data/app/}" ;;
  *) printf '%s\n' "$1" ;;
  esac
}

getprop() {
  case "$1" in
  ro.product.marketname | ro.product.model) echo "Fixture Phone X2" ;;
  ro.product.brand) echo fixture ;;
  ro.product.manufacturer) echo Fixture ;;
  ro.product.device) echo fixturex2 ;;
  ro.product.name) echo fixture_retail ;;
  ro.build.version.release) echo 17 ;;
  ro.build.version.sdk) echo 37 ;;
  ro.build.version.security_patch) echo 2026-12-05 ;;
  ro.build.display.id) echo FXP31.17-12 ;;
  ro.serialno)
    if [ "${serial:-FAKEPHONE1}" != FAKEPHONE1 ] && [ -f "$cfg/two-phones.txt" ]; then echo FAKEPHONE2; else echo FAKEPHONE1; fi
    ;;
  *) echo "" ;;
  esac
}

pm() {
  case "$*" in
  "list packages -3 -f")
    echo "package:/data/app/~~aA==/com.fixture.app-bB==/base.apk=com.fixture.app"
    ;;
  "list packages -f")
    echo "package:/data/app/~~aA==/com.fixture.app-bB==/base.apk=com.fixture.app"
    echo "package:/system/priv-app/FixtureSystem/FixtureSystem.apk=com.fixture.system"
    ;;
  *) echo "error: unknown command" >&2; return 1 ;;
  esac
}

dumpsys() {
  echo "Packages:"
  echo "  Package [com.fixture.app] (abcdefghijklmnopqrstuvwxyz):"
}

df() {
  echo "Filesystem 1K-blocks Used Available Use% Mounted on"
  echo "/data/media/0 120000000 64000000 56000000 54% /storage/emulated"
}

# A cell of a table with its escapes read (\n a line break, \t a tab, \\
# a backslash): the value a provider holds.
fake_cell() {
  local s="$1" mark=$'\x01'
  if [[ $s == *\\* ]]; then
    while [[ $s == *"$mark"* ]]; do mark="$mark"$'\x01'; done
    s=${s//\\\\/"$mark"}
    s=${s//\\n/$'\n'}
    s=${s//\\t/$'\t'}
    s=${s//"$mark"/\\}
  fi
  printf '%s' "$s"
}

# content query --uri <uri> [--projection _id | --projection '_id:<column>']:
# a table of
# $cfg/records printed the way the phone's content command prints one (the
# name|uri pairs are the tool's): "Row: N key=value, key=value", a value as
# it is, so that a line break inside one is a line of its own. Without a
# table the phone keeps the provider from adb. A column named in
# <table>.refused-columns is refused on its own; one named in <table>.short
# loses its last row; a table named in records-stall.txt says nothing; with
# <table>.cut-after the phone's answer ends after that column; a row in
# <table>.extra-row (pipe-separated, like the table) is printed at the end
# of every column's answer, as a row that came while the table was read;
# with <table>.whole-short (a number) the whole answer holds only that many
# rows and ends with the provider's error text, as one the phone cut short.
content() {
  local uri="" projection="" name="" table="" line column index=-1 limit n out
  local -a names=() rows=() cells=()
  while [ "$#" -gt 0 ]; do
    case "$1" in
    --uri) uri="$2" ;;
    --projection) projection="$2" ;;
    esac
    shift
  done
  case "$uri" in
  content://sms) name=sms ;;
  content://mms) name=mms ;;
  content://mms/part) name=mms-parts ;;
  content://call_log/calls) name=calls ;;
  content://com.android.contacts/contacts) name=contacts ;;
  content://com.android.contacts/raw_contacts) name=contacts-raw ;;
  content://com.android.contacts/data) name=contacts-data ;;
  content://com.android.contacts/groups) name=contact-groups ;;
  content://com.android.calendar/calendars) name=calendars ;;
  content://com.android.calendar/events) name=calendar-events ;;
  content://com.android.calendar/reminders) name=calendar-reminders ;;
  content://com.android.calendar/attendees) name=calendar-attendees ;;
  content://user_dictionary) name=user-dictionary ;;
  *) echo "fake adb: unknown provider: $uri" >&2; return 1 ;;
  esac
  if is_listed "$cfg/records-stall.txt" "$name"; then sleep "${FAKE_STALL_SLEEP:-6}"; fi
  # The real command names the provider by its authority, and leaves the
  # exit code at 0: its error goes to stderr alone.
  authority=${uri#content://}
  authority=${authority%%/*}
  table="$cfg/records/$name.table"
  if [ ! -f "$table" ]; then
    echo "Error while accessing provider:$authority"
    echo "java.lang.SecurityException: Permission Denial: opening provider $authority from uid 2000 requires a permission the adb shell does not have"
    return 0
  fi
  IFS='|' read -r -a names <"$table"
  mapfile -t rows < <(tail -n +2 "$table")
  if [ "${#rows[@]}" -eq 0 ]; then
    echo "No result found."
    return 0
  fi
  if [ -n "$projection" ]; then
    column=${projection#_id:}
    COLUMN_N=$((COLUMN_N + 1))
    if [ "$projection" = _id ]; then
      # The ids alone: a row per line and nothing else.
      n=0
      for line in "${rows[@]}"; do
        printf 'Row: %s _id=%s\n' "$n" "${line%%|*}"
        n=$((n + 1))
      done
      return 0
    fi
    for index in "${!names[@]}"; do
      if [ "${names[$index]}" = "$column" ]; then break; fi
    done
    if [ "${names[$index]}" != "$column" ] || is_listed "$cfg/records/$name.refused-columns" "$column"; then
      echo "Error while accessing provider:$authority"
      echo "java.lang.IllegalArgumentException: Invalid column $column"
      return 0
    fi
    limit=${#rows[@]}
    if is_listed "$cfg/records/$name.short" "$column"; then limit=$((limit - 1)); fi
    n=0
    while [ "$n" -lt "$limit" ]; do
      IFS='|' read -r -a cells <<<"${rows[$n]}"
      printf 'Row: %s _id=%s, %s=' "$n" "${cells[0]}" "$column"
      fake_cell "${cells[$index]-}"
      printf '\n'
      n=$((n + 1))
    done
    if [ -f "$cfg/records/$name.extra-row" ]; then
      IFS='|' read -r -a cells <"$cfg/records/$name.extra-row"
      printf 'Row: %s _id=%s, %s=' "$limit" "${cells[0]}" "$column"
      fake_cell "${cells[$index]-}"
      printf '\n'
    fi
    if [ -f "$cfg/records/$name.cut-after" ] && [ "$COLUMN_N" -ge "$(cat "$cfg/records/$name.cut-after")" ]; then exit 0; fi
    return 0
  fi
  limit=${#rows[@]}
  if [ -f "$cfg/records/$name.whole-short" ]; then limit=$(cat "$cfg/records/$name.whole-short"); fi
  n=0
  for line in "${rows[@]}"; do
    [ "$n" -lt "$limit" ] || break
    IFS='|' read -r -a cells <<<"$line"
    printf 'Row: %s ' "$n"
    for index in "${!names[@]}"; do
      if [ "$index" -gt 0 ]; then printf ', '; fi
      printf '%s=' "${names[$index]}"
      fake_cell "${cells[$index]-}"
    done
    printf '\n'
    n=$((n + 1))
  done
  if [ "$limit" -lt "${#rows[@]}" ]; then echo "Error while accessing provider:$authority"; fi
  return 0
}

# settings list <namespace>: the settings list of the fixture, or one line.
settings() {
  if [ "${1:-}" != list ]; then
    echo "fake adb: unsupported call: settings $*" >&2
    return 1
  fi
  if [ -f "$cfg/records/settings-$2.txt" ]; then cat "$cfg/records/settings-$2.txt"; else echo "fixture_setting=1"; fi
}

# A string for a sed expression: its regex characters mean themselves.
sed_literal() {
  local s="$1"
  s=${s//\\/\\\\}
  s=${s//|/\\|}
  s=${s//./\\.}
  s=${s//[/\\[}
  s=${s//\*/\\*}
  s=${s//\^/\\^}
  s=${s//\$/\\\$}
  printf '%s' "$s"
}

# The command as the phone's shell runs it, over the fixture tree. What it
# prints names the phone's own paths again (/sdcard, /data/app).
run_phone() {
  local cmd="$1" out rc=0
  cmd=${cmd//\/sdcard/"$root"}
  cmd=${cmd//\/data\/app/"$cfg/data-app"}
  out="$cfg/stdout.$$"
  # In a subshell, as a command of the phone runs on its own: one that ends
  # the shell it is in (a batch cut short) ends only that.
  (PATH="$devbin:$PATH"; eval "$cmd") >"$out"
  rc=$?
  sed -e "s|$(sed_literal "$cfg/data-app")|/data/app|g" -e "s|$(sed_literal "$root")|/sdcard|g" "$out"
  rm -f -- "$out"
  return "$rc"
}

do_pull() {
  [ "$1" = -a ] && shift
  local count=$# target="${!#}" remote rel src dst copied=0
  local remotes=("${@:1:$((count - 1))}")
  mkdir -p -- "$target"
  # With hang-after every call from the Nth completed one on is a transfer
  # that never ends (the signal leg).
  if [ -f "$cfg/hang-after" ] && [ "$(pull_calls)" -ge "$(cat "$cfg/hang-after")" ]; then
    printf '%s\n' "${remotes[0]}" >>"$cfg/pulls.log"
    sleep "${FAKE_HANG_SLEEP:-60}"
    return 1
  fi
  for remote in "${remotes[@]}"; do
    rel=$(to_rel "$remote")
    printf '%s\n' "${remote//$'\n'/\\n}" >>"$cfg/pulls.log"
    if is_listed "$cfg/vanish.txt" "$rel"; then
      src=$(to_path "$remote")
      mkdir -p -- "$cfg/vanished"
      mv -- "$src" "$cfg/vanished/${remote##*/}" 2>/dev/null
      echo "adb: error: failed to stat remote object '$remote': No such file or directory" >&2
      return 1
    fi
    if is_listed "$cfg/stall.txt" "$rel"; then
      src=$(to_path "$remote")
      # A transfer that writes the start of the file and then goes quiet.
      if [ -e "$src" ]; then head -c 100 "$src" >"$target/${remote##*/}" 2>/dev/null; fi
      sleep "${FAKE_STALL_SLEEP:-6}"
      echo "adb: error: failed to copy remote '$remote': read failed" >&2
      return 1
    fi
    if is_listed "$cfg/refused.txt" "$rel"; then
      # A file adb may see but not read (the listing gave its size).
      echo "adb: error: failed to stat remote object '$remote': Permission denied" >&2
      return 1
    fi
    src=$(to_path "$remote")
    if [ ! -e "$src" ]; then
      echo "adb: error: failed to stat remote object '$remote': No such file or directory" >&2
      return 1
    fi
    cp -p -- "$src" "$target/${remote##*/}" || return 1
    copied=$((copied + 1))
  done
  echo "$copied file(s) pulled."
  # The unplug-after and hang-after lists count completed calls.
  printf '%s\n' "$(( $(pull_calls) + 1 ))" >"$cfg/pull-calls"
  if [ -f "$cfg/unplug-after" ] && [ "$(pull_calls)" -ge "$(cat "$cfg/unplug-after")" ]; then
    echo none >"$cfg/state"
  fi
  return 0
}

# How many pull calls the fake has completed.
pull_calls() {
  local calls=0
  if [ -f "$cfg/pull-calls" ]; then
    read -r calls <"$cfg/pull-calls" || calls=0
  fi
  printf '%s\n' "$calls"
}

if [ "${1:-}" = devices ]; then
  echo "List of devices attached"
  if [ "$(state)" != none ]; then
    echo "FAKEPHONE1 $(state) usb:1-1 product:fixture device:fixture model:Fixture_Phone transport_id:1"
  fi
  # With two-transports.txt the same phone is listed a second time, the way
  # a phone with its wireless debugging on is (its Wi-Fi transport has no
  # usb: field); with two-phones.txt the second line is another phone.
  if [ -f "$cfg/two-transports.txt" ] || [ -f "$cfg/two-phones.txt" ]; then
    echo "adb-192.168.1.150-37123._adb-tls-connect._tcp. $(state) product:fixture device:fixture model:Fixture_Phone transport_id:2"
  fi
  exit 0
fi
if [ "${1:-}" != -s ]; then
  echo "fake adb: unsupported call: $*" >&2
  exit 2
fi
shift
serial="$1"
shift
if [ "$(state)" = none ]; then
  echo "adb: device '$serial' not found" >&2
  exit 1
fi
case "$1" in
get-state)
  # A blink: the call a case names in blink-at.txt (the Nth call, counted in
  # getstate-n), or the first call after a pull met one (blink-once, which a
  # pull in blink-pull.txt sets), answers as a phone that is gone, once.
  blink=0
  if [ -f "$cfg/blink-at.txt" ] && [ "$(nth_call "$cfg/getstate-n")" = "$(cat "$cfg/blink-at.txt")" ]; then blink=1; fi
  if [ -f "$cfg/blink-once" ]; then
    rm -f -- "$cfg/blink-once"
    blink=1
  fi
  if [ "$blink" = 1 ]; then
    echo "adb: device '$serial' not found" >&2
    exit 1
  fi
  if [ "$(state)" = device ]; then
    echo device
  else
    echo "error: device unauthorized." >&2
    exit 1
  fi
  ;;
shell | exec-out)
  shift
  [ "${1:-}" = -T ] && shift
  if [ "$(state)" != device ]; then
    echo "error: device unauthorized." >&2
    exit 1
  fi
  # A unit in noise.txt gets a message from its listing that the tool cannot
  # read, as a phone with other tools than expected would say.
  case "$*" in
  "find '/sdcard/"*" -type f -print0 | xargs"*)
    unit=${*#*\'}
    unit=${unit#/sdcard/}
    unit=${unit%%\'*}
    # A unit in listing-stall.txt gets a listing that says nothing for a
    # while: a transport that went silent.
    if is_listed "$cfg/listing-stall.txt" "$unit"; then
      sleep "${FAKE_STALL_SLEEP:-6}"
    fi
    if is_listed "$cfg/noise.txt" "$unit"; then
      echo "xargs: Unknown option r" >&2
    fi
    ;;
  "find '/sdcard"*" -mindepth 1 -maxdepth 1 -print0")
    # With discover-noise.txt the phone's answer to a listing of its entries
    # carries a message that is not a refusal (a transport that hiccuped).
    if [ -f "$cfg/discover-noise.txt" ]; then echo "error: closed" >&2; fi
    ;;
  "find '/sdcard/"*" -type d -print0")
    # A unit in dirs-noise.txt gets a message that is not a refusal from its
    # listing of directories.
    unit=${*#*\'}
    unit=${unit#/sdcard/}
    unit=${unit%%\'*}
    if is_listed "$cfg/dirs-noise.txt" "$unit"; then echo "error: closed" >&2; fi
    ;;
  esac
  # The columns of the table whose batch the fake is answering, counted per
  # command of the phone.
  COLUMN_N=0
  printf '%s\n' "$*" >>"$cfg/shell-commands.log"
  run_phone "$*"
  ;;
pull)
  if [ "$(state)" != device ]; then
    echo "error: device unauthorized." >&2
    exit 1
  fi
  if [ -f "$cfg/blink-pull.txt" ] && [ "$(nth_call "$cfg/pull-n")" = "$(cat "$cfg/blink-pull.txt")" ]; then
    : >"$cfg/blink-once"
    echo "adb: device '$serial' not found" >&2
    exit 1
  fi
  echo "$serial" >>"$cfg/pull-serials.log"
  do_pull "${@:2}"
  ;;
*)
  echo "fake adb: unsupported call: $*" >&2
  exit 2
  ;;
esac
ADB
  cat >"$fake/devbin/find" <<'FIND'
#!/usr/bin/env bash
# The phone's find: the host's find, which cannot enter the phone's hidden
# directories (one path relative to the phone tree per line of the list).
# It complains the way toybox does (read on 0.8.15): the directory it was
# told to search unquoted and nothing else, an entry below it quoted.
set -uo pipefail
real="@REAL_FIND@"
hidden="${FAKE_PHONE_HIDDEN:-}"
start="$1"
shift
prune=() depth_one=0 previous=""
for entry in "$@"; do
  if [ "$previous" = -maxdepth ] && [ "$entry" = 1 ]; then depth_one=1; fi
  previous="$entry"
done
if [ -n "$hidden" ] && [ -s "$hidden" ]; then
  while IFS= read -r entry; do
    [ -n "$entry" ] || continue
    dir="${FAKE_PHONE_ROOT:?}/$entry"
    [ -d "$dir" ] || continue
    if [ "$dir" = "$start" ]; then
      echo "find: /sdcard/$entry: Permission denied" >&2
      exit 1
    fi
    if [ "$depth_one" = 0 ] && [[ "$dir" == "$start"/* ]]; then
      echo "find: '/sdcard/$entry': Permission denied" >&2
    fi
    prune+=(-path "$dir/*" -o)
  done <"$hidden"
fi
if [ "${#prune[@]}" -gt 0 ]; then
  exec "$real" "$start" \( "${prune[@]:0:$(( ${#prune[@]} - 1 ))}" \) -prune -o "$@"
fi
exec "$real" "$start" "$@"
FIND
  cat >"$fake/devbin/stat" <<'STAT'
#!/usr/bin/env bash
# The phone's stat: the host's stat, which refuses the phone's denied files.
set -uo pipefail
real="@REAL_STAT@"
denied="${FAKE_PHONE_DENIED:-}"
keep=()
# list file, a path relative to the phone tree
is_listed() {
  [ -s "$1" ] || return 1
  grep -cxF -- "$2" "$1" >/dev/null 2>&1
}
for argument in "$@"; do
  case "$argument" in
  -*) keep+=("$argument") ;;
  *)
    if is_listed "$denied" "${argument#"${FAKE_PHONE_ROOT:?}"/}"; then
      echo "stat: '/sdcard/${argument#"${FAKE_PHONE_ROOT:?}"/}': Permission denied" >&2
    else
      keep+=("$argument")
    fi
    ;;
  esac
done
[ "${#keep[@]}" -gt 0 ] || exit 1
exec "$real" "${keep[@]}"
STAT
  sed -i "s|@REAL_FIND@|$(command -v find)|; s|@REAL_STAT@|$(command -v stat)|" "$fake/devbin/find" "$fake/devbin/stat"
  # The bash that runs this suite runs the three too: a build sandbox has no
  # /usr/bin/env.
  sed -i "1s|^#!.*|#!$BASH|" "$fake/bin/adb" "$fake/devbin/find" "$fake/devbin/stat"
  chmod +x "$fake/bin/adb" "$fake/devbin/find" "$fake/devbin/stat"
  # A fake that does not parse would be read as a phone that says something
  # odd: that is a failure of this file, said here and not in every case.
  local script
  for script in "$fake/bin/adb" "$fake/devbin/find" "$fake/devbin/stat"; do
    if ! bash -n "$script" 2>&1; then
      echo "FAIL the generated $script does not parse" >&2
      exit 2
    fi
  done
  FAKE_ADB="$fake/bin/adb"
}

# ---- the fixture phone ----

# A file of the phone tree with exactly `size` bytes and an mtime. Its bytes
# are a tag (the name, or the fifth argument: a rewrite with the same length
# and other bytes) and zeros.
phone_file() {
  local root="$1" rel="$2" size="$3" when="$4" tag="${5:-$2}" body
  if [ "$size" -gt 0 ]; then
    body=$((size - ${#tag} - 1))
    if [ "$body" -lt 0 ]; then
      echo "phone_file: $size byte(s) cannot hold the tag $tag" >&2
      return 1
    fi
    mkdir -p -- "$root/$(dirname -- "$rel")"
    {
      printf '%s|' "$tag"
      head -c "$body" /dev/zero
    } >"$root/$rel"
  else
    mkdir -p -- "$root/$(dirname -- "$rel")"
    : >"$root/$rel"
  fi
  touch -d "$when" "$root/$rel"
}

BASE_FILES=(
  DCIM/Camera/IMG_0001.jpg
  DCIM/Camera/IMG_0002.jpg
  DCIM/Camera/IMG_0003.jpg
  DCIM/Screenshots/Screenshot_1.png
  "Pictures/Notes/01 ein Foto + groß.jpg"
  Documents/notes.txt
  Documents/.hidden
  "Documents/CubeCallRecorder/2021 call.wav"
  Download/app.bin
  top-level-file.txt
  "Android/media/com.whatsapp/WhatsApp/Media/WhatsApp Images/IMG-1.jpg"
  Android/media/com.whatsapp/WhatsApp/Databases/msgstore.db.crypt15
  Android/media/org.thoughtcrime.securesms/Signal/backups/signal.backup
  Android/obb/com.game/main.1.com.game.obb
  Android/data/com.ok/files/cache/a.bin
  Android/data/com.ok/files/cache/b.bin
  Documents/empty.txt
  "Documents/back\\slash.txt"
  $'Documents/two\nlines.txt'
)

# The tree: photos with awkward names, a dotfile, a call recorder, WhatsApp
# and Signal media, an app's external files, a zero-length file, a name with
# a backslash and one with a newline (sha256sum escapes both in a manifest),
# an empty directory and a file at the top level.
make_phone_tree() {
  local root="$1" rel index=0 day size
  mkdir -p -- "$root/Music/Artist/empty-dir" "$root/Lost.dir"
  for rel in "${BASE_FILES[@]}"; do
    index=$((index + 1))
    day=$(printf '%02d' $((index % 28 + 1)))
    size=$((index * 997))
    [ "$rel" != Documents/empty.txt ] || size=0
    phone_file "$root" "$rel" "$size" "2026-11-${day}T10:00:00" || return 1
  done
  mkdir -p -- "$root/../data-app/~~aA==/com.fixture.app-bB=="
  printf 'base apk' >"$root/../data-app/~~aA==/com.fixture.app-bB==/base.apk"
  printf 'split apk' >"$root/../data-app/~~aA==/com.fixture.app-bB==/split_config.arm64_v8a.apk"
}

CASE_DIR="" CASE_OUT="" CASE_RC=0 RUN_N=0 DEST=""
BACKUP_ENV_ARGS=()
ARRIVED=0
# The tool runs the way its nix app does: writeShellApplication puts
# `set -o errexit` in front of the script, so a command that fails where
# nothing reads its exit code ends the run right there. Every case runs
# under it, or the suite would prove another script than the one deployed.
BASH_MODES=(-e -u -o pipefail)

new_case() {
  CASE_DIR="$WORK/$1"
  RUN_N=0
  CASE_OUT=""
  CASE_RC=0
  # The shared storage of a phone is a symlink (/sdcard points at
  # /storage/self/primary, read on a Motorola edge 60), so the fixture's root
  # is one too: a tool that lists it without a trailing slash lists nothing.
  mkdir -p "$CASE_DIR/phone-tree" "$CASE_DIR/pool" "$CASE_DIR/logs"
  ln -sfn phone-tree "$CASE_DIR/phone"
  if ! make_phone_tree "$CASE_DIR/phone"; then
    fail "the fixture phone of case $1 could not be made"
    exit 1
  fi
  echo device >"$CASE_DIR/state"
  default_dest
}

# Where a run of this case lands when the case does not name a directory.
default_dest() {
  DEST="$CASE_DIR/pool/fixture-phone/$(date +%F)"
}

# The environment of every run, as arguments for env: the fake phone and its
# refusal lists, a watchdog that bites after 2 s, and the case's own
# directories. (A command, not a function, is what a case starts in the
# background when it needs the pid of the tool itself.)
backup_env_args() {
  BACKUP_ENV_ARGS=(
    "PHONE_BACKUP_ADB=$FAKE_ADB" "FAKE_PHONE_ROOT=$CASE_DIR/phone" "FAKE_PHONE_DIR=$CASE_DIR"
    "FAKE_PHONE_DENIED=$CASE_DIR/denied.txt" "FAKE_PHONE_HIDDEN=$CASE_DIR/hidden.txt"
    "FAKE_PHONE_REFUSED=$CASE_DIR/refused.txt" "FAKE_STALL_SLEEP=6"
    "PHONE_BACKUP_LOG_DIR=$CASE_DIR/logs" "PHONE_BACKUP_POOL_ROOT=$CASE_DIR/pool"
    "PHONE_BACKUP_NAME=fixture-phone" "PHONE_BACKUP_STALL_SECONDS=2" "PHONE_BACKUP_LIST_SECONDS=2" "PHONE_BACKUP_RETURN_SECONDS=1" "PHONE_BACKUP_SAMPLE_SECONDS=0.2"
  )
}

# One run of the tool, in the foreground. The arguments are VAR=value
# assignments and options of the tool, and come last, so a case can override
# anything set here.
run_backup() {
  local assignments=() options=() argument
  for argument in "$@"; do
    case "$argument" in
    [A-Z_]*=*) assignments+=("$argument") ;;
    *) options+=("$argument") ;;
    esac
  done
  RUN_N=$((RUN_N + 1))
  CASE_OUT="$CASE_DIR/stdout-$RUN_N.txt"
  CASE_RC=0
  backup_env_args
  env "${BACKUP_ENV_ARGS[@]}" "${assignments[@]}" bash "${BASH_MODES[@]}" "$BACKUP_SCRIPT" "${options[@]}" >"$CASE_OUT" 2>&1 || CASE_RC=$?
}

# What a case checks before it looks into the run directory. Without it
# every later assertion would fail on a missing path and say nothing about
# why; this prints the run's own words.
expect_dest() {
  if [ -d "$DEST/_meta" ]; then
    echo "  ok   the run directory exists (${DEST#"$WORK/"}: exit code $CASE_RC)"
  else
    fail "the run directory was not made (${DEST#"$WORK/"}: exit code $CASE_RC)"
    sed 's/^/       /' "$CASE_OUT"
    return 1
  fi
}

# ---- the cases ----

case_full() {
  echo "full: every readable file lands, with its bytes and its mtime"
  new_case full
  run_backup
  expect_eq "$CASE_RC" 0 "exit code 0"
  expect_dest || return 0
  expect_eq "$(count_files "$DEST/files")" "${#BASE_FILES[@]}" "files/ holds as many files as the phone"
  expect_eq "$(tree_files "$DEST/files")" "$(tree_files "$CASE_DIR/phone")" "and the same names"
  local rel bad=0
  while IFS= read -r -d '' rel; do
    if ! cmp -s -- "$CASE_DIR/phone/$rel" "$DEST/files/$rel"; then
      bad=$((bad + 1))
    fi
    if [ "$(stat -c %Y -- "$CASE_DIR/phone/$rel")" != "$(stat -c %Y -- "$DEST/files/$rel")" ]; then
      bad=$((bad + 1))
    fi
  done < <(find -H "$CASE_DIR/phone" -type f -printf '%P\0')
  expect_eq "$bad" 0 "every file has the phone's bytes and mtime"
  expect_file "$DEST/files/Music/Artist/empty-dir" "the empty directory is there too"
  expect_file "$DEST/files/Download" "and a directory of the phone"
  expect_file "$DEST/README.md" "README.md"
  expect_file "$DEST/SHA256SUMS" "SHA256SUMS"
  expect_eq "$(count_starting copied "$DEST/_meta/verdict.tsv")" "${#BASE_FILES[@]}" "the verdict names every file as copied"
  expect_eq "$(count_lines "$DEST/_meta/done.tsv")" "${#BASE_FILES[@]}" "the journal names every file"
  expect_file "$DEST/_meta/inventory-1" "_meta/inventory-1 (the listing before the copy)"
  expect_file "$DEST/_meta/inventory-2" "_meta/inventory-2 (the listing after it)"
  expect_file "$DEST/_meta/device.txt" "_meta/device.txt"
  file_has "ro.product.model=Fixture Phone X2" "$DEST/_meta/device.txt" "the device facts name the model"
  file_has "package:/data/app/~~aA==/com.fixture.app-bB==/base.apk=com.fixture.app" "$DEST/_meta/packages-user.txt" "the user apps with their APK paths"
  file_has "package:/system/priv-app/FixtureSystem/FixtureSystem.apk=com.fixture.system" "$DEST/_meta/packages-all.txt" "and every package in the other list"
  expect_eq "$(count_lines "$DEST/_meta/unlistable.txt")" 0 "nothing was kept from adb"
  expect_eq "$(count_lines "$DEST/_meta/unreached.txt")" 0 "nothing is unreached"
  (cd -- "$DEST" && sha256sum -c SHA256SUMS) >"$CASE_DIR/sha256-check.txt" 2>&1
  expect_eq "$(count_ok "$CASE_DIR/sha256-check.txt")" "${#BASE_FILES[@]}" "SHA256SUMS checks every file"
  file_has 'files/Documents/two\nlines.txt' "$DEST/SHA256SUMS" "the manifest escapes a name with a newline the way sha256sum reads it"
  file_has 'files/Documents/back\\slash.txt' "$DEST/SHA256SUMS" "and one with a backslash"
  out_has "CLEAN: ${#BASE_FILES[@]} files" "the summary says CLEAN with the count"
  out_has "Android/media/com.whatsapp" "the unit table shows WhatsApp as its own unit"
  out_has "Android/data/com.ok" "the unit table shows an app's external files as their own unit"
  out_lacks "WARNING" "and nothing had to be warned about"
  file_has "Status: CLEAN" "$DEST/README.md" "the README carries the status"
  file_has "| on the pool and whole | ${#BASE_FILES[@]} |" "$DEST/README.md" "and the count of whole files"
  expect_no_file "$DEST/_transfer-artifacts" "nothing was quarantined"
  expect_no_file "$DEST/SHA256SUMS.new" "no half-written manifest is left"
  expect_no_file "$DEST/_meta/lock" "the lock is gone"
}

case_denied_app() {
  echo "denied_app: what Android keeps from adb under Android/data is listed and does not fail the run; its neighbours still arrive"
  new_case denied_app
  # Three shapes of refusal, all under Android/data: a file the phone sizes
  # but adb may not pull (refused.txt), a file the phone names but will not
  # size (denied.txt), and a directory the phone will not let adb enter
  # (hidden.txt).
  printf '%s\n' "Android/data/com.denied/refused.bin" >"$CASE_DIR/refused.txt"
  printf '%s\n' "Android/data/com.denied/unsized.bin" >"$CASE_DIR/denied.txt"
  printf '%s\n' "Android/data/com.black" >"$CASE_DIR/hidden.txt"
  mkdir -p "$CASE_DIR/phone/Android/data/com.denied" "$CASE_DIR/phone/Android/data/com.black/private"
  phone_file "$CASE_DIR/phone" "Android/data/com.denied/ok.txt" 500 "2026-11-10T10:00:00"
  phone_file "$CASE_DIR/phone" "Android/data/com.denied/refused.bin" 1500 "2026-11-11T10:00:00"
  phone_file "$CASE_DIR/phone" "Android/data/com.denied/unsized.bin" 1600 "2026-11-11T11:00:00"
  phone_file "$CASE_DIR/phone" "Android/data/com.black/private/x.txt" 700 "2026-11-12T10:00:00"
  run_backup
  expect_eq "$CASE_RC" 0 "exit code 0"
  expect_dest || return 0
  expect_file "$DEST/files/Android/data/com.denied/ok.txt" "the file beside the refused one arrived (the failed batch was split)"
  expect_no_file "$DEST/files/Android/data/com.denied/refused.bin" "the refused file is not claimed"
  expect_no_file "$DEST/files/Android/data/com.denied/unsized.bin" "the file the phone would not size is not claimed"
  expect_no_file "$DEST/files/Android/data/com.black" "the hidden directory is not claimed"
  expect_eq "$(verdict_state "$DEST" "Android/data/com.denied/refused.bin")" denied "the verdict says denied for the file adb may not pull"
  expect_eq "$(verdict_state "$DEST" "Android/data/com.denied/unsized.bin")" denied "and for the file the phone would not size"
  expect_eq "$(verdict_state "$DEST" "Android/data/com.denied/ok.txt")" copied "the verdict says copied for their neighbour"
  file_has $'denied\t?\tAndroid/data/com.denied/unsized.bin' "$DEST/_meta/unreached.txt" "the file without a size is listed with a ?"
  file_has "Android/data/com.denied/refused.bin" "$DEST/_meta/unreached.txt" "unreached.txt names the refused file"
  file_has "Android/data/com.denied/unsized.bin" "$DEST/_meta/unreached.txt" "and the unsized one"
  file_has "Permission denied" "$DEST/README.md" "the phone's reason is recorded"
  file_has "Android keeps an app's own directory from adb" "$DEST/README.md" "the README says why"
  file_has "/sdcard/Android/data/com.black" "$DEST/_meta/unlistable.txt" "unlistable.txt names the hidden directory"
  expect_eq "$(count_lines "$DEST/_meta/unlistable.txt")" 1 "it is named once, although the phone was listed twice"
  expect_eq "$(count_lines "$DEST/_meta/unreached.txt")" 2 "two files are not on the pool"
  file_has "Android/data/com.denied/refused.bin" "$DEST/README.md" "the README lists the refused file"
  file_has "Android/data/com.denied/unsized.bin" "$DEST/README.md" "and the unsized one"
  out_has "Kept from adb by Android" "the summary points at the README section"
  out_has "1 path(s) under Android/data or Android/obb were kept from adb while listing" "the summary counts the hidden directory"
  out_has "2 file(s) under Android/data or Android/obb were refused to adb" "the summary counts the two refused files"
  out_has "CLEAN:" "the run is CLEAN"
}

case_denied_elsewhere() {
  echo "denied_elsewhere: a refused file outside the app directories fails the run, whichever way it was refused"
  new_case denied_elsewhere
  printf '%s\n' "Documents/unsized.txt" >"$CASE_DIR/denied.txt"
  printf '%s\n' "Documents/refused.txt" >"$CASE_DIR/refused.txt"
  phone_file "$CASE_DIR/phone" "Documents/unsized.txt" 900 "2026-11-13T10:00:00"
  phone_file "$CASE_DIR/phone" "Documents/refused.txt" 901 "2026-11-13T10:01:00"
  run_backup
  expect_eq "$CASE_RC" 2 "exit code 2"
  expect_dest || return 0
  expect_eq "$(verdict_state "$DEST" "Documents/unsized.txt")" denied "the verdict says denied for the file the phone would not size"
  expect_eq "$(verdict_state "$DEST" "Documents/refused.txt")" denied "and for the file adb may not pull"
  expect_file "$DEST/files/Documents/notes.txt" "the rest of Documents arrived"
  out_has "PARTIAL:" "the summary says PARTIAL"
  out_has "2 file(s) are not on the pool" "the summary counts the gaps"
  file_has "Status: PARTIAL" "$DEST/README.md" "the README carries the status"
}

case_stall() {
  echo "stall: a transfer that stops writing is stopped, named, and the rest of its batch still arrives"
  new_case stall
  printf '%s\n' "DCIM/Camera/IMG_0002.jpg" >"$CASE_DIR/stall.txt"
  local started finished
  started=$(date +%s)
  run_backup
  finished=$(date +%s)
  expect_eq "$CASE_RC" 2 "exit code 2"
  expect_dest || return 0
  expect_le $((finished - started)) 40 "the run did not wait on the stalled transfer"
  expect_eq "$(verdict_state "$DEST" "DCIM/Camera/IMG_0002.jpg")" stalled "the verdict says stalled"
  expect_file "$DEST/files/DCIM/Camera/IMG_0001.jpg" "the file before it in the batch arrived"
  expect_file "$DEST/files/DCIM/Camera/IMG_0003.jpg" "the file after it in the batch arrived"
  expect_no_file "$DEST/files/DCIM/Camera/IMG_0002.jpg" "its partial file is not left under its name"
  local partial
  partial="$(find "$DEST/_transfer-artifacts" -name 'IMG_0002.jpg' | head -n 1)"
  expect_file "$partial" "its partial file is kept in the quarantine"
  expect_eq "$(stat -c %s -- "$partial")" 100 "with the bytes that did arrive"
  out_has "stalled: DCIM/Camera/IMG_0002.jpg" "the stall is reported as it happens"
  out_has "PARTIAL:" "the summary says PARTIAL"
  out_has "1 file(s) are not on the pool" "the summary counts the gap"
}

case_incremental() {
  echo "incremental: a second run hard links what did not change and copies what did"
  new_case incremental
  local first="$CASE_DIR/pool/fixture-phone/2026-01-05" second="$CASE_DIR/pool/fixture-phone/2026-01-06"
  local unchanged="Android/obb/com.game/main.1.com.game.obb" rel
  run_backup PHONE_BACKUP_DEST="$first"
  DEST="$first"
  expect_eq "$CASE_RC" 0 "the first run: exit code 0"
  expect_dest || return 0
  : >"$CASE_DIR/pulls.log"
  phone_file "$CASE_DIR/phone" "DCIM/Camera/IMG_0004.jpg" 12000 "2026-12-01T10:00:00"
  phone_file "$CASE_DIR/phone" "Pictures/Notes/01 ein Foto + groß.jpg" 4000 "2026-12-02T10:00:00"
  # Rewritten with the same length and other bytes: only the mtime tells.
  phone_file "$CASE_DIR/phone" "Documents/notes.txt" $((6 * 997)) "2026-12-03T10:00:00" rewritten
  rm -f -- "$CASE_DIR/phone/Download/app.bin"
  run_backup PHONE_BACKUP_DEST="$second"
  DEST="$second"
  expect_eq "$CASE_RC" 0 "the second run: exit code 0"
  expect_dest || return 0
  expect_eq "$(tree_files "$second/files")" "$(tree_files "$CASE_DIR/phone")" "the second directory holds the phone as it is now"
  expect_eq "$(stat -c %i -- "$first/files/$unchanged")" "$(stat -c %i -- "$second/files/$unchanged")" "an unchanged file is the same inode as in the first run"
  expect_ne "$(stat -c %i -- "$first/files/Documents/notes.txt")" "$(stat -c %i -- "$second/files/Documents/notes.txt")" "a file rewritten with the same length is a new copy"
  expect_same "$second/files/Documents/notes.txt" "$CASE_DIR/phone/Documents/notes.txt" "and it has the new bytes"
  expect_eq "$(head -c 20 -- "$first/files/Documents/notes.txt")" "Documents/notes.txt|" "the first run's copy still has the old bytes"
  expect_no_file "$second/files/Download/app.bin" "a file deleted on the phone is not in the second run"
  expect_file "$first/files/Download/app.bin" "and is still in the first"
  expect_eq "$(count_starting reused "$second/_meta/verdict.tsv")" $((${#BASE_FILES[@]} - 3)) "every file that did not change is a hard link"
  expect_eq "$(count_starting copied "$second/_meta/verdict.tsv")" 3 "3 files were copied"
  expect_eq "$(count_lines "$CASE_DIR/pulls.log")" 3 "exactly those 3 were asked of the phone"
  (cd -- "$second" && sha256sum -c SHA256SUMS) >"$CASE_DIR/sha256-check.txt" 2>&1
  expect_eq "$(count_ok "$CASE_DIR/sha256-check.txt")" "${#BASE_FILES[@]}" "the second manifest checks every file"
  expect_eq "$(sha256sum -- "$second/files/$unchanged" | cut -d' ' -f1)" "$(grep -F "  files/$unchanged" "$second/SHA256SUMS" | cut -d' ' -f1)" "the manifest's hash of a hard link is the file's hash"
  out_has "hard links to the run of 2026-01-05" "the summary names the previous run"
  file_has "hard links to the run of 2026-01-05" "$second/README.md" "so does the README"
}

case_resume() {
  echo "resume: after the phone went away, the same directory continues instead of starting over"
  new_case resume
  local target="$CASE_DIR/pool/fixture-phone/2026-01-07" was earlier_readme
  # The fake unplugs the phone the moment its first pull call has returned.
  echo 1 >"$CASE_DIR/unplug-after"
  run_backup PHONE_BACKUP_DEST="$target"
  DEST="$target"
  expect_eq "$CASE_RC" 1 "the interrupted run: exit code 1"
  expect_dest || return 0
  expect_arrived "$target"
  file_has "Status: INTERRUPTED" "$target/README.md" "the README says INTERRUPTED"
  file_has "because the phone went away" "$target/README.md" "and why"
  out_has "the phone no longer answers adb" "the output says the phone went away"
  out_has "STOPPED: the phone went away after $ARRIVED file(s)" "and what is on the pool"
  expect_no_file "$target/SHA256SUMS" "nothing was judged"
  expect_no_file "$target/_meta/lock" "the lock is gone"
  rm -f -- "$CASE_DIR/unplug-after" "$CASE_DIR/pull-calls"
  echo device >"$CASE_DIR/state"
  : >"$CASE_DIR/pulls.log"
  run_backup PHONE_BACKUP_DEST="$target"
  expect_eq "$CASE_RC" 0 "the resumed run: exit code 0"
  expect_dest || return 0
  expect_eq "$(count_lines "$CASE_DIR/pulls.log")" $((${#BASE_FILES[@]} - ARRIVED)) "it asked the phone for exactly the files that were not there"
  out_has "already whole from an earlier run of this date: $ARRIVED" "the plan names what the journal holds"
  file_has "Status: CLEAN" "$target/README.md" "the README now says CLEAN"
  file_lacks "Status: INTERRUPTED" "$target/README.md" "and carries the earlier run's state no more (the latest run's README is the file)"
  earlier_readme="$(find "$target/_meta" -maxdepth 1 -name 'README-before-*.md' | head -n 1)"
  expect_file "$earlier_readme" "the earlier README is kept under _meta"
  file_has "Status: INTERRUPTED" "$earlier_readme" "and still says what it said"
  : >"$CASE_DIR/pulls.log"
  # A copy that is not what the phone names any more, with the mtime it had:
  # only its size tells.
  was=$(stat -c %y -- "$target/files/Documents/notes.txt")
  truncate -s 5 -- "$target/files/Documents/notes.txt"
  touch -d "$was" "$target/files/Documents/notes.txt"
  mv -- "$target/files/Download/app.bin" "$CASE_DIR/app.bin.aside"
  run_backup PHONE_BACKUP_DEST="$target"
  expect_eq "$CASE_RC" 0 "the third run on the same date: exit code 0"
  expect_same "$target/files/Documents/notes.txt" "$CASE_DIR/phone/Documents/notes.txt" "the truncated file was copied again"
  expect_file "$target/files/Download/app.bin" "the missing file was copied again"
  expect_file "$(find "$target/_transfer-artifacts" -name 'notes.txt' | head -n 1)" "the truncated copy is kept in the quarantine"
  expect_eq "$(count_lines "$CASE_DIR/pulls.log")" 2 "only those two were asked of the phone"
  expect_eq "$(count_starting copied "$target/_meta/verdict.tsv")" "${#BASE_FILES[@]}" "every file is whole at the end"
  out_has "already whole from an earlier run of this date: $((${#BASE_FILES[@]} - 2))" "the plan names what the journal holds"
  (cd -- "$target" && sha256sum -c SHA256SUMS) >"$CASE_DIR/sha256-check.txt" 2>&1
  expect_eq "$(count_ok "$CASE_DIR/sha256-check.txt")" "${#BASE_FILES[@]}" "and the manifest checks every file"
}

case_listing_stall() {
  echo "listing_stall: a listing of the phone that says nothing is stopped, and nothing is copied from it"
  new_case listing_stall
  printf '%s\n' "DCIM" >"$CASE_DIR/listing-stall.txt"
  # Without a run directory (the table only) the stop is said, not written.
  run_backup --inventory-only
  expect_eq "$CASE_RC" 1 "the listing-only run: exit code 1"
  out_has "STOPPED: the phone stopped answering while DCIM was listed (nothing for 2s). Run the same command again." "the output says what stopped"
  expect_no_file "$DEST/README.md" "no run directory was made"
  run_backup
  expect_eq "$CASE_RC" 1 "the stopped run: exit code 1"
  expect_dest || return 0
  out_has "STOPPED: the phone stopped answering while DCIM was listed (nothing for 2s) after 0 file(s)" "the output says why it stopped"
  file_has "Status: INTERRUPTED" "$DEST/README.md" "the README says INTERRUPTED"
  file_has "because the phone stopped answering while DCIM was listed" "$DEST/README.md" "and why"
  expect_eq "$(count_files "$DEST/files")" 0 "nothing was copied from a listing that is not whole"
  expect_no_file "$DEST/SHA256SUMS" "nothing was judged"
  expect_no_file "$DEST/_meta/lock" "the lock is gone"
  rm -f -- "$CASE_DIR/listing-stall.txt"
  run_backup
  expect_eq "$CASE_RC" 0 "the next run: exit code 0"
  expect_dest || return 0
  out_has "CLEAN: ${#BASE_FILES[@]} files" "and every file is whole at the end"
}

case_discover_noise() {
  echo "discover_noise: a message of the phone while its entries are listed ends the run before anything is copied"
  new_case discover_noise
  : >"$CASE_DIR/discover-noise.txt"
  run_backup
  expect_eq "$CASE_RC" 1 "the run with a listing that is not whole: exit code 1"
  out_has "STOPPED: the phone said something else than a refusal while its entries were listed, so the set of units is not whole: error: closed" "the output quotes the message"
  expect_no_file "$DEST/README.md" "no run directory was made"
  expect_no_file "$DEST/_meta/lock" "the lock is gone"
  rm -f -- "$CASE_DIR/discover-noise.txt"
  # The directories of one unit: the run goes on, but is not clean.
  printf '%s\n' "DCIM" >"$CASE_DIR/dirs-noise.txt"
  run_backup
  expect_eq "$CASE_RC" 2 "the run with a message while the directories of a unit were listed: exit code 2"
  expect_dest || return 0
  out_has "WARNING: the phone said this while the directories of DCIM were listed, and it is not understood" "the warning names the unit"
  out_has "PARTIAL:" "the summary says PARTIAL"
  expect_eq "$(count_files "$DEST/files")" "${#BASE_FILES[@]}" "every file was still copied"
  rm -f -- "$CASE_DIR/dirs-noise.txt"
  run_backup
  expect_eq "$CASE_RC" 0 "the next run: exit code 0"
  expect_dest || return 0
  out_has "CLEAN: ${#BASE_FILES[@]} files" "and it is clean"
}

case_hidden_appdir() {
  echo "hidden_appdir: a phone that keeps even the list of its app directories from adb is Android's rule too, not a gap in the copy"
  new_case hidden_appdir
  printf '%s\n' "Android/data" >"$CASE_DIR/hidden.txt"
  run_backup
  expect_eq "$CASE_RC" 0 "exit code 0"
  expect_dest || return 0
  out_has "1 path(s) under Android/data or Android/obb were kept from adb while listing" "the summary counts the app directory"
  out_has "CLEAN: $((${#BASE_FILES[@]} - 2)) files" "every file the phone lists is on the pool"
  expect_no_file "$DEST/files/Android/data/com.ok/files/cache/a.bin" "nothing under it is claimed"
  file_has "/sdcard/Android/data" "$DEST/_meta/unlistable.txt" "unlistable.txt names the app directory"
}

case_vanished() {
  echo "vanished: a file that disappears from the phone during the run is reported, not missed"
  new_case vanished
  printf '%s\n' "Download/app.bin" >"$CASE_DIR/vanish.txt"
  run_backup
  expect_eq "$CASE_RC" 0 "exit code 0"
  expect_dest || return 0
  expect_eq "$(verdict_state "$DEST" "Download/app.bin")" vanished "the verdict says vanished"
  expect_no_file "$DEST/files/Download/app.bin" "it is not on the pool"
  out_has "1 file(s) vanished from the phone" "the summary counts it"
  out_has "CLEAN: $((${#BASE_FILES[@]} - 1)) files" "and the run is CLEAN for what the phone still has"
}

case_nodevice() {
  echo "nodevice: no phone is a stop with both ways to connect one"
  new_case nodevice
  echo none >"$CASE_DIR/state"
  run_backup
  expect_eq "$CASE_RC" 1 "exit code 1"
  out_has "STOPPED: adb lists no phone" "the output says why it stopped"
  out_has "Allow USB debugging?" "and names the cable way"
  out_has "Wireless debugging" "and the wireless way"
  expect_no_file "$CASE_DIR/pool/fixture-phone" "nothing was created on the pool"
}

case_unauthorized() {
  echo "unauthorized: a phone that has not trusted this computer says so"
  new_case unauthorized
  echo unauthorized >"$CASE_DIR/state"
  run_backup
  expect_eq "$CASE_RC" 1 "exit code 1"
  out_has "STOPPED: the phone has not trusted this computer yet" "the output says what is missing"
  out_has "Allow USB debugging?" "and what to tap"
}

case_two_transports() {
  echo "two_transports: one phone on the cable and on Wi-Fi is listed twice, and the cable's transport is used"
  new_case two_transports
  : >"$CASE_DIR/two-transports.txt"
  run_backup
  expect_eq "$CASE_RC" 0 "exit code 0"
  out_has "one phone on several transports (cable and Wi-Fi): the cable's is used" "the output says what was listed and what is used"
  out_has "phone: FAKEPHONE1" "and which transport"
  expect_dest || return 0
  expect_eq "$(count_starting copied "$DEST/_meta/verdict.tsv")" "${#BASE_FILES[@]}" "every file is copied"
  expect_eq "$(sort -u "$CASE_DIR/pull-serials.log" | tr '\n' ' ')" "FAKEPHONE1 " "and every pull went over the cable's transport"
}

case_two_phones() {
  echo "two_phones: two transports that are two phones stop the run and name the fix"
  new_case two_phones
  : >"$CASE_DIR/two-phones.txt"
  run_backup
  expect_eq "$CASE_RC" 1 "exit code 1"
  out_has "several phones are attached; name one with --device" "the output names what to do"
  expect_no_file "$DEST/README.md" "nothing was started"
}

case_blink() {
  echo "blink: a phone that answers nothing once and answers again a second later: the run goes on"
  new_case blink
  # The second question (asked before the second directory is pulled) meets a phone that is not there.
  echo 2 >"$CASE_DIR/blink-at.txt"
  run_backup
  expect_eq "$CASE_RC" 0 "exit code 0"
  out_has "the phone did not answer once and answered again after 1s; the run goes on" "the output says what happened"
  expect_dest || return 0
  expect_eq "$(count_starting copied "$DEST/_meta/verdict.tsv")" "${#BASE_FILES[@]}" "every file is copied"
  file_has "Status: CLEAN" "$DEST/README.md" "the README says CLEAN"
}

case_blink_pull() {
  echo "blink_pull: a pull that meets the blink is pulled again once the phone answers, and no file carries a verdict"
  new_case blink_pull
  # One file per pull, so the batch that meets the blink is one file: without
  # the second pull it would carry a verdict of failed while the phone is fine.
  echo 2 >"$CASE_DIR/blink-pull.txt"
  run_backup PHONE_BACKUP_BATCH_FILES=1
  expect_eq "$CASE_RC" 0 "exit code 0"
  out_has "the phone did not answer once and answered again after 1s; the run goes on" "the output says what happened"
  expect_dest || return 0
  expect_eq "$(count_starting copied "$DEST/_meta/verdict.tsv")" "${#BASE_FILES[@]}" "every file is copied"
  expect_eq "$(count_starting failed "$DEST/_meta/verdict.tsv")" 0 "and no file carries a verdict of failed"
  file_has "Status: CLEAN" "$DEST/README.md" "the README says CLEAN"
}

case_nowritable() {
  echo "nowritable: a pool directory the user may not create is a stop that names the fix"
  if [ "$(id -u)" = 0 ]; then
    echo "  SKIP root may write anywhere"
    return 0
  fi
  new_case nowritable
  chmod 0555 "$CASE_DIR/pool"
  run_backup
  chmod 0755 "$CASE_DIR/pool"
  expect_eq "$CASE_RC" 1 "exit code 1"
  out_has "STOPPED: cannot create" "the output says what it could not do"
  out_has "sudo install -d -o '$(id -un)' -g '$(id -gn)' '$CASE_DIR/pool/fixture-phone'" "and the one command that fixes it"
}

case_space() {
  echo "space: a copy that does not fit is refused before anything is written"
  new_case space
  run_backup PHONE_BACKUP_FREE_BYTES=1000
  expect_eq "$CASE_RC" 1 "exit code 1"
  out_has "STOPPED: not enough space" "the output says why it stopped"
  out_has "Leave units out with --skip" "and one way out"
  expect_eq "$(count_files "$DEST/files")" 0 "nothing was written under files/"
  expect_no_file "$DEST/_meta/lock" "the lock is gone"
}

case_inventory_only() {
  echo "inventory_only: the table without a copy"
  new_case inventory_only
  run_backup --inventory-only
  expect_eq "$CASE_RC" 0 "exit code 0"
  expect_no_file "$CASE_DIR/pool/fixture-phone" "nothing was created on the pool"
  out_has "DCIM" "the table has the photos"
  out_has "Android/media/com.whatsapp" "and WhatsApp as its own unit"
  out_has "${#BASE_FILES[@]} files," "and the total"
  out_has "in 11 units" "and the number of units (Android's app directories count one per app)"
  out_lacks "WARNING" "and nothing had to be warned about"
  local listing
  listing=$(find "$CASE_DIR/logs" -type f -path '*/inventory-1/*.tsv' | wc -l)
  expect_eq "$listing" 11 "the phone's listing of every unit is kept under the log directory"
}

case_skip() {
  echo "skip: units the caller leaves out are neither listed nor copied, and a name covers what lies under it"
  new_case skip
  run_backup --skip "Android/data Android/obb Download"
  expect_eq "$CASE_RC" 0 "exit code 0"
  expect_dest || return 0
  expect_no_file "$DEST/files/Android/data" "Android/data is not there (the name covered every app's unit)"
  expect_no_file "$DEST/files/Android/obb" "Android/obb is not there"
  expect_no_file "$DEST/files/Download" "Download is not there"
  expect_file "$DEST/files/Android/media/com.whatsapp/WhatsApp/Databases/msgstore.db.crypt15" "Android/media is"
  out_lacks "Android/obb/com.game" "and the table does not show them"
  out_lacks "Android/data/com.ok" "nor the app's unit under a name that was skipped"
  out_lacks "Download" "nor the one that was skipped by its own name"
  expect_eq "$(count_starting copied "$DEST/_meta/verdict.tsv")" $((${#BASE_FILES[@]} - 4)) "the verdict covers only the files in scope"
}

case_only() {
  echo "only: --only copies the named units and nothing else"
  new_case only
  run_backup --only "DCIM Documents"
  expect_eq "$CASE_RC" 0 "exit code 0"
  expect_dest || return 0
  expect_file "$DEST/files/DCIM/Camera/IMG_0001.jpg" "DCIM is there"
  expect_file "$DEST/files/Documents/notes.txt" "and Documents"
  expect_no_file "$DEST/files/Android" "nothing else is"
  expect_eq "$(count_starting copied "$DEST/_meta/verdict.tsv")" $((4 + 6)) "the verdict covers the 10 files in scope"
}

case_apks() {
  echo "apks: with --apks the user app's APKs are copied beside the facts"
  new_case apks
  run_backup --apks
  expect_eq "$CASE_RC" 0 "exit code 0"
  expect_dest || return 0
  expect_file "$DEST/_meta/apks/com.fixture.app/base.apk" "the base APK"
  expect_file "$DEST/_meta/apks/com.fixture.app/split_config.arm64_v8a.apk" "the split APK beside it"
  expect_eq "$(cat -- "$DEST/_meta/apks/com.fixture.app/split_config.arm64_v8a.apk")" "split apk" "with its bytes"
  expect_no_file "$DEST/_meta/apks/com.fixture.system" "a system app is not a user app"
  expect_eq "$(count_starting copied "$DEST/_meta/verdict.tsv")" "${#BASE_FILES[@]}" "the shared storage is complete as well"
}

# The tables of a case's phone (the directory named first), pipe-separated:
# the first line the column names, then one row per line. \n, \t and \\ in a
# cell are a line break, a tab and a backslash in the value, as the tool
# writes them into its TSV, so the table with its pipes turned into tabs is
# the TSV the case expects. The first row holds a name shaped like a column
# inside a value. The second one holds two lines that look like the start of
# a row, each with a wrong number: one names an id of the table, one the id
# of no row. The third one holds a line with an id the table does not have.
make_records() {
  mkdir -p "$1"
  cat >"$1/sms.table" <<'TABLE'
_id|address|body|date
1|+49 170 1234567|Hello there, how are you date=, note=5|1700000000000
2|Alice|first line\nsecond line\nRow: 9 _id=3, body=not a row\nRow: 1 _id=77, address=not a row either|1700000001000
3|Bob|see , body= inside and tab\there, then\nRow: 5 _id=99, body=still not a row|NULL
4|Carol|last|1700000003000
TABLE
  cat >"$1/calls.table" <<'TABLE'
_id|number|date|duration|type
11|+49 170 7654321|1700000100000|65|1
12|Alice|1700000200000|0|3
TABLE
  printf '%s\n' 'adb_wifi_enabled=1' 'fixture_setting=on' >"$1/settings-global.txt"
}

case_records() {
  echo "records: the tables the adb shell may read land in records/, every value whole; a table Android keeps from adb is said and does not fail the run"
  new_case records
  make_records "$CASE_DIR/records"
  run_backup
  expect_eq "$CASE_RC" 0 "exit code 0"
  expect_dest || return 0
  expect_file "$DEST/records/sms.txt" "records/sms.txt (the phone's whole answer)"
  tr '|' '\t' <"$CASE_DIR/records/sms.table" >"$CASE_DIR/sms.expected.tsv"
  expect_same "$DEST/records/sms.tsv" "$CASE_DIR/sms.expected.tsv" "records/sms.tsv holds every value whole (a comma, a shape of a pair, a line break and a tab inside one)"
  tr '|' '\t' <"$CASE_DIR/records/calls.table" >"$CASE_DIR/calls.expected.tsv"
  expect_same "$DEST/records/calls.tsv" "$CASE_DIR/calls.expected.tsv" "records/calls.tsv too"
  expect_eq "$(grep -c '^Row: ' "$DEST/records/sms.txt")" 7 "the whole answer is as it came: four rows and the three lines inside values that start with Row"
  file_has $'read\t4\t3\t0\tsms\t' "$DEST/_meta/records.tsv" "the list of tables says sms was read, four rows and three columns"
  file_has $'read\t2\t4\t0\tcalls\t' "$DEST/_meta/records.tsv" "and calls"
  file_has $'unreadable\t0\t0\t-\tmms\tError while accessing provider:mms' "$DEST/_meta/records.tsv" "a table the phone keeps from adb is said with its reason"
  expect_no_file "$DEST/records/mms.tsv" "and has no TSV"
  file_has 'adb_wifi_enabled=1' "$DEST/records/settings-global.txt" "the settings list of the phone"
  (cd -- "$DEST" && sha256sum -c records/SHA256SUMS) >"$CASE_DIR/records-sha256-check.txt" 2>&1
  expect_eq "$(count_ok "$CASE_DIR/records-sha256-check.txt")" 7 "records/SHA256SUMS checks its seven files"
  file_has '## Records read through Android' "$DEST/README.md" "the README has the section"
  # shellcheck disable=SC2016
  file_has '| `sms` | 4 | 3 | read |' "$DEST/README.md" "and the row of a table that was read"
  # shellcheck disable=SC2016
  file_has '| `mms` | 0 | 0 | unreadable | Error while accessing provider:mms' "$DEST/README.md" "and the row of one Android keeps from adb"
  out_has "records: 2 table(s) of the phone read, 6 row(s) in records/ (7 column(s))" "the summary counts the records"
  out_has "0 table(s) of the phone were empty and 11 were kept from adb by Android" "and the tables kept from adb"
  out_lacks "WARNING" "and nothing had to be warned about"
  expect_eq "$(count_starting copied "$DEST/_meta/verdict.tsv")" "${#BASE_FILES[@]}" "the shared storage is complete as well"
}

case_records_off() {
  echo "records_off: --no-records reads no table and says so"
  new_case records_off
  make_records "$CASE_DIR/records"
  run_backup --no-records
  expect_eq "$CASE_RC" 0 "exit code 0"
  expect_dest || return 0
  expect_no_file "$DEST/records" "no records/ was made"
  expect_no_file "$DEST/_meta/records.tsv" "and no list of tables"
  # shellcheck disable=SC2016
  file_has 'started with `--no-records`' "$DEST/README.md" "the README says the run read no table"
  out_lacks "records:" "and the summary counts none"
}

case_records_column() {
  echo "records_column: a column the phone would not read makes the run not clean and is named"
  new_case records_column
  make_records "$CASE_DIR/records"
  printf '%s\n' body >"$CASE_DIR/records/sms.refused-columns"
  run_backup
  expect_eq "$CASE_RC" 2 "exit code 2"
  expect_dest || return 0
  file_has $'partial\t4\t2\t1\tsms\tcolumn(s) the phone would not read: body: Error while accessing provider:sms' "$DEST/_meta/records.tsv" "the list of tables names the column and the phone's words"
  file_has $'_id\taddress\tdate' "$DEST/records/sms.tsv" "the TSV holds the two columns that were read"
  out_has "1 column(s) of the records were not read (_meta/records.tsv says which tables)" "the reason is in the summary"
  out_has "PARTIAL:" "the summary says PARTIAL"
  # shellcheck disable=SC2016
  file_has '| `sms` | 4 | 2 of 3 | partial |' "$DEST/README.md" "and the README row counts the columns"
  expect_eq "$(count_starting copied "$DEST/_meta/verdict.tsv")" "${#BASE_FILES[@]}" "the shared storage is complete as well"
}

case_records_changed() {
  echo "records_changed: rows that come or go while a table is read make it read a second time, and the run is not clean while they still do"
  new_case records_changed
  make_records "$CASE_DIR/records"
  printf '%s\n' date >"$CASE_DIR/records/sms.short"
  run_backup
  expect_eq "$CASE_RC" 2 "exit code 2"
  expect_dest || return 0
  out_has "sms: its rows came or went while its columns were read, or a value looks like the start of a row; the table is read again" "the table was read a second time"
  expect_eq "$(grep -c "^for p in .*content://sms' --projection" "$CASE_DIR/shell-commands.log")" 2 "by two commands of the phone"
  file_has $'4\tCarol\tlast\t' "$DEST/records/sms.tsv" "the row the short column lost says so by an empty field"
  file_has $'partial\t4\t3\t0\tsms\trows came or went while its columns were read (4 joined); column(s) that held fewer rows than the table: date 3 of 4' "$DEST/_meta/records.tsv" "the list of tables says the table changed and which column lost a row"
  out_has "1 table(s) of the records changed while they were read; run again (_meta/records.tsv)" "and the summary the reason"
}

case_records_stall() {
  echo "records_stall: a phone that stops answering while a table is read leaves the copy whole and the run not clean"
  new_case records_stall
  make_records "$CASE_DIR/records"
  printf '%s\n' calls >"$CASE_DIR/records-stall.txt"
  run_backup
  expect_eq "$CASE_RC" 2 "exit code 2"
  expect_dest || return 0
  expect_eq "$(count_starting copied "$DEST/_meta/verdict.tsv")" "${#BASE_FILES[@]}" "the copy itself is whole"
  expect_file "$DEST/records/sms.tsv" "the table read before it is there"
  expect_no_file "$DEST/records/calls.tsv" "the table that said nothing has no TSV"
  expect_no_file "$DEST/records/settings-global.txt" "and the settings after it were not asked for"
  out_has "WARNING: the records are not whole: the phone stopped answering while calls was read. Run the same command again." "the warning names the table"
  out_has "records: the phone stopped answering while calls was read; run the same command again" "and the reason is in the summary"
}

case_records_cut() {
  echo "records_cut: a phone whose answer ends before a column was read makes the run not clean and names the column"
  new_case records_cut
  make_records "$CASE_DIR/records"
  printf '%s\n' 2 >"$CASE_DIR/records/sms.cut-after"
  run_backup
  expect_eq "$CASE_RC" 2 "exit code 2"
  expect_dest || return 0
  file_has $'partial\t4\t2\t1\tsms\tcolumn(s) the phone would not read: date: the phone\'s answer ended before this column' "$DEST/_meta/records.tsv" "the list of tables names the column its answer ended before"
  file_has $'_id\taddress\tbody' "$DEST/records/sms.tsv" "the TSV holds the two columns that were read"
  out_has "1 column(s) of the records were not read (_meta/records.tsv says which tables)" "the reason is in the summary"
}

case_records_lookalike() {
  echo "records_lookalike: a line inside a value that carries the next row number and another id of the table is not a row start; the column is left out whole and the run is not clean"
  new_case records_lookalike
  make_records "$CASE_DIR/records"
  cat >"$CASE_DIR/records/calls.table" <<'TABLE'
_id|number|date
11|+49 170 7654321|1700000100000
12|first line\nRow: 2 _id=11, number=not a row|1700000200000
13|+49 170 0000000|1700000300000
TABLE
  run_backup
  expect_eq "$CASE_RC" 2 "exit code 2"
  expect_dest || return 0
  file_has $'partial\t3\t1\t1\tcalls\tcolumn(s) the phone would not read: number: a line that looks like the start of a row 2 names id 11 where the table\'s ids name 13' "$DEST/_meta/records.tsv" "the list of tables names the line and the column"
  file_has $'_id\tdate' "$DEST/records/calls.tsv" "the TSV holds the column that was read and not the one that met the line"
  file_has $'11\t1700000100000' "$DEST/records/calls.tsv" "and the rows keep their own values"
  expect_eq "$(compgen -G "$DEST/_meta/records-calls-columns-*.txt" | wc -l)" 1 "the phone's answers of that table are kept beside the list"
  out_has "calls: its rows came or went while its columns were read, or a value looks like the start of a row; the table is read again" "the table was read again"
  out_has "1 column(s) of the records were not read (_meta/records.tsv says which tables)" "the reason is in the summary"
  out_lacks "changed while they were read" "and the table is not one that changed"
}

case_records_arrived() {
  echo "records_arrived: a row that came while a table was read is not joined to the answer of a moment before; the columns are left out and the run says to run again"
  new_case records_arrived
  make_records "$CASE_DIR/records"
  printf '%s\n' '5|New|1700000004000' >"$CASE_DIR/records/sms.extra-row"
  run_backup
  expect_eq "$CASE_RC" 2 "exit code 2"
  expect_dest || return 0
  file_has $'partial\t4\t0\t3\tsms\tcolumn(s) the phone would not read: address: a line that looks like the start of a row beyond the table\'s last row (row 4 names id 5)' "$DEST/_meta/records.tsv" "the list of tables names the line and the columns"
  expect_eq "$(cat -- "$DEST/records/sms.tsv")" $'_id\n1\n2\n3\n4' "the TSV holds the ids of the rows and not one column"
  file_has 'no column was read, so the file holds the ids of its rows and no value' "$DEST/_meta/records.tsv" "and the list says so"
  out_has "sms: its rows came or went while its columns were read, or a value looks like the start of a row; the table is read again" "the table was read again"
  out_has "3 column(s) of the records were not read (_meta/records.tsv says which tables)" "the reason is in the summary"
}

case_records_whole_cut() {
  echo "records_whole_cut: a whole answer the phone cut short is not the table its ids name; the table is partial and the run ends with 2"
  new_case records_whole_cut
  make_records "$CASE_DIR/records"
  printf '%s\n' 2 >"$CASE_DIR/records/sms.whole-short"
  run_backup
  expect_eq "$CASE_RC" 2 "exit code 2"
  expect_dest || return 0
  out_has "sms: its rows came or went while its columns were read, or a value looks like the start of a row; the table is read again" "the table was read again"
  expect_eq "$(grep -c "^for p in .*content://sms' --projection" "$CASE_DIR/shell-commands.log")" 2 "by two commands of the phone"
  file_has $'partial\t4\t3\t0\tsms\trows came or went while its columns were read (4 joined); the phone\'s whole answer held 2 of 4 rows (records/sms.txt)' "$DEST/_meta/records.tsv" "the list of tables says how many rows the whole answer held"
  out_has "1 table(s) of the records changed while they were read; run again (_meta/records.tsv)" "and the summary the reason"
  out_lacks "held fewer rows than the table" "no column is named as short: every column held every row"
  file_has $'Row: 1 _id=2, address=Alice, body=first line' "$DEST/records/sms.txt" "the whole answer is kept as it came, with its second row"
  file_lacks 'Row: 2 _id=3, ' "$DEST/records/sms.txt" "and without the rows the phone did not answer"
  file_has 'Error while accessing provider:sms' "$DEST/records/sms.txt" "and the phone's error text at its end"
  expect_eq "$(tail -n +2 "$DEST/records/sms.tsv" | wc -l)" 4 "the TSV holds the four rows the ids named"
  expect_eq "$(compgen -G "$DEST/_meta/records-sms-columns-*.txt" | wc -l)" 1 "the column answers are kept beside the list"
}

case_records_vote() {
  echo "records_vote: lines inside values that look like the start of a row are no rows, so they cannot outvote a column of the table"
  new_case records_vote
  make_records "$CASE_DIR/records"
  cat >"$CASE_DIR/records/sms.table" <<'TABLE'
_id|address|body|date
1|+49 170 1234567|plain|1700000000000
2|Alice|see\nRow: 7 _id=1, body=one\nRow: 8 _id=2, body=two\nRow: 0 _id=9, body=three|1700000001000
TABLE
  run_backup
  expect_eq "$CASE_RC" 0 "exit code 0"
  expect_dest || return 0
  tr '|' '\t' <"$CASE_DIR/records/sms.table" >"$CASE_DIR/sms.expected.tsv"
  expect_same "$DEST/records/sms.tsv" "$CASE_DIR/sms.expected.tsv" "records/sms.tsv holds every value whole and the column that three such lines would have outvoted"
  file_has $'read\t2\t3\t0\tsms\t' "$DEST/_meta/records.tsv" "the list of tables says two rows and three columns"
  out_has "CLEAN:" "the summary is clean"
}

case_records_empty() {
  echo "records_empty: a table without a row answers with the content command's own line and is said to be empty, not kept from adb"
  new_case records_empty
  make_records "$CASE_DIR/records"
  printf '%s\n' '_id|number|date|duration|type' >"$CASE_DIR/records/calls.table"
  run_backup
  expect_eq "$CASE_RC" 0 "exit code 0"
  expect_dest || return 0
  file_has $'empty\t0\t0\t-\tcalls\t' "$DEST/_meta/records.tsv" "the list of tables says the table is empty"
  # shellcheck disable=SC2016
  file_has '| `calls` | 0 | 0 | empty |  |' "$DEST/README.md" "and the README names it empty, with no reason"
  expect_no_file "$DEST/records/calls.tsv" "an empty table has no TSV"
  expect_no_file "$DEST/records/calls.txt" "and its one line is not kept as an answer"
  out_has "1 table(s) of the phone were empty" "the summary counts it"
  out_has "CLEAN:" "and the summary is clean"
}

case_noise() {
  echo "noise: a message of the phone while listing that is not understood fails the run instead of passing a short copy"
  new_case noise
  printf '%s\n' "DCIM" >"$CASE_DIR/noise.txt"
  run_backup
  expect_eq "$CASE_RC" 2 "exit code 2"
  expect_dest || return 0
  out_has "1 message(s) of the phone while listing DCIM are not understood" "the warning names the unit"
  out_has "PARTIAL:" "the summary says PARTIAL"
  out_has "not understood" "and the reason"
  file_has "xargs: Unknown option r" "$DEST/_meta/inventory-errors.log" "the message itself is kept with the evidence"
}

case_lock() {
  echo "lock: a second run on one directory stops at the first, and a lock whose run is gone is cleared"
  new_case lock
  local dead pid
  sleep 0.1 &
  pid=$!
  wait "$pid"
  dead="$pid"
  mkdir -p "$DEST/_meta/lock"
  printf '%s\n' "$$" >"$DEST/_meta/lock/pid"
  run_backup
  expect_eq "$CASE_RC" 1 "with a live holder: exit code 1"
  out_has "another run (pid $$) is writing" "the output names the holder"
  expect_file "$DEST/_meta/lock/pid" "and the lock is left to him"
  printf '%s\n' "$dead" >"$DEST/_meta/lock/pid"
  run_backup
  expect_eq "$CASE_RC" 0 "with a holder that is gone: exit code 0"
  expect_dest || return 0
  expect_file "$(find "$DEST/_meta" -maxdepth 1 -name 'stale-lock-*' | head -n 1)" "the old lock is kept aside"
  expect_no_file "$DEST/_meta/lock" "and no lock is left"
}

case_signal() {
  echo "signal: a stop signal ends the run cleanly, and the next run resumes"
  new_case signal
  # The first pull call completes and the one after it never ends. SIGTERM
  # stands in for Ctrl-C: a background job of a script ignores SIGINT, a
  # script in the foreground of a terminal gets it.
  echo 1 >"$CASE_DIR/hang-after"
  local pid waited=0 logged=0
  RUN_N=$((RUN_N + 1))
  CASE_OUT="$CASE_DIR/stdout-$RUN_N.txt"
  # The watchdog is set far out: only the signal ends the pull that hangs.
  backup_env_args
  env "${BACKUP_ENV_ARGS[@]}" PHONE_BACKUP_STALL_SECONDS=600 bash "${BASH_MODES[@]}" "$BACKUP_SCRIPT" >"$CASE_OUT" 2>&1 &
  pid=$!
  while [ "$waited" -lt 600 ] && [ ! -f "$CASE_DIR/pull-calls" ]; do
    sleep 0.1
    waited=$((waited + 1))
  done
  expect_le "$waited" 599 "the first pull call completed"
  logged=$(count_lines "$CASE_DIR/pulls.log")
  waited=0
  while [ "$waited" -lt 600 ] && [ "$(count_lines "$CASE_DIR/pulls.log")" -le "$logged" ]; do
    sleep 0.1
    waited=$((waited + 1))
  done
  expect_le "$waited" 599 "the pull call after it hangs"
  CASE_RC=0
  kill -TERM "$pid"
  wait "$pid" || CASE_RC=$?
  expect_eq "$CASE_RC" 130 "the stopped run: exit code 130"
  expect_dest || return 0
  expect_arrived "$DEST"
  file_has "Status: INTERRUPTED" "$DEST/README.md" "the README says INTERRUPTED"
  file_has "because the run was stopped (TERM)" "$DEST/README.md" "and why"
  out_has "STOPPED: the run was stopped (TERM) after $ARRIVED file(s)" "the output says what is on the pool"
  expect_no_file "$DEST/_meta/lock" "the lock is gone"
  rm -f -- "$CASE_DIR/hang-after" "$CASE_DIR/pull-calls"
  run_backup
  expect_eq "$CASE_RC" 0 "the next run: exit code 0"
  expect_dest || return 0
  out_has "already whole from an earlier run of this date: $ARRIVED" "it left alone what had arrived whole"
  expect_eq "$(count_starting copied "$DEST/_meta/verdict.tsv")" "${#BASE_FILES[@]}" "and every file is whole at the end"
}

count_lines() {
  local total=0 line
  while IFS= read -r line; do
    total=$((total + 1))
  done <"$1"
  printf '%s\n' "$total"
}

# The name of a case maps to its function here, so a typo in the list below
# is an error instead of a case that silently never runs.
run_case() {
  case "$1" in
  full) case_full ;;
  denied_app) case_denied_app ;;
  denied_elsewhere) case_denied_elsewhere ;;
  stall) case_stall ;;
  listing_stall) case_listing_stall ;;
  discover_noise) case_discover_noise ;;
  hidden_appdir) case_hidden_appdir ;;
  incremental) case_incremental ;;
  resume) case_resume ;;
  vanished) case_vanished ;;
  nodevice) case_nodevice ;;
  unauthorized) case_unauthorized ;;
  two_transports) case_two_transports ;;
  two_phones) case_two_phones ;;
  blink) case_blink ;;
  blink_pull) case_blink_pull ;;
  nowritable) case_nowritable ;;
  space) case_space ;;
  inventory_only) case_inventory_only ;;
  skip) case_skip ;;
  only) case_only ;;
  apks) case_apks ;;
  records) case_records ;;
  records_off) case_records_off ;;
  records_column) case_records_column ;;
  records_changed) case_records_changed ;;
  records_stall) case_records_stall ;;
  records_cut) case_records_cut ;;
  records_lookalike) case_records_lookalike ;;
  records_arrived) case_records_arrived ;;
  records_whole_cut) case_records_whole_cut ;;
  records_vote) case_records_vote ;;
  records_empty) case_records_empty ;;
  noise) case_noise ;;
  lock) case_lock ;;
  signal) case_signal ;;
  *)
    echo "unknown case: $1 (see run_case in $0)" >&2
    exit 2
    ;;
  esac
}

ALL_CASES=(
  full
  denied_app
  denied_elsewhere
  stall
  listing_stall
  discover_noise
  hidden_appdir
  incremental
  resume
  vanished
  nodevice
  unauthorized
  two_transports
  two_phones
  blink
  blink_pull
  nowritable
  space
  inventory_only
  skip
  only
  apks
  records
  records_off
  records_column
  records_changed
  records_stall
  records_cut
  records_lookalike
  records_arrived
  records_whole_cut
  records_vote
  records_empty
  noise
  lock
  signal
)

make_fake_adb

# Removes one guard from a copy of the script and runs the case built for it
# through this file in single-case mode. Arguments: a sed expression, the
# case, the guard in words, and the assertion that must fail without it. A
# mutant that fails anywhere else proves nothing about the guard, so that is
# a failure of this suite too.
MUTATION_N=0

mutate() {
  local expression="$1" case_name="$2" guard="$3" expected="$4" rc=0
  local mutant out
  MUTATION_N=$((MUTATION_N + 1))
  mutant="$WORK/mutant-$MUTATION_N.sh"
  out="$WORK/mutant-$MUTATION_N.out"
  sed "$expression" "$BACKUP_SCRIPT" >"$mutant"
  if cmp -s "$BACKUP_SCRIPT" "$mutant"; then
    fail "the mutation for '$guard' changed nothing (its sed expression no longer matches the script)"
    return
  fi
  if ! bash -n "$mutant"; then
    fail "the mutation for '$guard' does not parse"
    return
  fi
  PHONE_BACKUP_SCRIPT="$mutant" bash "$0" "$case_name" >"$out" 2>&1 || rc=$?
  if [ "$rc" -eq 0 ]; then
    fail "without $guard the '$case_name' case still PASSES"
    sed 's/^/       /' "$out"
  elif grep -qF -- "FAIL $expected" "$out"; then
    echo "  ok   without $guard the '$case_name' case fails where that guard works"
  else
    fail "without $guard the '$case_name' case failed somewhere else than at '$expected'"
    sed 's/^/       /' "$out"
  fi
}

# The mutation legs and the control, for a suite whose cases are all green.
run_mutations() {
  echo "mutations: each removes one guard from a copy of the script"
  # The expressions are sed programs: their `$` and `\` are sed's.
  # shellcheck disable=SC2016
  mutate 's|^  half=\$(((count + 1) / 2))$|  return 0|' denied_app "splitting a failed batch" "the file beside the refused one arrived"
  # shellcheck disable=SC2016
  mutate 's/-ge "\$limit" \]/-ge 999999 ]/' stall "the stall watchdog" "the verdict says stalled"
  # shellcheck disable=SC2016
  mutate 's/ \&\& \[ "\${PREV_MTIME\[\$rel\]:-}" = "\$mtime" \] \&\& link_previous/ \&\& link_previous/' incremental "the mtime in the reuse of a previous run" "a file rewritten with the same length is a new copy"
  # shellcheck disable=SC2016
  mutate 's/\[ "\${L_SIZE\[\$rel\]:-}" = "\$size" \]/true/' resume "the size of the pool copy against the phone's" "the truncated file was copied again"
  mutate 's/^    code=2$/    code=0/' denied_elsewhere "the exit code of a partial run" "exit code 2"
  # shellcheck disable=SC2016
  mutate 's/^      if note_refusal "\$line" "\$unit"; then :; else noise=\$((noise + 1)); fi$/      :/' denied_elsewhere "reading what the phone refused while listing" "the verdict says denied for the file the phone would not size"
  # shellcheck disable=SC2016
  mutate 's/ || \[ "\$INVENTORY_NOISE" -gt 0 \]//' noise "the exit code for a listing that is not understood" "exit code 2"
  # shellcheck disable=SC2016
  mutate 's/if \[ -n "\$holder" \] && kill -0 "\$holder" 2>\/dev\/null; then/if false; then/' lock "the check that the holder of a lock is alive" "with a live holder: exit code 1"
  mutate "s|^trap 'interrupted_by_signal TERM' TERM\$|trap 'exit 130' TERM|" signal "the signal trap that describes what arrived" "the README says INTERRUPTED"
  # shellcheck disable=SC2016
  mutate 's/^  \[ "\$listing_status" -ne 99 \] || listing_stalled "\$unit"$/  :/' listing_stall "the watchdog over a listing of the phone" "the stopped run: exit code 1"
  # shellcheck disable=SC2016
  mutate 's/^  \[ -z "\$LISTING_NOISE_LINE" \]$/  return 0/' discover_noise "treating a message of the phone while its entries were listed as the end of that listing" "the run with a listing that is not whole: exit code 1"
  mutate 's/^  Android\/data | Android\/data\/\* | Android\/obb | Android\/obb\/\*) UNREADABLE_APP/  Android\/data\/* | Android\/obb\/*) UNREADABLE_APP/' hidden_appdir "counting the app directories themselves as Android's rule" "exit code 0"
  # shellcheck disable=SC2016
  mutate 's|^  phone_find "\$REMOTE_ROOT/" '"'"'-mindepth 1 -maxdepth 1 -print0'"'"'$|  phone_find "$REMOTE_ROOT" '"'"'-mindepth 1 -maxdepth 1 -print0'"'"'|' full "the trailing slash of the shared storage root (find follows a symlink only then)" "exit code 0"
  # shellcheck disable=SC2016
  mutate 's/\[ "\$waited" -lt "\$RETURN_SECONDS" \]/[ "$waited" -lt 0 ]/' blink "asking a phone that stopped answering again before the run ends" "exit code 0"
  # shellcheck disable=SC2016
  mutate 's/^    if \[ "\$PHONE_RETURNED" = 1 \]; then$/    if false; then/' blink_pull "pulling the batch again after the phone answered" "exit code 0"
  # shellcheck disable=SC2016
  mutate 's/^    one_phone_on_transports "\$listing" ||$/    false ||/' two_transports "one phone on two transports counted once" "exit code 0"
  # shellcheck disable=SC2016
  mutate 's/^    mv -- "\$README" "\$META\/README-before-\$RUN_ID.md" || die .*$/    :/' resume "moving the README of the earlier run aside" "and carries the earlier run's state no more (the latest run's README is the file)"
  mutate 's/^    RECORDS=0$/    RECORDS=1/' records_off "the --no-records option" "no records/ was made"
  # shellcheck disable=SC2016
  mutate 's/^        record_state_line unreadable 0 0 - "\$name" "\${reason:-adb said nothing (exit code \$status)}"$/        RECORD_NOT_READ_N=$((RECORD_NOT_READ_N + 1))/' records "counting a table Android keeps from adb as a failed column, which is the phone's rule and not a gap" "exit code 0"
  # shellcheck disable=SC2016
  mutate 's/^  if \[ "\$RECORD_NOT_READ_N" -gt 0 \] || \[ "\$RECORD_CHANGED_N" -gt 0 \] || \[ -n "\$RECORDS_NOTE" \]; then$/  if [ "$RECORD_CHANGED_N" -gt 0 ] || [ -n "$RECORDS_NOTE" ]; then/' records_column "the exit code for a column that was not read" "exit code 2"
  # shellcheck disable=SC2016
  mutate 's/ || \[ "\$RECORD_CHANGED_N" -gt 0 \] ||/ ||/' records_changed "the exit code for a table that changed while it was read" "exit code 2"
  # shellcheck disable=SC2016
  mutate 's/^    RECORDS_NOTE="the phone stopped answering while \$3 was read"$/    :/' records_stall "the end of the records when the phone stops answering" "exit code 2"
  # shellcheck disable=SC2016
  mutate 's/^  \[ "\${BASH_REMATCH\[1\]}" = "\$3" \] || return 1$/  :/' records "the row number a line must carry to be the start of the next row (a line inside a value that names an id of the table)" "records/sms.tsv holds every value whole"
  # shellcheck disable=SC2016
  mutate 's/^  if \[ "\${RECORD_ORDER\[\$3\]}" != "\$ROW_ID" \]; then$/  if false; then/' records_lookalike "the id a line must name at its row number to be the start of the next row (a line inside a value that carries the next row number)" "the list of tables names the line and the column"
  # shellcheck disable=SC2016
  mutate 's/^  if \[ "\$3" -ge "\${#RECORD_ORDER\[@\]}" \]; then$/  if false; then/' records_arrived "the row a column's answer names beyond the table's last row" "the list of tables names the line and the columns"
  # shellcheck disable=SC2016
  mutate 's/^      esc_into RECORD_ESCAPED "\$value"$/      RECORD_ESCAPED="\$value"/' records "writing a line break and a tab inside a value into the TSV as \\n and \\t" "records/sms.tsv holds every value whole"
  # shellcheck disable=SC2016
  mutate 's/^    if \[ "\$again" = 1 \] \&\& \[ "\$attempt" -lt 2 \]; then$/    if false; then/' records_changed "reading a table again whose rows came or went" "the table was read a second time"
  # shellcheck disable=SC2016
  mutate 's/^  for section in "\${wanted\[@\]}"; do$/  for section in; do/' records_cut "counting a column whose answer never came as not read" "exit code 2"
  # shellcheck disable=SC2016
  mutate 's/^    if \[ "\$((\${RECORD_VOTES\[\$key\]} \* 2))" -gt "\$RECORD_ROWS_SEEN" \]; then printf /    if [ "${RECORD_VOTES[$key]}" -gt 0 ]; then printf /' records "the vote that tells a column from a name inside one value" "exit code 0"
  # shellcheck disable=SC2016
  mutate 's/^  if \[ "\$missing" -gt 0 \]; then RECORD_SHORT+=.*$/  :/' records_changed "naming a column that held fewer rows than the table" "the list of tables says the table changed and which column lost a row"
  # shellcheck disable=SC2016
  mutate 's/^      if \[ "\$rows" -lt "\${#RECORD_ORDER\[@\]}" \]; then$/      if false; then/' records_whole_cut "counting a whole answer with fewer rows than the table's ids as a table that changed" "exit code 2"
  # shellcheck disable=SC2016
  mutate 's/^      if \[ "\$whole_short" = 1 \]; then notes+=.*$/      :/' records_whole_cut "saying how many rows a short whole answer held" "the list of tables says how many rows the whole answer held"
  # shellcheck disable=SC2016
  mutate 's/^    if \[\[ \$line =~ \$re \]\] && \[ "\$((10#\${BASH_REMATCH\[1\]}))" -eq "\$started" \]; then$/    if [[ $line =~ $re ]]; then/' records_vote "counting as a row only a line that carries the next number, in the vote over the columns" "records/sms.tsv holds every value whole"
  # shellcheck disable=SC2016
  mutate 's/^    if \[ "\$number" -eq "\$total" \]; then total=\$((total + 1)); fi$/    total=$((total + 1))/' records_whole_cut "counting as a row of the whole answer only a line that carries the next number" "exit code 2"
  # shellcheck disable=SC2016
  mutate 's|^  body=\${body//\$\x27\\n\x27/, }$|  :|' records "counting the pairs on every line of a row in the vote over the columns" "records/sms.tsv holds every value whole"
  # shellcheck disable=SC2016
  mutate 's/^      if \[ "\$status" -eq 0 \] && record_no_result "\$RECORD_ANSWER_FILE"; then reason=""; fi$/      :/' records_empty "reading the content command's line for a table without a row as an empty table" "the list of tables says the table is empty"
  mutate 's/^  records_manifest$/  :/' records "the manifest over records/" "records/SHA256SUMS checks its seven files"
  # Control: a change that is only a comment must leave the suite green.
  local control="$WORK/control.sh" control_rc=0
  sed 's|^# What it copies:|# What it copies (control):|' "$BACKUP_SCRIPT" >"$control"
  PHONE_BACKUP_SCRIPT="$control" bash "$0" full >"$WORK/control.out" 2>&1 || control_rc=$?
  if [ "$control_rc" -eq 0 ] && ! cmp -s "$BACKUP_SCRIPT" "$control"; then
    echo "  ok   a comment-only change leaves the suite green (control)"
  else
    fail "the comment-only control did not pass cleanly"
    sed 's/^/       /' "$WORK/control.out"
  fi
}

if [ "${1:-}" = mutations ] && [ "$#" -eq 1 ]; then
  run_mutations
elif [ "$#" -gt 0 ]; then
  for name in "$@"; do
    run_case "$name"
  done
else
  for name in "${ALL_CASES[@]}"; do
    run_case "$name"
  done
  if [ "$TEST_FAILURES" -ne 0 ]; then
    # A mutation leg proves that its case FAILS. While a case is already red
    # every mutation fails for the wrong reason and the leg would vouch for
    # a guard it never tested.
    fail "the mutation legs are not run: they prove nothing while a case is red"
  else
    run_mutations
  fi
fi

if [ "$TEST_FAILURES" -eq 0 ]; then
  echo "phone-backup selftest OK"
  exit 0
fi
echo "phone-backup selftest FAILED: $TEST_FAILURES assertion(s)"
exit 1
