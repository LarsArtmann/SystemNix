# Wayland WAIT gate (2026-12-12) — exec wrapper for a graphical user unit
# whose compositor may not be listening yet.
#
# Why it exists: a user unit that starts a Wayland client at
# graphical-session.target, or that systemd restarts after the compositor
# died, can run while no compositor listens. Qt aborts in that window
# (QGuiApplicationPrivate::createPlatformIntegration: "Failed to create
# wl_display (Connection refused)", then a core dump per attempt).
# keepassxc.service hit its start limit that way on 2026-12-11: niri was
# restarted four times between 23:50 and 23:59, every restart of the unit met
# no display, and after the third try the unit stayed dead for the rest of the
# session although the compositor was back at 23:59:03.
#
# Contract:
#   waits until a compositor LISTENS on a Wayland socket under the runtime
#   directory, exports WAYLAND_DISPLAY for the client, execs the command;
#   exit 1 after --max-wait-sec (the unit's Restart= then tries again, and no
#   client was started on the way); exit 64 = usage error.
#
# How "listens" is read: `ss -xlH` names the listening unix sockets only, so a
# socket file left behind by a killed compositor does not count, and neither
# does a socket outside the runtime directory. WAYLAND_DISPLAY from the
# environment wins when it names a listening socket; a stale value falls back
# to the lowest-numbered listening wayland-N socket, because a compositor
# restart does not re-import the variable at once.
#
# The wait runs in the unit's main process, so systemd sees the unit as
# running while it waits: no restart counter, no start-limit consumption.
#
# Fixture flag --socket-dir exists for the selftest. systemd is a runtime
# input only because the selftest needs a listening socket.
{
  writeShellApplication,
  coreutils,
  gawk,
  iproute2,
  systemd,
}:
writeShellApplication {
  name = "wayland-wait-gate";
  runtimeInputs = [
    coreutils
    gawk
    iproute2
    systemd
  ];
  text = ''
    set -uo pipefail

    MAX_WAIT_SEC="60"
    POLL_SEC="2"
    SOCKET_DIR=""
    SELFTEST=0

    usage() {
      echo "usage: wayland-wait-gate [--max-wait-sec N] [--poll-sec N] [--socket-dir DIR] <command> [args...]" >&2
      echo "       wayland-wait-gate selftest" >&2
      echo "  waits until a compositor listens on a Wayland socket in the runtime directory," >&2
      echo "  exports WAYLAND_DISPLAY, then execs the command. Exits 1 when nothing listened" >&2
      echo "  within --max-wait-sec, so the unit's Restart= tries again." >&2
      exit 64
    }

    while [ "$#" -gt 0 ]; do
      case "$1" in
        --max-wait-sec)
          [ "$#" -ge 2 ] || usage
          MAX_WAIT_SEC=$2
          shift 2
          ;;
        --poll-sec)
          [ "$#" -ge 2 ] || usage
          POLL_SEC=$2
          shift 2
          ;;
        --socket-dir)
          [ "$#" -ge 2 ] || usage
          SOCKET_DIR=$2
          shift 2
          ;;
        --)
          shift
          break
          ;;
        selftest)
          SELFTEST=1
          shift
          ;;
        -*)
          usage
          ;;
        *)
          break
          ;;
      esac
    done
    [ "$SELFTEST" = "1" ] || [ "$#" -gt 0 ] || usage

    socket_dir() {
      if [ -n "$SOCKET_DIR" ]; then
        printf '%s\n' "$SOCKET_DIR"
      else
        printf '%s\n' "''${XDG_RUNTIME_DIR:-/run/user/$(id -u)}"
      fi
    }

    # Prints the display to use when a compositor listens, nothing otherwise.
    find_display() {
      local dir listing
      dir=$(socket_dir)
      listing=$(ss -xlH 2>/dev/null) || return 1
      printf '%s\n' "$listing" | awk -v dir="$dir" -v pref="''${WAYLAND_DISPLAY:-}" '
        $1 == "u_str" && $2 == "LISTEN" && $5 ~ ("^" dir "/wayland-[0-9]+$") {
          name = substr($5, length(dir) + 2)
          if ($5 == dir "/" pref) {
            pref_hit = name
          } else if (best == "" || substr(name, 9) + 0 < substr(best, 9) + 0) {
            best = name
          }
        }
        END {
          pick = (pref_hit != "") ? pref_hit : best
          if (pick != "") {
            print pick
          }
        }'
    }

    wait_loop() {
      local start elapsed display
      start=$(date +%s)
      while :; do
        display=$(find_display || true)
        if [ -n "$display" ]; then
          WAYLAND_DISPLAY=$display
          export WAYLAND_DISPLAY
          echo "wayland-wait-gate: compositor listening on $display after $(( $(date +%s) - start ))s; starting ''${1##*/}" >&2
          exec "$@"
        fi
        elapsed=$(( $(date +%s) - start ))
        if [ "$elapsed" -ge "$MAX_WAIT_SEC" ]; then
          echo "wayland-wait-gate: no compositor listens on $(socket_dir)/wayland-N after ''${elapsed}s; exiting 1 so the unit's Restart= tries again" >&2
          return 1
        fi
        sleep "$POLL_SEC"
      done
    }

    if [ "$SELFTEST" = "1" ]; then
      PASS=0
      EXPECT=10
      ok() {
        PASS=$((PASS + 1))
      }
      fail() {
        echo "FAIL: $1" >&2
        exit 1
      }
      FIX=$(mktemp -d)
      trap 'for pid in "''${LISTENERS[@]}"; do kill "$pid" 2>/dev/null || true; done; rm -rf "$FIX"' EXIT
      mkdir -p "$FIX/rt/sub" "$FIX/other"
      PROBE_OUT="$FIX/probe.out"
      export PROBE_OUT
      GATE_ERR="$FIX/gate.err"
      LISTENERS=()
      GATE_ENV=(-u WAYLAND_DISPLAY)

      # The probe records what the command was given: display, argument
      # count, arguments. It runs under this shell's bash: the build sandbox
      # has no /usr/bin/env.
      {
        echo "#!$BASH"
        cat <<'PROBE'
    printf '%s|%s|%s|%s\n' "''${WAYLAND_DISPLAY:-unset}" "$#" "''${1:-}" "''${2:-}" > "$PROBE_OUT"
    exit "''${PROBE_EXIT:-0}"
    PROBE
      } >"$FIX/probe"
      chmod +x "$FIX/probe"

      is_listening() {
        ss -xlH | awk -v p="$1" '$1 == "u_str" && $5 == p { found = 1 } END { exit !found }'
      }

      wait_listening() {
        for _ in 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15; do
          if is_listening "$1"; then
            return 0
          fi
          sleep 0.2
        done
        return 1
      }

      wait_silent() {
        for _ in 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15; do
          if ! is_listening "$1"; then
            return 0
          fi
          sleep 0.2
        done
        return 1
      }

      listen() {
        # A stand-in compositor: a process that listens on the given socket.
        systemd-socket-activate --listen="$1" sleep 60 >/dev/null 2>&1 &
        LISTENERS+=("$!")
        wait_listening "$1" || fail "fixture: systemd-socket-activate did not listen on $1"
      }

      stop_listeners() {
        local pid
        for pid in "''${LISTENERS[@]}"; do
          kill "$pid" 2>/dev/null || true
        done
        LISTENERS=()
      }

      stale_socket() {
        # Leaves a socket file nobody listens on: what a killed compositor
        # leaves behind.
        local pid
        systemd-socket-activate --listen="$1" sleep 60 >/dev/null 2>&1 &
        pid=$!
        wait_listening "$1" || fail "fixture: no listener on $1"
        kill "$pid" 2>/dev/null || true
        wait_silent "$1" || fail "fixture: the listener on $1 survived its kill"
        [ -S "$1" ] || fail "fixture: $1 is not a socket file after the kill"
      }

      # The gate execs its command, so every scenario runs it as a child
      # process, under GATE_ENV.
      gate() {
        env "''${GATE_ENV[@]}" "$0" "$@"
      }

      # $1 label, rest: gate arguments. The command must never run: the probe
      # would exit 99.
      must_time_out() {
        local label rc
        label=$1
        shift
        rc=0
        PROBE_EXIT=99 gate "$@" "$FIX/probe" >"$GATE_ERR" 2>&1 || rc=$?
        if [ "$rc" -eq 1 ] && grep -qF "no compositor listens" "$GATE_ERR"; then
          ok
        else
          fail "$label: expected exit 1 and the timeout line, got rc=$rc: $(cat "$GATE_ERR")"
        fi
      }

      # $1 label, $2 expected display, rest: gate arguments. The probe must
      # see the display and its two arguments unchanged.
      must_start() {
        local label expected rc got
        label=$1
        expected=$2
        shift 2
        rc=0
        got=""
        rm -f "$PROBE_OUT"
        PROBE_EXIT=0 gate "$@" "$FIX/probe" "arg two" "MyAllKey's.kdbx" >"$GATE_ERR" 2>&1 || rc=$?
        if [ "$rc" -ne 0 ]; then
          fail "$label: the gate must hand over to the command, got rc=$rc: $(cat "$GATE_ERR")"
        fi
        got=$(cat "$PROBE_OUT" 2>/dev/null)
        if [ "$got" != "$expected|2|arg two|MyAllKey's.kdbx" ]; then
          fail "$label: the command saw '$got', expected '$expected|2|arg two|MyAllKey's.kdbx'"
        fi
        if ! grep -qF "compositor listening on $expected" "$GATE_ERR"; then
          fail "$label: start verdict line missing: $(cat "$GATE_ERR")"
        fi
        ok
      }

      # 1: nothing listens, so the gate gives up after its budget and the
      # command never runs
      must_time_out "selftest 1 (nothing listens)" --max-wait-sec 1 --poll-sec 1 --socket-dir "$FIX/rt"

      # 2: a listening socket starts the command with WAYLAND_DISPLAY and its
      # arguments intact
      listen "$FIX/rt/wayland-9"
      GATE_ENV=(-u WAYLAND_DISPLAY)
      must_start "selftest 2 (listening socket, no WAYLAND_DISPLAY)" wayland-9 --socket-dir "$FIX/rt"

      # 3: WAYLAND_DISPLAY names a listening socket
      listen "$FIX/rt/wayland-7"
      GATE_ENV=("WAYLAND_DISPLAY=wayland-7")
      must_start "selftest 3 (WAYLAND_DISPLAY names a listening socket)" wayland-7 --socket-dir "$FIX/rt"

      # 4: WAYLAND_DISPLAY names a stale socket: the gate falls back to the
      # lowest-numbered listening one
      stale_socket "$FIX/rt/wayland-5"
      GATE_ENV=("WAYLAND_DISPLAY=wayland-5")
      must_start "selftest 4 (stale WAYLAND_DISPLAY falls back to a listening socket)" wayland-7 --socket-dir "$FIX/rt"

      # 5: a stale WAYLAND_DISPLAY and nothing listening: still a timeout
      stop_listeners
      GATE_ENV=("WAYLAND_DISPLAY=wayland-5")
      must_time_out "selftest 5 (stale WAYLAND_DISPLAY, nothing listening)" --max-wait-sec 1 --poll-sec 1 --socket-dir "$FIX/rt"

      # 6: the compositor comes up after the wait began
      ( sleep 2; exec systemd-socket-activate --listen="$FIX/rt/wayland-4" sleep 60 ) >/dev/null 2>&1 &
      LATE=$!
      GATE_ENV=(-u WAYLAND_DISPLAY)
      must_start "selftest 6 (compositor up after the wait began)" wayland-4 --max-wait-sec 15 --poll-sec 1 --socket-dir "$FIX/rt"
      kill "$LATE" 2>/dev/null || true
      wait_silent "$FIX/rt/wayland-4" || true

      # 7: a zero budget still starts when a compositor listens
      listen "$FIX/rt/wayland-9"
      must_start "selftest 7 (zero budget admits a listening compositor)" wayland-9 --max-wait-sec 0 --socket-dir "$FIX/rt"
      stop_listeners

      # 8: sockets outside the runtime directory do not count
      listen "$FIX/rt/sub/wayland-3"
      listen "$FIX/other/wayland-4"
      GATE_ENV=(-u WAYLAND_DISPLAY)
      must_time_out "selftest 8 (sockets outside the runtime directory)" --max-wait-sec 1 --poll-sec 1 --socket-dir "$FIX/rt"
      stop_listeners

      # 9: no command is a usage error
      rc=0
      gate --socket-dir "$FIX/rt" >/dev/null 2>&1 || rc=$?
      if [ "$rc" -eq 64 ]; then
        ok
      else
        fail "selftest 9 (no command must exit 64, got $rc)"
      fi

      # 10: the command's exit status is the gate's (exec, not a wrapper)
      listen "$FIX/rt/wayland-9"
      GATE_ENV=(-u WAYLAND_DISPLAY)
      rc=0
      PROBE_EXIT=3 gate --socket-dir "$FIX/rt" "$FIX/probe" x y >"$GATE_ERR" 2>&1 || rc=$?
      if [ "$rc" -eq 3 ]; then
        ok
      else
        fail "selftest 10 (the command's exit status must be the gate's, got $rc)"
      fi
      stop_listeners

      if [ "$PASS" -ne "$EXPECT" ]; then
        fail "selftest count drift: $PASS PASS vs $EXPECT expected"
      fi
      echo "wayland-wait-gate selftest: $PASS/$EXPECT scenarios passed"
      exit 0
    fi

    wait_loop "$@"
  '';
}
