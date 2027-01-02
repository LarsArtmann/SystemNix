{
  config,
  pkgs,
  lib,
  options,
  ...
}:
let
  inherit (import ../../../lib/default.nix lib)
    harden
    ioTier
    onFailure
    serviceOneshotDefaults
    ;
  rootDevice = config.fileSystems."/".device;
  primaryUser = config.users.primaryUser;
  # Forgejo dedicated-subvolume storage (forgejo.nix option): the 8h btrbk
  # leg below only exists once it is enabled — `or false` keeps other hosts'
  # evals clean when the forgejo module is not imported.
  forgejoDedicated = config.services.forgejo.dedicatedSubvolume or false;

  # Only @cache-home remains as a cache subvolume. The other three
  # (@go, @npm, @cargo) were removed 2026-08-17: their contents moved to
  # /mnt/buildcache (GOMODCACHE, npm_config_cache) or were stale, and plain
  # ~/go / ~/.npm dirs inside @ hold nothing churning. @cache-home stays
  # because it still carries ~37 GB of LIVE app caches (measured 2026-09-18
  # during the Samsung cache-tier assessment) that have no
  # buildcache home (nix flake eval cache, browser caches, gopls…) —
  # its snapshot-exclusion from btrbk's @ snapshots is exactly its job.
  # Deleting it would push all that churn into daily @ snapshots + pool
  # sends. Revisit only if those caches get their own off-NVMe home.
  cacheSubvolumes = {
    "@cache-home" = "/home/${primaryUser}/.cache";
  };

  cacheFileSystems = lib.mapAttrs' (subvol: mountPoint: {
    name = mountPoint;
    value = {
      device = rootDevice;
      fsType = "btrfs";
      options = [
        "subvol=${subvol}"
        "compress=zstd"
        "noatime"
        "nodiscard"
        "commit=300"
        "noauto"
        "x-systemd.automount"
        "x-systemd.idle-timeout=10min"
        # nofail: without it the generated .automount unit is
        # Requires=local-fs.target, so one failing automount (a symlink at
        # the mount point, a missing subvol) drops the Desktop into
        # emergency mode. With it the unit is only Wanted (2026-12-01:
        # nine emergency-mode boots, the HM-symlink-at-an-automount-path
        # class; asserted by mount-boot-safety-audit).
        "nofail"
      ];
    };
  }) cacheSubvolumes;

  # Dedicated @home-hermes subvolume for the Hermes Agent Gateway state
  # (2026-09-15): pulls agent-workspace churn out of btrbk's @ snapshots and
  # gives hermes state its own mount + backup policy. Declared ONLY while
  # hermes runs on this host; the subvolume itself is created by
  # scripts/migrate-hermes-subvol.sh (runbook: docs/services/hermes.md).
  # Deliberately NOT the cacheSubvolumes automount style: hermes has tmpfiles
  # rules under /home/hermes, and automount + tmpfiles is the shadow-dir class
  # (dirs silently created on @ under the mountpoint). A plain mount orders
  # before local-fs.target, so tmpfiles-setup only ever sees the mounted
  # subvolume. nofail per the non-root-mount rule; hermes.service's
  # RequiresMountsFor fails loudly when the subvol is absent, so a
  # deploy-before-prepare is loud but safe (see the migration script).
  hermesHomeMount = lib.optionalAttrs (config.services.hermes.enable or false) {
    "/home/hermes" = {
      device = rootDevice;
      fsType = "btrfs";
      options = [
        "subvol=@home-hermes"
        "noatime"
        "compress=zstd"
        "nodiscard"
        "commit=300"
        "nofail"
      ];
    };
  };

  # Rust projects whose target/ dirs live on the USB cache SSD — avoids COW
  # fragmentation from 85K+ small files and keeps them out of btrbk snapshots.
  # Target dirs moved from the old /rust-cache NVMe partition (p9) to the build
  # cache SSD on 2026-08-14, then to the DEDICATED Rust cache SSD
  # (/mnt/rust-cache, services.rust-cache) on 2026-10-06: removes build churn
  # from the QLC NVMe entirely and keeps Rust's target/ churn off the
  # Go/JS/Python buildcache disk. 2026-11-17: extended from [ "monitor365" ]
  # to every top-level Rust project in ~/projects (live census); the seed list
  # feeds rust-cache-init dir provisioning AND the link provisioner below —
  # the provisioner additionally discovers new Cargo.toml roots at runtime
  # (daily timer), so this list only seeds boot-time convergence.
  rustCacheProjects = [
    "clipboard-monitor"
    "collector-utils"
    "hardware-identity"
    "mic-monitor"
    "monitor365"
    "monitor365-ui-sdk"
    "niri-session-manager"
    "printer-monitor"
    "segment-buffer"
    "ssh-key-monitor"
    "storage-collector"
    "tracing-flight-recorder"
    "WatchSsss"
    "wireguard-collector"
  ];

  # Converges ~/projects/<p>/target → <rust-cache>/rust/<p> for the seed list
  # above PLUS any top-level ~/projects/*/Cargo.toml found at runtime.
  # Replaces the old bare tmpfiles L+ rules (2026-11-17): live-probed tmpfiles
  # semantics — L+ REPLACES a real directory at the link path (exit 0,
  # content destroyed), so pointing the extended list at the 13 projects
  # whose target/ is still a real dir would have deleted ~15G of warm cache
  # at the next boot. This provisioner RENAMES a real target aside instead
  # (same-fs rename: instant, atomic, build-safe) and never deletes.
  # Moved-aside `target.migrated-<ts>` dirs are owner-cleanable rebuildable
  # cache (sccache retains the compile artifacts).
  #
  # NOT realtime (project-discovery-daemon SSE was considered and rejected):
  # linking/moving build trees on live FS events races in-flight cargo
  # builds; daily + boot + deploy.sh convergence matches the event rate.
  #
  # Space guard: at >= rust-cache usage threshold, provisioning (dir
  # creation, move-aside, fresh link) DEFERS to the next run — the disk sat
  # at 92% on 2026-11-17 (monitor365 target alone: 199G of 224G) and fresh
  # targets on a nearly-full 240G USB SSD are an ENOSPC cascade. Symlink
  # repairs (wrong/dangling target) always run: fixing a link costs nothing.
  rustCacheLinkProjects = pkgs.writeShellApplication {
    name = "rust-cache-link-projects";
    runtimeInputs = [
      pkgs.coreutils
      pkgs.findutils
      pkgs.util-linux
    ];
    text = ''
      set -euo pipefail

      projects_root="/home/${primaryUser}/projects"
      cache_root="${config.services.rust-cache.mountPoint}/rust"
      threshold=${toString config.services.rust-cache.usageThresholdPercent}

      exec 9>"''${XDG_RUNTIME_DIR:?user unit requires XDG_RUNTIME_DIR}/rust-cache-projects-links.lock"
      flock 9

      usage_pct() {
        df --output=pcent "${config.services.rust-cache.mountPoint}" | tail -n 1 | tr -dc '0-9'
      }

      provisioned=0
      repaired=0
      deferred=0

      link_project() {
        p=$1
        link="$projects_root/$p/target"
        cache_dir="$cache_root/$p"

        # Stale seed names (project deleted since eval): skip — without this
        # guard the ln below aborts the whole run under set -e and blocks
        # the discovery walk behind it.
        if [ ! -d "$projects_root/$p" ]; then
          echo "rust-cache-links: skipping $p (no project dir at $projects_root/$p)"
          return 0
        fi

        if [ -L "$link" ]; then
          if [ "$(readlink -- "$link")" = "$cache_dir" ]; then
            # Repair-class: a manual cargo clean or partial wipe can leave the
            # cache dir missing while the link stays path-correct — cargo
            # would ENOENT through the dangling link. Recreate the dir
            # (empty; rebuilds via sccache).
            if [ ! -d "$cache_dir" ]; then
              mkdir -p -- "$cache_dir"
              echo "rust-cache-links: recreated missing cache dir $cache_dir (post-GC)"
              repaired=$((repaired + 1))
            fi
            return 0
          fi
          ln -sfn -- "$cache_dir" "$link"
          echo "rust-cache-links: repaired symlink $link -> $cache_dir"
          repaired=$((repaired + 1))
          return 0
        fi

        if [ "$(usage_pct)" -ge "$threshold" ]; then
          echo "rust-cache-links: deferred $p (rust-cache at $(usage_pct)% >= threshold ''${threshold}%)"
          deferred=$((deferred + 1))
          return 0
        fi

        mkdir -p -- "$cache_dir"
        if [ -e "$link" ]; then
          mv -- "$link" "$link.migrated-$(date +%Y%m%d-%H%M%S)"
          echo "rust-cache-links: moved real target aside for $p (rebuilds via sccache)"
        fi
        ln -s -- "$cache_dir" "$link"
        echo "rust-cache-links: linked $link -> $cache_dir"
        provisioned=$((provisioned + 1))
      }

      # Eval-declared seed list first, then runtime discovery of top-level
      # Cargo.toml roots (workspace members share the root target dir; nested
      # layouts like activitywatch/aw-server-rust keep local targets by
      # design).
      for p in "$@"; do
        link_project "$p"
      done
      for cargo_toml in "$projects_root"/*/Cargo.toml; do
        [ -e "$cargo_toml" ] || continue
        link_project "$(basename "$(dirname "$cargo_toml")")"
      done

      # Dangling links (project dir deleted after linking): WARN only —
      # removal belongs to the owner, never this provisioner.
      for link in "$projects_root"/*/target; do
        [ -L "$link" ] || continue
        if [ ! -e "$link" ]; then
          echo "rust-cache-links: WARN dangling symlink $link (project deleted? owner cleanup)"
        fi
      done

      echo "rust-cache-links: done (linked=$provisioned repaired=$repaired deferred=$deferred, rust-cache at $(usage_pct)%)"
    '';
  };

  # ~/projects dedicated subvolume on the Samsung (2026-10-28,
  # docs/planning/2026-10-28_projects-samsung-subvol-migration.md): armed
  # only on the host that physically carries the Samsung — a hostname gate
  # (NOT `config.fileSystems ? "/mnt/hot"`: reading the option this module
  # contributes to is an infinite recursion; the forgejoDedicated precedent
  # gates on an orthogonal service option, projects has no single owning
  # service, so the host is the honest gate). VM-test hosts eval clean.
  projectsSubvolArmed = config.networking.hostName == "evo-x2";

  # Units that read/write under ~/projects (2026-10-28 plan §4/D6) — the
  # assertion below pins that each carries a projects-prefixed
  # RequiresMountsFor while the subvol is armed (a DEEPER path also counts:
  # RequiresMountsFor pulls every covering mount). hermes is NOT listed: its
  # module self-gates on its own projectsDir option (RequiresMountsFor=
  # projectsDir covers this mount transitively whenever it is set). A unit
  # renamed out of existence stops being checked (the ? guard) — renames
  # must update this list.
  projectsWriters = [
    "projects-management-automation"
    "pma-daemon-watchdog"
    "project-discovery-daemon"
    "tq-agent-pool"
    "cv-server"
    "nsfw-classifier"
    "git-lag-metrics"
    "bank-sync-qonto-stage"
    "rust-cache-projects-links"
  ];

  # Plain mount at the SAME path (path-invariant — every consumer path,
  # symlink, unit WorkingDirectory, and flake git+file:// input keeps
  # resolving unchanged): deliberately NOT the cacheSubvolumes automount
  # style (activation-time writes under an unmounted mountpoint are the
  # shadow-dir class, the 2026-09-20..29 bootstrap saga). by-label tlc:
  # nvme0/nvme1 enumeration flips across boots. Options mirror the tlc
  # filesystem's own doctrine (hardware-configuration.nix): per-mount
  # compress=zstd (btrfs compression is per-mount, NOT fs-wide) and
  # DEFAULT commit (commit=300 is a QLC-preservation measure, not for
  # TLC) + space_cache=v2. nofail per the non-root-mount boot rule; every
  # projects writer unit carries RequiresMountsFor (fail-loud, never
  # shadow-write) and §18 (shadow-split-gate.sh) FAILS any deploy while
  # the shadow is populated and the subvol is empty — so a
  # deploy-before-prepare is loud but safe. The subvolume itself is
  # created by scripts/migrate-projects-subvol.sh (runbook:
  # docs/services/projects-subvol.md).
  projectsHomeMount = lib.optionalAttrs projectsSubvolArmed {
    "/home/${primaryUser}/projects" = {
      device = "/dev/disk/by-label/tlc";
      fsType = "btrfs";
      options = [
        "subvol=users/lars/projects"
        "compress=zstd"
        "noatime"
        "nodiscard"
        "space_cache=v2"
        "nofail"
      ];
    };
  };

  # Scrub deferral guard (2026-08-31 freeze lesson). The nixpkgs autoScrub
  # units run `btrfs scrub start -B <mnt>` at IOSchedulingClass=idle, but BFQ
  # priority does not stop the BYTES: a scrub is a full-filesystem read, and
  # stacked on the same QLC NVMe as a btrbk send (or a flm cold load) it
  # saturates the NAND, drives sustained memory-PSI refault stalls, and —
  # live 2026-08-31 16:34 — froze the box with zram empty and zero OOM kills.
  # Weekly scrub is deferrable housekeeping: skip the run when anything
  # heavier is already streaming (next week retries). The skip is NOT silent:
  # btrfs-health metrics keep reporting scrub status, so a perpetually
  # skipped scrub shows up as never-finished (Gatus-visible), not phantom-green.
  # 2026-10-27 deferred-total ledger: every defer appends "<epoch> <mnt>" to
  # the btrfs-health state dir; the collector reads it into
  # btrfs_scrub_deferred_total (+ btrfs_scrub_last_deferred_seconds) so a
  # POLICY deferral (this guard) is separable from a BROKEN scrub pipeline
  # by the metrics alone, not by journal archaeology.
  scrubDeferLog = "/var/lib/btrfs-health/scrub-deferrals.log";
  scrubGuard = pkgs.writeShellApplication {
    name = "btrfs-scrub-guard";
    runtimeInputs = [
      pkgs.btrfs-progs
      pkgs.coreutils
      pkgs.gawk
      pkgs.systemd
      pkgs.util-linux
    ];
    # The script ends in `exec btrfs scrub start -B "$mnt"`: `-B` is "do not
    # background" (btrfs-progs 7.3). That process waits for the scrub and exits
    # with its status, so fd 9 and the lock stay held until the scrub is over.
    text = ''
      set -euo pipefail
      mnt="''${1:?usage: btrfs-scrub-guard <mountpoint>}"
      defer_log="${scrubDeferLog}"
      lock="/run/lock/btrfs-scrub.lock"
      lock_wait="''${SCRUB_LOCK_WAIT:-43200}"
      defer() {
        echo "btrfs-scrub: deferring scrub of $mnt — $1"
        mkdir -p "$(dirname "$defer_log")"
        echo "$(date +%s) $mnt" >> "$defer_log"
        exit 0
      }

      # One scrub at a time (2026-11-29, freeze #67). The instances share one
      # weekly slot and After= orders only their start jobs, so four
      # full-filesystem readers began in the same second and the kernel
      # hung-task panic took the box. Wait here for the running scrub: the
      # lock rides on fd 9 into the btrfs waiter below and is released when
      # that exits. The guards run AFTER the wait so a queued scrub is
      # re-checked at its real start, not at its timer fire. Exit 2 (never a
      # tolerated exit) when the lock cannot be opened: a silent skip would
      # read as a scrub that ran.
      true>>"$lock" 2>/dev/null || exit 2
      exec 9>"$lock"
      if ! flock -w "$lock_wait" 9; then
        defer "another scrub still holds $lock after ''${lock_wait}s"
      fi

      # Guard 0 (same doctrine as btrfs-balance-*): never scrub under IO or
      # zram pressure — a manual balance at 99% IO PSI froze the machine
      # (2026-08-24); scrub is the same full-device reader class.
      PSI_IO_SOME=$(awk '/^some/ {for (i = 2; i <= NF; i++) if ($i ~ /^avg10=/) {sub(/^avg10=/, "", $i); printf "%d", $i; exit}}' /proc/pressure/io)
      ZRAM_ORIG=$(awk '{print $1}' /sys/block/zram0/mm_stat 2>/dev/null) || ZRAM_ORIG=0
      ZRAM_DISKSIZE=$(cat /sys/block/zram0/disksize 2>/dev/null) || ZRAM_DISKSIZE=0
      ZRAM_PCT=0
      if [ "''${ZRAM_DISKSIZE:-0}" -gt 0 ] 2>/dev/null; then
        ZRAM_PCT=$(( ''${ZRAM_ORIG:-0} * 100 / ZRAM_DISKSIZE ))
      fi
      if [ "''${PSI_IO_SOME:-0}" -ge 20 ] || [ "$ZRAM_PCT" -ge 80 ]; then
        defer "IO PSI some avg10=''${PSI_IO_SOME}% (>=20) or zram ''${ZRAM_PCT}% full (>=80); scrubbing under pressure froze the machine (2026-08-24/31 classes). Next weekly window retries."
      fi

      # Guard 1: never stack a full-fs read on a live btrbk send or balance —
      # the 2026-08-31 16:34 freeze stacked scrub on / AND /data (Persistent
      # boot catch-up after the 9-day DAS outage) on top of the btrbk-data
      # full re-send and four flm cold loads. NOTE: btrbk/balance units are
      # Type=oneshot — mid-send they sit in "activating", and
      # `systemctl is-active --quiet` returns NON-ZERO for that state, so the
      # naive check would miss exactly the streaming case it exists for
      # (self-review catch, 2026-08-31 17:25). Compare ActiveState explicitly.
      for heavy in btrbk-root.service btrbk-data.service btrbk-pool.service btrfs-balance-metadata.service btrfs-balance-data.service; do
        heavy_state=$(systemctl show -p ActiveState --value "$heavy" 2>/dev/null || echo inactive)
        if [ "$heavy_state" = "active" ] || [ "$heavy_state" = "activating" ]; then
          defer "$heavy is streaming (state=$heavy_state); stacking full-device readers saturated the QLC NVMe and froze the box (2026-08-31 16:34). Next weekly window retries."
        fi
      done

      exec btrfs scrub start -B "$mnt"
    '';
  };

  # Root-space floor (2026-10-06, the 10-02 06:33 dnsblockd SIGBUS/ENOSPC
  # outage class): the ladder 93% gatus alert -> (nothing) -> 100% -> outage
  # had an empty rung. Above 90% df-scale root usage this runs the SAME
  # fail-safe retention prune btrbk-pool-clean runs nightly, immediately —
  # `btrbk run` only prunes AFTER its send phase, so storm-killed sends
  # defer pruning indefinitely (the exact accumulation that drove the root
  # to 100% on 10-01/10-02). Racing a live nightly send is safe: the latest
  # common snapshot per target is FORCE_PRESERVEd, so prune only ever
  # deletes snapshots already past retention. Logic + metric contract:
  # scripts/root-prune-guard.sh (fixture-tested via the
  # root-prune-guard-fixture flake check).
  rootPruneGuard = pkgs.writeShellApplication {
    name = "root-prune-guard";
    runtimeInputs = [
      pkgs.btrbk
      pkgs.btrfs-progs
      pkgs.coreutils
      pkgs.gawk
    ];
    text = builtins.readFile ../../../scripts/root-prune-guard.sh;
  };

  # btrbk-data gate: EIO repair tripwire (2026-09-11) + exclude-rot guard
  # (2026-11-03 storage-pareto plan T-02). Full contract in the script
  # header (scripts/btrbk-data-gate.sh): while /data/.repair-done is
  # absent the gate takes the cheap local snapshot + retention prune and
  # exits 1 (OnFailure preserved, the ~258G full-tree send read never
  # starts); it also verifies /data/ai + /data/SteamLibrary +
  # /data/gcs-staging are NESTED SUBVOLUMES (owner doctrine 2026-11-03:
  # NEVER pool-backup re-downloadable AI models — btrbk has no
  # per-directory exclude) — rot is a WARNING while the EIO gate holds and
  # a HARD send-refusing tripwire after the repair. Behavior-fixture-tested
  # (checks.btrbk-data-gate-fixture, stubbed btrfs/btrbk); negative legs in
  # scripts/negative-test-lints.sh (datagate group). Remove the EIO leg
  # (and the btrfs-verify-pool-backups WARN-only /data branch) when the
  # T05 repair executes.
  btrbkDataGate = pkgs.writeShellApplication {
    name = "btrbk-data-gate";
    runtimeInputs = [
      pkgs.btrbk
      pkgs.btrfs-progs
      pkgs.coreutils
    ];
    # In-tree script (root-prune-guard precedent) so the fixture executes
    # the same bytes the unit runs.
    text = builtins.readFile ../../../scripts/btrbk-data-gate.sh;
  };

  # PSI/memory admission for the btrbk SEND units (the TODO stability row:
  # nix-gc has been gated since 2026-10-17 via btrfs-health.nix's
  # btrfsGcAdmission; the nightly sends were the remaining ungated churn
  # writers — a full-tree send read is exactly the churn that fed the
  # freeze class, and the guard's storm-side churn-stop kills sends
  # MID-STREAM, wasting hours of QLC re-reads). ExecCondition semantics are
  # the same contract as btrfsGcAdmission: refuse (1) skips the run cleanly
  # (SUCCESS, OnFailure silent, the timer's next nightly fire retries) and
  # usage/parser errors (64) escalate to 255 so they can never masquerade as
  # a skip. A skipped send night is free — the Gatus backup-freshness checks
  # own starvation paging if storms skip several nights in a row.
  # Deliberately NOT gated: btrbk-pool-clean (the fail-safe retention prune
  # — it deletes snapshots, so skipping it during multi-day storms feeds
  # the QLC-full class instead of the freeze class).
  # Owner directive 2026-11-14: the standing 20% IO band refused the btrbk
  # sends night after night on this box's chronic 40-87% IO storms
  # (btrbk-projects: 6/6 nights since Nov 8, nightly-only schedule, no
  # catch-up mechanism) — "PSI <20 is unrealistic! <80 is fine". Only the
  # btrbk send wrapper moves: the shared maintenance-entry-gate default
  # stays 20 (gc-guard, migrate scripts, psi-wait-gate, deploy gate), and
  # the 60-min guard-trip window is untouched — a trip is still hard
  # evidence whatever the PSI bar says.
  btrbkAdmission = pkgs.writeShellApplication {
    name = "btrbk-admission";
    runtimeInputs = [ pkgs.maintenance-entry-gate ];
    text = ''
      set -uo pipefail
      rc=0
      maintenance-entry-gate --psi-max 80 "$@" || rc=$?
      case "$rc" in
        0) exit 0 ;;
        1) exit 1 ;;
        *) exit 255 ;;
      esac
    '';
  };

  # Subvol backup freshness collector (2026-11-29) — the shared body of the
  # projects and forgejo collectors. Completeness is the subvolume's OWN
  # read-only flag, never its mtime or its listing: `btrfs receive` writes
  # into the final name, so an in-flight receive carries a fresh mtime and
  # thousands of entries (live 2026-11-29: projects read fresh=1 while the
  # stream was still running). Contract + fixture:
  # scripts/subvol-backup-freshness.sh,
  # checks.x86_64-linux.subvol-backup-freshness-selftest.
  subvolBackupFreshness = pkgs.writeShellApplication {
    name = "subvol-backup-freshness";
    runtimeInputs = [
      pkgs.coreutils
      pkgs.btrfs-progs
    ];
    text = builtins.readFile ../../../scripts/subvol-backup-freshness.sh;
  };

  # ── btrbk catch-up (2026-11-28, generalized to every leg 2026-11-29) ──
  # A nightly btrbk slot is one offer a day, and the admission gate
  # refuses it during a storm or inside the guard-trip window. Root was
  # refused eight nights in a row (2026-11-20..27) and one guard trip at
  # 23:06 on 2026-11-28 also took projects (23:10) and pool (23:45): a
  # refusal is a clean skip, so nothing retried until the next night.
  # Each leg below gets a catch-up timer that offers the same service once
  # an hour, and a freshness ExecCondition leg decides whether an offer is
  # owed. btrbk-data is deliberately not a leg: its send is held back by
  # the EIO gate (btrbkDataGate) until the /data repair, and btrbk-forgejo
  # already has three slots a day plus a Gatus freshness check.
  # instance = the services.btrbk.instances key; the unit is btrbk-<instance>.
  # minute = the catch-up timer's minute of every hour 00..22.
  btrbkCatchupLegs = [
    {
      instance = "root";
      minute = "15";
    }
    {
      instance = "projects";
      minute = "25";
    }
    {
      instance = "pool";
      minute = "45";
    }
  ];

  # The nightly slot of an instance. Its onCalendar must be a plain
  # "HH:MM": the freshness leg compares against one wall-clock instant a
  # day, so anything else is an eval error here, never a nightly skip.
  btrbkInstanceSlot =
    instance:
    let
      calendar = config.services.btrbk.instances.${instance}.onCalendar;
    in
    lib.throwIfNot (builtins.match "[0-9]{2}:[0-9]{2}" calendar != null)
      "snapshots.nix: the btrbk catch-up needs a plain HH:MM onCalendar on instance ${instance} (got ${calendar})"
      calendar;

  # What a catch-up leg checks, read from the instance's own settings so
  # the freshness leg cannot drift from btrbk: the basenames of every
  # subvolume the instance snapshots (btrbk names a snapshot
  # `<basename>.<timestamp>`, received subvols keep the name), the one
  # snapshot dir, and the one directory the subvolumes are sent to (null
  # for a snapshot-only instance).
  btrbkInstanceShape =
    instance:
    let
      volumes = lib.attrValues (config.services.btrbk.instances.${instance}.settings.volume or { });
      snapshotDirs = lib.unique (lib.catAttrs "snapshot_dir" volumes);
      subvols = lib.flatten (map (volume: lib.attrValues (volume.subvolume or { })) volumes);
      targets = lib.unique (lib.catAttrs "target" subvols);
      prefixes = map (path: lib.last (lib.splitString "/" path)) (
        lib.flatten (map (volume: lib.attrNames (volume.subvolume or { })) volumes)
      );
    in
    lib.throwIfNot (builtins.length snapshotDirs == 1)
      "snapshots.nix: btrbk instance ${instance} must declare exactly one snapshot_dir (the catch-up freshness leg reads it)"
      {
        prefixes = lib.unique prefixes;
        snapshotDir = builtins.head snapshotDirs;
        targetDir =
          lib.throwIf (builtins.length targets > 1)
            "snapshots.nix: btrbk instance ${instance} sends to more than one target (${lib.concatStringsSep ", " targets}); the catch-up freshness leg supports one"
            (if targets == [ ] then null else builtins.head targets);
      };

  # In-tree script (btrbkDataGate precedent) so the fixture executes the
  # same bytes the unit runs. Full contract in the script header
  # (scripts/btrbk-freshness.sh): exit 0 = the most recent nightly slot is
  # not served (some subvolume has no snapshot, or no received pool
  # backup, stamped at or after it), exit 1 = served or the unit's last
  # run failed, exit 64 = usage error.
  btrbkFreshnessScript = pkgs.writeShellApplication {
    name = "btrbk-freshness";
    runtimeInputs = [
      pkgs.coreutils
      pkgs.systemd
    ];
    text = builtins.readFile ../../../scripts/btrbk-freshness.sh;
  };
  # The ExecCondition leg itself. A usage error (64) escalates to 255 so
  # it fails the unit (OnFailure) instead of masquerading as a skip — the
  # btrbkAdmission contract.
  btrbkFreshness = pkgs.writeShellApplication {
    name = "btrbk-freshness-exec";
    runtimeInputs = [ btrbkFreshnessScript ];
    text = ''
      set -uo pipefail
      rc=0
      btrbk-freshness "$@" || rc=$?
      case "$rc" in
        0) exit 0 ;;
        1) exit 1 ;;
        *) exit 255 ;;
      esac
    '';
  };

  # The ExecCondition of a catch-up leg: two legs, in this order; every
  # leg must pass for the run to start and a non-zero exit skips it
  # cleanly.
  #   1. freshness: is the most recent nightly slot served? The nightly
  #      fire is owed unless a catch-up already served that night; an
  #      hourly offer is owed only while a night went unserved.
  #   2. PSI/memory admission (see btrbkAdmission).
  btrbkCatchupConditions =
    instance:
    let
      unit = "btrbk-${instance}";
      shape = btrbkInstanceShape instance;
      targetArg = if shape.targetDir == null then "--no-target" else "--target-dir ${shape.targetDir}";
    in
    [
      "${lib.getExe btrbkFreshness} --name ${unit} --slot ${btrbkInstanceSlot instance} --snapshot-dir ${shape.snapshotDir} ${
        lib.concatStringsSep " " (map (prefix: "--prefix ${prefix}") shape.prefixes)
      } ${targetArg}"
      "${lib.getExe btrbkAdmission} --name ${unit}"
    ];

  # Only legs whose instance exists take a timer and an assertion
  # (projects is gated by projectsSubvolArmed).
  btrbkArmedCatchupLegs = lib.filter (
    leg: config.services.btrbk.instances ? ${leg.instance}
  ) btrbkCatchupLegs;

  # The catch-up timer of a leg (see the timers block below).
  btrbkCatchupTimer =
    leg:
    let
      unit = "btrbk-${leg.instance}";
    in
    {
      name = "${unit}-catchup";
      value = {
        description = "Offer ${unit} a run every hour while its last nightly slot went unserved";
        wantedBy = [ "timers.target" ];
        timerConfig = {
          OnCalendar = "*-*-* 00..22:${leg.minute}:00";
          OnBootSec = "10min";
          AccuracySec = "1min";
          Persistent = false;
          Unit = "${unit}.service";
        };
      };
    };

  # One unit's ExecCondition text, whether it is a single command or a
  # list of legs (the audits in lib/default.nix read Exec* the same way).
  unitExecConditions =
    unit:
    lib.concatStringsSep "\n" (
      lib.toList (config.systemd.services.${unit}.serviceConfig.ExecCondition or "")
    );

  # The send units the admission gate must cover — pinned by the assertion
  # below (a unit churn that drops the ExecCondition silently re-opens the
  # storm-churn class; the drift guard makes that an eval error).
  btrbkSendUnits = [
    "btrbk-root"
    "btrbk-data"
    "btrbk-pool"
    "btrbk-forgejo"
    "btrbk-projects"
  ];
