# Runbook: docs/services/forgejo.md
# Forgejo self-hosted Git forge: GitHub sync, Actions runner, admin setup
_: {
  flake.nixosModules.forgejo =
    {
      pkgs,
      lib,
      config,
      options,
      utils,
      ...
    }:
    let
      inherit (config.users) primaryUser;
      cfg = config.services.forgejo;
      forgejoPkg = cfg.package;
      inherit (import ../../../lib/default.nix lib)
        harden
        serviceDefaults
        serviceOneshotDefaults
        onFailure
        ports
        ioTier
        mkDnsGate
        mkOidcGate
        mkFilesystem
        ;
      forgejoPort = config.services.forgejo.settings.server.HTTP_PORT;
      forgejoUrl = "http://localhost:${toString forgejoPort}";
      stateDir = config.services.forgejo.stateDir;
      forgejoBackupDir = "/mnt/pool/backups/forgejo";

      # Subvol backup freshness collector (2026-11-29): shared with the
      # projects leg (platforms/nixos/system/snapshots.nix). Completion is
      # the received subvolume's read-only flag, so an in-flight receive can
      # never page green. Contract + fixture:
      # scripts/subvol-backup-freshness.sh.
      subvolBackupFreshness = pkgs.writeShellApplication {
        name = "subvol-backup-freshness";
        runtimeInputs = [
          pkgs.coreutils
          pkgs.btrfs-progs
          pkgs.findutils
        ];
        text = builtins.readFile ../../../scripts/subvol-backup-freshness.sh;
      };

      # Catppuccin themes (Mocha matches the box-wide theme; Latte for light
      # pref; auto follows prefers-color-scheme). Each file is a small delta
      # that @imports the upstream theme (stable unhashed filename) and
      # overrides variables only. tmpfiles L+ symlinks them into the custom
      # dir on every activation; forgejo serves custom assets over built-ins.
      forgejoThemes = {
        "theme-catppuccin-auto.css" = ./_forgejo-themes/theme-catppuccin-auto.css;
        "theme-catppuccin-mocha.css" = ./_forgejo-themes/theme-catppuccin-mocha.css;
        "theme-catppuccin-latte.css" = ./_forgejo-themes/theme-catppuccin-latte.css;
      };

      # ui.THEMES audit: every listed entry must resolve to a served
      # theme-<name>.css or the picker 404s (the dead arc-green entry,
      # fixed 2026-09-23). Custom files come from forgejoThemes; upstream
      # files ship in the package data output (re-verify on package bumps).
      upstreamThemeNames = [
        "forgejo-auto"
        "forgejo-auto-deuteranopia-protanopia"
        "forgejo-auto-tritanopia"
        "forgejo-dark"
        "forgejo-dark-deuteranopia-protanopia"
        "forgejo-dark-tritanopia"
        "forgejo-light"
        "forgejo-light-deuteranopia-protanopia"
        "forgejo-light-tritanopia"
        "gitea-auto"
        "gitea-dark"
        "gitea-light"
      ];
      customThemeNames = map (file: builtins.head (builtins.match "theme-(.*)[.]css" file)) (
        builtins.attrNames forgejoThemes
      );
      listedThemes = lib.remove "" (lib.splitString "," (cfg.settings.ui.THEMES or ""));
      unbackedThemes = lib.subtractLists (upstreamThemeNames ++ customThemeNames) listedThemes;
      defaultTheme = cfg.settings.ui.DEFAULT_THEME or "";
      themeAuditErrors =
        lib.optionals (unbackedThemes != [ ]) [
          "ui.THEMES entries with no backing theme-<name>.css: ${lib.concatStringsSep ", " unbackedThemes} (custom files: forgejoThemes attrset; upstream set: ${forgejoPkg.name})"
        ]
        ++ lib.optionals (defaultTheme != "" && !builtins.elem defaultTheme listedThemes) [
          "ui.DEFAULT_THEME '${defaultTheme}' is not listed in ui.THEMES"
        ];
      # Dedicated Samsung-TLC subvolume storage (Set-B, 2026-09-18 staged-
      # primary plan docs/planning/2026-09-18_16-44_*). Inert until enabled.
      dedicated = config.services.forgejo.dedicatedSubvolume;
      # Code-search index dir (see the settings.indexer comment): plain dir
      # on the Samsung hot toplevel, deliberately outside the subvol.
      forgejoIndexDir = "/mnt/hot/forgejo-index";
      repoIndexerEnabled = cfg.settings.indexer.REPO_INDEXER_ENABLED or false;
      dataDirMountUnit = "${utils.escapeSystemdPath stateDir}.mount";
      # G1 migration marker: scripts/migrate-forgejo-subvol.sh `finalize`
      # touches this INSIDE the subvol after the delta-verify. Every stateful
      # family unit condition-gates on it, so a dedicated generation deployed
      # BEFORE finalize can never run against an empty/stale subvol (fresh
      # DB mint via adminSetup, phantom empty dump) — the family skips
      # cleanly instead: forgejo DOWN, loud, Gatus-visible (the module's
      # designed degradation for a bad mount, extended to a wrong mount).
      subvolMigratedMarker = "${stateDir}/.subvol-migrated";
      subvolMigratedCondition = lib.optionals dedicated [ subvolMigratedMarker ];
      hostName = config.networking.hostName;
      # The Docker labels left with Docker (2026-10-08) and `ubuntu-latest`
      # jobs queued by design until 2026-12-27, when the owner ruled the five
      # then-queued jobs (google-domain-detector, go-compliance, pingen-spike,
      # pim-sync) should run. `ubuntu-latest:host` aliases the GitHub default
      # label onto native execution on this host — no container runtime, the
      # same trust surface the `native` label already had (a repository that
      # may say `runs-on: native` may say `runs-on: ubuntu-latest`). Never
      # re-add a docker:// label without the Docker decision being revisited.
      runnerLabels = [
        "native:host"
        "ubuntu-latest:host"
        # The opt-out from the laptop (owner ruling 2026-12-28, "give broadwell
        # prio over evo-x2"): a job that needs this machine's paths or its
        # speed says `runs-on: evo-x2` and is never taken by broadwell.
        "evo-x2:host"
      ];
      runnerSettings = {
        # debug, not info: at info the runner journal is SILENT between task
        # receipt and the terminal UpdateTask — the 2026-10-11 dead-vs-alive
        # triage needed 3 probes (cgroup.procs, children, UpdateTask stream).
        # debug restores in-journal job progress (step Run/Success/Failure
        # markers + raw job output). Source-verified v13.2.1 noise analysis:
        # the poll loop logs NOTHING on an empty fetch (poller.go
        # `if len(tasks) == 0 { continue }`; fetch-round lines are Trace,
        # below debug) and reporter status rounds are Trace — the only added
        # volume is job-proportional (a handful of jobs/day here). The job
        # loggers only reach the journal because run.go installs NullLogger
        # unless the GLOBAL level is debug, so `log.job_level` alone cannot
        # do this.
        log.level = "debug";
        runner.capacity = 2;
        # Drain, don't force-cancel, in-flight tasks on a restart (was 0s —
        # every switch stop SIGTERM'd running jobs dead, 2026-10-26 switch
        # note "each restart also force-cancelled in-flight CI tasks"). 60s
        # lets short jobs finish; TimeoutStopSec=120s on the unit outlives the
        # wait so the drain is never cut to SIGKILL mid-wait. Long host-mode
        # nix builds still die at a switch stop — that needs CI-level retry,
        # not a bigger drain.
        runner.shutdown_timeout = "60s";
        # Label syntax is name:schema and the v13 daemon declares label NAMES
        # only (source-verified v13.2.0: daemon.go Declare(ls.Names()),
        # labels.Parse) — "native:host" declares name "native", so jobs must
        # say `runs-on: native` (the 2026-10-11 run-1 block was build.yml
        # requesting "native:host", not a runner-config gap). These config
        # labels are DefaultLabels (config.go: applied only to connections
        # without labels) — the legacy .runner registration (deprecated in
        # v13, still used by the register ExecStartPre) currently supplies
        # the same labels; this line keeps config the source of truth for
        # when registration is retired.
        runner.labels = runnerLabels;
        # The laptop's runner polls every 2 s and takes a waiting job as soon as
        # it asks; the server gives a job to the first runner whose labels fit
        # and has no priority (models/actions/task.go, Forgejo 15.0.13), so an
        # idle broadwell takes about 14 of 15 jobs on a shared label and this
        # machine takes the rest (broadwell busy or off) a few seconds later.
        runner.fetch_interval = "15s";
      };
      runnerConfigFile = (pkgs.formats.yaml { }).generate "runner-config.yaml" runnerSettings;
      # The v13 forgejo-runner module's state layout (single instance dir;
      # the gitea-runner nested StateDirectory list is gone with the module).
      runnerStateDir = "/var/lib/forgejo-runner/${hostName}";
      # Runner cache tree on the buildcache SSD: the runner's Go build and
      # module caches, npm's cache, and the job state roots repos point at
      # it. Bounded by the cache-trim unit below.
      runnerCacheMount = config.services.buildcache.mountPoint or "/mnt/buildcache";
      runnerCacheRoot = "${runnerCacheMount}/ci-runner-cache";
      runnerCacheTrim = config.services.forgejo.runnerCacheTrim;
      runnerCacheUnit = "forgejo-runner-${utils.escapeSystemdPath hostName}";
      # Single source of truth: the committed script (shellcheck'd by
      # pre-commit, fixture-tested by checks.ci-runner-cache-trim-selftest).
      runnerCacheTrimScript = pkgs.writeShellApplication {
        name = "forgejo-runner-cache-trim";
        runtimeInputs = [
          pkgs.coreutils
          pkgs.findutils
          pkgs.gawk
          pkgs.gnugrep
          pkgs.gnused
          pkgs.util-linux
        ];
        text = builtins.readFile ../../../scripts/ci-runner-cache-trim.sh;
      };
      textfileDir = "/var/lib/prometheus-node-exporter/textfile_collectors";

      inherit
        (import ./_forgejo-scripts.nix {
          inherit
            pkgs
            lib
            config
            primaryUser
            cfg
            forgejoPkg
            forgejoUrl
            stateDir
            hostName
            runnerLabels
            runnerConfigFile
            ;
        })
        mirrorGithubScript
        reconcileMirrorsScript
        reintervalScript
        avatarSyncScript
        mirrorStarredScript
        pushMirrorScript
        backPullScript
        wanGateScript
        lockCleanScript
        releaseShadowScript
        branchProtectScript
        postFlipVerifyScript
        flipRepoScript
        mirrorHealthScript
        censusScript
        setupScript
        ensurePasswordFile
        adminSetup
        tokenGen
        hermesForgejoToken
        hermesForgejoTokenDeliver
        hermesCfg
        civiewForgejoToken
        civiewForgejoTokenDeliver
        civiewCfg
        ciCheckoutForgejoToken
        ciCheckoutForgejoTokenDeliver
        ciCheckoutCredHelper
        genRunnerToken
        provisionRunner
        oidcSetupScript
        addKeysScript
        ;

      forgejoDnsGate = mkDnsGate {
        inherit pkgs;
        serviceName = "forgejo-oidc";
        hostname = "auth.home.lan";
      };

      # DNS resolving is not enough: on the 2026-08-22 crash-recovery boot
      # forgejo-oidc-setup failed 39s after boot with "dial tcp
      # 192.168.1.150:443: connection refused" — auth.home.lan resolved fine
      # (dnsblockd was up) but Caddy had not bound :443 yet. The OIDC gate
      # polls the discovery endpoint (DNS → TLS → HTTP) for up to 120s,
      # matching the gatus/oauth2-proxy/browser-history pattern.
      forgejoOidcGate = mkOidcGate {
        inherit pkgs;
        domain = config.networking.domain;
        serviceName = "forgejo-oidc-setup";
      };

      # The MAIN forgejo daemon resolves auth.<domain> exactly once at
      # startup to register the PocketID OIDC auth source, and with
      # ENABLE_INTERNAL_SIGNIN=false there is no fallback login. On the
      # 2026-08-22 boot forgejo started seconds before dnsblockd answered
      # its first query — "Unable to register source: PocketID ... lookup
      # auth.home.lan: no such host" — and logins stayed dead until the
      # next restart. DNS gate (getent probe) + ordering behind
      # dnsblockd/caddy/pocket-id fixes the class without hard-coupling
      # forgejo's availability to Caddy TLS (ordering only, no probe of
      # :443 — a hard down Caddy degrades logins, not the whole forge).
      forgejoMainDnsGate = mkDnsGate {
        inherit pkgs;
        serviceName = "forgejo";
        hostname = "auth.${config.networking.domain}";
      };

      # GitHub reachability gate (2026-12-02) for the two timer units that
      # talk to GitHub. A DNS gate is not enough: on the 14:41 boot dnsblockd
      # answered at 14:46:29 while every upstream query still failed (DoT
      # forwarder dials timing out), so forgejo-github-sync started 13s
      # later and died on curl exit 35 — every later phase skipped and a page
      # sent. Same contract as lib/default.nix's mkDnsGate (after/wants =
      # network-online + dnsblockd, a root ExecStartPre named
      # "<service>-wait-<class>"); gate-timeout-audit.nix floors every
      # consumer's TimeoutStartSec at 18min for this class, so the gate's
      # 900s budget can never be cut off by the unit's own ceiling.
      # Module-local on purpose — lib/default.nix is imported by every eval:
      # this moves next to mkDnsGate once a second module needs it.
      mkWanGate =
        serviceName:
        let
          gate = wanGateScript { inherit serviceName; };
        in
        {
          after = [
            "network-online.target"
            "dnsblockd.service"
          ];
          wants = [
            "network-online.target"
            "dnsblockd.service"
          ];
          serviceConfig.ExecStartPre = [ "+${lib.getExe gate}" ];
        };
      githubSyncWanGate = mkWanGate "forgejo-github-sync";
      backPullWanGate = mkWanGate "forgejo-back-pull";

      # Notifications (issues, PRs, mirrors) ride the central Postfix
      # null-client relay. Without the relay, the mailer block stays empty →
      # [mailer] ENABLED stays unset → forgejo silently sends nothing (the
      # pre-relay status quo). PROTOCOL "" = plain SMTP: the relay is
      # loopback-only and unauthenticated; TLS/credentials live on the
      # relay→upstream leg.
      mailRelayEnabled = config.services.mail-relay.enable or false;
    in
    {
      # Platform-truth catalog entry (ADR-008): unconditional — Forgejo
      # exists platform-wide even where this host has it disabled. Requires
      # nixosModules.catalog (auto-discovered on evo-x2, imported on rpi3);
      # a missing import fails loudly at eval, which is the point.
      imports = [
        {
          services.catalog.forgejo = {
            subdomain = "forgejo";
            port = ports.forgejo;
            description = "Git forge (repos, CI hooks, dist sync)";
          };
        }
      ];

      options = {
        services.forgejo.sshKeys = lib.mkOption {
          type = lib.types.attrsOf (lib.types.listOf lib.types.str);
          default = { };
          description = ''
            Declarative SSH public keys for Forgejo users. Keys are idempotent:
            existing keys are matched by their raw string and left unchanged.
            Defaults to the primary user's NixOS authorized keys.
          '';
        };

        services.forgejo.userEmails = lib.mkOption {
          type = lib.types.attrsOf (lib.types.listOf lib.types.str);
          default = { };
          description = ''
            Declarative commit-identity email addresses for Forgejo users.
            The forge verifies signed commits by resolving the committer
            email to an account and then to that account's registered keys
            (sshKeys), so an email that is not on the account renders every
            signed commit "No known key found for this signature in
            database" even when the signing key itself is registered.
            Idempotent: only missing emails are added; existing ones
            (including the primary) are left unchanged.
          '';
        };

        services.forgejo.verifiedSigningKeys = lib.mkOption {
          type = lib.types.attrsOf (lib.types.listOf lib.types.str);
          default = { };
          description = ''
            SSH key fingerprints (SHA256:…) marked verified for
            commit-signature verification. The forge skips public_key rows
            with verified=false when resolving signed commits, and that
            flag flips ONLY through the web UI's token-signing challenge —
            no API or CLI exposes a setter (source-verified 2026-11-11:
            services/asymkey/commit.go gates on k.Verified;
            models/asymkey/ssh_key_verify.go VerifySSHKey is web-only).
            Declared fingerprints are converged directly in the forge DB by
            the forgejo-ssh-keys sync; a fingerprint matching no registered
            key WARNs (drift, not failure).
          '';
        };

        services.forgejo.dedicatedSubvolume = lib.mkEnableOption ''
          a dedicated BTRFS subvolume (subvol=hot/forgejo on the Samsung TLC
          disk, by-label tlc) mounted AT the existing stateDir — Set-B
          storage per
          docs/research/2026-09-15_per-service-btrfs-subvolumes-analysis.md:
          primary-grade state that rides its OWN btrbk snapshot/send leg
          (8h) instead of the QLC @ snapshots.

          Ships INERT. Enable ONLY after scripts/migrate-forgejo-subvol.sh
          `finalize` has moved the data — mounting over the un-migrated dir
          would shadow it (the ClickHouse shadow-dir class), and the unit
          family below is mount-gated so an absent Samsung degrades to
          forgejo NOT starting (loud, Gatus-visible), never split-brain.
        '';

        # Repos that are CANONICAL on forgejo (native, NOT mirrors) and must
        # push outbound to GitHub (staged-primary plan M05). Every listed
        # repo gets a push mirror attached (interval 8h + sync_on_commit) by
        # forgejo-push-mirror, phase 3 of forgejo-github-sync. The script
        # REFUSES any repo that is still a pull mirror — flip it first with
        # forgejo-flip@<name>.service (plan M06). Default [] = the phase is
        # absent entirely; do NOT add a repo before it exists natively.
        services.forgejo.canonicalRepos = lib.mkOption {
          type = lib.types.listOf lib.types.str;
          default = [ ];
          description = ''
            Repo names owned by the primary forgejo user that are canonical
            (native) on forgejo. Each gets an outbound GitHub push mirror
            (8h interval, sync-on-commit) attached idempotently by the sync
            unit's third phase. Repos still marked as pull mirrors are
            refused loudly — run forgejo-flip@<name>.service first.
          '';
        };

        # Auto-attach push mirrors to native repos the list above missed
        # (2026-12-02). Three repos went forgejo-native with a GitHub twin
        # and were never listed, so their GitHub side went stale for eight
        # days while forgejo reported a healthy sync. With this on, the
        # push-mirror phase walks every native repo of the primary user
        # and attaches a mirror to each one that has a GitHub twin proven by
        # shared history (a same-named repo with no commit in common is
        # refused and reported). Org namespaces stay out of scope (the
        # phase is user-keyed; scripts/forgejo-attach-org-push-mirrors.sh).
        services.forgejo.autoPushMirrors = lib.mkOption {
          type = lib.types.bool;
          default = true;
          description = ''
            Attach a GitHub push mirror to every native repo of the primary
            user that has a history-proven GitHub twin and no push mirror
            yet. The explicit canonicalRepos list still runs first.
          '';
        };

        # Size cap for the runner cache tree (2026-11-29, owner directive:
        # "like 50 GB, auto clean"). The tree had no bound and reached
        # 93 GiB on the 220 GiB cache SSD it shares with the standard Go
        # caches. One metadata walk per timed run sizes it; over the limit,
        # whole units go in the order job state > npm > go build cache > go
        # module, oldest first, never anything younger than minAgeSeconds
        # and never while a CI job runs. Body and policy:
        # scripts/ci-runner-cache-trim.sh.
        services.forgejo.runnerCacheTrim = {
          limitBytes = lib.mkOption {
            type = lib.types.ints.positive;
            default = 50 * 1024 * 1024 * 1024;
            description = "Disk usage in bytes at which the runner cache tree counts as over its cap.";
          };
          targetBytes = lib.mkOption {
            type = lib.types.ints.positive;
            default = 40 * 1024 * 1024 * 1024;
            description = "Disk usage in bytes a trim evicts down to once the tree is over limitBytes (the hysteresis floor).";
          };
          minAgeSeconds = lib.mkOption {
            type = lib.types.ints.unsigned;
            default = 86400;
            description = "A cache unit is evictable only when its newest file is at least this old, so the last day of CI output is never touched.";
          };
          calendar = lib.mkOption {
            type = lib.types.listOf lib.types.str;
            default = [
              "*-*-* 06:00:00"
              "*-*-* 18:00:00"
            ];
            description = "OnCalendar entries of the trim timer.";
          };
        };
      };

      config = lib.mkIf config.services.forgejo.enable {
        services.forgejo = {
          sshKeys = lib.mkDefault {
            ${primaryUser} = config.users.users.${primaryUser}.openssh.authorizedKeys.keys;
          };

          # The webphone-android commit identity: every SSH-signed commit in
          # lars's repos carries this email, and without it on the account
          # the forge's GetUserByEmail lookup fails BEFORE keys are ever
          # consulted (the "No known key found" badge's primary gate).
          userEmails = lib.mkDefault {
            ${primaryUser} = [ "git@lars.software" ];
          };

          # lars@evo-x2 (~/.ssh/id_ed25519) — THE signing identity for every
          # webphone-android commit; registered on the forge as
          # lars-evo-x2-id_ed25519 (2026-10-16) but stuck verified=false
          # (admin/API-added keys never carry the flag), so the forge
          # skipped it even with the email gate fixed.
          verifiedSigningKeys = lib.mkDefault {
            ${primaryUser} = [
              "SHA256:1hFd8eVRpqKqgzmT6ZDG6RxkE9KdPiNabX5yHZPVTMw"
            ];
          };

          package = pkgs.forgejo-lts;

          database.type = "sqlite3";

          lfs.enable = true;

          # NO `dump` block: nixpkgs removed services.forgejo.dump on the
          # root rev of 2026-12-29 (0a961f2b), and a definition of a removed
          # option fails every host evaluation ("no longer has any effect").
          # Nothing is lost: that weekly stateDir dump was a REDUNDANT third
          # backup leg and had been off since 2026-10-27 (storage-crisis
          # plan S3: it hoarded 123G on the Samsung and grew +27G/week). The
          # daily pool zip (forgejo-dump below), the 8h btrbk subvol and the
          # Sunday restore drill remain (docs/services/forgejo.md Storage
          # section, S13).

          stateDir = "/var/lib/forgejo";

          settings = {
            DEFAULT = {
              APP_NAME = "Local Git Forge";
              APP_SLOGAN = "Beyond coding. We forge.";
            };

            server = {
              HTTP_PORT = ports.forgejo;
              ROOT_URL = "https://forgejo.${config.networking.domain}/";
              DOMAIN = "forgejo.${config.networking.domain}";
            };

            repository = {
              DEFAULT_BRANCH = "main";
              ENABLE_PUSH_CREATE_USER = true;
              DEFAULT_PUSH_CREATE_PRIVATE = true;
            };

            mirror = {
              ENABLED = true;
              # Content-freshness target: 2h (was 8h, 2026-10-12). Applies to
              # NEW mirrors only — reintervalScript (sync phase 3) converges
              # pre-existing mirrors via the API.
              DEFAULT_INTERVAL = "2h";
              MIN_INTERVAL = "10m";
            };

            "cron.update_mirrors" = {
              ENABLED = true;
              SCHEDULE = "@every 30m";
              RUN_AT_START = false;
              # Sweep capacity: 150/30m = 300/h vs ~470 mirrors → a full
              # eligible sweep drains in <2h, matching DEFAULT_INTERVAL (the
              # old 50/30m = 100/h floor made any interval below ~4.5h a
              # no-op). PUSH_LIMIT untouched: push mirrors are inert here.
              PULL_LIMIT = 150;
              PUSH_LIMIT = 50;
            };

            ui = {
              DEFAULT_THEME = "catppuccin-auto";
              THEMES = "catppuccin-auto,catppuccin-mocha,catppuccin-latte,forgejo-auto,forgejo-light,forgejo-dark";
            };

            # settings is 2-level (section.key atoms): nested subsections
            # like ui.meta.DESCRIPTION must use a quoted flat section key.
            "ui.meta" = {
              DESCRIPTION = "Self-hosted git forge: code, mirrors, CI, and packages on the home lab.";
              KEYWORDS = "git,forge,forgejo,ci,home-lab";
            };

            service = {
              DISABLE_REGISTRATION = true;
              REQUIRE_SIGNIN_VIEW = false;
              # SSO-only: hide password form, block password auth entirely.
              # Git HTTPS still works via access tokens (not affected).
              ENABLE_INTERNAL_SIGNIN = false;
              ENABLE_BASIC_AUTHENTICATION = false;
            };

            oauth2_client = {
              ENABLE_AUTO_REGISTRATION = true;
              USERNAME = "email";
              UPDATE_AVATAR = true;
              ACCOUNT_LINKING = "auto";
            };

            session = {
              COOKIE_SECURE = true;
            };

            log = {
              LEVEL = "Info";
              ROOT_PATH = "${stateDir}/log";
            };

            "git.timeout" = {
              MIRROR = 600;
              CLONE = 600;
              PULL = 600;
            };

            mailer =
              { }
              // lib.optionalAttrs mailRelayEnabled {
                ENABLED = true;
                PROTOCOL = "";
                SMTP_ADDR = "127.0.0.1";
                SMTP_PORT = ports.mail-relay;
                # User/PASSWD stay unset → no AUTH (the relay only accepts
                # loopback and authenticates upstream itself). FROM must be
                # on the provider-verified domain — same constraint as the
                # relay's fromAddress.
                FROM = "Forgejo <${config.services.mail-relay.fromAddress}>";
              };

            actions = {
              ENABLED = true;
              DEFAULT_ACTIONS_URL = "github";
            };

            # Code search (wave-1 idea #2, enabled 2026-10-16): the bleve
            # indexer turns all ~470 mirrors into a private code-search
            # engine over everything LarsArtmann owns, public AND private.
            # v15 key names verified against the v15.0 config cheat sheet:
            # INCLUDE/EXCLUDE are comma-separated GLOB lists (gobwas/glob),
            # MAX_FILE_SIZE is BYTES, vendored dirs are excluded by default.
            # The index lives on /mnt/hot (Samsung toplevel, plain dir) —
            # OUTSIDE the forgejo subvol so the 8h btrbk leg never ships
            # rebuildable derived data and index churn never bloats the
            # pool sends, and OUTSIDE the QLC @ snapshots so churn never
            # pins root bytes. /var/lib/forgejo already lives on the same
            # NVMe, so this adds no new availability coupling (the service
            # additionally RequiresMountsFor the dir below).
            indexer = {
              REPO_INDEXER_ENABLED = true;
              REPO_INDEXER_TYPE = "bleve";
              REPO_INDEXER_PATH = "/mnt/hot/forgejo-index/repos.bleve";
              # 512 KiB: source files only — skips generated blobs and
              # data dumps that would dominate index size for marginal
              # search value.
              MAX_FILE_SIZE = 524288;
              REPO_INDEXER_EXCLUDE = lib.concatStringsSep "," [
                "package-lock.json"
                "**.sum"
                "**.min.js"
                "**.min.css"
                "**.map"
                "**.pb.go"
                "**_pb2.py"
                "**.svg"
                "**.png"
                "**.jpg"
                "**.jpeg"
                "**.gif"
                "**.pdf"
                "**.woff"
                "**.woff2"
                "**.ttf"
                "**.otf"
                "dist/**"
                "node_modules/**"
              ];
            };

            other = {
              SHOW_FOOTER_VERSION = false;
              SHOW_FOOTER_TEMPLATE_LOAD_TIME = false;
              SHOW_FOOTER_POWERED_BY = false;
            };

            # Avatars stay local: no external gravatar lookups (privacy +
            # latency). OIDC-provided avatars (oauth2_client.UPDATE_AVATAR)
            # are unaffected — they are uploaded copies.
            picture = {
              DISABLE_GRAVATAR = true;
            };

            federation = {
              ENABLED = true;
            };
          };
        };

        systemd = {
          services.forgejo = {
            # late-applications (2026-10-26 ordering-cycle class fix): the
            # DNS gate keeps forgejo's start off the boot critical chain;
            # wantedBy multi-user + that gate's old after=multi-user edge is
            # what deleted the runner's start job on every boot/switch.
            # mkForce: nixpkgs's forgejo module defaults to multi-user.
            wantedBy = lib.mkForce [ "late-applications.target" ];
            after = [
              "caddy.service"
              "pocket-id.service"
            ]
            ++ forgejoMainDnsGate.after;
            wants = [
              "caddy.service"
              "pocket-id.service"
            ]
            ++ forgejoMainDnsGate.wants;
            unitConfig = lib.mkMerge [
              {
                StartLimitBurst = lib.mkForce 3;
                StartLimitIntervalSec = lib.mkForce 300;
              }
              # Dedicated-subvolume storage (plan gate G1): the daemon
              # pulls the subvol mount into its start transaction and
              # refuses to start against a shadow dir — an absent Samsung
              # degrades to forgejo DOWN (loud, Gatus), never split-brain.
              # The migration marker additionally refuses to start against
              # an EMPTY/STALE subvol (deployed-before-finalize case).
              (lib.mkIf dedicated {
                RequiresMountsFor = [ stateDir ];
                ConditionPathIsMountPoint = stateDir;
                ConditionPathExists = subvolMigratedCondition;
              })
              # Index dir on the hot tier: pull the mount into the start
              # transaction the same way the subvol is pulled (writing the
              # index onto a shadow dir would silently burn QLC + pin
              # snapshot bytes — the exact split-brain the hot-tier
              # doctrine forbids). Same-NVMe as stateDir, so this widens
              # the failure surface by nothing real.
              (lib.mkIf repoIndexerEnabled {
                RequiresMountsFor = [ forgejoIndexDir ];
              })
            ];
            serviceConfig = lib.mkMerge [
              (harden {
                ProtectHome = lib.mkForce false;
                NoNewPrivileges = false;
                # 2026-11-12 live cgroup re-read: 95%-of-high graze
                # (21k events/52min, cur 389MB of the 429MB derived
                # high) — 512M harden default is undersized for the
                # main app unit.
                MemoryMax = "1G";
              })
              (serviceDefaults { })
              {
                ExecStartPre = lib.mkBefore [ ("+" + lib.getExe ensurePasswordFile) ];
                # DNS gate budget is 180s; ceiling must exceed it
                # (gate-timeout-audit floor: 4min).
                TimeoutStartSec = "4min";
              }
              { ExecStartPre = forgejoMainDnsGate.serviceConfig.ExecStartPre; }
              # The bleve indexer writes under /mnt/hot/forgejo-index
              # (REPO_INDEXER_PATH); ProtectSystem=strict (nixpkgs module
              # default) makes everything outside ReadWritePaths read-only —
              # without this leg the first start after the indexer went live
              # EROFS'd at index init (live 2026-10-16 07:10).
              (lib.mkIf repoIndexerEnabled {
                ReadWritePaths = [ forgejoIndexDir ];
              })
            ];
            preStart = lib.getExe adminSetup;
          };

          services.forgejo-github-sync = {
            description = "Sync all GitHub repos to Forgejo";
            after = [
              "forgejo.service"
              "forgejo-generate-token.service"
            ]
            ++ githubSyncWanGate.after;
            inherit (githubSyncWanGate) wants;
            requires = [ "forgejo.service" ];
            inherit onFailure;
            unitConfig.RequiresMountsFor = lib.optionals dedicated [ stateDir ];
            unitConfig.ConditionPathExists = subvolMigratedCondition;
            # Timer-driven oneshot: the timer IS the retry mechanism.
            startLimitBurst = 5;
            startLimitIntervalSec = 300;
            restartTriggers = [
              (lib.getExe mirrorGithubScript)
              (lib.getExe reconcileMirrorsScript)
              (lib.getExe reintervalScript)
              (lib.getExe avatarSyncScript)
              (lib.getExe pushMirrorScript)
            ];
            path = [
              pkgs.curl
              pkgs.jq
              pkgs.gh
            ];
            serviceConfig = lib.mkMerge [
              {
                Type = "oneshot";
                User = primaryUser;
                EnvironmentFile = [
                  config.sops.templates."forgejo-sync.env".path
                  "-${stateDir}/.admin-token.env"
                ];
                # Sequential phases: (1) create missing mirrors (incl. private
                # repos since the listing switch to /user/repos), (2) reconcile
                # renames/transfers/deletions of existing mirrors, (3) converge
                # per-mirror sync intervals to mirror.DEFAULT_INTERVAL (the
                # setting only applies at creation time), (4) converge the ORG
                # avatars to their GitHub originals (orgs are created with no
                # avatar by the create-if-missing POST; the USER avatar stays
                # OIDC-owned by default — owner decision 2026-10-16), (5)
                # attach GitHub push mirrors to canonical repos (plan M05).
                ExecStart = [
                  (lib.getExe mirrorGithubScript)
                  (lib.getExe reconcileMirrorsScript)
                  (lib.getExe reintervalScript)
                  (lib.getExe avatarSyncScript)
                ];
                # First run after the private-repo listing switch migrates
                # ~200 repos (2-8s each, synchronous migrate API) — the 3min
                # global default would kill it mid-batch. The migrate is
                # idempotent (existence checks), so a timeout converges on
                # the next 6h timer run.
                TimeoutStartSec = "2h";
              }
              # GitHub reachability gate: the unit starts only once GitHub
              # answers DNS → TCP → TLS (root ExecStartPre, 900s budget).
              { ExecStartPre = githubSyncWanGate.serviceConfig.ExecStartPre; }
              # Phase 5, gated: with canonicalRepos = [] (default) and
              # autoPushMirrors off the phase is absent; otherwise it runs
              # forgejo-push-mirror after the avatar sync, which refuses any
              # repo still marked mirror==true.
              (lib.mkIf (cfg.canonicalRepos != [ ] || cfg.autoPushMirrors) {
                Environment = [
                  # QUOTED: an unquoted Environment= value is parsed as
                  # space-separated assignments, so FOO=a b c assigns only
                  # FOO=a and silently DROPS the rest — every canonicalRepos
                  # entry after the first never reached the sync phases
                  # (gogenfilter's push mirror was never attached because of
                  # this; root-caused 2026-10-31).
                  "FORGEJO_CANONICAL_REPOS=\"${lib.concatStringsSep " " cfg.canonicalRepos}\""
                  "FORGEJO_AUTO_PUSH_MIRRORS=${if cfg.autoPushMirrors then "1" else "0"}"
                ];
                ExecStart = [
                  (lib.getExe pushMirrorScript)
                  # Phase 6 (T22): default-branch protection on primaries —
                  # refuses pull mirrors, so it converges as repos flip.
                  (lib.getExe branchProtectScript)
                ];
              })
              (serviceOneshotDefaults { })
              (harden {
                ProtectHome = false;
                ProtectSystem = false;
                # The unit itself only runs curl/jq/gh — the git clones of a
                # migration happen server-side inside forgejo.service's cgroup.
                MemoryMax = "1G";
              })
              # Batch backup job: must never compete with the desktop or
              # interactive SSH for I/O on the QLC NAND.
              ioTier.background
            ];
          };

          timers.forgejo-github-sync = {
            description = "Sync GitHub repos to Forgejo hourly";
            wantedBy = [ "timers.target" ];
            timerConfig = {
              OnBootSec = "5m";
              # New-repo discovery latency: 1h (was 6h, 2026-10-12). Converged
              # runs take minutes (listing + reconcile probes + interval GETs).
              OnUnitActiveSec = "1h";
              Unit = "forgejo-github-sync.service";
              Persistent = true;
            };
          };

          # GitHub -> Forgejo back-pull for native repos with a GitHub push
          # mirror: fast-forwards forgejo to GitHub-side commits, reports
          # divergence, never force-pushes (script header: the contract). Ten
          # minutes bound the window in which a GitHub-first commit can be
          # overwritten by a forgejo-side commit's sync_on_commit push.
          services.forgejo-back-pull = {
            description = "Fast-forward native Forgejo repos to GitHub-side commits (both-way sync, reverse leg)";
            after = [
              "forgejo.service"
              "forgejo-generate-token.service"
            ]
            ++ backPullWanGate.after;
            inherit (backPullWanGate) wants;
            requires = [ "forgejo.service" ];
            inherit onFailure;
            unitConfig.RequiresMountsFor = lib.optionals dedicated [ stateDir ];
            unitConfig.ConditionPathExists = subvolMigratedCondition;
            # Timer-driven oneshot: the timer IS the retry mechanism.
            startLimitBurst = 5;
            startLimitIntervalSec = 300;
            restartTriggers = [ (lib.getExe backPullScript) ];
            path = [
              pkgs.curl
              pkgs.jq
              pkgs.gitMinimal
            ];
            serviceConfig = lib.mkMerge [
              {
                Type = "oneshot";
                User = primaryUser;
                EnvironmentFile = [
                  config.sops.templates."forgejo-sync.env".path
                  "-${stateDir}/.admin-token.env"
                ];
                # 18min of this ceiling is the WAN gate's floor (900s
                # budget + margin, gate-timeout-audit.nix); the rest covers
                # ref listings for ~40 repos plus a fetch of every drifted
                # one; in-sync repos cost two ls-remote calls each.
                TimeoutStartSec = "30min";
              }
              # GitHub reachability gate: the unit starts only once GitHub
              # answers DNS → TCP → TLS (root ExecStartPre, 900s budget).
              { ExecStartPre = backPullWanGate.serviceConfig.ExecStartPre; }
              (serviceOneshotDefaults { })
              (harden {
                ProtectHome = false;
                ProtectSystem = false;
                MemoryMax = "1G";
              })
              ioTier.background
            ];
            script = lib.getExe backPullScript;
          };

          timers.forgejo-back-pull = {
            description = "Fast-forward native Forgejo repos to GitHub-side commits";
            wantedBy = [ "timers.target" ];
            timerConfig = {
              OnBootSec = "5m";
              OnUnitActiveSec = "10m";
              Unit = "forgejo-back-pull.service";
              Persistent = true;
            };
          };

          # Stale git lock files in forgejo's bare repos (script header:
          # the silently-stale-mirror class). Runs as the forgejo user on
          # the state dir itself, so it carries the family's subvol gate.
          services.forgejo-commit-graph-lock-clean = {
            description = "Remove stale git lock files from Forgejo repositories";
            after = [ "forgejo.service" ];
            wants = [ "forgejo.service" ];
            inherit onFailure;
            unitConfig.RequiresMountsFor = lib.optionals dedicated [ stateDir ];
            unitConfig.ConditionPathExists = subvolMigratedCondition;
            # Timer-driven oneshot: the timer IS the retry mechanism.
            startLimitBurst = 5;
            startLimitIntervalSec = 300;
            restartTriggers = [ (lib.getExe lockCleanScript) ];
            serviceConfig = lib.mkMerge [
              {
                Type = "oneshot";
                User = "forgejo";
                Group = "forgejo";
              }
              (serviceOneshotDefaults { })
              (harden {
                ReadWritePaths = [ "${stateDir}/repositories" ];
              })
              ioTier.background
            ];
            script = lib.getExe lockCleanScript;
          };

          timers.forgejo-commit-graph-lock-clean = {
            description = "Periodic stale git lock removal in Forgejo repositories";
            wantedBy = [ "timers.target" ];
            timerConfig = {
              OnBootSec = "15m";
              OnUnitActiveSec = "1h";
              Unit = "forgejo-commit-graph-lock-clean.service";
              Persistent = true;
            };
          };

          # Full forgejo dump (repos + DB + config + LFS) to the mirrored HDD
          # pool — forgejo previously had NO application-level backup at all,
          # only the nightly btrbk @-snapshot send. Zip is a restore-ready
          # unit even when the whole NVMe is gone (3-drive repurposing, 2026-08-16).
          services.forgejo-backup = {
            description = "Forgejo full dump to the HDD pool";
            after = [ "forgejo.service" ];
            wants = [ "forgejo.service" ];
            inherit onFailure;
            unitConfig.RequiresMountsFor = [ forgejoBackupDir ] ++ lib.optionals dedicated [ stateDir ];
            unitConfig.ConditionPathExists = subvolMigratedCondition;
            serviceConfig = lib.mkMerge [
              (harden {
                MemoryMax = "1G";
                ReadWritePaths = [ forgejoBackupDir ];
              })
              (serviceOneshotDefaults { })
              ioTier.background
              {
                Type = "oneshot";
                User = "forgejo";
                Group = "forgejo";
                WorkingDirectory = stateDir;
                TimeoutStartSec = "30min";
              }
            ];
            script = ''
              set -euo pipefail
              stamp="$(date +%Y%m%d-%H%M%S)"
              # PrivateTmp gives the unit a writable /tmp namespace — the
              # dump tempdir lives there and is reaped automatically on stop.
              tmp="$(mktemp -d)"
              trap 'rm -rf "$tmp"' EXIT
              ${lib.getExe forgejoPkg} dump \
                --config ${stateDir}/custom/conf/app.ini \
                --tempdir "$tmp" \
                --type zip \
                --file ${forgejoBackupDir}/forgejo-$stamp.zip
              find ${forgejoBackupDir} -name "forgejo-*.zip" -mtime +7 -delete
              echo "forgejo-backup: wrote forgejo-$stamp.zip"
            '';
          };

          timers.forgejo-backup = {
            description = "Daily Forgejo dump to the HDD pool";
            wantedBy = [ "timers.target" ];
            timerConfig = {
              OnCalendar = "*-*-* 03:30:00";
              Persistent = true;
              RandomizedDelaySec = "15m";
            };
          };
        };

        # nixpkgs-rendered family units (the dump/secrets sub-options of
        # services.forgejo) consume the DB/config inside the dedicated
        # subvol, so the forgejo-family-condition-audit construction rule
        # applies to them the same as to every hand-written family unit:
        # gate on .subvol-migrated + pull the mount (2026-10-19 — the new
        # audit flagged them the moment it landed; without the gate a
        # dedicated generation deployed before finalize would run the dump
        # against an empty/stale subvol).
        systemd.services.forgejo-dump = lib.mkIf dedicated {
          unitConfig = {
            RequiresMountsFor = [ stateDir ];
            ConditionPathExists = subvolMigratedCondition;
          };
        };
        systemd.services.forgejo-secrets = lib.mkIf dedicated {
          unitConfig = {
            RequiresMountsFor = [ stateDir ];
            ConditionPathExists = subvolMigratedCondition;
          };
        };

        # --- Staged-primary Phase 1 capability units (plan M05-M08) ---

        # Operator-run flip (plan M06): converts a disposable pull mirror to
        # a native canonical repo + GitHub push mirror. Template unit so the
        # operator path gets the sync unit's env (sops GITHUB_TOKEN + forgejo
        # admin token) and OnFailure paging without any secret landing on a
        # command line:
        #   sudo systemctl start forgejo-flip@<name>.service
        systemd.services."forgejo-flip@" = {
          description = "Flip %i from disposable pull mirror to native canonical repo";
          after = [
            "forgejo.service"
            "forgejo-generate-token.service"
          ];
          wants = [ "forgejo.service" ];
          inherit onFailure;
          startLimitBurst = 2;
          startLimitIntervalSec = 300;
          serviceConfig = lib.mkMerge [
            {
              Type = "oneshot";
              User = primaryUser;
              EnvironmentFile = [
                config.sops.templates."forgejo-sync.env".path
                "-${stateDir}/.admin-token.env"
              ];
              ExecStart = "${lib.getExe flipRepoScript} %i";
              # A migrate (clone + issues/PRs/wiki/LFS import) of a large
              # repo can take minutes — clear of the 3min global default.
              TimeoutStartSec = "30min";
            }
            (serviceOneshotDefaults { })
            (harden {
              # reads the reconcile state (pending-deletes) under $HOME
              ProtectHome = "read-only";
              MemoryMax = "1G";
            })
            ioTier.background
          ];
        };

        # Dry-run twin: precondition checks + the flip PLAN with zero
        # changes. No onFailure — a refused precondition is a report, not
        # an incident.
        systemd.services."forgejo-flip-check@" = {
          description = "Dry-run precondition check for flipping %i (no changes)";
          after = [
            "forgejo.service"
            "forgejo-generate-token.service"
          ];
          wants = [ "forgejo.service" ];
          serviceConfig = lib.mkMerge [
            {
              Type = "oneshot";
              User = primaryUser;
              EnvironmentFile = [
                config.sops.templates."forgejo-sync.env".path
                "-${stateDir}/.admin-token.env"
              ];
              ExecStart = "${lib.getExe flipRepoScript} %i --dry-run";
              TimeoutStartSec = "5min";
            }
            (serviceOneshotDefaults { })
            (harden {
              ProtectHome = "read-only";
              MemoryMax = "1G";
            })
          ];
        };

        # Dead pull-mirror detection (plan M07, redesigned 2026-09-18):
        # per-repo failing syncs from forgejo's notice table, minus the
        # reconcile script's known-stale set. TouchMirror-proof — see
        # mirrorHealthScript's header for the falsified-heuristic evidence.
        systemd.services.forgejo-mirror-health = {
          description = "Dead pull-mirror detection (notice table, TouchMirror-proof)";
          serviceConfig = lib.mkMerge [
            {
              Type = "oneshot";
              User = "root";
              ExecStart = lib.getExe mirrorHealthScript;
            }
            (serviceOneshotDefaults { })
            (harden {
              # reads the reconcile state under the primary user's 0700 home
              ProtectHome = "read-only";
              # mktemp+rename over a possible foreign-owned leftover in the
              # sticky 1777 textfile dir (audit-textfile-tmp pattern)
              # CAP_DAC_READ_SEARCH: root needs it to traverse forgejo's 0700
              # StateDirectory + read the 0600 sqlite DB/WAL once harden drops
              # DAC_OVERRIDE — without it every run printed "DB not readable"
              # (scrape_errors 1, red Gatus, since 2026-09-18; live-confirmed
              # 2026-10-16). Same pair as forgejo-subvol-backup-metrics below.
              CapabilityBoundingSet = "CAP_FOWNER CAP_DAC_READ_SEARCH";
              ReadWritePaths = [ "/var/lib/prometheus-node-exporter/textfile_collectors" ];
            })
          ];
        };

        systemd.timers.forgejo-mirror-health = {
          description = "Periodic dead pull-mirror detection";
          wantedBy = [ "timers.target" ];
          timerConfig = {
            OnCalendar = "*-*-* *:00/5:00";
            Persistent = true;
          };
        };

        # Live-forge census (plan M08): native-vs-mirror split per owner —
        # the flip-rollout tracking numbers. Manual, no timer:
        #   sudo systemctl start forgejo-census && journalctl -u forgejo-census
        systemd.services.forgejo-census = {
          description = "Live-forge census: native vs mirror split per owner";
          after = [
            "forgejo.service"
            "forgejo-generate-token.service"
          ];
          wants = [ "forgejo.service" ];
          serviceConfig = lib.mkMerge [
            {
              Type = "oneshot";
              User = primaryUser;
              EnvironmentFile = [
                config.sops.templates."forgejo-sync.env".path
                "-${stateDir}/.admin-token.env"
              ];
              ExecStart = lib.getExe censusScript;
              TimeoutStartSec = "10min";
            }
            (serviceOneshotDefaults { })
            (harden {
              MemoryMax = "512M";
            })
            ioTier.background
          ];
        };

        # --- Hermes Agent forgejo access (added 2026-08-19 read-only; owner
        # decision 2026-09-23: write:repository token + write-collaborator on
        # every lars-owned repo — converger sweep; repo-level deletion stays
        # structurally impossible via the collaborator role) ---
        # mkIf hermes: the token is chown'd to the hermes user in ExecStartPost,
        # which only exists when the hermes service is enabled.
        # hermesCfg (from _forgejo-scripts.nix) uses 'or {}' so a standalone
        # nixosModules.forgejo consumer without nixosModules.hermes evaluates cleanly.
        systemd.services.forgejo-hermes-token = lib.mkIf (hermesCfg.enable or false) {
          description = "Provision hermes-agent Forgejo user + write token + repo grants";
          after = [
            "forgejo.service"
            "forgejo-generate-token.service"
          ];
          wants = [ "forgejo.service" ];
          wantedBy = [ "forgejo.service" ];
          startLimitBurst = 5;
          startLimitIntervalSec = 300;
          inherit onFailure;
          restartTriggers = [
            (lib.getExe hermesForgejoToken)
            (lib.getExe hermesForgejoTokenDeliver)
          ];
          unitConfig.RequiresMountsFor = lib.optionals dedicated [ stateDir ];
          unitConfig.ConditionPathExists = subvolMigratedCondition;
          serviceConfig = lib.mkMerge [
            {
              Type = "oneshot";
              # forgejo-user idiom (tokenGen): CLI runs directly, no runuser —
              # PAM cannot open a session inside harden {} (documented gotcha,
              # 2026-07-17 forgejo-oidc-setup incident). The only root step is
              # the delivery below.
              User = "forgejo";
              Group = "forgejo";
              # 30 readiness tries × (curl --max-time 5 + sleep 1) + CLI ops + the
              # per-repo collaborator sweep (~50-200ms per PUT on loopback across
              # ~200 repos) ≈ 6min budget
              TimeoutStartSec = "6min";
              RemainAfterExit = true;
              # "+" = full-privilege escape hatch (gitea-runner's
              # +forgejo-gen-runner-token idiom): installs the staged token as
              # hermes:hermes 0400 into /run. Runs after ExecStart on every
              # successful start — i.e. on boot and on explicit restart of this
              # unit (deploy.sh restarts it post-switch). It does NOT rerun on a
              # plain forgejo.service restart because RemainAfterExit keeps this
              # unit active and wantedBy skips already-active units.
              ExecStartPost = [ ("+" + lib.getExe hermesForgejoTokenDeliver) ];
            }
            (harden { })
            (serviceOneshotDefaults { })
          ];
          script = lib.getExe hermesForgejoToken;
        };

        # The same idiom for CI View (modules/nixos/services/ciview.nix): a
        # READ-ONLY token of the primary user, staged under the state directory
        # and delivered to /run as ciview:ciview. No collaborator sweep and no
        # admin token, so it orders after forgejo.service alone. The viewer
        # reads what its owner reads; nothing can be written with this token.
        systemd.services.forgejo-ciview-token = lib.mkIf (civiewCfg.enable or false) {
          description = "Mint the read-only Forgejo token of CI View";
          after = [ "forgejo.service" ];
          wants = [ "forgejo.service" ];
          wantedBy = [ "forgejo.service" ];
          startLimitBurst = 5;
          startLimitIntervalSec = 300;
          inherit onFailure;
          restartTriggers = [
            (lib.getExe civiewForgejoToken)
            (lib.getExe civiewForgejoTokenDeliver)
          ];
          unitConfig.RequiresMountsFor = lib.optionals dedicated [ stateDir ];
          unitConfig.ConditionPathExists = subvolMigratedCondition;
          serviceConfig = lib.mkMerge [
            {
              Type = "oneshot";
              # forgejo-user idiom (tokenGen): the CLI runs as the forgejo user
              # directly, no runuser (PAM cannot open a session inside harden {}).
              # The only root step is the delivery into /run.
              User = "forgejo";
              Group = "forgejo";
              # 30 readiness tries x (curl --max-time 5 + sleep 1) + the CLI mint
              TimeoutStartSec = "5min";
              RemainAfterExit = true;
              # "+" = full-privilege step: installs the staged token as
              # ciview:ciview 0400 into /run, on every boot and on every restart
              # of this unit (deploy.sh restarts it when its scripts change).
              ExecStartPost = [ ("+" + lib.getExe civiewForgejoTokenDeliver) ];
            }
            (harden { })
            (serviceOneshotDefaults { })
          ];
          script = lib.getExe civiewForgejoToken;
        };

        # Mints (or reuses) the narrow read-only token the CI runner's git
        # credential helper answers checkouts with — the 2026-12-29
        # host-mode diagnosis: actions/checkout's fetch of the internal
        # server URL had no credentials and every job of every repository
        # died at its first step. The runner unit takes the staged file as
        # a systemd credential (LoadCredential below), so no delivery leg
        # is needed. The runner orders after this unit (wants + after),
        # because LoadCredential fails the start when the file is missing.
        systemd.services.forgejo-ci-checkout-token = {
          description = "Mint the read-only Forgejo token the CI runner checks out with";
          after = [ "forgejo.service" ];
          wants = [ "forgejo.service" ];
          wantedBy = [ "forgejo.service" ];
          startLimitBurst = 5;
          startLimitIntervalSec = 300;
          inherit onFailure;
          restartTriggers = [
            (lib.getExe ciCheckoutForgejoToken)
            (lib.getExe ciCheckoutForgejoTokenDeliver)
            (lib.getExe ciCheckoutCredHelper)
          ];
          unitConfig.RequiresMountsFor = lib.optionals dedicated [ stateDir ];
          unitConfig.ConditionPathExists = subvolMigratedCondition;
          serviceConfig = lib.mkMerge [
            {
              Type = "oneshot";
              User = "forgejo";
              Group = "forgejo";
              TimeoutStartSec = "5min";
              RemainAfterExit = true;
              # "+" = full-privilege step: installs the staged token as
              # 0440 root:gitea-runner-cache in /run, on every boot and on
              # every restart of this unit (deploy.sh restarts it when its
              # scripts change). The runner unit reads it there through the
              # credential helper.
              ExecStartPost = [ ("+" + lib.getExe ciCheckoutForgejoTokenDeliver) ];
            }
            (harden { })
            (serviceOneshotDefaults { })
          ];
          script = lib.getExe ciCheckoutForgejoToken;
        };

        systemd.services.forgejo-generate-token = {
          description = "Generate Forgejo API token";
          after = [ "forgejo.service" ];
          wants = [ "forgejo.service" ];
          wantedBy = [ "forgejo.service" ];
          restartTriggers = [ (lib.getExe tokenGen) ];
          unitConfig.RequiresMountsFor = lib.optionals dedicated [ stateDir ];
          unitConfig.ConditionPathExists = subvolMigratedCondition;
          serviceConfig = lib.mkMerge [
            {
              Type = "oneshot";
              User = "forgejo";
              Group = "forgejo";
              RemainAfterExit = true;
            }
            (harden { })
          ];
          script = lib.getExe tokenGen;
        };

        systemd.services.forgejo-oidc-setup = lib.mkIf config.services.pocket-id-config.enable {
          description = "Configure Forgejo OIDC authentication source (Pocket ID)";
          after = [
            "forgejo.service"
            "pocket-id-provision.service"
            "dnsblockd.service"
          ]
          ++ forgejoOidcGate.after;
          wants = [
            "forgejo.service"
            "pocket-id-provision.service"
            "dnsblockd.service"
          ]
          ++ forgejoOidcGate.wants;
          wantedBy = [ "forgejo.service" ];
          restartTriggers = [ (lib.getExe oidcSetupScript) ];
          unitConfig.RequiresMountsFor = lib.optionals dedicated [ stateDir ];
          unitConfig.ConditionPathExists = subvolMigratedCondition;
          serviceConfig = lib.mkMerge [
            {
              Type = "oneshot";
              User = "forgejo";
              Group = "forgejo";
              RemainAfterExit = true;
              LoadCredential = [
                "forgejo-oidc-client-secret:${config.services.pocket-id.dataDir}/client-secrets/forgejo"
              ];
              ExecStartPre =
                forgejoDnsGate.serviceConfig.ExecStartPre ++ forgejoOidcGate.serviceConfig.ExecStartPre;
              # Must exceed the 300s OIDC gate budget (slow-boot dnsblockd)
              TimeoutStartSec = "6min";
            }
            (harden { })
            (serviceOneshotDefaults { })
          ];
          script = lib.getExe oidcSetupScript;
        };

        systemd.services.forgejo-ssh-keys = {
          description = "Add declarative SSH keys, commit emails, and key verification to Forgejo users";
          after = [
            "forgejo.service"
            "forgejo-generate-token.service"
          ];
          wants = [ "forgejo-generate-token.service" ];
          wantedBy = [ "forgejo.service" ];
          startLimitBurst = 5;
          startLimitIntervalSec = 300;
          inherit onFailure;
          restartTriggers = [ (lib.getExe addKeysScript) ];
          unitConfig.RequiresMountsFor = lib.optionals dedicated [ stateDir ];
          unitConfig.ConditionPathExists = subvolMigratedCondition;
          serviceConfig = lib.mkMerge [
            {
              Type = "oneshot";
              User = "forgejo";
              Group = "forgejo";
              RemainAfterExit = true;
            }
            (harden { })
            (serviceOneshotDefaults { })
          ];
          script = lib.getExe addKeysScript;
        };

        # --- Dedicated Samsung-TLC subvolume at the dataDir (Set-B storage,
        # staged-primary plan gate G1). Everything below is mkIf dedicated:
        # the option flips on ONLY after the migration script moved the data.
        fileSystems.${stateDir} = lib.mkIf dedicated (mkFilesystem {
          device = "/dev/disk/by-label/tlc";
          fsType = "btrfs";
          options = [
            "subvol=hot/forgejo"
            "compress=zstd"
            "noatime"
            "nodiscard"
            "space_cache=v2"
            # nofail: a missing Samsung degrades to forgejo NOT starting
            # (ConditionPathIsMountPoint on the family head), never a dead
            # boot.
            "nofail"
          ];
        });

        systemd.services.forgejo-subvol-bootstrap = lib.mkIf dedicated {
          description = "Idempotently create the forgejo subvolume on the hot-DB disk";
          # The mount unit pulls this in (WantedBy → Wants) and waits
          # (before): fstab cannot create BTRFS subvolumes, so the subvol
          # must exist before ${dataDirMountUnit} can ever mount it — the
          # test-cv pool-fmt chicken-and-egg class.
          #
          # 2026-09-29 lesson (the hot-user-caches-nix-bootstrap autopsy,
          # /proc/10158/stack): a sandboxed bootstrap child hung PRE-EXEC in
          # autofs_wait — systemd's namespace builder MNT_DETACHes autofs
          # mounts via umount2(), the umount's path lookup blocked on a
          # PENDING direct autofs, and the autofs can only be satisfied by
          # the very mount job queued behind this service. A bootstrap
          # ordered before= a mount MUST carry job-level timeouts: they
          # cancel the JOB (freeing the mount) even though the D-state
          # process itself is unkillable until reboot. The hot-user-caches
          # module deleted its bootstrap entirely (disko owns provisioning);
          # this one stays because hot/forgejo is deliberately NOT a disko
          # subvol (runtime-created service state) — so it gets the
          # timeout armor instead. If this ever fires, the wedged child
          # lingers harmlessly until the next reboot.
          wantedBy = [ dataDirMountUnit ];
          before = [ dataDirMountUnit ];
          after = [ "mnt-hot.mount" ];
          wants = [ "mnt-hot.mount" ];
          unitConfig = {
            RequiresMountsFor = [ "/mnt/hot" ];
            JobTimeoutSec = "4min";
            JobRunningTimeoutSec = "4min";
          };
          path = [
            pkgs.btrfs-progs
            pkgs.coreutils
          ];
          serviceConfig = lib.mkMerge [
            {
              Type = "oneshot";
              User = "root";
              RemainAfterExit = true;
              TimeoutStartSec = "2min";
            }
            (serviceOneshotDefaults { })
            (harden {
              # btrfs subvolume create is a privileged ioctl; chown for the
              # forgejo user; CAP_FOWNER for the chmod on the freshly chown'd
              # subvol — chmod is FOWNER-gated for non-owners and
              # CAP_DAC_OVERRIDE does NOT cover it (the sibling
              # hot-user-caches bootstrap failed live on exactly this,
              # 2026-09-20). harden{}'s empty bounding set would EPERM all.
              CapabilityBoundingSet = "CAP_SYS_ADMIN CAP_CHOWN CAP_DAC_OVERRIDE CAP_FOWNER";
              # The MOUNT ROOT — never a subdir inside it (226 class):
              # RequiresMountsFor above guarantees the root exists before
              # the namespace is built.
              ReadWritePaths = [ "/mnt/hot" ];
            })
          ];
          script = ''
            set -euo pipefail
            subvol=/mnt/hot/hot/forgejo
            if ${pkgs.btrfs-progs}/bin/btrfs subvolume show "$subvol" >/dev/null 2>&1; then
              echo "forgejo-subvol-bootstrap: $subvol already exists"
            else
              mkdir -p /mnt/hot/hot
              ${pkgs.btrfs-progs}/bin/btrfs subvolume create "$subvol"
              echo "forgejo-subvol-bootstrap: created $subvol"
            fi
            chown forgejo:forgejo "$subvol"
            chmod 0750 "$subvol"
          '';
        };

        assertions =
          lib.optionals dedicated [
            {
              assertion = config.fileSystems ? "/mnt/hot";
              message = "services.forgejo.dedicatedSubvolume requires the /mnt/hot Samsung-toplevel mount (hardware-configuration.nix) — forgejo-subvol-bootstrap creates the subvol through it.";
            }
          ]
          ++ [
            {
              assertion = runnerCacheTrim.targetBytes < runnerCacheTrim.limitBytes;
              message = "services.forgejo.runnerCacheTrim: targetBytes (${toString runnerCacheTrim.targetBytes}) must be below limitBytes (${toString runnerCacheTrim.limitBytes}).";
            }
          ];

        # 8h btrbk leg freshness collector (fail-closed): reads the newest
        # COMPLETED received subvol pool-side and emits forgejo_subvol_backup_*
        # — the Gatus check on the registry entry below fails on absence of
        # the fresh=1 metric (no phantom greens; scrape failure writes only
        # scrape_errors 1). Completion is the subvolume's read-only flag:
        # `btrfs receive` writes into the final name, so an in-flight receive
        # carries a fresh mtime and several entries within seconds (the
        # 2026-11-29 projects phantom, same collector body).
        # Threshold 12h = one missed 8h slot tolerated. Body + fixture:
        # scripts/subvol-backup-freshness.sh.
        systemd.services.forgejo-subvol-backup-metrics = lib.mkIf dedicated {
          description = "Forgejo subvol backup freshness metrics (8h btrbk leg)";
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
              --dir /mnt/pool/backups/forgejo-subvol \
              --prefix forgejo \
              --max-age 43200 \
              --min-entries 3 \
              --textfile-dir /var/lib/prometheus-node-exporter/textfile_collectors
          '';
        };

        systemd.timers.forgejo-subvol-backup-metrics = lib.mkIf dedicated {
          description = "Periodic forgejo subvol backup freshness collection";
          wantedBy = [ "timers.target" ];
          timerConfig = {
            OnCalendar = "*-*-* *:00/5:00";
            Persistent = true;
          };
        };

        # Stray/incomplete receive targets (a storm-killed btrbk run leaves a
        # partial subvol that btrbk never auto-deletes) poison the leg: every
        # later run exits 10 and pages OnFailure on a SUCCEEDED backup
        # (2026-10-11: the trip #2663 partial lingered all morning until the
        # owner ran btrbk clean by hand). Daily sweep — btrbk's own
        # prescription; quiet by design, kills already page via the main unit.
        systemd.services.btrbk-forgejo-clean = lib.mkIf dedicated {
          description = "Clean stray/incomplete btrbk receive targets (forgejo subvol leg)";
          unitConfig.RequiresMountsFor = [
            "/mnt/pool"
            "/mnt/hot"
          ];
          # The config's btrfs-progs-sudo backend shells out through
          # "sudo -n <cmd>" even as root, and a plain ExecStart gives the
          # unit no sudo wrapper: exit 10 every night ("sudo: command not
          # found") since 2026-10-11, first seen in the journal 2026-11-21.
          script = ''
            export PATH=/run/wrappers/bin:$PATH
            exec ${pkgs.btrbk}/bin/btrbk -c /etc/btrbk/forgejo.conf clean /mnt/pool/backups/forgejo-subvol
          '';
          serviceConfig = lib.mkMerge [
            (serviceOneshotDefaults { })
            ioTier.background
            {
              Type = "oneshot";
              User = "root";
              TimeoutStartSec = "2h";
            }
          ];
        };

        systemd.timers.btrbk-forgejo-clean = lib.mkIf dedicated {
          description = "Daily forgejo btrbk stray-target cleanup";
          wantedBy = [ "timers.target" ];
          timerConfig = {
            OnCalendar = "*-*-* 04:15:00";
            Persistent = true;
            RandomizedDelaySec = "10m";
          };
        };

        # Restore drill (plan M04): weekly, prove BOTH recovery paths —
        # (1) newest `forgejo dump` zip (transaction-consistent: DB + repos
        # + config + LFS), (2) newest btrbk-received subvol pool-side
        # (crash-consistent whole-state). Any failure exits 1 → OnFailure
        # pages. Deliberate-event alerting (unit-state, github-auto-assign
        # pattern) instead of a freshness collector — a drill is an event,
        # not a continuous signal (plan deviation noted: F19's metric+Gatus
        # simplified to onFailure + monitoredServices).
        # "Backups you have never restore-tested are hopes, not backups."
        systemd.services.forgejo-restore-drill = lib.mkIf dedicated {
          description = "Weekly restore drill: verify forgejo dump zip + received subvol";
          unitConfig.RequiresMountsFor = [ "/mnt/pool" ];
          inherit onFailure;
          path = [
            pkgs.unzip
            pkgs.git
            pkgs.sqlite
            pkgs.coreutils
            pkgs.findutils
            pkgs.gnugrep
          ];
          serviceConfig = lib.mkMerge [
            {
              Type = "oneshot";
              User = "root";
              # 60min: the drill streams a ~27G zip off the HDD pool; under
              # IO-storm nights 30min only covered ~12G of read (live
              # 2026-10-27 force-run timed out mid-verification).
              TimeoutStartSec = "60min";
            }
            (serviceOneshotDefaults { })
            (harden {
              MemoryMax = "2G";
              # Restore drill must read forgejo-owned 0600 dump/subvol files as
              # root; the empty default bounding set strips DAC bypass and made
              # two consecutive Sundays fail as false negatives (2026-10-27
              # storage audit F4).
              CapabilityBoundingSet = "CAP_FOWNER CAP_DAC_READ_SEARCH";
            })
            ioTier.background
          ];
          script = ''
            set -euo pipefail
            fails=0

            fsck_sample() {
              # $1 = label, $2.. = repo dirs (bare or normal)
              local label="$1"; shift
              local n=0
              for repo in "$@"; do
                n=$((n + 1))
                if git -C "$repo" fsck --no-progress >/dev/null 2>&1; then
                  echo "  drill[$label]: fsck OK  $repo"
                else
                  echo "  drill[$label]: fsck FAILED $repo" >&2
                  fails=$((fails + 1))
                fi
                [ "$n" -ge 5 ] && break
              done
              [ "$n" -gt 0 ] || { echo "  drill[$label]: NO repos found" >&2; fails=$((fails + 1)); }
            }

            # ---- Path 1: newest dump zip ----
            zip=$(ls -1 /mnt/pool/backups/forgejo/forgejo-*.zip 2>/dev/null | sort | tail -1 || true)
            if [ -n "$zip" ]; then
              echo "drill: dump path — $(basename "$zip")"
              scratch=$(mktemp -d)
              unzip -q "$zip" -d "$scratch"
              # DB integrity: forgejo dump carries the DB as forgejo-db.sql
              # (sqlite backend dumps to SQL text). Rebuild + integrity-check.
              dbsql=$(find "$scratch" -maxdepth 2 -name '*db*.sql' | head -1 || true)
              if [ -n "$dbsql" ]; then
                if sqlite3 "$scratch/drill.db" < "$dbsql" \
                  && sqlite3 "$scratch/drill.db" 'PRAGMA integrity_check;' | grep -q '^ok$'; then
                  echo "  drill[dump]: db rebuild + integrity_check OK"
                else
                  echo "  drill[dump]: db integrity FAILED" >&2
                  fails=$((fails + 1))
                fi
              else
                echo "  drill[dump]: no *.sql db found in zip" >&2
                fails=$((fails + 1))
              fi
              mapfile -d "" -t repos < <(find "$scratch" -type d -name objects -prune \
                -execdir test -d '{}/../refs' \; -print0 2>/dev/null \
                | head -z -n 5 || true)
              # normalize: we want the repo ROOT (parent of objects/), not objects/
              roots=()
              for r in "''${repos[@]}"; do roots+=("$(dirname "$r")"); done
              fsck_sample dump "''${roots[@]}"
              rm -rf "$scratch"
            else
              echo "drill: dump path — NO zip found in /mnt/pool/backups/forgejo" >&2
              fails=$((fails + 1))
            fi

            # ---- Path 2: newest btrbk-received subvol (read in place) ----
            recv=/mnt/pool/backups/forgejo-subvol
            newest=$(ls -1 "$recv" 2>/dev/null | grep -E '^forgejo\.' | sort | tail -1 || true)
            if [ -n "$newest" ]; then
              echo "drill: subvol path — $newest"
              mapfile -d "" -t rrepos < <(find "$recv/$newest" -type d -name objects -prune \
                -execdir test -d '{}/../refs' \; -print0 2>/dev/null \
                | head -z -n 5 || true)
              rroots=()
              for r in "''${rrepos[@]}"; do rroots+=("$(dirname "$r")"); done
              fsck_sample subvol "''${rroots[@]}"
            else
              echo "drill: subvol path — no received subvol yet (pre-first-slot is expected once; persistent absence = btrbk-forgejo broken)" >&2
              fails=$((fails + 1))
            fi

            if [ "$fails" -gt 0 ]; then
              echo "drill: FAILED ($fails problem(s))" >&2
              exit 1
            fi
            echo "drill: OK — both recovery paths verified"
          '';
        };

        systemd.timers.forgejo-restore-drill = lib.mkIf dedicated {
          description = "Weekly forgejo restore drill";
          wantedBy = [ "timers.target" ];
          timerConfig = {
            # Sunday 06:00 — after the 03:30 dump + the 05:40 btrbk slot.
            OnCalendar = "Sun *-*-* 06:00:00";
            Persistent = true;
          };
        };

        services.forgejo-runner = {
          package = pkgs.forgejo-runner;
          instances.${hostName} = {
            enable = true;
            # v13 module contract (2026-11-06 float, gitea-actions-runner
            # removal): at least one server connection with a uuid+token
            # pair, asserted at eval. The REAL pair is runtime-provisioned
            # (forgejo-provision-runner carries the legacy .runner identity
            # so the uuid the Forgejo server knows is preserved); preStart
            # renders the real values over these placeholders via
            # replace-secret — the upstream nixos-test pattern, extended to
            # the token because ours is written INSIDE the unit start (a
            # LoadCredential/secrets-shape token would demand the file
            # BEFORE ExecStartPre runs — the 2026-10-16 tmpfs boot-failure
            # class). Placeholders never reach the daemon: ExecStart points
            # at the rendered copy.
            settings = runnerSettings // {
              server.connections.default = {
                url = forgejoUrl;
                uuid = "@UUID@";
                token = "@TOKEN@";
              };
            };
          };
        };

        # Warm-cache CI (wave-1 #7, 2026-10-16): host-mode jobs inherit the
        # runner's env, so pointing the standard cache vars at ONE persistent
        # location turns every workflow's first cold build into a one-time
        # cost. /mnt/buildcache is the house build-cache disk (unsnapshotted,
        # churn-safe — the same home ~/.npm and GOMODCACHE already converged
        # onto for interactive work). A DynamicUser cannot own tmpfiles
        # dirs, so the dirs are group-owned by a static group the runner
        # joins via SupplementaryGroups; RequiresMountsFor keeps the runner
        # from starting against a shadow dir on the QLC root (loud Gatus,
        # never silent churn).
        users.groups.gitea-runner-cache = { }; # legacy family name kept (docs/todo/services.md decision row)

        systemd.services."forgejo-runner-${utils.escapeSystemdPath hostName}" = {
          after = [
            "forgejo.service"
            # The credential the checkout helper answers with is minted by
            # this unit; LoadCredential fails the runner's start when the
            # staged file does not exist yet.
            "forgejo-ci-checkout-token.service"
          ];
          wants = [
            "forgejo.service"
            # Parallel pull of the repair walks (see the cache-repair unit
            # below): every runner START re-fires a fresh repair run, so a
            # switch-renumbered DynamicUser uid is fixed at the same moment
            # the runner comes back — with NO ordering edge, so a starved
            # repair never delays the runner's start chain.
            "forgejo-runner-${utils.escapeSystemdPath hostName}-cache-repair.service"
            "forgejo-ci-checkout-token.service"
          ];
          # wantedBy forgejo.service, NOT the nixpkgs default multi-user.target:
          # a long-running unit in multi-user.wants gets an implicit
          # Before=multi-user.target, which together with after=forgejo here and
          # forgejo's dnsGate After=multi-user (lib/default.nix mkDnsGate) formed
          # an ordering cycle — systemd deleted this unit's start job on EVERY
          # boot/switch (2026-10-25 boot: dead ~11h; 2026-10-26 deploys: restart
          # start-leg eaten, runner left dead). The explicit After=forgejo
          # suppresses the implicit before-edge under forgejo.wants — the same
          # reason forgejo-oidc-setup (also after+wantedBy forgejo) never cycles.
          wantedBy = lib.mkForce [ "forgejo.service" ];
          startLimitBurst = 5;
          startLimitIntervalSec = 300;
          # Same inert-until-finalized gate as the rest of the stateful family:
          # without it the runner's +forgejo-gen-runner-token ExecStartPre hammers
          # a skipped (API-down) forgejo in a ~63s fail-loop on every dedicated
          # generation deployed before `migrate-forgejo-subvol.sh finalize`
          # (observed live 2026-10-06, boots -3..0).
          unitConfig.RequiresMountsFor = lib.optionals dedicated [ stateDir ] ++ [
            "${runnerCacheRoot}"
          ];
          unitConfig.ConditionPathExists = subvolMigratedCondition;
          # Host-mode CI jobs inherit the runner's PATH — the hub workflow
          # (eventcatalog-hub build.yml) invokes these OUTSIDE nix shells:
          # nix (go_1_27 shell), jq (sources.json parsing), python3
          # (merge.py), go/git/npm/node/gcc (workspace build steps), and
          # gzip+gnutar (the 2026-10-16 first-run discovery: vendored
          # tarball extraction exec'd gzip and the unit PATH had none —
          # run 96 died at "tar (child): gzip: Cannot exec"). curl is for
          # the publish step's dispatch callbacks.
          path = [
            pkgs.nix
            pkgs.jq
            pkgs.python3
            pkgs.go
            pkgs.git
            pkgs.nodejs
            pkgs.gzip
            pkgs.gnutar
            pkgs.gcc
            pkgs.curl
            # unzip: the dprint installer action execs it (or 7z) to unpack
            # its release archive — the 2026-12-30 go-compliance
            # "dprint + actionlint" job died "either unzip or 7z is
            # required to install dprint" without it.
            pkgs.unzip
          ];
          # Render the real connection config the daemon runs with: copy the
          # module-generated yaml (uuid/token as @PLACEHOLDER@s — valueless
          # to anyone reading the store copy) and substitute the provisioned
          # pair. This rides INSIDE the mkForce'd ExecStartPre list below —
          # a plain preStart sugar entry is DISPLACED by ExecStartPre mkForce
          # (live 2026-11-07: the rendered unit carried only the two + legs,
          # no cp; the v13 daemon demands connection-config.yaml at start and
          # crash-looped under the ensure timer after the 11-06 state-dir
          # recreation, 6164fc7b1 migration gap). Runs after forgejo-
          # provision-runner one leg earlier — the files it read are written
          # by that leg. replace-secret, not sed: the token never appears on
          # an argv (fish_history/ps class).
          serviceConfig = lib.mkMerge [
            {
              # mkForce: the v13 module sets on-failure/10 PLAIN (forgejo-runner.nix:511).
              # "always" additionally covers clean-exit deaths (poller fatal-but-exit-0);
              # systemd never auto-restarts manual/stop-propagated stops, so the
              # ensure timer stays the recovery path for those. 5s spacing keeps
              # a crash loop under StartLimitIntervalSec=300/burst=5 so the unit
              # never locks itself out of its own recovery.
              Restart = lib.mkForce "always";
              RestartSec = lib.mkForce "5s";
              # Outlives runner.shutdown_timeout=60s (above) so the graceful
              # drain is never cut to SIGKILL.
              TimeoutStopSec = "120s";
              Environment = [
                "GOMODCACHE=${runnerCacheRoot}/gomodcache"
                "GOCACHE=${runnerCacheRoot}/gocache"
                "npm_config_cache=${runnerCacheRoot}/npm"
                # Host-mode jobs inherit the unit env, and git inside the
                # checkout action consults these for the internal server
                # URL — without them the fetch dies "could not read
                # Username" (the 2026-12-29 diagnosis: every job of every
                # repository failed at checkout). The helper reads the
                # token from $CREDENTIALS_DIRECTORY, never an argv.
                "GIT_CONFIG_COUNT=2"
                "GIT_CONFIG_KEY_0=credential.http://localhost:3000.helper"
                "GIT_CONFIG_VALUE_0=${lib.getExe ciCheckoutCredHelper}"
                "GIT_CONFIG_KEY_1=credential.http://127.0.0.1:3000.helper"
                "GIT_CONFIG_VALUE_1=${lib.getExe ciCheckoutCredHelper}"
              ];
              # The token itself is delivered to /run/forge-ci-checkout-token
              # (0440 root:gitea-runner-cache) by forgejo-ci-checkout-token's
              # root ExecStartPost leg — NOT a systemd LoadCredential: the
              # mkForce'd empty list below exists because a credential whose
              # source is written DURING the start chain fails the start on
              # a fresh host (2026-10-16 class). A missing /run file only
              # degrades to the old "could not read Username" behavior; the
              # runner stays up and the next mint run heals it.
              # The v13 module no longer sets ProtectSystem=strict (the
              # gitea-actions-runner module did); kept as inert armor for a
              # future sandbox re-add — the cache env needs the exemption
              # either way (run 99 EROFS precedent).
              ReadWritePaths = [ "${runnerCacheRoot}" ];
              ExecStartPre = lib.mkForce [
                ("+" + lib.getExe genRunnerToken)
                ("+" + lib.getExe provisionRunner)
                # Root leg: provision the shared cache root for the group
                # (run #235 class — see the UMask comment above). Setgid so
                # every job-created subdir inherits gitea-runner-cache;
                # the recursive chgrp/chmod repairs files left by a DEAD
                # DynamicUser uid so the new job user keeps write access.
                (
                  "+"
                  + pkgs.writeShellScript "forgejo-provision-runner-cache" ''
                    install -d -o root -g gitea-runner-cache -m 2770 \
                      ${runnerCacheRoot} \
                      ${runnerCacheRoot}/ec-hub \
                      ${runnerCacheRoot}/gf-logs 2>/dev/null || true
                    # The chgrp -R/chmod -R repair walks used to live HERE
                    # (inside TimeoutStartSec=3min). Under the 2026-11-14 IO
                    # storm (PSI 99) the walk starved, the start timed out,
                    # and the 5-min ensure timer refired it all day — the
                    # walk also held the boot transaction open, which
                    # blocked systemd-analyze (boot-metrics) and thus every
                    # deploy (§10 phantom-metric gate). The walks moved to
                    # forgejo-runner-…-cache-repair.service: a timer-driven
                    # oneshot with its own 30-min budget + a stale-uid
                    # guard, PARALLEL to this start chain (wants, no
                    # ordering) — the runner never waits on a repair again.
                  ''
                )
                # Root leg: render connection-config.yaml from the store
                # placeholder yaml + the provisioned identity pair (see the
                # render comment above serviceConfig).
                (
                  "+"
                  + pkgs.writeShellScript "forgejo-render-runner-config" ''
                    cp -v ${config.services.forgejo-runner.instances."${hostName}".configFile} ./connection-config.yaml
                    chmod u+w ./connection-config.yaml
                    ${lib.getExe pkgs.replace-secret} '@UUID@' "${runnerStateDir}/.uuid" ./connection-config.yaml
                    ${lib.getExe pkgs.replace-secret} '@TOKEN@' "${runnerStateDir}/.token" ./connection-config.yaml
                    chmod u-w ./connection-config.yaml
                    # v13 rejects dual connection sources ("server connection
                    # conflict between .runner and config") — the legacy
                    # act_runner-register file must go once its uuid/token
                    # pair is carried into .uuid/.token by provision. Retired
                    # live 2026-11-08 02:35 (moved out of the state dir).
                    rm -f ./.runner
                  ''
                )
              ];
              # The rendered copy, not the module's placeholder configFile.
              ExecStart = lib.mkForce "${lib.getExe config.services.forgejo-runner.package} daemon --config ${runnerStateDir}/connection-config.yaml";
              TimeoutStartSec = "3min";
              MemoryMax = "16G";
              SupplementaryGroups = [ "gitea-runner-cache" ];
              # Durable uid-fragility fix (eventcatalog-hub run #235 class,
              # 2026-11-08): a NixOS switch renumbers the DynamicUser, and
              # cache dirs owned by the DEAD uid became unwritable to the
              # new job user ("Build-state root ... missing or unwritable
              # after 6 retries"). The group carries the permission from
              # now on: UMask=002 makes everything the job creates
              # group-writable, setgid on the cache root makes every
              # subdir inherit gitea-runner-cache, and the root ExecStartPre
              # leg below re-asserts owner/group/mode and repairs legacy
              # old-uid entries on every start (idempotent; the walk is
              # cache-disk cheap).
              UMask = "002";
              # Kill any LoadCredential the module would generate from a
              # secrets attr (currently none): systemd sets up credentials
              # BEFORE ExecStartPre, but the identity files are written
              # INSIDE the start on a fresh host (/run is tmpfs) — every
              # boot would fail the CREDENTIALS step into start-limit-hit
              # (2026-10-16 class). Identity flows via the state-dir files
              # + replace-secret render instead.
              LoadCredential = lib.mkForce [ ];
            }
            ioTier.build
          ];
        };

        # Fourth stop class (2026-11-03): the runner's
        # RequiresMountsFor=/mnt/buildcache/ci-runner-cache makes
        # mnt-buildcache.mount a hard Requires=, so the buildcache recovery
        # remount STOPS the runner with the mount (Requires stop propagation).
        # deploy.sh starts that recovery after every switch, so the runner was
        # killed mid-deploy at 21:11:01 and the post-deploy smoke FAILed 72s
        # before the ensure timer restarted it. Registering it here makes the
        # recovery converge it inside the same run; the buildcache module's
        # coverage assertion (config.assertions) keeps this row honest.
        services.buildcache.recoveryRestartUnits = [
          "forgejo-runner-${utils.escapeSystemdPath hostName}.service"
          "projects-management-automation.service"
        ];

        # Keep-alive (2026-10-27, owner directive "the runner should just
        # run"): three stop classes have left CI dark with the unit enabled
        # and nothing re-pulling it — the ordering-cycle class (2026-10-25/26
        # switches ate the start leg; root-fixed via late-applications.target
        # in gen-955, boot-transaction leg still verify-pending), external
        # parallel-session stops (2026-10-27 20:29: clean "Stopping" with no
        # start leg; owner restarted it 17 min later), and start-limit
        # lockouts (the gen-runner-token ExecStartPre fail-loop while forgejo
        # is down). The ensure timer converges all three within one cadence:
        # is-active → exit; else reset-failed + start --no-block (the
        # pool-usb-recovery serialization rule — never block a timer oneshot
        # on a 3min TimeoutStartSec start). The unit's own gates stay
        # authoritative: a start against unmet Conditions/RequiresMountsFor
        # is an instant condition-skip no-op, not a fight, so the pre-finalize
        # dedicated generation stays safely down. Deliberate downtime = MASK
        # the runner unit, not stop it. Shape: the llama-chat-ensure pattern
        # (timer-driven oneshot, no RemainAfterExit, Restart unset = no —
        # the timer IS the retry).
        systemd.services."forgejo-runner-${utils.escapeSystemdPath hostName}-ensure" = {
          description = "Keep-alive for the forgejo runner (start it whenever it is not active)";
          # Family gate (forgejo-family-condition-audit; eval-broken HEAD
          # 176bbaf4a→ddc3ababb 2026-10-27, fixed in passing): pre-finalize
          # the marker is absent → this oneshot condition-skips instead of
          # firing reset-failed+start churn every 5 min against a runner
          # that would itself condition-skip; post-finalize it converges as
          # designed. RequiresMountsFor matches the family pattern so the
          # marker check never races the subvol mount.
          unitConfig = {
            RequiresMountsFor = lib.optionals dedicated [ stateDir ];
            ConditionPathExists = subvolMigratedCondition;
          };
          serviceConfig = {
            Type = "oneshot";
            ExecStart = "${
              pkgs.writeShellApplication {
                name = "forgejo-runner-ensure";
                runtimeInputs = [ pkgs.systemd ];
                text = ''
                  unit='forgejo-runner-${utils.escapeSystemdPath hostName}.service'
                  if systemctl is-active --quiet "$unit"; then
                    exit 0
                  fi
                  echo "forgejo-runner-ensure: $unit not active — clearing start-limit, starting (no-block)"
                  systemctl reset-failed "$unit" 2>/dev/null || true
                  systemctl start --no-block "$unit"
                '';
              }
            }/bin/forgejo-runner-ensure";
          };
        };

        systemd.timers."forgejo-runner-${utils.escapeSystemdPath hostName}-ensure" = {
          description = "Re-attempt forgejo-runner convergence every minute";
          wantedBy = [ "timers.target" ];
          # 1-min cadence (was 5min, 2026-11-24 "make it more reliable"): this
          # timer is the ONLY recovery for manual/stop-propagated stops
          # (Restart=always never fires for those), so worst-case CI dark time
          # drops from ~6 min to ~75s. The converge body is a cheap is-active
          # probe and a start against unmet gates condition-skips, so the
          # tighter cadence adds no churn.
          timerConfig = {
            OnBootSec = "2min";
            OnUnitActiveSec = "1min";
            AccuracySec = "15s";
          };
        };

        # Repair walks for the shared ci-runner-cache group ownership,
        # DECOUPLED from the runner's start chain (2026-11-14 storm class:
        # the chgrp -R leg starved at IO PSI 99 inside TimeoutStartSec=3min
        # → start-pre timeout → ensure-timer refire loop all day; the stuck
        # start job also held the boot transaction open, blinding
        # boot-metrics and blocking deploys via the §10 phantom-metric
        # gate). Design: timer-driven oneshot (the timer IS the retry —
        # oneshot+Restart is an eval-invalid shape), 30-min budget of its
        # own, stale-uid guard so the clean case costs one metadata scan
        # and zero mutating walks, pulled PARALLEL at runner start via
        # wants (no ordering edge — the runner never waits on a repair;
        # a failed/timeout repair cannot fail the runner).
        systemd.services."forgejo-runner-${utils.escapeSystemdPath hostName}-cache-repair" = {
          description = "Repair ci-runner-cache group ownership (stale DynamicUser-uid files) — decoupled from the runner start chain";
          unitConfig = {
            RequiresMountsFor = [ "${runnerCacheRoot}" ];
            ConditionPathExists = subvolMigratedCondition;
          };
          serviceConfig = {
            Type = "oneshot";
            ExecStart = "+${pkgs.writeShellScript "forgejo-runner-cache-repair" ''
              # Stale-uid guard: the mutating walks run ONLY when at least
              # one entry in the two job state roots is outside the
              # gitea-runner-cache group (dirty trees exit at the FIRST
              # offender via -quit; clean trees pay one metadata scan and
              # skip). Old-uid entries elsewhere (gomodcache et al) stay
              # tolerated read-only hits, as before.
              if ! find ${runnerCacheRoot}/ec-hub \
                     ${runnerCacheRoot}/gf-logs \
                     \( ! -group gitea-runner-cache \) -print -quit 2>/dev/null | grep -q .; then
                echo "forgejo-runner-cache-repair: job state roots group-clean — no walk needed"
                exit 0
              fi
              chgrp -R gitea-runner-cache \
                ${runnerCacheRoot}/ec-hub \
                ${runnerCacheRoot}/gf-logs 2>/dev/null || true
              chmod -R g+rwX \
                ${runnerCacheRoot}/ec-hub \
                ${runnerCacheRoot}/gf-logs 2>/dev/null || true
            ''}";
            TimeoutStartSec = "30min";
          };
        };

        systemd.timers."forgejo-runner-${utils.escapeSystemdPath hostName}-cache-repair" = {
          description = "Periodic ci-runner-cache group-ownership repair (stale-uid guard makes the clean case near-free)";
          wantedBy = [ "timers.target" ];
          timerConfig = {
            OnBootSec = "10min";
            OnUnitActiveSec = "15min";
            AccuracySec = "1min";
          };
        };

        # Size cap for the runner cache tree (2026-11-29). One metadata walk
        # per run (1.3M inodes, minutes at the idle IO tier), then eviction
        # by scripts/ci-runner-cache-trim.sh. Twice a day so a burst of hub
        # runs cannot sit over the cap for long; Persistent covers a tick
        # missed while the mount was dead (the mount gates condition-skip
        # the unit). Deliberately NOT a boot or deploy unit: the walk is too
        # heavy to ride every switch.
        systemd.services."${runnerCacheUnit}-cache-trim" = {
          description = "Keep the runner cache tree under ${
            toString (runnerCacheTrim.limitBytes / (1024 * 1024 * 1024))
          } GiB (evicts oldest job state and cache entries)";
          unitConfig = {
            RequiresMountsFor = [ runnerCacheRoot ];
            ConditionPathExists = subvolMigratedCondition;
            # A dead automount leaves a shadow dir on the QLC root: the trim
            # must never run against that.
            ConditionPathIsMountPoint = runnerCacheMount;
          };
          startLimitBurst = 3;
          startLimitIntervalSec = 300;
          inherit onFailure;
          environment = {
            CI_CACHE_ROOT = runnerCacheRoot;
            CI_CACHE_MOUNT = runnerCacheMount;
            CI_CACHE_LIMIT_BYTES = toString runnerCacheTrim.limitBytes;
            CI_CACHE_TARGET_BYTES = toString runnerCacheTrim.targetBytes;
            CI_CACHE_MIN_AGE_SECONDS = toString runnerCacheTrim.minAgeSeconds;
            # system.slice/<unit> is where systemd places a system service
            # without an explicit Slice=; the file is absent while the
            # runner is down, which reads as idle.
            CI_CACHE_BUSY_CGROUP = "/sys/fs/cgroup/system.slice/${runnerCacheUnit}.service/cgroup.procs";
            CI_CACHE_PROM_FILE = "${textfileDir}/ci-runner-cache.prom";
            CI_CACHE_LOCK_FILE = "/run/forgejo-runner-cache-trim.lock";
          };
          serviceConfig = lib.mkMerge [
            {
              Type = "oneshot";
              # root: the tree mixes root, group and dead DynamicUser uids,
              # and the read-only module dirs need CAP_DAC_OVERRIDE to
              # unlink from.
              User = "root";
              # Metadata-bound on the DRAM-less USB SSD: a cold pass under
              # load took over 15 min for 1.1M of the 1.3M inodes.
              TimeoutStartSec = "2h";
            }
            (harden {
              # The walk peaked at 0.3-0.5 GB for 356k files under the unit
              # sandbox (2026-11-30); the tree has reached 1.3M inodes, so the
              # ceiling leaves ~3x headroom (watermark audit: MemoryHigh >=
              # half of MemoryMax); throttle, not kill, is the first response.
              MemoryHigh = "2G";
              MemoryMax = "4G";
              ReadWritePaths = [
                runnerCacheRoot
                textfileDir
              ];
              CapabilityBoundingSet = "CAP_DAC_OVERRIDE CAP_FOWNER";
            })
            ioTier.maintenance
            (serviceOneshotDefaults { })
          ];
          script = "exec ${lib.getExe runnerCacheTrimScript}";
        };

        systemd.timers."${runnerCacheUnit}-cache-trim" = {
          description = "Twice-daily runner cache size cap";
          wantedBy = [ "timers.target" ];
          timerConfig = {
            OnCalendar = runnerCacheTrim.calendar;
            Persistent = true;
            RandomizedDelaySec = "10m";
          };
        };

        # Fix ownership after Gitea→Forgejo data migration (recursively)
        systemd.tmpfiles.rules =
          lib.throwIf (themeAuditErrors != [ ])
            "forgejo theme audit: ${lib.concatStringsSep "; " themeAuditErrors}"
            (
              [
                "Z ${stateDir} 0750 forgejo forgejo - -"
                "d ${forgejoBackupDir} 0750 forgejo forgejo -"
              ]
              ++ lib.optionals repoIndexerEnabled [
                "d ${forgejoIndexDir} 0750 forgejo forgejo - -"
              ]
            )
          ++ [
            # the PARENT must be declared too: tmpfiles only modes the FINAL
            # component, so an undeclared parent lands root:root 0755 and the
            # runner's group-writable children become unwritable (2026-10-16
            # run 98: Go build cache init died against the 755 parent)
            "d ${runnerCacheRoot} 2770 root gitea-runner-cache - -"
            "d ${runnerCacheRoot}/gomodcache 0770 root gitea-runner-cache - -"
            "d ${runnerCacheRoot}/gocache 0770 root gitea-runner-cache - -"
            "d ${runnerCacheRoot}/npm 0770 root gitea-runner-cache - -"
          ]
          ++ lib.mapAttrsToList (
            name: path: "L+ /var/lib/forgejo/custom/public/assets/css/${name} - - - - ${path}"
          ) forgejoThemes;

        environment.systemPackages = [
          mirrorGithubScript
          reconcileMirrorsScript
          mirrorStarredScript
          pushMirrorScript
          backPullScript
          lockCleanScript
          releaseShadowScript
          branchProtectScript
          postFlipVerifyScript
          flipRepoScript
          censusScript
          setupScript
        ];

        # Service-integration registry entry: the forgejo vHost (Layer 1 — native
        # OIDC via Pocket ID; forward-auth would double-auth), Gatus
        # health + mirror-sync checks, backup freshness, unit-state
        # monitoring, the dashboard tile, and the OIDC client registration.
        # (2026-10-25: the tile was silently LOST in the 2026-09
        # homepage.nix → PapDashboard merge — the old comment claimed it
        # "stays static in homepage.nix", a file that no longer existed.
        # The tile-coverage assertion in integration.nix now enforces this.)
        services.integration = lib.optionalAttrs (options ? services.integration) {
          forgejo = {
            inherit (cfg) enable;
            subdomain = "forgejo";
            port = cfg.settings.server.HTTP_PORT;
            vHost.layer = "plain";
            checks = [
              {
                name = "Forgejo";
                group = "Development";
                url = "http://localhost:${toString cfg.settings.server.HTTP_PORT}/api/v1/version";
                conditions = [
                  "[STATUS] == 200"
                  "[RESPONSE_TIME] < 1000"
                ];
                alert = "Forgejo down — git forge unavailable";
              }
              {
                name = "Forgejo Mirror Sync";
                group = "Development";
                url = "http://localhost:${toString config.services.prometheus.exporters.node.port}/metrics";
                interval = "5m";
                conditions = [
                  "[STATUS] == 200"
                  "[BODY] == pat(*system_forgejo_mirror_scrape_errors 0*)"
                  "[BODY] == pat(*system_forgejo_mirror_sync_stalled 0*)"
                  "[BODY] == pat(*system_forgejo_mirror_erroring 0*)"
                  # Presence-only (2026-10-16): the two counts legitimately
                  # read high during a post-boot catch-up, so exact-0 here
                  # would page every boot. Threshold paging is the SigNoz
                  # rules (Forgejo Mirror Sync Backlog / Auth Failures);
                  # a vanished line = collector blind = red.
                  "[BODY] == pat(*\nsystem_forgejo_mirror_sync_stale_count *)"
                  "[BODY] == pat(*\nsystem_forgejo_auth_failures_24h *)"
                ];
                alert = "Forgejo pull-mirror syncing broken. stalled=1: freshest mirror sync >10h old — dead queue (restart forgejo.service; the unique queue wedges after a hard freeze, cron pushes then dedup-skip silently). erroring=1: syncs actively failing — journalctl -u forgejo --grep SyncMirrors (credential-helper ENOENT / DNS allowlist rejects). scrape_errors=1: forgejo sqlite unreadable.";
              }
              {
                # Reconcile OUTCOMES (renames/transfers/deletions) — the classes
                # that were journal-only before 2026-09-18. Absent metrics = the
                # sync unit has never completed a run since the reconcile script
                # shipped; scrape_errors=0 is only written by a completed run.
                name = "Forgejo Mirror Reconcile";
                group = "Development";
                url = "http://localhost:${toString config.services.prometheus.exporters.node.port}/metrics";
                interval = "5m";
                conditions = [
                  "[STATUS] == 200"
                  "[BODY] == pat(*\nforgejo_mirror_reconcile_scrape_errors 0*)"
                  "[BODY] != pat(*\nforgejo_mirror_total 0*)"
                ];
                alert = "Forgejo mirror reconcile broken or never completed: journalctl -u forgejo-github-sync (listing failure, publish warn, or the unit never finished a run since the 2026-09-18 reconcile ship).";
              }
              {
                # Re-interval quarantine (N-strike de-escalation, 2026-11-25): a
                # mirror whose interval PATCH fails three runs in a row is
                # quarantined and the sync unit succeeds from then on, so this
                # metric is the ONLY durable signal for a zombie mirror. Absent
                # line = the re-interval pass never completed a run = red too.
                name = "Forgejo Mirror Re-interval";
                group = "Development";
                url = "http://localhost:${toString config.services.prometheus.exporters.node.port}/metrics";
                interval = "5m";
                conditions = [
                  "[STATUS] == 200"
                  "[BODY] == pat(*\nforgejo_mirror_reinterval_quarantined 0*)"
                ];
                alert = "Forgejo mirror re-interval has a quarantined repo: its interval PATCH failed 3+ runs in a row (zombie mirror: the repo row says mirror, the mirror record behind it is missing). journalctl -u forgejo-github-sync | grep quarantined names it. Repair = remove the half-created mirror on Forgejo so the next run re-mirrors it (owner decision: a delete); the quarantine clears by itself on the first 200.";
              }
              {
                # Dead pull-mirror candidates (plan M07, redesigned 2026-09-18):
                # per-repo failing syncs from forgejo's notice table, minus
                # known-stale names — catches the redirect-frozen 12-day
                # outage class that mirror_updated freshness can NEVER see
                # (TouchMirror advances it on failed syncs too; verified
                # against v15.0.8 source + live data). Fail-closed: an
                # absent dead_candidates line = scrape error = RED.
                name = "Forgejo Dead Mirror Candidates";
                group = "Development";
                url = "http://localhost:${toString config.services.prometheus.exporters.node.port}/metrics";
                interval = "5m";
                conditions = [
                  "[STATUS] == 200"
                  "[BODY] == pat(*\nforgejo_mirror_health_scrape_errors 0*)"
                  "[BODY] == pat(*\nforgejo_mirror_dead_candidates 0*)"
                  "[BODY] == pat(*\nforgejo_mirror_health_prune_candidates*)"
                ];
                alert = "Forgejo pull mirrors failing every sync for 24h+ (redirect-frozen / credential-dead class). Triage: journalctl -u forgejo-mirror-health (names printed), forgejo admin notices. Known-stale (renamed/deleted upstream) are subtracted via reconcile state. The prune_candidates line must be PRESENT (its VALUE is advisory — the remote-prune-failure class leaves the fetch fresh, no data loss; docs/services/forgejo.md); an absent line = scrape error = RED.";
              }
            ]
            ++ lib.optionals dedicated [
              {
                # 8h subvol backup leg (btrbk-forgejo): fail-closed — absence
                # of fresh=1 (never ran / scrape error) is RED by design.
                name = "Forgejo Subvol Backup (8h)";
                group = "Development";
                url = "http://localhost:${toString config.services.prometheus.exporters.node.port}/metrics";
                interval = "5m";
                conditions = [
                  "[STATUS] == 200"
                  "[BODY] == pat(*\nforgejo_subvol_backup_scrape_errors 0*)"
                  "[BODY] == pat(*\nforgejo_subvol_backup_fresh 1*)"
                ];
                alert = "Forgejo 8h subvol backup leg stale: no received subvol pool-side within 12h — journalctl -u btrbk-forgejo (send failure, pool absent, or first run still pending post-flip).";
              }
            ];
            backup = {
              # Daily forgejo dump (repos+DB+config, 03:30 + randomized delay).
              directory = "/mnt/pool/backups/forgejo";
              filePattern = "*.zip";
              maxAgeHours = 25;
            };
            monitored = true;
            homepage = {
              name = "Forgejo";
              group = "Development";
              description = "Git Forge (Pocket ID SSO, GitHub Mirror Sync)";
              icon = "forgejo.png";
            };
            oidc = {
              name = "Forgejo";
              clientId = "forgejo";
              launchURL = "https://forgejo.${config.networking.domain}";
              callbackURLs = [ "https://forgejo.${config.networking.domain}/user/oauth2/PocketID/callback" ];
            };
          };
        };

        # The sync unit itself (mirror-github + reconcile, timer-driven):
        # unit failure visibility via system-health state metrics — the
        # reconcile-outcome gatus check only sees COMPLETED runs, so a failed
        # phase (listing guard, reconcile error) must page through unit state.
        services.system-health = lib.optionalAttrs (options ? services.system-health) {
          extraMonitoredServices = lib.mkAfter (
            [
              "forgejo-github-sync"
              "forgejo-back-pull"
              "forgejo-commit-graph-lock-clean"
            ]
            ++ lib.optionals dedicated [ "forgejo-restore-drill" ]
          );
        };
      };
    };
}
