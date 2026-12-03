#!/usr/bin/env bash
# test-crash-triage.sh — fixture selftest for crash-triage.sh (stability
# plan M10/F39).  Drives the script through a STUB journalctl (the
# usb-flap pattern) with a canned 5-boot world encoding the 2026-10-28
# night PLUS the freeze-#68 shape (2026-12-02): a clean boot, a
# watchdog-killed boot WITH evidence, a watchdog-killed boot WITHOUT
# evidence (must page), the kdump CAPTURE boot that followed the
# evidence-carrying crash (elfcorehdr= on its own kernel command line,
# EMERGENCY MODE, kdump-save never wrote), and the newest boot.  Asserts:
# end classification (incl. [capture-boot]), full-count censuses (the F35
# anti-truncation rule), reset-reason attribution to the NEXT boot,
# discriminator branch proposals, un-evidenced-boot flag, the dump=
# census over CRASH_DIR (saved / deadman / emergency / no-capture-boot),
# the kdump= +2 fallback, vacuum clock.
set -euo pipefail

here=$(cd "$(dirname "$0")" && pwd)
script="$here/crash-triage.sh"
scratch=$(mktemp -d)
trap 'rm -rf "$scratch"' EXIT

fail() {
  echo "test-crash-triage: FAIL: $*" >&2
  exit 1
}

# --- Stub journalctl ------------------------------------------------------
mkdir -p "$scratch/bin" "$scratch/docs/status/tasks"
# Shebang resolved at runtime (usb-flap pattern): /usr/bin/env does not
# exist inside the Nix sandbox, so a hardcoded env shebang makes the stub
# unexecutable in the flake check while it works live.
bash_abs="$(command -v bash)"
{
  printf '#!%s\n' "$bash_abs"
  cat <<'STUB'
# Canned world (oldest -> newest):
#  bootC (3 days ago):   clean shutdown, no trips
#  bootB (Oct 26-27):    452 throttles + 40 trips, NO shutdown ceremony,
#                        reset reason reported by bootA's kernel log
#  bootA (Oct 27-28):    30 trips + 8 throttles, watchdog-killed, HAS
#                        evidence file; its death was kexec'd into the
#                        capture boot that follows it
#  bootD (Oct 28):       the kdump CAPTURE boot: elfcorehdr= on its own
#                        kernel command line, EMERGENCY MODE, kdump-save
#                        never wrote (the freeze-#68 shape); persists no
#                        pstore import, so bootA's kdump= verdict comes
#                        from the boot AFTER the capture boot (+2)
#  boot0 (now):          the running boot
case "$*" in
  *SYSLOG_IDENTIFIER=systemd-pstore*)
    # EFI-pstore records archived by each boot (the dump of the PREVIOUS
    # boot's death), as JSON like journalctl -o json prints it: the record
    # text in FILE, header line first. The archive under /var/lib is not
    # readable here, so the journal copy is what the decoder sees.
    case "$*" in
      *"-b dddddddddddddddddddddddddddddddd"*)
        # the capture boot persisted no pstore import: the +2 fallback
        # must ask the boot AFTER it (the 2026-12-02 reboot -f shape).
        ;;
      *"-b 00000000000000000000000000000000"*)
        # boot0 archived the CAPTURE kernel's OOM panic of bootA's death
        # (the 2026-11-25 shape) - read as bootA's +2 answer.  The main
        # shape is swapped in for the +2 leg.
        [ "${STUB_PSTORE_FAIL:-}" = boot0 ] && exit 1
        if [ "${STUB_BOOT0_RECORDS:-}" = main ]; then
          echo '{"__REALTIME_TIMESTAMP":"1795490002000000","MESSAGE":"File dmesg-efi_pstore-179549000001001 moved to /var/lib/systemd/pstore/179549000001/dmesg-efi_pstore-179549000001.txt.","FILE":"Panic#1 Part1\n[ 86412.441000] watchdog: BUG: soft lockup - CPU#12 stuck for 23s!\n[ 86412.550000] Kernel panic - not syncing: soft lockup - CPU 12 stuck for 23s!\n"}'
        else
          echo '{"__REALTIME_TIMESTAMP":"1795500002000000","MESSAGE":"File dmesg-efi_pstore-179550000001001 moved to /var/lib/systemd/pstore/179550000001/dmesg-efi_pstore-179550000001.txt.","FILE":"Panic#1 Part1\nLinux version 7.3.0 (capture)\n[    0.045123] Memory: 131118 pages RAM\n[   11.918840] Kernel panic - not syncing: System is deadlocked on memory\n[   11.918900] CPU: 3 PID: 1 Comm: systemd Not tainted 7.3.0\n"}'
        fi
        ;;
      *"-b aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"*)
        [ "${STUB_BOOT_A_RECORDS:-}" = none ] && exit 0
        # bootA archived bootB's death: the MAIN kernel's log (long uptime).
        echo '{"__REALTIME_TIMESTAMP":"1795490002000000","MESSAGE":"File dmesg-efi_pstore-179549000001001 moved to /var/lib/systemd/pstore/179549000001/dmesg-efi_pstore-179549000001.txt.","FILE":"Panic#1 Part1\n[ 86412.441000] watchdog: BUG: soft lockup - CPU#12 stuck for 23s!\n[ 86412.550000] Kernel panic - not syncing: soft lockup - CPU 12 stuck for 23s!\n"}'
        ;;
      *) ;;  # this boot archived no dump
    esac
    ;;
  *--list-boots*)
    cat <<'EOF'
 -4 33333333333333333333333333333333 Tue 2026-10-25 10:00:00 CEST Tue 2026-10-26 09:00:00 CET
 -3 bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb Mon 2026-10-26 22:55:34 CET Tue 2026-10-27 10:03:11 CET
 -2 aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa Tue 2026-10-27 10:04:43 CET Wed 2026-10-28 00:40:38 CET
 -1 dddddddddddddddddddddddddddddddd Wed 2026-10-28 00:40:39 CET Wed 2026-10-28 00:42:48 CET
  0 00000000000000000000000000000000 Wed 2026-10-28 00:42:49 CET Wed 2026-10-28 00:42:50 CET
