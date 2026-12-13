#!/usr/bin/env bash
# Behavioral + wiring fixtures for walk_cached, the stale-while-revalidate
# layer of the system-health collector (modules/nixos/services/system-health.nix,
# io-perf plan A04, 2026-12-10).
#
# WHY: the six trailing-24h COUNT walks of busy units (forgejo-auth,
# flm-coredumps, pma-fb, pma-timeouts, pma-commits, pocket-id) re-read a
# full day of that unit's journal every 2 minutes. walk_cached computes a
# count at most every 1800 s and replays it from a state file in between.
# That state file is a new input to a root collector in a world-writable
# 1777 directory, so every way it can be wrong is pinned here by driving
# the REAL function extracted from the staged module (never a hand-copied
# twin) against a fake journalctl:
#   no cache                  -> one walk, cache line "<status> <count> <epoch>"
#   fresh cache               -> replayed, journalctl NOT called
#   age 1799 s                -> still fresh (the budget is `-lt 1800`)
#   age 1800 s                -> recomputed
#   epoch ahead of the clock  -> recomputed (age < 0 is never fresh)
#   corrupt line              -> recomputed (shape is exactly 3 integers)
#   cached FAILURE (2 / 124)  -> never trusted, recomputed
#   walk fails (rc 2)         -> failure surfaced, nothing cached, a stale
#                                cache line is left as it was
#   walk times out (124)      -> surfaced, nothing cached
#   journalctl rc 1 (no match)-> valid empty count, cached, replayed with
#                                its status
#   cache directory unwritable-> the walk result is still returned
# Static wiring pins: the six routes go through walk_cached and no longer
# through walk_journal, the TTL literal and the cache file name stay in the
# extracted function, the corpse reaper still matches the cache tmp names,
# and the oomd walk is still a plain walk_journal (the cursor variant was
# removed again on 2026-12-10 after measurement).
set -uo pipefail

MODULE="${1:?usage: test-system-health-walk-cache.sh <path/to/system-health.nix>}"

PASS_CNT=0
FAIL_CNT=0
ok() { PASS_CNT=$((PASS_CNT + 1)); }
bad() {
  echo "FAIL: $1" >&2
  FAIL_CNT=$((FAIL_CNT + 1))
}

WORK="$(mktemp -d)"
trap 'chmod -R u+w "$WORK" 2>/dev/null; rm -rf "$WORK"' EXIT
ORIG_PATH="$PATH"
NOW="$(date +%s)"

# ── Extract the REAL walk_cached function from the staged module ────────
# Same seam as test-system-health-freshness.sh: dedent the nix string's
# 10 spaces and turn the nix escape ''${ back into a shell ${.
FN_TEXT="$(sed -n '/^          walk_cached() {$/,/^          }$/p' "$MODULE" | sed 's/^          //; s/''\$/\$/g')"
if [ -n "$FN_TEXT" ] && printf '%s\n' "$FN_TEXT" | grep -q '^walk_cached() {$'; then
  ok
else
  bad "wiring: walk_cached() not found in $(basename "$MODULE") (moved, renamed or refactored past extraction)"
  echo "$PASS_CNT passed, $FAIL_CNT failed"
  exit 1
fi

# Harness: the collector wrapper's shell options, a timeout() that can
# fake the 124 of a killed walk without waiting, the function, one call.
HARNESS="timeout() { if [ \"\${FAKE_TIMEOUT:-0}\" = 1 ]; then return 124; fi; shift; \"\$@\"; }
${FN_TEXT}
walk_cached \"\$1\" \"\$2\" \"\$3\" \"\$4\" \"\$5\" \"\$6\""

mkdir -p "$WORK/bin"
cat >"$WORK/bin/journalctl" <<'FAKE'
#!/usr/bin/env bash
# Fixture double: one recorded line per call, FAKE_LINES output lines, exit FAKE_RC.
printf 'call %s\n' "$*" >> "$FAKE_CALLS"
i=0
while [ "$i" -lt "${FAKE_LINES:-3}" ]; do
  printf 'line %s\n' "$i"
  i=$((i + 1))
done
exit "${FAKE_RC:-0}"
FAKE
chmod +x "$WORK/bin/journalctl"

