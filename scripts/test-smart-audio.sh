#!/usr/bin/env bash
# Regression fixtures for the smart-audio daemon embedded in
# modules/nixos/desktop/smart-audio.nix (the `smart-audio-daemon =
# pkgs.writeScriptBin ...` Nix indented string).
#
# WHY: the daemon's logic lives in a Nix string, so nothing type-checks or
# unit-tests it — the socket selection, the settle/cooldown loop and the
# profile-already short-circuit were all verified by reading the source and
# living with the result (2026-12-03: 46 switches in 14 days; 2026-12-31:
# audio stuck on the monitor after focus moved to the TV). Those paths are
# pure selection/timing logic against three external tools (niri, pw-dump,
# wpctl), which a file-driven stub reproduces exactly. This extracts the REAL
# daemon body from the module and drives it through stub binaries, pinning:
#
#   a. stale-socket    XDG_RUNTIME_DIR holds a NEWER niri.stale.sock that does
#                      not answer plus an older niri.good.sock that does: the
#                      daemon must probe newest-first, skip the dead one and
#                      listen through niri.good.sock without a wait round.
#   b. late-socket     XDG_RUNTIME_DIR starts EMPTY; niri.good.sock appears
#                      ~1 s later: one "waiting" round, no FATAL, listening.
#   c. settle-cooldown focus timeline on DP-2 (SETTLE 0.3 s, COOLDOWN 1.0 s):
#                      a 0.15 s blip → no switch; a dwell ≥ SETTLE → switch
#                      (set-profile 49 3); focus flipping to DP-1 and back
#                      inside COOLDOWN (anchored on the daemon's own switch)
#                      → no switch; a later dwell → switch back
#                      (set-profile 49 1) ≥ COOLDOWN after the first.
#   d. profile-already active profile already matches the focused output:
#                      "Profile already … keeping the sink", zero set-profile.
#
# Run: bash scripts/test-smart-audio.sh
# Needs bash, python3 and coreutils only — no nix, no root, no network.
# Every daemon run is under `timeout 20`; the whole script takes ~12 s.
set -uo pipefail

REPO_ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
MODULE="$REPO_ROOT/modules/nixos/desktop/smart-audio.nix"
[ -f "$MODULE" ] || { echo "module not found: $MODULE" >&2; exit 2; }
command -v python3 >/dev/null 2>&1 || { echo "python3 not found in PATH" >&2; exit 2; }

PASS_CNT=0
FAIL_CNT=0
ok() { PASS_CNT=$((PASS_CNT + 1)); echo "PASS: $*"; }
bad() { echo "FAIL: $*" >&2; FAIL_CNT=$((FAIL_CNT + 1)); }

assert_has() { # assert_has <desc> <file> <fixed substring>
  if grep -qF -- "$3" "$2" 2>/dev/null; then ok "$1"; else bad "$1: missing '$3' in $(basename "$2")"; fi
}
assert_lacks() { # assert_lacks <desc> <file> <fixed substring>
  if grep -qF -- "$3" "$2" 2>/dev/null; then bad "$1: unexpected '$3' in $(basename "$2")"; else ok "$1"; fi
}
assert_line() { # assert_line <desc> <file> <exact line>
  if grep -qxF -- "$3" "$2" 2>/dev/null; then ok "$1"; else bad "$1: missing line '$3' in $(basename "$2")"; fi
}
assert_eq() { # assert_eq <desc> <expected> <actual>
  if [ "$2" = "$3" ]; then ok "$1"; else bad "$1: expected '$2', got '$3'"; fi
}
assert_range() { # assert_range <desc> <actual> <min-inclusive> <max-exclusive> (integers, ms)
  case "$2" in '' | *[!0-9-]*) bad "$1: '$2' is not an integer"; return ;; esac
  if [ "$2" -ge "$3" ] && [ "$2" -lt "$4" ]; then ok "$1"; else bad "$1: expected $3 <= value < $4, got '$2'"; fi
}
assert_ge() { # assert_ge <desc> <actual> <min-inclusive> (integers, ms)
  assert_range "$1" "$2" "$3" 1000000000
}
count() { grep -cF -- "$1" "$2" || true; } # count <fixed substring> <file>