EOF
    ;;
  *"-b dddddddddddddddddddddddddddddddd"*)
    # the capture boot: elfcorehdr= on its OWN kernel command line (this
    # line is what capture-boot detection keys on), the watchdog reset
    # reason of the crashed bootA, and an emergency mode without a
    # kdump-save write.
    echo 'Command line: elfcorehdr=0x2e0ee000 init=/nix/store/init irqpoll maxcpus=1 reset_devices 1 boot.shell_on_fail'
    echo 'kernel: x86/amd: Previous system reset reason [0x02000800]: hardware watchdog timer expired'
    echo 'systemd[1]: Reached target Emergency Mode.'
    ;;
  *"-b 00000000000000000000000000000000"*|*-b\ 0*)
    # newest boot: the running system (no reset-reason line of its own)
    echo 'systemd: Started Whatever.'
    ;;
  *"-b aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"*)
    echo 'memory-emergency-guard-check: MEMORY EMERGENCY action taken: sockets + sacrifice units stopped (trip #4490, zone 6)'
    # ioPause-era trips (both shapes) — the 2026-10-31 metric fix must
    # count them alongside the socket-stop lines above.
    echo 'memory-emergency-guard-check: MEMORY EMERGENCY IO-PAUSE (trip #4491, zone 6): SIGSTOPped 2 headless driver process group(s)'
    echo 'memory-emergency-guard-check: MEMORY EMERGENCY IO-PAUSE (trip #4492, zone 6): NO eligible headless tree matched the attribution'
    # Observe-only memory trips (2026-11-26: a box with no socket and no
    # sacrifice unit), three of them. 'action taken: sockets' missed every
    # one of them.
    echo 'memory-emergency-guard-check: MEMORY EMERGENCY action taken: I/O churn units only (no socket or sacrifice unit is configured: observe-only mode) (trip #4493, zone 1)'
    echo 'memory-emergency-guard-check: MEMORY EMERGENCY action taken: I/O churn units only (no socket or sacrifice unit is configured: observe-only mode) (trip #4494, zone 2)'
    echo 'memory-emergency-guard-check: MEMORY EMERGENCY action taken: I/O churn units only (no socket or sacrifice unit is configured: observe-only mode) (trip #4495, zone 3)'
    # NOT trips: the mover line and the cooldown heartbeat.
    echo 'memory-emergency-guard-check: MEMORY EMERGENCY IO-TOP (trip #4495, zone 3, 3s sample): system.slice @38MB/s [slice]'
    echo 'memory-emergency-guard-check: MEMORY EMERGENCY still active (I/O PSI some avg60=65.85% sustained) but action cooldown active (30s < 150s, 120s remaining; last trip zone=6) — persistent pressure, NOT a new action'
    # Guided-mode episodes (3) beside the 8 deep-cap applications below.
    for i in $(seq 3); do echo 'thermal-pstate-guard-check: THERMAL THROTTLE ENTER: amd_pstate -> guided after 5x hot ticks:Tctl=97.0'; done
    echo 'thermal-pstate-guard-check: thermal-pstate-guard: DEEP THROTTLE ENTER: guided'  # 8x
    echo 'thermal-pstate-guard-check: thermal-pstate-guard: DEEP THROTTLE ENTER: guided'
    echo 'thermal-pstate-guard-check: thermal-pstate-guard: DEEP THROTTLE ENTER: guided'
    echo 'thermal-pstate-guard-check: thermal-pstate-guard: DEEP THROTTLE ENTER: guided'
    echo 'thermal-pstate-guard-check: thermal-pstate-guard: DEEP THROTTLE ENTER: guided'
    echo 'thermal-pstate-guard-check: thermal-pstate-guard: DEEP THROTTLE ENTER: guided'
    echo 'thermal-pstate-guard-check: thermal-pstate-guard: DEEP THROTTLE ENTER: guided'
    echo 'thermal-pstate-guard-check: thermal-pstate-guard: DEEP THROTTLE ENTER: guided'
    # 24 more trip lines
    for i in $(seq 24); do echo 'memory-emergency-guard-check: MEMORY EMERGENCY action taken: sockets + sacrifice units stopped (trip #45, zone 6)'; done
    echo 'nsfw-server: readyz 200 OK'   # mid-line end, no ceremony
    echo 'systemd[1896]: Reached target Shutdown'  # USER-manager line — must NOT count as ceremony (the live trap)
    ;;
  *"-b bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb"*)
    for i in $(seq 34); do echo 'memory-emergency-guard-check: MEMORY EMERGENCY action taken: sockets + sacrifice units stopped (trip #44, zone 6)'; done
    # ioPause-era no-match trips (pre-fix the metric read 34; real 40).
    for i in $(seq 6); do echo 'memory-emergency-guard-check: MEMORY EMERGENCY IO-PAUSE (trip #440, zone 6): NO eligible headless tree matched the attribution'; done
    for i in $(seq 452); do echo 'thermal-pstate-guard-check: thermal-pstate-guard: DEEP THROTTLE ENTER: guided'; done
    for i in $(seq 15); do echo 'thermal-pstate-guard-check: THERMAL THROTTLE ENTER: amd_pstate -> guided after 5x hot ticks:Tctl=97.0'; done
    echo 'kernel: something invoked oom-killer'
    # S-0025 legs: hung tasks (2), btrfs warnings (1), kernel thermal (1).
    echo 'kernel: INFO: task kworker/u386:12 blocked for more than 122 seconds.'
    echo 'kernel: INFO: task btrfs-transacti blocked for more than 122 seconds.'
    echo 'kernel: BTRFS warning (device nvme0n1p3): csum failed root'
    echo 'kernel: thermal thermal_zone9: critical temperature reached (105 C), shutting down'
    # Kill-pass memcg gap fixture (Oct-28 class): one attested victim
    # (task_memcg line + matching kill) and one gap victim (kill line
    # only) -> oom-memcg-attested=1/2.
    echo 'kernel: oom-kill:constraint=CONSTRAINT_NONE,global_oom,task_memcg=/user.slice/user-1000.slice/session-74.scope,task=chromium,pid=3392891,uid=1000'
    echo 'kernel: Out of memory: Killed process 3392891 (chromium) UID:1000'
    echo 'kernel: Out of memory: Killed process 3595707 (chrome-headless) UID:1000'
    ;;
  *"-b 33333333333333333333333333333333"*)
    echo 'systemd[1]: Reached target Shutdown'
    ;;
  *--disk-usage*)
    echo 'Archived and active journals take up 7.9G on disk.'
    ;;
  *)
    echo "stub: unmatched args: $*" >&2; exit 1 ;;
