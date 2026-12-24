#!/usr/bin/env bash
# One pim-sync consent round from an agent session (runbook:
# docs/services/pim-sync.md, "A consent round from an agent session"). Two parts
# run side by side:
#
#   scripts/pim-sync-consent.sh --no-browser     the launcher: four grants into sops
#   scripts/lib/pim-sync-consent-driver.mjs     one headless browser over the DevTools pipe
#
# Run it as a transient user unit (it outlives the shell that started it and
# cleans up by itself); the invocation is in the runbook.
#
# The owner's browser profile is read once and read-only: Local State and a
# sqlite backup of the cookie jar go to a directory on tmpfs, and nothing of it
# reaches a disk. The browser is closed, waited for and verified gone before
# that directory is deleted. No cookie or token value is printed anywhere, and
# every consent URL in the kept logs has its query string cut.
#
# Environment:
#   PIM_SYNC_BIN, HELIUM_BIN   required store paths
#   SRC_PROFILE                default ~/.config/net.imput.helium
#   REPO                       default ~/projects/SystemNix
#   OUT_DIR                    where the logs are kept (default ~/.cache/pimsync-consent)
#   LAUNCHER_ARGS              default "--no-browser"; a round without --account is
#                              narrowed to the accounts this browser is signed in to
#   COPY_PREFERENCES=1         also copy Default/Preferences (not needed so far)
#   MANUAL_WAIT                seconds a NEED-HELP page waits for a hand (default 480)
#   DRIVER_IDLE_MS             the browser closes itself after this long without a command
#   ROUND_CHECK_ONLY=1         prepare, check and clean up without a grant
#   ROUND_PROBE_ONLY=1         also start the browser and read which accounts it
#                              is signed in to, then stop without a grant
#   ROUND_MANUAL=<seconds>     hold the browser open for manual driver commands
#
# While it waits for a hand, commands go to the first line of $SCRATCH/ctl.txt:
# TEXT, INFO, CLICK <n>, CLICKTEXT <text>, RESUME; `touch $SCRATCH/stop` ends
# the round. The scratch path is printed as "SCRATCH ...".
set -euo pipefail
export PATH=/run/wrappers/bin:/run/current-system/sw/bin:/usr/bin:/bin
[ -n "${XDG_RUNTIME_DIR:-}" ] || {
  echo "round: XDG_RUNTIME_DIR is unset" >&2
  exit 2
}
HERE=$(cd "$(dirname "$0")/.." && pwd)
PIM_SYNC_BIN=${PIM_SYNC_BIN:?set PIM_SYNC_BIN to the pim-sync binary}
HELIUM_BIN=${HELIUM_BIN:?set HELIUM_BIN to the browser binary}
SRC_PROFILE=${SRC_PROFILE:-$HOME/.config/net.imput.helium}
REPO=${REPO:-$HOME/projects/SystemNix}
OUT_DIR=${OUT_DIR:-$HOME/.cache/pimsync-consent}
LAUNCHER_ARGS=${LAUNCHER_ARGS:-"--no-browser"}
MANUAL_WAIT=${MANUAL_WAIT:-480}
export HOME=${HOME:-/home/lars}
stamp=$(date +%Y%m%dT%H%M%S)
OUT=$OUT_DIR/round-$stamp.log
mkdir -p "$OUT_DIR"
chmod 700 "$OUT_DIR"
exec > >(tee -a "$OUT") 2>&1
say() {
  echo "$(date +%T) pim-sync-consent-headless: $*"
}
LAU=
DRV=
SCRATCH=
FD9=
cleanup() {
  local rc=$? pids
  trap - EXIT INT TERM
  [ -z "$LAU" ] || kill "$LAU" 2>/dev/null || true
  # QUIT goes through the descriptor this script holds: opening the FIFO
  # again would wait forever for a reader once the driver is gone.
  if [ -n "$FD9" ]; then
    printf 'QUIT\n' >&9 2>/dev/null || true
    exec 9>&- 2>/dev/null || true
    FD9=
  elif [ -n "$SCRATCH" ] && [ -p "$SCRATCH/ctl" ]; then
    timeout 3 bash -c "printf 'QUIT\\n' > '$SCRATCH/ctl'" 2>/dev/null || true
  fi
  if [ -n "$DRV" ]; then
    for _ in $(seq 1 40); do
      kill -0 "$DRV" 2>/dev/null || break
      sleep 0.5
    done
    kill "$DRV" 2>/dev/null || true
  fi
  if [ -n "$SCRATCH" ]; then
    for _ in $(seq 1 40); do
      pids=$(pgrep -f -- "--user-data-dir=$SCRATCH/profile" || true)
      [ -z "$pids" ] && break
      sleep 0.5
    done
    pids=$(pgrep -f -- "--user-data-dir=$SCRATCH/profile" || true)
    if [ -n "$pids" ]; then
      say "a browser of this round survived its driver: killing $pids"
      printf '%s\n' "$pids" | xargs -r kill -9 2>/dev/null || true
      sleep 1
    fi
    chmod -R u+wX "$SCRATCH" 2>/dev/null || true
    find "$SCRATCH" -depth -delete 2>/dev/null || true
    if [ -e "$SCRATCH" ]; then
      say "SCRATCH STILL EXISTS: $SCRATCH (remove it: it holds a copy of the browser profile)"
      rc=1
    else
      say "scratch removed, no browser of this round left"
    fi
  fi
  exit "$rc"
}
trap cleanup EXIT INT TERM