WORK="$(mktemp -d)"
DAEMON_PID=""
cleanup() {
  [ -n "$DAEMON_PID" ] && kill "$DAEMON_PID" 2>/dev/null
  rm -rf "$WORK"
}
trap cleanup EXIT

# ── Extract the daemon body from the module ──────────────────────────────
# The body is the indented string between
# `smart-audio-daemon = pkgs.writeScriptBin "smart-audio-daemon" ''` and the
# first following line that is only whitespace + `'';`. Rendering mirrors
# what Nix does with an indented string: strip the common 8-space
# indentation and turn ''${ back into ${. The first body line is the shebang
# with the interpolated interpreter path — dropped, the test runs the body
# with python3 from PATH.
DAEMON="$WORK/smart-audio-daemon.py"
marker='smart-audio-daemon = pkgs.writeScriptBin'
start="$(grep -n -F "$marker" "$MODULE" | head -n1 | cut -d: -f1)"
if [ -n "$start" ] && [ "$(grep -c -F "$marker" "$MODULE")" -eq 1 ]; then
  end="$(sed -n "$((start + 1)),\$ {/^ *'';\$/=}" "$MODULE" | head -n 1)"
  if [ -n "$end" ]; then
    cat > "$WORK/unescape.sed" <<'SED'
s/^        //
s/''\${/${/g
SED
    sed -n "$((start + 1)),$((end - 1))p" "$MODULE" | sed -f "$WORK/unescape.sed" > "$WORK/daemon.raw"
    # shellcheck disable=SC2016  # the Nix interpolation is compared literally
    assert_eq "extract: first body line is the Nix shebang" '#!${pkgs.python3.interpreter}' "$(head -n1 "$WORK/daemon.raw")"
    sed '1d' "$WORK/daemon.raw" > "$DAEMON"
    if python3 -m py_compile "$DAEMON" 2> "$WORK/pycompile.err"; then
      ok "extract: rendered daemon passes python3 -m py_compile ($(wc -l < "$DAEMON") lines)"
    else
      bad "extract: py_compile failed: $(tr '\n' ' ' < "$WORK/pycompile.err")"
    fi
    assert_lacks "extract: no Nix indented-string escape left in the body" "$DAEMON" "''"
    for var in SMART_AUDIO_DEVICE_NAME SMART_AUDIO_OUTPUTS SMART_AUDIO_SETTLE_SEC SMART_AUDIO_COOLDOWN_SEC; do
      assert_has "extract: daemon reads $var" "$DAEMON" "$var"
    done
  else
    bad "extract: closing ''; not found after the writeScriptBin line"
  fi
else
  bad "extract: writeScriptBin start marker not found exactly once"
fi
if [ ! -s "$DAEMON" ]; then
  echo "smart-audio daemon fixtures: extraction failed, nothing to run ($FAIL_CNT failed)"
  exit 1
fi

# ── Stubs: niri / pw-dump / wpctl ────────────────────────────────────────
# One python file behind three names (the wrappers below). All state lives in
# the per-leg directory (STUB_STATE_DIR, inherited by every subprocess the
# daemon spawns), so a leg is fully described by the files it starts with:
#   focus      output niri currently focuses on         (DP-1 / DP-2)
#   profile    profile WirePlumber has active on the card
#   wpctl.log  every wpctl call: "<ms since the event stream started> <args>"
#   niri.log   every niri call:  "<rc> <NIRI_SOCKET> <args>"
#   t0         wall-clock time the event stream opened
STUB="$WORK/stub"
mkdir -p "$STUB"
cat > "$STUB/stub.py" <<'PY'
"""Test double for niri, pw-dump and wpctl (argv[1] names the tool).

niri     answers rc 0 only when NIRI_SOCKET ends in niri.good.sock (rc 1
                  otherwise: a compositor socket file left behind by a crash).
                  `msg --json workspaces` / `focused-window` derive from the focus
                  file; `msg --json event-stream` emits WorkspacesChanged events on
                  the STUB_TIMELINE clock, keeps the stream open STUB_TAIL seconds,
                  then exits 0. A timeline entry is [anchor, "DP-x"] where anchor is
                  seconds since the stream opened (number) or "profile+X": X seconds
                  after the daemon's FIRST `wpctl set-profile` (so a leg can provoke
                  focus changes inside the daemon's cooldown however slow the host).
  pw-dump  one alsa_card.pci-0000_c6_00.1 device (id 49; EnumProfile 1 =
         output:hdmi-stereo-extra1, 3 = output:hdmi-stereo-extra2; active
         Profile read from the profile file) and its sink Node (id 97),
         named alsa_output.pci-0000_c6_00.1.<profile suffix>.
wpctl    appends "<ms since the event stream started> <args>" to wpctl.log;
         `set-profile <id> <idx>` rewrites the profile file. Always rc 0.
"""
import json
import os
import sys
import time

STATE = os.environ["STUB_STATE_DIR"]
GOOD_SOCKET = "niri.good.sock"
CARD = "pci-0000_c6_00.1"
PROFILE_BY_INDEX = {"1": "output:hdmi-stereo-extra1", "3": "output:hdmi-stereo-extra2"}
INDEX_BY_PROFILE = {name: int(idx) for idx, name in PROFILE_BY_INDEX.items()}
TIMELINE = json.loads(os.environ.get("STUB_TIMELINE", "[]"))
TAIL_SEC = float(os.environ.get("STUB_TAIL", "1.0"))
NIRI_COMMANDS = (
    ["msg", "--json", "workspaces"],
    ["msg", "--json", "focused-window"],
    ["msg", "--json", "event-stream"],
)


def path(name):
    return os.path.join(STATE, name)


def read(name, default):
    try:
        with open(path(name)) as handle:
            return handle.read().strip()
    except OSError:
        return default


def write(name, value):
    # rename(2) so the daemon never observes a half-written focus/profile file
    tmp = path(name + ".tmp")
    with open(tmp, "w") as handle:
        handle.write(value)
    os.replace(tmp, path(name))


def append(name, line):
    with open(path(name), "a") as handle:
        handle.write(line + "\n")


def ms_since_stream():
    try:
        with open(path("t0")) as handle:
            t0 = float(handle.read())
    except (OSError, ValueError):
        return -1
    return int((time.time() - t0) * 1000)


def first_set_profile_ms():
    """Stream-clock ms of the daemon's first `wpctl set-profile`, waiting for it."""
    deadline = time.monotonic() + 15.0
    while time.monotonic() < deadline:
        for line in read("wpctl.log", "").splitlines():
            parts = line.split()
            if len(parts) >= 2 and parts[1] == "set-profile":
                return int(parts[0])
        time.sleep(0.01)
    return None


def target_ms(anchor):
    """Timeline anchor → stream-clock ms (None = anchor never happened)."""
    if isinstance(anchor, str) and anchor.startswith("profile+"):
        base = first_set_profile_ms()
        if base is None:
            return None
        return base + float(anchor[len("profile+"):]) * 1000
    return float(anchor) * 1000


def workspaces():
    focus = read("focus", "DP-1")
    return [
        {"id": 1, "output": "DP-1", "is_focused": focus == "DP-1"},
        {"id": 2, "output": "DP-2", "is_focused": focus == "DP-2"},
    ]


def workspaces_changed():
    return json.dumps({"WorkspacesChanged": {"workspaces": workspaces()}})


def niri(args):
    sock = os.environ.get("NIRI_SOCKET", "")
    if not sock.endswith(GOOD_SOCKET):
        append("niri.log", "1 %s %s" % (sock or "-", " ".join(args)))
        return 1
    if args not in NIRI_COMMANDS:
        append("niri.log", "2 %s %s" % (sock, " ".join(args)))
        return 2
    append("niri.log", "0 %s %s" % (sock, " ".join(args)))
    if args == NIRI_COMMANDS[0]:
        print(json.dumps(workspaces()))
    elif args == NIRI_COMMANDS[1]:
        wid = 1 if read("focus", "DP-1") == "DP-1" else 2
        print(json.dumps({"id": 10, "workspace_id": wid, "title": "stub"}))
    else:
        write("t0", str(time.time()))
        started = time.monotonic()
        print(workspaces_changed(), flush=True)
        for anchor, output in TIMELINE:
            ms = target_ms(anchor)
            if ms is not None:
                delay = ms / 1000 - (time.monotonic() - started)
                if delay > 0:
                    time.sleep(delay)
            write("focus", output)
            print(workspaces_changed(), flush=True)
        time.sleep(TAIL_SEC)
    return 0


def pw_dump(_args):
    profile = read("profile", PROFILE_BY_INDEX["1"])
    print(json.dumps([
        {
            "id": 49,
            "type": "PipeWire:Interface:Device",
            "info": {
                "props": {"device.name": "alsa_card." + CARD},
                "params": {
                    "EnumProfile": [
                        {"index": int(idx), "name": name}
                        for idx, name in PROFILE_BY_INDEX.items()
                    ],
                    "Profile": [{"index": INDEX_BY_PROFILE.get(profile, 0), "name": profile}],
                },
            },
        },
        {
            "id": 97,
            "type": "PipeWire:Interface:Node",
            "info": {
                "props": {
                    "node.name": "alsa_output."
                    + CARD
                    + "."
                    + profile[len("output:"):]
                }
            },
        },
    ]))
    return 0


def wpctl(args):
    append("wpctl.log", "%d %s" % (ms_since_stream(), " ".join(args)))
    if len(args) == 3 and args[0] == "set-profile":
        write("profile", PROFILE_BY_INDEX.get(args[2], "output:unknown-" + args[2]))
    return 0


def main():
    role, args = sys.argv[1], sys.argv[2:]
    if role == "niri":
        return niri(args)
    if role == "pw-dump":
        return pw_dump(args)
    if role == "wpctl":
        return wpctl(args)
    return 2


if __name__ == "__main__":
    sys.exit(main())
PY
for tool in niri pw-dump wpctl; do
  printf '#!/bin/sh\nexec python3 %q %s "$@"\n' "$STUB/stub.py" "$tool" > "$STUB/$tool"
  chmod +x "$STUB/$tool"
done

# ── Daemon runner ────────────────────────────────────────────────────────
OUTPUTS_JSON='{"DP-1":{"profileName":"output:hdmi-stereo-extra1","sinkName":"alsa_output.{card}.hdmi-stereo-extra1"},"DP-2":{"profileName":"output:hdmi-stereo-extra2","sinkName":"alsa_output.{card}.hdmi-stereo-extra2"}}'
SETTLE_SEC=0.3
# COOLDOWN_SEC is deliberately a full second rather than a few tenths: the
# cooldown leg must fit a ≥ SETTLE dwell that ends before the cooldown does,
# with margin for slow process spawns on either side of the window (leg c).
COOLDOWN_SEC=1.0
COOLDOWN_MS=1000

PROFILE="output:hdmi-stereo-extra1" # active profile a leg starts with (set before new_leg)
LEG=""
LEG_DIR=""

new_leg() { # new_leg <name>: fresh state dir + empty runtime dir
  LEG="$1"
  LEG_DIR="$WORK/$LEG"
  mkdir -p "$LEG_DIR/rt"
  printf 'DP-1\n' > "$LEG_DIR/focus"
  printf '%s\n' "$PROFILE" > "$LEG_DIR/profile"
  : > "$LEG_DIR/wpctl.log"
  : > "$LEG_DIR/niri.log"
}

add_socket() { # add_socket <name> [mtime-epoch]: plain file — the daemon only stats/probes it
  touch -d "@${2:-$(date +%s)}" "$LEG_DIR/rt/$1"
}

run_daemon() { # run_daemon <timeline-json> <tail-sec>; stdout/stderr land in $LEG_DIR
  env -u NIRI_SOCKET \
    PATH="$STUB:$PATH" \
    XDG_RUNTIME_DIR="$LEG_DIR/rt" \
    STUB_STATE_DIR="$LEG_DIR" \
    STUB_TIMELINE="$1" STUB_TAIL="$2" \
    SMART_AUDIO_DEVICE_NAME=auto \
    SMART_AUDIO_OUTPUTS="$OUTPUTS_JSON" \
    SMART_AUDIO_SETTLE_SEC="$SETTLE_SEC" \
    SMART_AUDIO_COOLDOWN_SEC="$COOLDOWN_SEC" \
    timeout 20 python3 "$DAEMON" > "$LEG_DIR/stdout" 2> "$LEG_DIR/stderr" &
  DAEMON_PID=$!
}

wait_daemon() { # wait_daemon <leg>: the stub ends the stream, the daemon must exit 0 by itself
  wait "$DAEMON_PID"
  rc=$?
  DAEMON_PID=""
  assert_eq "$1: daemon exit status (0; 124 would be the timeout)" 0 "$rc"
  assert_has "$1: reached the listening state" "$LEG_DIR/stdout" "[smart-audio] Listening to niri event stream..."
  assert_has "$1: event stream ended cleanly and the daemon exited by itself" "$LEG_DIR/stdout" "[smart-audio] Event stream ended (rc=0)"
  assert_lacks "$1: no FATAL" "$LEG_DIR/stdout" "FATAL"
  [ -s "$LEG_DIR/stderr" ] || return 0
  bad "$1: daemon wrote to stderr: $(tr '\n' ' ' < "$LEG_DIR/stderr")"
}

leg_failures() { # leg_failures <FAIL_CNT before the leg>: dump everything a failing leg produced
  [ "$FAIL_CNT" -gt "$1" ] || return 0
  echo "──── $LEG: daemon stdout ────"; sed 's/^/    /' "$LEG_DIR/stdout"
  [ -s "$LEG_DIR/stderr" ] && { echo "──── $LEG: daemon stderr ────"; sed 's/^/    /' "$LEG_DIR/stderr"; }
  echo "──── $LEG: wpctl.log (ms since stream start) ────"; sed 's/^/    /' "$LEG_DIR/wpctl.log"
  echo "──── $LEG: niri.log (rc NIRI_SOCKET args) ────"; sed 's/^/    /' "$LEG_DIR/niri.log"
}

# ── a. stale socket ignored ──────────────────────────────────────────────
# niri.good.sock is 10 s old and answers; niri.stale.sock is newer (now) and
# is a leftover that does not answer. The daemon must probe newest first, take
# rc 1 from the stale one, fall through to the good one and listen — all on
# the first scan, so no "waiting" round.
LEG_FAILS="$FAIL_CNT"
PROFILE=output:hdmi-stereo-extra1 new_leg stale-socket
now=$(date +%s)
add_socket niri.good.sock "$((now - 10))"
add_socket niri.stale.sock "$now"
run_daemon '[]' 0.5
wait_daemon "stale-socket"
assert_has "stale-socket: resolved the HDMI card by name (SMART_AUDIO_DEVICE_NAME=auto)" "$LEG_DIR/stdout" "[smart-audio] Started (device=alsa_card.pci-0000_c6_00.1 id=49 card=pci-0000_c6_00.1)"
assert_has "stale-socket: parsed SMART_AUDIO_OUTPUTS" "$LEG_DIR/stdout" "[smart-audio] Outputs: ['DP-1', 'DP-2']"
assert_line "stale-socket: probed the dead newest socket (rc 1)" "$LEG_DIR/niri.log" "1 $LEG_DIR/rt/niri.stale.sock msg --json workspaces"
assert_line "stale-socket: listens through niri.good.sock" "$LEG_DIR/niri.log" "0 $LEG_DIR/rt/niri.good.sock msg --json event-stream"
assert_lacks "stale-socket: never subscribes through the stale socket" "$LEG_DIR/niri.log" "niri.stale.sock msg --json event-stream"
stale_ln="$(grep -nF 'niri.stale.sock' "$LEG_DIR/niri.log" | head -n1 | cut -d: -f1)"
good_ln="$(grep -nF 'niri.good.sock' "$LEG_DIR/niri.log" | head -n1 | cut -d: -f1)"
if [ -n "$stale_ln" ] && [ -n "$good_ln" ] && [ "$stale_ln" -lt "$good_ln" ]; then
  ok "stale-socket: newest-first probe order (stale probed at niri.log line $stale_ln, good at $good_ln)"
else
  bad "stale-socket: expected the stale socket probed before the good one (niri.log lines: stale='$stale_ln' good='$good_ln')"
fi
assert_lacks "stale-socket: live socket found on the first scan (no wait round)" "$LEG_DIR/stdout" "waiting for the niri IPC socket"
assert_eq "stale-socket: startup pointed the default sink at DP-1's HDMI sink" 1 "$(count ' set-default 97' "$LEG_DIR/wpctl.log")"
leg_failures "$LEG_FAILS"

# ── b. late socket accepted ──────────────────────────────────────────────
# The runtime dir starts empty; niri.good.sock is created ~1 s after the
# daemon starts. The daemon must log a wait round, re-scan, pick it up and
# listen — never FATAL.
LEG_FAILS="$FAIL_CNT"
PROFILE=output:hdmi-stereo-extra1 new_leg late-socket
run_daemon '[]' 0.5
( sleep 1; touch "$LEG_DIR/rt/niri.good.sock" ) &
SOCK_PID=$!
wait_daemon "late-socket"
wait "$SOCK_PID" 2>/dev/null
assert_has "late-socket: waited through the empty runtime dir" "$LEG_DIR/stdout" "[smart-audio] waiting for the niri IPC socket..."
assert_line "late-socket: listens through the late niri.good.sock" "$LEG_DIR/niri.log" "0 $LEG_DIR/rt/niri.good.sock msg --json event-stream"
leg_failures "$LEG_FAILS"

# ── c. settle / cooldown ─────────────────────────────────────────────────
# Audio starts on DP-1 (profile extra1, focus DP-1). Focus timeline; SETTLE
# 0.3 s, COOLDOWN 1.0 s; "profile+X" = X s after the daemon's own first
# set-profile (T1 below), so the leg does not depend on host speed:
#   1.50 → DP-2, 1.65 → DP-1   0.15 s blip < SETTLE, after the startup
#                              cooldown: the settle timer fires with focus
#                              back on DP-1 → "Not switching", no wpctl
#   2.50 → DP-2                dwell ≥ SETTLE → switch: set-profile 49 3 (T1)
#                              no earlier than 2.5 + SETTLE
#   profile+0.3 → DP-1         the daemon finishes the DP-2 switch (≥ 0.3 s)
#                              and reads this with focus still on DP-1: a
#                              dwell ≥ SETTLE, but inside COOLDOWN (which
#                              ends ≥ 0.3 + COOLDOWN after T1)
#   profile+1.2 → DP-2         back before the cooldown ends: without the
#                              cooldown the settle timer would have switched
#                              (≥ T1+0.73); with it the timer re-arms and
#                              focus is re-confirmed as DP-2 → "Not
#                              switching", no set-profile 49 1 until 2.0
#   profile+2.0 → DP-1         past the cooldown: switch back, set-profile
#                              49 1 (T2) ≥ COOLDOWN after the first switch
#                              completed (its set-default = last_switch)
# The stream stays open 1.5 s after the last change so the final switch and
# its set-default complete before the stub exits (which ends the daemon).
LEG_FAILS="$FAIL_CNT"
PROFILE=output:hdmi-stereo-extra1 new_leg settle-cooldown
add_socket niri.good.sock
run_daemon '[[1.5,"DP-2"],[1.65,"DP-1"],[2.5,"DP-2"],["profile+0.3","DP-1"],["profile+1.2","DP-2"],["profile+2.0","DP-1"]]' 1.5
wait_daemon "settle-cooldown"
assert_has "settle-cooldown: startup kept DP-1's already-active profile" "$LEG_DIR/stdout" "[smart-audio] Profile already output:hdmi-stereo-extra1; keeping the sink"
assert_has "settle-cooldown: blip (< SETTLE) — focus re-confirmed, not switched" "$LEG_DIR/stdout" "[smart-audio] Not switching to DP-2: focus is now DP-1"
assert_has "settle-cooldown: dwell (≥ SETTLE) — switched to DP-2" "$LEG_DIR/stdout" "[smart-audio] Switching to DP-2 (device=49 profile=output:hdmi-stereo-extra2)"
assert_has "settle-cooldown: dwell — routed to the DP-2 sink" "$LEG_DIR/stdout" "[smart-audio] Audio routed to DP-2 (node 97)"
assert_has "settle-cooldown: DP-1 dwell inside COOLDOWN — dropped, focus re-confirmed as DP-2" "$LEG_DIR/stdout" "[smart-audio] Not switching to DP-1: focus is now DP-2"
assert_has "settle-cooldown: dwell after COOLDOWN — switched back to DP-1" "$LEG_DIR/stdout" "[smart-audio] Switching to DP-1 (device=49 profile=output:hdmi-stereo-extra1)"
assert_has "settle-cooldown: routed back to the DP-1 sink" "$LEG_DIR/stdout" "[smart-audio] Audio routed to DP-1 (node 97)"
mapfile -t switches < <(grep -F ' set-profile ' "$LEG_DIR/wpctl.log")
assert_eq "settle-cooldown: exactly two profile switches reached wpctl" 2 "${#switches[@]}"
if [ "${#switches[@]}" -ge 2 ]; then
  read -r t1 _ id1 idx1 <<< "${switches[0]}"
  read -r t2 _ id2 idx2 <<< "${switches[1]}"
  assert_eq "settle-cooldown: first switch = DP-2's profile index on device 49" "49 3" "$id1 $idx1"
  assert_eq "settle-cooldown: second switch = DP-1's profile index on device 49" "49 1" "$id2 $idx2"
  assert_ge "settle-cooldown: blip never reached wpctl — first switch only after the 2.5 s dwell + SETTLE (2.75 s)" "$t1" 2750
  assert_ge "settle-cooldown: DP-1 dwell inside COOLDOWN never reached wpctl — second switch ≥ 2.0 s (final dwell) after the first" "$((t2 - t1))" 2000
  # The daemon stamps last_switch right after the set-default that completes a
  # switch; the next switch must be ≥ COOLDOWN after that stamp.
  sd1=""
  while read -r ts cmd _; do
    [ "$cmd" = "set-default" ] && [ "$ts" -gt "$t1" ] && { sd1="$ts"; break; }
  done < "$LEG_DIR/wpctl.log"
  if [ -n "$sd1" ]; then
    assert_ge "settle-cooldown: second switch ≥ COOLDOWN ($COOLDOWN_MS ms) after the first switch completed" "$((t2 - sd1))" "$COOLDOWN_MS"
  else
    bad "settle-cooldown: no set-default after the first switch ($id1 $idx1 at ${t1} ms)"
  fi
fi
assert_eq "settle-cooldown: final profile state is DP-1's" "output:hdmi-stereo-extra1" "$(cat "$LEG_DIR/profile")"
assert_eq "settle-cooldown: default sink re-pointed 3× (startup + both switches)" 3 "$(count ' set-default 97' "$LEG_DIR/wpctl.log")"
leg_failures "$LEG_FAILS"

# ── d. profile already active ────────────────────────────────────────────
# Focus on DP-1 with DP-1's profile already active: re-applying it would tear
# the sink down for nothing — the daemon must keep it (zero set-profile) and
# still point the default sink at it.
LEG_FAILS="$FAIL_CNT"
PROFILE=output:hdmi-stereo-extra1 new_leg profile-already
add_socket niri.good.sock
run_daemon '[]' 0.5
wait_daemon "profile-already"
assert_has "profile-already: kept the already-active profile" "$LEG_DIR/stdout" "[smart-audio] Profile already output:hdmi-stereo-extra1; keeping the sink"
assert_lacks "profile-already: no set-profile call" "$LEG_DIR/wpctl.log" "set-profile"
assert_eq "profile-already: default sink pointed at the kept HDMI sink" 1 "$(count ' set-default 97' "$LEG_DIR/wpctl.log")"
assert_eq "profile-already: profile state untouched" "output:hdmi-stereo-extra1" "$(cat "$LEG_DIR/profile")"
leg_failures "$LEG_FAILS"

echo "smart-audio daemon fixtures: $PASS_CNT passed, $FAIL_CNT failed"
[ "$FAIL_CNT" -eq 0 ]
