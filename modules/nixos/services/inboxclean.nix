# Runbook: docs/services/inboxclean.md
# InboxClean — SystemNix wrapper around upstream nixos-module.
#
# Deployment note (2026-10-04): repeatable paperless --checksum/--document
# flags only work on nix-built binaries from upstream rev 5d81308 or newer
# (bumps cmdguard to the released v4.1.0 slice-flag fix; proxy cmdguard
# v4.0.2 mis-parses pflag's bracketed render). Check the locked inboxclean
# input rev before relying on those flags in a manual run.
#
# The upstream module (inputs.inboxclean.nixosModules.default, nix/module.nix
# in the InboxClean repo) provides every option (enable, package, addr, dataDir,
# environmentFile, gmailCredentialsFile, gmailTokenFile, extraEnvironment,
# sync.{enable,interval,persistent}, paperless.{enable,url,tags} incl. the
# PAPERLESS_URL/TAGS env + qpdf on the sync PATH, backup.{enable,dir,calendar,
# retentionDays} incl. the mount-gated dir creator, the WAL-safe backup units
# and timer, the CLI on system PATH, and mkDefault MemoryMax/GOMEMLIMIT/
# start-limit guards) plus inboxclean-web.service, the inboxclean-sync.service
# oneshot and its timer, with OAuth seeding into the state dir — all pinned by
# upstream's `nixos-module` QEMU VM test. Since the 2026-10-08 migration this
# file layers ONLY SystemNix-specific concerns: sops secret wiring, port from
# lib/ports.nix, the llama-chat LLM brain, onFailure alert routing, the fleet
# harden baseline + IO tiering, and the Gatus/Caddy integration registry.
# DEPLOY GATE: this wrapper requires an inboxclean input rev at or past the
# 2026-10-08 module migration — against the pre-migration lock it fails eval
# on the paperless/backup options. Bump with `nix flake lock --update-input
# inboxclean` once upstream master is pushed, then merge this branch.
#
# Runbook (one-time, per Google account):
#   1. The sops secret inboxclean_gmail_credentials holds the Google OAuth
#      client credentials.json (plaintext source: ~/.inboxclean/credentials.json).
#   2. Complete the OAuth flow ONCE on the evo-x2 desktop:
#        sudo -u inboxclean \
#          GMAIL_CREDENTIALS_FILE=/var/lib/inboxclean/credentials.json \
#          GMAIL_TOKEN_FILE=/var/lib/inboxclean/token.json \
#          DB_PATH=/var/lib/inboxclean/inboxclean.db \
#          /run/current-system/sw/bin/inboxclean auth
#      (browser opens for the Google login; the token lands in the state dir
#      and persists — the module never overwrites an existing token.json).
#   3. Authenticate extra accounts the same way, one per identity —
#      `--account <name>` limits the flow to one account, and the CLI
#      itself only loops accounts whose token file is missing. Extra
#      accounts are defined in the generated accounts TOML, so the auth
#      env MUST include INBOXCLEAN_CONFIG from the web unit (learned the
#      hard way 2026-08-29: without it the CLI only sees the env-default
#      main account and fails `no account matched --account "work"`,
#      exit 75):
#        sudo -u inboxclean env \
#          INBOXCLEAN_CONFIG="$(grep -oP 'INBOXCLEAN_CONFIG=\K\S+' /etc/systemd/system/inboxclean-web.service | head -1)" \
#          GMAIL_CREDENTIALS_FILE=/var/lib/inboxclean/credentials.json \
#          GMAIL_TOKEN_FILE=/var/lib/inboxclean/token.json \
#          DB_PATH=/var/lib/inboxclean/inboxclean.db \
#          /run/current-system/sw/bin/inboxclean auth --account work
#      Log in AS the Workspace identity when the browser asks. The work
#      token lands at /var/lib/inboxclean/token-work.json. If Google
#      answers access_denied, add that Google user under "Test users" on
#      the OAuth consent screen (Cloud Console) and retry.
#      TOKENS EXPIRE — re-auth is ROUTINE while the OAuth client is in
#      "Testing" (2026-09-04 incident): Google expires testing-mode refresh
#      tokens after exactly 7 days (main issued Aug 28 04:54 died Sep 04
#      07:34-08:04). Symptom: /labels card + sync WARN `could not refresh
#      OAuth token` → `invalid_grant "Token has been expired or revoked."`,
#      cursor frozen while other accounts advance, /health still says
#      `connected` (token-presence only — phantom green). Fix: switch the
#      OAuth consent screen to "In production" (Cloud Console) FIRST —
#      testing-issued tokens stay 7-day-bombed even after the flip — then
#      re-run steps 2 and 3; the auth CLI overwrites the existing token
#      files. `invalid_grant` is permanent: no retry, restart, or redeploy
#      fixes it.
#   4. Verify: curl -s http://127.0.0.1:8099/health | jq .services.gmail
#      must show every account "connected". NOTE: on InboxClean releases
#      before the lazy-reconnect fix (web a6ec3df), /health showed the
#      clients captured at web-service START — a token minted afterwards
#      kept showing not_connected until the next deploy/restart. The
#      self-heal claim is BROKEN AGAIN on deployed 01d2c5e (2026-10-04):
#      the health-driven reconnect passed the brand-prefixed id form
#      ("Account:main") where the prod closure matches plain "main", so
#      every attempt failed silently and a freshly re-minted token NEVER
#      healed /health (stays auth_expired). Upstream fix e9735c7 (unpushed
#      as of 2026-10-04). Until it deploys: restart inboxclean-web after
#      any re-auth — startup builds clients fresh from the token files.
#   5. Flip services.inboxclean.sync.enable to true and redeploy.
#      Until then the sync timer stays off: without a token every run fails
#      (Infrastructure family, exit 69) and would spam onFailure alerts.
#
# Paperless archiving go-live (one-time; services.inboxclean.paperless):
#   A. Create the API token on the box:
#        sudo -u paperless paperless-manage drf_create_token admin
#      (prints the token once; `admin` is fine on this single-user
#      instance. Alternative: Paperless admin UI -> the user -> Tokens.)
#   B. sudo sops platforms/nixos/secrets/inboxclean-paperless.yaml —
#      replace the PLACEHOLDER value with the token.
#   C. Flip services.inboxclean.paperless.enable = true (configuration.nix)
#      and deploy. B and C MUST land together: PAPERLESS_URL without a
#      real token is a config Rejection at EVERY inboxclean process start
#      (web + sync crash, gatus red), and a PLACEHOLDER token 401-warns
#      on every sync tick — hence the explicit enable gate.
#   Verify: journalctl -u inboxclean-sync | grep -i paperless shows the
#   pipeline run (or a clean skip); the /sync dashboard card shows the
#   Paperless stats; Gatus "InboxClean Paperless Archive Auth" is green.
{ inputs, ... }: {
  flake.nixosModules.inboxclean =
    {
      config,
      options,
      pkgs,
      lib,
      ...
    }:
    let
      inherit (import ../../../lib/default.nix lib)
        harden
        ports
        onFailure
        serviceDefaults
        serviceOneshotDefaults
        ioTier
        ;
      cfg = config.services.inboxclean;
      # ai-meter metering proxy (2026-10-16): when enabled, the chat LLM
      # routes through the loopback proxy (attribution + token metering;
      # upstream stays llama-chat — only the base URL changes; the minted
      # proxy key arrives via EnvironmentFile on the -web unit below).
      aiMeterEnabled = config.services.ai-meter.enable or false;
      # TEMPORARY vendorHash shim RE-ADDED (2026-10-25 17:24, owner's
      # blanket `nix flake update`): inboxclean@5c52f31's baked dPPV791v…
      # stopped reproducing — the same update moved the nixpkgs-unstable
      # follow this input builds against, re-vendoring the module graph
      # (first-hand: inboxclean-5c52f31-go-modules specified dPPV791v… got
      # wP/qpf3b…, ~/.cache/lockfloat/float-proof-20261025-172436.log).
      # Drop when upstream's vendorHash reproduces again under the followed
      # nixpkgs (their own nixpkgs pin catching up); re-add ONLY via
      # nix-hash-fix evidence, never by hand.
      # RE-STALE 2026-11-06 lock float: inboxclean@c79cbab spec wP/qpf3b,
      # got pexiMrou (float-proof-20261106-000533.log).
      # RE-STALE then REVERTED (2026-11-06, same night): re-shimmed to
      # AqruWfi8 for d1b06e6, but that rev COMPILE-fails on go-cqrs-lite
      # catalog/v4@v4.12.0's templ-runtime mismatch (JoinURLErrs undefined,
      # float-proof-20261106-012906.log) — inboxclean pinned back to
      # 5c52f31 (the rev where THIS wP/qpf3b value was first measured,
      # 2026-10-25; last-green e2f68e0 is GONE from origin after an
      # upstream history rewrite). LIFT when the templ stack aligns
      # upstream (5f4722cd attempted it; insufficient as of d1b06e6).
      # PIN LIFTED + RE-SHIMMED (2026-11-10): input floats master again
      # (templ stack aligned upstream; LIFT condition met). First float
      # re-shimmed to UKBW2VAE — inboxclean@0f1511f's own flake.nix:508
      # bakes exactly that value (their T138 freshness guard makes it
      # self-healing; first-hand: inboxclean-0f1511f-go-modules spec
      # pexiMrou got UKBW2VAE, float-proof-20261110-170949.log). Drop the
      # shim outright when the override is verified bit-neutral under the
      # followed nixpkgs.
      # RE-STALE 2026-11-12 cache-eviction re-enumeration: at 59c7de1 spec
      # UKBW2VAE, got sALQiidZ (cqrs-shim-toplevel-proof.log).
      # RE-STALE 2026-11-24 nixpkgs-root float wave: spec sALQiidZ, got
      # WmPnGmU7 (first-hand keep-going,
      # ~/.cache/gtd-pipeline/toplevel-build3.log).
      inboxcleanPkg =
        inputs.inboxclean.packages.${pkgs.stdenv.hostPlatform.system}.default.overrideAttrs
          {
            vendorHash = "sha256-lTlA3l93Sbo7GqDLGrwX8zlOekmzEdyCwJcJJFOxl6k=";
          };
    in
    {
      # crm-people-sync timer (2026-10-31, email-roster plan E11): the
      # people-roster catch-up pushing observed senders into the Kith CRM.
      # OFF by default — flip on only after upstream PR #9 (run-timeout +
      # evidence-order + fast-path) is pinned, and pair with
      # services.crm.enable (the env template references its
      # crm_api_token sops placeholder).
      options.services.inboxclean.crmPeopleSync = {
        enable = lib.mkOption {
          type = lib.types.bool;
          default = false;
          description = ''
            Run `inboxclean crm-people-sync` on a timer, feeding the Kith
            CRM's people roster from the email corpus. Requires
            services.crm.enable (shares the crm_api_token sops secret).
          '';
        };
        calendar = lib.mkOption {
          type = lib.types.str;
          default = "*-*-* 05:40:00";
          description = ''
            systemd OnCalendar for the people-sync timer. 05:40 sits after
            the inboxclean backup (04:30) and the crm backup (~03:42), off
            the 01:00-03:00 btrbk peak (backup-coordination doctrine).
          '';
        };
      };

      # Per-account auth_expired alerting (decision row docs/todo/services.md
      # "should ONE dead Gmail account page?"): mechanics only — the POLICY
      # call (single-dead-account paging vs the total-die-off-only "All Gmail
      # Dead" check below) is the owner's alert-fatigue call, so the checks
      # ship disabled. Rationale for the mechanics: main sat dead 26 days
      # (2026-09-04 → 09-30) with zero remote signal while work stayed green.
      options.services.inboxclean.perAccountAuthAlerts = {
        enable = lib.mkOption {
          type = lib.types.bool;
          default = false;
          description = ''
            Add a Gatus check per Gmail account asserting its /health grant
            verdict IS "connected" (single-dead-account paging). Default
            false keeps the total-die-off-only contract of the "InboxClean
            All Gmail Dead" check.
          '';
        };
      };

      imports = [ inputs.inboxclean.nixosModules.default ];

      config = lib.mkIf cfg.enable {
        assertions = [
          {
            assertion = cfg.crmPeopleSync.enable -> (config.services.crm.enable or false);
            message = ''
              services.inboxclean.crmPeopleSync.enable requires services.crm
              (the Kith CRM): the env template references its
              crm_api_token sops placeholder, and a placeholder for an
              undeclared secret fails activation (bank-sync-encryption
              pattern).
            '';
          }
          {
            assertion = cfg.paperless.enable -> (config.services.paperless.enable or false);
            message = ''
              services.inboxclean.paperless.enable requires services.paperless
              (Paperless-ngx) on this host — without the API the sync hook
              fail-fasts and warns on every tick.
            '';
          }
        ];

        services.inboxclean = {
          package = lib.mkDefault inboxcleanPkg;
          addr = lib.mkDefault "127.0.0.1:${toString ports.inboxclean}";
          gmailCredentialsFile = lib.mkDefault config.sops.secrets.inboxclean_gmail_credentials.path;
          # Google Workspace mailbox. Shares the personal account's OAuth
          # client (same credentials.json) — the browser login during
          # `inboxclean auth --account work` picks the Workspace identity.
          # Its token lands in /var/lib/inboxclean/token-work.json.
          extraAccounts = [
            {
              name = "work";
              credentialsFile = lib.mkDefault config.sops.secrets.inboxclean_gmail_credentials.path;
            }
          ];
          # Runbook steps 1-4 complete (both tokens on disk since
          # 2026-08-29): the timer is on. OAuth tokens persist in the
          # state dir and survive redeploys.
          sync.enable = true;

          # Attachment archiving (upstream papersync pipeline): options,
          # PAPERLESS_URL/TAGS env, and qpdf on the sync PATH all live
          # UPSTREAM now. This layer contributes the host port (Paperless
          # answers on the lib/ports.nix port, not upstream's 8000 default)
          # and the sops token template — root-owned on purpose, systemd
          # reads EnvironmentFile as PID 1. No systemd ordering against
          # paperless-web: the hook pings the document API fail-fast and
          # the next 30-min tick retries; the ledger keeps it idempotent.
          paperless.url = lib.mkDefault "http://127.0.0.1:${toString ports.paperless}";
          environmentFile = lib.mkIf cfg.paperless.enable (
            lib.mkDefault config.sops.templates."inboxclean-paperless-env".path
          );

          # Nightly backup chain (units + timer + retention) lives UPSTREAM
          # now; this layer pins the host facts: the mirrored HDD pool dir
          # and the 04:30 stagger (backup-coordination doctrine — off the
          # 01:00-03:00 btrbk peak and the 03:17/03:30/04:00 dump backups).
          # mkDefault true preserves the pre-migration always-on behavior.
          backup = {
            enable = lib.mkDefault true;
            dir = "/mnt/pool/backups/inboxclean";
            calendar = "*-*-* 04:30:00";
          };
          # Chat AI (/chat dashboard): the brain is llama-chat (CPU MoE
          # llama-server), overriding the upstream module's keyless
          # LLM_PROVIDER=ollama placeholder. NOT FastFlowLM (socket-activated
          # NPU: 2-5 min cold load + memory-guard sacrifice — async
          # workloads only). Direct: keyless (llama-server ignores
          # Authorization); through ai-meter: the minted proxy key.
          # LLM_MODEL tracks llama-chat's alias (single source); chat agent
          # turns send native OpenAI-format tool calls, so the model must
          # keep a tool-call chat template. 2026-10-08 incident: without an
          # explicit model the built-in Ollama default silently 404'd every
          # chat turn — `inboxclean doctor` now probes /v1/models and fails
          # loudly if base URL or model id ever drifts (the proxy serves the
          # same /v1/<upstream>/models passthrough, so doctor stays honest
          # through it).
          extraEnvironment = {
            LLM_PROVIDER = "openai";
            OPENAI_BASE_URL =
              if aiMeterEnabled then
                "http://127.0.0.1:${toString ports.ai-meter}/v1/llama-chat"
              else
                "http://127.0.0.1:${toString config.services.llama-chat.port}/v1";
            LLM_MODEL = config.services.llama-chat.alias;
          };
        };

        # Fleet baseline WAS MemoryMax 512M (harden default); raised to 1G
        # 2026-10-21 (task queue, §17 review): live cgroup showed RSS 424M
        # parked at the 410M MemoryHigh with 1.58M memory.events high
        # entries — continuous reclaim against a ceiling the Go runtime
        # cannot stay under (GOMEMLIMIT governs the heap, not runtime
        # overhead). Counters reset on restart, so that number understates
        # steady-state thrash. Upstream's own default is 1G; staying
        # explicit per the inboxclean-sync fail-closed note.
        systemd.services.inboxclean-web = {
          after = [ "sops-nix.service" ] ++ lib.optionals aiMeterEnabled [ "ai-meter.service" ];
          wants = [ "sops-nix.service" ] ++ lib.optionals aiMeterEnabled [ "ai-meter.service" ];
          inherit onFailure;

          serviceConfig = lib.mkMerge [
            # mkForce (priority-50 override) rides INSIDE harden{} so the
            # derived MemoryHigh tracks the 1G ceiling — upstream module.nix
            # also declares MemoryMax 512M at default priority, and a plain
            # raise collides at eval time (memory-watermark-audit throws on
            # an outside-Max merge with a stale derived High).
            (harden { MemoryMax = lib.mkForce "1G"; })
            (serviceDefaults { })
            ioTier.background
            # InboxClean disposition, DECIDED 2026-10-23 (task queue):
            # io.max throttle over stop-and-hold. A bare stop is not durable
            # anyway (socket re-arm + the guard RESTORE branch are documented
            # re-armers, the 2026-09-09 flm precedent) AND pauses email
            # processing; the upstream query fix (docs/todo/upstream.md) is
            # the real cure, this caps the blast radius until it lands.
            # Reads pinned to the Lexar via by-id paths (whole namespace +
            # root partition) so the known nvme0/nvme1 boot-to-boot name flip
            # cannot orphan the cap; 20M/s = roughly half the 27-43 MB/s
            # sustained storm rate of the 2026-10-20..23 window (16-26 GB per
            # 10-min guard trip), so dashboard queries still complete while
            # the cancel-retry scan loop can no longer monopolize the disk.
            {
              IOReadBandwidthMax = [
                "/dev/disk/by-id/nvme-Lexar_SSD_NQ790_2TB_QBC838R010854P220C_1 20M"
                "/dev/disk/by-id/nvme-Lexar_SSD_NQ790_2TB_QBC838R010854P220C_1-part6 20M"
              ];
            }
            (lib.mkIf aiMeterEnabled {
              # Runtime-minted proxy key (ai-meter-keys oneshot); its
              # OPENAI_API_KEY also satisfies key-required clients.
              EnvironmentFile = [ "/run/ai-meter-keys/inboxclean.env" ];
            })
          ];
        };

        # MemoryMax stays explicit: harden{}'s 512M default and upstream's
        # mkDefault 1G would collide at eval time the day upstream changes
        # its default — fail-closed by design. GOMEMLIMIT/start-limits/
        # qpdf-on-PATH now ship upstream.
        systemd.services.inboxclean-sync = {
          after = [ "sops-nix.service" ];
          wants = [ "sops-nix.service" ];
          inherit onFailure;

          serviceConfig = lib.mkMerge [
            (harden { MemoryMax = "1G"; })
            (serviceOneshotDefaults { })
            ioTier.background
            {
              # The post-sync corpus self-heal ("corpus backup incomplete —
              # self-healing with a full backup pass", upstream corpus_backup.go)
              # pages the WHOLE mailbox and exceeds the 5min oneshot default
              # under IO pressure; a mid-pass timeout kill leaves the
              # completion marker unwritten, so the 1h cooldown re-arms the
              # same full pass forever — the 2026-10-26→29 livelock (every
              # other tick "Failed with result 'timeout'"). 25min lets the
              # pass finish once (marker written → self-heal stops
              # permanently) while staying inside the 30min timer cadence.
              TimeoutStartSec = "25min";
            }
          ];
        };

        # People-roster catch-up into the Kith CRM (plan E11, 2026-10-31).
        # Requires upstream PR #9's run-timeout fix: the first run on a
        # real corpus drains ~106k rows (~5 min) before any LLM work, and
        # the pre-#9 5-minute budget killed every such run mid-push — the
        # 749-gap incident. INBOXCLEAN_RUN_TIMEOUT covers the drain plus
        # the evidence-ordered extraction slice; TimeoutStartSec stays the
        # outer systemd ceiling above it.
        systemd.services.crm-people-sync = lib.mkIf cfg.crmPeopleSync.enable {
          description = "InboxClean → Kith CRM people-roster catch-up";
          after = [
            "sops-nix.service"
            "network-online.target"
            "crm-server.service"
          ];
          wants = [
            "sops-nix.service"
            "crm-server.service"
          ];
          inherit onFailure;

          serviceConfig = lib.mkMerge [
            (harden { MemoryMax = "1G"; })
            (serviceOneshotDefaults { })
            ioTier.background
            {
              Type = "oneshot";
              User = "inboxclean";
              Group = "inboxclean";
              ExecStart = "${lib.getExe inboxcleanPkg} crm-people-sync --format json";
              EnvironmentFile = [
                config.sops.templates."inboxclean-crm-people-env".path
              ]
              ++ lib.optionals aiMeterEnabled [ "/run/ai-meter-keys/inboxclean.env" ];
              # Outer ceiling above INBOXCLEAN_RUN_TIMEOUT (2h in the env
              # template): a first-corpus drain plus 150 evidence-ordered
              # LLM extractions at the observed 8-150 s/call.
              TimeoutStartSec = "3h";
            }
          ];
        };

        systemd.timers.crm-people-sync = lib.mkIf cfg.crmPeopleSync.enable {
          description = "Run the InboxClean→CRM people-roster catch-up daily";
          wantedBy = [ "timers.target" ];
          timerConfig = {
            OnCalendar = cfg.crmPeopleSync.calendar;
            Persistent = true;
          };
        };

        sops.templates."inboxclean-crm-people-env" = lib.mkIf cfg.crmPeopleSync.enable {
          # PID 1 reads EnvironmentFile as root; root ownership matches the
          # crm-server-env pattern (modules/nixos/services/crm.nix).
          owner = "root";
          group = "root";
          mode = "0400";
          restartUnits = [ "crm-people-sync.service" ];
          content = lib.generators.toKeyValue { } {
            CRM_URL = "http://127.0.0.1:${toString ports.crm}";
            CRM_API_TOKEN = config.sops.placeholder.crm_api_token;
            CRM_MY_EMAILS = "lartyhd@gmail.com,lars@larsartmann.com,lars@artmann.tech";
            CRM_PEOPLE_AI_MAX_PER_RUN = "150";
            CRM_PEOPLE_AI_ORDER = "evidence";
            INBOXCLEAN_RUN_TIMEOUT = "2h";
            LLM_PROVIDER = "openai";
            OPENAI_BASE_URL =
              if aiMeterEnabled then
                "http://127.0.0.1:${toString ports.ai-meter}/v1/llama-chat"
              else
                "http://127.0.0.1:${toString config.services.llama-chat.port}/v1";
            LLM_MODEL = config.services.llama-chat.alias;
          };
        };

        # Service-integration registry entry: fans out to the Caddy vHost
        # (Layer 2), the Gatus checks (liveness + render + projections +
        # per-account tabs + Paperless archive auth), the homepage tile,
        # and the backup-freshness row. Replaces rows in caddy.nix /
        # gatus-config.nix / homepage.nix / configuration.nix.
        services.integration = lib.optionalAttrs (options ? services.integration) {
          inboxclean = {
            inherit (cfg) enable;
            subdomain = "inbox";
            port = ports.inboxclean;
            vHost.layer = "protected";
            checks = [
              # Liveness: /health behind a 3s TimeoutHandler (always 200
              # once the process is up; connection-refused when down).
              {
                name = "InboxClean";
                group = "Productivity";
                url = "http://localhost:${toString ports.inboxclean}/health";
                interval = "60s";
                conditions = [
                  "[STATUS] == 200"
                  "[RESPONSE_TIME] < 1000"
                ];
                alert = "InboxClean dashboard down — inbox.home.lan unreachable. Check: systemctl status inboxclean-web, journalctl -u inboxclean-web.";
              }
              # Functional: the dashboard renders real HTML from CQRS data
              # (works even before the Gmail OAuth flow completes).
              {
                name = "InboxClean Dashboard Renders";
                group = "Productivity";
                url = "http://localhost:${toString ports.inboxclean}/";
                interval = "5m";
                conditions = [
                  "[STATUS] == 200"
                  "[BODY] == pat(*<html*)"
                  "[RESPONSE_TIME] < 2000"
                ];
                alert = "InboxClean dashboard not rendering HTML — check inboxclean-web logs";
              }
              # Projection readiness: the endpoint 503s while a worker
              # drains/fails and 404s on pre-c766c44 binaries (where the
              # 404 JSON would false-alarm), so this probe only makes the
              # route's absence visible once — acceptable noise for the
              # one generation it takes to converge.
              {
                name = "InboxClean Projections Ready";
                group = "Productivity";
                url = "http://localhost:${toString ports.inboxclean}/health/projections";
                interval = "5m";
                conditions = [
                  "[STATUS] == 200"
                  "[BODY] == pat(*email_state*)"
                ];
                alert = "InboxClean projections endpoint degraded — in-process causes: check /health services.projections and journalctl -u inboxclean-web. A clean Stopping InboxClean in that journal with no deploy = someone stopped the dashboard by hand (journalctl _COMM=sudo --since -6h | grep 'systemctl stop' names the actor); it then stays off until systemctl start inboxclean-web or the 04:30 backup timer starts it";
              }
            ]
            # Per-extra-account render probes: the ?account=<name> inbox tab
            # must render HTML for every configured mailbox (graceful
            # degradation keeps it 200 even when that account awaits its
            # one-time OAuth runbook).
            ++ map (account: {
              name = "InboxClean ${account.name} Inbox Renders";
              group = "Productivity";
              url = "http://localhost:${toString ports.inboxclean}/inbox?account=${account.name}";
              interval = "5m";
              conditions = [
                "[STATUS] == 200"
                "[BODY] == pat(*<html*)"
              ];
              alert = "InboxClean ${account.name} inbox tab not rendering — check inboxclean-web logs and the account OAuth runbook";
            }) cfg.extraAccounts
            # All-Gmail-dead paging (N4, 2026-09-20): the dashboard and
            # per-account tabs stay 200 even when every OAuth grant is
            # dead (auth_expired since 2026-09-12 proved silence is the
            # failure mode). This check fires only when NO account is
            # connected — slugs are evaluated at deploy time from
            # extraAccounts plus the implicit main, so a single dead
            # account stays quiet while a total die-off pages. Gatus
            # JSON-path conditions AND together: every listed account must
            # be NOT connected for the alert.
            ++ [
              {
                name = "InboxClean All Gmail Dead";
                group = "Productivity";
                url = "http://localhost:${toString ports.inboxclean}/health";
                interval = "5m";
                conditions = map (slug: "[BODY].services.gmail.${slug} != \"connected\"") (
                  [ "main" ] ++ map (account: account.name) cfg.extraAccounts
                );
                alert = "ALL InboxClean Gmail accounts are dead (none connected) — mailbox is silently uncleaned. Check: journalctl -u inboxclean-web, re-run inboxclean auth, inspect /health services.gmail.";
              }
            ]
            # Per-account grant checks (services.inboxclean.
            # perAccountAuthAlerts.enable, default false — the
            # single-dead-account paging policy call is the owner's;
            # rationale at the option declaration).
            ++ lib.optionals cfg.perAccountAuthAlerts.enable (
              map (slug: {
                name = "InboxClean ${slug} Gmail Auth";
                group = "Productivity";
                url = "http://localhost:${toString ports.inboxclean}/health";
                interval = "5m";
                conditions = [
                  "[STATUS] == 200"
                  "[BODY].services.gmail.${slug} == \"connected\""
                ];
                alert = "InboxClean Gmail account ${slug} is NOT connected (auth_expired/degraded) — that mailbox is silently uncleaned. Runbook: inboxclean.nix header (auth ceremony incl. the 7-day testing-mode token bomb); journalctl -u inboxclean-web.";
              }) ([ "main" ] ++ map (account: account.name) cfg.extraAccounts)
            )
            # Authenticated probe of the Paperless REST API with the SAME
            # token inboxclean-sync uploads attachments with — the
            # unauthenticated Paperless login-page check cannot see token
            # death, so archiving would degrade silently (upstream treats
            # upload failures as warnings by design). Endpoint is the
            # auth-required document list, NOT the API root: paperless
            # serves the root as browsable HTML only (any JSON Accept is
            # answered 406 regardless of token — the bug that broke the
            # InboxClean ping upstream, 2026-09-03), and unauthenticated
            # browser-y requests get a 302 login redirect instead of 401.
            # /api/documents/ is unambiguous: valid token -> 200,
            # dead token -> 401.
            ++ lib.optionals cfg.paperless.enable [
              {
                name = "InboxClean Paperless Archive Auth";
                group = "Productivity";
                url = "http://localhost:${toString ports.paperless}/api/documents/";
                interval = "5m";
                headers = {
                  Authorization = "Token $PAPERLESS_TOKEN";
                };
                conditions = [
                  "[STATUS] == 200"
                  "[RESPONSE_TIME] < 1000"
                ];
                alert = "InboxClean Paperless archiving auth failing — Gmail attachments are NOT being archived. Check: token in platforms/nixos/secrets/inboxclean-paperless.yaml vs paperless-manage drf_create_token; journalctl -u inboxclean-sync | grep -i paperless";
              }
            ];
            homepage = {
              name = "InboxClean";
              group = "Sync & Backup";
              description = "Gmail AI Assistant — Backup, Sorting & Tagging";
              icon = "gmail.png";
              # Storm-driver fix (2026-11-19, task 000001a1f5d5…): WITHOUT
              # checkUrl the papdashboard monitor probes the tile HREF —
              # https://inbox.home.lan/ — every 30s (servicestatus
              # DefaultInterval; "when empty the monitor probes Href
              # itself", servicestatus/config.go). Each `/` render runs the
              # dashboard's top-senders query over the 1.5 GB DB; the 5s
              # probeTimeout canceled it mid-scan and the next poll
              # re-scanned from scratch — the 2026-10-21 review's "victim"
              # was actually the poller (3.28 TB read, ~38×/h DB rescan).
              # Pin the poll to the cheap /health endpoint instead.
              checkUrl = "http://127.0.0.1:${toString ports.inboxclean}/health";
            };
            backup = {
              # Nightly online .backup of the event-store DB
              # (inboxclean-backup.timer, 04:30) onto the mirrored pool.
              # Same value as services.inboxclean.backup.dir (single source).
              directory = cfg.backup.dir;
              filePattern = "inboxclean-*.db";
              maxAgeHours = 25;
            };
          };
        };
      };
    };
}