esac
STUB
} >"$scratch/bin/journalctl"
chmod +x "$scratch/bin/journalctl"

# Evidence file ONLY for boot "aaaaaaaa" (short id 8 chars).
touch "$scratch/docs/status/tasks/2026-10-27_23-57_boot-aaaaaaaa-evidence-pull.md"

# Empty crash dir: the dump= census must answer from the FIXTURE world
# only, never from whatever the host /var/crash happens to hold.
mkdir -p "$scratch/crash-empty"
# The pstore archive census must answer from a fixture root, never from
# whatever the host /var/lib/systemd-pstore happens to hold.
mkdir -p "$scratch/pstore-empty"
export PSTORE_ARCHIVE_ROOT="$scratch/pstore-empty"

out=$(PATH="$scratch/bin:$PATH" JOURNALCTL="$scratch/bin/journalctl" DOCS_ROOT="$scratch" CRASH_DIR="$scratch/crash-empty" bash "$script" --boots 4)

# 1. bootB (-3): abrupt, un-evidenced, NO capture boot followed (bootA is
#    a normal boot) — must flag + propose branch C (40 trips = 34 socket +
#    6 IO-PAUSE + 452 throttles) and carry dump=-(no-capture-boot).
#    S-0025 fields: hung=2 btrfs_warn=1 kthermal=1.
printf '%s\n' "$out" | rg -q 'bbbbbbbb.*ABRUPT.*trips=40 throttle_ENTER=452 throttle_episodes=15 oom=.*oom-memcg-attested=1/2 hung_task=2 btrfs_warn=1 kthermal=1' || fail "bootB census line wrong:\n$out"
printf '%s\n' "$out" | rg -q 'bbbbbbbb.*dump=-\(no-capture-boot\)' || fail "bootB (next boot no kexec) must print dump=-(no-capture-boot):\n$out"