FX=""
OUT=""
CALLS=0
CACHE=""
leg() { # leg <name> <cache line or -> [VAR=value ...]
  local name="$1" cache_line="$2"
  FX="$WORK/$name"
  shift 2
  mkdir -p "$FX/tfd" "$FX/out"
  if [ "$cache_line" != "-" ]; then
    printf '%s\n' "$cache_line" >"$FX/tfd/.system_health_walk_test-key_state"
  fi
  OUT=""
  CALLS=0
  CACHE="absent"
  OUT="$(env "$@" PATH="$WORK/bin:$ORIG_PATH" NOW_EPOCH="$NOW" textfileDir="$FX/tfd" FAKE_CALLS="$FX/calls" \
    bash -euo pipefail -c "$HARNESS" _ "$FX/out/result" test-key test.service -24h 'pattern' 60)" ||
    bad "leg $name: the harness exited non-zero"
  if [ -f "$FX/calls" ]; then
    CALLS="$(grep -c '' "$FX/calls")"
  fi
  if [ -f "$FX/tfd/.system_health_walk_test-key_state" ]; then
    CACHE="$(head -c 64 "$FX/tfd/.system_health_walk_test-key_state")"
  fi
}

assert_leg() { # assert_leg <description> <want out> <want calls>
  if [ "$OUT" = "$2" ] && [ "$CALLS" = "$3" ]; then
    ok
  else
    bad "$1: got out '$OUT' with $CALLS journalctl call(s), want '$2' with $3"
  fi
}
assert_cache() { # assert_cache <description> <want cache line|absent>
  if [ "$CACHE" = "$2" ]; then ok; else bad "$1: cache is '$CACHE', want '$2'"; fi
}

# ── Behavior ────────────────────────────────────────────────────────────
leg no-cache -
assert_leg "no cache: one walk" "0 3" 1
assert_cache "no cache: cache line written" "0 3 $NOW"

leg fresh "0 7 $((NOW - 100))"
assert_leg "fresh cache (100 s): replayed, journalctl not called" "0 7" 0
assert_cache "fresh cache: left as it was" "0 7 $((NOW - 100))"

leg boundary-1799 "1 4 $((NOW - 1799))"
assert_leg "age 1799 s: still fresh (budget is -lt 1800), status kept" "1 4" 0

leg boundary-1800 "0 4 $((NOW - 1800))"
assert_leg "age 1800 s: recomputed" "0 3" 1
assert_cache "age 1800 s: cache line replaced" "0 3 $NOW"

leg future "0 4 $((NOW + 5))"
assert_leg "epoch ahead of the clock: recomputed" "0 3" 1

leg corrupt-text garbage
assert_leg "corrupt cache line (text): recomputed" "0 3" 1
leg corrupt-short "1 2"
assert_leg "corrupt cache line (two fields): recomputed" "0 3" 1
leg corrupt-long "0 3 $NOW 4"
assert_leg "corrupt cache line (four fields): recomputed" "0 3" 1
leg corrupt-empty ""
assert_leg "corrupt cache line (empty): recomputed" "0 3" 1

leg cached-failure "2 5 $((NOW - 100))"
assert_leg "cached rc 2 is never trusted: recomputed" "0 3" 1
leg cached-timeout "124 0 $((NOW - 100))"
assert_leg "cached timeout is never trusted: recomputed" "0 3" 1

leg walk-rc2 - FAKE_RC=2
assert_leg "walk exits 2: failure surfaced with the count" "2 3" 1
assert_cache "walk exits 2: nothing cached" absent

leg walk-rc2-stale-cache "0 9 $((NOW - 5000))" FAKE_RC=2
assert_leg "walk exits 2 over a stale cache: failure surfaced" "2 3" 1
assert_cache "walk exits 2 over a stale cache: the old line is left alone" "0 9 $((NOW - 5000))"

leg walk-timeout - FAKE_TIMEOUT=1
assert_leg "walk times out: 124 surfaced" "124 0" 1
assert_cache "walk times out: nothing cached" absent

leg rc1-empty - FAKE_LINES=0 FAKE_RC=1
assert_leg "journalctl rc 1: valid empty count" "1 0" 1
assert_cache "journalctl rc 1: cached" "1 0 $NOW"

leg rc1-replay "1 0 $((NOW - 100))"
assert_leg "replay keeps status 1 (no matches) of the cached walk" "1 0" 0

if [ "$(id -u)" = 0 ]; then
  echo "SKIP: unwritable cache dir (root ignores the mode bit)"