in
{
  fileSystems = {
    "/mnt/btrfs-root" = {
      device = rootDevice;
      fsType = "btrfs";
      options = [
        "noatime"
        "compress=zstd"
        "nodiscard"
        "commit=300"
        "noauto"
        "x-systemd.automount"
        "x-systemd.idle-timeout=10min"
        # nofail: boot-optional like cacheFileSystems above.
        "nofail"
      ];
    };
  }
  // cacheFileSystems
  // hermesHomeMount
  // projectsHomeMount;

  services = {
    btrbk.instances."root" = {
      # Stagger BEFORE nix-gc (which fires at 00:00) so expired snapshots are
      # deleted first. This lets GC reclaim data extents freed by snapshot expiry.
      # If btrbk and GC ran concurrently, GC couldn't free CoW-shared extents.
      # See docs/crash-analysis-2026-06-26.md — the metadata ratchet section.
      #
      # snapshotOnly=false since 2026-08-16: each nightly snapshot is also
      # sent incrementally to the mirrored HDD pool (/mnt/pool/backups/root).
      # This closes the #1 data-loss risk: all snapshots used to live on the
      # single QLC NVMe that dies with the machine. Offsite leg is covered by
      # the user's Google Photos/Drive (see the 3-drive repurposing plan doc).
      # The slot is read back by the catch-up leg (btrbkInstanceSlot): it
      # must stay a plain "HH:MM".
      onCalendar = "23:00";
      snapshotOnly = false;
      settings = {
        # LOCAL retention ~1/4 of the old policy (was 14d 4w, user decision
        # 2026-08-21): snapshots pin deleted extents on the space-tight QLC
        # NVMe; local tier only needs rollback + incremental-send-parent duty.
        # The pool (below) is the real history tier.
        #
        # Calendar anchors (btrbk 0.32.7 schedule(), source-verified
        # 2026-09-25 + re-verified in-source 2026-09-26): retention keeps the
        # FIRST snapshot of each calendar bucket group. "3d" keeps the first
        # snapshot of each delta_days group <= 3 (day boundaries are
        # hour-of-day corrected, 00:00 default) — at the nightly 23:00
        # cadence that is 4 dailies (run day + 3 back), one rotating out per
        # night. WAS "3d 1w": the extra "1w" kept a Sunday-dated weekly alive
        # exactly 14 days, giving a 2-week pin window — the window both
        # 2026-10 space-100% events rode while churn is unmanaged (decision
        # 2026-10-08; revisit to 1w once the hot-tier waves land).
        snapshot_preserve_min = "2d";
        snapshot_preserve = "3d";
        # (2026-10-27 23:0x — REMOVED `resume_missing = "no"`:) btrbk 0.32.7
        # DEPRECATED this option and enters FAILSAFE MODE on it — preserving
        # snapshots but SKIPPING ALL TARGETS (pool sends dead). Live-caught at
        # the 23:00 fire: "Skipping target /mnt/pool/backups/root: Failsafe
        # mode active (deprecated configuration)", exit 10; the S23 verify had
        # checked only that the line RENDERS, not that the binary accepts it
        # (day-1 lesson: verify semantics, not rendering). Modern behavior
        # (doc/upgrade_to_v0.23.0.md): btrbk always resumes missing backups;
        # the doc's imitation (target_preserve_min latest + target_preserve
        # no) would PRUNE the forever-pool and is wrong for us. The S23
        # burst-cap goal needs a modern re-fix (calendar hardening or
        # stray-target GC) — row re-opened in docs/todo/storage.md.
        # (2026-10-27 earlier: was `false` — settings are string-typed; the
        # bool killed every toplevel eval, float-proof-20261027-151207 rc=1.)
        # Pool = FOREVER (user decision 2026-08-21): target_preserve_min = "all"
        # disables automatic deletion of received backups entirely. Space cost
        # stays near raw data churn — received subvolumes share extents via CoW
        # on the pool (snapshot count is ~free; every DELETED byte on the NVMe
        # is pinned pool-side forever, which is the point). 16T RAID1 headroom
        # makes this viable for years; revisit only if pool usage crosses ~50%.
        target_preserve_min = "all";
        volume."/mnt/btrfs-root" = {
          snapshot_dir = "/mnt/btrfs-root/.snapshots";
          # Disjoint keys merged explicitly — a `//` one level up would drop
          # the `subvolume` key of the left branch entirely (the 2026-09-14
          # integration.nix shallow-merge class).
          subvolume = {
            "@" = {
              target = "/mnt/pool/backups/root";
            };
          }
          // lib.optionalAttrs (config.services.hermes.enable or false) {
            # Hermes state subvolume (2026-09-15): own pool target with
            # BOUNDED retention. @'s target_preserve_min="all" would hoard
            # agent workspace churn on the pool forever (the motivating
            # problem — every byte hermes ever deleted is pinned pool-side
            # today); 7d min / 14d 4w keeps skills, cron, memories and
            # sessions off-NVMe without the forever tier. Local snapshot
            # retention inherits the volume-level 2d / 3d. Receives land
            # in the SAME pool dir as @ — btrfs-verify-pool-backups checks
            # both prefixes.
            "@home-hermes" = {
              target = "/mnt/pool/backups/root";
              target_preserve_min = "7d";
              target_preserve = "14d 4w";
            };
          };
        };
      };
    };

    # /data is a separate BTRFS filesystem (subvolid=5, toplevel) containing
    # the dormant /data/docker residue (Docker removed 2026-10-08), the
    # Immich DB, AI models. Snapshots are crash-consistent.
    # The "." subvolume refers to the BTRFS toplevel. Nested subvolumes (like
    # .snapshots itself) are automatically excluded from snapshots by BTRFS.
    # Since 2026-08-16 snapshots are also sent to /mnt/pool/backups/data.
    # EXCLUDE DOCTRINE (owner decision 2026-11-03, T-02): /data/ai,
    # /data/SteamLibrary and /data/gcs-staging are nested SUBVOLUMES —
    # deliberately carved OUT of the "." snapshot and any pool send
    # (re-downloadable content, ~650G; the btrbkDataGate exclude-rot guard
    # enforces it, migration runbook
    # scripts/migrate-data-exclude-subvols.sh).
    btrbk.instances."data" = {
      onCalendar = "23:30";
      snapshotOnly = false;
      settings = {
        snapshot_preserve_min = "7d";
        snapshot_preserve = "14d 4w";
        target_preserve_min = "7d";
        target_preserve = "30d 12w";
        volume."/data" = {
          snapshot_dir = "/data/.snapshots";
          subvolume."." = {
            target = "/mnt/pool/backups/data";
          };
        };
      };
    };

    # Local snapshots of the per-service subvolumes ON the pool itself
    # (23:45, after the NVMe instances, before nix-gc at 00:00). Protects
    # against app-level corruption / accidental deletion on the pool:
    # immich media, paperless documents, monitor365
    # buffer, monitor365 helper screenshot originals,
    # discordsync attachments (pool-native since the 2026-09-22
    # BLOB re-scope of the Own-tools NVMe→pool leg — the discordsync DB
    # stays on NVMe for the Phase-2 hot-db wave). browser-history has NO
    # pool leg: the 2026-09-21 Phase-2 verdicts put its DB on the Samsung
    # hot tier, and its only other state is the DB-dump dir
    # (/mnt/pool/backups/browser-history, covered by the dump + retention).
    # The empty services/browser-history subvol remains on the pool disk
    # from the 2026-08-16 layout (removal needs root; nothing references it).
    # Same for services/atticd since the 2026-11-24 attic decommission
    # (btrbk row removed; empty subvol deletion needs root).
    btrbk.instances."pool" = {
      onCalendar = "23:45";
      snapshotOnly = true;
      settings = {
        snapshot_preserve_min = "2d";
        snapshot_preserve = "7d 4w";
        volume."/mnt/pool" = {
          snapshot_dir = "/mnt/pool/.snapshots";
          subvolume."services/immich" = { };
          subvolume."services/paperless" = { };
          subvolume."services/monitor365" = { };
          subvolume."services/discordsync" = { };
          subvolume."services/bank-sync" = { };
          subvolume."services/activitywatch" = { };
          # monitor365 helper screenshots (subvol created 2027-01-02 by
          # monitor365-helper-storage-dir): the day's loose originals
          # (deleted by monitor365-helper-tier each morning, pinned here
          # until this snapshot's retention expires — about 2 GB/day) and
          # one zstd archive per day.
          subvolume."services/monitor365-helper" = { };
          # go-taskqueue journal (services.tq-agent-pool) — task history +
          # watermarks are worth nightly pool snapshots.
          subvolume."services/tq" = { };
          # OpenCloud state (services.opencloud, subvol created by the
          # opencloud-storage-dir oneshot) — posix-driver tree + xattr
          # metadata, nightly pool snapshots.
          subvolume."services/opencloud" = { };
        };
      };
    };

    # Forgejo dedicated subvolume (Set-B storage, staged-primary plan gate
    # G1): local snapshots on the Samsung + incremental sends to the HDD
    # pool every 8h. Referenced through the /mnt/hot TOPLEVEL mount (NOT the
    # /var/lib/forgejo dataDir mount) so the leg stays independent of the
    # dataDir mount state — btrbk resolves hot/forgejo from the toplevel.
    # Slots 05/13/21:40 clear of the 23:00-04:00 backup window and the
    # deploy-heavy evening hours; user requirement: backup at least every 8h.
    # Freshness is Gatus-watched via forgejo_subvol_backup_fresh (forgejo.nix
    # collector — 12h threshold = one missed slot tolerated, a dead leg
    # pages within half a day without flapping on a single miss).
    btrbk.instances."forgejo" = lib.mkIf forgejoDedicated {
      onCalendar = "*-*-* 05,13,21:40:00";
      snapshotOnly = false;
      settings = {
        # Local tier: incremental-send parents + short rollback (~9 snaps).
        snapshot_preserve_min = "2d";
        snapshot_preserve = "3d";
        # BOUNDED pool retention (hermes subvol precedent): forgejo state
        # churns (git objects, mirror syncs); forever-pinning was never the
        # goal — the transaction-consistent forgejo dump zips (03:30, 7d)
        # remain the deep-history path.
        target_preserve_min = "7d";
        target_preserve = "14d 8w";
        volume."/mnt/hot" = {
          snapshot_dir = "/mnt/hot/.snapshots";
          subvolume."hot/forgejo" = {
            target = "/mnt/pool/backups/forgejo-subvol";
          };
        };
      };
    };

    # ~/projects dedicated subvolume (Set-B storage, 2026-10-28 plan): local
    # snapshots on the Samsung + nightly incremental sends to the HDD pool.
    # Referenced through the /mnt/hot TOPLEVEL mount (forgejo precedent) so
    # the leg stays independent of the /home/lars/projects mount state —
    # btrbk resolves users/lars/projects from the toplevel. 23:10 slots
    # between root (23:00) and data (23:30). Freshness is Gatus-watched via
    # projects_subvol_backup_fresh (12h threshold, forgejo precedent) plus
    # the per-prefix pool verify legs.
    btrbk.instances."projects" = lib.mkIf projectsSubvolArmed {
      onCalendar = "23:10";
      snapshotOnly = false;
      settings = {
        # Local tier: incremental-send parents + short rollback.
        snapshot_preserve_min = "2d";
        snapshot_preserve = "3d";
        # BOUNDED pool retention (forgejo/hermes precedent): ends the @-leg
        # FOREVER-hoarding of projects churn (~55 GiB payload × 14d/8w is
        # the whole pool cost; ~13 TiB free).
        target_preserve_min = "7d";
        target_preserve = "14d 8w";
        volume."/mnt/hot" = {
          snapshot_dir = "/mnt/hot/.snapshots";
          subvolume."users/lars/projects" = {
            target = "/mnt/pool/backups/projects-subvol";
          };
        };
      };
    };

    # Receive/snapshot freshness gauges (the 2026-08-31 §f.17-18 gap): the
    # pool-side RECEIVE trees and the pool snapshot dir had no freshness
    # gauges in backups.prom — only the daily 3d-threshold verify guard
    # covered them, so a silently-dead receive leg aged a full day before
    # ANY signal. scanSubdirectories: these are snapshot subvolume dirs,
    # one new entry per fresh send (see the option's note in
    # backup-coordination.nix). Labels = btrbk instance names (the same
    # terms the backup-catchup-report.sh prom-diff matches on).
    backup-coordination.backups = {
      root = {
        directory = "/mnt/pool/backups/root";
        scanSubdirectories = true;
        maxAgeHours = 25;
      };
      data = {
        directory = "/mnt/pool/backups/data";
        scanSubdirectories = true;
        maxAgeHours = 25;
      };
      pool = {
        directory = "/mnt/pool/.snapshots";
        scanSubdirectories = true;
        maxAgeHours = 25;
      };
    };

    # Weekly instead of monthly: the scrub needs ~2h to complete 707 GiB on /data
    # at idle I/O priority. With frequent reboots (58 unsafe shutdowns), a monthly
    # scrub window almost never completes before the next reboot interrupts it.
    # Weekly gives 4x more retry opportunities. The nixpkgs module sets
    # Before=shutdown.target + Conflicts=shutdown.target, so scrub never blocks
    # shutdown — it just gets cancelled and retried next week.
    btrfs.autoScrub = {
      enable = true;
      interval = "weekly";
      fileSystems = [
        "/"
        "/data"
        # Mirrored HDD pool: scrub verifies BOTH raid1 copies match. Weekly is
        # cheap while the pool is near-empty; scrub time grows with usage.
        "/mnt/pool"
        # Samsung tlc fs via its toplevel mount (2026-10-28): /nix + the hot
        # tier + users/lars/projects live there and it was NEVER scrubbed —
        # projects puts checksummed source-of-truth on the only pre-pool-send
        # copy of an unscrubbed filesystem. One /mnt/hot entry covers the
        # whole fs (~400 GiB weekly read at idle priority; the scrub deferral
        # guard wraps the template unit — storms defer, never block).
        "/mnt/hot"
      ];
    };

    # Rust target dirs now live on the dedicated Rust cache SSD (seeded via
    # rustCacheProjects above). rust-cache-init creates the directories after
    # the mount is up.
    rust-cache.rustProjects = rustCacheProjects;
    # The links unit hard-requires the cache mount, so a boot where the USB
    # SSD enumerates past its device timeout fails that job with result
    # 'dependency' seconds before rust-cache-usb-recovery lands (2026-12-01
    # 03:46, 2026-12-02 14:41); the same recovery then re-converges it.
    rust-cache.afterRecoveryUnits = lib.optional projectsSubvolArmed "rust-cache-projects-links.service";
  };

  systemd = {
    # The target symlinks live in the mount-gated rust-cache-projects-links
    # unit below (2026-10-28 projects-subvol plan): global tmpfiles runs even with
    # the projects mount absent (nofail + detached Samsung), and L+ rules
    # would then create the links on the unmounted @ shadow — hidden beneath
    # the mount once it returns, never healed.
    tmpfiles.rules = [
      # btrbk-data needs /data/.snapshots to exist before it can create
      # snapshot subvolumes. Without this, btrbk-data fails with
      # "Failed to fetch subvolume detail for snapshot_dir".
      "d /data/.snapshots 0755 root root -"
      # Pool-side receive targets + snapshot dir. The trailing "-" keeps
      # boot clean when the DAS is detached (nofail); btrbk then fails loudly
      # at 23:00 via RequiresMountsFor + onFailure instead.
      "d /mnt/pool/.snapshots 0755 root root -"
      "d /mnt/pool/backups/root 0755 root root -"
      "d /mnt/pool/backups/data 0755 root root -"
      # Forgejo 8h btrbk leg (gated with the instance above): local snapshot
      # dir on the Samsung + pool-side receive target. Trailing "-" keeps
      # detached-DAS/detached-Samsung boots clean; btrbk fails loudly at the
      # next slot via RequiresMountsFor + onFailure instead.
      "d /mnt/hot/.snapshots 0755 root root -"
      "d /mnt/pool/backups/forgejo-subvol 0755 root root -"
      # ~/projects btrbk leg (gated with the instance above): pool-side
      # receive target. Trailing "-" keeps detached-DAS boots clean; btrbk
      # fails loudly at 23:10 via RequiresMountsFor + onFailure instead.
      "d /mnt/pool/backups/projects-subvol 0755 root root -"
    ];

    # Daily discovery pass: a newly created ~/projects/*/Cargo.toml gets its
    # target/ linked onto the rust-cache SSD without a redeploy (the seed
    # list only covers projects known at eval time). 04:40 is clear of
    # buildcache-gc (05:00) and rust-cache-gc (Sun 05:15); Persistent
    # catches up a missed run after downtime. Boot-time convergence stays
    # with the unit in services below (wantedBy multi-user); the
    # provisioner's flock serializes the two paths.
    timers.rust-cache-projects-links = {
      description = "Daily rust-cache target-link discovery pass";
      wantedBy = [ "timers.target" ];
      timerConfig = {
        OnCalendar = "*-*-* 04:40:00";
        Persistent = true;
        Unit = "rust-cache-projects-links.service";
      };
    };

    services = {
      # btrbk units are Type=oneshot with the global 3min
      # DefaultTimeoutStartSec — far too short for send phases. Observed
      # 2026-08-17: the initial catch-up seed sustained only ~17 MB/s
      # effective through the USB DAS (metadata-heavy nix store + concurrent
      # weekly scrubs) — 6h covered just ~60% of the root send before
      # TimeoutStartSec killed it mid-stream. 24h covers seeds; daily
      # incrementals finish in minutes and never approach the ceiling.
      # Nightly runs are also naturally serialized: a still-active run makes
      # the timer fire skip (systemd does not restart a running oneshot).
      btrbk-root = {
        unitConfig.RequiresMountsFor = [
          "/mnt/pool"
          "/mnt/btrfs-root"
        ];
        # ioTier.background (BE/6): nightly sends must finish (never idle —
        # borg precedent) but always yield to interactive/desktop work
        # (io-tiers doctrine, 2026-10-17 definition-site tiering).
        serviceConfig = lib.mkMerge [
          ioTier.background
          {
            TimeoutStartSec = "24h";
            # Two ExecCondition legs, freshness then admission
            # (btrbkCatchupConditions); full rationale there and in
            # scripts/btrbk-freshness.sh.
            ExecCondition = btrbkCatchupConditions "root";
            # btrbk-data oom lesson (2026-08-21): a full-tree send charges its
            # page cache to this unit's cgroup — root re-sends are live since
            # the 2026-09-12 snapshot-loss scenario, so the same 20.6G class
            # applies. MemoryHigh throttles reclaim instead of letting oomd
            # kill a send that was making progress; OOMScoreAdjust = -250
            # keeps the restart-expensive nightly send out of oomd's preferred
            # victims (flm at +300 stays the designated sacrifice).
            MemoryHigh = "4G";
            OOMScoreAdjust = -250;
          }
        ];
        inherit onFailure;
      };
      btrbk-data = {
        unitConfig.RequiresMountsFor = [
          "/mnt/pool"
          "/data"
        ];
        serviceConfig = lib.mkMerge [
          ioTier.background
          {
            TimeoutStartSec = "24h";
            # PSI/memory admission (see btrbkAdmission): refuse during a storm
            # or inside the guard-trip recency window — skip, don't fail.
            ExecCondition = "${lib.getExe btrbkAdmission} --name btrbk-data";
            # EIO repair gate + exclude-rot guard (see btrbkDataGate
            # above): fails the unit in ~seconds while /data/.repair-done
            # is absent — OnFailure semantics preserved, the ~258G
            # full-tree send read never starts — and refuses the send
            # outright (post-repair) if an exclude subvol has rotted back
            # to a plain dir. Any future unit-file churn that makes stc
            # restart this chronically-failing unit also now costs
            # seconds, not a 3h re-send (2026-09-09 exit-4 class, bounded
            # but not eliminated — the failure stance is deliberate).
            ExecStartPre = "${lib.getExe btrbkDataGate}";
            # oom-kill containment (2026-08-21 incident): the full-tree send
            # charged 20.6G of PAGE CACHE to this unit's cgroup, making btrbk-data
            # the largest /system.slice consumer — systemd-oomd picked it under
            # pressure and killed a send that was otherwise making progress.
            # MemoryHigh (not MemoryMax) throttles: the kernel reclaims the
            # unit's own page cache early, bounding the cgroup without ever
            # killing the send. OOMScoreAdjust = -250 keeps a restart-expensive
            # nightly job (a killed send = hours of QLC re-reads re-paid) out of
            # oomd's preferred victims — flm (+300) remains the designated
            # global-OOM sacrifice.
            MemoryHigh = "4G";
            OOMScoreAdjust = -250;
          }
        ];
        inherit onFailure;
      };
      btrbk-pool = {
        unitConfig.RequiresMountsFor = [ "/mnt/pool" ];
        serviceConfig = lib.mkMerge [
          ioTier.background
          {
            TimeoutStartSec = "1h";
            # Two ExecCondition legs, freshness then admission
            # (btrbkCatchupConditions): the catch-up timer offers this
            # service hourly while a night went unserved.
            ExecCondition = btrbkCatchupConditions "pool";
            # Same treatment as btrbk-data (the nightly walk over services/*
            # charges page cache to this cgroup): throttle early, never become
            # the oomd victim. A snapshot-only run never approaches 4G — the
            # ceiling is pure insurance.
            MemoryHigh = "4G";
            OOMScoreAdjust = -250;
          }
        ];
        inherit onFailure;
      };
      btrbk-forgejo = lib.mkIf forgejoDedicated {
        unitConfig.RequiresMountsFor = [
          "/mnt/pool"
          "/mnt/hot"
        ];
        serviceConfig = lib.mkMerge [
          ioTier.background
          {
            # First run seeds the whole forgejo tree over the DAS USB link
            # (size unknown until the M17 measurement; 6h covers a worst-case
            # multi-GiB seed at DAS-realistic throughput). 8h incrementals
            # finish in seconds-to-minutes and never approach the ceiling.
            TimeoutStartSec = "6h";
            # PSI/memory admission (see btrbkAdmission): refuse during a storm
            # or inside the guard-trip recency window — skip, don't fail.
            ExecCondition = "${lib.getExe btrbkAdmission} --name btrbk-forgejo";
            # btrbk-data oom lesson: page cache of the send is charged to this
            # cgroup — throttle early instead of becoming an oomd victim.
            MemoryHigh = "4G";
            OOMScoreAdjust = -250;
          }
        ];
        inherit onFailure;
      };
      btrbk-projects = lib.mkIf projectsSubvolArmed {
        unitConfig.RequiresMountsFor = [
          "/mnt/pool"
          "/mnt/hot"
        ];
        serviceConfig = lib.mkMerge [
          ioTier.background
          {
            # First run seeds ~55 GiB over the DAS USB link (the 24h root-send
            # precedent: DAS-realistic throughput under concurrent load can
            # be slow); nightly incrementals finish in minutes.
            TimeoutStartSec = "24h";
            # Two ExecCondition legs, freshness then admission
            # (btrbkCatchupConditions): the catch-up timer offers this
            # service hourly while a night went unserved (13 days of refused
            # nights ended on 2026-11-28 with both btrfs-verify units red).
            ExecCondition = btrbkCatchupConditions "projects";
            # btrbk-data oom lesson: send page cache is charged to this
            # cgroup — throttle early instead of becoming an oomd victim.
            MemoryHigh = "4G";
            OOMScoreAdjust = -250;
          }
        ];
        inherit onFailure;
      };

      # Nightly btrbk leg freshness collector (fail-closed, forgejo
      # forgejo-subvol-backup-metrics precedent): reads the newest COMPLETED
      # RECEIVED subvol pool-side and emits projects_subvol_backup_* — the
      # Gatus check on the integration entry below fails on absence of
      # fresh=1 (no phantom greens; scrape failure writes only
      # scrape_errors 1). Completion is the subvolume's read-only flag, so
      # an in-flight receive can never page green (2026-11-29 live: fresh=1
      # mid-stream). Body + fixture: scripts/subvol-backup-freshness.sh —
      # the forgejo collector runs the same script.
      # Threshold 36h = the nightly 23:10 cadence + one missed slot
      # tolerated (forgejo's 12h = 8h cadence + half — rescaled for 24h).
      # Receive/snapshot names are btrbk basename-form `projects.<date>`
      # (nested-subvol precedent: hot/forgejo → `forgejo.<date>`); verify
      # against the first live seed (docs/services/projects-subvol.md).
      projects-subvol-backup-metrics = lib.mkIf projectsSubvolArmed {
        description = "Projects subvol backup freshness metrics (nightly btrbk leg)";
        unitConfig.RequiresMountsFor = [ "/mnt/pool" ];
        serviceConfig = lib.mkMerge [
          {
            Type = "oneshot";
            User = "root";
          }
          (serviceOneshotDefaults { })
          (harden {
            # mktemp+rename over a possible foreign-owned leftover in the
            # sticky 1777 textfile dir (audit-textfile-tmp pattern). The
            # script's `btrfs property get` reads the subvolume's ro flag
            # and needs nothing beyond these caps (proven under this
            # bounding set inside the unit sandbox, 2026-11-29).
            CapabilityBoundingSet = "CAP_FOWNER CAP_DAC_READ_SEARCH";
            ReadWritePaths = [ "/var/lib/prometheus-node-exporter/textfile_collectors" ];
          })
        ];
        script = ''
          exec ${subvolBackupFreshness}/bin/subvol-backup-freshness \
            --dir /mnt/pool/backups/projects-subvol \
            --prefix projects \
            --max-age 129600 \
            --min-entries 50 \
            --textfile-dir /var/lib/prometheus-node-exporter/textfile_collectors
        '';
      };

      # ~/projects/<p>/target → /mnt/rust-cache symlinks, converged by the
      # rust-cache-link-projects provisioner above instead of global tmpfiles
      # (the 2026-09-20..29 shadow-dir class: L+ under an unmounted mountpoint
      # writes the @ shadow and the links hide beneath the mount, never
      # healing). Mount-gated: fail-loud, the same stance as every other
      # projects writer. 2026-11-17: bare tmpfiles L+ replaced by the
      # provisioner — live-probed L+ semantics DELETE a real directory at the
      # link path, so extending the eval list to all 14 Rust projects would
      # have wiped ~15G of warm target caches at the next boot; the
      # provisioner renames real dirs aside and defers provisioning while the
      # cache SSD is over the usage threshold. Runs as the primary user (all
      # touched trees are user-owned; the old root-run tmpfiles leg is gone).
      rust-cache-projects-links = lib.mkIf projectsSubvolArmed {
        description = "rust-cache target symlinks inside ~/projects (mount-gated)";
        wantedBy = [ "multi-user.target" ];
        # /run/user/1000 exists only once logind has started the user's
        # manager; at 11:07:00 on 2026-11-25 (boot +9 s) the multi-user pull
        # won that race and the flock line died on the missing directory.
        # The uid literal matches the XDG_RUNTIME_DIR pin below.
        after = [ "user@1000.service" ];
        wants = [ "user@1000.service" ];
        unitConfig = {
          RequiresMountsFor = [
            "/home/${primaryUser}/projects"
            "/mnt/rust-cache"
          ];
          ConditionPathIsMountPoint = "/mnt/rust-cache";
        };
        serviceConfig = lib.mkMerge [
          {
            Type = "oneshot";
            User = primaryUser;
            # The provisioner's flock opens under XDG_RUNTIME_DIR, which a
            # SYSTEM unit never exports (user-session var) — the unit failed
            # every run since 2026-11-17 with "user unit requires
            # XDG_RUNTIME_DIR". Linger guarantees /run/user/1000 from boot;
            # the uid literal matches the configuration.nix pin (deriving
            # config.users.users.lars.uid here evals null — the pin's own
            # comment). Hermes cron-dispatch precedent (FEATURES.md).
            Environment = "XDG_RUNTIME_DIR=/run/user/1000";
            ExecStart = "${lib.getExe rustCacheLinkProjects} ${lib.concatStringsSep " " rustCacheProjects}";
          }
          ioTier.background
          (serviceOneshotDefaults { })
        ];
      };

      # ── scrub deferral (2026-08-31 freeze lesson) ─────────────────────────
      # Replace the nixpkgs autoScrub ExecStart with the guarded wrapper.
      # 2026-09-29 scrub-stop phantom fix: the override used to target the
      # stray attrnames "btrfs-scrub--"/"btrfs-scrub-data"/"btrfs-scrub-mnt-pool"
      # — unit FILES that systemd never starts (the weekly timers pull the
      # template instances btrfs-scrub@-/@data/@mnt-pool), so this deferral
      # guard was dead code from day one and the 2026-09-26..28 storm scrub
      # ran straight through it (the 5.9 TB slice). Overriding the TEMPLATE
      # covers every instance; %f expands to the mountpoint (systemd.unit(5):
      # unescaped instance name with / prepended — btrfs-scrub@data → /data,
      # btrfs-scrub@- → /), preserving the wrapper's argument contract.
      # ExecStop (btrfs-scrub-maybe-cancel) from the nixpkgs module is kept —
      # it is the ONLY thing that stops the KERNEL-side scrub (killing the
      # CLI waiter does not), and with the memory-emergency-guard churn list
      # naming these instances it now serves BOTH cancel paths: shutdown AND
      # the guard's trip stop. The wrapper's `exec btrfs scrub start -B`
      # keeps the main process = the btrfs CLI, so ExecStop always runs.
      # lib.getExe is REQUIRED: writeShellApplication's store path is a
      # DIRECTORY (script lives at <out>/bin/<name>) — the bare `${scrubGuard}`
      # interpolation 203/EXEC'd every weekly fire since the 2026-09-07 first
      # post-deploy window ("Is a directory" on all three units), silently
      # suspending ALL scrub coverage incl. the /data corruption-delta gate.
      "btrfs-scrub@".serviceConfig.ExecStart = lib.mkForce "${lib.getExe scrubGuard} %f";
      # A guard-stopped (or shutdown ExecStop-canceled) scrub makes the btrfs
      # CLI exit 1 ("Status: aborted" — journal 2026-09-28 02:27, both / and
      # /data) even with "Error summary: no errors found", parking the oneshot
      # in FAILED — the chronic-FAIL exit-4 hazard on unit-file churn. Exit 1
      # is the deliberate containment outcome, so it is SUCCESS here; REAL
      # scrub errors exit 3 (journal 2026-09-21 @data: csum=129533 →
      # status=3) and keep failing as the corruption tripwire, and the
      # btrfs-health metrics + Gatus checks own the error signal regardless.
      "btrfs-scrub@".serviceConfig.SuccessExitStatus = [ 1 ];
      # The guard's defer ledger lives in the btrfs-health state dir; the
      # template needs write access to it (the collector reads it into
      # btrfs_scrub_deferred_total).
      "btrfs-scrub@".serviceConfig.ReadWritePaths = [ "/var/lib/btrfs-health" ];

      # ── freeze-7 remaining half: no boot catch-up, no stampede ────────────
      # All instances share ONE weekly calendar slot; without ordering,
      # systemd starts them as one transaction of concurrent full-device
      # readers (the 2026-08-31 16:34 freeze stacking class).
      # Start order: root first (root fs integrity outranks data), then
      # /data, then the pool, then /mnt/hot. After= orders only the START
      # jobs: the template is Type=simple, so a predecessor satisfies it the
      # moment it forks, and on 2026-11-29 13:45:54 every instance began in
      # the same second (freeze #67). What keeps the RUNS apart is the lock
      # the guard script takes before its checks.
      # overrideStrategy = asDropin renders these as instance-level drop-ins;
      # a full instance unit file would SHADOW the template (no ExecStart).
      "btrfs-scrub@data" = {
        overrideStrategy = "asDropin";
        after = [ "btrfs-scrub@-.service" ];
      };
      "btrfs-scrub@mnt\\x2dpool" = {
        overrideStrategy = "asDropin";
        after = [ "btrfs-scrub@data.service" ];
      };
      "btrfs-scrub@mnt\\x2dhot" = {
        overrideStrategy = "asDropin";
        after = [ "btrfs-scrub@mnt\\x2dpool.service" ];
      };

      # ── btrbk clean + prune: garbled-receive GC + retention prune ──────────
      # `btrbk clean` is btrbk's sanctioned garbage collector for incomplete
      # (interrupted-receive) target subvolumes. It deletes ONLY subvolumes
      # whose receive never committed (no received_uuid) — never complete
      # backups, never sources — and is REQUIRED after any interrupted send:
      # a garbled target subvolume with the target name BLOCKS btrbk from
      # re-sending that snapshot ("exists, but is not a receive target" →
      # "Skipping backup" → permanent history gap under keep-forever target
      # retention). Live case 2026-08-21: root @.20260814/15T2300 (Aug 17
      # seed-era TimeoutStartSec interruptions; local sources still existed →
      # clean unblocked the automatic nightly re-send, healing the chain) and
      # data.20260721T2330 (source long pruned → garbage removal only; the
      # /data seed itself still aborts on the known EIO inode, TODO P0).
      #
      # `btrbk prune` (added 2026-10-01, the 100%-full root incident): btrbk
      # run prunes only AFTER its send phase, so every guard-stopped send
      # since 2026-09-26 also skipped the prune phase — un-expired lingerers
      # (@: 09-13/22..26 alone pinned ~102 GiB exclusive) drove the QLC root
      # to 100% used with device-unallocated at 0%, the 2026-06-26
      # metadata-ENOSPC precursor class. Running prune here nightly keeps the
      # local tier bounded no matter how many sends die mid-storm. Safety,
      # source-verified in btrbk 0.32.7 (bin/.btrbk-wrapped): the latest
      # common snapshot per target is FORCE_PRESERVEd — send parents
      # (@.20260927T2300, @home-hermes.20260925T2300 at fix time) can never
      # be pruned while the target is reachable — and if ANY target aborts
      # (pool detached) source cleanup is SKIPPED entirely, so prune is
      # fail-safe both ways. The sudo allowlist already covers everything
      # prune invokes (subvolume list/show/delete — the same commands the
      # nightly run's own prune phase uses).
      # Timer 23:50 = after all three btrbk windows; After= holds the start
      # while a long seed (24h TimeoutStartSec) is still streaming, so clean
      # and prune never race a live receive. deploy.sh starts it --no-block
      # post-switch so deploy-time heals land before the next nightly window.
      btrbk-pool-clean = {
        description = "btrbk clean+prune: garbled-receive GC + retention prune (source snapshots + pool backups)";
        unitConfig = {
          RequiresMountsFor = [ "/mnt/pool" ];
          After = [
            "btrbk-root.service"
            "btrbk-data.service"
            "btrbk-pool.service"
          ];
        };
        path = [
          pkgs.btrbk
          pkgs.btrfs-progs
          pkgs.coreutils
          pkgs.util-linux
        ];
        startLimitBurst = 3;
        startLimitIntervalSec = 3600;
        inherit onFailure;
        serviceConfig = lib.mkMerge [
          {
            Type = "oneshot";
            # Runs as the btrbk user: the sudo allowlist (backend
            # btrfs-progs-sudo) already covers subvolume list/show/delete —
            # the same commands nightly pruning uses. Deliberately NOT
            # harden {}: NoNewPrivileges would break the setuid sudo
            # wrapper, and User=btrbk must keep its sudo identity.
            User = "btrbk";
            Group = "btrbk";
            StateDirectory = "btrbk";
            Nice = 10;
            TimeoutStartSec = "30min";
          }
          ioTier.background
          (serviceOneshotDefaults { })
        ];
        script = ''
          # Aggregate failures: one bad config must never mask the others.
          export PATH=/run/wrappers/bin:$PATH
          failed=0
          for conf in root data pool ${lib.optionalString forgejoDedicated "forgejo"} ${lib.optionalString projectsSubvolArmed "projects"}; do
            if { [ "$conf" = forgejo ] || [ "$conf" = projects ]; } && ! mountpoint -q /mnt/hot; then
              echo ":: skipping $conf (Samsung /mnt/hot detached — its snapshots live there; next fire retries)"
              continue
            fi
            echo ":: btrbk clean ($conf)"
            if ! btrbk -c /etc/btrbk/$conf.conf clean; then
              echo "ERROR: btrbk clean failed for $conf.conf" >&2
              failed=1
            fi
            echo ":: btrbk prune ($conf)"
            if ! btrbk -c /etc/btrbk/$conf.conf prune; then
              echo "ERROR: btrbk prune failed for $conf.conf" >&2
              failed=1
            fi
          done
          exit $failed
        '';
      };

      # ── root-prune-guard: the root-space floor (90% auto-prune) ───────────
      # Runs as the btrbk user — same sudo allowlist story as
      # btrbk-pool-clean (backend btrfs-progs-sudo covers subvolume
      # list/show/delete; NOPASSWD comes from the nixpkgs btrbk module's
      # sudoRule). Deliberately NOT harden {}: NoNewPrivileges would break
      # the setuid sudo wrapper.
      #
      # The unit always exits 0: prune failures land in
      # root_prune_guard_prune_exit + the journal, and the Gatus "Root
      # Auto-Prune Floor" check is red while fired 1 — a failed prune is an
      # operational state to surface, not a crash for systemd to retry (the
      # 5-min timer IS the retry). No RequiresMountsFor: with the pool
      # detached, btrbk prune itself fail-safes (aborted target skips source
      # cleanup, nonzero exit recorded in the metric) — failing the unit on
      # mount state would only add OnFailure noise while the actionable
      # state (root still >90%) is already Gatus-red.
      root-prune-guard = {
        description = "Root-space floor: immediate btrbk root prune above 90% df usage";
        path = [
          pkgs.btrbk
          pkgs.btrfs-progs
          pkgs.coreutils
          pkgs.gawk
        ];
        inherit onFailure;
        serviceConfig = lib.mkMerge [
          {
            Type = "oneshot";
            User = "btrbk";
            Group = "btrbk";
            StateDirectory = "btrbk";
            Nice = 10;
            IOSchedulingClass = "best-effort";
            TimeoutStartSec = "30min";
          }
          (serviceOneshotDefaults { })
        ];
        script = ''
          # /run/wrappers/bin: the sudo wrapper the btrfs-progs-sudo backend
          # shells out to (writeShellApplication keeps it via inheritPath).
          export PATH=/run/wrappers/bin:$PATH
          exec ${rootPruneGuard}/bin/root-prune-guard
        '';
      };

      # Mirrored-pool Prometheus metrics (mount presence with real-I/O gate,
      # usage, free/total). Same always-write-the-.prom contract as
      # buildcache-metrics: a detached DAS flips pool_mounted to 0 and Gatus
      # alerts instead of serving a stale green file. df on an unmounted
      # /mnt/pool would report the ROOT filesystem's numbers — the mounted
      # gate must run before any usage math.
      pool-metrics = {
        description = "Mirrored HDD pool Prometheus metrics";
        startLimitBurst = 3;
        startLimitIntervalSec = 300;
        path = [
          pkgs.util-linux
          pkgs.coreutils
          pkgs.gnugrep
        ];
        inherit onFailure;
        serviceConfig = lib.mkMerge [
          {
            Type = "oneshot";
            User = "root";
          }
          (harden {
            ReadWritePaths = [ "/var/lib/prometheus-node-exporter/textfile_collectors" ];
            # Sticky-dir rename over a foreign-owned prom (mail-relay
            # 2026-09-02..06 class).
            CapabilityBoundingSet = "CAP_FOWNER";
            MemoryMax = "128M";
          })
          (serviceOneshotDefaults { })
        ];
        script = ''
          set -eu
          OUT="/var/lib/prometheus-node-exporter/textfile_collectors/pool.prom"
          # Unique tmp per run (mktemp): a fixed .tmp name collides with
          # stale foreign-owned leftovers in the sticky 1777 textfile dir
          # (mail-relay 2026-09-02..06 outage class).
          mkdir -p "/var/lib/prometheus-node-exporter/textfile_collectors"
          TMP="$(mktemp "/var/lib/prometheus-node-exporter/textfile_collectors/pool.prom.XXXXXX")"
          chmod 644 "$TMP"
          trap 'rm -f "$TMP"' EXIT
          mnt="/mnt/pool"
          threshold=85

          mounted=0
          if
            findmnt -n -o TARGET "$mnt" 2>/dev/null | grep -qx "$mnt" \
              && timeout 15 ls -A "$mnt" >/dev/null 2>&1
          then
            mounted=1
          fi

          usage=0
          over=0
          free_bytes=0
          total_bytes=0
          if [ "$mounted" = 1 ]; then
            usage="$(df --output=pcent "$mnt" | tail -n1 | tr -dc '0-9')"
            free_bytes="$(df -B1 --output=avail "$mnt" | tail -n1 | tr -dc '0-9')"
            total_bytes="$(df -B1 --output=size "$mnt" | tail -n1 | tr -dc '0-9')"
            if [ "''${usage:-0}" -ge "$threshold" ] 2>/dev/null; then
              over=1
            fi
          fi

          mkdir -p "/var/lib/prometheus-node-exporter/textfile_collectors"
          cat > "$TMP" <<METRICS
          # HELP pool_mounted 1 if the mirrored HDD pool is mounted, 0 otherwise
          # TYPE pool_mounted gauge
          pool_mounted ''${mounted}
          # HELP pool_usage_percent Pool filesystem usage percentage (0-100)
          # TYPE pool_usage_percent gauge
          pool_usage_percent ''${usage}
          # HELP pool_usage_over_threshold 1 if usage >= 85%
          # TYPE pool_usage_over_threshold gauge
          pool_usage_over_threshold ''${over}
          # HELP pool_free_bytes Free bytes on the pool filesystem
          # TYPE pool_free_bytes gauge
          pool_free_bytes ''${free_bytes}
          # HELP pool_total_bytes Total bytes on the pool filesystem
          # TYPE pool_total_bytes gauge
          pool_total_bytes ''${total_bytes}
          METRICS
          mv "$TMP" "$OUT"
        '';
      };

      # Fail-loud guard for the pool safety net: mount presence, raid1 mirror
      # health (a single dropped member keeps serving but halves redundancy),
      # and freshness of the received NVMe backups on both targets. A silently
      # broken send must alert, not linger as a phantom backup.
      "btrfs-verify-pool-backups" = {
        description = "Verify pool mount, mirror health, and backup freshness";
        inherit onFailure;
        path = [
          pkgs.btrfs-progs
          pkgs.util-linux
          pkgs.systemd
          pkgs.coreutils
          pkgs.findutils
          pkgs.gnugrep
          # gawk is REQUIRED by the mirror-health check below. Without it the
          # `if btrfs device stats | awk …` condition evaluates false on
          # "command not found" (pipefail inside `if` is non-fatal) and the
          # check silently passes — a phantom green observed live 2026-08-18
          # ("awk: command not found" in the unit journal while the unit
          # reported the device-stats branch as clean).
          pkgs.gawk
        ];
        serviceConfig = lib.mkMerge [
          (harden {
            PrivateDevices = false; # btrfs ioctls go through the mount path
            ProtectSystem = "true";
          })
          { Type = "oneshot"; }
        ];
        script = ''
          set -euo pipefail
          MAX_AGE_DAYS=3
          # 2-day early-warning boundary: one storm-eaten nightly send must
          # surface a full day BEFORE the 3-day gate can FAIL (2026-09-17 §f.5:
          # the single FAIL tier was too late to act on; 2026-09-19/20 both
          # root sends were guard-stopped mid-send while the gate stayed green).
          WARN_AGE_DAYS=2

          findmnt -n /mnt/pool >/dev/null || { echo "FAIL: /mnt/pool is not mounted"; exit 1; }

          if btrfs device stats /mnt/pool | awk '$NF+0 > 0 {found=1} END {exit !found}'; then
            echo "FAIL: btrfs device stats report errors on the pool:"
            btrfs device stats /mnt/pool
            exit 1
          fi

          # Freshness is checked PER PREFIX: receive names are
          # <subvol>.YYYYMMDDTHHMM, and @home-hermes.* sorts AFTER @.* — a
          # plain `sort | tail -1` over the whole dir judged only the
          # lexically-last subvolume and stayed green while the other's sends
          # died (fixed with the 2026-09-15 hermes-subvol migration).
          check_freshness() {
            local dir=$1 prefix=$2 fatal=$3
            local latest name datestr snap_epoch age_days
            latest=$(find "$dir" -maxdepth 1 -mindepth 1 -type d -name "$prefix.*" 2>/dev/null | sort | tail -1) || true
            if [ -z "$latest" ]; then
              if [ "$fatal" = "yes" ]; then
                echo "FAIL: no received backups for prefix '$prefix' in $dir"
                exit 1
              fi
              echo "WARN: no received backups for prefix '$prefix' in $dir"
              return
            fi
            # Received subvols keep the snapshot name; parse the date from
            # the NAME (see btrfs-verify-snapshots for why stat mtime lies).
            name=$(basename "$latest")
            datestr="''${name##*.}"
            datestr="''${datestr%%T*}"
            if [ ''${#datestr} -ne 8 ]; then
              echo "FAIL: could not parse date from backup name: $name"
              exit 1
            fi
            snap_epoch=$(date -d "''${datestr:0:4}-''${datestr:4:2}-''${datestr:6:2}" +%s)
            age_days=$(( ($(date +%s) - snap_epoch) / 86400 ))
            if [ "$age_days" -gt "$MAX_AGE_DAYS" ]; then
              if [ "$fatal" = "yes" ]; then
                echo "FAIL: prefix '$prefix' in $dir: newest backup is $age_days days old (threshold: $MAX_AGE_DAYS)"
                exit 1
              fi
              echo "WARN: prefix '$prefix' in $dir: newest backup is $age_days days old"
              return
            fi
            if [ "$age_days" -ge "$WARN_AGE_DAYS" ]; then
              echo "WARN: prefix '$prefix' in $dir: newest backup is $age_days day(s) old (past the ''${WARN_AGE_DAYS}d early-warning boundary; the ''${MAX_AGE_DAYS}d gate FAILs if tonight's send does not land)"
              return
            fi
            echo "OK: $dir prefix '$prefix' newest backup is $age_days day(s) old"
          }

          # @home-hermes receives are only EXPECTED once the host actually
          # mounts the subvolume — pre-migration generations must stay green.
          # Probe the mount UNIT, never the mountpoint: harden{}'s
          # ProtectHome=true hides /home from this unit's namespace, so a
          # findmnt probe here always fails and the gate silently skips
          # (phantom green live 2026-09-17 00:46 — zero hermes receives,
          # check passed).
          hermes_expected=no
          if systemctl is-active --quiet home-hermes.mount; then
            hermes_expected=yes
          fi

          check_freshness /mnt/pool/backups/root "@" yes
          if [ "$hermes_expected" = "yes" ]; then
            check_freshness /mnt/pool/backups/root "@home-hermes" yes
          fi

          # ~/projects subvol receives (2026-10-28 plan): only expected once
          # the host actually mounts the subvolume — pre-migration
          # generations must stay green (hermes precedent). Mount-UNIT probe,
          # never findmnt under harden{}'s ProtectHome. Receive prefix is
          # btrbk basename-form `projects` (hot/forgejo → `forgejo` precedent).
          if systemctl is-active --quiet home-lars-projects.mount; then
            check_freshness /mnt/pool/backups/projects-subvol "projects" yes
          fi
          # /data stays WARN-only while the /data EIO corruption stance holds
          # (docs/todo/storage.md): btrbk-data has not completed a receive since
          # 2026-08-20, so a hard FAIL here exit-4'd EVERY activation that
          # touched this unit file (2026-09-08/09: two un-anchored
          # generations, reboot-revert hazard). The gap stays visible via
          # btrbk-data OnFailure, backup-coordination, and Gatus
          # backup_all_healthy. Restore hard-FAIL after the corruption repair.
          check_freshness /mnt/pool/backups/data "data" no
        '';
      };

      "btrfs-verify-snapshots" = {
        description = "Verify BTRFS snapshot freshness";
        inherit onFailure;
        path = [
          pkgs.coreutils
          pkgs.findutils
          pkgs.util-linux
          pkgs.gnugrep
        ];
        serviceConfig = lib.mkMerge [
          (harden { })
          {
            Type = "oneshot";
            ProtectSystem = "true";
            ReadWritePaths = [ ];
          }
        ];
        script = ''
          set -euo pipefail
          # MAX_AGE_DAYS gates the NEWEST snapshot only — a freshness alarm
          # (did nightly btrbk stop taking snapshots?), NOT a retention check.
          # Older snapshots in the same dir are retention-owned and
          # calendar-anchored (btrbk `3d`: days start 00:00; was `3d 1w` with
          # a 14d weekly tail until 2026-10-08): a snapshot a few days old
          # is retention-owned, not evidence of a stalled schedule. The
          # doctrine lives in docs/agents/storage.md (snapshot-pinning +
          # retention reconciliation, live-verified 2026-09-25); this unit
          # alarms only when the NEWEST snapshot exceeds the freshness
          # threshold.
          MAX_AGE_DAYS=3

          SNAP_DIR="/mnt/btrfs-root/.snapshots"
          if [ ! -d "$SNAP_DIR" ]; then
            echo "WARNING: No snapshots directory ($SNAP_DIR)"
            exit 1
          fi

          LATEST=$(find "$SNAP_DIR" -maxdepth 1 -mindepth 1 -type d -name '@.*' | sort | tail -1) || true || true
          if [ -z "$LATEST" ]; then
            echo "WARNING: No root snapshots found"
            exit 1
          fi

          # Parse the snapshot creation date from the NAME, not from stat.
          # BTRFS snapshots inherit the source subvolume's root directory mtime,
          # so stat -c %Y returns the SOURCE mtime (e.g. Jun 26 when the root
          # dir was last changed), not when the snapshot was taken. This caused
          # false "24 days old" alerts despite daily snapshots being fresh.
          # btrbk names snapshots as @.YYYYMMDDTHHMM.
          SNAP_NAME=$(basename "$LATEST")
          SNAP_DATESTR="''${SNAP_NAME#@.}"
          SNAP_DATESTR="''${SNAP_DATESTR%%T*}"
          if [ ''${#SNAP_DATESTR} -ne 8 ]; then
            echo "WARNING: Could not parse date from snapshot name: $SNAP_NAME"
            exit 1
          fi
          SNAP_EPOCH=$(date -d "''${SNAP_DATESTR:0:4}-''${SNAP_DATESTR:4:2}-''${SNAP_DATESTR:6:2}" +%s)
          NOW_EPOCH=$(date +%s)
          AGE_DAYS=$(( (NOW_EPOCH - SNAP_EPOCH) / 86400 ))

          if [ "$AGE_DAYS" -gt "$MAX_AGE_DAYS" ]; then
            echo "WARNING: Root snapshot is $AGE_DAYS days old (threshold: $MAX_AGE_DAYS)"
            exit 1
          fi

          echo "OK: Root snapshot is $AGE_DAYS day(s) old"

          # @home-hermes (hermes state subvolume, 2026-09-15): its snapshots
          # live in the same SNAP_DIR but never match the '@.*' glob above.
          # Check it only while the host actually mounts the subvolume, so
          # pre-migration generations stay green. Probe the mount UNIT,
          # never the mountpoint: harden{}'s ProtectHome=true hides /home
          # from this unit's namespace, so a findmnt probe here always
          # fails and the gate silently skips (the phantom-green class the
          # sibling btrfs-verify-pool-backups leg hit live 2026-09-17; this
          # leg carried the blind probe until the 2026-10-01 fleet sweep).
          if systemctl is-active --quiet home-hermes.mount; then
            H_LATEST=$(find "$SNAP_DIR" -maxdepth 1 -mindepth 1 -type d -name '@home-hermes.*' | sort | tail -1) || true || true
            if [ -z "$H_LATEST" ]; then
              echo "WARNING: No @home-hermes snapshots found while the subvolume is mounted"
              exit 1
            fi
            H_NAME=$(basename "$H_LATEST")
            H_DATESTR="''${H_NAME#@home-hermes.}"
            H_DATESTR="''${H_DATESTR%%T*}"
            if [ ''${#H_DATESTR} -ne 8 ]; then
              echo "WARNING: Could not parse date from snapshot name: $H_NAME"
              exit 1
            fi
            H_EPOCH=$(date -d "''${H_DATESTR:0:4}-''${H_DATESTR:4:2}-''${H_DATESTR:6:2}" +%s)
            H_AGE=$(( ($(date +%s) - H_EPOCH) / 86400 ))
            if [ "$H_AGE" -gt "$MAX_AGE_DAYS" ]; then
              echo "WARNING: @home-hermes snapshot is $H_AGE days old (threshold: $MAX_AGE_DAYS)"
              exit 1
            fi
            echo "OK: @home-hermes snapshot is $H_AGE day(s) old"
          fi

          # ~/projects subvol local snapshots (2026-10-28): live in the
          # SAMSUNG toplevel snapshot dir (/mnt/hot/.snapshots, NOT
          # /mnt/btrfs-root/.snapshots), basename-form names
          # projects.YYYYMMDDTHHMM. Checked only while the mount is active
          # (hermes pattern; mount-UNIT probe — harden{}'s ProtectHome hides
          # /home from findmnt).
          if systemctl is-active --quiet home-lars-projects.mount; then
            P_LATEST=$(find /mnt/hot/.snapshots -maxdepth 1 -mindepth 1 -type d -name 'projects.*' | sort | tail -1) || true
            if [ -z "$P_LATEST" ]; then
              echo "WARNING: No projects-subvol snapshots found while the subvolume is mounted"
              exit 1
            fi
            P_NAME=$(basename "$P_LATEST")
            P_DATESTR="''${P_NAME#projects.}"
            P_DATESTR="''${P_DATESTR%%T*}"
            if [ ''${#P_DATESTR} -ne 8 ]; then
              echo "WARNING: Could not parse date from projects snapshot name: $P_NAME"
              exit 1
            fi
            P_EPOCH=$(date -d "''${P_DATESTR:0:4}-''${P_DATESTR:4:2}-''${P_DATESTR:6:2}" +%s)
            P_AGE=$(( ($(date +%s) - P_EPOCH) / 86400 ))
            if [ "$P_AGE" -gt "$MAX_AGE_DAYS" ]; then
              echo "WARNING: projects subvol snapshot is $P_AGE days old (threshold: $MAX_AGE_DAYS)"
              exit 1
            fi
            echo "OK: projects subvol snapshot is $P_AGE day(s) old"
          fi
        '';
      };
    };

    # nixpkgs sets Persistent=true on the scrub template timer; a boot after
    # a missed weekly window catch-up-fires EVERY scrub instance at once
    # (2026-09-29 09:56 post-freeze boot: all three running 24s in — the
    # freeze-6/8 amplifier class). Missed windows now simply wait for the
    # next weekly slot: coverage staleness stays Gatus-visible via
    # btrfs-health, the honest signal vs a boot-time IO bomb. Instance
    # serialization (root -> data -> pool) lives in the services block
    # above as asDropin After= chains.
    timers."btrfs-scrub@".timerConfig.Persistent = lib.mkForce false;

    timers."btrfs-verify-snapshots" = {
      description = "Verify BTRFS snapshot freshness daily";
      timerConfig = {
        OnCalendar = "daily";
        Persistent = true;
        RandomizedDelaySec = "1h";
      };
      wantedBy = [ "timers.target" ];
    };

    timers.projects-subvol-backup-metrics = lib.mkIf projectsSubvolArmed {
      description = "Periodic projects subvol backup freshness collection";
      wantedBy = [ "timers.target" ];
      timerConfig = {
        OnCalendar = "*-*-* *:00/5:00";
        Persistent = true;
      };
    };

    timers.pool-metrics = {
      description = "Collect mirrored pool metrics every 5 minutes";
      wantedBy = [ "timers.target" ];
      timerConfig = {
        OnBootSec = "2min";
        OnUnitActiveSec = "5min";
        Persistent = true;
      };
    };

    timers."btrfs-verify-pool-backups" = {
      description = "Verify pool safety net daily";
      timerConfig = {
        OnCalendar = "daily";
        Persistent = true;
        RandomizedDelaySec = "1h";
      };
      wantedBy = [ "timers.target" ];
    };

    # 23:50 = after all three btrbk windows (23:00/23:30/23:45). The service's
    # After= ordering additionally holds the start while any btrbk run is still
    # active (e.g. a 24h seed), so clean never races a live receive.
    timers.btrbk-pool-clean = {
      description = "Nightly btrbk clean (garbled-receive GC) after all btrbk runs";
      wantedBy = [ "timers.target" ];
      timerConfig = {
        OnCalendar = "23:50";
        Persistent = true;
        AccuracySec = "5min";
      };
    };

    # 2026-11-28: the root snapshot + pool send had one slot a night, and
    # the admission gate refused it eight nights in a row (storms and guard
    # trips cluster on the 23:00 maintenance pile-up). A refusal is a clean
    # skip, so nothing retried until the next 23:00. Since 2026-11-29 every
    # leg in btrbkCatchupLegs gets a catch-up timer (generated at the end of
    # this block) that offers the same service once an hour: the freshness
    # leg (ExecCondition leg 1) turns an offer into a no-op once the night
    # is served and stands down while the unit's last run failed, and the
    # admission gate (leg 2) still decides every run. 00..22 keeps the
    # offers out of the nightly btrbk cluster (23:00-23:50 and pool-clean's
    # After= hold); Persistent=false keeps a boot from replaying a missed
    # hourly elapse; OnBootSec=10min offers an unserved night about ten
    # minutes after a boot instead of at the next wall-clock hour (pool,
    # 2026-12-01: 51 minutes after the 03:54 boot). The minutes are
    # staggered (15, 25, 45) so the legs rarely stream together.

    # Root-space floor sweep (10-02 outage class): 5-min cadence keeps the
    # >90% -> prune latency far below the growth rates that produced two
    # 100% events in 24h; below threshold a run is a df parse + a metrics
    # write. systemd never double-starts the oneshot while active, so a
    # long prune simply consumes the cadence.
    timers.root-prune-guard = {
      description = "Check root usage every 5 minutes; prune above 90%";
      wantedBy = [ "timers.target" ];
      timerConfig = {
        OnBootSec = "2min";
        OnUnitActiveSec = "5min";
        Persistent = true;
      };
    };
  };

  # The btrbk catch-up timers (btrbkCatchupLegs) arrive through imports so the
  # module system merges them into the systemd.timers set above. They used to
  # be appended as `systemd = { ... } // { timers = ...; }`, and a plain //
  # REPLACES the whole left-hand timers set: on 2026-11-29 that dropped eight
  # timers (root-prune-guard, btrbk-pool-clean, the scrub Persistent=false
  # pin, ...), the deploy restarted the scrub timers, the catch-up scrubs
  # stacked and the box panicked (freeze #67). The assertion at the end of
  # this file pins the set.
  imports = [
    { systemd.timers = builtins.listToAttrs (map btrbkCatchupTimer btrbkArmedCatchupLegs); }
  ];

  # Integration-registry entry (2026-10-28): backup-freshness check for the
  # projects subvol btrbk leg. Layer none (no vHost — not a web service).
  # No `backup` row: the btrbk leg's freshness is covered by the metric
  # check below + the per-prefix verify legs (backup rows are for
  # file-pattern backup legs like the forgejo dump zips).
  services.integration = lib.optionalAttrs (options ? services.integration) {
    projects-subvol = {
      enable = projectsSubvolArmed;
      vHost.layer = "none";
      monitored = true;
      checks = [
        {
          # Nightly subvol backup leg (btrbk-projects): fail-closed — absence
          # of fresh=1 (never ran / scrape error) is RED by design.
          name = "Projects Subvol Backup (nightly)";
          group = "Storage";
          url = "http://localhost:${toString config.services.prometheus.exporters.node.port}/metrics";
          interval = "5m";
          conditions = [
            "[STATUS] == 200"
            "[BODY] == pat(*\nprojects_subvol_backup_scrape_errors 0*)"
            "[BODY] == pat(*\nprojects_subvol_backup_fresh 1*)"
          ];
          alert = "Projects subvol backup leg stale: no received subvol pool-side within 36h — journalctl -u btrbk-projects (send failure, pool absent, or first seed still pending post-cutover).";
        }
      ];
    };
  };

  # Eval-time pins for the ~/projects Samsung subvolume (2026-10-28 plan).
  # The disko-row presence cross-guard (hot-user-caches pattern): the subvol
  # is created out-of-band by scripts/migrate-projects-subvol.sh, so the
  # disko declaration is the ONLY re-provision parity — drift here means a
  # re-provisioned Samsung silently loses the mount target. The
  # writer-gating pin (RequiresMountsFor sweep) is asserted alongside once
  # the sweep lands (see projectsWriters below).
  assertions =
    lib.optionals projectsSubvolArmed (
      [
        {
          assertion =
            (import ../../../disko/samsung-tlc.nix)
            .disko.devices.disk.samsung-tlc.content.partitions.main.content.subvolumes
              ? "/users/lars/projects";
          message = "snapshots.nix projectsHomeMount: /users/lars/projects is not declared in disko/samsung-tlc.nix — a re-provisioned Samsung would not recreate the subvol and the mount fails at boot";
        }
      ]
      ++ (map (unit: {
        assertion =
          (config.systemd.services ? "${unit}")
          -> (builtins.any (m: lib.hasPrefix "/home/${primaryUser}/projects" m) (
            config.systemd.services."${unit}".unitConfig.RequiresMountsFor or [ ]
          ));
        message = "unit ${unit} writes under ~/projects but lacks RequiresMountsFor=/home/${primaryUser}/projects — a detached Samsung would shadow-write the stale @ copy (split-brain, the 2026-10-28 plan D6)";
      }) projectsWriters)
    )
    ++ [
      {
        assertion = builtins.all (
          u: !(config.systemd.services ? ${u}) || lib.hasInfix "btrbk-admission" (unitExecConditions u)
        ) btrbkSendUnits;
        message = ''
          snapshots.nix: a btrbk send unit lost its PSI/memory admission gate
          (ExecCondition via btrbkAdmission). A storm-timed nightly send is the
          ungated-churn freeze class this wiring exists for; re-add
            ExecCondition = "${btrbkAdmission}/bin/btrbk-admission --name <unit>";
          or extend the exception list here WITH the reason.
        '';
      }
    ]
    ++ (map (
      leg:
      let
        unit = "btrbk-${leg.instance}";
        conditions = lib.toList (config.systemd.services.${unit}.serviceConfig.ExecCondition or "");
      in
      {
        assertion =
          builtins.length conditions == 2
          && lib.hasInfix "btrbk-freshness" (builtins.elemAt conditions 0)
          && lib.hasInfix "--name ${unit} " (builtins.elemAt conditions 0)
          && lib.hasInfix "btrbk-admission --name ${unit}" (builtins.elemAt conditions 1);
        message = ''
          snapshots.nix: ${unit}.service must run exactly two ExecCondition legs in this order:
          btrbk-freshness --name ${unit} (is the nightly slot served?), then
          btrbk-admission --name ${unit}. Without the freshness leg every catch-up
          offer makes another snapshot (each one pins extents for two days) and
          a failed run is retried hourly; without the admission leg a storm-timed
          send is the ungated-churn freeze class.
        '';
      }
    ) btrbkArmedCatchupLegs)
    ++ (map (
      leg:
      let
        unit = "btrbk-${leg.instance}";
        timer = "${unit}-catchup";
      in
      {
        assertion =
          (config.systemd.timers ? ${timer})
          && (config.systemd.timers.${timer}.timerConfig.Unit or null == "${unit}.service")
          && builtins.elem "timers.target" (config.systemd.timers.${timer}.wantedBy or [ ])
          && lib.hasInfix "OnBootSec=10min" config.systemd.units."${timer}.timer".text;
        message = ''
          snapshots.nix: ${unit}-catchup.timer must exist, trigger ${unit}.service and be
          wanted by timers.target. Without it a refused nightly slot is not retried
          until the next night (root: the 2026-11-20..27 eight-night starvation;
          projects: 13 days stale on 2026-11-29). It must also render OnBootSec=10min:
          without the boot-settled offer an unserved night waits for the next
          wall-clock hour after a boot (pool: 51 min on 2026-12-01, the 04:10
          Backup Freshness alert).
        '';
      }
    ) btrbkArmedCatchupLegs)
    ++ [
      (
        let
          # Every timer the systemd block above declares by hand. A timer added
          # there must be listed here too: this list is the proof that the
          # merge kept it.
          declaredTimers = [
            "btrfs-scrub@"
            "rust-cache-projects-links"
            "btrfs-verify-snapshots"
            "btrfs-verify-pool-backups"
            "pool-metrics"
            "btrbk-pool-clean"
            "root-prune-guard"
          ]
          ++ lib.optional projectsSubvolArmed "projects-subvol-backup-metrics";
          missingTimers = lib.filter (name: !(config.systemd.timers ? ${name})) declaredTimers;
        in
        {
          assertion = missingTimers == [ ];
          message = ''
            snapshots.nix: timers this module declares are missing from the evaluated
            systemd.timers: ${lib.concatStringsSep ", " missingTimers}. On 2026-11-29 a
            shallow merge at the end of the systemd block dropped
            root-prune-guard, btrbk-pool-clean and the scrub timer's
            Persistent=false pin in one deploy, and the catch-up scrubs that
            unleashed panicked the box (freeze #67). Never merge the generated
            catch-up timers into the set with //.
          '';
        }
      )
      {
        assertion = config.systemd.timers."btrfs-scrub@".timerConfig.Persistent == false;
        message = ''
          snapshots.nix: the scrub timer must stay Persistent=false. A Persistent timer
          that gets restarted catches up at once, and a deploy restarts it whenever
          its unit changes: on 2026-11-29 13:45:54 that started four scrubs in one
          second and the box panicked at 14:16:52 (freeze #67). A missed weekly
          window waits for the next one; the staleness stays Gatus-visible.
        '';
      }
    ];
}