[ -x "$PIM_SYNC_BIN" ] || {
  echo "round: not executable: $PIM_SYNC_BIN" >&2
  exit 2
}
[ -x "$HELIUM_BIN" ] || {
  echo "round: not executable: $HELIUM_BIN" >&2
  exit 2
}
for f in "Local State" Default/Cookies; do
  [ -r "$SRC_PROFILE/$f" ] || {
    echo "round: cannot read $SRC_PROFILE/$f" >&2
    exit 2
  }
done
for tool in node sqlite3 sops ssh-to-age jq curl; do
  command -v "$tool" >/dev/null || {
    echo "round: $tool is not on PATH" >&2
    exit 2
  }
done
if ! sudo -n true 2>/dev/null; then
  say "nothing was done: passwordless sudo is refused in this shell (the launcher needs the host key for sops)"
  exit 3
fi

SCRATCH=$(mktemp -d "$XDG_RUNTIME_DIR/pimsync-grant.XXXXXXXX")
say "SCRATCH $SCRATCH"
mkdir -p "$SCRATCH/profile/Default"
chmod 700 "$SCRATCH/profile" "$SCRATCH/profile/Default"
cp "$SRC_PROFILE/Local State" "$SCRATCH/profile/Local State"
for _ in 1 2 3 4 5; do
  if sqlite3 "file:$SRC_PROFILE/Default/Cookies?mode=ro" ".timeout 5000" ".backup '$SCRATCH/profile/Default/Cookies'"; then
    break
  fi
  sleep 1
done
if [ "${COPY_PREFERENCES:-0}" = 1 ]; then
  cp "$SRC_PROFILE/Default/Preferences" "$SCRATCH/profile/Default/Preferences"
fi
sessions=$(sqlite3 "$SCRATCH/profile/Default/Cookies" "select count(*) from cookies where host_key = '.google.com' and name = 'SID';")
say "cookie jar copied to tmpfs: $(sqlite3 "$SCRATCH/profile/Default/Cookies" 'select count(*) from cookies;') cookies, $sessions Google session cookie(s) (values never read here)"
[ "$sessions" -ge 1 ] || {
  say "no Google session in the jar: a sign-in would need the owner; nothing was done"
  exit 4
}
if [ "${ROUND_CHECK_ONLY:-0}" = 1 ]; then
  say "check only: preparation works, no grant was made"
  exit 0
