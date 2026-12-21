# VM test for the memory emergency guard.
#
# Regression test for BOTH 2026-08-22 kernel-freeze incidents. Exercises the
# REAL guard script (the deployed ExecStart binary) against REAL systemd with
# dummy fastflowlm units — only the kernel data sources (meminfo, zram mm_stat,
# PSI) are faked via the script's env overrides.
#
# Scenarios:
#   1. Healthy: no trip, no stops, metrics written (incl. the new PSI + socket
#      gauges), socket stays up.
#   2. Zone 1 (MemAvailable 4% < absolute floor): trip — socket AND backend
#      AND template instances stopped (the 05:49 feedback loop fix: a trip
#      must kill the ACTIVATION PATH, not just the backend).
#   3. Zone 2 (MemAvailable 8% + zram 95%): trip.
#   4. Zone 3 (PSI 55% + zram 85%, MemAvailable HEALTHY at 30%): MUST trip —
#      the 05:49 refault-thrash freeze mode the old guard was blind to.
#   4b. Burst resistance (PSI avg10 55% but avg60 12%, zram LOW): must NOT
#      trip — a big nix build's transient avg10 spike is not a freeze.
#   4c. Zone 4 (PSI avg60 55% SUSTAINED, zram ~empty, MemAvailable healthy):
#      MUST trip — slow-burn stall variant (NOTE: SigNoz calibration showed
#      the REAL 16:34 freeze never lifted avg60 above ~4%).
#   6b. Zone 5 (episodic avg10 ≥40%, avg60 LOW): 7 episode runs → no trip,
#      8th → trip — the leaky bucket calibrated against the real incident.
#   6c. Episode decay: 4 episodes + clean runs → bucket drains, no trip.
#   8. Zone 6 (io PSI some avg60 >= 40% + DISK BUSY corroborated via the
#      io_ticks delta): MUST trip — the crash #3 class — AND stop the churn
#      sources (btrfs balance dummy stopped; the guard never restarts them,
#      their timers resume).
#   8b. Phantom io PSI (avg60 90%) with IDLE disks (io_ticks delta 0):
#      MUST NOT trip — the 2026-08-24 ln phantom class (D-state on dead
#      automounts saturates io PSI with zero real disk activity).
#   9.  Backup starvation + bounded catch-up slot (2026-09-26..28 class): a
#      Zone-6 trip stops the backup unit and starts the starvation clock;
#      with the clock >6h old and io PSI avg60=45 (still tripping, above the
#      full re-arm bar, below the catch-up resume bar of 50) the guard must
#      GRANT a slot: start the backup unit, protect it, prune it from the
#      churn window, export the gauges.
#   9b. Slot protection: a trip action INSIDE the slot skips the backup unit
#      in the churn stop; the cooldown steady-state line dedups.
#   9c. Trip-line offender attribution: top per-cgroup io.stat delta vs the
#      previous action's snapshot (CGROUP_IO_SRC fixture).
#   9d. Zone-6 IO-PAUSE selection (2026-10-31; rewritten 2026-11-26): the
#      two-sample driver selection over MOVING fixture cgroups: pause of a
#      headless pattern driver, hard-cap resume, never-PTY skip, idle
#      heavyweight, bystander, process-scan-unavailable, walk-unavailable,
#      a login-session scope bystander that is not I/O-stalled (never
#      paused: live 2026-11-26 the guard froze sshd-session monitors), the
#      same scope with an I/O-stalled member (paused), a service cgroup
#      with a bystander and a stalled group (only the stalled one is
#      paused: the nix-daemon shape), the pause cap counting groups, and
#      the pause leg runs under process churn (the readers must not
#      truncate).
#   5. Cooldown: repeat trip within 600 s → service stop skipped (counter
#      unchanged) but the socket stays enforced down.
#   6. Restore: healthy margins + last trip 700 s ago → socket restarted,
#      reset-failed issued.
#   6-io. Restore blocked by a lingering io storm (io avg60 30%: below the
#      Zone-6 trip bar, above the restore bar) with healthy memory — must
#      NOT restore, must NOT burn budget; io drains → restore fires (the
#      2026-10-25 budget-burn class: the gate was memory-blind).
#   6a-lb. Per-boot load-bearing escalation (2026-10-25 task queue §f.10):
#      two real trips since a re-snapshotted boot baseline flip
#      memory_emergency_guard_load_bearing 1; a changed boot epoch resets
#      trips_this_boot without touching the lifetime counter (the freeze-#7
#      432-trips/boot structural-defect alarm).
#   6a. Restore with zram STILL ≥92% (53% avail, 0.26% PSI): MUST restore —
#      the 2026-09-02 lockout regression: stopping the sacrifice cannot
#      drain zram (its pages belong to other processes), so a zram-gated
#      restore kept the socket down for hours on a healthy machine.
#   7. Restore blocked by residual PSI (10% ≥ 5% threshold): socket stays down.
{ pkgs }:
let
  # zram disksize: 30 GiB in bytes; orig_data_size scaled per scenario.
  disksize = "32212254720";
  zramOrig = pct: toString (builtins.floor (32212254720 * pct));

  # Single 5-line kernel-file blob: meminfo (2) + mm_stat (1) + psi (2).
  # Built as ONE line with literal \n escapes so the Nix interpolation into
  # the Python testScript stays a valid single-line string literal.
  sourcesBlob =
    {
      availPct,
      zramPct,
      psiAvg10,
      psiAvg60 ? "4.00",
    }:
    "MemTotal:       10000000 kB\\nMemAvailable:    "
    + (toString (builtins.floor (10000000 * availPct)))
    + " kB\\n"
    + (zramOrig zramPct)
    + " 1000000000 1000000000 0 0 0 0 0\\nsome avg10="
    + psiAvg10
    + " avg60="
    + psiAvg60
    + " avg300=5.00 total=1000000\\nfull avg10=0.00 avg60=0.00 avg300=0.00 total=100000";

  # Writes /tmp/gt/<name>-meminfo, -mmstat, -psi, -iopsi, -diskstats from
  # the blob (line 3 is mm_stat, line 4 the memory PSI "some" line, line 5
  # the io PSI "some" line the guard's awk reads).
  writeFakes =
    name: attrs:
    let
      diskTicks = attrs.diskTicks or 1000;
      ioPsiAvg60 = attrs.ioPsiAvg60 or "0.00";
    in
    "mkdir -p /tmp/gt && "
    + "printf '"
    + (sourcesBlob (
      builtins.removeAttrs attrs [
        "diskTicks"
        "ioPsiAvg60"
      ]
    ))
    + "\\nsome avg10=0.00 avg60="
    + ioPsiAvg60
    + " avg300=0.00 total=0\\nfull avg10=0.00 avg60=0.00 avg300=0.00 total=0"
    + "\\n8 0 nvme0n1 1 2 3 4 5 6 7 8 9 "
    + (toString diskTicks)
    + " 11 12"
    + "\\n' > /tmp/gt/"
    + name
    + "-all && "
    + "sed -n '1,2p' /tmp/gt/"
    + name
    + "-all > /tmp/gt/"
    + name
    + "-meminfo && "
    + "sed -n '3p' /tmp/gt/"
    + name
    + "-all > /tmp/gt/"
    + name
    + "-mmstat && "
    + "sed -n '4p' /tmp/gt/"
    + name
    + "-all > /tmp/gt/"
    + name
    + "-psi && "
    + "sed -n '6p' /tmp/gt/"
    + name
    + "-all > /tmp/gt/"
    + name
    + "-iopsi && "
    + "sed -n '8p' /tmp/gt/"
    + name
    + "-all > /tmp/gt/"
    + name
    + "-diskstats";