else
  leg unwritable -
  chmod 555 "$FX/tfd"
  rm -f "$FX/out/result" "$FX/calls"
  OUT=""
  CALLS=0
  CACHE="absent"
  OUT="$(PATH="$WORK/bin:$ORIG_PATH" NOW_EPOCH="$NOW" textfileDir="$FX/tfd" FAKE_CALLS="$FX/calls" \
    bash -euo pipefail -c "$HARNESS" _ "$FX/out/result" test-key test.service -24h 'pattern' 60)" ||
    bad "leg unwritable: the harness exited non-zero"
  if [ -f "$FX/calls" ]; then CALLS="$(grep -c '' "$FX/calls")"; fi
  chmod 755 "$FX/tfd"
  if [ -f "$FX/tfd/.system_health_walk_test-key_state" ]; then
    CACHE="$(head -c 64 "$FX/tfd/.system_health_walk_test-key_state")"
  fi
  assert_leg "cache dir unwritable: the walk result is still returned" "0 3" 1
  assert_cache "cache dir unwritable: nothing cached" absent
fi

# ── Static wiring pins ──────────────────────────────────────────────────
# One pin per route: the cached form must exist and the old form must be
# gone. A module-wide `grep -q walk_cached` cannot see one route falling
# back to walk_journal.
declare -A ROUTES=(
  [forgejo - auth]=forgejo.service
  [flm - coredumps]=fastflowlm.service
  [pma - fb]=projects-management-automation.service
  [pma - timeouts]=projects-management-automation.service
  [pma - commits]=projects-management-automation.service
  [pocket - id]=pocket-id.service
)
for key in forgejo-auth flm-coredumps pma-fb pma-timeouts pma-commits pocket-id; do
  if grep -Fq "walk_cached \"\$WALK_DIR/$key\" \"$key\" ${ROUTES[$key]} \"-24h\"" "$MODULE"; then
    ok
  else
    bad "wiring: route $key no longer goes through walk_cached"
  fi
  if grep -Fq "walk_journal \"\$WALK_DIR/$key\" " "$MODULE"; then
    bad "wiring: route $key is back on walk_journal (the 24h scan every 2 minutes)"
  else
    ok
  fi
done
# Budgets and names stay inside the extracted function, digit-bounded: a
# mutated `-lt 18000` or `-lt 180` must fail for the right reason.
if printf '%s\n' "$FN_TEXT" | grep -Eq -- '-lt 1800([^0-9]|\$)'; then
  ok
else
  bad "wiring: the 1800 s cache budget literal vanished from walk_cached"
fi
if printf '%s\n' "$FN_TEXT" | grep -Fq '.system_health_walk_'; then
  ok
else
  bad "wiring: the cache file name prefix vanished from walk_cached"
fi
# The collector's SIGKILL-corpse reaper must still match the cache tmp names
# (<prefix><key>_state.XXXXXX), or killed runs litter the textfile dir.
if grep -Fq "-name '.system_health_*_state.??????'" "$MODULE"; then
  ok
else
  bad "wiring: the .system_health_*_state.?????? reaper line is gone"
fi
# Only successful walks are cached; the failure branch must stay open to a
# recompute (a cached rc 2 or 124 would freeze a scrape error for 30 min).
if printf '%s\n' "$FN_TEXT" | grep -Eq 'if \[ "\$status" -le 1 \]; then'; then
  ok
else
  bad "wiring: the status<=1 gate in front of the cache write is gone"
fi
# The oomd walk stays a plain window walk (io-perf plan D4 deviation,
# 2026-12-10: a unit-filtered window query costs the same as a cursor walk).
if grep -Fq 'walk_journal "$WALK_DIR/oomd" systemd-oomd "-24h" "Marked.*for killing" 60 &' "$MODULE"; then
  ok
else
  bad "wiring: the oomd walk is no longer the plain walk_journal window walk"
fi
if grep -Eq 'oomd_walk|oomd_cursor' "$MODULE"; then
  bad "wiring: oomd cursor machinery is back (removed 2026-12-10, see the module comment)"
else
  ok
fi
# A corrupt oomd total must not break the alert comparison.
if grep -Fq 'echo "$prev_oomd" | grep -qE '\''^[0-9]+$'\'' || prev_oomd=0' "$MODULE"; then
  ok
else
  bad "wiring: the numeric guard on the persisted oomd total is gone"
fi

echo "$PASS_CNT passed, $FAIL_CNT failed"
[ "$FAIL_CNT" -eq 0 ] || exit 1
