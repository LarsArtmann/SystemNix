# Offsite Borg leg: Hetzner StorageBox (BX11, 1 TB) over SSH port 23.
#
# Third copy for 3-2-1 (btrbk snapshots = same-disk, HDD pool = same-chassis).
# Decision + rationale: docs/research/hetzner-storagebox-borgbackup.md.
# Client-side repokey-blake2 means Hetzner sees only opaque ciphertext.
#
# GO-LIVE IN PROGRESS (enable = true since 2026-11-03): sops placeholders
# filled, host key pinned, key-only auth proven rc=0 2026-11-04
# (docs/todo/storage.md "Offsite Borg go-live inputs"). The whole module
# (units, sops secrets, backup-coordination row) only materializes when
# services.offsite-borg.enable is true. Go-live checklist:
# docs/services/offsite-borg.md.
#
# Sizing doctrine (BX11 is 1 TB): the job MUST exclude rebuildable trees
# (/data ai/models/Steam/llamacpp ~700 G, code trees backed by GitHub,
# btrfs receive mirrors + restic repo on the pool) and btrbk snapshot trees
# (/data/.snapshots — the 2026-11-04 pre-seed audit's 13 T dotdir trap,
# invisible to plain `ls`) so the irreplaceable set
# (home, /etc, service data, app dumps) fits with dedup + prune headroom.
# Upgrade BX11 → BX21 if the irreplaceable set passes ~800 G — first-run
# `borg create --stats` output is the measurement (docs/todo/storage.md
# retention/sizing row).
{
  config,
  lib,
  options,
  pkgs,
  ...
}:
let
  inherit (import ../../../lib/default.nix lib)
    onFailure
    harden
    ioTier
    serviceOneshotDefaults
    ;
  cfg = config.services.offsite-borg;
  jobUnit = "borgbackup-job-hetzner";

  # Restore-drill env-path pin: the drill's real mode hand-writes the
  # rendered env path (a plain repo script cannot interpolate the
  # template), so its exact BORG_ENV_FILE default is pinned to the sops
  # template path by the assertion below — if the literal drifts,
  # `nix flake check` fails naming the expected literal instead of the
  # drill silently sourcing a stale path mid-incident. Deliberately
  # TOP-LEVEL (not inside the mkIf below): when the template is declared
  # it pins the template's exact .path (catches overrides); while the
  # module is dormant it pins the sops-nix default shape so the guard
  # still fires in the default gate (proven: an in-mkIf placement passed
  # flake check on a drifted script).
  inherit (cfg) drillScript;
  borgEnvRenderPath =
    if options ? sops.templates && config.sops.templates ? "borg-env" then
      config.sops.templates."borg-env".path
    else
      "/run/secrets/rendered/borg-env";
  drillEnvLiteral = ''BORG_ENV_FILE="''${BORG_ENV_FILE:-${borgEnvRenderPath}}"'';
