# Post-crash calm gate — WAIT-loop barrier for post-crash resumable readers.
#
# Freeze-6 rule (a), task-queue item "post-crash resumable-reader pause
# automation": after a guard-killed crash, the recovery boot re-arms the
# catch-up fleet (crush-hot-db-migrate, discordsync-db-heal,
# hermes-perms-heal, migrate-rust-cache rsync) minutes after boot while the
# box is still storming — the deterministic amplifier behind freezes #19
# (re-fire 90 s into boot), #20, #22, #25 and #28. Instead of the manual
# SIGSTOP containment used live on 2026-10-06, this gate makes the gated
# units WAIT before their first run of the boot: they cannot start until
# `maintenance-entry-gate` admits (io-PSI some avg10 below the band AND no
# memory-emergency-guard trip within the window). Refusal is free — a
# skipped catch-up run converges later (timer refire, next deploy, next
# boot); a catch-up run inside the storm has killed the box seven times.
#
# The gate does NOT SIGSTOP anything (the freeze-26 ruling: no SIGSTOP of
# live processes outside owner-licensed containment) — it is pure start
# admission: a barrier unit the gated readers are Requires+After-ordered
# behind (see modules/nixos/services/post-crash-calm-gate.nix).
#
# ONLY THE BOOT TRANSACTION WAITS. A switch-to-configuration restarting the
# active targets on a booted host (systemd reports `degraded` / `running` —
# never `starting`), or a manual `systemctl start`, runs ONE probe and
# returns at once: the 60-minute wait here held a deploy's activation open
# for its whole window and cost the generation its boot entry (2026-11-25
# and 2026-12-31, both in a storm whose trip window never cleared). On a
# non-boot refusal the unit exits 0 and the admit stamp is removed, so the
# gated units' ConditionPathExists keeps them down without failing the
# switch's transaction; a boot refusal still exits 1 (loud: failed unit,
# OnFailure). Because the gate is an inactive oneshot between runs, every
# later start of a gated unit re-runs it (Requires=) and gets a fresh probe.
#
# exit 0 = calm, admit (stamp written), OR a non-boot refusal (single probe,
#          stamp removed, distinct log line; the gated fleet stays down);
# exit 1 = boot transaction still storming at the wait cap, refuse
#          (loud: the gated unit fails its start job and alerts via OnFailure);
# exit 64 = usage error.
{
  writeShellApplication,
  coreutils,
  systemdMinimal,
  maintenance-entry-gate,
}:
writeShellApplication {
  name = "post-crash-calm-gate";
  runtimeInputs = [
    coreutils
  ];
  text = ''
        set -uo pipefail

        GATE_NAME="post-crash-calm-gate"
        PSI_MAX="40"
        TRIP_WINDOW_MIN="60"
        POLL_SECS="15"
        MAX_WAIT_MIN="60"
        MAX_WAIT_SECS=""
        ADMIT_STAMP=""
        SYSTEMCTL="${systemdMinimal}/bin/systemctl"
        # Fixture override for the selftest; production uses the packaged gate.
        ENTRY_GATE="''${POST_CRASH_CALM_GATE_ENTRY_GATE:-${maintenance-entry-gate}/bin/maintenance-entry-gate}"

        usage() {
          echo "usage: post-crash-calm-gate [--name LABEL] [--psi-max N] [--trip-window-min N]" >&2
          echo "                            [--poll-secs N] [--max-wait-min N] [--max-wait-secs N]" >&2
          echo "                            [--admit-stamp PATH] [selftest]" >&2
          echo "  exit 0 = calm (admit), or a non-boot refusal (one probe, no wait)" >&2
          echo "  exit 1 = boot transaction still storming at the wait cap (refuse)" >&2
          exit 64
        }

        while [ "$#" -gt 0 ]; do
          case "$1" in
          --name)
            [ "$#" -ge 2 ] || usage
            GATE_NAME=$2
            shift 2
            ;;
          --psi-max)
            [ "$#" -ge 2 ] || usage
            PSI_MAX=$2
            shift 2
            ;;
          --trip-window-min)
            [ "$#" -ge 2 ] || usage
            TRIP_WINDOW_MIN=$2
            shift 2
            ;;
          --poll-secs)
            [ "$#" -ge 2 ] || usage
            POLL_SECS=$2
            shift 2
            ;;
          --max-wait-min)
            [ "$#" -ge 2 ] || usage
            MAX_WAIT_MIN=$2
            shift 2
            ;;
          --max-wait-secs)
            [ "$#" -ge 2 ] || usage
            MAX_WAIT_SECS=$2
            shift 2
            ;;
          --admit-stamp)
            [ "$#" -ge 2 ] || usage
            ADMIT_STAMP=$2
            shift 2
            ;;
          selftest)
            SELFTEST=1
            shift
            ;;
          *)
            usage
            ;;
          esac
        done

        stamp_admit() {
          [ -n "$ADMIT_STAMP" ] || return 0
          mkdir -p "$(dirname "$ADMIT_STAMP")"
          : >"$ADMIT_STAMP"
        }
        stamp_clear() {
          [ -n "$ADMIT_STAMP" ] || return 0
          rm -f "$ADMIT_STAMP"
        }

        if [ "''${SELFTEST:-0}" = "1" ]; then
          PASS=0
          EXPECT=13
          ok() {
            PASS=$((PASS + 1))
          }
          FIX=$(mktemp -d)
          trap 'rm -rf "$FIX"' EXIT

          FAKE="$FIX/fake-entry-gate"
          COUNT_FILE="$FIX/count"
          STAMP="$FIX/stamp"
          : >"$COUNT_FILE"
          # Fake entry gate: exits 1 until the counter file reaches the value in
          # $FAKE_ADMIT_AFTER (always set by the scenarios), then exits 0.
          # Heredoc body MUST sit flush-left (nix strips the common indent, and
          # the fake gate is executed directly, so `#!` must be at column 0);
          # `\$` keeps the counters/expansions for the fake gate's own runtime.
          cat >"$FAKE" <<FAKE_GATE
    #!/bin/sh
    n=\$(cat "$COUNT_FILE" 2>/dev/null || echo 0)
    n=\$((n + 1))
    echo "\$n" >"$COUNT_FILE"
    [ "\$n" -ge "\$FAKE_ADMIT_AFTER" ] && exit 0
    echo "REFUSE: fake — invocation \$n" >&2
    exit 1
    FAKE_GATE
          chmod +x "$FAKE"
          export POST_CRASH_CALM_GATE_ENTRY_GATE="$FAKE"

          must_admit() {
            msg=$1
            shift
            if "$0" "$@" >/dev/null 2>&1; then
              ok
            else
              echo "FAIL: $msg must admit" >&2
              exit 1
            fi
          }
          must_refuse_boot() {
            msg=$1
            shift
            rc=0
            "$0" "$@" >/dev/null 2>&1 || rc=$?
            if [ "$rc" -eq 1 ]; then
              ok
            else
              echo "FAIL: $msg must refuse with exit 1 (got $rc)" >&2
              exit 1
            fi
          }
          must_refuse_nonboot() {
            msg=$1
            shift
            rc=0
            out=$("$0" "$@" 2>&1) || rc=$?
            if [ "$rc" -eq 0 ] && printf '%s' "$out" | grep -q 'non-boot'; then
              ok
            else
              echo "FAIL: $msg must refuse non-boot with exit 0 and a distinct line (rc=$rc)" >&2
              exit 1
            fi
          }
          must_stamp() {
            msg=$1
            if [ -f "$STAMP" ]; then
              ok
            else
              echo "FAIL: $msg must write the admit stamp" >&2
              exit 1
            fi
          }
          must_no_stamp() {
            msg=$1
            if [ ! -e "$STAMP" ]; then
              ok
            else
              echo "FAIL: $msg must clear the admit stamp" >&2
              exit 1
            fi
          }

          # 1: boot transaction, calm on the first probe — admit + stamp.
          echo 0 >"$COUNT_FILE"
          POST_CRASH_CALM_GATE_SYSTEM_STATE=starting FAKE_ADMIT_AFTER=0 must_admit "selftest 1 (boot, calm first probe)" --admit-stamp "$STAMP"
          must_stamp "selftest 1"

          # 2: boot transaction, never calm, zero cap — refuse exit 1, stamp cleared.
          echo 0 >"$COUNT_FILE"
          POST_CRASH_CALM_GATE_SYSTEM_STATE=starting FAKE_ADMIT_AFTER=999999 must_refuse_boot "selftest 2 (boot, refuse at zero cap)" --admit-stamp "$STAMP" --max-wait-secs 0
          must_no_stamp "selftest 2"

          # 3: boot transaction, storming twice then calm — the wait loop polls and admits.
          echo 0 >"$COUNT_FILE"
          POST_CRASH_CALM_GATE_SYSTEM_STATE=starting FAKE_ADMIT_AFTER=3 must_admit "selftest 3 (boot, poll-then-admit)" --poll-secs 1 --max-wait-min 5

          # 4: boot transaction, calm only after the cap — refuse exit 1 at the deadline.
          echo 0 >"$COUNT_FILE"
          POST_CRASH_CALM_GATE_SYSTEM_STATE=starting FAKE_ADMIT_AFTER=999999 must_refuse_boot "selftest 4 (boot, refuse at wait cap)" --poll-secs 1 --max-wait-secs 3

          # 5: non-boot (switch / manual start), storming — ONE probe, exit 0,
          # stamp cleared, no wait despite the default 60-minute window.
          echo 0 >"$COUNT_FILE"
          POST_CRASH_CALM_GATE_SYSTEM_STATE=degraded FAKE_ADMIT_AFTER=999999 must_refuse_nonboot "selftest 5 (non-boot refuse, no wait)" --admit-stamp "$STAMP"
          if [ "$(cat "$COUNT_FILE")" = "1" ]; then
            ok
          else
            echo "FAIL: selftest 5 probed more than once (count $(cat "$COUNT_FILE"))" >&2
            exit 1
          fi
          must_no_stamp "selftest 5"

          # 6: non-boot, calm — single probe admit + stamp written.
          echo 0 >"$COUNT_FILE"
          POST_CRASH_CALM_GATE_SYSTEM_STATE=running FAKE_ADMIT_AFTER=0 must_admit "selftest 6 (non-boot, calm)" --admit-stamp "$STAMP"
          must_stamp "selftest 6"

          # 7: no state override and no reachable systemd (the nix build
          # sandbox) — treated as non-boot: fails safe by never waiting.
          unset POST_CRASH_CALM_GATE_SYSTEM_STATE
          echo 0 >"$COUNT_FILE"
          FAKE_ADMIT_AFTER=999999 must_refuse_nonboot "selftest 7 (unknown state is non-boot)" --admit-stamp "$STAMP"

          # 8: the packaged maintenance-entry-gate is the default entry gate and
          # is executable (wiring proof, not behavior).
          unset POST_CRASH_CALM_GATE_ENTRY_GATE
          if [ -x "''${POST_CRASH_CALM_GATE_ENTRY_GATE:-${maintenance-entry-gate}/bin/maintenance-entry-gate}" ]; then
            ok
          else
            echo "FAIL: selftest 8 (default entry gate missing/exec)" >&2
            exit 1
          fi

          echo "post-crash-calm-gate selftest: $PASS/$EXPECT scenarios passed"
          [ "$PASS" -eq "$EXPECT" ]
          exit $?
        fi

        # Only the initial boot transaction may wait the full window. A
        # switch-to-configuration restarting the active targets on a booted
        # host, or a manual start, answers to systemd as `degraded` (or
        # `running`) — never `starting`. Unknown/unreachable systemd is
        # treated as non-boot (fail safe: never block a switch for an hour).
        STATE="''${POST_CRASH_CALM_GATE_SYSTEM_STATE:-}"
        if [ -z "$STATE" ]; then
          STATE="$("$SYSTEMCTL" is-system-running 2>/dev/null || true)"
        fi
        WAIT_FOR_CALM=0
        case "$STATE" in
        starting | initializing)
          WAIT_FOR_CALM=1
          ;;
        esac

        start=$(date +%s)
        if [ "$WAIT_FOR_CALM" = "0" ]; then
          # Single probe: the first failed probe reaches the refuse branch at once.
          deadline=$start
        elif [ -n "$MAX_WAIT_SECS" ]; then
          # Test/fixture granularity; production waits are minute-scaled.
          deadline=$((start + MAX_WAIT_SECS))
        else
          deadline=$((start + MAX_WAIT_MIN * 60))
        fi
        attempt=0
        while :; do
          attempt=$((attempt + 1))
          if "$ENTRY_GATE" --name "$GATE_NAME" --psi-max "$PSI_MAX" --trip-window-min "$TRIP_WINDOW_MIN"; then
            stamp_admit
            echo "ADMIT: $GATE_NAME calm after $attempt probe(s) ($(( $(date +%s) - start ))s waited) — releasing gated readers."
            exit 0
          fi
          now=$(date +%s)
          if [ "$now" -ge "$deadline" ]; then
            stamp_clear
            if [ "$WAIT_FOR_CALM" = "0" ]; then
              echo "REFUSE (non-boot, exit 0): $GATE_NAME — host state ''${STATE:-unknown} is not the boot transaction; one probe found no calm window, so this start returns without waiting (the gated fleet stays down: admit stamp cleared)." >&2
              echo "  Re-probe later: systemctl start post-crash-calm-gate && systemctl start <gated-unit> (a switch or the next boot re-runs the gate too)." >&2
              exit 0
            fi
            echo "REFUSE: $GATE_NAME still storming after ''${MAX_WAIT_MIN} min / $attempt probe(s) — refusing admission." >&2
            echo "  A skipped post-crash catch-up run is free (timer refire / next deploy / next boot);" >&2
            echo "  a catch-up run inside the storm killed this box 7x (freezes #19/#20/#22/#25/#28)." >&2
            echo "  Re-run later: systemctl start <gated-unit>, or wait for its next trigger." >&2
            exit 1
          fi
          sleep "$POLL_SECS"
        done
  '';
}