fi

: >"$SCRATCH/seen"
mkfifo -m 600 "$SCRATCH/ctl"
node "$HERE/scripts/lib/pim-sync-consent-driver.mjs" --browser "$HELIUM_BIN" --profile "$SCRATCH/profile" --idle-ms "${DRIVER_IDLE_MS:-300000}" <"$SCRATCH/ctl" >"$SCRATCH/driver.out" 2>&1 &
DRV=$!
exec 9>"$SCRATCH/ctl"
FD9=1
for _ in $(seq 1 120); do
  grep -q '^READY' "$SCRATCH/driver.out" && break
  kill -0 "$DRV" 2>/dev/null || break
  sleep 0.5
done
grep -q '^READY' "$SCRATCH/driver.out" || {
  say "the browser did not start"
  cat "$SCRATCH/driver.out"
  exit 5
}
say "browser up: $(grep -m1 '^READY' "$SCRATCH/driver.out")"

# Which accounts this browser is signed in to decides what can be renewed
# without the owner: a grant needs a live session for its account.
printf 'ACCOUNTS\n' >&9
for _ in $(seq 1 200); do
  grep -q '^\[accounts\]' "$SCRATCH/driver.out" && break
  kill -0 "$DRV" 2>/dev/null || break
  sleep 0.5
done
say "account page: $(grep -m1 '^\[account-page\]' "$SCRATCH/driver.out" | sed 's/^\[account-page\] //')"
say "chooser page: $(grep -m1 '^\[chooser-page\]' "$SCRATCH/driver.out" | sed 's/^\[chooser-page\] //')"
signed=$(grep '^\[accounts\]' "$SCRATCH/driver.out" | sed 's/^\[accounts\] //' | tr '\n' ' ' || true)
case $signed in
none:*) signed=" " ;;
esac
say "accounts this browser can consent for: ${signed:-none}"
if [ "${ROUND_MANUAL:-0}" -gt 0 ]; then
  say "manual hold for ${ROUND_MANUAL}s: commands go to $SCRATCH/ctl (INFO, NAV <url>, TEXT [n], EVAL <js>, ACCOUNTS); end: touch $SCRATCH/stop"
  hold=$((SECONDS + ROUND_MANUAL))
  while [ "$SECONDS" -lt "$hold" ] && [ ! -e "$SCRATCH/stop" ] && kill -0 "$DRV" 2>/dev/null; do
    sleep 1
  done
  exit 0
fi
case " $LAUNCHER_ARGS " in
*" --account "*) ;;
*)
  personal=no
  work=no
  # shellcheck disable=SC2154
  case " $signed " in
  *" lartyhd@gmail.com "*) personal=yes ;;
  esac
  case " $signed " in
  *" lars@helpless.ai "*) work=yes ;;
  esac
  if [ "$personal" = yes ] && [ "$work" = yes ]; then
    :
  elif [ "$personal" = yes ]; then
    LAUNCHER_ARGS="$LAUNCHER_ARGS --account personal"
  elif [ "$work" = yes ]; then
    LAUNCHER_ARGS="$LAUNCHER_ARGS --account work"
  else
    say "neither pim-sync account is signed in to this browser: a grant would need the owner's password; nothing was done"
    exit 6
  fi
  ;;
esac
if [ "${ROUND_PROBE_ONLY:-0}" = 1 ]; then
  say "probe only: the session list was read, no grant was made"
  exit 0
fi
say "launcher arguments: $LAUNCHER_ARGS"

cd "$REPO"
# shellcheck disable=SC2086 # LAUNCHER_ARGS is a word list by contract
scripts/pim-sync-consent.sh $LAUNCHER_ARGS --pim-sync "$PIM_SYNC_BIN" >"$SCRATCH/launcher.log" 2>&1 &
LAU=$!
say "launcher pid $LAU ($LAUNCHER_ARGS), waiting for its consent URLs"