in
{
  options.services.offsite-borg = {
    enable = lib.mkEnableOption "offsite Borg backup to the Hetzner StorageBox";

    drillScript = lib.mkOption {
      type = lib.types.str;
      description = ''
        Contents of the restore-drill script, pinned by the env-path
        assertion in this module. Overridable so the
        borg-restore-drill-fixture can inject a drifted script inline
        instead of round-tripping through builtins.toFile (an un-rooted
        store path that GC evicts under eval-only gates).
      '';
      default = builtins.readFile ../../../scripts/borg-restore-drill.sh;
    };

    paths = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      description = ''
        Source trees for the offsite archive (owner-set 2026-11-04):
        /home/lars (user data), /etc (mutable config + host keys — the
        sops-age DR bootstrap, ~1.2 M), and the pool's app-dump +
        irreplaceable service dirs. /data was REMOVED by owner decision
        (rebuildable-dominated: gcs-staging/docker/ai-remainder cut; seed
        ~646 G) — the /data excludes below stay as guard rails if it ever
        returns to paths.
      '';
      default = [
        "/etc"
        "/home/lars"
        "/mnt/pool/backups"
        "/mnt/pool/services/immich"
        "/mnt/pool/services/paperless"
        # Kanyu's Grimmory ebook library + DB dumps (3-2-1 copy)
        "/mnt/pool/services/grimmory"
        "/mnt/pool/backups/grimmory"
      ];
    };

    exclude = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      description = ''
        Borg exclude patterns (exact absolute paths). Everything here is
        rebuildable or a redundant local copy — keeping them out is what
        makes the 1 TB BX11 budget work.
      '';
      default = [
        # /data dotdir traps (2026-11-04 pre-seed audit): .snapshots is the
        # btrbk point-in-time tree, ~13 T nominal — archiving it would
        # duplicate every live /data path N times over. .Trash-1000 is the
        # same freedesktop-trash class as the home Trash exclude below
        # (deleted content does not ride the offsite seed).
        "/data/.snapshots"
        "/data/.Trash-1000"
        # /data rebuildables (blueprint sizing list: ai 291 G + models 210 G
        # + Steam 106 G + llamacpp 92 G — model weights re-pull, Steam
        # re-downloads; save-game/compatdata exceptions are the owner's
        # call, tracked in docs/todo/storage.md).
        "/data/ai/models"
        "/data/ai/cache"
        "/data/ai/venv-anime-comic"
        "/data/models"
        "/data/SteamLibrary"
        "/data/cache"
        "/data/tmp-bench"
        # Home tool/rebuildable trees. Code lives on GitHub (pushed repos,
        # incl. private); the 2026-08-22 freeze history also makes a nightly
        # full re-read of the projects tree an IO-storm generator.
        "/home/lars/.cache"
        "/home/lars/projects"
        "/home/lars/forks"
        "/home/lars/worktrees"
        "/home/lars/go"
        "/home/lars/immich-temp"
        "/home/lars/.local/share/Trash"
        # monitor365 helper screenshot originals (2027-01-02): full-res screen
        # captures, 51 GB in 34 days on the NVMe root; the helper writes to the
        # pool subvolume /mnt/pool/services/monitor365-helper now (outside
        # backed-up paths) — guards the default path against a 2 GB/day fallback.
        "/home/lars/.local/state/monitor365-helper"
        # Mount points under the home path. Borg crosses filesystem
        # boundaries inside a backed-up path, so a mount there joins the
        # archive unless this list covers it (the mount audit below holds
        # every declared mount to that). ~/tmp is agent scratch and the
        # Go-cache redirect on the Samsung (610 G used on 2026-12-10); ~/mnt
        # holds foreign disks mounted by hand, which no evaluation sees: the
        # 2026-12-10 first seed read an 8 TiB sparse Docker image behind it
        # and began uploading an APFS volume through apfs-fuse, whose failed
        # reads return zeros.
        "/home/lars/tmp"
        "/home/lars/mnt"
        # Pool btrbk receive mirrors: full local copies of @ and /data
        # (local redundancy, not offsite content — and the /data leg is
        # EIO-corrupt, so reading it would fail the job outright).
        "/mnt/pool/backups/root"
        "/mnt/pool/backups/data"
        # The restic repo IS the dumps backed up directly by this job —
        # archiving it would double-store everything with ~0 dedup.
        "/mnt/pool/backups/restic-app-dumps"
        # Forgejo mirror repos are re-mirrorable from GitHub (forgejo
        # is the READ mirror; the origin never dies with this host).
        "/mnt/pool/backups/forgejo-subvol"
        # Paperless: derived/redundant subtrees (export = pre-PG copy of
        # media; index/llm_index = rebuildable search indexes; trash =
        # deleted docs; consume = staging).
        "/mnt/pool/services/paperless/export"
        "/mnt/pool/services/paperless/index"
        "/mnt/pool/services/paperless/llm_index"
        "/mnt/pool/services/paperless/trash"
        "/mnt/pool/services/paperless/consume"
        # Immich derivatives (re-generable from the originals; the
        # originals + DB dump stay included).
        "/mnt/pool/services/immich/thumbs"
        "/mnt/pool/services/immich/encoded-video"
      ];
    };

    startAt = lib.mkOption {
      type = lib.types.str;
      description = "systemd OnCalendar for the nightly run (staggered after the pool dump/restic window).";
      default = "*-*-* 06:30:00";
    };

    pruneKeep = lib.mkOption {
      type = lib.types.attrsOf lib.types.int;
      description = ''
        Borg prune retention (blueprint defaults). Deliberately
        conservative — dedup makes generous retention cheap, and the
        final retention policy is still an owner decision
        (docs/todo/storage.md).
      '';
      default = {
        daily = 7;
        weekly = 4;
        monthly = 6;
      };
    };

    crossedMounts = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      description = ''
        Mount points under `paths` whose data belongs in the archive. Borg
        crosses filesystem boundaries, and the mount audit requires every
        declared mount under a backed-up path to be either excluded or
        listed here, so a new mount cannot join or leave the archive
        without a decision in the tree.
      '';
      default = [ ];
    };
  };

  config = lib.mkMerge [
    # Forced by `nix flake check` (pre-commit + CI) — scheduled-tasks.nix
    # self-assertion pattern. UNCONDITIONAL branch: the guard must fire in
    # the default gate while the module is still dormant (an in-mkIf
    # placement passed flake check on a drifted script).
    {
      assertions = [
        {
          assertion = lib.hasInfix drillEnvLiteral drillScript;
          message = ''
            borg-restore-drill env-path pin: scripts/borg-restore-drill.sh no
            longer defaults BORG_ENV_FILE to the rendered sops template path
            (${borgEnvRenderPath}). A plain repo script cannot interpolate
            config.sops.templates."borg-env".path, so the literal is pinned by
            this assertion — update the drill's BORG_ENV_FILE default to
            BORG_ENV_FILE="''${BORG_ENV_FILE:-${borgEnvRenderPath}}" (or flake-wrap the
            drill to interpolate at build time; see docs/todo/storage.md).
          '';
        }
        {
          # The drill and the job unit must name this host the same way in
          # borg's locks, or neither takes over a lock the other leaves
          # behind (the job sets BORG_HOST_ID in backup.nix).
          assertion = lib.hasInfix "BORG_HOST_ID" drillScript;
          message = ''
            borg-restore-drill host-id pin: scripts/borg-restore-drill.sh no
            longer sets BORG_HOST_ID, so the drill names this host by its
            MAC address while the job unit names it by its host name; add
            # export BORG_HOST_ID="''${BORG_HOST_ID:-$(hostname -s)}" beside the
            # drill's BORG_REPO export.
          '';
        }
      ];
    }
    (lib.mkIf cfg.enable (
      let
        # Rendered sops template (root-owned 0400): BORG_REPO=<user>@<host>:…
        # EnvironmentFile entries override the unit's static Environment=, so
        # the rendered value wins over the placeholder `repo` below at
        # runtime. Interpolated via the template's .path — never the literal
        # /run/secrets-rendered path (audit-textfile-tmp rule).
        envPath = config.sops.templates."borg-env".path;

        # The job's ssh, the key pre-flight and the restore drill all read
        # this file: the borg-ssh-key template, newline-terminated.
        sshKeyPath = config.sops.templates."borg-ssh-key".path;

        # Fail fast with the go-live pointer while the repo target is still
        # the placeholder (google-sync-config-check pattern) — without this,
        # a go-live deploy with an unfilled secret degrades into an opaque
        # ssh "Could not resolve hostname" failure instead of instructions.
        goliveCheck = pkgs.writeShellScript "borg-offsite-golive-check" ''
          if grep -q "PLACEHOLDER" "${envPath}"; then
            echo "offsite-borg: BORG_REPO is still the go-live placeholder."
            echo "Go-live checklist: docs/services/offsite-borg.md"
            echo "  sops platforms/nixos/secrets/borg.yaml   (borg_repo, borg_known_hosts)"
            echo "  services.offsite-borg.enable = true + nix run .#deploy"
            exit 1
          fi
        '';

        # Fail fast with the cause when the stored key cannot be loaded. The
        # job spent every night from 2026-11-17 on a bare "Load key: invalid
        # format" plus "Permission denied", which names neither the secret nor
        # the fix. ssh-keygen runs the same parser as the job's ssh, so this
        # pre-flight gates exactly what gated the real connection.
        keyCheck = pkgs.writeShellScript "borg-offsite-key-check" ''
          key=${sshKeyPath}
          if ! err="$(${pkgs.openssh}/bin/ssh-keygen -y -P "" -f "$key" 2>&1 >/dev/null)"; then
            echo "offsite-borg: the sops secret borg_ssh_key is not a loadable private key ($err)."
            echo "No archive leaves this host until it loads (the job cannot authenticate)."
            echo "The rendered file is newline-terminated by the borg-ssh-key template, so the stored bytes are unusable."
            echo "Fix: store a complete OpenSSH private key file in the borg_ssh_key secret (docs/agents/secrets.md,"
            echo "never a key on a command line), install its public half on the StorageBox (install-ssh-key),"
            echo "then nix run .#deploy."
            exit 1
          fi
        '';

        # Borg crosses filesystem boundaries inside a backed-up path, so a
        # mount point under one of `paths` joins the archive unless an
        # exclude covers it. The 2026-12-10 first seed spent nine hours on
        # an 8 TiB sparse image behind such a mount and then began
        # uploading the disk it sat on. A declared mount is therefore
        # excluded or listed in `crossedMounts`; a new one fails the
        # evaluation until it is classified.
        mountPoints = lib.attrNames config.fileSystems ++ map (mount: mount.where) config.systemd.mounts;
        mountsUnderPaths = lib.concatMap (
          path:
          map (mount: { inherit path mount; }) (
            lib.filter (mount: lib.hasPrefix (path + "/") mount) mountPoints
          )
        ) cfg.paths;
        isExcluded = mount: lib.any (ex: mount == ex || lib.hasPrefix (ex + "/") mount) cfg.exclude;
        unclassifiedMounts = lib.filter (
          entry: !isExcluded entry.mount && !lib.elem entry.mount cfg.crossedMounts
        ) mountsUnderPaths;
      in
      {
        # OpenSSH refuses a private key file whose last line is not
        # newline-terminated (10.6: "Load key: invalid format"), which cost
        # every fire from go-live to 2026-12-03. Every evo-x2 build evaluates
        # this, so a template that drops the newline fails the deploy build
        # itself. The path is pinned because the restore drill reads it as a
        # literal.
        assertions = [
          {
            assertion =
              lib.hasSuffix "\n" config.sops.templates."borg-ssh-key".content
              && sshKeyPath == "/run/secrets/borg_ssh_key";
            message = "offsite-borg: the borg-ssh-key sops template must end its content with a newline and own /run/secrets/borg_ssh_key (OpenSSH 10.6 refuses a key file without a final newline)";
          }
          {
            assertion = builtins.elem "--make-parent-dirs" (
              lib.splitString " " config.services.borgbackup.jobs.hetzner.extraInitArgs
            );
            message = "offsite-borg init-parent pin: the job's init must carry --make-parent-dirs (services.borgbackup.jobs.hetzner.extraInitArgs). The nixpkgs job script runs a plain borg init when the repository is missing, and borg creates the repository but never its parent directory: four fires from 2026-12-06 to 12-09 died on that while the StorageBox had no backups/ directory.";
          }
          {
            assertion = unclassifiedMounts == [ ];
            message = "offsite-borg mount audit: these mount points sit under a backed-up path and are neither excluded nor listed in services.offsite-borg.crossedMounts: ${
              toString (map (entry: "${entry.mount} (under ${entry.path})") unclassifiedMounts)
            }. Borg crosses filesystem boundaries, so each one silently joins the archive. Add it to `exclude` when it is rebuildable, or to `crossedMounts` when its data belongs in the archive.";
          }
        ];

        # nixpkgs borgbackup module owns the job unit + timer: its script
        # runs `borg init` when `borg list` fails, then create, rename,
        # prune and compact; ssh is on the unit's PATH. Its idle IO class
        # is overridden below.
        services.borgbackup.jobs.hetzner = {
          inherit (cfg) paths exclude startAt;
          # Remote-shaped placeholder so the unit gets remote handling (no
          # local-path mount wiring); overridden at runtime by the borg-env
          # EnvironmentFile.
          repo = "PLACEHOLDER@go-live.invalid:backups/evo-x2";
          environment = {
            # Dedicated deploy-style key from sops; fail closed on unknown host
            # keys (github knownHosts pin doctrine) until the StorageBox host
            # key is pinned into borg_known_hosts at go-live. -p 23 is
            # LOAD-BEARING: the repo string is scp-form (no port), so the port
            # can only come from here — StorageBox serves Borg on 23 ONLY
            # (port 22 is SCP/SFTP; blueprint protocol table), and the
            # ssh-keyscan -p 23 known_hosts pin is [host]:23-shaped, so a
            # default-port connect would refuse on the host-key lookup anyway.
            BORG_RSH = "ssh -p 23 -i ${sshKeyPath} -o IdentitiesOnly=yes -o StrictHostKeyChecking=yes -o UserKnownHostsFile=/run/secrets/borg_known_hosts";
            # Borg's chunk cache/config live on the Samsung hot tier — multi-GB
            # caches on @ would be pinned pool-side by btrbk snapshots forever
            # (emergency-reserve pinning doctrine). Cache loss is harmless
            # (rebuilt on the next run, at WAN-upload cost).
            BORG_CACHE_DIR = "/mnt/hot/borg/cache";
            BORG_CONFIG_DIR = "/mnt/hot/borg/config";
            # A stable name for this host in borg's locks. Unset, borg names
            # a host by its FQDN and python's uuid.getnode(); under the
            # unit's PATH that call finds no command to list interfaces and
            # returns a random MAC for every process, so a lock left by an
            # interrupted run read as another host's and was never taken
            # over: every night from 2026-12-13 to 12-22 ended in "Failed to
            # create/acquire the lock ... (timeout)". The restore drill sets
            # the same name (scripts/borg-restore-drill.sh); pinned by
            # offsite-borg-positive-render.
            BORG_HOST_ID = config.networking.hostName;
          };
          encryption.mode = "repokey-blake2";
          encryption.passCommand = "cat /run/secrets/borg_password";
          extraInitArgs = [ "--make-parent-dirs" ];
          # auto: skip incompressible chunks — the sources are already
          # zstd-compressed btrfs data (blueprint's zstd,9, with auto in front).
          compression = "auto,zstd,9";
          archiveBaseName = "evo-x2";
          persistentTimer = true;
          # 2027-01-02: the 06:30 fire backed up 414 GB over 8 h 41 m and then
          # `borg create` returned 1 for three "file changed while we backed
          # it up" warnings (crm ledger.db + -wal, .file-renamer/watcher.log).
          # nixpkgs defaults failOnWarnings = true, so the script stopped
          # before rename, prune and compact: the archive stayed *.failed and
          # retention never ran (.last_success untouched, OnFailure notified).
          # Warnings are expected on a live home directory; keep the archive
          # and let prune/compact run.
          failOnWarnings = false;
          # The cache/config dir must exist before the unit's mount namespace
          # is built (226/NAMESPACE class) — created by borg-offsite-dir below.
          readWritePaths = [
            "/mnt/hot/borg"
            "/var/lib/borg-offsite"
          ];
          prune.keep = cfg.pruneKeep;
        };

        # Mount-gated cache-dir bootstrap (miniflux-backup-dir pattern): the
        # nofail hot mount must be up, and the leaf dir must exist before the
        # job unit starts. Restarted by deploy.sh's provisioner loop.
        systemd.services.borg-offsite-dir = {
          description = "Create borg cache dir on the Samsung hot tier";
          wantedBy = [ "multi-user.target" ];
          unitConfig.RequiresMountsFor = [ "/mnt/hot" ];
          serviceConfig = lib.mkMerge [
            {
              Type = "oneshot";
              User = "root";
              RemainAfterExit = true;
            }
            (harden {
              MemoryMax = "128M";
              ReadWritePaths = [ "/mnt/hot" ];
            })
            # io-tier-coverage-audit: boot-gated unit → background BE/6,
            # matching its borg job's tier (mkdir on the Samsung hot tier).
            ioTier.background
            (serviceOneshotDefaults { })
          ];
          script = ''
            mkdir -p /mnt/hot/borg/cache /mnt/hot/borg/config
          '';
        };

        # SystemNix layer over the nixpkgs-rendered job unit.
        systemd.services.${jobUnit} = {
          inherit onFailure;
          after = [ "borg-offsite-dir.service" ];
          wants = [ "borg-offsite-dir.service" ];
          # Clean dependency failure when the hot tier or pool is detached —
          # never a mid-read failure and never a root-fs shadow dir.
          unitConfig.RequiresMountsFor = [
            "/mnt/hot"
            "/mnt/pool"
          ];
          startLimitBurst = 5;
          startLimitIntervalSec = 300;
          serviceConfig = lib.mkMerge [
            {
              # oneshot, not nixpkgs' implicit simple: ExecStartPost must run
              # AFTER create + prune + compact succeeded. Under simple the
              # marker was touched at job START, so a failed run still wrote
              # .last_success and backup_ever_succeeded read 1 (2026-11-16 and
              # 2026-11-25 06:30:00.07, 73 ms into runs that failed at +1 s).
              # Shape guard: offsite-borg-positive-render + the §13/§16 smoke.
              Type = "oneshot";
              EnvironmentFile = envPath;
              StateDirectory = "borg-offsite";
              # First run seeds the whole irreplaceable set over WAN.
              TimeoutStartSec = "2d";
              # 2027-01-02: a running create measured VmPeak 15.0 GiB with
              # 12.2 GiB swapped against this cap — the 4G budget, not
              # swappiness, pushed the job into zram. 24G leaves headroom.
              MemoryMax = "24G";
              # writeShellScript yields a SINGLE-FILE derivation: interpolate
              # the file path directly. lib.getExe AND lib.getExe' append
              # /bin/<name> onto a single-file drv and 203/EXEC every start
              # (the 2026-11-07 getExe' to getExe swap was a no-op; nine
              # nightly runs died 203/EXEC Nov 07-15, journal-verified,
              # backup_ever_succeeded stayed 0). Shape guard:
              # offsite-borg-positive-render asserts no "/bin/" infix.
              ExecStartPre = [
                "${goliveCheck}"
                "${keyCheck}"
              ];
              # Freshness marker for backup-coordination — only after create +
              # prune + compact all succeeded.
              ExecStartPost = "${pkgs.coreutils}/bin/touch /var/lib/borg-offsite/.last_success";
            }
            # Background IO tier (BFQ BE/6): chunking reads are local NVMe
            # work. nixpkgs renders IOSchedulingClass = "idle", which on this
            # box STARVES — an idle-class job only gets IO when nothing else
            # needs it, so a busy machine would keep the nightly job unread
            # for days and backup-coordination would page stale with no path
            # to green. BE/6 guarantees progress below every interactive tier
            # (lib/default.nix ioTier doctrine). mkForce required: plain
            # values collide with nixpkgs' idle.
            {
              IOSchedulingClass = lib.mkForce ioTier.background.IOSchedulingClass;
              IOSchedulingPriority = ioTier.background.IOSchedulingPriority;
            }
          ];
        };

        # Registry fan-out: freshness row feeds backup_healthy{backup="offsite-borg"}
        # + the aggregate "All Backups Healthy" Gatus check (the Gatus
        # registration for a daemon-less backup unit). No vHost/port — layer
        # "none" (restic-app-dumps shape).
        services.integration = lib.optionalAttrs (options ? services.integration) {
          offsite-borg = {
            vHost.layer = "none";
            # Fan the job unit into system-health's state metrics so a FAILED
            # job reaches Gatus → Discord within one 2m check cycle — the
            # notify-failure@ OnFailure template only covers the DESKTOP;
            # this entry is the Discord leg (borgbackup-job-hetzner is the
            # real unit name, not the entry name).
            unit = jobUnit;
            monitored = true;
            checks = [
              {
                name = "Offsite Borg Job Service";
                group = "Filesystem";
                url = "http://localhost:${toString config.services.prometheus.exporters.node.port}/metrics";
                interval = "2m";
                conditions = [
                  "[STATUS] == 200"
                  "[BODY] == pat(*system_service_state_failed{service=\"borgbackup-job-hetzner\"} 0*)"
                  "[BODY] == pat(*system_service_start_limit_hit{service=\"borgbackup-job-hetzner\"} 0*)"
                ];
                alert = "Offsite Borg job unit failed or start-limit hit — the third 3-2-1 copy is NOT landing. Check: journalctl -u borgbackup-job-hetzner -n 100 (go-live tripwire, StorageBox reachability, stale repo lock → borg break-lock, docs/services/offsite-borg.md).";
              }
            ];
            backup = {
              directory = "/var/lib/borg-offsite";
              filePattern = ".last_success";
              maxAgeHours = 25;
            };
          };
        };
      }
    ))
  ];
}