# 2. bootA (-2): abrupt, HAS evidence, watchdog reason read from the
#    CAPTURE boot that followed it.  trips = 25 socket-stop + 2 IO-PAUSE
#    (the 2026-10-31 both-eras fix) + 3 observe-only memory trips (the
#    2026-11-26 fix); the IO-TOP line and the cooldown heartbeat are not
#    trips.  Empty CRASH_DIR + emergency-mode capture journal: the
#    freeze-#68 shape answers dump=no-dump(emergency).
printf '%s\n' "$out" | rg -q 'aaaaaaaa.*ABRUPT.*trips=30 throttle_ENTER=8 throttle_episodes=3 ' || fail "bootA census line wrong:\n$out"
printf '%s\n' "$out" | rg -q 'aaaaaaaa.*dump=no-dump\(emergency\)' || fail "bootA must answer dump=no-dump(emergency) on an empty crash dir:\n$out"

# 2b. Control for the trip pattern: the pattern this test replaced counts
#     27 on the same bootA fixture (it cannot see the observe-only lines).
old_trips=$(PATH="$scratch/bin:$PATH" rg -c 'action taken: sockets|IO-PAUSE \(trip' < <(PATH="$scratch/bin:$PATH" bash -c 'journalctl -b aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa --no-pager'))
[ "$old_trips" = 27 ] || fail "control: the replaced trip pattern should count 27 on bootA, got $old_trips"
new_trips=$(PATH="$scratch/bin:$PATH" rg -c 'action taken: |IO-PAUSE \(trip' < <(PATH="$scratch/bin:$PATH" bash -c 'journalctl -b aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa --no-pager'))
[ "$new_trips" = 30 ] || fail "the trip pattern of the script must count 30 on bootA, got $new_trips"
printf '%s\n' "$out" | rg -q 'reset-reason\(in this boot, for previous\).*watchdog timer expired' || fail "reset reason line missing"
printf '%s\n' "$out" | rg 'aaaaaaaa' -A 3 | rg -q 'boot-aaaaaaaa-evidence-pull' || fail "bootA evidence not linked"

