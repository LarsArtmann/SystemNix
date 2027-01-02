# Runbook: docs/services/monitor365.md
# Monitor365: thin SystemNix wrapper around upstream NixOS modules.
#
# Heavy lifting (TOML generation, systemd services, hardening, collector
# schema, bootstrap/SSO) is in the monitor365 flake:
#   nix/module.nix         → services.monitor365 (unified agent with IPC)
#   nix/server-module.nix  → services.monitor365-server (control plane)
#
# This file only adds SystemNix-specific defaults: port wiring, sops
# secret wiring, runtime deps, and pocket-id SSO integration.
#
# ── Unified Agent Architecture ──────────────────────────────
# A single agent instance runs on each monitored machine:
#
#   services.monitor365 (system service, survives logout)
#      - Dedicated 'monitor365' system user with linger
#      - Headless collectors: network, process, system_info, battery, etc.
#      - Desktop collectors: screenshots, camera, keystrokes, etc.
#        Display env discovered from active sessions via the graphical helper;
#        skip gracefully if no session
#      - IPC socket at /run/monitor365/agent.sock for graphical helper
#      - Auth via LoadCredential (reads sops secret as root)
#      - graphicalUsers: login users granted IPC group access
#
# Both collectors sync to the local server as one device.
#
# ── Auth Model ──────────────────────────────────────────────
# The server bootstrap generates (or reads from sops) ONE tenant-level
# API key.  This key is shared by all agents in the tenant — it proves
# tenant membership, not device identity.  Per-device identity is
# established via hardware fingerprint headers (x-device-fingerprint,
# x-hardware-fingerprint, x-host-id) sent alongside the API key.
#
# The same sops secret value (cloud_auth_token) is materialised with
# different owners (desktop user vs monitor365-server system user) because
# sops-nix grants file ownership per entry.
#
# In a multi-machine deployment each machine would have its own sops
# file but with the same tenant key value.  If a machine is compromised
# the admin rotates the key in sops and redeploys.
{ inputs, ... }: {
  flake.nixosModules.monitor365 =
    {
      config,
      options,
      pkgs,
      lib,
      ...
    }:
    let
      inherit (config.users) primaryUser;
      inherit (import ../../../lib/default.nix lib)
        ports
        ioTier
        harden
        serviceOneshotDefaults
        onFailure
        ;
      domain = config.networking.domain;

      # Agent event buffer lives on the mirrored HDD pool (subvol reserved at
      # the 2026-08-16 pool bring-up, populated 2026-08-18 by
      # data-to-pool-migration.service) instead of the NVMe /data partition.
      # The buffer can grow to 30 GiB (max_size_mb). /mnt/pool mounts nofail;
      # a detached DAS fails the agent loudly via RequiresMountsFor instead of
      # contaminating the root filesystem — acceptable for a non-critical
      # monitoring service.
      # NOTE: the migrated files carry the stale uid 966:956 of the
      # monitor365 user from before the service was disabled. Re-enabling
      # requires re-chowning this tree if the recreated user gets a different
      # uid.
      agentStoragePath = "/mnt/pool/services/monitor365";

      # Off-NVMe interim DB backup copy (2026-10-27 storage-crisis plan S5):
      # the ONLY copy of the monitor365 DuckDB outside the QLC NVMe was a
      # 5d-stale T04 pool archive — until the S8 hot-tier migration lands,
      # this nightly copy is the disaster leg (NVMe loss = live DB + local
      # backups gone; this file survives). Same subvol as the agent buffer,
      # own subdir, service-user-owned.
      poolBackupDir = "${agentStoragePath}/backups";

      # Long-term Parquet event archives on the HDD pool (2026-11-21, owner
      # directive: mic monitoring live + "store the audio on the HDD pool").
      # Upstream's hourly cleanup task archives every event older than
      # ARCHIVAL_CUTOFF_DAYS (90, hardcoded constants in crates/server) to
      # `<parent-of-DB>/archives/events_<ts>.parquet` — payload column
      # included, so audio bytes (mic_monitor snippets + audio_stream
      # captures ride events as μ-law base64) survive archival. Without this
      # dir that path is on the QLC root; the server unit BindPaths-redirects
      # it here (see the archives block below). Same pool subvol as the
      # buffer + backups: one snapshot set (per-service subvolume doctrine),
      # and Parquet files are immutable once written, so btrbk-pool churn
      # stays near zero.
      poolArchivesDir = "${agentStoragePath}/archives";

      # Event retention (2026-10-23): the server ingested ~5.3M events/day
      # (597M backlog era average) with NO upstream retention — the DuckDB
      # hit 25.1 GB. DELETE-by-age runs nightly inside the quiesced backup
      # window; VACUUM (file rewrite — DuckDB never truncates after deletes)
      # runs weekly, stamp-gated + disk-headroom-guarded. Raise/lower the
      # window here; 90d balances dashboard history vs DB size (~2-6 GB
      # steady-state at post-cut collection rates).
      # CONFIRMED 90d hot window (2026-11-20, task 000001a1f6b5): chosen
      # under the owner's "go fix it" delegation, LIVE in production since
      # the 2026-11-12 03:13 converged fire (34.4M rows deleted, DB at floor,
      # ~1.4M rows remaining), ratified without owner objection through
      # 8 nights of fires. The window remains a one-line change here —
      # older nights' exports on the HDD pool are the only recovery path
      # for anything already deleted.
      # RAISED to 100d 2026-11-21 (mic-audio session): upstream archives
      # events to Parquet at age >= ARCHIVAL_CUTOFF_DAYS (90) on an HOURLY
      # cadence — with the delete at the same 90d, a down/archiving-failed
      # server lets the 03:00 retention DELETE win the race and events
      # (incl. audio payloads) skip the pool archive forever. 100d gives
      # the hourly task a ~240-attempt grace window per event before its
      # deletion. Net retention semantics IMPROVE: nothing leaves the
      # DuckDB without passing through the Parquet archive first.
      retentionDays = 100;
      vacuumIntervalSeconds = 604800; # 7 days
      vacuumHeadroomBytes = 5368709120; # 5 GiB free required on top of DB size

      # Graphical helper screenshot storage on the HDD pool: the helper
      # persists every full-res original and never deletes them (51 GB in
      # 34 days on the NVMe root under /home, inside the offsite-Borg path).
      # Lives on its own pool subvolume; loose originals are packed daily by
      # monitor365-helper-tier into per-day zstd archives.
      helperStoragePath = "/mnt/pool/services/monitor365-helper";

      systemAgentCfg = config.services.monitor365;
      serverCfg = config.services.monitor365-server;

      # The Pocket ID identity monitor365 matches SSO logins against (email
      # ONLY — no JIT provisioning, runbook docs/services/monitor365.md).
      # Must equal the Pocket ID account email; if that ever changes,
      # update this line.
      ssoAdminEmail = "lars@larsartmann.cloud";

      # Runtime deps — CLI tools for system + desktop collectors.
      # Wired into the systemd service PATH by the upstream module.
      # X11 tools (xdotool, xprintidle, scrot, wmctrl) are kept for upstream
      # compatibility but are non-functional on niri (Wayland-only).
      # Wayland equivalents (grim, slurp, wtype) are provided for the
      # screenshot/keyboard collectors once upstream supports them.
      runtimeDeps = [
        pkgs.procps
        pkgs.util-linux
        pkgs.coreutils
        pkgs.lm_sensors
        pkgs.networkmanager
        # hardware_identity mac_permanent collector: ethtool -P reads the
        # etched NIC address (stable under Wi-Fi MAC randomization)
        pkgs.ethtool
        pkgs.bluez
        # X11 (legacy — evo-x2 runs Wayland-only niri)
        pkgs.xdotool
        pkgs.xprintidle
        pkgs.scrot
        pkgs.wmctrl
        # Wayland (functional on niri)
        pkgs.grim
        pkgs.slurp
        pkgs.wtype
        # mic_monitor + audio_stream collectors (2026-11-21): PactlBackend
        # polls `pactl list source-outputs/sources`, audio_stream captures
        # via `parecord` — both against the displayUser's pipewire-pulse
        # socket (XDG_RUNTIME_DIR from display discovery). The client
        # binaries ship with the pulseaudio package (daemon never runs;
        # PATH presence only). Missing binary = probe-once WARN +
        # collector disabled, so this dep is what makes the mic collectors
        # live.
        pkgs.pulseaudio
      ];

      # RETIRED 2026-10-27: monitor365-schema-migrate (ALTER tenants.version +
      # UPDATE max_events_per_day = 1B on every boot).
      # - tenants.version: current upstream ships migration 062
      #   (062_add_version_columns.sql, ADD COLUMN IF NOT EXISTS) — the
      #   out-of-band ALTER is redundant against any DB the pinned+later
      #   upstream touches.
      # - max_events_per_day = 1B: upstream NEVER resets limits of existing
      #   tenants at boot (source-verified 2026-10-27: the existing-tenant
      #   bootstrap path only re-syncs the API key; no startup code writes
      #   max_events_per_day). The "server re-syncs upstream default on
      #   bootstrap" premise was stale. The declarative replacement is the
      #   MONITOR365_SERVER__BOOTSTRAP__MAX_EVENTS_PER_DAY env below, which
      #   covers the fresh-DB/restore case; once the monitor365 flake input
      #   is bumped past 2026-10-27, migrate to the upstream module options
      #   (services.monitor365-server.bootstrap.maxEventsPerDay/maxDevices).

      # Heal DuckDB before the server starts: remove a stale WAL from an
      # unclean shutdown (DuckDB checkpoints + deletes the WAL on graceful
      # exit, so a present WAL always means a crash) and restore the main DB
      # from the newest nightly backup if it is missing or empty.
      duckdbHealScript = pkgs.writeShellApplication {
        name = "monitor365-duckdb-heal";
        runtimeInputs = [
          pkgs.coreutils
          pkgs.findutils
        ];
        text = ''
          DB_DIR="${serverCfg.stateDir}"
          WAL="$DB_DIR/monitor365.duckdb.wal"
          MAIN_DB="$DB_DIR/monitor365.duckdb"

          if [ -f "$WAL" ]; then
            echo "monitor365-duckdb-heal: WAL from unclean shutdown found, removing to prevent replay crash"
            rm -f "$WAL"
          fi

          # If the main DB is missing or empty, restore from the most
          # recent nightly backup before the server starts.
          if [ ! -f "$MAIN_DB" ] || [ ! -s "$MAIN_DB" ]; then
            LATEST_BACKUP="$(
              find "$DB_DIR" -maxdepth 1 -name '*.backup_*.db' -printf '%T@\t%p\n' 2>/dev/null \
                | sort -rn | cut -f2- | head -1 || true
            )"
            if [ -n "$LATEST_BACKUP" ]; then
              echo "monitor365-duckdb-heal: main DB missing/empty, restoring from backup: $LATEST_BACKUP"
              cp "$LATEST_BACKUP" "$MAIN_DB"
            else
              echo "monitor365-duckdb-heal: main DB missing/empty, no backup found — server will create fresh DB"
            fi
          fi
        '';
      };

      # Additive schema heal — the migration upstream never wrote. Upstream
      # runs `crates/db/src/schema.sql` with CREATE TABLE IF NOT EXISTS on
      # every start, which never alters an existing table, and its embedded
      # DuckDB migration set stops at 028 with no ALTER for the `version`
      # columns. A DB restored from a backup older than those columns stays
      # permanently version-less: `get_user_by_email`'s
      # `COALESCE(users.version, 0)` stops binding and the SSO callback maps
      # that DB error to "Unauthorized: SSO user not found" (live
      # 2026-10-29, and the reason the identity heal alone could not fix it —
      # its own create-admin pre-check reads through the same broken
      # projection, so every start attempted an INSERT and hit the unique
      # index). Idempotent ADD COLUMN IF NOT EXISTS plus a post-condition
      # probe of the exact production projection. Fail-OPEN, like the
      # identity heal below.
      schemaHealScript = pkgs.writeShellApplication {
        name = "monitor365-heal-schema";
        runtimeInputs = [
          pkgs.coreutils
          pkgs.duckdb
        ];
        # Repo-file-backed so checks.monitor365-heal-schema-selftest executes
        # the SAME text the ExecStartPre runs — the NOT NULL-on-ADD-COLUMN
        # parser error was caught by that fixture, not by review.
        text = builtins.readFile ../../../scripts/monitor365-heal-schema.sh;
      };

      # Ensure the Pocket ID SSO identity exists in the tenant DB before the
      # server starts (idempotent boot-time heal). Monitor365 matches SSO
      # logins on email ONLY and has NO JIT provisioning: a DB restored from
      # a pre-provisioning backup (or a projection rebuild losing the user
      # row) breaks EVERY SSO login with "Unauthorized: SSO user not found"
      # while agents keep working (live 2026-10-25, again 2026-10-28 — the
      # manual create-admin heal was lost to the Oct-26/27 backup-restore
      # churn). Upstream bootstrap provisions the admin only on a
      # tenant-EMPTY DB (the existing-tenant path re-syncs the API key only
      # — crates/server/src/bootstrap/mod.rs, source-verified 2026-10-28),
      # so this ExecStartPre is the declarative replacement for the manual
      # create-admin runbook step. Runs as the service user BEFORE the
      # server takes the single-writer lock.
      #
      # The classifier itself is repo-file-backed
      # (scripts/monitor365-ensure-sso-identity.sh) so
      # checks.monitor365-sso-identity-selftest executes the SAME text: eval
      # cannot see shell branching, and this branch list is where a real
      # outage hid twice. The identity heal is fail-OPEN — a heal that fails
      # closed takes down collection, realtime and the dashboard to protect
      # one login path, which is strictly worse than the condition it repairs
      # (2026-10-28 22:54 → 01:32: unmatched upstream wording exit-1'd the
      # ExecStartPre, the unit burned its start budget, control plane dark).
      ssoIdentityScript = pkgs.writeShellApplication {
        name = "monitor365-ensure-sso-identity";
        runtimeInputs = [
          pkgs.coreutils
        ];
        # Repo-file-backed, like the retention script above: the fixture
        # (checks.monitor365-sso-identity-selftest) then executes the SAME
        # text the ExecStartPre runs. The admin email arrives as argv[1]
        # from the ExecStartPre line below, so this text keeps no
        # Nix-interpolated state.
        text = builtins.readFile ../../../scripts/monitor365-ensure-sso-identity.sh;
      };

      # Server DB backup, quiesced. Upstream's backup (admin_cmd.rs
      # run_backup) opens the live DuckDB directly, and DuckDB is
      # single-writer-per-file — while the upstream unit orders
      # After+Wants monitor365-server.service, so EVERY fire dies with
      # "Conflicting lock is held" (2026-10-18 01:42 deploy failure).
      # DuckDB has no read-only side door against a writer's lock, so the
      # only consistent export is server-stopped (discordsync-migrate
      # idiom). ~1min dashboard outage at 03:00 / boot catch-up.
      monitor365RetentionScript = pkgs.writeShellApplication {
        name = "monitor365-retention";
        runtimeInputs = [
          pkgs.coreutils
          pkgs.duckdb
        ];
        # Standalone + repo-file-backed so the fixture
        # (checks.monitor365-retention-selftest) executes the SAME text
        # the 03:00 window runs — eval cannot see interpolation or logic
        # bugs in unattended-window scripts.
        text = builtins.readFile ../../../scripts/monitor365-retention.sh;
      };

      monitor365HelperTierScript = pkgs.writeShellApplication {
        name = "monitor365-helper-tier";
        runtimeInputs = [
          pkgs.coreutils
          pkgs.findutils
          pkgs.gnugrep
          pkgs.gnused
          pkgs.diffutils
          pkgs.gnutar
          pkgs.zstd
          pkgs.util-linux
        ];
        # Standalone + repo-file-backed so the fixture
        # (checks.monitor365-helper-tier-selftest) executes the SAME text
        # the 04:47 window runs — eval cannot see interpolation or logic
        # bugs in unattended-window scripts.
        text = builtins.readFile ../../../scripts/monitor365-helper-tier.sh;
      };

      monitor365BackupScript = pkgs.writeShellApplication {
        name = "monitor365-server-backup-quiesced";
        runtimeInputs = [
          pkgs.coreutils
          pkgs.findutils
          pkgs.systemd
          pkgs.duckdb
        ];
        text = ''
          STATE_DIR="${serverCfg.stateDir}"
          SERVER="monitor365-server.service"
          WATCHDOG_TIMER="monitor365-server-watchdog.timer"
          KEEP="${toString serverCfg.backup.keep}"

          cd "$STATE_DIR"

          # Pause the watchdog first: its is-active check auto-STARTS an
          # inactive server, which would re-grab the DuckDB lock mid-backup.
          if ! systemctl stop "$WATCHDOG_TIMER"; then
            echo "monitor365-server-backup: WATCHDOG PAUSE FAILED — refusing to stop the server (backup skipped)"
            exit 1
          fi
          if ! systemctl stop "$SERVER"; then
            echo "monitor365-server-backup: SERVER STOP FAILED — aborting before any DB access; restarting watchdog"
            systemctl start "$WATCHDOG_TIMER" || true
            exit 1
          fi
          restore() {
            systemctl start "$SERVER" \
              || echo "monitor365-server-backup: CRITICAL — server RESTART FAILED; start $SERVER manually"
            systemctl start "$WATCHDOG_TIMER" || true
          }
          trap restore EXIT TERM INT

          # Backup export (2026-10-25 third redesign): upstream's
          # `monitor365-server backup` (DuckDB ATTACH + COPY FROM DATABASE)
          # OOM-aborts on this DB regardless of memory_limit — 1.86 GiB
          # default on 2026-10-25 03:01, then a VALID 6GB limit (5.5 GiB
          # applied, shape-verified) still died "backup copy failed: Failed
          # to commit: failed to pin block" ~3 min in at ~7-8 GB written
          # (first-hand forced fire 2026-10-25 16:12; the Oct 24/25
          # 7-8 GB "backups" are partial corpses of the same class — last
          # FULL export is 2026-10-23). COPY FROM DATABASE pins target
          # blocks until commit and cannot stream a 30 GB DB under any
          # sane cgroup. Replace it with the owner-ratified NVMe-safety
          # pattern: the server is STOPPED (single writer quiesced) and
          # the on-disk file CHECKPOINTed, so a file copy IS a consistent
          # backup. --reflink=always on the same BTRFS subvol makes the
          # copy instant and IO-free (CoW); plain-copy fallback kept for
          # exotic layouts. Same *.backup_*.db naming the prune below and
          # the heal script's restore path already speak.
          # Run as root, NOT via `runuser -u monitor365-server`: the unit's
          # harden preset blocks runuser's setuid under the systemd 261
          # sandbox ("cannot set user id: Operation not permitted", first-fire
          # evidence 2026-10-25 17:13 — CAP_SETUID present and @setuid is
          # inside @system-service, yet still EPERM). Root-run duckdb on the
          # quiesced DB is the pattern the 2026-10-25 out-of-band index
          # rebuild already proved live-safe; the chown net right after
          # returns any WAL/tmp residue to the service user so the next
          # server start stays writable (root-owned files are the hazard).
          duckdb "$STATE_DIR/monitor365.duckdb" \
            -c "SET memory_limit='6GB'; SET threads=2; CHECKPOINT;"
          chown -R monitor365-server:monitor365-server "$STATE_DIR"
          STAMP=$(date -u +%Y%m%dT%H%M%SZ)
          DEST="$STATE_DIR/monitor365.duckdb.backup_$STAMP.db"
          if ! cp --reflink=always "$STATE_DIR/monitor365.duckdb" "$DEST"; then
            echo "monitor365-server-backup: reflink unavailable — falling back to full copy"
            cp "$STATE_DIR/monitor365.duckdb" "$DEST"
          fi
          chown monitor365-server:monitor365-server "$DEST"
          chmod 0600 "$DEST"
          SIZE=$(stat -c '%s' "$DEST")
          echo "monitor365-server-backup: export landed (reflink) $DEST ($SIZE bytes)"

          # Retain only the newest KEEP backups (upstream's ls -t prune,
          # re-expressed with find for the nullglob audit).
          find "$STATE_DIR" -maxdepth 1 -name '*.backup_*.db' -printf '%T@\t%p\n' 2>/dev/null \
            | sort -rn | tail -n +"$((KEEP + 1))" | cut -f2- | xargs -r rm -f

          # ── Event retention (2026-10-23) ─────────────────────────────
          # Runs INSIDE the quiesce window (server stopped = the only
          # single-writer slot), AFTER the export above — the backup just
          # written is the rollback copy for tonight's DELETE. Logic +
          # guards live in scripts/monitor365-retention.sh (fixture-
          # tested); WARN-not-die by design so this EXIT trap still
          # restores the server.
          # RETENTION_COMPACT: ONE-SHOT final compact — the live file holds
          # 1.4M rows but carries internal free blocks from the overnight
          # 34M-row convergence (13G file, cosmetic); the script's
          # .retention-compact-stamp makes it fire exactly once at the first
          # deployed fire, then never again. Follow-up: once the stamp lands
          # (journal "compact done"), remove this env line.
          STATE_DIR="$STATE_DIR" \
          RETENTION_DAYS="${toString retentionDays}" \
          VACUUM_INTERVAL_S="${toString vacuumIntervalSeconds}" \
          VACUUM_HEADROOM_B="${toString vacuumHeadroomBytes}" \
          RETENTION_COMPACT="1" \
          ${lib.getExe monitor365RetentionScript}

          echo "monitor365-server-backup: backup complete, server restored"
        '';
      };
      # Pool-copy concurrency guard (2026-11-21 review fix, task
      # 000001a1f73f): the ordering the dropped `wants` edge used to claim
      # does NOT exist — After= orders only units inside the same
      # transaction, and the 03:25 timer's start job never pulls the
      # backup unit in. This ExecStartPre is the real gate: refuse the
      # copy while monitor365-server-backup is active/activating (racing
      # the quiesced window — export, retention, VACUUM, the one-shot
      # RETENTION_COMPACT mv — would duplicate a torn DB), fail closed on
      # an unreadable state. Repo-file-backed so
      # checks.monitor365-pool-copy-guard-selftest executes the SAME text
      # the ExecStartPre runs.
      poolCopyGuardScript = pkgs.writeShellApplication {
        name = "monitor365-pool-copy-guard";
        runtimeInputs = [ pkgs.systemd ];
        text = builtins.readFile ../../../scripts/monitor365-pool-copy-guard.sh;
      };

    in
    {
      imports = [
        inputs.monitor365.nixosModules.monitor365
        inputs.monitor365.nixosModules.monitor365-server
        inputs.monitor365.nixosModules.monitor365-graphical-helper
      ];

      config = lib.mkMerge [
        # ── Unified agent defaults ────────────────────────────────
        (lib.mkIf systemAgentCfg.enable {
          services.monitor365 = {
            runtimeDeps = lib.mkDefault runtimeDeps;
            graphicalUsers = lib.mkDefault [ primaryUser ];
            # Display discovery: the upstream start script uses pgrep to find
            # the displayUser's compositor (niri), reads DISPLAY/WAYLAND_DISPLAY/
            # XAUTHORITY/etc from /proc/<pid>/environ, and exports them before
            # exec. ProtectProc is relaxed to "default" below so pgrep can see
            # niri's PID. See the detailed comment near the ProtectProc override
            # for the full timing + restart mechanism.
            displayUser = lib.mkDefault primaryUser;

            settings = {
              device = {
                name = lib.mkDefault "${config.networking.hostName}";
                type = lib.mkDefault "server";
              };

              storage = {
                path = lib.mkDefault agentStoragePath;
                encryption = lib.mkDefault true;
                encryption_key_file = lib.mkDefault "${agentStoragePath}/storage_key";
                max_size_mb = lib.mkDefault (30 * 1024);
              };

              logging.level = lib.mkDefault "warn";
              metrics = {
                enabled = lib.mkDefault true;
                bind_address = lib.mkDefault "127.0.0.1:${toString ports.monitor365-metrics}";
              };

              # Agent authenticates via LoadCredential — systemd reads
              # the sops secret as root and provisions it to the service.
              cloud = lib.mkIf serverCfg.enable {
                endpoint = lib.mkDefault "http://localhost:${toString ports.monitor365-server}";
                sync_interval_seconds = lib.mkDefault 60;
                # 2026-10-27 CORRECTION (upstream source-verified): the
                # upstream sync loop NEVER reads cloud.batch_size — uploads
                # are chunked by the cloud client at 5000 events/POST
                # (size_aware_chunks, DEFAULT_MAX_BATCH_SIZE) plus an 8 MB
                # payload cap, 50K events/cycle = ~10 POSTs, regardless of
                # this key. The earlier "50x amplification" mechanism was
                # wrong (the storm's driver was the per-append MAX(sequence)
                # full-table scan, fixed upstream 2026-10-26). Keeping 5000
                # anyway: harmless, documents intent, and matches the real
                # chunk size if upstream ever wires the field.
                batch_size = lib.mkDefault 5000;
                authTokenFile = lib.mkDefault config.sops.secrets.cloud_auth_token.path;

                # 2026-10-27 BACKLOG DRAIN (owner-approved T04/T06): discard
                # the two worthless backlog families locally instead of
                # uploading them — analytics.* is the 2026-09 correlation-
                # flood debris, system.cgroup is per-cycle batch noise. The
                # cutoff bounds the drain to events older than today, so
                # live telemetry can never match. DISARM after the drain
                # (T09 window): delete this drain_filter block, then
                # `nixos-rebuild switch` — no other change needed.
                drain_filter = {
                  discard_event_types = [
                    "analytics.*"
                    "system.cgroup"
                  ];
                  discard_events_before = "2026-10-27T00:00:00Z";
                };
              };

              # The agent runs as the monitor365 system user and cannot read
              # the Wayland socket (/run/user/<uid> is 0700) even with the
              # correct display-env snapshot: grim and the clipboard both
              # fail there. Screenshots and clipboard are therefore owned by
              # the graphical helper (below) inside the user session. afk
              # (evdev input tracking, `input` group), fs_event and camera
              # run agent-side like every other collector.
              collectors = {
                screenshots.enabled = false;
                clipboard.enabled = false;
              };
            };
          };

          # ── Graphical helper (2026-11-23) ─────────────────────────
          # Runs INSIDE the primary user's session (systemd --user unit,
          # starts with graphical-session.target) where the Wayland socket
          # is readable. Connects to the agent IPC socket (0660 + owned by
          # monitor365-ipc), forwards ScreenshotEvents into the agent
          # pipeline, and receives TriggerScreenshot broadcasts when the
          # agent-side screenshots collector is disabled (the three-way arm
          # in the agent's sse_sync). deviceId must equal the agent's
          # settings.device.id — both default to the hostname.
          services.monitor365-graphical-helper = {
            enable = true;
            deviceId = config.networking.hostName;
          }
          # Clipboard runs inside the session (the agent cannot reach the
          # Wayland socket). The option exists only on monitor365 revs that
          # ship the helper clipboard; older pins fall back to screenshots
          # and window titles only.
          //
            lib.optionalAttrs
              (
                options ? services.monitor365-graphical-helper
                && options.services.monitor365-graphical-helper ? enableClipboard
              )
              {
                enableClipboard = true;
              };
          # The upstream helper unit declares PartOf= but no WantedBy, so it
          # never started (observed inactive since 2026-11-23). Harmless once
          # the pinned monitor365 rev carries the same fix.
          systemd.user.services.monitor365-graphical-helper.wantedBy = [
            "graphical-session.target"
          ];
          # The helper exits CLEANLY when the agent broadcasts Shutdown over
          # the IPC socket — every agent stop/restart does this (deploy
          # restarts, the health watchdog). `wantedBy` above only fires on
          # the next graphical-session start, so one agent restart ended
          # screenshot + clipboard collection until the next logout:
          # observed 2026-12-13 00:20:29 (deploy restart of monitor365.service),
          # three days of no screenshots with the session up the whole time.
          # Revive the helper whenever the agent's IPC socket reappears.
          systemd.user.paths.monitor365-graphical-helper-revive = {
            description = "Revive Monitor365 graphical helper when the agent IPC socket appears";
            wantedBy = [ "graphical-session.target" ];
            pathConfig = {
              PathExists = config.services.monitor365-graphical-helper.socketPath or "/run/monitor365/agent.sock";
              Unit = "monitor365-graphical-helper.service";
            };
          };
          # A helper CRASH (not a clean agent-requested exit) also killed
          # collection until the next socket churn — restart it on failure.
          systemd.user.services.monitor365-graphical-helper.serviceConfig.Restart = "on-failure";
          # Redirect screenshot originals to the HDD pool subvolume and drop
          # the upstream NVMe StateDirectory so systemd stops creating the
          # root-disk dir. ConditionPathIsMountPoint keeps the helper from
          # capturing into an unmounted pool's shadow dir (the revive path
          # unit restarts it when the agent socket reappears).
          systemd.user.services.monitor365-graphical-helper = {
            environment.MONITOR365_HELPER_STORAGE = "${helperStoragePath}/screenshots";
            serviceConfig.StateDirectory = lib.mkForce null;
            unitConfig.ConditionPathIsMountPoint = [ "/mnt/pool" ];
          };
        })

        # ── Server defaults ────────────────────────────────────────
        (lib.mkIf serverCfg.enable {
          services.monitor365-server = {
            listenAddr = lib.mkDefault "0.0.0.0:${toString ports.monitor365-server}";
            port = lib.mkDefault ports.monitor365-server;
            dashboardUrl = lib.mkDefault "https://monitor.${domain}/ui/";

            # CORS is unnecessary for this deployment: the WASM dashboard and
            # API are served from the same origin behind Caddy (monitor.<domain>).
            # The upstream module CAN emit MONITOR365_SERVER__CORS_ORIGINS as a
            # comma-separated string — the Rust config parser uses figment's
            # with_list_parse_key to correctly parse it into Vec<String> (fixed
            # upstream 2026-05-08, commit 1a11bc034). Set corsOrigins here only
            # if the dashboard is served from a different origin than the API.

            jwtSecretFile = lib.mkDefault config.sops.secrets.server_jwt_secret.path;
            environmentFile = lib.mkDefault config.sops.templates."monitor365-server-env".path;

            bootstrap = {
              enable = lib.mkDefault true;
              # Pre-provisioned tenant API key from sops — server and agent
              # all read the same underlying value.
              apiKeyFile = lib.mkDefault config.sops.secrets.cloud_auth_token.path;
            };

            sso = lib.mkIf (config.services.pocket-id.enable or false) {
              issuer = lib.mkDefault "https://auth.${domain}";
              clientSecretFile = lib.mkDefault "${
                config.services.pocket-id.dataDir or "/var/lib/pocket-id"
              }/client-secrets/monitor365";
              redirectUri = lib.mkDefault "https://monitor.${domain}/v1/auth/sso/callback";
            };
          }
          # 2026-10-27 BACKLOG DRAIN (owner-approved T05): widen compaction
          # so Apr–Aug backlog events arriving during the drain are NOT
          # compacted on arrival (default was 90d/180d). Existence-guarded
          # (2026-10-27): upstream master does not define these options yet
          # (drain support in-flight upstream — the unguarded pair killed
          # every evo-x2 eval at any lock rev); the values apply automatically
          # on the first upstream rev that declares them. TIGHTEN BACK to
          # the defaults after the drain completes — delete this block (T09),
          # the upstream module defaults restore 90/180.
          //
            lib.optionalAttrs
              (
                options ? services.monitor365-server
                && options.services.monitor365-server ? compactionExtendedRetentionDays
              )
              {
                compactionRetentionDays = lib.mkDefault 365;
                compactionExtendedRetentionDays = lib.mkDefault 365;
              };

          users.users.monitor365-server.extraGroups = lib.optional (
            serverCfg.sso.enable && (config.services.pocket-id.enable or false)
          ) "pocket-id";
        })

        # Backup health monitoring consolidated into the generic
        # backup-coordination module (services.backup-coordination.backups.monitor365).
        # That module writes backup_healthy{backup="monitor365"} to the shared
        # textfile collector, replacing the former monitor365_backup_* metrics.

        # Restart both agent and server when the sops secret or package changes.
        # Package triggers ensure services restart after flake updates even if
        # switch-to-configuration doesn't detect the unit-file change.
        (lib.mkIf (systemAgentCfg.enable || serverCfg.enable) {
          systemd.services.monitor365.restartTriggers = [
            config.sops.secrets.cloud_auth_token.path
            systemAgentCfg.package
          ];
          systemd.services.monitor365-server.restartTriggers = [
            config.sops.secrets.cloud_auth_token.path
            serverCfg.package
          ];
        })

        # DuckDB WAL corruption self-healing — same defensive pattern as the
        # SigNoz migration-lock clear. When the server crashes mid-write (OOM,
        # WDT reset, power loss), the WAL file can end up corrupt: DuckDB's
        # replay fails with "Failure while replaying WAL file … Calling
        # DatabaseManager::GetDefaultDatabase with no default database set"
        # (an INTERNAL/assertion error). The server crash-loops indefinitely
        # (291+ restarts observed), leaving port 3001 unreachable — the
        # agent's circuit breaker opens (220K+ consecutive failures), all
        # telemetry accumulates in the disk buffer, and events are dropped.
        #
        # DuckDB checkpoints the WAL into the main DB on graceful shutdown and
        # deletes the .wal file. A .wal present at startup ALWAYS means the
        # previous shutdown was unclean. Always removing it eliminates this
        # crash class entirely. The data loss is limited to events from the
        # last uncheckpointed session (acceptable for a monitoring dashboard).
        # If the main DB is also gone, restore from the nightly backup.
        (lib.mkIf serverCfg.enable {
          # Storm-wedge isolation (2026-10-21 health review §4.4): a QLC IO
          # storm starved the server into SQLite pool-acquire timeouts, the
          # background tasks blocked the SIGTERM drain, systemd SIGKILLed the
          # stop, and the unit landed `failed` WITHOUT restarting (89 gatus
          # flaps/24h). Two SystemNix-side legs:
          #   1. ioTier.heavyDB (BE/5) keeps the server's own IO above the
          #      build-storm tier (BE/7) so a storm cannot wedge it again.
          #   2. Widened start-limit window: the wedge DID restart (upstream
          #      Restart=always) but the NixOS default burst (5) exhausted
          #      during repeated storm re-kills and parked the unit `failed`
          #      — the "not restarted" leg of the incident. 10 failures in
          #      10min now rides out a storm window before parking.
          #      Upstream push-gated leg (drain must not await pool-blocked
          #      tasks): docs/todo/services.md.
          systemd.services.monitor365-server = {
            # mkMerge composition (docs/agents/systemd.md): a // left operand
            # would silently clobber mkDefault/mkForce priorities inside any
            # future ioTier fragment.
            serviceConfig = lib.mkMerge [
              {
                ExecStartPre = lib.mkBefore (
                  [
                    (lib.getExe duckdbHealScript)
                    "${lib.getExe schemaHealScript} ${serverCfg.stateDir}/monitor365.duckdb"
                  ]
                  # After the heals: the identity check opens the DB only once
                  # the WAL/restore state is resolved AND the users-table
                  # projection binds again — its create-admin pre-check goes
                  # through the same `COALESCE(users.version, 0)` SELECT the
                  # schema heal repairs. Order matters.
                  ++ lib.optionals (serverCfg.sso.enable or false) [
                    "${lib.getExe ssoIdentityScript} ${ssoAdminEmail}"
                  ]
                );
                # 10min (was 3min, 2026-12-02): this budget covers the
                # ExecStartPre chain above, and its identity heal
                # (create-admin) opens the multi-GB DuckDB cold. Measured on
                # the 14:41 boot after the 14:28 crash: 164s, 149s, 111s and
                # 51s when the chain completed; the 3min budget killed 4 of 8
                # starts that afternoon at the 180s mark, and 17 starts in
                # the journal retained since 2026-11-26 (8 in a row
                # 2026-11-28 16:27-16:52), each kill discarding the chain's
                # work and restarting it from scratch. Three in a row
                # (15:06-15:15) turned one watchdog restart into the
                # 13-minute outage behind the "Monitor365 UI not serving" and
                # "Monitor365 Bootstrap" alerts.
                TimeoutStartSec = "10min";
                # Restart=always + RestartSec=5 are ALREADY set upstream — the
                # storm wedge was NOT a missing restart policy; it was the
                # start-limit trap below parking the unit failed after 5 rapid
                # re-kills. No Restart override here (same-priority collision).
              }
              ioTier.heavyDB
            ];
            unitConfig = {
              # mkForce: the NixOS default burst (5, same-priority collision)
              # is exactly the park-dead trap — a storm re-kills 5 times in
              # 10min and the unit stays failed until manual start.
              StartLimitIntervalSec = lib.mkForce "10min";
              StartLimitBurst = lib.mkForce 10;
            };
          };
        })

        # OTel traces → local SigNoz OTLP/gRPC collector (tonic). Tonic
        # requires an http:// scheme in the endpoint; when unset the CLI uses
        # a noop tracer (zero overhead).
        #
        # The env var is deliberately still set — but it is a SILENT NOOP on
        # the binary we ship, verified first-hand 2026-10-29:
        #   - `init_tracing` (the only OTel initialiser) is called from
        #     crates/cli/src/main.rs ALONE; crates/server has no `[features]`
        #     section, no monitor365-cli dependency and never initialises a
        #     tracer, so the SERVER process cannot export spans at all;
        #   - the built artefact proves it: `monitor365` carries 27
        #     `opentelemetry` strings, `monitor365-server` carries ZERO (probe
        #     validated against known literals in the same binary, e.g.
        #     "DuckDB migration not applied");
        #   - 40 days of ClickHouse traces contain no `monitor365-server`
        #     serviceName under any spelling.
        # The `--features otel` in the upstream flake's commonArgs is real but
        # only the CLI crate has the feature, so it cannot reach the server.
        #
        # Consequence for the census: wiring is "upstream" (known gap, counted
        # in signoz_traces_upstream_gaps, never paged). It was registered as
        # "env"/enforced until 2026-10-29, which pinned signoz_traces_missing
        # at 1 FOREVER — an enforced leg no code change could satisfy, i.e. a
        # permanently red alert that trains people to ignore the check. LIFT:
        # upstream initialises a tracer in crates/server (or the server gains
        # the otel feature); then flip back to "env" and lower maxUpstreamGaps.
        (lib.mkIf serverCfg.enable {
          systemd.services.monitor365-server.environment = {
            OTEL_EXPORTER_OTLP_ENDPOINT = lib.mkDefault "http://localhost:${toString ports.signoz-otlp-grpc}";
          };
          services.signoz-coverage.expected.monitor365-server = {
            serviceName = "monitor365-server";
            wiring = "upstream";
            maxAgeHours = 26;
          };
        })

        # (Schema-migrate oneshot unit RETIRED 2026-10-27 — see the note at
        # the former schemaMigrateScript site. Upstream owns migrations now.)

        # Declarative tenant limits (replaces the retired schema-migrate
        # UPDATE hack): consumed by upstream bootstrap ONLY when it actually
        # provisions a fresh database (restore-from-backup / re-init). An
        # existing tenant's limits are never touched at boot. Env-var form
        # works against any pinned upstream; migrate to the module options
        # after the next monitor365 input bump.
        (lib.mkIf serverCfg.enable {
          systemd.services.monitor365-server.environment = {
            MONITOR365_SERVER__BOOTSTRAP__MAX_EVENTS_PER_DAY = "1000000000";
            MONITOR365_SERVER__BOOTSTRAP__MAX_DEVICES = "1000";
          };
        })

        # Backup unit override: quiesce the server around the DuckDB export
        # (see monitor365BackupScript). Root-run because the script drives
        # systemctl; StateDirectory dropped — with User=root systemd would
        # chown the state dir away from the server user (root:root) and the
        # next server start would be unable to write its own DB.
        (lib.mkIf (serverCfg.enable && serverCfg.backup.enable) {
          systemd.services.monitor365-server-backup = {
            restartTriggers = [ (lib.getExe monitor365BackupScript) ];
            serviceConfig = lib.mkMerge [
              {
                ExecStart = lib.mkForce (lib.getExe monitor365BackupScript);
                User = lib.mkForce "root";
                Group = lib.mkForce "root";
                StateDirectory = lib.mkForce null;
                # The export + retention + weekly VACUUM window: observed
                # exports ran 2.5-6 min; a 25 GB VACUUM on the QLC root
                # needs the rest of the budget. mkForce: upstream
                # server-module.nix hard-sets 10min, which a bare
                # definition turns into a conflicting-definition eval error.
                TimeoutStartSec = lib.mkForce "30min";
                # Observed memory peaks 7.4-20.8 GB across the 2026-10-19
                # ..23 fires (systemd Consumed lines) — the root-run
                # override previously carried NO cap at 03:00 while other
                # nightly jobs run. 8G/12G keeps the watermark coherent
                # (MemoryHigh >= 50% of MemoryMax, memory-watermark-audit)
                # with headroom above the 10.2 GB observed peak.
                MemoryHigh = "8G";
                MemoryMax = "12G";
              }
              ioTier.background
            ];
          };
        })

        # ── Pool-interim off-NVMe copy (2026-10-27 plan S5) ─────────
        # Copies the NEWEST nightly backup to the HDD pool 25 min after the
        # 03:00 quiesced backup. NO dependency edge on the backup unit:
        # with `wants`, every fire re-STARTED the finished backup ~25 min
        # later (oneshot, no RemainAfterExit), running export + retention
        # TWICE per night (2026-11-20 fix, task 000001a1f6b5). The dropped
        # edge also empties `after` below of any force — After= orders only
        # units inside the SAME transaction, and the timer's start job does
        # not pull the backup unit in, so between independent fires NO
        # ordering exists (2026-11-21 review finding, task 000001a1f73f).
        # The real gate is the ExecStartPre guard (poolCopyGuardScript,
        # fixture-tested): it refuses to copy while monitor365-server-backup
        # is active or activating — racing the quiesced window (export,
        # retention, VACUUM, the one-shot RETENTION_COMPACT mv) would
        # duplicate a torn DB — and fails closed on an unreadable unit
        # state. A refused night fails the unit (onFailure alert); the
        # next nightly fire catches up, and backup-coordination below
        # alerts on >25h pool staleness. The 03:25 timer is the sole
        # trigger. Runs as the service user: the source dir is its own
        # 0750 stateDir, the dest is its own tmpfiles dir — no capabilities
        # needed, DAC-clean by construction.
        (lib.mkIf (serverCfg.enable && serverCfg.backup.enable) {
          systemd.services.monitor365-pool-copy = {
            description = "Monitor365 newest DB backup copy to the HDD pool (off-NVMe interim leg)";
            after = [ "monitor365-server-backup.service" ];
            inherit onFailure;
            unitConfig.RequiresMountsFor = [
              serverCfg.stateDir
              poolBackupDir
            ];
            path = [
              pkgs.coreutils
              pkgs.findutils
            ];
            serviceConfig = lib.mkMerge [
              (harden {
                MemoryMax = "512M";
                ReadWritePaths = [ poolBackupDir ];
              })
              (serviceOneshotDefaults { })
              ioTier.background
              {
                Type = "oneshot";
                User = "monitor365-server";
                Group = "monitor365-server";
                # The pool backup dir lives under the agent user's storage
                # dir, so the copy needs to traverse a directory it does not
                # own; its "other" bits do not survive between activations
                # (cp: "cannot stat … Permission denied", 3 of 8 nights to
                # 2026-11-28). The group bits do, in both 0750 and 0711.
                SupplementaryGroups = [ "monitor365" ];
                TimeoutStartSec = "60min";
                # Backup-busy gate — the real ordering (see the block
                # comment above and poolCopyGuardScript). Lifecycle key:
                # stays OUTSIDE harden{} by contract.
                ExecStartPre = lib.getExe poolCopyGuardScript;
              }
            ];
            script = ''
              set -euo pipefail
              STATE_DIR="${serverCfg.stateDir}"
              SRC="$(find "$STATE_DIR" -maxdepth 1 -name '*.backup_*.db' -printf '%T@\t%p\n' 2>/dev/null | sort -rn | head -1 | cut -f2)"
              if [ -z "$SRC" ]; then
                echo "monitor365-pool-copy: no backup file in $STATE_DIR — did the 03:00 backup run?" >&2
                exit 1
              fi
              DEST="${poolBackupDir}/$(basename "$SRC")"
              if [ ! -e "$DEST" ]; then
                # Plain cp: cross-filesystem (QLC→HDD pool), no reflink
                # possible. mtime = copy time, which is exactly what the
                # freshness collector reads.
                cp -- "$SRC" "$DEST"
              fi
              SRC_SIZE="$(stat -c '%s' "$SRC")"
              DEST_SIZE="$(stat -c '%s' "$DEST")"
              if [ "$SRC_SIZE" != "$DEST_SIZE" ]; then
                echo "monitor365-pool-copy: size mismatch after copy ($SRC_SIZE vs $DEST_SIZE) — removing partial" >&2
                rm -f "$DEST"
                exit 1
              fi
              # Pool-side retention: newest 3 (the local side keeps 2; the
              # pool leg buys NVMe-loss rollback depth, not indefinite
              # history — 3×33G on a 12T-free pool is noise).
              find "${poolBackupDir}" -maxdepth 1 -name '*.backup_*.db' -printf '%T@\t%p\n' 2>/dev/null \
                | sort -rn | tail -n +4 | cut -f2 | xargs -r rm -f
              echo "monitor365-pool-copy: $DEST ($DEST_SIZE bytes) — off-NVMe leg fresh"
            '';
          };

          systemd.timers.monitor365-pool-copy = {
            description = "Nightly monitor365 backup copy to the HDD pool";
            wantedBy = [ "timers.target" ];
            timerConfig = {
              OnCalendar = "*-*-* 03:25:00";
              Persistent = true;
              RandomizedDelaySec = "10m";
            };
          };

          # mkBefore: systemd-tmpfiles applies the FIRST rule per path and
          # IGNORES later duplicates ("Duplicate line for path … ignoring")
          # — the upstream agent module's 0750 rule for agentStoragePath
          # shadowed the 0711 traverse rule below on every boot (live
          # 2026-11-04: dir stayed 0750 monitor365:monitor365 while
          # monitor365-pool-copy EACCES'd since 2026-10-27, because
          # systemd-tmpfiles-setup never re-ran to even warn). With ours
          # first, upstream's rule becomes the ignored duplicate.
          systemd.tmpfiles.rules = lib.mkBefore [
            # The PARENT must grant traverse to the server-backup unit user:
            # tmpfiles only modes the FINAL component (forgejo ci-runner
            # lesson 2026-10-16), and agentStoragePath is owned by the AGENT
            # user 0750 — monitor365-server cannot cross it (live cp EPERM
            # in the 2026-10-27 22:04 force-run). 0711 = owner rwx (agent
            # unchanged), everyone else traverse-only.
            "d ${agentStoragePath} 0711 monitor365 monitor365 - -"
            # 2026-12-06: the `d` line above never fixed the LIVE dir — it only
            # modes a directory it CREATES, and the upstream agent's
            # `ExecStartPre = mkdir -p` (UMask=0077) already created this one
            # 0700, so every tmpfiles run since has been a no-op and the copy
            # unit still could not traverse it (monitor365-pool-copy EACCES
            # 2026-12-06 03:29:03). `z` re-modes a path that EXISTS, so both
            # lines are needed; `z` (never `Z`) leaves the tree below alone.
            "z ${agentStoragePath} 0711 monitor365 monitor365 - -"
            "d ${poolBackupDir} 0750 monitor365-server monitor365-server - -"
            # Flight-recorder diagnostics cap (2026-11-20, sync-failure JSON
            # spam observed 2026-10-21 era with NO rotation policy): the agent
            # writes diagnostics/sync-failure-*.json on every failed sync
            # cycle; unbounded growth on the pool. Age-capped at 14d via the
            # daily systemd-tmpfiles-clean timer — post-mortem window wide
            # enough, spam era bounded. Same-path duplicate trap does not
            # apply: no other rule targets this path (upstream creates the
            # dir implicitly).
            "d ${agentStoragePath}/diagnostics 0750 monitor365 monitor365 - 14d"
          ];

          # Pool-side freshness entry: the local backup_healthy row only
          # proves the NVMe copy ran; this one proves the disaster leg is
          # current (stale >25h = the copy unit failed while the backup
          # kept succeeding — exactly the silent gap S5 closes).
          services.backup-coordination = lib.optionalAttrs (options ? services.backup-coordination) {
            backups.monitor365-pool = {
              directory = poolBackupDir;
              filePattern = "*.backup_*.db";
              maxAgeHours = 25;
            };
          };
        })

        # ── Graphical helper screenshot storage + daily tiering ───────
        # The graphical helper captures full-res originals every 30s and never
        # prunes them. Own pool subvolume keeps them off the NVMe root and out
        # of the offsite-Borg /home path; the daily tier job packs loose
        # originals into one zstd archive per mtime-day because consecutive
        # frames are byte-near-identical (measured 90%+ smaller). 04:47 clears
        # the 03:00-03:35 monitor365 backup/copy window.
        (lib.mkIf systemAgentCfg.enable {
          # Idempotent pool subvolume bootstrap (opencloud-storage-dir pattern):
          # ensures the subvolume and screenshots/archive subdirs exist with
          # primaryUser ownership before the agent or tiering job runs.
          systemd.services.monitor365-helper-storage-dir = {
            description = "Create the monitor365 helper screenshot subvolume on the HDD pool";
            wantedBy = [ "multi-user.target" ];
            before = [ "monitor365.service" ];
            unitConfig.RequiresMountsFor = [ helperStoragePath ];
            serviceConfig = lib.mkMerge [
              {
                Type = "oneshot";
                User = "root";
                RemainAfterExit = true;
              }
              (harden {
                MemoryMax = "256M";
                CapabilityBoundingSet = "CAP_SYS_ADMIN CAP_CHOWN CAP_FOWNER CAP_DAC_OVERRIDE";
                ReadWritePaths = [ "/mnt/pool/services" ];
              })
              (serviceOneshotDefaults { })
              ioTier.background
            ];
            script = ''
              dir=${helperStoragePath}
              if [ ! -e "$dir" ]; then
                if ! ${pkgs.btrfs-progs}/bin/btrfs subvolume create "$dir"; then
                  mkdir -p "$dir"
                fi
              else
                mkdir -p "$dir"
              fi
              chown ${primaryUser}:users "$dir"
              chmod 0700 "$dir"
              for sub in screenshots archive; do
                mkdir -p "$dir/$sub"
                chown ${primaryUser}:users "$dir/$sub"
                chmod 0700 "$dir/$sub"
              done
            '';
          };

          # Daily tiering job: the helper never prunes loose screenshots, so
          # pack completed frames into one zstd archive per mtime-day —
          # consecutive frames are byte-near-identical (measured 90%+ smaller).
          # 04:47 clears the 03:00-03:35 monitor365 backup/copy window.
          systemd.services.monitor365-helper-tier = {
            description = "Pack monitor365 helper loose screenshots into daily zstd archives on the HDD pool";
            requires = [ "monitor365-helper-storage-dir.service" ];
            after = [ "monitor365-helper-storage-dir.service" ];
            unitConfig.RequiresMountsFor = [ helperStoragePath ];
            serviceConfig = lib.mkMerge [
              {
                Type = "oneshot";
                User = primaryUser;
                Group = "users";
                UMask = "0077";
                ExecStart = lib.getExe monitor365HelperTierScript;
                Environment = [
                  "HELPER_SOURCE=${helperStoragePath}/screenshots"
                  "HELPER_ARCHIVE=${helperStoragePath}/archive"
                  "MIN_AGE_MINUTES=120"
                ];
                ReadWritePaths = [ helperStoragePath ];
                MemoryMax = "4G";
                CPUQuota = "300%";
                TimeoutStartSec = "2h";
              }
              (harden {
                MemoryMax = "4G";
                CPUQuota = "300%";
                ReadWritePaths = [ helperStoragePath ];
              })
              (serviceOneshotDefaults { })
              ioTier.background
            ];
          };

          # 04:47 daily schedule clears the 03:00-03:35 monitor365
          # backup/copy window while running before morning desktop activity.
          systemd.timers.monitor365-helper-tier = {
            description = "Daily monitor365 helper screenshot tiering to zstd archives";
            wantedBy = [ "timers.target" ];
            timerConfig = {
              OnCalendar = "*-*-* 04:47:00";
              Persistent = true;
              RandomizedDelaySec = "15m";
            };
          };
        })

        # ── Agent resilience: start-limit + self-healing ──────────────
        # The upstream module doesn't set StartLimitBurst/StartLimitIntervalSec,
        # so systemd defaults (5/10s) apply. When the agent exits rapidly
        # (e.g. niri restart triggering graphical-restart path unit multiple
        # times in 1 second), the default limit is hit immediately and the
        # agent stays dead until the next deploy. Set generous limits so
        # transient crashes self-heal.
        (lib.mkIf systemAgentCfg.enable {
          systemd.services.monitor365 = {
            startLimitBurst = 10;
            startLimitIntervalSec = 300;
            serviceConfig = lib.mkMerge [
              { CPUQuota = "200%"; } # Cap at 2 cores — prevents CB busy-loop runaway

              # Kernel ring-buffer read grant (2026-11-14, the freeze-#46
              # "SEV1 UNIT CRASH LOOP" attribution): the host-hardening
              # collector's dmesg fallback (selinux.rs — MAC/audit lines
              # when /var/log/audit + kern.log are absent, i.e. THIS host)
              # spawns dmesg once per agent start and died SIGSYS syscall
              # 103 (klogctl): the upstream module sets ProtectKernelLogs
              # = true + SystemCallFilter = "@system-service" — neither
              # permits syslog(2), and kernel.dmesg_restrict=1 additionally
              # requires CAP_SYSLOG for a non-root reader. All three must
              # move together or the read fails: grant the syscall, drop
              # the deny filter, carry the cap alongside upstream's
              # CAP_NET_RAW/CAP_SYS_PTRACE (mkForce repeats them — a
              # consumer-side list replaces wholesale).
              {
                ProtectKernelLogs = lib.mkForce false;
                SystemCallFilter = lib.mkForce [
                  "@system-service"
                  "syslog"
                ];
                AmbientCapabilities = lib.mkForce [
                  "CAP_NET_RAW"
                  "CAP_SYS_PTRACE"
                  "CAP_SYSLOG"
                ];
                CapabilityBoundingSet = lib.mkForce [
                  "CAP_NET_RAW"
                  "CAP_SYS_PTRACE"
                  "CAP_SYSLOG"
                ];
              }
            ];
            # Detached DAS fails the agent loudly instead of writing the event
            # buffer onto the root filesystem under the /mnt/pool mountpoint
            # (same RequiresMountsFor mount-gating semantics the deleted
            # mkDockerService backup.dir used to enforce).
            unitConfig.RequiresMountsFor = [ agentStoragePath ];
          };
        })

        # ── PulseAudio bridge for the mic collectors (2026-11-21) ──
        # mic_monitor (pactl) + audio_stream (parecord) talk to the primary
        # user's pipewire-pulse socket. The agent runs as the monitor365
        # SYSTEM user while /run/user/1000 is 0700 lars:lars — the default
        # $XDG_RUNTIME_DIR/pulse/native lookup EACCES at the directory
        # traversal, before the (world-rw) socket is even reached. That DAC
        # wall is the same reason NO graphical collector has ever produced
        # an event on this deployment (:9421/metrics lists 28 headless
        # collectors, zero screenshot/clipboard/afk). Fix for the AUDIO
        # path: bind the socket into the agent's own traversable
        # /run/monitor365 dir (already in ReadWritePaths) and point
        # pactl/parecord at it via PULSE_SERVER, which libpulse prefers
        # over the XDG_RUNTIME_DIR-derived default. '-' prefix: the agent
        # starts at boot BEFORE login (socket absent) — systemd skips the
        # bind then; the monitor365-graphical-restart path unit re-starts
        # the agent after login, where the bind takes. Stale-bind window:
        # if pipewire recreates the socket mid-session the bind still
        # references the old inode until the next agent restart — the
        # collector health degrades visibly (collector_errors), it does
        # not silently pass. uid 1000 is deterministic on evo-x2 (same
        # assumption as the graphical-restart path unit).
        # The Wayland half (screenshots/clipboard) is a SEPARATE gap,
        # deliberately not fixed here — tracked in docs/todo/services.md.
        (lib.mkIf systemAgentCfg.enable {
          systemd.services.monitor365 = {
            serviceConfig = {
              BindPaths = [ "-/run/user/1000/pulse/native:/run/monitor365/pulse/native" ];
            };
            # Lists concatenate with the unit's existing Environment set.
            serviceConfig.Environment = [
              "PULSE_SERVER=unix:/run/monitor365/pulse/native"
              # The agent's log filter falls back to settings.logging.level
              # only when RUST_LOG is unset, so the base level is repeated
              # from that setting to keep one source of truth. The audio
              # collectors log their capture outcome (bytes, peak, RMS, or
              # the silent-skip) at debug only; without it a dead recorder
              # is indistinguishable from a quiet room — 0 audio_stream
              # events sat unnoticed for 5 days.
              "RUST_LOG=${systemAgentCfg.settings.logging.level},monitor365_collectors_linux::audio_stream_monitor=debug,monitor365_collectors_common::audio_stream_monitor=debug,monitor365_collectors_common::mic_monitor=debug"
            ];
          };
        })

        # Agent health watchdog: periodically verify the agent is running,
        # its metrics endpoint responds, and the server sees it as a connected
        # device. If any check fails, reset start-limit and restart the agent.
        # This breaks the circuit-breaker deadlock (CB is in-memory; restart
        # clears it) and ensures the agent recovers from crashes that deploy.sh
        # misses (deploy only does reset-failed, not start).
        (lib.mkIf (systemAgentCfg.enable && serverCfg.enable) {
          systemd.services.monitor365-agent-watchdog = {
            description = "Monitor365 agent health watchdog";
            after = [
              "monitor365-server.service"
              "monitor365.service"
            ];
            serviceConfig = {
              Type = "oneshot";
              # Must run as root — the watchdog calls `systemctl start/restart`
              # on system services, which requires root. The monitor365 user
              # cannot start system services.
              NoNewPrivileges = true;
              PrivateTmp = true;
            };
            path = [
              pkgs.systemd
              pkgs.curl
              pkgs.jq
              pkgs.gawk
              pkgs.coreutils
            ];
            script = ''
              AGENT_METRICS="http://localhost:${toString ports.monitor365-metrics}/metrics"
              SERVER_HEALTH="http://localhost:${toString ports.monitor365-server}/health"
              # 0-device restarts are BOUNDED. The "circuit breaker deadlock"
              # mitigation only helps when the deadlock is transient; when the
              # server reports 0 devices because device registration itself is
              # broken, an unbounded loop re-fires the whole event drain every
              # 5 min and never converges (live 2026-10-27: 7 restarts/hour,
              # ~1.3 GB re-drained per restart). Three attempts, then stop and
              # let the alerting surface the real fault.
              ZERO_DEVICE_STAMP="/run/monitor365-agent-watchdog.zero-device-restarts"
              ZERO_DEVICE_MAX=3

              # 1. Is the agent process alive?
              if ! systemctl is-active --quiet monitor365.service; then
                echo "monitor365-agent-watchdog: agent is NOT active — resetting start-limit and starting"
                systemctl reset-failed monitor365.service 2>/dev/null || true
                systemctl start monitor365.service || true
                exit 0
              fi

              # 2. Is the agent's metrics endpoint responding?
              if ! curl -sf -m 5 "$AGENT_METRICS" >/dev/null 2>&1; then
                echo "monitor365-agent-watchdog: agent metrics endpoint unreachable — restarting"
                systemctl restart monitor365.service || true
                exit 0
              fi

              # 3. Is the server itself healthy?
              # If the server's /health fails (DuckDB pool deadlock, OOM, etc.),
              # the agent's circuit breaker opens and it busy-loops at ~200%
              # CPU. Restart the agent to clear the in-memory CB and stop CPU
              # burn. The server watchdog will restart the server separately.
              SERVER_HTTP=$(curl -sf -m 10 -o /dev/null -w "%{http_code}" "$SERVER_HEALTH" 2>/dev/null || echo "000")
              if [ "$SERVER_HTTP" != "200" ]; then
                echo "monitor365-agent-watchdog: server unhealthy (HTTP $SERVER_HTTP) — restarting agent to clear circuit breaker"
                systemctl restart monitor365.service || true
                exit 0
              fi

              # 4. Does the server see the agent as a connected device?
              # This catches the circuit-breaker deadlock: agent is alive and
              # metrics respond, but it can't upload to the server (CB open
              # with 700K+ failures). Restarting clears the in-memory CB.
              REALTIME=$(curl -sf --compressed -m 5 "$SERVER_HEALTH" 2>/dev/null \
                | jq -r '.realtime // empty' 2>/dev/null || echo "")
              if [ -n "$REALTIME" ] && echo "$REALTIME" | grep -q "connected (0 devices)"; then
                ZERO_DEVICE_RESTARTS=$(cat "$ZERO_DEVICE_STAMP" 2>/dev/null || echo 0)
                if ! echo "$ZERO_DEVICE_RESTARTS" | grep -qE '^[0-9]+$'; then ZERO_DEVICE_RESTARTS=0; fi
                if [ "$ZERO_DEVICE_RESTARTS" -ge "$ZERO_DEVICE_MAX" ]; then
                  echo "monitor365-agent-watchdog: server still reports 0 devices after $ZERO_DEVICE_RESTARTS restarts — NOT restarting again (restarts do not converge; fix device registration — see the agent's upload/device errors)"
                  exit 0
                fi
                ZERO_DEVICE_RESTARTS=$((ZERO_DEVICE_RESTARTS + 1))
                echo "$ZERO_DEVICE_RESTARTS" >"$ZERO_DEVICE_STAMP" 2>/dev/null || true
                echo "monitor365-agent-watchdog: server reports 0 devices — circuit breaker deadlock, restarting agent ($ZERO_DEVICE_RESTARTS/$ZERO_DEVICE_MAX)"
                systemctl restart monitor365.service || true
                exit 0
              fi

              # Devices are flowing again — clear the bounded counter so a
              # future transient deadlock still gets its full restart budget.
              rm -f "$ZERO_DEVICE_STAMP" 2>/dev/null || true

              # 5. Do the audio_stream captures run? (2026-11-27) The
              # collector records the duration of every cycle: a real capture
              # makes a cycle about 10 s, a failed one about 5 ms (parecord
              # without --duration exited at once for five days, without one
              # log line). The cumulative average (sum/count) is exported for
              # SigNoz; the rule "Monitor365 audio capture dead" pages when
              # it drops below 1 s or this export goes stale.
              # collector_events_collected is NOT evidence: it also counts
              # empty cycles.
              AUDIO_PROM_DIR="/var/lib/prometheus-node-exporter/textfile_collectors"
              AUDIO_PROM="$AUDIO_PROM_DIR/monitor365-audio.prom"
              # All three captures are best-effort, like the curl: the unit
              # script runs `bash -e`, so a bare `X=$(printf | awk)` would
              # end the watchdog on a failed pipeline. An absent metric
              # prints nothing either way, and that path (no fresh export)
              # is what the stale-export rule pages on.
              AS_METRICS=$(curl -sf -m 5 "$AGENT_METRICS" 2>/dev/null || true)
              AS_COUNT=$(printf '%s\n' "$AS_METRICS" | awk '$1 == "collector_collection_duration_count{collector=\"audio_stream\"}" { print int($2) }') || AS_COUNT=""
              AS_SUM=$(printf '%s\n' "$AS_METRICS" | awk '$1 == "collector_collection_duration_sum{collector=\"audio_stream\"}" { print $2 }') || AS_SUM=""
              # Unique tmp per run (mktemp) + rename: the textfile dir is a
              # sticky 1777 dir, a fixed .tmp name collides with stale
              # foreign-owned leftovers (textfile-tmp audit class A2).
              AUDIO_PROM_TMP="$(mktemp "$AUDIO_PROM.XXXXXX")"
              trap 'rm -f "$AUDIO_PROM_TMP"' EXIT
              if [ -n "$AS_COUNT" ] && [ "$AS_COUNT" -ge 1 ] && [ -d "$AUDIO_PROM_DIR" ]; then
                awk -v s="$AS_SUM" -v c="$AS_COUNT" -v now="$(date +%s)" 'BEGIN {
                  avg = s / c
                  printf "monitor365_audio_stream_cycles %d\n", c
                  printf "monitor365_audio_stream_cycle_seconds_avg %.3f\n", avg
                  printf "monitor365_audio_stream_capture_ok %d\n", (avg >= 1) ? 1 : 0
                  printf "monitor365_audio_stream_watchdog_timestamp_seconds %d\n", now
                }' >"$AUDIO_PROM_TMP" && chmod 644 "$AUDIO_PROM_TMP" && mv -f "$AUDIO_PROM_TMP" "$AUDIO_PROM"
                if [ "$AS_COUNT" -ge 2 ] && awk -v s="$AS_SUM" -v c="$AS_COUNT" 'BEGIN { exit (s / c < 1) ? 0 : 1 }'; then
                  echo "monitor365-agent-watchdog: audio_stream cycles average $(awk -v s="$AS_SUM" -v c="$AS_COUNT" 'BEGIN { printf "%.3f", s / c }') s over $AS_COUNT cycles — no capture is running"
                fi
              elif [ -f "$AUDIO_PROM" ]; then
                rm -f "$AUDIO_PROM"
              fi
              echo "monitor365-agent-watchdog: agent healthy (process active, metrics responding, server connected)"
            '';
          };

          systemd.timers.monitor365-agent-watchdog = {
            description = "Periodic Monitor365 agent health check";
            wantedBy = [ "timers.target" ];
            timerConfig = {
              OnBootSec = "2min";
              OnUnitActiveSec = "5min";
            };
          };
        })

        # ── Server resilience: start-limit + CPUQuota + MemoryMax ──────
        # Same pattern as the agent: the upstream module doesn't set
        # StartLimitBurst/StartLimitIntervalSec or CPUQuota. The server
        # can enter a DuckDB pool deadlock where all background tasks fail
        # with "pool acquire failed" — the process stays alive (Restart=always
        # never triggers) but becomes functionally broken, burning ~1 core
        # on retry loops. The watchdog below detects and recovers from this.
        #
        # MemoryMax override (2026-12-27): halved from 8G/6G to 4G/3G and
        # MONITOR365_SERVER__MEMORY_LIMIT 4GB -> 2GB. The 4GB limit was a
        # 2026-10-25 emergency fix for schema-init index rebuilds over a
        # 25 GB events table (1.86 GiB default OOM); the DB is now 16 GB
        # and all 68 schema indexes already exist (duckdb_indexes() equals
        # schema.sql, so boot schema init is a no-op ~0.02s). Measured on
        # a reflink copy (2026-12-27, 2.5M events): 2GB limit -> steady
        # RssAnon ~2.0GB / cgroup ~3.2GB / VmSwap 0 with no background-task
        # OOMs, vs 4.1GB anon / 6.4GB cgroup at 4GB. A 1GB limit is too
        # small: the concurrent fast loop + hourly cleanup failed with
        # "Out of Memory Error ... (954.3 MiB/953.6 MiB used)" in
        # app_usage_refresh and checksum verification.
        (lib.mkIf serverCfg.enable {
          systemd.services.monitor365-server = {
            # 2026-10-23 lock-float migration: upstream server-module now
            # sets the typed top-level StartLimit* itself (1200s/5, with the
            # 150s-secret-retry rationale — systemd 261+ ignores them in
            # serviceConfig), so the SystemNix workaround values (600/5 +
            # serviceConfig mkForce-nulls) are gone; a plain duplicate here
            # made startLimitIntervalSec a conflicting-definition eval error.
            serviceConfig = lib.mkMerge [
              {
                CPUQuota = "200%"; # Cap at 2 cores — prevents retry-loop runaway
                # 2026-12-27: back to the upstream-default 2GB shape (valid
                # <digits>(KB|MB|GB|TB); memory_limit.rs silently rejects
                # "2G"-style values and falls back to the default). The
                # cgroup keeps headroom above the 1.86 GiB memory_limit for
                # process overhead + page cache; MemoryHigh 3G is 75% of
                # MemoryMax 4G (memory-watermark-audit requires >= 50%).
                #
                # 2027-01-02: analytics cadence (upstream defaults 300s fast /
                # 900s slow). The 5-min fast loop's app_usage_refresh and its
                # siblings seq-scan the 15 GB payload column: measured live,
                # monitor365-server read 242 GB from the root disk in ~4 h
                # (bursts 20-220 MB/s) while the Lexar NQ790 sat at 100 % util
                # with 141 ms average write latency. The scan shapes are
                # upstream (docs/todo/upstream.md), so the cadence is the
                # in-tree lever: 30 min fast / 60 min slow cuts the loop's
                # reads ~6x/4x. ServerConfig validates >=30s fast, >=60s slow.
                # 2027-01-02 second wave: POOL_SIZE 5 is exhausted whenever a
                # fast/slow/cleanup scan runs — stale_sweep, uploads and
                # /health (db.ping + verify_event_store, two pool acquires)
                # got "pool acquire failed: timed out waiting for connection"
                # for minutes. /health then answers 503 Degraded, both
                # watchdog probes fail and the server is restarted; each
                # restart re-runs every loop's first tick immediately (14.07 GB
                # read in the first 5 min, measured). Live sequence: fast tick
                # 14:35 -> pool errors 14:57 -> restart 15:01; cleanup+fast
                # tick 16:02 -> 503 -> restart 16:06. Measured after restart
                # 16:40:52 with POOL_SIZE=12: the startup scan read 16.62 GB
                # in ~9 min and took all 12 connections (pool_idle 0);
                # /health answered 503 after 20.02 s for ~6 min, so pool size
                # alone does not free /health — the watchdog's consecutive-run
                # rule (state=failed twice in 15 min) is what keeps a scan
                # from being restarted. mkAfter is load-bearing: otherwise
                # this module's Environment list renders BEFORE the upstream
                # module's list (deployed unit: MEMORY_LIMIT=2GB at line 19,
                # POOL_SIZE=5 at line 22) and systemd takes the last value
                # (nix eval 16:52: POOL_SIZE=5 at index 2, =12 last at 29).
                Environment = lib.mkAfter [
                  "MONITOR365_SERVER__MEMORY_LIMIT=2GB"
                  "MONITOR365_SERVER__ANALYTICS_FAST_INTERVAL_SECS=1800"
                  "MONITOR365_SERVER__ANALYTICS_SLOW_INTERVAL_SECS=3600"
                  "MONITOR365_SERVER__POOL_SIZE=12"
                ];
                MemoryMax = lib.mkForce "4G";
                MemoryHigh = lib.mkForce "3G";
              }
              ioTier.heavyDB
            ];
          };
        })

        # ── Parquet event/audio archives on the HDD pool (2026-11-21) ──
        # Owner directive: mic monitoring live, audio stored on the HDD
        # pool. Upstream's hourly cleanup task archives every event older
        # than ARCHIVAL_CUTOFF_DAYS (90, hardcoded in crates/server) to
        # <parent-of-DB>/archives/events_<ts>.parquet — payload column
        # included, so mic_monitor snippets and audio_stream captures
        # (μ-law base64 inside events) survive. BindPaths redirects that
        # exact path onto the pool subvol: no upstream change, no lock
        # float of the 199G-target repo, reversible in one line. The
        # server process still "sees" $stateDir/archives; the bytes land
        # on /mnt/pool. Mount gating: a detached DAS fails the server
        # loudly via RequiresMountsFor (same posture as the agent's pool
        # buffer) instead of silently skipping archives while retention
        # still deletes — and the eval audit (226 class) would refuse an
        # ungated /mnt ReadWritePaths entry anyway.
        # NOTE: the root-run backup unit has its OWN namespace (no
        # BindPaths) and only walks maxdepth-1 *.backup_* files in
        # stateDir — it never sees or touches the archives bind.
        (lib.mkIf serverCfg.enable {
          systemd.services.monitor365-server = {
            unitConfig.RequiresMountsFor = [ poolArchivesDir ];
            serviceConfig = {
              BindPaths = [ "${poolArchivesDir}:${serverCfg.stateDir}/archives" ];
              # Lists concatenate with upstream's ReadWritePaths = [ stateDir ].
              ReadWritePaths = [ poolArchivesDir ];
            };
          };

          # Provisioned like poolBackupDir (tmpfiles-setup runs after
          # local-fs: the nofail pool mount precedes it; shadow-dir risk
          # only while the DAS is absent at boot, and the mount-gated
          # server never writes through an unmounted /mnt/pool).
          systemd.tmpfiles.rules = [
            "d ${poolArchivesDir} 0750 monitor365-server monitor365-server -"
          ];
        })

        # Server health watchdog: detects DuckDB pool deadlock and other
        # degraded-but-alive states. The server's Restart=always only fires
        # when the process EXITS — a pool deadlock keeps the process running
        # (consuming ~1 core of CPU on retry loops) while every query fails.
        #
        # This watchdog performs two checks:
        #   1. /health endpoint returns 200 within 10s (catches process-level
        #      degradation, TCP backlog exhaustion from CPU saturation)
        #   2. Journal "pool acquire failed" error count in last 5 min > 20
        #      (catches DuckDB pool deadlock even when /health doesn't require
        #      a DB connection)
        #
        # Without this, a pool deadlock persisted for 14+ hours (2026-08-04
        # incident) because the process never exited and no health check
        # existed for the server (only the agent had a watchdog).
        (lib.mkIf serverCfg.enable {
          systemd.services.monitor365-server-watchdog = {
            description = "Monitor365 server health watchdog";
            after = [ "monitor365-server.service" ];
            serviceConfig = lib.mkMerge [
              # 1G (2026-12-10, was unbounded): the step-2 journalctl sweep
              # charges page cache to the cgroup; an unbounded oneshot on a
              # timer re-read the journal cold every run with no ceiling and
              # no timeout (unit-budget thrash, stability.md).
              (harden { MemoryMax = "1G"; })
              {
                Type = "oneshot";
                TimeoutStartSec = "2min";
              }
            ];
            path = [
              pkgs.systemd
              pkgs.curl
              pkgs.coreutils
            ];
            script = ''
              SERVER_HEALTH="http://localhost:${toString ports.monitor365-server}/health"

              # State of the previous run, read from this unit's own journal:
              # a failure restarts nothing until a second run (5 min later)
              # also fails. Scans hold every DuckDB pool connection for
              # minutes (live 2027-01-02: 12/12, pool_idle=0 during a fast
              # tick) and /health's two 10 s pool acquires then answer 503;
              # restarting mid-scan re-arms every loop's first tick (14-15 GB
              # re-read) and cannot shorten the scan. A real deadlock persists
              # across runs.
              PREV_STATE=$(journalctl -u monitor365-server-watchdog.service --since "15 min ago" --no-pager -o cat --grep "state=" 2>/dev/null | tail -n 1 || true)
              note_failure() {
                case "$PREV_STATE" in
                  *"state=failed"*)
                    echo "monitor365-server-watchdog: state=restarted $1 — second consecutive failed run, restarting server"
                    systemctl restart monitor365-server.service || true
                    ;;
                  *)
                    echo "monitor365-server-watchdog: state=failed $1 — first failed run in 15 min, not restarting (a scan may hold the pool)"
                    ;;
                esac
                exit 0
              }

              # 1. Is the server process active?
              if ! systemctl is-active --quiet monitor365-server.service; then
                echo "monitor365-server-watchdog: server is NOT active — resetting start-limit and starting"
                systemctl reset-failed monitor365-server.service 2>/dev/null || true
                systemctl start monitor365-server.service || true
                exit 0
              fi

              # 2. Does /health return 200 within 10s?
              # Pool deadlock causes /health to return 500 or time out.
              # The 10s timeout matches the DuckDB pool acquire timeout.
              HTTP_CODE=$(curl -sf -m 10 -o /dev/null -w "%{http_code}" "$SERVER_HEALTH" 2>/dev/null || echo "000")
              if [ "$HTTP_CODE" != "200" ]; then
                # Startup grace: a Type=simple server is "active" before it
                # listens, and after an unclean shutdown the DuckDB open needs
                # minutes on a cold cache. A probe that is refused or slow
                # while the start is this young is a server still opening its
                # DB, not a wedge (2026-12-02: a refused probe here restarted
                # a 28s-old and a 20s-old server and threw that work away).
                # An unreadable timestamp falls through to the restart.
                STARTUP_GRACE_SECS=300
                STARTED_AT=$(systemctl show -p ActiveEnterTimestamp --value monitor365-server.service 2>/dev/null || true)
                # `date -d ""` is today's midnight, not an error: an empty reading must not reach date
                STARTED_EPOCH=""
                case "$STARTED_AT" in ""|n/a) ;; *) STARTED_EPOCH=$(date -d "$STARTED_AT" +%s 2>/dev/null || true) ;; esac
                case "$STARTED_EPOCH" in *[!0-9]*|"") STARTED_EPOCH=0 ;; esac
                START_AGE=$(( $(date +%s) - STARTED_EPOCH ))
                if [ "$START_AGE" -lt "$STARTUP_GRACE_SECS" ]; then
                  echo "monitor365-server-watchdog: /health not answering yet (HTTP $HTTP_CODE), server started ''${START_AGE}s ago, inside the ''${STARTUP_GRACE_SECS}s startup grace, not restarting"
                  exit 0
                fi
                # One failed 10 s probe is not a wedge: /health pings DuckDB
                # twice, and the fast/slow analytics loops hold pool
                # connections for minutes on a slow disk. Live 2027-01-02:
                # nine watchdog runs restarted a healthy-but-scanning server
                # (restarts at 12:08/12:18/12:28 and 14:04; each restart
                # re-armed the immediate first-tick scans and the next probe
                # failed again — a restart loop, ~14 GB re-read per cycle).
                # A restart cannot shorten a scan, so confirm with a second
                # probe before acting (the owner-decision question in
                # docs/todo/services.md, evidence 2027-01-02).
                sleep 20
                HTTP_CODE=$(curl -sf -m 30 -o /dev/null -w "%{http_code}" "$SERVER_HEALTH" 2>/dev/null || echo "000")
                if [ "$HTTP_CODE" != "200" ]; then
                  note_failure "health check failed twice (HTTP $HTTP_CODE)"
                fi
                echo "monitor365-server-watchdog: first /health probe failed, confirmation probe returned 200 — not restarting"
              fi
              PREV_STATE="state=ok"

              # 3. DuckDB pool exhaustion detection via journal.
              # The /health endpoint might not require a DB connection, so it
              # can return 200 even when the pool is locked. This secondary
              # check counts "pool acquire failed" errors in the last 5 min.
              # Threshold: 21 errors/5min = ~4/min (one every ~15s). Normal
              # operation has zero. Pool deadlock generates 10+/min.
              #
              # Performance: --grep filters INSIDE journalctl (avoids serializing
              # + piping all entries through grep), and -n 21 caps the output so
              # journalctl stops reading once it finds 21 matches (early
              # termination in the error case). Without --grep, this command read
              # 270+ MB and burned 98% CPU every 5 minutes because it serialized
              # every journal entry through a pipe.
              POOL_ERRORS=$(journalctl --grep "pool acquire failed" -u monitor365-server.service --since "5 min ago" -n 21 --no-pager --output cat 2>/dev/null | wc -l)
              if [ "''${POOL_ERRORS:-0}" -ge 21 ]; then
                note_failure ">=21 pool acquire failures in last 5 min"
              fi

              echo "monitor365-server-watchdog: state=ok"
              echo "monitor365-server-watchdog: server healthy (HTTP 200, ''${POOL_ERRORS:-0} pool errors in 5 min)"
            '';
          };

          systemd.timers.monitor365-server-watchdog = {
            description = "Periodic Monitor365 server health check";
            wantedBy = [ "timers.target" ];
            timerConfig = {
              OnBootSec = "3min";
              OnUnitActiveSec = "5min";
            };
          };
        })

        # Display discovery: the upstream module's start script uses pgrep to
        # find the displayUser's compositor PID, reads DISPLAY, WAYLAND_DISPLAY,
        # XAUTHORITY, XDG_RUNTIME_DIR, DBUS_SESSION_BUS_ADDRESS from
        # /proc/<pid>/environ, and exports them before exec. This is verified
        # working — the heredoc command-substitution correctly propagates exports
        # to the exec'd binary (the prior "subshell issue" diagnosis was wrong:
        # the real blockers were ProtectProc=invisible hiding niri's PID, now
        # fixed via mkForce "default", and the service starting before login).
        #
        # Graphical input collectors (keystroke, mouse) need /dev/input/event*
        # read access — the input group grants this. Camera needs the video group
        # for V4L2 device access.
        #
        # Timing: monitor365 starts at boot (default.target) before any graphical
        # session. Graphical collectors fail 3 times and are "permanently disabled"
        # for the process lifetime. A systemd path unit below restarts the agent
        # when the Wayland socket appears (user login), re-running display
        # discovery so collectors initialize correctly.
        (lib.mkIf (systemAgentCfg.enable && systemAgentCfg.displayUser != null) {
          systemd = {
            services.monitor365 = {
              serviceConfig.ProtectProc = lib.mkForce "default";
            };

            # Restart the agent when the user's Wayland session appears so
            # display discovery runs after login (the service starts at boot
            # before niri exists, leaving graphical collectors disabled until
            # restart). Uses uid 1000 — deterministic on evo-x2 (SDDM+niri,
            # primary user lars). Update if a multi-host deployment is added.
            #
            # PathChanged (not PathExists!) is CRITICAL: PathExists re-fires in
            # a tight loop during deploy — the file already exists, the service
            # exits 0, systemd re-evaluates the condition, fires again → 8
            # starts in 1 second → start-limit-hit on both the service AND the
            # path unit. PathChanged only fires when the file is CREATED or
            # MODIFIED, not when the path unit starts with the file already
            # present. During deploy (user logged in), the socket doesn't change
            # → no trigger. After boot (user logs in), the socket is created →
            # triggers once → agent restarts with display discovery.
            #
            # The oneshot script adds a 60s debounce to handle niri bouncing
            # the Wayland socket during DRM zombie recovery.
            paths.monitor365-graphical-restart = {
              description = "Restart Monitor365 agent when graphical session starts";
              wantedBy = [ "paths.target" ];
              pathConfig = {
                PathChanged = "/run/user/1000/wayland-1";
                Unit = "monitor365-graphical-restart.service";
              };
            };

            services.monitor365-graphical-restart = {
              description = "Restart Monitor365 agent after graphical session starts";
              serviceConfig = {
                Type = "oneshot";
              };
              script = ''
                # Skip if the service is not running (start-limit-hit, dead, etc.)
                if ! ${pkgs.systemd}/bin/systemctl is-active --quiet monitor365.service; then
                  echo "monitor365-graphical-restart: agent not active, skipping restart (watchdog will recover)"
                  exit 0
                fi

                # Skip if the agent was started less than 60s ago (debounce:
                # prevents rapid-restart storm during niri Wayland socket bounce)
                AGENT_UPTIME=$(${pkgs.systemd}/bin/systemctl show -p ActiveEnterTimestamp --value monitor365.service 2>/dev/null) || true || true
                if [ -n "$AGENT_UPTIME" ]; then
                  NOW=$(${pkgs.coreutils}/bin/date +%s)
                  STARTED=$(${pkgs.coreutils}/bin/date -d "$AGENT_UPTIME" +%s 2>/dev/null || echo 0)
                  if [ "$STARTED" -gt 0 ]; then
                    ELAPSED=$((NOW - STARTED))
                    if [ "$ELAPSED" -lt 60 ]; then
                      echo "monitor365-graphical-restart: agent started ''${ELAPSED}s ago, skipping (debounce <60s)"
                      exit 0
                    fi
                  fi
                fi

                echo "monitor365-graphical-restart: restarting agent for display discovery"
                ${pkgs.systemd}/bin/systemctl restart monitor365.service
              '';
            };
          };

          # Grant device access for graphical input + camera collectors.
          users.users.monitor365.extraGroups = [
            "input" # keystroke + mouse (/dev/input/event*)
            "video" # camera (V4L2 /dev/video*)
          ];
        })

        # Service-integration registry entries: the agent/server Gatus
        # checks, the server backup-freshness row, system-health monitoring
        # of both units, and the Monitor365 tile. The monitor vHost STAYS
        # hand-written in caddy.nix (SSO-conditional @noCache custom
        # block — beyond the registry's plain/protected seam). Replaces
        # rows in gatus-config.nix / homepage.nix / configuration.nix.
        (lib.optionalAttrs (options ? services.integration) {
          services.integration = {
            monitor365 = {
              inherit (systemAgentCfg) enable;
              vHost.layer = "none";
              monitored = true;
              checks = [
                {
                  name = "Monitor365 System Agent";
                  group = "Monitoring";
                  url = "http://localhost:${toString ports.monitor365-metrics}/metrics";
                  interval = "60s";
                  conditions = [
                    "[STATUS] == 200"
                    "[BODY] == pat(*collector_cycles*)"
                  ];
                  alert = "Monitor365 system agent down — headless device telemetry collector not running";
                }
                {
                  name = "Monitor365 Cloud Sync Health";
                  group = "Monitoring";
                  url = "http://localhost:${toString ports.monitor365-metrics}/metrics";
                  interval = "2m";
                  # Gatus 5.36.0 cannot do numeric comparison on Prometheus text
                  # metrics ([BODY].jsonpath is broken, pat() is presence-only),
                  # so this is a LIVENESS check: the sync subsystem is ACTIVE iff
                  # the metrics it sets on EVERY sync cycle are present.
                  # cloud_sync_upload_backlog_size (upstream upload.rs, set
                  # unconditionally each cycle) and cloud_sync_cycle_duration
                  # (upstream sync_loop.rs, recorded at the end of every cycle;
                  # the summary renders cloud_sync_cycle_duration_count) are both
                  # per-cycle emissions.
                  # The previous condition cloud_sync_consecutive_failures went
                  # permanently red 2026-11-25: pinned upstream rev 18ed4b70 sets
                  # that gauge ONLY on failure paths (no success-path reset), so a
                  # healthy agent NEVER emits it — same trap class as the
                  # 2026-08-06 rejected-events counter (emitted only when > 0).
                  # For VALUE-based alerting (backlog > N threshold), wire
                  # Prometheus/SigNoz to scrape this endpoint and add an alert
                  # rule there.
                  conditions = [
                    "[STATUS] == 200"
                    "[BODY] == pat(*cloud_sync_upload_backlog_size*)"
                    "[BODY] == pat(*cloud_sync_cycle_duration_count*)"
                  ];
                  alert = "Monitor365 cloud sync subsystem not emitting metrics — agent may have stopped syncing (circuit breaker open, auth failure, or crash loop). Check: journalctl -u monitor365 -n 50";
                }
              ];
            };
            monitor365-server = {
              inherit (serverCfg) enable;
              subdomain = "monitor";
              port = ports.monitor365-server;
              # Custom vHost (SSO-conditional @noCache headers) stays
              # hand-written in caddy.nix — registry layer "none" keeps the
              # DNS record + tile href while caddy owns the proxy.
              vHost.layer = "none";
              monitored = true;
              backup = {
                # Only meaningful while the server runs — a disabled service
                # must not fire permanent stale-backup alerts (entry enable
                # gates the fan-out, same as the old configuration.nix
                # optionalAttrs row).
                directory = "/var/lib/monitor365-server";
                filePattern = "*.backup_*.db";
                maxAgeHours = 25;
              };
              checks = [
                {
                  name = "Monitor365 Server";
                  group = "Monitoring";
                  url = "http://localhost:${toString ports.monitor365-server}/health";
                  interval = "60s";
                  conditions = [
                    "[STATUS] == 200"
                    "[RESPONSE_TIME] < 500"
                  ];
                  alert = "Monitor365 server down — device telemetry unavailable";
                }
                {
                  name = "Monitor365 Bootstrap";
                  group = "Monitoring";
                  url = "http://localhost:${toString ports.monitor365-server}/health/bootstrap";
                  interval = "5m";
                  conditions = [
                    "[STATUS] == 200"
                    "[BODY].bootstrapped == true"
                  ];
                  alert = "Monitor365 bootstrap incomplete — tenant/SSO provisioning may have failed on first boot";
                }
                {
                  name = "Monitor365 UI";
                  group = "Monitoring";
                  url = "http://localhost:${toString ports.monitor365-server}/ui/";
                  interval = "5m";
                  conditions = [
                    "[STATUS] == 200"
                    "[BODY] == pat(*<html*)"
                  ];
                  alert = "Monitor365 UI not serving — WASM dashboard missing";
                }
                {
                  name = "Monitor365 External";
                  group = "Monitoring";
                  url = "https://monitor.${domain}/health";
                  interval = "2m";
                  conditions = [
                    "[STATUS] == 200"
                    "[RESPONSE_TIME] < 1000"
                  ];
                  alert = "Monitor365 external endpoint down — reverse proxy or TLS issue";
                }
                {
                  name = "Monitor365 Agent Connected";
                  group = "Monitoring";
                  url = "http://localhost:${toString ports.monitor365-server}/health";
                  interval = "60s";
                  conditions = [
                    "[STATUS] == 200"
                    # Gatus 5.36.0's [BODY].jsonpath is broken — use pat() instead.
                    # Match "connected (N devices)" where N >= 1. The [1-9] character
                    # class ensures at least one digit from 1-9 (excludes 0 devices).
                    # NOTE: Gatus pat() uses glob, NOT regex — do NOT prefix with ?
                    # (glob ? = single-char wildcard, which would consume the digit).
                    "[BODY] == pat(*connected ([1-9]* devices)*)"
                  ];
                  alert = "Monitor365 agent not connected to server — API key desync or agent crash";
                }
              ];
              oidc = {
                # Native OIDC via Monitor365's built-in SSO support.
                # PKCE (S256) is required by Monitor365's authorize flow.
                name = "Monitor365";
                clientId = "monitor365";
                launchURL = "https://monitor.${domain}";
                callbackURLs = [ "https://monitor.${domain}/v1/auth/sso/callback" ];
                pkceEnabled = true;
              };
              homepage = {
                name = "Monitor365";
                group = "Monitoring";
                description = "Device Monitoring Agent";
                # The product's own mark (assets/monitor365-logo.svg, mirrored
                # from the monitor365 repo by scripts/logo.py) — the tile used
                # to borrow uptime-kuma's icon.
                icon = "monitor365.svg";
              };
            };
          };
        })
        (lib.optionalAttrs (options ? services.papdashboard) {
          # One app icon per Services tile. The dashboard-icons pack has no
          # monitor365 mark, and an absolute URL would depend on the monitored
          # server being up (plus PapDashboard's img-src policy). Copy the mark
          # into PAP_ICONS_DIR instead — the tile then renders the product's
          # real logo from the Nix store, with no runtime dependency.
          # The attribute name IS the served file name (and what the tile's
          # `icon` references), so it must keep the image extension.
          services.papdashboard.extraIcons."monitor365.svg" = ../../../assets/monitor365-logo.svg;
        })
      ];
    };
}
