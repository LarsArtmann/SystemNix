# Capture-side units of the kdump path: what nixpkgs' boot.crashDump does not
# ship. Moved from platforms/nixos/system/boot.nix on 2026-11-25 so that the
# standalone kdump-capture-path module and its VM test
# (tests/test-kdump-capture-boot.nix) exercise the REAL units.
# The two legs that make the path work live in kdump-capture-path.nix.
{
  config,
  lib,
  pkgs,
  ...
}:
let
  # How long the capture boot may stay up after journald before the deadman
  # reboots it. kdump-save needs well under a second on a healthy root (VM:
  # 0.43 s; freeze #67 on the host: the dump was written 16.6 s into a boot
  # that had first started the fleet), so this is patience for a slow or busy
  # root device, not for the save itself.
  deadmanDelaySeconds = 300;
in
{
  config = lib.mkIf config.boot.crashDump.enable {
    systemd.services = {
      # ── kdump vmcore retention ────────────────────────────────────────
      # vmcores of a 94 GB machine are multi-GB even filtered+compressed;
      # an unbounded /var/crash on the space-tight root fs would trade one
      # emergency for another. Keep the 2 newest dumps, hard-cap total at
      # 20G (oldest deleted first). Timer at boot + weekly - dumps are rare.
      kdump-retention = {
        description = "Bound /var/crash vmcore retention (2 newest, max 20G total)";
        serviceConfig = {
          Type = "oneshot";
        };
        script = ''
          set -euo pipefail
          CRASH_DIR="/var/crash"
          [ -d "$CRASH_DIR" ] || exit 0

          list_entries() {
            # kdump default layout: timestamp dirs; also tolerate flat vmcore files.
            ${pkgs.findutils}/bin/find "$CRASH_DIR" -mindepth 1 -maxdepth 1 \( -name 'vmcore*' -o -type d \) -printf '%T@ %p\n' | sort -rn
          }

          # Keep the 2 newest entries, delete the rest.
          list_entries | ${pkgs.gawk}/bin/awk 'NR > 2 { $1=""; sub(/^ /, ""); print }' | while read -r old; do
            [ -n "$old" ] && ${pkgs.coreutils}/bin/rm -rf -- "$old" && echo "kdump-retention: removed old dump $old"
          done

          # Deadman censuses are flat files, so neither rule above counts
          # them: keep the 2 newest of those too.
          ${pkgs.findutils}/bin/find "$CRASH_DIR" -mindepth 1 -maxdepth 1 -name 'deadman-*.txt' -printf '%T@ %p\n' | sort -rn | ${pkgs.gawk}/bin/awk 'NR > 2 { $1=""; sub(/^ /, ""); print }' | while read -r old; do
            [ -n "$old" ] && ${pkgs.coreutils}/bin/rm -f -- "$old" && echo "kdump-retention: removed old deadman census $old"
          done

          # Hard cap: while total exceeds 20G, delete the oldest remaining entry.
          while :; do
            total_bytes=$(${pkgs.coreutils}/bin/du -sb "$CRASH_DIR" 2>/dev/null | ${pkgs.gawk}/bin/awk '{print $1}')
            [ "''${total_bytes:-0}" -lt 21474836480 ] && break
            oldest=$(list_entries | tail -1 | ${pkgs.gawk}/bin/awk '{ $1=""; sub(/^ /, ""); print }') || true || true
            [ -z "$oldest" ] && break
            ${pkgs.coreutils}/bin/rm -rf -- "$oldest"
            echo "kdump-retention: 20G cap exceeded - removed $oldest"
          done
        '';
      };

      # ── kdump capture-side: write the evidence nixpkgs never writes ────
      # nixpkgs' boot.crashDump ONLY loads the panic kernel (postBootCommands
      # kexec -p) and boots the capture kernel into rescue (cmdline "… 1
      # boot.shell_on_fail") - it ships NO service that reads /proc/vmcore,
      # which is why /var/crash has never existed here despite crashDump
      # since 2026-08-22. This unit runs ONLY in the kexec-ed capture boot
      # (ConditionPathExists=/proc/vmcore - that file exists exclusively in a
      # crash-kexec boot; conditioned no-op otherwise).
      #
      # It runs right after the root is remounted read-write and BEFORE
      # local-fs.target, not from rescue.target (2026-12-02, freeze #68). The
      # capture boot is a boot of the BOOTING generation against the CURRENT
      # disks, so its mount chain can fail on state that changed since the
      # boot: that day three Required automounts met paths home-manager had
      # turned into symlinks, local-fs.target failed, emergency mode isolated
      # everything, rescue.target was never reached, this unit never ran and
      # the box sat until the owner pressed the power button. PID1 keeps
      # petting the hardware watchdog from an emergency shell, so the 90 s WDT
      # never fires there. DefaultDependencies=no and IgnoreOnIsolate=yes
      # keep this unit alive through such an isolation. It saves the
      # seconds-cheap evidence and reboots - a full 124 GiB vmcore copy is
      # deliberately NOT attempted - which also ends the capture boot before
      # basic.target, so the fleet no longer starts there.
      # kdump-retention above bounds what lands here.
      kdump-save = {
        description = "Save vmcore-dmesg evidence after crash-kexec boot";
        wantedBy = [ "local-fs.target" ];
        after = [
          "systemd-remount-fs.service"
          "systemd-journald.service"
          # The capture boot must archive /sys/fs/pstore itself. On the host
          # and under OVMF the records do not survive the reset that follows
          # (VM run 13, 2026-12-03: the next boot found the store empty), and
          # without this ordering systemd-pstore raced the save: whichever
          # finished first decided where the records went, or whether they
          # were lost.
          "systemd-pstore.service"
        ];
        wants = [ "systemd-pstore.service" ];
        before = [ "local-fs.target" ];
        unitConfig = {
          ConditionPathExists = "/proc/vmcore";
          DefaultDependencies = false;
          IgnoreOnIsolate = true;
        };
        serviceConfig = {
          Type = "oneshot";
        };
        script = ''
          set -euo pipefail
          ${pkgs.coreutils}/bin/mkdir -p /var/crash
          dest="/var/crash/$(${pkgs.coreutils}/bin/date +%Y%m%d-%H%M%S)"
          ${pkgs.coreutils}/bin/mkdir "$dest"
          if ${pkgs.kexec-tools}/bin/vmcore-dmesg /proc/vmcore > "$dest/vmcore-dmesg.txt"; then
            echo "kdump-save: wrote $dest/vmcore-dmesg.txt"
          else
            echo "kdump-save: vmcore-dmesg FAILED (rc=$?) - check pstore as fallback" >&2
          fi
          ${pkgs.util-linux}/bin/dmesg > "$dest/capture-boot-dmesg.txt" || true
          # Headroom evidence: proves (or refutes) that the capture boot
          # fits the crashkernel reservation (reservedMemory).
          ${pkgs.coreutils}/bin/cp /proc/meminfo "$dest/capture-boot-meminfo.txt" || true
          ${pkgs.coreutils}/bin/cat /proc/uptime > "$dest/capture-boot-uptime.txt" || true
          # The capture boot's own journal. This boot ends with reboot -f
          # before /var/log/journal is mounted, so without this copy its story
          # (which mount failed, what emergency mode isolated) is lost. Read
          # from inside the boot that writes it, the journal can lag its own
          # writers (journald writes a message only when its loop gets to
          # it), so the copy is taken behind --sync, which journald runs at
          # its lowest event priority, after everything queued earlier.
          # Without that barrier the copy came back EMPTY twice (VM runs 20
          # and 21, 2026-12-03, the line removed by mistake).
          # Every call is bounded: a stuck journald must not hold the capture
          # boot, and a partial copy still beats none.
          ${pkgs.coreutils}/bin/timeout 20 ${pkgs.systemd}/bin/journalctl --sync || true
          for attempt in 1 2 3 4 5 6; do
            ${pkgs.coreutils}/bin/timeout 30 ${pkgs.systemd}/bin/journalctl -b --no-pager > "$dest/capture-boot-journal.txt" || true
            [ -s "$dest/capture-boot-journal.txt" ] && break
            ${pkgs.coreutils}/bin/sleep 1
          done
          echo "kdump-save: capture boot journal copied, $(wc -l < "$dest/capture-boot-journal.txt") lines after $attempt attempt(s)"
          # The pstore archive belongs to the dump: one directory holds every
          # record of the cut. systemd-pstore (ordered before this unit)
          # moves the records there in the capture boot, because they do not
          # survive the reset that follows on the host (VM run 13). The first
          # open of the just-created directory failed with ENOENT in two runs
          # while stat saw it, and the same call succeeded two seconds later
          # (VM runs 20-21): bounded retries, then.
          copied=0
          for attempt in 1 2 3 4 5 6; do
            if ${pkgs.coreutils}/bin/cp -a /var/lib/systemd/pstore "$dest/pstore"; then
              copied=1
              break
            fi
            ${pkgs.coreutils}/bin/rm -rf -- "$dest/pstore"
            ${pkgs.coreutils}/bin/sleep 1
          done
          if [ "$copied" = 1 ]; then
            echo "kdump-save: copied the pstore archive into $dest/pstore ($attempt attempt(s))"
          else
            echo "kdump-save: pstore archive copy FAILED after $attempt attempts" >&2
            ${pkgs.coreutils}/bin/ls -laR /var/lib/systemd/pstore 2>&1 | ${pkgs.coreutils}/bin/head -n 20 || true
          fi
          ${pkgs.coreutils}/bin/sync
          ${pkgs.systemd}/bin/reboot -f
        '';
      };

      # ── kdump capture-side deadman ────────────────────────────────────
      # The capture boot must never need the owner. Whatever keeps kdump-save
      # from finishing (a hung root device, a failed remount, an emergency
      # mode), this unit reboots the box KDUMP_DEADMAN_DELAY seconds after
      # journald came up in the capture boot. Nothing else does that job:
      # PID1 pets the hardware watchdog while it waits in a rescue or
      # emergency shell (freeze #68 sat 612 s in emergency mode, 2026-12-02).
      # The census it leaves in /var/crash/deadman-<ts>.txt is written by a
      # background process under a fixed grace, because a write to a hung
      # device cannot be bounded by a timeout: the writer would sit in D
      # state and take the deadman with it. A flat file, never a directory:
      # kdump-retention counts directories as dumps. Everything else in the
      # census IS bounded (systemctl blocks 90 s on an unresponsive PID 1,
      # which is exactly when this unit fires); the budgets sum to 30 s and
      # must stay under the grace below.
      kdump-capture-deadman = {
        description = "Reboot a kdump capture boot that is still up after the deadman delay";
        wantedBy = [ "sysinit.target" ];
        after = [ "systemd-journald.service" ];
        unitConfig = {
          ConditionPathExists = "/proc/vmcore";
          DefaultDependencies = false;
          IgnoreOnIsolate = true;
        };
        serviceConfig = {
          Type = "oneshot";
          TimeoutStartSec = "infinity";
          Environment = [ "KDUMP_DEADMAN_DELAY=${toString deadmanDelaySeconds}" ];
        };
        script = ''
          set -euo pipefail
          delay="''${KDUMP_DEADMAN_DELAY:-${toString deadmanDelaySeconds}}"
          ${pkgs.coreutils}/bin/sleep "$delay"
          stamp=$(${pkgs.coreutils}/bin/date +%Y%m%d-%H%M%S)
          echo "kdump-capture-deadman: the capture boot is still up ''${delay} s after journald, rebooting"
          (
            set +e
            ${pkgs.coreutils}/bin/mkdir -p /var/crash
            {
              echo "kdump-capture-deadman: the kdump capture boot was still up ''${delay} s after journald on $(${pkgs.coreutils}/bin/date -u +%Y-%m-%dT%H:%M:%SZ)"
              echo "--- uptime"
              ${pkgs.coreutils}/bin/cat /proc/uptime
              echo "--- kdump-save.service"
              timeout=${pkgs.coreutils}/bin/timeout
              "$timeout" 5 ${pkgs.systemd}/bin/systemctl show kdump-save.service -p ActiveState -p SubState -p Result -p ExecMainStatus -p ExecMainStartTimestamp -p ExecMainExitTimestamp
              echo "--- failed units"
              "$timeout" 5 ${pkgs.systemd}/bin/systemctl --failed --no-pager --plain
              echo "--- journal of this boot, last 300 lines"
              "$timeout" 5 ${pkgs.systemd}/bin/journalctl --sync || true
              "$timeout" 10 ${pkgs.systemd}/bin/journalctl -b -n 300 --no-pager || true
              echo "--- dmesg, last 40 lines"
              "$timeout" 5 ${pkgs.util-linux}/bin/dmesg | ${pkgs.coreutils}/bin/tail -n 40
            } > "/var/crash/deadman-$stamp.txt" 2>&1
            ${pkgs.coreutils}/bin/sync
          ) &
          ${pkgs.coreutils}/bin/sleep 45
          ${pkgs.systemd}/bin/reboot -f
        '';
      };
    };

    # /var/crash must exist from boot: the kdump-save capture unit mkdir -p's
    # at run time (tmpfiles can silently skip re-running on a plain switch -
    # the 2026-11-04 monitor365 class), but the pre-created dir keeps
    # kdump-retention's `[ -d ] || exit 0` honest and makes the evidence
    # location inspectable before the first panic ever lands a dump.
    systemd.tmpfiles.rules = [
      "d /var/crash 0755 root root -"
    ];

    # kdump vmcore retention - bound /var/crash growth (boot + weekly)
    systemd.timers.kdump-retention = {
      description = "Run kdump vmcore retention cleanup";
      wantedBy = [ "timers.target" ];
      timerConfig = {
        OnBootSec = "10min";
        OnCalendar = "weekly";
        Persistent = true;
      };
    };
  };
}