# 2c. bootD (-1): the kdump CAPTURE boot (elfcorehdr= on its own kernel
#     command line) — its own end-kind, never a second crash, never paged.
seg=$(printf '%s\n' "$out" | rg 'dddddddd' -A 2)
echo "$seg" | rg -q '\[capture-boot\]' || fail "bootD must be printed [capture-boot]:\n$seg"
echo "$seg" | rg -q 'kdump=-\(capture-boot\)' || fail "bootD must print kdump=-(capture-boot):\n$seg"
echo "$seg" | rg -q 'UNEVIDENCED CRASHED BOOT' && fail "bootD must NEVER be flagged UNEVIDENCED:\n$seg"
echo "$seg" | rg -q 'discriminator proposal' && fail "bootD must get no discriminator proposal:\n$seg"
echo "$seg" | sed -n 1p | rg -q ' dump=' && fail "bootD must carry no dump= field:\n$seg"
printf '%s\n' "$out" | rg -q 'dddddddd\(' && fail "bootD paged in the verdict block"

# 3. bootC (-4; excluded from --boots 4).
printf '%s\n' "$out" | rg -q '33333333' && fail "bootC should be outside --boots 4 window"

# 4. bootB un-evidenced flag (two-step form of the check above).
seg=$(printf '%s\n' "$out" | rg 'bbbbbbbb' -A 3)
echo "$seg" | rg -q 'UNEVIDENCED CRASHED BOOT' || fail "bootB un-evidenced flag missing:\n$seg"
echo "$seg" | rg -q 'C combined' || fail "bootB branch proposal not C:\n$seg"

# 4b. kdump verdict per boot (2026-11-26 + 2026-12-02): whose log the dump
#     of a boot's death is, read from the NEXT boot; a zero-record CAPTURE
#     boot answer is retried against the boot AFTER it and marked +2.  The
#     capture boot persisted nothing, so bootA's verdict (the capture
#     kernel OOM-panicked on the inherited watermark) comes from boot0.
printf '%s\n' "$out" | rg -q '00000000.*kdump=pending\(running\)' || fail "running boot kdump verdict wrong:\n$out"
printf '%s\n' "$out" | rg -q 'aaaaaaaa.*kdump=capture-kernel-OOM\+2' || fail "bootA kdump verdict must be capture-kernel-OOM+2 (from the boot after the capture boot):\n$out"
printf '%s\n' "$out" | rg -q 'bbbbbbbb.*kdump=main-kernel-panic-captured' || fail "bootB kdump verdict must be main-kernel-panic-captured:\n$out"

# 4c. dump=saved: a dump directory whose vmcore-dmesg.txt is non-empty and
#     whose stamp falls INSIDE the capture boot's window answers saved(),
#     with the panic and blocked-task lines quoted from the file.
mkdir -p "$scratch/crash-saved/20261028-004100"
cat >"$scratch/crash-saved/20261028-004100/vmcore-dmesg.txt" <<'VMCORE'
<6>[    0.000000] Linux version 7.3.0 (main kernel)
<4>[ 12345.678901] INFO: task kworker/u386:12 blocked for more than 122 seconds.
<0>[ 12345.679000] Kernel panic - not syncing: hung_task: blocked tasks
VMCORE
out_saved=$(PATH="$scratch/bin:$PATH" JOURNALCTL="$scratch/bin/journalctl" DOCS_ROOT="$scratch" CRASH_DIR="$scratch/crash-saved" bash "$script" --boots 4)
printf '%s\n' "$out_saved" | rg -q 'aaaaaaaa.*dump=saved\(20261028-004100\)' || fail "bootA must report the saved dump in the capture window:\n$out_saved"
printf '%s\n' "$out_saved" | rg -q 'dump panic: .*Kernel panic - not syncing: hung_task: blocked tasks' || fail "dump panic line missing:\n$out_saved"
printf '%s\n' "$out_saved" | rg -q 'dump blocked-task: .*blocked for more than 122 seconds' || fail "dump blocked-task line missing:\n$out_saved"