fed=0
helps=0
aborts=0
outcome=launcher-ended
limit=$((SECONDS + 1800))
while kill -0 "$LAU" 2>/dev/null; do
  urls=$(grep -c 'open in a browser on this host: ' "$SCRATCH/launcher.log" || true)
  if [ "$urls" -gt "$fed" ]; then
    fed=$urls
    email=$(grep 'consent as ' "$SCRATCH/launcher.log" | tail -1 | sed -E 's/.*consent as //')
    grep 'open in a browser on this host: ' "$SCRATCH/launcher.log" | tail -1 | sed 's/^ *open in a browser on this host: //' >"$SCRATCH/url.$fed.txt"
    say "grant $fed: $email -> $(sed -E 's#(https://[^?]+)\?.*#\1?…#' "$SCRATCH/url.$fed.txt")"
    printf 'AUTO\t%s\t%s\n' "$email" "$SCRATCH/url.$fed.txt" >&9
  fi
  now_helps=$(grep -c '^NEED-HELP' "$SCRATCH/driver.out" || true)
  if [ "$now_helps" -gt "$helps" ]; then
    helps=$now_helps
    say "the driver needs a hand on grant $fed: $(grep '^NEED-HELP' "$SCRATCH/driver.out" | tail -1)"
    say "manual commands: printf 'TEXT\\n' > $SCRATCH/ctl   (INFO, CLICK <n>, CLICKTEXT <text>, RESUME); end the round: touch $SCRATCH/stop"
    hand=$((SECONDS + MANUAL_WAIT))
    while :; do
      [ -e "$SCRATCH/stop" ] && {
        outcome=stopped-by-hand
        break 2
      }
      [ "$(grep -c '^RESULT OK' "$SCRATCH/driver.out" || true)" -ge "$fed" ] && break
      [ "$(grep -c '^RESULT ABORT' "$SCRATCH/driver.out" || true)" -gt "$aborts" ] && break
      kill -0 "$DRV" 2>/dev/null || break
      kill -0 "$LAU" 2>/dev/null || break
      [ "$SECONDS" -ge "$hand" ] && {
        outcome=manual-wait-over
        break 2
      }
      sleep 1
    done
  fi
  if [ "$(grep -c '^RESULT ABORT' "$SCRATCH/driver.out" || true)" -gt "$aborts" ]; then
    aborts=$(grep -c '^RESULT ABORT' "$SCRATCH/driver.out" || true)
    outcome=driver-aborted
    break
  fi
  if grep -qE '^(BROWSER-EXIT|IDLE-EXIT|STDIN-CLOSED)' "$SCRATCH/driver.out"; then
    outcome=browser-gone
    break
  fi
  [ "$SECONDS" -ge "$limit" ] && {
    outcome=time-limit
    break
  }
  sleep 0.5
done
sleep 1
if kill -0 "$LAU" 2>/dev/null; then
  kill "$LAU" 2>/dev/null || true
  wait "$LAU" 2>/dev/null || true
  lrc=terminated
else
  lrc=0
  wait "$LAU" 2>/dev/null || lrc=$?
fi
say "launcher ended: $lrc; outcome: $outcome; grants offered: $fed; RESULT OK: $(grep -c '^RESULT OK' "$SCRATCH/driver.out" || true); tokens written: $(grep -c '^pim-sync-consent: wrote pim_sync_token_' "$SCRATCH/launcher.log" || true)"

sed -E 's#(https://[^? ]+)\?[^ ]*#\1?…#g' "$SCRATCH/launcher.log" >"$OUT_DIR/launcher-$stamp.log"
cp "$SCRATCH/driver.out" "$OUT_DIR/driver-$stamp.log"
say "kept logs: $OUT (this), $OUT_DIR/launcher-$stamp.log, $OUT_DIR/driver-$stamp.log (query strings cut)"
case $outcome in
launcher-ended) [ "$lrc" = 0 ] ;;
*) false ;;
esac