in
{
  name = "memory-emergency-guard";

  nodes.machine =
    { lib, ... }:
    {
      imports = [
        # The module file is a flake-parts wrapper (top-level lambda
        # `_:`) — apply it, then pull the NixOS module out of the
        # flake.nixosModules option it declares.
        ((import ../modules/nixos/services/memory-emergency-guard.nix) { })
        .flake.nixosModules.memory-emergency-guard
      ];

      services.memory-emergency-guard.enable = true;

      # Small restore budget so the anti-churn cap scenario can exhaust it
      # within the test run (production default is 3).
      services.memory-emergency-guard.maxRestoresPerDay = 2;

      # Small per-boot threshold so the load-bearing scenario can cross it
      # with two real trips (production default is 10).
      services.memory-emergency-guard.loadBearingTripsPerBoot = 2;

      # 1 s trip-sample window instead of the 3 s production default: every
      # trip action in this suite sleeps for it, ~20 times per run.
      services.memory-emergency-guard.ioPause.sampleSeconds = 1;

      # 2026-12-20 incident legs: memory-zone trips SIGKILL the largest leaf
      # unit cgroup (selected from a fixture cgroup tree, really killing the
      # dummy unit below) and escalate to a forced reboot after 2 s of a
      # below-floor + swap-exhausted fixture (the dry-run seam records the
      # reboot instead of rebooting this VM). minTargetGiB=1 so the 13 GiB
      # fixture hog is eligible; minIntervalSeconds=0 keeps the fixture runs
      # independent of each other.
      services.memory-emergency-guard.memoryKill.enable = true;
      services.memory-emergency-guard.memoryKill.minTargetGiB = 1;
      services.memory-emergency-guard.memoryKill.minIntervalSeconds = 0;
      services.memory-emergency-guard.memoryKill.reboot.enable = true;
      services.memory-emergency-guard.memoryKill.reboot.afterSeconds = 2;

      # Dummy stand-ins with the real unit names: backend, per-connection
      # template, and the activation socket. sleep(1) processes so systemctl
      # stop is observable.
      systemd.services.fastflowlm = {
        description = "dummy flm backend";
        serviceConfig.ExecStart = "${pkgs.coreutils}/bin/sleep infinity";
        wantedBy = [ "multi-user.target" ];
      };
      systemd.services."fastflowlm@" = {
        description = "dummy flm per-connection instance";
        serviceConfig.ExecStart = "${pkgs.coreutils}/bin/sleep infinity";
      };
      # Zone 6's churn-stop target (one of the guard's ioChurnUnits).
      systemd.services.btrfs-balance-data = {
        description = "dummy btrfs balance churn unit";
        serviceConfig.ExecStart = "${pkgs.coreutils}/bin/sleep infinity";
        wantedBy = [ "multi-user.target" ];
        # reset_state restarts it many times within the test window.
        startLimitBurst = lib.mkForce 100;
      };
      # Largest-cgroup memory-kill target (2026-12-20 incident leg): the
      # guard selects it from the fixture cgroup tree and really SIGKILLs it.
      systemd.services.memory-hog-fixture = {
        description = "dummy memory hog for the memoryKill scenario";
        serviceConfig.ExecStart = "${pkgs.coreutils}/bin/sleep infinity";
        wantedBy = [ "multi-user.target" ];
        startLimitBurst = lib.mkForce 100;
      };
      # Backup-class churn unit (one of the guard's backupUnits): scenario 9
      # proves the starved-backup catch-up slot — stopped like any churn unit
      # on a Zone-6 trip, then started + PROTECTED through trip actions once
      # the starvation budget (backupStarvationSeconds, default 6h, satisfied
      # via a backdated epoch) expires under io PSI below the resume bar.
      systemd.services.btrbk-root = {
        description = "dummy btrbk backup unit";
        # REAL btrbk units are Type=oneshot: while ExecStart runs, systemd
        # reports state "activating" and `systemctl is-active --quiet` exits
        # non-zero for it. The fixture must reproduce that shape — the
        # simple-type version let the recording path silently miss mid-send
        # kills (2026-10-11 trip #2663: forgejo seed killed mid-receive,
        # recorded NOTHING, re-arm/starvation/catch-up counters stuck at 0).
        serviceConfig = {
          Type = "oneshot";
          ExecStart = "${pkgs.coreutils}/bin/sleep 300";
        };
        startLimitBurst = lib.mkForce 100;
      };
      # Dummy btrfs-scrub TEMPLATE mirroring the nixpkgs shape that matters
      # for the 2026-09-29 scrub-stop phantom: Type=simple + an ExecStop
      # (stand-in for btrfs-scrub-maybe-cancel) that stamps a marker file —
      # proving the guard's stop of the correctly-named INSTANCE
      # (btrfs-scrub@-) reaches the kernel-cancel path, and that the re-arm
      # does NOT restart the no-resume scrub (freeze-#7).
      systemd.services."btrfs-scrub@" = {
        description = "dummy btrfs scrub template (%i = escaped mountpoint)";
        serviceConfig = {
          Type = "simple";
          ExecStart = "${pkgs.coreutils}/bin/sleep infinity";
          ExecStop = "${pkgs.coreutils}/bin/touch /tmp/scrub-cancel-ran";
        };
        startLimitBurst = lib.mkForce 100;
      };
      systemd.sockets.fastflowlm = {
        description = "dummy flm activation socket";
        socketConfig.ListenStream = "/run/flm-test.sock";
        wantedBy = [ "sockets.target" ];
      };

      # The guard's trip path STOPS these units and reset_state() restarts
      # them — 9 socket starts across the scenarios, several within one
      # 10 s window when adjacent scenarios run back-to-back. systemd's
      # default StartLimitBurst=5/10s then rate-limits the restart as
      # start-limit-hit (the flake that blocked every pre-commit
      # `nix flake check`). The rate limiter is not under test here —
      # the guard's own burst settings live on the GUARD unit.
      systemd.sockets.fastflowlm.startLimitBurst = lib.mkForce 100;
      systemd.services.fastflowlm.startLimitBurst = lib.mkForce 100;
      systemd.services."fastflowlm@".startLimitBurst = lib.mkForce 100;

      system.stateVersion = "25.11";
    };

  testScript =
    let
      healthy = {
        availPct = 0.30;
        zramPct = 0.20;
        psiAvg10 = "0.10";
      };
      zone1 = {
        availPct = 0.04;
        zramPct = 0.20;
        psiAvg10 = "0.10";
      };
      zone2 = {
        availPct = 0.08;
        zramPct = 0.95;
        psiAvg10 = "0.10";
      };
      # The 05:49 freeze signature: healthy MemAvailable, thrashing PSI,
      # zram mostly full.
      zone3 = {
        availPct = 0.30;
        zramPct = 0.85;
        psiAvg10 = "55.00";
      };
      # Transient burst: avg10 spiking like a big nix build, but the full
      # minute average stays low and zram is uninvolved. Must NOT trip.
      burst = {
        availPct = 0.30;
        zramPct = 0.20;
        psiAvg10 = "55.00";
        psiAvg60 = "12.00";
      };
      # The 2026-08-31 16:34 freeze signature: SUSTAINED stall (avg60 over
      # half the boot), zram ~empty, MemAvailable healthy, no OOM kills.
      zone4 = {
        availPct = 0.30;
        zramPct = 0.05;
        psiAvg10 = "20.00";
        psiAvg60 = "55.00";
      };
      # The 2026-08-31 16:34 REAL signature (SigNoz-calibrated): episodic
      # avg10 spikes (>=40%), avg60 NEVER above ~4%, zram ~empty, avail
      # healthy. Zone 5's leaky bucket accumulates one count per episode
      # run (decay on clean runs) and trips at 8.
      episodic = {
        availPct = 0.30;
        zramPct = 0.05;
        psiAvg10 = "55.00";
        psiAvg60 = "3.00";
      };
      restoreBlockedPsi = {
        availPct = 0.30;
        zramPct = 0.20;
        psiAvg10 = "10.00";
      };
      # The 2026-09-02 LIVE state that exposed the lockout: zram 97% (28 GiB
      # of OTHER processes' swapped pages that the sacrifice cannot drain),
      # but memory fully recovered (53% avail, PSI 0.26). Restore must fire.
      restoreZramFull = {
        availPct = 0.53;
        zramPct = 0.97;
        psiAvg10 = "0.26";
      };
      # The 2026-10-25 budget-burn state: memory FULLY recovered (the same
      # shape as restoreZramFull) while a REAL io storm still runs —
      # ioPsiAvg60=30 sits in the hysteresis band (below the Zone-6 trip
      # bar 40, above the strict restore bar 20) with corroborated disk
      # activity (13000 ticks: busy% high regardless of the sub-second
      # elapsed). The old memory-only gate restored into exactly this
      # state and burned the daily budget on doomed cold loads.
      restoreIoMild = {
        availPct = 0.53;
        zramPct = 0.97;
        psiAvg10 = "0.26";
        ioPsiAvg60 = "30.00";
        diskTicks = 13000;
      };
      # The SAME healthy-memory state with the io axis drained under the
      # restore bar: the restore must now fire (budget permitting).
      restoreIoDrained = {
        availPct = 0.53;
        zramPct = 0.97;
        psiAvg10 = "0.26";
        ioPsiAvg60 = "10.00";
      };
      # The 2026-08-24 crash #3 signature: SUSTAINED io PSI with healthy
      # memory — and REAL disk activity behind it (io_ticks delta 12000 ms
      # over a seeded 30 s interval = 40% busy, above the 20% corroboration
      # floor).
      zone6real = {
        availPct = 0.30;
        zramPct = 0.20;
        psiAvg10 = "0.10";
        ioPsiAvg60 = "55.00";
        diskTicks = 13000;
      };
      # The 2026-08-24 ln phantom: io PSI saturated by D-state tasks on a
      # dead automount while the DISKS ARE IDLE (io_ticks delta 0 over the
      # same seeded interval). Must NOT trip.
      zone6phantom = {
        availPct = 0.30;
        zramPct = 0.20;
        psiAvg10 = "0.10";
        ioPsiAvg60 = "90.00";
        diskTicks = 1000;
      };
      # Scenario 9: io avg60=45 — ABOVE the Zone-6 trip threshold (40: still
      # tripping, and above the full re-arm bar so the re-arm path stays out)
      # but BELOW the backup catch-up resume bar (50): the 2026-09-26..28
      # starvation band where a starved btrbk may resume while the storm
      # persists.
      zone6mid = {
        availPct = 0.30;
        zramPct = 0.20;
        psiAvg10 = "0.10";
        ioPsiAvg60 = "45.00";
        # 26000 (vs zone6real's 13000): a +13000 ms tick delta over the
        # sub-second gap between consecutive guard runs = corroborated disk
        # activity (>>20% busy). SAME ticks would make the corroboration a
        # coin flip on elapsed being 0 (corroborated, fail-safe) vs >=1 s
        # (0% busy, NO trip) — 2026-10-01: exactly this flaked 9b on one
        # build and passed on the next. Later scenario-9 runs bump ticks
        # again for the same reason (zone6mida/b/c below).
        diskTicks = 26000;
      };
    in
    ''
      machine.start()
      machine.wait_for_unit("multi-user.target")
      machine.wait_for_unit("fastflowlm.service")
      machine.wait_for_unit("fastflowlm.socket")
      # Stop the timer so background runs cannot race the assertions.
      machine.succeed("systemctl stop memory-emergency-guard.timer")
      # The guard's StateDirectory is created by systemd when the unit first
      # runs; we stopped the timer before its OnBootSec=2min first fire, so
      # create it like the unit contract would.
      machine.succeed("mkdir -p /var/lib/memory-emergency-guard")

      script = machine.succeed(
          "grep -oP '^ExecStart=\\K.*' /etc/systemd/system/memory-emergency-guard.service"
      ).strip()

      def run_guard(case, extra_env="", boot_id=False):
          # boot_id: pin the guard's boot identity to a fixture file so the
          # per-boot baseline stays put across runs; a "reboot" is a new id
          # in that file. The guard keys its baseline on the kernel's boot
          # id (BOOT_ID_SRC, 2026-11-26). The earlier anchor derived a boot
          # epoch from two separate `date` calls; under host load they
          # crossed a second boundary and the baseline re-snapshotted at
          # random (the 6a-lb "two real trips" leg failed 1 of 4 runs).
          pin = "BOOT_ID_SRC=/tmp/gt/bootid " if boot_id else ""
          return machine.succeed(
              pin
              + f"MEMINFO_SRC=/tmp/gt/{case}-meminfo"
              f" ZRAM_MM_STAT_SRC=/tmp/gt/{case}-mmstat"
              f" ZRAM_DISKSIZE_SRC=/tmp/gt/disksize"
              f" PSI_SRC=/tmp/gt/{case}-psi"
              f" IO_PSI_SRC=/tmp/gt/{case}-iopsi"
              f" DISKSTATS_SRC=/tmp/gt/{case}-diskstats"
              f" CGROUP_MEM_SRC=/tmp/gt/{case}-memcg"
              f" MEMORY_REBOOT_DRY_RUN_FILE=/tmp/gt/{case}-reboot.log"
              f" {extra_env} {script} 2>&1"
          )

      def bring_units_up():
          # The UNIT half of reset_state (2026-11-26): restarts every fixture
          # unit WITHOUT touching any guard state file. Order matters: the
          # socket FIRST — systemd refuses a socket whose service is already
          # active ("Socket service ... refusing").
          # A stale /run/flm-test.sock (left when the guard stopped the
          # socket mid-listen) makes ListenStream fail with EADDRINUSE.
          machine.succeed("rm -f /run/flm-test.sock")
          # A still-active backend makes the socket start fail ("Socket
          # service ... already active, refusing") — stop it first.
          machine.succeed("systemctl stop fastflowlm.service"
                          " 'fastflowlm@*.service' || true")
          machine.succeed("systemctl start fastflowlm.socket")
          machine.succeed("systemctl start fastflowlm.service"
                          " 'fastflowlm@1.service'")
          # The Zone 6 churn-stop target: bring it back so later trips can
          # stop it again (the guard only re-arms it on the io-drain path).
          machine.succeed("systemctl start btrfs-balance-data.service")
          machine.succeed("systemctl start memory-hog-fixture.service")
          # The scrub instance the churn list must stop via its ExecStop
          # cancel (2026-09-29 phantom); the marker proves ExecStop ran.
          machine.succeed("rm -f /tmp/scrub-cancel-ran")
          machine.succeed("systemctl start btrfs-scrub@-.service")
          # The backup-class churn unit for the scenario-9 catch-up slot.
          # --no-block (2026-11-26): the fixture is Type=oneshot running
          # `sleep 300`, so a blocking start waited the full five minutes on
          # EVERY reset_state (measured: 2,157 s to reach scenario 6b, seven
          # 300.0 s starts). Queued is enough: the unit is "activating" at once,
          # the state the guard must treat as live.
          machine.succeed("systemctl start --no-block btrbk-root.service")

      def reset_state():
          machine.succeed("rm -f /var/lib/memory-emergency-guard/last-trip"
                          " /var/lib/memory-emergency-guard/tripped.count"
                          " /var/lib/memory-emergency-guard/psi-episodes"
                          " /var/lib/memory-emergency-guard/zone-counts"
                          " /var/lib/memory-emergency-guard/trip-history"
                          " /var/lib/memory-emergency-guard/restored.count"
                          " /var/lib/memory-emergency-guard/io-ticks"
                          " /var/lib/memory-emergency-guard/io-ticks.epoch"
                          " /var/lib/memory-emergency-guard/io-ticks.cur"
                          " /var/lib/memory-emergency-guard/churn-stopped"
                          " /var/lib/memory-emergency-guard/churn-rearm.count"
                          " /var/lib/memory-emergency-guard/backup-stopped.epoch"
                          " /var/lib/memory-emergency-guard/backup-catchup.epoch"
                          " /var/lib/memory-emergency-guard/backup-catchup.count"
                          " /var/lib/memory-emergency-guard/cooldown-log.epoch"
                          " /var/lib/memory-emergency-guard/capped-log.epoch"
                          " /var/lib/memory-emergency-guard/drift-log.epoch"
                          " /var/lib/memory-emergency-guard/cgroup-io.last"
                          " /var/lib/memory-emergency-guard/memory-kills.count"
                          " /var/lib/memory-emergency-guard/last-memory-kill"
                          " /var/lib/memory-emergency-guard/last-memory-kill.tmp"
                          " /var/lib/memory-emergency-guard/last-memory-kill-attempt"
                          " /var/lib/memory-emergency-guard/memory-reboot-since")
          machine.succeed("rm -f /var/lib/memory-emergency-guard/restores-*")
          bring_units_up()

      def assert_all_down():
          machine.fail("systemctl is-active --quiet fastflowlm.socket")
          machine.fail("systemctl is-active --quiet fastflowlm.service")
          machine.fail("systemctl is-active --quiet 'fastflowlm@1.service'")

      # Shared zram disksize file.
      machine.succeed("mkdir -p /tmp/gt && echo '${disksize}' > /tmp/gt/disksize")

      # --- 1. Healthy: no trip ------------------------------------------
      machine.succeed("${writeFakes "healthy" healthy}")
      out = run_guard("healthy")
      assert "MEMORY EMERGENCY" not in out, "healthy input must not trip"
      # Churn-list drift check (2026-10-01): the VM defines stand-ins for
      # only SOME ioChurnUnits (btrbk-root, btrfs-balance-data, the scrub
      # template); the REST of the baked production list does not exist
      # here — the first run ever (fresh drift-log.epoch) must WARN, naming
      # them, WITHOUT the MEMORY EMERGENCY prefix (emergency greps must not
      # match a standing drift warning).
      assert "GUARD CHURN-LIST DRIFT" in out, (
          "missing ioChurnUnits must be reported on the first run"
      )
      assert "btrbk-data.service" in out, "a missing churn unit must be named"
      machine.succeed("systemctl is-active --quiet fastflowlm.socket")
      prom = machine.succeed("cat /var/lib/prometheus-node-exporter/textfile_collectors/memory-emergency-guard.prom")
      assert "memory_emergency_guard_avail_percent 30.0" in prom
      assert "memory_emergency_guard_psi_some_avg10_percent 0.10" in prom
      assert "memory_emergency_guard_sacrifice_socket_active 1" in prom
      assert "memory_emergency_guard_psi_episodes_warn 0" in prom, (
        "the derived warn flag must always be emitted (0 on a healthy run) "
        "— the Gatus PSI-Episodes check line-anchors on it; a missing line "
        "would page"
      )

      # --- 2. Zone 1 (absolute floor) -----------------------------------
      reset_state()
      machine.succeed("${writeFakes "zone1" zone1}")
      out = run_guard("zone1")
      assert "below absolute floor" in out
      assert_all_down()

      # --- 3. Zone 2 (low avail + full zram) ----------------------------
      reset_state()
      machine.succeed("${writeFakes "zone2" zone2}")
      out = run_guard("zone2")
      assert "shmem-unevictable trap" in out
      assert_all_down()

      # --- 4. Zone 3 (PSI thrash, healthy avail) — the 05:49 blind spot --
      reset_state()
      machine.succeed("${writeFakes "zone3" zone3}")
      out = run_guard("zone3")
      assert "refault-thrash freeze mode" in out, (
          "Zone 3 must trip on PSI>=40 + zram>=80 with healthy MemAvailable "
          "(the 05:49 kernel freeze happened exactly here)"
      )
      assert_all_down()
      counter = machine.succeed("cat /var/lib/memory-emergency-guard/tripped.count").strip()
      assert counter == "1"

      # --- 4b. Burst resistance: avg10 spike, avg60 low → no trip --------
      reset_state()
      machine.succeed("${writeFakes "burst" burst}")
      out = run_guard("burst")
      assert "MEMORY EMERGENCY" not in out, (
          "A transient avg10 burst with low avg60 must not trip (big nix "
          "builds spike avg10 legitimately — Zone 4 keys on the SUSTAINED avg60)"
      )
      machine.succeed("systemctl is-active --quiet fastflowlm.socket")

      # --- 4c. Zone 4 (sustained stall, zram empty) — the 16:34 blind spot
      machine.succeed("${writeFakes "zone4" zone4}")
      out = run_guard("zone4")
      assert "sustained stall" in out, (
          "Zone 4 must trip on PSI avg60>=50 ALONE with healthy zram and "
          "MemAvailable (the 2026-08-31 16:34 freeze happened exactly here: "
          "zram-gated zones never fired, box froze with zero OOM kills)"
      )
      assert_all_down()
      counter = machine.succeed("cat /var/lib/memory-emergency-guard/tripped.count").strip()
      assert counter == "1"
      prom = machine.succeed("cat /var/lib/prometheus-node-exporter/textfile_collectors/memory-emergency-guard.prom")
      assert "memory_emergency_guard_psi_some_avg60_percent 55.00" in prom

      # --- 5. Cooldown: repeat trip within 600 s ------------------------
      out = run_guard("zone3")
      assert "cooldown active" in out
      # Cooldown disclosure (2026-10-01): the heartbeat line must attribute
      # the ORIGINAL trip's zone (4c tripped Zone 4) and the remaining
      # cooldown — guard-vs-operator attribution from the journal alone.
      assert "last trip zone=4" in out
      assert "s remaining" in out
      counter = machine.succeed("cat /var/lib/memory-emergency-guard/tripped.count").strip()
      assert counter == "1", "cooldown must not double-count trips"
      # The socket stays enforced down even during cooldown.
      machine.fail("systemctl is-active --quiet fastflowlm.socket")

      # --- 6. Restore after cooldown with healthy margins ---------------
      machine.succeed(
          "echo $(( $(date +%s) - 700 )) > /var/lib/memory-emergency-guard/last-trip"
      )
      out = run_guard("healthy")
      assert "sacrifice sockets restored" in out
      machine.succeed("systemctl is-active --quiet fastflowlm.socket")

      # --- 6-io. Restore gate requires the IO axis to drain too (the
      #      2026-10-25 budget-burn class): the gate was memory-blind —
      #      during a sustained Zone 6 storm the memory margins recover in
      #      minutes, so the socket restored INTO the storm, the 21.6 GB
      #      cold load re-tripped, and the daily budget burned before noon
      #      (live 2026-10-25: capped 3/3 by 12:34Z, every LLM consumer
      #      503 until a manual restart). Same doctrine as the memory
      #      avg60 restore margin: a lingering sustained stall re-trips.
      reset_state()
      machine.succeed("${writeFakes "zone6real" zone6real}")
      out = run_guard("zone6real")
      assert_all_down()
      # The storm "recovers" on the memory axis only: healthy MemAvailable
      # + PSI, zram quiet — but io PSI avg60 stuck at 30% (the hysteresis
      # band: below the trip bar 40, above the restore bar 20).
      machine.succeed(
          "echo $(( $(date +%s) - 700 )) > /var/lib/memory-emergency-guard/last-trip"
      )
      machine.succeed("${writeFakes "restoreIoMild" restoreIoMild}")
      out = run_guard("restoreIoMild")
      assert "sacrifice sockets restored" not in out, (
          "restore must HOLD while io PSI avg60 sits in the hysteresis "
          "band (20-40%): a 21.6 GB cold load here re-trips Zone 6 and "
          "burns the daily restore budget (2026-10-25 live class)"
      )
      machine.fail("systemctl is-active --quiet fastflowlm.socket")
      # Budget intact: reset_state cleared restores-<today> and the held
      # restore must not have re-created it (a doomed-restore burn here is
      # exactly the 2026-10-25 failure).
      machine.fail("cat /var/lib/memory-emergency-guard/restores-*")
      # The io axis drains under the restore bar — memory gauges unchanged:
      machine.succeed("${writeFakes "restoreIoDrained" restoreIoDrained}")
      out = run_guard("restoreIoDrained")
      assert "sacrifice sockets restored" in out, (
          "once io PSI avg60 drains below the restore bar the socket must "
          "self-heal without a human (budget permitting)"
      )
      machine.succeed("systemctl is-active --quiet fastflowlm.socket")

      # --- 6a. Restore with zram STILL nearly full — the 2026-09-02
      #      lockout regression: the sacrifice cannot drain zram, so a
      #      zram-gated restore locked the socket down for hours on a
      #      machine with 53% avail / 0.26% PSI. Pressure margins + the
      #      trip zones (which all COMBINE zram with pressure) are the
      #      real protection, not the restore gate.
      reset_state()
      machine.succeed("${writeFakes "zone2" zone2}")
      out = run_guard("zone2")
      assert_all_down()
      machine.succeed(
          "echo $(( $(date +%s) - 700 )) > /var/lib/memory-emergency-guard/last-trip"
      )
      machine.succeed("${writeFakes "zramfull" restoreZramFull}")
      out = run_guard("zramfull")
      assert "sacrifice sockets restored" in out, (
          "restore must NOT require zram headroom: stopping the sacrifice "
          "cannot drain zram (2026-09-02 live lockout — socket stayed down "
          "for hours at 53% avail / 0.26% PSI / 97% zram)"
      )
      machine.succeed("systemctl is-active --quiet fastflowlm.socket")
      prom = machine.succeed("cat /var/lib/prometheus-node-exporter/textfile_collectors/memory-emergency-guard.prom")
      assert "memory_emergency_guard_restored_total 1" in prom, (
          "restore #1 after the 6a counter reset — the restored counter must track"
      )
      assert "memory_emergency_guard_zone2_trips_total 1" in prom, (
          "6a tripped Zone 2 once since the counter reset — per-zone "
          "counters must attribute trips without journal digging"
      )
      assert "memory_emergency_guard_trips_last_hour " in prom
      assert 'memory_emergency_guard_zone_trips_last_hour{zone="2"} 1' in prom, (
          "6a's Zone-2 trip must attribute per-zone — the 07-19 forensics ask"
      )
      assert 'memory_emergency_guard_zone_trips_last_hour{zone="1"} 0' in prom, (
          "zones with no trips in the window must emit explicit zeros "
          "(fail-closed presence, not absence)"
      )

      # --- 6a-z. Zone attribution details (2026-10-01): history lines carry
      #      the zone as field 2; LEGACY bare-timestamp lines (pre-2026-10-01)
      #      count only in the aggregate, never per-zone. Socket is up after
      #      6a, so this healthy run neither trips nor restores — the 6b
      #      restore-budget expectations below stay untouched.
      machine.succeed(
          "echo $(( $(date +%s) - 60 )) >> /var/lib/memory-emergency-guard/trip-history"
          " ; echo $(( $(date +%s) - 60 )) 6 >> /var/lib/memory-emergency-guard/trip-history"
      )
      out = run_guard("healthy")
      prom = machine.succeed("cat /var/lib/prometheus-node-exporter/textfile_collectors/memory-emergency-guard.prom")
      assert "memory_emergency_guard_trips_last_hour 3" in prom, (
          "aggregate = zone2 + legacy + zone6 lines"
      )
      assert 'memory_emergency_guard_zone_trips_last_hour{zone="2"} 1' in prom
      assert 'memory_emergency_guard_zone_trips_last_hour{zone="6"} 1' in prom, (
          "the seeded zone-6 line must attribute to zone 6"
      )
      assert 'memory_emergency_guard_zone_trips_last_hour{zone="5"} 0' in prom, (
          "the legacy bare-timestamp line must NOT attribute to any zone"
      )
      # churn_mode: 3 trips/hour is under the default escalation threshold
      # (6) — the Discord alert-fatigue gate must read 0 here...
      assert "memory_emergency_guard_churn_mode 0" in prom, (
          "sub-threshold churn must NOT gate the per-trip Gatus check"
      )
      # ...and 7 trips/hour crosses it (the 2026-09-14 Zone 6 storm class:
      # 14 trips paged ~every 10 min — the storm-level escalation alert
      # replaces the per-trip pings from here).
      machine.succeed(
          "for i in 1 2 3 4; do echo $(( $(date +%s) - 60 )) 6 >> /var/lib/memory-emergency-guard/trip-history; done"
      )
      out = run_guard("healthy")
      prom = machine.succeed("cat /var/lib/prometheus-node-exporter/textfile_collectors/memory-emergency-guard.prom")
      assert "memory_emergency_guard_trips_last_hour 7" in prom
      assert "memory_emergency_guard_churn_mode 1" in prom, (
          "7 trips/hour must flip churn_mode 1 — the per-trip Gatus check "
          "conditions require churn_mode 0, this line IS the suppression gate"
      )
      # drain: prune the window back under the threshold — churn_mode 0
      # again (one guard run, no stale emission)
      machine.succeed("truncate -s 0 /var/lib/memory-emergency-guard/trip-history")
      out = run_guard("healthy")
      prom = machine.succeed("cat /var/lib/prometheus-node-exporter/textfile_collectors/memory-emergency-guard.prom")
      assert "memory_emergency_guard_churn_mode 0" in prom, (
          "drained window must release the churn gate (fail-closed emission, never stale)"
      )

      # --- 6a-lb. Per-boot load-bearing escalation (2026-10-25, task queue
      #      §f.10): trips_this_boot = lifetime counter minus a boot baseline
      #      that re-snapshots when the boot epoch (now - uptime) changes;
      #      at loadBearingTripsPerBoot (= 2 in this VM) the guard flips
      #      memory_emergency_guard_load_bearing 1 — the "guard is
      #      load-bearing, root-cause the storm" notify. The freeze-#7 boot
      #      ran 432 trips: nothing else in the metric set answers "how many
      #      times has the guard rescued THIS boot". BOOT_ID_SRC points at
      #      a fixture so the boot change is simulated without a reboot.
      machine.succeed(
          "echo 11111111-1111-4111-8111-111111111111 > /tmp/gt/bootid"
          " ; rm -f /var/lib/memory-emergency-guard/boot-id"
          " /var/lib/memory-emergency-guard/boot-baseline.count"
          " /var/lib/memory-emergency-guard/tripped.count"
          " /var/lib/memory-emergency-guard/last-trip"
      )
      out = run_guard("healthy", boot_id=True)
      prom = machine.succeed("cat /var/lib/prometheus-node-exporter/textfile_collectors/memory-emergency-guard.prom")
      assert "memory_emergency_guard_trips_this_boot 0" in prom, (
          "a fresh boot baseline must zero trips_this_boot regardless of "
          "the lifetime counter"
      )
      assert "memory_emergency_guard_load_bearing 0" in prom, (
          "0 trips this boot must NOT arm the load-bearing notify"
      )
      run_guard("zone1", boot_id=True)
      machine.succeed("rm -f /var/lib/memory-emergency-guard/last-trip")
      run_guard("zone1", boot_id=True)
      # last-trip = now blocks the restore gate on the healthy runs below
      # (700 s freshness bar) — the 6b-cap budget accounting stays at #1.
      machine.succeed(
          "echo $(date +%s) > /var/lib/memory-emergency-guard/last-trip"
      )
      out = run_guard("healthy", boot_id=True)
      prom = machine.succeed("cat /var/lib/prometheus-node-exporter/textfile_collectors/memory-emergency-guard.prom")
      assert "memory_emergency_guard_trips_this_boot 2" in prom, (
          "two real trips since the boot baseline must read 2"
      )
      assert "memory_emergency_guard_load_bearing 1" in prom, (
          "trips_this_boot >= loadBearingTripsPerBoot must flip the "
          "load-bearing gauge — the per-boot structural-defect notify"
      )
      # Fresh boot: a changed boot id re-snapshots the baseline, so the
      # per-boot count resets without touching the lifetime counter — the
      # 432-trips alarm is per-BOOT, never lifetime drift.
      machine.succeed("echo 22222222-2222-4222-8222-222222222222 > /tmp/gt/bootid")
      out = run_guard("healthy", boot_id=True)
      prom = machine.succeed("cat /var/lib/prometheus-node-exporter/textfile_collectors/memory-emergency-guard.prom")
      assert "memory_emergency_guard_trips_this_boot 0" in prom, (
          "a changed boot id must re-snapshot the baseline — the count "
          "resets on reboot without touching the lifetime counter"
      )
      assert "memory_emergency_guard_load_bearing 0" in prom
      # Leave a deterministic slate for 6b-cap: no fixture uptime file, no
      # stale baseline pair (the next run re-snapshots), churn window empty.
      # COUNTERS STAY (2026-11-26): 6b-cap reads the lifetime restore counter
      # (expects 2: 6a's restore + its own), the daily budget (1 spent, so
      # its second restore is capped) and zone2_trips_total (expects 3:
      # 6a's + its two). This block used to end with reset_state(), which
      # wiped all three: the suite has been red at the bare
      # `restored_total 2` assert since 2026-10-26 (commit 2a3932939), on an
      # unmodified tree. Only the units come back up here.
      machine.succeed(
          "rm -f /tmp/gt/bootid"
          " /var/lib/memory-emergency-guard/boot-id"
          " /var/lib/memory-emergency-guard/boot-baseline.count"
          " /var/lib/memory-emergency-guard/last-trip"
          " ; truncate -s 0 /var/lib/memory-emergency-guard/trip-history"
      )
      bring_units_up()
      run_guard("healthy")
      # The real path (no fixture): the guard reads the kernel's boot id and
      # records it on the first run.
      machine.succeed(
          "test -s /var/lib/memory-emergency-guard/boot-id"
          " && test \"$(cat /var/lib/memory-emergency-guard/boot-id)\""
          " = \"$(cat /proc/sys/kernel/random/boot_id)\""
      )
      pre = machine.succeed("cat /var/lib/memory-emergency-guard/restored.count").strip()
      assert pre == "1", (
          f"6b-cap premise: one lifetime restore so far (6a's), got {pre!r}"
      )

      # --- 6b-cap. Daily restore budget exhausted (maxRestoresPerDay = 2 in
      #      this VM): burn the budget with one more trip->restore cycle,
      #      then the NEXT restore is REFUSED — the socket stays down and
      #      restore_capped hands the restart to a human. The 2026-09-02
      #      re-wake loop (trip -> restore -> consumer reconnect -> 21.6 GB
      #      cold load -> re-trip within ~40 min) made unlimited self-healing
      #      an I/O churn engine.
      machine.succeed(
          "echo $(( $(date +%s) - 700 )) > /var/lib/memory-emergency-guard/last-trip"
      )
      out = run_guard("zone2")
      assert_all_down()
      machine.succeed(
          "echo $(( $(date +%s) - 700 )) > /var/lib/memory-emergency-guard/last-trip"
      )
      out = run_guard("zramfull")
      assert "sacrifice sockets restored" in out, "restore #2 of the day must still succeed (budget 2)"
      prom = machine.succeed("cat /var/lib/prometheus-node-exporter/textfile_collectors/memory-emergency-guard.prom")
      assert "memory_emergency_guard_restored_total 2" in prom, (
          "6b-cap restore #2 must read lifetime 2 (6a's + this one): "
          f"prom=\n{prom}"
      )

      machine.succeed(
          "echo $(( $(date +%s) - 700 )) > /var/lib/memory-emergency-guard/last-trip"
      )
      out = run_guard("zone2")
      assert_all_down()
      machine.succeed(
          "echo $(( $(date +%s) - 700 )) > /var/lib/memory-emergency-guard/last-trip"
      )
      out = run_guard("zramfull")
      assert "restore capped" in out, (
          "the third restore of the day must be refused (anti-churn cap) — "
          "socket stays down, restore_capped 1, human restart required"
      )
      machine.fail("systemctl is-active --quiet fastflowlm.socket")
      prom = machine.succeed("cat /var/lib/prometheus-node-exporter/textfile_collectors/memory-emergency-guard.prom")
      assert "memory_emergency_guard_restore_capped 1" in prom, f"prom=\n{prom}"
      assert "memory_emergency_guard_zone2_trips_total 3" in prom, (
          f"6a's zone-2 trip + two here = 3: prom=\n{prom}"
      )

      # --- 6b. Zone 5 (episodic avg10, avg60 LOW) — the CALIBRATED 16:34
      #      signature: the real boot's avg60 peaked at 3.93% (SigNoz); only
      #      the episode PATTERN was the observable pre-freeze signal.
      reset_state()
      machine.succeed("${writeFakes "episodic" episodic}")
      for i in range(1, 8):
          out = run_guard("episodic")
          assert "MEMORY EMERGENCY" not in out, (
              f"episode run {i}/8 must not trip yet (leaky bucket not full)"
          )
          if i == 4:
              # The storm-forming Gatus band: at exactly HALF the trip
              # bucket the derived warn flag flips to 1 (pages BEFORE the
              # trip) while the guard itself stays quiet.
              prom = machine.succeed(
                  "cat /var/lib/prometheus-node-exporter/textfile_collectors/memory-emergency-guard.prom"
              )
              assert "memory_emergency_guard_psi_episodes_warn 1" in prom, (
                  "at 4/8 episodes the warn flag must flip — the Gatus "
                  "storm-forming page fires half a bucket BEFORE the trip"
              )
              assert "memory_emergency_guard_psi_episodes 4" in prom
      out = run_guard("episodic")
      assert "episodic stall" in out, (
          "Zone 5 must trip at the 8th accumulated avg10 episode with avg60 "
          "LOW — the calibrated 2026-08-31 16:34 signature the averages never saw"
      )
      assert_all_down()
      prom = machine.succeed("cat /var/lib/prometheus-node-exporter/textfile_collectors/memory-emergency-guard.prom")
      assert "memory_emergency_guard_psi_episodes 8" in prom
      assert "memory_emergency_guard_psi_episodes_warn 1" in prom

      # --- 6c. Episode decay: bursts then clean runs drain the bucket ------
      reset_state()
      for i in range(4):
          run_guard("episodic")
      run_guard("healthy")
      out = run_guard("healthy")
      assert "MEMORY EMERGENCY" not in out, (
          "4 episodes + clean runs must decay below the trip count — a burst "
          "pattern must not latch the trip"
      )
      prom = machine.succeed("cat /var/lib/prometheus-node-exporter/textfile_collectors/memory-emergency-guard.prom")
      assert "memory_emergency_guard_psi_episodes_warn 0" in prom, (
        "decayed bucket must clear the warn flag — the Gatus check returns "
        "green only on the 0 form"
      )
      machine.succeed("systemctl is-active --quiet fastflowlm.socket")

      # --- 7. Restore blocked by residual PSI ---------------------------
      reset_state()
      machine.succeed("${writeFakes "psiblock" restoreBlockedPsi}")
      out = run_guard("psiblock")  # healthy: no trip, no restore either
      machine.succeed("echo $(( $(date +%s) - 700 )) > /var/lib/memory-emergency-guard/last-trip")
      machine.succeed("systemctl stop fastflowlm.socket")
      out = run_guard("psiblock")
      assert "restored" not in out, "restore must be blocked while PSI is elevated"
      machine.fail("systemctl is-active --quiet fastflowlm.socket")

      # --- 8. Zone 6 (crash #3): sustained io PSI + REAL disk busy -------
      reset_state()
      machine.succeed("${writeFakes "healthy" healthy}")
      # Seed the io_ticks state from a run 30 s ago so the busy% is
      # deterministic: (13000 - 1000) ms / (30 s * 10) = 40% >= 20% floor.
      machine.succeed(
          "MEMINFO_SRC=/tmp/gt/healthy-meminfo ZRAM_MM_STAT_SRC=/tmp/gt/healthy-mmstat"
          " ZRAM_DISKSIZE_SRC=/tmp/gt/disksize PSI_SRC=/tmp/gt/healthy-psi"
          " IO_PSI_SRC=/tmp/gt/healthy-iopsi DISKSTATS_SRC=/tmp/gt/healthy-diskstats"
          f" {script} >/dev/null 2>&1 || true"
      )
      machine.succeed(
          "echo $(( $(date +%s) - 30 )) > /var/lib/memory-emergency-guard/io-ticks.epoch"
      )
      machine.succeed("${writeFakes "zone6real" zone6real}")
      out = run_guard("zone6real")
      assert "I/O PSI some avg60" in out, (
          "Zone 6 must trip on sustained io PSI avg60>=40 when real disk "
          "activity corroborates (crash #3: balance at 0% unalloc froze the "
          "kernel in 2.5 min with healthy memory gauges)"
      )
      assert_all_down()
      machine.fail("systemctl is-active --quiet btrfs-balance-data.service")
      # The scrub INSTANCE (not the stray name the pre-2026-09-29 list
      # carried — that stop was a silent no-op while the 5.9 TB storm scrub
      # ran on): the trip must stop it AND run its ExecStop cancel.
      machine.fail("systemctl is-active --quiet btrfs-scrub@-.service")
      machine.succeed("test -f /tmp/scrub-cancel-ran")
      # The processes are GONE, not just the unit state (2026-11-26, one
      # call per unit): until that change a single not-loaded name in the
      # 13-unit list made the combined `systemctl stop` a no-op here.
      balance_pid = machine.succeed(
          "systemctl show -p MainPID --value btrfs-balance-data.service"
      ).strip()
      assert balance_pid == "0", (
          f"balance dummy process must be dead after the trip, MainPID={balance_pid!r}"
      )
      # The mid-send backup (Type=oneshot, state "activating") is killed by
      # the trip: the 2026-10-11 trip #2663 class (forgejo seed killed
      # mid-receive, recorded NOTHING).
      btrbk_state = machine.succeed(
          "systemctl show -p ActiveState --value btrbk-root.service"
      ).strip()
      assert btrbk_state not in ("activating", "active"), (
          f"the in-flight backup must be stopped by the trip, state={btrbk_state!r}"
      )
      prom = machine.succeed("cat /var/lib/prometheus-node-exporter/textfile_collectors/memory-emergency-guard.prom")
      assert "memory_emergency_guard_io_psi_some_avg60_percent 55.00" in prom, f"prom=\n{prom}"
      assert (
          "memory_emergency_guard_churn_units_stopped{unit=\"btrbk-root.service\"} 1" in prom
      ), f"the in-flight backup must be in the churn forensics: prom=\n{prom}"
      # The busy% value depends on the integer-second elapsed between the
      # seeded epoch and the guard run (12000 ms delta / elapsed), so the
      # exact printed value is timing-flaky (40.0 at elapsed=30, 38.7 at
      # 31). Assert it is KNOWN and the corroboration gate PASSED — the
      # trip itself is only reachable with busy >= 20.
      assert "memory_emergency_guard_io_disk_busy_percent_max " in prom, f"prom=\n{prom}"
      assert "memory_emergency_guard_io_disk_busy_percent_max -1" not in prom, f"prom=\n{prom}"
      assert "memory_emergency_guard_zone6_trips_total 1" in prom, f"prom=\n{prom}"
      # Churn-stop forensics must be a prom read (2026-09-15): the trip
      # stopped the ACTIVE balance unit, so the per-unit metric names it,
      # stamped with the trip epoch; the run-freshness stamp is always
      # present (the guard-death signal system-health derives from).
      assert (
          "memory_emergency_guard_churn_units_stopped{unit=\"btrfs-balance-data.service\"} 1" in prom
      ), "the trip must record WHICH churn units it actually stopped"
      assert (
          "memory_emergency_guard_churn_units_stopped{unit=\"btrfs-scrub@-.service\"} 1" in prom
      ), "the stopped scrub instance must be named in the churn forensics"
      assert "memory_emergency_guard_churn_stopped_timestamp_seconds " in prom
      assert "memory_emergency_guard_last_run_timestamp_seconds " in prom

      # --- 8a. Churn window drains: io PSI back under the threshold ------
      # (healthy fixture: ioPsiAvg60=0.00) RE-ARMS the stopped churn unit
      # (the timers had already fired — without the re-arm the nightly
      # btrbk send would slip a full +24h) and clears the churn-stopped
      # state — the churn metrics VANISH. The cooldown (trip was just
      # written) keeps the sacrifice-restore path out of the way.
      # The stop HOLDS for one IO action cooldown first (2026-11-26): the
      # io PSI value is read before a run's trip action, so a memory trip
      # on a box with calm io used to re-arm the units it had just stopped
      # in the same run, and a PSI hovering at the bar re-armed on the
      # first run under it. churn-stopped was written seconds ago: held.
      out = run_guard("healthy")
      assert "churn units re-armed" not in out, (
          "a fresh churn stop must not be re-armed inside the IO action "
          "cooldown"
      )
      assert "CHURN-REARM HELD" in out, "a held re-arm must say so in the journal"
      machine.fail("systemctl is-active --quiet btrfs-balance-data.service")
      machine.succeed(
          "awk -v e=\"$(( $(date +%s) - 700 ))\" 'NR==1{$0=e}1'"
          " /var/lib/memory-emergency-guard/churn-stopped > /tmp/cs"
          " && mv /tmp/cs /var/lib/memory-emergency-guard/churn-stopped"
      )
      out = run_guard("healthy")
      assert "churn units re-armed" in out, (
          "once io PSI drains under the trip threshold and the stop has "
          "held for one IO action cooldown the guard must re-arm the "
          "stopped churn units (2026-09-16 trip #299 class)"
      )
      # the re-arm must have actually started the stopped churn unit. The
      # guard queues the start (--no-block since 2026-11-26), so poll.
      machine.succeed(
          "for i in $(seq 100); do systemctl is-active --quiet btrfs-balance-data.service"
          " && exit 0; sleep 0.1; done; systemctl status btrfs-balance-data.service; exit 1"
      )
      machine.fail(
          "systemctl is-active --quiet btrfs-scrub@-.service"
      )  # freeze-#7: btrfs scrub has NO resume — a guard-killed scrub stays
      # dead until its own weekly timer window (a re-arm here restarts it
      # from byte 0 and re-creates the 37 h restart-from-zero loop)
      assert "btrfs-scrub left stopped" in out, (
          "the re-arm line must disclose the scrub exclusion"
      )
      prom = machine.succeed("cat /var/lib/prometheus-node-exporter/textfile_collectors/memory-emergency-guard.prom")
      assert "memory_emergency_guard_churn_units_stopped" not in prom, (
          "once io PSI drains under the trip threshold the churn window is "
          "over — the stopped-units metrics must vanish with the state"
      )
      assert "memory_emergency_guard_churn_stopped_timestamp_seconds" not in prom
      assert "memory_emergency_guard_churn_rearms_total 1" in prom, (
          "the drain run must count the re-arm"
      )

      # --- 8b. Phantom io PSI (idle disks) must NOT trip -----------------
      reset_state()
      machine.succeed("${writeFakes "zone6phantom" zone6phantom}")
      # Seed the io_ticks state so the busy% is KNOWN and zero (idle disks):
      # same ticks as the fake diskstats, interval 30 s. Without a known
      # value the guard treats busy as corroborated (fail-safe).
      machine.succeed("echo 'nvme0n1 1000' > /var/lib/memory-emergency-guard/io-ticks")
      machine.succeed(
          "echo $(( $(date +%s) - 30 )) > /var/lib/memory-emergency-guard/io-ticks.epoch"
      )
      out = run_guard("zone6phantom")
      assert "MEMORY EMERGENCY" not in out, (
          "io PSI with ZERO io_ticks delta (D-state tasks parked on a dead "
          "automount — the 2026-08-24 ln phantom) must not sacrifice flm"
      )
      machine.succeed("systemctl is-active --quiet fastflowlm.socket")
      machine.succeed("systemctl is-active --quiet btrfs-balance-data.service")
      prom = machine.succeed("cat /var/lib/prometheus-node-exporter/textfile_collectors/memory-emergency-guard.prom")
      assert "memory_emergency_guard_churn_units_stopped" not in prom, (
          "a phantom (no-trip) run must not report churn stops"
      )
      assert "memory_emergency_guard_last_run_timestamp_seconds " in prom

      poll_backup_activating = (
          "for i in $(seq 50); do"
          " s=$(systemctl show -p ActiveState --value btrbk-root.service);"
          " [ \"$s\" = activating ] && exit 0; sleep 0.1; done;"
          " echo \"btrbk-root state=$s (expected activating)\"; exit 1"
      )

      # --- 9. Backup starvation + bounded catch-up slot (2026-09-26..28) --
      # A Zone-6 trip stops the backup unit like any churn unit and starts
      # the starvation clock. Backdate that clock past the 6h budget, then
      # hold io PSI avg60 at 45% — above the trip threshold (still tripping)
      # and above the full re-arm bar (re-arm path stays out), but below the
      # catch-up resume bar (50): the guard must GRANT a slot — start the
      # backup unit, protect it, prune it from the churn window, and export
      # the starvation/catch-up gauges.
      reset_state()
      machine.succeed("${writeFakes "zone6real" zone6real}")
      out = run_guard("zone6real")
      assert "I/O PSI some avg60" in out, "scenario 9 needs a real Zone-6 trip first"
      machine.fail("systemctl is-active --quiet btrbk-root.service")
      prom = machine.succeed("cat /var/lib/prometheus-node-exporter/textfile_collectors/memory-emergency-guard.prom")
      assert (
          "memory_emergency_guard_churn_units_stopped{unit=\"btrbk-root.service\"} 1" in prom
      ), "the trip must record the backup unit it stopped (the starvation clock source)"
      machine.succeed(
          "echo $(( $(date +%s) - 25200 )) > /var/lib/memory-emergency-guard/backup-stopped.epoch"
      )
      machine.succeed(
          "awk -v e=\"$(( $(date +%s) - 25200 ))\" 'NR==1{$0=e}1'"
          " /var/lib/memory-emergency-guard/churn-stopped > /tmp/cs"
          " && mv /tmp/cs /var/lib/memory-emergency-guard/churn-stopped"
      )
      machine.succeed("${writeFakes "zone6mid" zone6mid}")
      out = run_guard("zone6mid")
      assert "backup catch-up slot granted" in out, (
          "a backup stopped >6h under io PSI avg60 < 50 must be granted a "
          "catch-up slot (2026-09-26..28: three missed pool-receive nights "
          "while the full re-arm bar was unreachable)"
      )
      # the grant (re)started the oneshot mid-run — "running" here means
      # state activating, which is-active --quiet does NOT accept (that is
      # the exact blind spot the 2026-10-11 fixture flip reproduces)
      machine.succeed(poll_backup_activating)
      prom = machine.succeed("cat /var/lib/prometheus-node-exporter/textfile_collectors/memory-emergency-guard.prom")
      assert "memory_emergency_guard_backup_starved 1" in prom, f"prom=\n{prom}"
      assert "memory_emergency_guard_backup_catchup_protected 1" in prom, f"prom=\n{prom}"
      assert "memory_emergency_guard_backup_catchup_slots_total 1" in prom, f"prom=\n{prom}"
      assert (
          "memory_emergency_guard_churn_units_stopped{unit=\"btrbk-root.service\"} 1" not in prom
      ), "the granted backup unit must leave the churn-stopped window (it is running again)"
      assert (
          "memory_emergency_guard_churn_units_stopped{unit=\"btrfs-balance-data.service\"} 1" in prom
      ), "non-backup churn units stay stopped until the FULL re-arm"

      # --- 9b. Slot protection: a trip action during the slot keeps the
      #      backup running; the cooldown steady-state line dedups (live
      #      2026-09-27: restore-capped fired every 30 s for hours).
      machine.succeed(
          "echo $(( $(date +%s) - 700 )) > /var/lib/memory-emergency-guard/last-trip"
      )
      machine.succeed("${writeFakes "zone6mida" (zone6mid // { diskTicks = 39000; })}")
      out = run_guard("zone6mida")
      assert "catch-up slot active" in out and "keeping btrbk-root.service running" in out, (
          "a trip action inside the protection window must SKIP the backup "
          "unit in the churn stop"
      )
      machine.succeed(poll_backup_activating)
      machine.succeed("${writeFakes "zone6midb" (zone6mid // { diskTicks = 52000; })}")
      out = run_guard("zone6midb")
      assert "cooldown active" not in out, (
          "the cooldown steady-state line must dedup — it already logged "
          "less than verboseLogIntervalSeconds (600) ago"
      )
      counter = machine.succeed("cat /var/lib/memory-emergency-guard/tripped.count").strip()
      assert counter == "2", "scenario 9 fired one action, 9b exactly one more"

      # --- 9c. Trip-line offender attribution: top per-cgroup io.stat delta
      #      vs the previous action's snapshot (CGROUP_IO_SRC fixture — the
      #      production walk reads /sys/fs/cgroup at trip actions only).
      machine.succeed(
          "mkdir -p /tmp/cgt/system.slice/offender.service"
          " && printf '8:0 rbytes=3000000 wbytes=0\\n'"
          " > /tmp/cgt/system.slice/offender.service/io.stat"
          " && printf '2000000 system.slice/offender.service/io.stat\\n'"
          " > /var/lib/memory-emergency-guard/cgroup-io.last"
      )
      machine.succeed(
          "echo $(( $(date +%s) - 700 )) > /var/lib/memory-emergency-guard/last-trip"
      )
      machine.succeed(
          "${writeFakes "zone6midc" (zone6mid // { diskTicks = 65000; })}"
      )
      out = run_guard("zone6midc", extra_env="CGROUP_IO_SRC=/tmp/cgt")
      assert "top io since last trip" in out and "offender.service" in out, (
          "the trip action line must name its top I/O movers (2026-09-28: "
          "1300+ trips said 'I/O stalled' without naming a culprit)"
      )

      # --- 9d. Zone-6 IO-PAUSE selection (2026-10-31; rewritten 2026-11-26) ---
      #      The 2026-11-25 crash follow-up found the guard had NEVER paused
      #      anything (13,311 zone-6 trips, 0 pauses): the walk kept the
      #      /io.stat suffix on each cgroup path, so <path>/cgroup.procs never
      #      resolved; it ranked by lifetime bytes and failed open on an empty
      #      process scan. A fixture cgroup "moves data" through a background
      #      loop that rewrites its io.stat with a growing rbytes, so the
      #      guard's two-sample window sees a real delta.
      #        a. driver outside every pattern  -> NO eligible, mover named
      #        b. pattern driver, headless       -> process group SIGSTOPped
      #        c. pause window past the hard cap -> SIGCONT, state file gone
      #        d. the same driver behind a TTY   -> skipped, never paused
      #        e. idle lifetime heavyweight      -> not a driver
      #        f. bystander beside a 4x mover    -> not a driver
      #        g. process scan unavailable       -> nobody paused (fail closed)
      #        h. cgroup walk unavailable        -> nobody paused
      #        (then b2 to b5: scope bystander, stalled scope member,
      #        service bystander beside a stalled group, the pause cap)
      machine.succeed("rm -rf /tmp/cgt9d /tmp/cgt9d-missing /tmp/emptyproc /tmp/fakeproc9d /tmp/churn.pid")
      machine.succeed("mkdir -p /tmp/cgt9d")
      machine.succeed("${writeFakes "z6pause" (zone6mid // { diskTicks = 78000; })}")
      pause_patterns = "nix-daemon.service tq-agent-pool.service session- monitor365-server.service app.slice/run-"
      MB = 1048576
      writers = []

      def fake_io(cg, step_bytes):
          # Simulates kernel I/O accounting for one fixture cgroup: rewrites
          # its io.stat with a growing rbytes every 0.2 s until killed.
          writers.append(
              machine.succeed(
                  f"mkdir -p /tmp/cgt9d/{cg}; "
                  + "setsid bash -c '"
                  + "b=1048576000; while :; do "
                  # By rename (2026-11-26): a reader must never see the
                  # truncated file, which drops the cgroup from a sample.
                  + f'printf "8:0 rbytes=%s wbytes=0\\n" "$b" > /tmp/cgt9d/{cg}/io.stat.tmp'
                  + f" && mv -f /tmp/cgt9d/{cg}/io.stat.tmp /tmp/cgt9d/{cg}/io.stat; "
                  + f"b=$((b + {step_bytes})); "
                  + "sleep 0.2; done' >/dev/null 2>&1 & echo $!"
              ).strip()
          )

      def stop_writers():
          for pid in writers:
              machine.succeed(f"kill {pid} 2>/dev/null || true")
          writers.clear()

      def start_sleeper(seconds):
          return machine.succeed(f"setsid sleep {seconds} >/dev/null 2>&1 & echo $!").strip()

      def start_tty_sleeper():
          # A process WITH a controlling terminal: script(1) runs the sleep
          # inside its own pty session (611 is unique in this VM). POLLED
          # (2026-11-26): a fixed 0.5 s sleep returned an empty pid on 1 of
          # 9 local harness runs, the fixture wrote an EMPTY cgroup.procs and
          # the guard could only report "no live headless process".
          machine.succeed("setsid script -qec 'sleep 611' /dev/null >/dev/null 2>&1 &")
          pid = machine.succeed(
              "for i in $(seq 50); do p=$(pgrep -f '^sleep 611$' | head -1);"
              " [ -n \"$p\" ] && { echo \"$p\"; exit 0; }; sleep 0.1; done; exit 1"
          ).strip()
          assert pid.isdigit(), f"fixture tty sleeper never appeared (got {pid!r})"
          tty = machine.succeed(f"ps -o tty= -p {pid}").strip()
          assert tty != "?", f"fixture tty sleeper must hold a tty (got {tty!r})"
          return pid

      def state_of(pid):
          return machine.succeed(f"ps -o stat= -p {pid}").strip()

      def fake_dstate(stalled, plain=()):
          # A /proc stand-in (PROC_ROOT) holding the given processes: the
          # "stalled" ones report state D in the leader and the thread
          # path, the others keep their real state. The guard's thread-state
          # passes read only these files.
          cmd = "rm -rf /tmp/fakeproc9d"
          for pid in stalled:
              cmd += f"; mkdir -p /tmp/fakeproc9d/{pid}/task/{pid}"
              cmd += (
                  f"; sed -E 's/\\) [RSDZTtXx+] /) D /' /proc/{pid}/stat"
                  f" > /tmp/fakeproc9d/{pid}/stat"
              )
              cmd += f"; cp /tmp/fakeproc9d/{pid}/stat /tmp/fakeproc9d/{pid}/task/{pid}/stat"
              cmd += f"; grep -qE '^[0-9]+ \\(.*\\) D ' /tmp/fakeproc9d/{pid}/stat"
          for pid in plain:
              cmd += f"; mkdir -p /tmp/fakeproc9d/{pid}/task/{pid}"
              cmd += f"; cp /proc/{pid}/stat /tmp/fakeproc9d/{pid}/stat"
              cmd += f"; cp /proc/{pid}/stat /tmp/fakeproc9d/{pid}/task/{pid}/stat"
          machine.succeed(cmd)

      def resume_at_hard_cap():
          # Age the pause state past maxPausedSeconds and run the guard
          # healthy: every paused group is SIGCONTinued.
          machine.succeed(
              "{ echo $(( $(date +%s) - 4000 )); tail -n +2 /var/lib/memory-emergency-guard/io-paused; }"
              " > /var/lib/memory-emergency-guard/io-paused.new"
              " && mv /var/lib/memory-emergency-guard/io-paused.new /var/lib/memory-emergency-guard/io-paused"
          )
          return run_guard("healthy", extra_env="IO_PAUSE_ENABLE=true")

      def pause_trip(ticks, extra_env=""):
          # One zone-6 trip action with IO-PAUSE armed: cooldown cleared,
          # disk ticks raised so the busy corroboration holds.
          machine.succeed(
              "echo $(( $(date +%s) - 700 )) > /var/lib/memory-emergency-guard/last-trip"
          )
          machine.succeed(
              f"printf '8 0 nvme0n1 1 2 3 4 5 6 7 8 9 {ticks} 11 12\\n'"
              " > /tmp/gt/z6pause-diskstats"
          )
          return run_guard(
              "z6pause",
              extra_env="IO_PAUSE_ENABLE=true "
              + f"IO_PAUSE_PATTERNS='{pause_patterns}' "
              + "CGROUP_IO_SRC=/tmp/cgt9d "
              + extra_env,
          )

      # a. A driver outside every pattern: nothing pausable, but NAMED.
      fake_io("system.slice/offender.service", 250 * MB)
      out = pause_trip(78000)
      assert "MEMORY EMERGENCY IO-TOP (trip #" in out, (
          "every zone-6 action must journal its movers (the IO-TOP line)"
      )
      assert "system.slice/offender.service @" in out and "[no pattern]" in out, (
          "the IO-TOP line must name the mover and its pattern verdict"
      )
      assert "NO eligible headless tree matched" in out and "no pattern covers any driver" in out, (
          "a no-match trip must say WHY: the mover sits outside every pattern"
      )
      assert "SIGSTOPped" not in out
      stop_writers()

      # b. A pattern driver with a headless process: the group is SIGSTOPped.
      #    Under process CHURN (2026-11-26): short-lived processes dying
      #    between the glob and the read aborted the old reader's awk batch
      #    ("cannot open file" is fatal to gawk) and dropped every later
      #    entry of the process map; the readers now open with getline.
      machine.succeed("( while :; do sleep 0.005; done ) >/dev/null 2>&1 & echo $! > /tmp/churn.pid")
      machine.succeed("sleep 0.5")
      sleeper = start_sleeper(600)
      machine.succeed("rm -rf /tmp/cgt9d && mkdir -p /tmp/cgt9d")
      fake_io("system.slice/monitor365-server.service", 250 * MB)
      machine.succeed(
          f"echo {sleeper} > /tmp/cgt9d/system.slice/monitor365-server.service/cgroup.procs"
      )
      out = pause_trip(91000)
      assert "SIGSTOPped 1 headless driver process group" in out, (
          "a pattern driver with a headless group must be paused (the "
          "2026-10-28..2026-11-26 zero-pauses class)"
      )
      assert "drivers: system.slice/monitor365-server.service(pgid " in out, (
          "the pause line must name the cgroup and pgid it stopped"
      )
      assert "T" in state_of(sleeper), f"paused sleeper must be in state T, got {state_of(sleeper)!r}"
      paused_file = machine.succeed("cat /var/lib/memory-emergency-guard/io-paused")
      assert f"{sleeper} system.slice/monitor365-server.service" in paused_file, (
          "io-paused must record pgid AND cgroup (the resume path reads column 1)"
      )
      machine.succeed("kill $(cat /tmp/churn.pid) 2>/dev/null || true")

      # c. Past the hard cap the next run SIGCONTs and drops the state file.
      machine.succeed(
          "{ echo $(( $(date +%s) - 4000 )); tail -n +2 /var/lib/memory-emergency-guard/io-paused; }"
          " > /var/lib/memory-emergency-guard/io-paused.new"
          " && mv /var/lib/memory-emergency-guard/io-paused.new /var/lib/memory-emergency-guard/io-paused"
      )
      out = run_guard("healthy", extra_env="IO_PAUSE_ENABLE=true")
      assert "IO-RESUME: SIGCONTinued 1 paused driver process group" in out and "hard cap" in out, (
          "a pause older than maxPausedSeconds must resume on the next run, calm or not"
      )
      assert "T" not in state_of(sleeper), "resumed sleeper must be running again"
      machine.fail("test -e /var/lib/memory-emergency-guard/io-paused")

      # b2. A login-session SCOPE that moves data, holding one headless
      #     member that is NOT I/O-stalled (real /proc, a sleeper in S): the
      #     cgroup's I/O is not evidence against a bystander inside a scope.
      #     Live 2026-11-26: the guard froze the sshd-session monitor of
      #     seven logins for an hour each while the TTY-holding build tree
      #     beside it was (rightly) skipped.
      scope_sleeper = start_sleeper(599)
      machine.succeed("rm -rf /tmp/cgt9d && mkdir -p /tmp/cgt9d")
      fake_io("user.slice/user-1000.slice/session-9.scope", 250 * MB)
      machine.succeed(
          f"echo {scope_sleeper} > /tmp/cgt9d/user.slice/user-1000.slice/session-9.scope/cgroup.procs"
      )
      out = pause_trip(101000)
      assert "IO-TOP (trip #" in out and "session-9.scope @" in out and "[pattern]" in out, (
          f"the scope must be a driver candidate: out=\n{out[-1500:]}"
      )
      assert "was not I/O-stalled in the trip sample" in out, (
          "a scope bystander that is not I/O-stalled must be skipped with a log line"
      )
      assert "1 headless process group(s) beside other groups were not I/O-stalled" in out, (
          "the no-match line must name the scope-bystander reason"
      )
      assert "SIGSTOPped" not in out
      assert "T" not in state_of(scope_sleeper), "a scope bystander must never be paused"

      # b3. The same scope when that member IS I/O-stalled: a /proc
      #     stand-in reports it in D state (leader and thread paths). The
      #     per-group evidence now exists, so it is paused.
      fake_dstate([scope_sleeper])
      out = pause_trip(111000, extra_env="PROC_ROOT=/tmp/fakeproc9d")
      assert "SIGSTOPped 1 headless driver process group" in out, (
          f"a stalled headless member of a driver scope must be paused: out=\n{out[-1500:]}"
      )
      pause_line = [ln for ln in out.splitlines() if "SIGSTOPped 1 headless" in ln][0]
      marker = f"session-9.scope(pgid {scope_sleeper}, D "
      assert marker in pause_line, f"the pause line must carry the stall evidence: {pause_line!r}"
      hits = pause_line.split(marker)[1].split("/")[0]
      assert hits.isdigit() and int(hits) > 0, f"stall hits must be counted: {pause_line!r}"
      assert "T" in state_of(scope_sleeper)
      out = resume_at_hard_cap()
      assert "IO-RESUME: SIGCONTinued 1 paused driver process group" in out, (
          "the scope driver must resume at the hard cap like any other"
      )
      assert "T" not in state_of(scope_sleeper)

      # b4. A SERVICE cgroup with two process groups (2026-11-26, the
      #     nix-daemon shape: one listener, one worker per connection and
      #     every build share the cgroup; the live guard froze the listener
      #     twice on the I/O of the builds beside it, and every nix build
      #     on the box hung for an hour). The cgroup's I/O is evidence only
      #     against the group that is itself I/O-stalled.
      svc_bystander = start_sleeper(597)
      svc_stalled = start_sleeper(596)
      machine.succeed("rm -rf /tmp/cgt9d && mkdir -p /tmp/cgt9d")
      fake_io("system.slice/monitor365-server.service", 250 * MB)
      machine.succeed(
          f"printf '%s\\n' {svc_bystander} {svc_stalled}"
          " > /tmp/cgt9d/system.slice/monitor365-server.service/cgroup.procs"
      )
      fake_dstate([svc_stalled], [svc_bystander])
      out = pause_trip(116000, extra_env="PROC_ROOT=/tmp/fakeproc9d")
      assert "SIGSTOPped 1 headless driver process group" in out, (
          f"only the I/O-stalled group of a multi-group service may be paused: out=\n{out[-1500:]}"
      )
      assert f"pgid {svc_stalled}, D " in out, "the paused group must carry its stall evidence"
      assert f"pgid {svc_bystander} in system.slice/monitor365-server.service was not I/O-stalled" in out, (
          "the bystander beside it must be skipped with a log line"
      )
      assert "T" in state_of(svc_stalled)
      assert "T" not in state_of(svc_bystander), "a service bystander must never be paused"
      out = resume_at_hard_cap()
      assert "T" not in state_of(svc_stalled)

      # d. The same driver behind a controlling TTY: skipped, never paused.
      stop_writers()
      machine.succeed("rm -rf /tmp/cgt9d && mkdir -p /tmp/cgt9d")
      fake_io("system.slice/monitor365-server.service", 250 * MB)
      tty_pid = start_tty_sleeper()
      machine.succeed(
          f"echo {tty_pid} > /tmp/cgt9d/system.slice/monitor365-server.service/cgroup.procs"
      )
      out = pause_trip(121000)
      assert "IO-PAUSE skip: pgid" in out and "holds a controlling TTY" in out, (
          "a TTY-holding group must be skipped with a log line (the 2026-10-07 SIGSTOP-license revocation)"
      )
      assert "1 matching process group(s) hold a controlling TTY" in out
      assert "SIGSTOPped" not in out
      assert "T" not in state_of(tty_pid), "owner-interactive work must never be paused"
      machine.succeed(f"kill {tty_pid} 2>/dev/null || true")

      # e. An idle lifetime heavyweight (50 GB since boot, silent now) is not
      #    a driver.
      stop_writers()
      machine.succeed(
          "printf '8:0 rbytes=52428800000 wbytes=0\\n'"
          " > /tmp/cgt9d/system.slice/monitor365-server.service/io.stat"
      )
      idle = start_sleeper(601)
      machine.succeed(
          f"echo {idle} > /tmp/cgt9d/system.slice/monitor365-server.service/cgroup.procs"
      )
      out = pause_trip(131000)
      assert "no cgroup moved data in the trip sample" in out, (
          "lifetime bytes must not select: an idle heavyweight is not a driver"
      )
      assert "SIGSTOPped" not in out
      assert "T" not in state_of(idle)

      # f. A pattern cgroup doing incidental I/O beside a 4x larger writer.
      fake_io("system.slice/offender.service", 250 * MB)
      fake_io("system.slice/monitor365-server.service", 2 * MB)
      out = pause_trip(141000)
      assert "1 pattern cgroup(s) move data but none is a driver" in out, (
          "a bystander below the top-share bar must stay running"
      )
      assert "SIGSTOPped" not in out
      assert "T" not in state_of(idle)

      # g. The process scan is unavailable: the never-PTY invariant cannot be
      #    proven, so even a real driver is left alone (fail closed).
      stop_writers()
      machine.succeed("mkdir -p /tmp/emptyproc")
      fake_io("system.slice/monitor365-server.service", 250 * MB)
      out = pause_trip(151000, extra_env="PROC_ROOT=/tmp/emptyproc")
      assert "process scan unavailable" in out, (
          "an empty /proc scan must refuse to pause anything (fail closed)"
      )
      assert "SIGSTOPped" not in out
      assert "T" not in state_of(idle)
      machine.succeed(f"kill {idle} 2>/dev/null || true")
      stop_writers()

      # h. The cgroup walk itself is unavailable: no evidence, no pause.
      out = pause_trip(161000, extra_env="CGROUP_IO_SRC=/tmp/cgt9d-missing")
      assert "cgroup walk unavailable" in out
      assert "SIGSTOPped" not in out

      # b5. The pause cap (ioPause.maxPauseGroups, 8) counts PROCESS GROUPS:
      #     on 2026-11-26 the live guard SIGSTOPped 10 groups in one trip,
      #     9 of them in nix-daemon.service, because the cap was checked
      #     once per cgroup. Nine stalled groups in one cgroup: 8 paused,
      #     the ninth still running, and the line says so.
      cap_pids = [start_sleeper(595 - i) for i in range(9)]
      machine.succeed("rm -rf /tmp/cgt9d && mkdir -p /tmp/cgt9d")
      fake_io("system.slice/monitor365-server.service", 250 * MB)
      machine.succeed(
          "printf '%s\\n' " + " ".join(cap_pids)
          + " > /tmp/cgt9d/system.slice/monitor365-server.service/cgroup.procs"
      )
      fake_dstate(cap_pids)
      out = pause_trip(171000, extra_env="PROC_ROOT=/tmp/fakeproc9d")
      assert "SIGSTOPped 8 headless driver process group" in out, (
          f"the pause cap must stop at 8 groups: out=\n{out[-1500:]}"
      )
      assert "the pause cap (8 groups) is reached" in out, "a capped pause must say so"
      paused_now = [p for p in cap_pids if "T" in state_of(p)]
      assert len(paused_now) == 8, f"exactly 8 groups must be paused, got {len(paused_now)}"
      resume_at_hard_cap()
      assert not [p for p in cap_pids if "T" in state_of(p)], "the hard-cap resume must release all 8"

      machine.succeed("rm -rf /tmp/cgt9d /tmp/cgt9d-missing /tmp/emptyproc /tmp/fakeproc9d /tmp/churn.pid")

      # --- 10. Memory kill: largest leaf unit cgroup SIGKILLed (2026-12-20) --
      # The fixture tree carries a protected sshd (85 GiB, must NOT be chosen),
      # slice parents and the user manager (not leaf units), an eligible
      # session-20792.scope (10 GiB), and the dummy service (12 GiB + 2 GiB
      # swap = 14 GiB, the largest eligible leaf). The guard must select and
      # SIGKILL the dummy unit through real systemd.
      reset_state()
      machine.succeed("${writeFakes "killzone" zone1}")
      machine.succeed(
          "rm -rf /tmp/gt/killzone-memcg && mkdir -p"
          " /tmp/gt/killzone-memcg/system.slice/memory-hog-fixture.service"
          " /tmp/gt/killzone-memcg/system.slice/sshd.service"
          " /tmp/gt/killzone-memcg/user.slice/user-1000.slice/user@1000.service"
          " /tmp/gt/killzone-memcg/user.slice/user-1000.slice/session-20792.scope"
          " && printf '12884901888' > /tmp/gt/killzone-memcg/system.slice/memory-hog-fixture.service/memory.current"
          " && printf '2147483648' > /tmp/gt/killzone-memcg/system.slice/memory-hog-fixture.service/memory.swap.current"
          " && printf '91268055040' > /tmp/gt/killzone-memcg/system.slice/sshd.service/memory.current"
          " && printf '91268055040' > /tmp/gt/killzone-memcg/user.slice/memory.current"
          " && printf '91268055040' > /tmp/gt/killzone-memcg/user.slice/user-1000.slice/memory.current"
          " && printf '91268055040' > /tmp/gt/killzone-memcg/user.slice/user-1000.slice/user@1000.service/memory.current"
          " && printf '10737418240' > /tmp/gt/killzone-memcg/user.slice/user-1000.slice/session-20792.scope/memory.current"
      )
      out = run_guard("killzone")
      assert "MEMORY EMERGENCY memory kill: SIGKILLed largest cgroup memory-hog-fixture.service" in out, (
          f"the largest eligible leaf cgroup must be SIGKILLed: out=\n{out[-2500:]}"
      )
      assert "memory kill: SIGKILLed largest cgroup sshd.service" not in out, (
          "a protected unit (sshd.service) must never be selected"
      )
      assert "memory kill: SIGKILLed largest cgroup session-20792.scope" not in out, (
          "the smaller eligible scope must not win over the 14 GiB hog"
      )
      machine.fail("systemctl is-active --quiet memory-hog-fixture.service")
      last_kill = machine.succeed("cat /var/lib/memory-emergency-guard/last-memory-kill").split()
      assert last_kill[0].isdigit() and last_kill[1] == "memory-hog-fixture.service", (
          f"last-memory-kill must record epoch + unit: {last_kill!r}"
      )
      prom = machine.succeed("cat /var/lib/prometheus-node-exporter/textfile_collectors/memory-emergency-guard.prom")
      assert "memory_emergency_guard_memory_kills_total 1" in prom, (
          "the memory kill counter must be exported"
      )

      # --- 11. Last-resort reboot on persistent floor + swap exhaustion -----
      reset_state()
      machine.succeed("rm -f /tmp/gt/reboothog-reboot.log")
      machine.succeed("${writeFakes "reboothog" zone1}")
      machine.succeed("printf 'SwapTotal: 10000000 kB\\nSwapFree: 0 kB\\n' >> /tmp/gt/reboothog-meminfo")
      out = run_guard("reboothog")
      assert "reboot clock started" in out, (
          f"the floor+swap-exhausted reboot clock must start: out=\n{out[-2500:]}"
      )
      machine.fail("test -e /tmp/gt/reboothog-reboot.log")
      machine.sleep(3)
      out = run_guard("reboothog")
      assert "MEMORY EMERGENCY REBOOT:" in out, (
          f"a persistent floor+swap exhaustion must force the reboot escalation: out=\n{out[-2500:]}"
      )
      reboot_log = machine.succeed("cat /tmp/gt/reboothog-reboot.log")
      assert "MemAvailable=4.0 swap_free=0.0" in reboot_log, (
          f"the dry-run reboot record must carry the readings: {reboot_log!r}"
      )
      assert "mode=graceful" in reboot_log, (
          f"the last-resort reboot must request a graceful shutdown (owner ruling): {reboot_log!r}"
      )
      # Recovery clears the clock (a healthy run must cancel the pending reboot).
      machine.succeed("${writeFakes "rebootclear" healthy}")
      out = run_guard("rebootclear")
      assert "reboot clock cancelled" in out, (
          f"recovery must clear the reboot clock: out=\n{out[-2500:]}"
      )
      machine.fail("test -e /var/lib/memory-emergency-guard/memory-reboot-since")
    '';
}