# 4d. A dump OUTSIDE the capture window is history from an older crash:
#     it must not read as saved, so the emergency shape still answers.
mkdir -p "$scratch/crash-late/20261028-004500"
printf '<0>[ 1.0] Kernel panic - not syncing: outside the window\n' >"$scratch/crash-late/20261028-004500/vmcore-dmesg.txt"
out_late=$(PATH="$scratch/bin:$PATH" JOURNALCTL="$scratch/bin/journalctl" DOCS_ROOT="$scratch" CRASH_DIR="$scratch/crash-late" bash "$script" --boots 4)
printf '%s\n' "$out_late" | rg -q 'aaaaaaaa.*dump=no-dump\(emergency\)' || fail "an out-of-window dump must not read as saved:\n$out_late"
printf '%s\n' "$out_late" | rg -q 'dump=saved' && fail "out-of-window dump leaked into the dump= field"

# 4e. A deadman note inside the window beats the emergency shape.
mkdir -p "$scratch/crash-deadman"
printf 'capture boot could not save the dump\n' >"$scratch/crash-deadman/deadman-20261028-004100.txt"
out_dead=$(PATH="$scratch/bin:$PATH" JOURNALCTL="$scratch/bin/journalctl" DOCS_ROOT="$scratch" CRASH_DIR="$scratch/crash-deadman" bash "$script" --boots 4)
printf '%s\n' "$out_dead" | rg -q 'aaaaaaaa.*dump=no-dump\(deadman\)' || fail "bootA must report the deadman note:\n$out_dead"

# 4f. +2 answer with MAIN-kernel records: when the capture boot persisted
#     nothing and the boot AFTER it archived the main kernel's panic,
#     the verdict says main-kernel-panic-captured+2.
out_main=$(STUB_BOOT0_RECORDS=main PATH="$scratch/bin:$PATH" JOURNALCTL="$scratch/bin/journalctl" DOCS_ROOT="$scratch" CRASH_DIR="$scratch/crash-empty" bash "$script" --boots 4)
printf '%s\n' "$out_main" | rg -q 'aaaaaaaa.*kdump=main-kernel-panic-captured\+2' || fail "main-kernel records behind the capture boot must answer +2:\n$out_main"

# 4g. The journal-less capture boot (the path since 2026-12-03): the
#     capture boot saves and reboots -f before /var/log/journal is mounted,
#     so bootB's next VISIBLE boot is a normal one that archived no pstore
#     record. The dump is matched against bootB's own window
#     [end - 60 s, end + 900 s], and an archive dir named with the crash's
#     epoch turns kdump=none into archived-in-capture-boot.
b_end=$(date -d '2026-10-27 10:03:11' +%s)
mkdir -p "$scratch/crash-nojournal/20261027-100400" "$scratch/pstore-nojournal/$b_end/001"
cp "$scratch/crash-saved/20261028-004100/vmcore-dmesg.txt" "$scratch/crash-nojournal/20261027-100400/vmcore-dmesg.txt"
: >"$scratch/pstore-nojournal/$b_end/001/dmesg-efi_pstore-1"
out_nj=$(STUB_BOOT_A_RECORDS=none PATH="$scratch/bin:$PATH" JOURNALCTL="$scratch/bin/journalctl" DOCS_ROOT="$scratch" CRASH_DIR="$scratch/crash-nojournal" PSTORE_ARCHIVE_ROOT="$scratch/pstore-nojournal" bash "$script" --boots 4)
printf '%s\n' "$out_nj" | rg -q 'bbbbbbbb.*dump=saved\(20261027-100400\)' || fail "a dump in the journal-less capture window must read as saved:\n$out_nj"
printf '%s\n' "$out_nj" | rg -q 'bbbbbbbb.*kdump=archived-in-capture-boot' || fail "an archive dir in the window must answer archived-in-capture-boot:\n$out_nj"
printf '%s\n' "$out_nj" | rg -q 'dump panic: .*hung_task: blocked tasks' || fail "the journal-less dump's panic line missing:\n$out_nj"

# 4h. Same world, empty crash dir and empty archive root: kdump=none stays
#     none (nothing was captured) and dump= says no capture boot is visible.
out_nj0=$(STUB_BOOT_A_RECORDS=none PATH="$scratch/bin:$PATH" JOURNALCTL="$scratch/bin/journalctl" DOCS_ROOT="$scratch" CRASH_DIR="$scratch/crash-empty" PSTORE_ARCHIVE_ROOT="$scratch/pstore-empty" bash "$script" --boots 4)
printf '%s\n' "$out_nj0" | rg -q 'bbbbbbbb.*dump=-\(no-capture-boot\).*kdump=none' || fail "no dump and no archive must keep kdump=none and no-capture-boot:\n$out_nj0"

# 5. Vacuum clock parses 7.9G against the 8G cap.
printf '%s\n' "$out" | rg -q 'headroom: 0.1G' || fail "vacuum clock headroom wrong:\n$(printf '%s\n' "$out" | tail -3)"

# 6. S-0025 verdict block: bootB is NO-EVIDENCE; bootA has a full "B
#    livelock" proposal (30 trips ≥ 5) + evidence so is NOT an open
#    discriminator; bootD (capture) and boot0 (running) NEVER paged.
printf '%s\n' "$out" | rg -q '=== verdict ===' || fail "verdict block missing"
printf '%s\n' "$out" | rg -q 'abrupt=2 clean=0 running=1 capture=1' || fail "verdict counts wrong:\n$(printf '%s\n' "$out" | rg 'abrupt=')"
printf '%s\n' "$out" | rg -q 'OPEN DISCRIMINATORS: bbbbbbbb\(NO-EVIDENCE\)' || fail "bootB not the named open discriminator:\n$(printf '%s\n' "$out" | sed -n '/=== verdict ===/,$p')"
printf '%s\n' "$out" | rg -q '00000000\(' && fail "running boot paged in verdict"
printf '%s\n' "$out" | rg -q 'aaaaaaaa\(' && fail "bootA (branch B + evidence) falsely named open discriminator"

# 7. An unreadable journal is a FAILED read, never "none" (2026-11-26): a
#    failed +2 read surfaces as unknown(journal-unreadable)+2 and the boot
#    is flagged; one failed read must not disturb the other boots.
out_fail=$(STUB_PSTORE_FAIL=boot0 PATH="$scratch/bin:$PATH" JOURNALCTL="$scratch/bin/journalctl" DOCS_ROOT="$scratch" CRASH_DIR="$scratch/crash-empty" bash "$script" --boots 4)
printf '%s\n' "$out_fail" | rg -q 'aaaaaaaa.*kdump=unknown\(journal-unreadable\)\+2' || fail "a failed pstore read must not read as a verdict:\n$out_fail"
printf '%s\n' "$out_fail" | rg -q 'KDUMP VERDICT UNREADABLE' || fail "a failed pstore read must be flagged:\n$out_fail"
printf '%s\n' "$out_fail" | rg -q 'bbbbbbbb.*kdump=main-kernel-panic-captured' || fail "one failed read must not disturb the other boots' verdicts:\n$out_fail"

echo "test-crash-triage: PASS (censuses incl. observe-only trips + control, throttle episodes, capture-boot end-kind, dump= census incl. window + deadman + emergency, kdump verdicts incl. +2 and unreadable, discriminator branches, evidence sweep, vacuum clock, S-0025 legs + verdict)"
