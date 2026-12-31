# Runbook: docs/services/pim-sync.md
# pim-sync — SystemNix wrapper around the upstream LarsArtmann/pim-sync
# flake (PRIVATE, git+ssh; Google People ↔ Stalwart CardDAV contacts
# sync; Stalwart is the single truth, Google a sync edge).
#
# Upstream (inputs.pim-sync.nixosModules.default) owns everything product:
#   services.pim-sync — pim-sync.service oneshot + pim-sync.timer (5min,
#                       2min jitter), dry-run by default (--live gates
#                       writes, --max-changes caps per-leg), hardening,
#                       GOMEMLIMIT 384MiB, MemoryMax 512M, TimeoutStartSec
#                       10min, start-limit 5/300.
#
# This file layers ONLY the SystemNix-specific concerns: the explicit
# package pin (upstream's package option has NO default — bank-sync/index
# pattern), onFailure Discord routing, and the integration-registry +
# catalog entries (dashboard vHost pimsync.<domain> + dashboard tile).
#
# DEPLOYMENT STATE (2026-12-07): ENABLED, DRY-RUN (enable = true, live =
# false in configuration.nix), all sops material REAL. The unit carries an
# ExecCondition gate (secretGate below): while any material is a
# placeholder the unit is SKIPPED (systemd "condition failed" — inactive,
# no failure state, no OnFailure). Upstream has NO idle no-op:
# discoverAccounts ERRORS on an empty tokensDir (cmd/pim-sync/sync.go:359),
# so a gate-less enable would fail every 5min, ride OnFailure into an alert
# storm, and trip the failed-unit exit-4 deploy trap (dmarc-monitor class).
#
# DAV host (2026-12-07): the upstream default was pbx.artmann.tech until
# pim-sync 429367a; that vhost is the telephony app and answers every
# PROPFIND with 403 "invalid or missing CSRF token" (921 failed runs,
# 2026-12-03..06). The default has been mail.artmann.tech since 429367a
# (locked 2026-12-07). configuration.nix pins davUrl to mail.artmann.tech
# and sets metricsFile: the two host options the sync needs before its
# legs report anything. Live state per host: docs/services/pim-sync.md.
#
# sops wiring landed 2026-11-10 as the flip scaffold (audible-sync
# precedent): platforms/nixos/secrets/pim-sync.yaml + the guarded
# declarations. REAL today: the Stalwart DAV pair (2026-11-18) and the
# dashboard bearer token (2026-11-27); the OAuth client JSON + the four
# consent tokens are the owner's console/browser steps
# (docs/services/pim-sync.md). The config-check ExecStartPre still fails
# loudly on malformed material — it only runs once the gate passes.
# Wire-up: DAV env via sops template, OAuth client JSON via secretFile,
# token seeds via per-secret paths (tokenSeedDir = /var/lib/pim-sync-seed;
# upstream seeds into writable state only-into-empty-slots, then owns the
# rotation). Path contract: ~/projects/pim-sync docs/oauth-setup.md.
{ inputs, ... }: {
  flake.nixosModules.pim-sync =
    {
      config,
      lib,
      options,
      pkgs,
      ...
    }:
    let
      inherit (import ../../../lib/default.nix lib)
        harden
        ioTier
        onFailure
        ports
        serviceOneshotDefaults
        ;
      cfg = config.services.pim-sync;
      metricsCollectorDir = "/var/lib/prometheus-node-exporter/textfile_collectors";

      # Fail fast with an actionable message while the sops scaffold still
      # holds PLACEHOLDER values (the module ships disabled for exactly
      # this reason) and sanity-check the pasted shapes — otherwise the
      # oneshot buries the cause in OAuth/API errors every 5 min
      # (audible-sync config-check pattern). Runs after the upstream seed
      # script (module-system list concatenation). Its three paths are
      # arguments (client JSON, DAV env file, token seed directory), so the
      # built script runs against fixture files in
      # checks.pim-sync-secret-gate-selftest: until 2026-12-08 this
      # fail-loud path had never been RUN, only rendered.
      configCheck = pkgs.writeShellApplication {
        name = "pim-sync-config-check";
        runtimeInputs = [
          pkgs.coreutils
          pkgs.gnugrep
          pkgs.jq
        ];
        text = ''
          set -euo pipefail
          shopt -s nullglob

          clientSecret=$1
          davEnv=$2
          seedDir=$3

          fail_missing () {
            echo "pim-sync: sops material MISSING: $1" >&2
            echo "pim-sync: (the sops-nix render did not produce this path — check the sops decls and the boot decrypt log)" >&2
            exit 1
          }

          fail_placeholder () {
            echo "pim-sync: sops material still PLACEHOLDER: $1" >&2
            echo "pim-sync: Go-live checklist (docs/services/pim-sync.md):" >&2
            echo "pim-sync:   1. Owner: GCP project -> People API + OAuth Desktop client, publishing status IN PRODUCTION (~/projects/pim-sync docs/oauth-setup.md)" >&2
            echo "pim-sync:   2. Owner: the OAuth client JSON reaches sops ONLY via scripts/pim-sync-consent.sh --client-json (it encrypts into pim_sync_oauth_client_secret; never a command line)" >&2
            echo "pim-sync:   3. Owner: dedicated Stalwart DAV account for bot:pim-sync on mail.artmann.tech -> pim_sync_stalwart_dav_user / pim_sync_stalwart_dav_pass" >&2
            echo "pim-sync:   4. Owner: consents via scripts/pim-sync-consent.sh (wraps pim-sync auth --account personal|work [--calendar]); it writes the sops token seeds, a redeploy materialises them, then scripts/pim-sync-consent.sh --reseed copies them over runtime tokens that already exist" >&2
            echo "pim-sync:   5. Redeploy (nix run .#deploy); dry-run timer first, then live=true + maxChanges cap." >&2
            echo "pim-sync:   6. Dashboard token: openssl rand -hex 32 into sops key pim_sync_ui_token (editor, never a command line); redeploy — the restart re-reads it (ruling 2026-11-19)." >&2
            exit 1
          }

          for f in "$clientSecret" "$davEnv" "$seedDir"/*.json; do
            [ -f "$f" ] || fail_missing "$f"
            grep -q PLACEHOLDER "$f" && fail_placeholder "$f"
          done

          jq -e '.installed.client_id != null' "$clientSecret" > /dev/null || {
            echo "pim-sync: $clientSecret is not a GCP Desktop OAuth client JSON (missing .installed.client_id)" >&2
            exit 1
          }
          for f in "$seedDir"/*.json; do
            jq -e '.refresh_token != null' "$f" > /dev/null || {
              echo "pim-sync: $f is not a Google OAuth token JSON (missing .refresh_token)" >&2
              exit 1
            }
          done
        '';
      };

      # Dashboard bearer-token guard (fleet rows 2026-11-19): pim-sync-ui
      # starts at BOOT (multi-user.target) — before any sync-side
      # config-check could catch it — so a PLACEHOLDER token would become
      # a weak bearer password on a mesh-visible bind. Fail closed: the ui
      # unit refuses to start until the owner pastes the real
      # `openssl rand -hex 32` value. Rotation flow (ruling 2026-11-19):
      # paste + redeploy; the sops restartUnits bounce re-reads the file.
      uiTokenCheck = pkgs.writeShellApplication {
        name = "pim-sync-ui-token-check";
        runtimeInputs = [
          pkgs.coreutils
          pkgs.gnugrep
        ];
        text = ''
          set -euo pipefail
          f=${toString cfg.dashboard.authTokenFile}
          [ -s "$f" ] || {
            echo "pim-sync: ui token file MISSING/empty: $f" >&2
            exit 1
          }
          if grep -q PLACEHOLDER "$f"; then
            echo "pim-sync: ui token still PLACEHOLDER: $f" >&2
            echo "pim-sync: Owner: openssl rand -hex 32 into sops key pim_sync_ui_token (editor, never a command line), then redeploy — the restart re-reads it (ruling 2026-11-19)." >&2
            exit 1
          fi
        '';
      };

      # Metrics publisher (2026-12-07): the sync writes PIMSYNC_METRICS as
      # 0600 for the dashboard (the ui unit reads it as pim-sync), but the
      # node-exporter textfile collector runs as nobody. This copies the file
      # into the collector dir as 0644 on every run (ExecStopPost, so a failed
      # run still publishes what the legs reported) and stamps the copy with
      # its publish time: a snapshot is replaced, never removed, so without a
      # stamp a published file outlives the timer that wrote it. mktemp + mv
      # in the same dir: atomic, and the sticky 1777 dir lets only the owner
      # rename a file. Both paths are arguments, so the built script runs
      # against fixture dirs in checks.pim-sync-secret-gate-selftest.
      metricsPublisher = pkgs.writeShellApplication {
        name = "pim-sync-metrics-publish";
        runtimeInputs = [ pkgs.coreutils ];
        text = ''
          src=$1
          dstDir=$2
          [ -s "$src" ] || {
            echo "pim-sync: no metrics to publish ($src empty or absent — the run died before any leg reported)" >&2
            exit 0
          }
          [ -d "$dstDir" ] || {
            echo "pim-sync: collector dir missing: $dstDir — metrics stay in $src" >&2
            exit 0
          }
          tmp="$(mktemp "$dstDir/pim-sync.prom.XXXXXX")"
          trap 'rm -f "$tmp"' EXIT
          chmod 644 "$tmp"
          cat "$src" > "$tmp"
          {
            echo "# HELP pimsync_metrics_published_unix Unix timestamp of the last copy of the sync's leg metrics into this file. Advances on every sync run that wrote a snapshot, dry or live, green or failed."
            echo "# TYPE pimsync_metrics_published_unix gauge"
            echo "pimsync_metrics_published_unix $(date +%s)"
          } >> "$tmp"
          mv -f "$tmp" "$dstDir/pim-sync.prom"
          echo "pim-sync: published metrics to $dstDir/pim-sync.prom"
        '';
      };

      # Metrics expirer (2026-12-08): the publisher stamps every copy, and
      # the stamp is what this reads. A snapshot is replaced, never removed,
      # so a published file outlives the timer that wrote it: with the sync
      # unit stopped, dropped or condition-skipped, node-exporter kept
      # serving an old pimsync_metrics_published_unix and every dashboard
      # stayed green on stale data. This oneshot removes the published copy
      # once its stamp is older than the max age, so the Gatus presence
      # check on that stamp fails instead. It touches only the collector
      # copy: the 0600 snapshot the dashboard reads stays where it is.
      # Directory, publish max age and leg-success max age are arguments,
      # so the built script runs against fixture dirs the same way the
      # publisher does. The leg-success arm (2026-12-31) watches the
      # sync's OUTCOME once live: the 2026-12-31 grant death sat 10 hours
      # green on the publish stamp alone.
      metricsExpirer = pkgs.writeShellApplication {
        name = "pim-sync-metrics-expire";
        runtimeInputs = [ pkgs.coreutils ];
        text = ''
          dstDir=$1
          maxAge=$2
          legMaxAge=$3
          target=$dstDir/pim-sync.prom
          [ -f "$target" ] || exit 0

          # The first publish stamp in the file decides; a file without
          # one is not one this module published and is expired on sight.
          stamp=""
          while IFS=' ' read -r name value _; do
            if [ "$name" = "pimsync_metrics_published_unix" ]; then
              stamp=$value
              break
            fi
          done < "$target"

          case $stamp in
            "" | *[!0-9]*)
              echo "pim-sync: published metrics carry no publish stamp: removed $target" >&2
              rm -f "$target"
              exit 0
              ;;
          esac

          age=$(( $(date +%s) - stamp ))
          if [ "$age" -gt "$maxAge" ]; then
            rm -f "$target"
            echo "pim-sync: published metrics expired (age ''${age}s, max ''${maxAge}s): removed $target"
            exit 0
          fi

          # The outcome watch (2026-12-31): the third argument is the
          # leg-success max age, armed only when the sync is live (the
          # module passes 0 under dry-run, where the stamps read 0 by
          # design and a watch on them would page forever). When armed,
          # ONE success stamp older than it expires the copy, so the
          # pim-sync-metrics-published presence check pages on the
          # sync's outcome (a dead grant, a down Stalwart) and not only
          # on its liveness. The stamps are collected before anything is
          # removed, so the read of the file and the removal never share
          # a loop (SC2094).
          [ "$legMaxAge" -gt 0 ] || exit 0
          now=$(date +%s)
          legs=""
          while IFS=' ' read -r name value _; do
            case $name in
              pimsync_leg_last_success_unix*) legs="$legs $value" ;;
            esac
          done < "$target"
          for value in $legs; do
            case $value in
              "" | *[!0-9]*) continue ;;
            esac
            legAge=$(( now - value ))
            if [ "$legAge" -gt "$legMaxAge" ]; then
              rm -f "$target"
              echo "pim-sync: published metrics expired (leg success ''${legAge}s old, max ''${legMaxAge}s): removed $target"
              exit 0
            fi
          done
          exit 0
        '';
      };

      # Secret gate (2026-11-27) — the reason enable=true is safe while
      # the Google-side keys are still PLACEHOLDER. systemd ExecCondition
      # semantics are the skip channel: exit 0 = run, 1-254 = unit
      # SKIPPED (inactive, no failure state, OnFailure does NOT fire),
      # 255+ = real failure. So a placeholder SKIPS quietly (the 5min
      # timer keeps proving the sops paths render) while a MISSING
      # rendered file FAILS — a sops-nix render defect must never be
      # mistaken for "waiting for the owner". The shape check stays in
      # configCheck (ExecStartPre), which only runs once this passes.
      # The unit hands the gate its file list as arguments, so the built
      # gate runs against fixtures (checks.pim-sync-secret-gate-selftest).
      # Every path is checked for existence BEFORE any placeholder is
      # read: a render defect hiding behind a pending placeholder must
      # still fail loudly.
      gateFiles = [
        config.sops.secrets.pim_sync_oauth_client_secret.path
        config.sops.templates."pim-sync-dav-env".path
        config.sops.secrets.pim_sync_token_personal.path
        config.sops.secrets.pim_sync_token_work.path
        config.sops.secrets.pim_sync_token_personal_calendar.path
        config.sops.secrets.pim_sync_token_work_calendar.path
      ];
      secretGate = pkgs.writeShellApplication {
        name = "pim-sync-secret-gate";
        runtimeInputs = [
          pkgs.coreutils
          pkgs.gnugrep
        ];
        text = ''
          set -euo pipefail
          missing=0
          for f in "$@"; do
            if [ ! -f "$f" ]; then
              echo "pim-sync: sops material MISSING: $f (render defect, not an owner gate)" >&2
              missing=1
            fi
          done
          [ "$missing" -eq 0 ] || exit 255
          for f in "$@"; do
            if grep -q PLACEHOLDER "$f"; then
              echo "pim-sync: owner material pending ($f is PLACEHOLDER) — skipping this run"
              exit 1
            fi
          done
        '';
      };

    in
    {
      options.services.pim-sync.metricsMaxAgeSeconds = lib.mkOption {
        type = lib.types.ints.positive;
        default = 1800;
        description = ''
          Age in seconds after which the published copy of the leg metrics
          (pim-sync.prom in the node-exporter textfile dir) is removed
          because the sync stopped publishing it. The sync timer runs every
          five minutes; the default lets six runs go missing before the
          published copy reads as absent and the Gatus presence check
          pages, instead of a stale file staying green forever.
        '';
      };

      options.services.pim-sync.legSuccessMaxAgeSeconds = lib.mkOption {
        type = lib.types.ints.positive;
        default = 1800;
        description = ''
          Age in seconds after which a leg success stamp
          (pimsync_leg_last_success_unix in the published copy) reads as
          stale: when the sync is live, one stamp older than this expires
          the published copy the same way a dead publish stamp does, so
          the pim-sync-metrics-published presence check pages on the
          sync's outcome and not only on its liveness. The sync timer
          runs every five minutes; the default lets six runs go by
          without a green leg before the alert fires. Under dry-run the
          module passes 0 (disarmed), because the stamps read 0 there by
          design; the positive type refuses a configured 0.
        '';
      };

      imports = [
        inputs.pim-sync.nixosModules.default
        {
          # Unconditional catalog entry (ADR-008): "what exists" — declared
          # and pre-wired here but runs nowhere until the owner-gated flip.
          services.catalog.pim-sync = {
            # vHost of the read-only dashboard (2026-12-03).
            subdomain = "pimsync";
            description = "Google People ↔ Stalwart CardDAV contacts sync (dry-run timer; Stalwart single truth)";
          };
        }
      ];

      config = lib.mkMerge [
        {
          # Explicit package pin (bank-sync/index pattern): upstream's
          # package option has NO default and SystemNix's nixpkgs carries
          # no pim-sync attr. Lazy: with enable=false nothing demands the
          # drv — it enters the closure only at the flip.
          services.pim-sync.package = inputs.pim-sync.packages.x86_64-linux.default;
        }

        (lib.mkIf cfg.enable {
          # sops materialization (flip scaffold, 2026-11-10): the rendered
          # values are PLACEHOLDER until the owner paste — the config-check
          # ExecStartPre below turns that into a loud, actionable failure
          # instead of buried OAuth errors (audible-sync pattern).
          sops.templates."pim-sync-dav-env" = {
            owner = "pim-sync";
            group = "pim-sync";
            mode = "0400";
            restartUnits = [ "pim-sync.service" ];
            content = lib.generators.toKeyValue { } {
              PIMSYNC_DAV_USER = config.sops.placeholder.pim_sync_stalwart_dav_user;
              PIMSYNC_DAV_PASS = config.sops.placeholder.pim_sync_stalwart_dav_pass;
            };
          };

          # Single-source the seed dir (2026-11-10): the seed paths AND
          # tokenSeedDir live HERE together — one rename flips them
          # together instead of silently apart across two files.
          sops.secrets = {
            pim_sync_token_personal.path = "/var/lib/pim-sync-seed/personal.json";
            pim_sync_token_work.path = "/var/lib/pim-sync-seed/work.json";
            pim_sync_token_personal_calendar.path = "/var/lib/pim-sync-seed/personal-calendar.json";
            pim_sync_token_work_calendar.path = "/var/lib/pim-sync-seed/work-calendar.json";
            # Dashboard bearer token (fleet rows 2026-11-19): the RUNBOOK
            # path, read by pim-sync-ui at boot; rotation = sops redeploy
            # restart (ruling 2026-11-19 — restartUnits in sops.nix).
            pim_sync_ui_token.path = "/run/secrets/pim-sync/ui-token";
          };

          services.pim-sync = {
            environmentFile = config.sops.templates."pim-sync-dav-env".path;
            secretFile = config.sops.secrets.pim_sync_oauth_client_secret.path;
            tokenSeedDir = "/var/lib/pim-sync-seed";
            # Append-only run receipts (mesh invariant 5); upstream option
            # pinned since pim-sync 74bf91a. Receipts write only on real
            # sync runs - a dry-run writes nothing (upstream e2e pin).
            receiptsDir = "/var/lib/pim-sync/receipts";
          };

          # docs/agents/integration-registry.md step 5: OnFailure Discord
          # routing (upstream sets the start-limit bounds itself).
          systemd.services.pim-sync = {
            inherit onFailure;
            # Not wanted by multi-user.target (2026-12-14, the
            # bank-sync-qonto-corpus pattern of 2026-11-25). Upstream wants
            # this oneshot there, so a oneshot that is inactive after every
            # run is started again by EVERY switch transaction; while the
            # Google grant is revoked (since 2026-12-06) that put one failed
            # unit into every activation's exit 4. The first run of a boot
            # is the timer's (OnBootSec 10min, Persistent), as upstream
            # already declares it. The list is forced: this file's config
            # sorts before the imported module's, and a plain list would
            # merge with upstream's entry.
            wantedBy = lib.mkForce [ ];
            serviceConfig = {
              # Order matters: the ExecCondition gate runs FIRST (skip
              # while placeholders remain), then seed, then the shape
              # check (which only passes once real material exists).
              ExecCondition = [ "${lib.getExe secretGate} ${lib.concatStringsSep " " gateFiles}" ];
              # mkAfter, not a plain definition: this file's config sorts
              # BEFORE the module it imports, so a plain list lands the
              # shape check ahead of upstream's seed script (caught by
              # checks.pim-sync-secret-gate-selftest).
              # The config check's three arguments, in the script's order:
              # client JSON, DAV env file, token seed directory.
              ExecStartPre = lib.mkAfter [
                "${lib.getExe configCheck} ${config.sops.secrets.pim_sync_oauth_client_secret.path} ${
                  config.sops.templates."pim-sync-dav-env".path
                } ${toString cfg.tokenSeedDir}"
              ];
              # Dry-run cap aborts (exit 3) are INFORMATIONAL: the guard
              # stops before any write and the run's whole value is its
              # projected-change report. The flag default is 50 and a
              # first projection against a fresh book exceeds it by
              # design, so without this the dry-run window would alert
              # every 5 minutes. Live keeps exit 3 a FAILURE (a cap abort
              # there means writes were refused).
              SuccessExitStatus = lib.mkIf (!cfg.live) [ 3 ];
              # Metrics: the collector dir is writable ONLY when the sync
              # writes metrics (upstream option, "" = disabled). Upstream's
              # module exports PIMSYNC_METRICS to this unit and to the ui
              # unit itself; checks.pim-sync-secret-gate-selftest pins both.
              ExecStopPost = lib.mkIf (cfg.metricsFile != "") [
                "${lib.getExe metricsPublisher} ${cfg.metricsFile} ${metricsCollectorDir}"
              ];
              ReadWritePaths = lib.mkIf (cfg.metricsFile != "") [ "-${metricsCollectorDir}" ];
            };
          };

          # The expirer runs as the same user as the publisher (the sticky
          # 1777 collector dir lets only the owner rename or remove a file)
          # on its own five-minute timer, so a sync that stopped publishing
          # is noticed within one max age plus one scan. OnBootSec keeps it
          # off the boot storm; no Persistent catch-up, the next scan is
          # never more than five minutes away.
          systemd.services.pim-sync-metrics-expire = {
            description = "pim-sync: expire the published leg metrics once the sync stops publishing them";
            serviceConfig = lib.mkMerge [
              {
                Type = "oneshot";
                User = "pim-sync";
                Group = "pim-sync";
                ExecStart = "${lib.getExe metricsExpirer} ${metricsCollectorDir} ${toString cfg.metricsMaxAgeSeconds} ${
                  toString (if cfg.live then cfg.legSuccessMaxAgeSeconds else 0)
                }";
                TimeoutStartSec = "1min";
              }
              (harden {
                MemoryMax = "64M";
                # "-" prefixed like the sync unit's own entry: a missing
                # collector dir must skip, never kill the unit with 226.
                ReadWritePaths = [ "-${metricsCollectorDir}" ];
              })
              (serviceOneshotDefaults { })
            ];
          };

          systemd.timers.pim-sync-metrics-expire = {
            description = "pim-sync: expire published leg metrics older than ${toString cfg.metricsMaxAgeSeconds}s or whose live legs stopped going green ${toString cfg.legSuccessMaxAgeSeconds}s ago";
            wantedBy = [ "timers.target" ];
            timerConfig = {
              OnBootSec = "15min";
              OnUnitActiveSec = "5m";
            };
          };

          # The ui unit is the upstream module's; this layer ONLY adds the
          # placeholder-token ExecStartPre guard. Gated on dashboard.enable
          # TOO (not just the token file): the dormant shape must not
          # synthesize an ExecStart-less unit shell. authTokenFile != null
          # is guaranteed for every non-loopback bind by the upstream
          # assertion, and loopback+token binds opt into the guard too —
          # a placeholder is a weak password on ANY bind.
          systemd.services.pim-sync-ui =
            lib.mkIf (cfg.dashboard.enable && cfg.dashboard.authTokenFile != null)
              {
                # ioTier.background (BE/6): the ui unit is boot-gated
                # (multi-user.target), so io-tier-coverage-audit demands a
                # fragment — the dashboard reads small textfiles on 15s pollers,
                # textbook background class. The bind is LOOPBACK (2026-12-03):
                # Caddy proxies localhost:<port> for the pimsync.<domain> vHost
                # and the upstream option takes one address, so the former
                # NetBird-IP bind (and its ordering behind netbird) is gone.
                serviceConfig = lib.mkMerge [
                  ioTier.background
                  {
                    ExecStartPre = [ (lib.getExe uiTokenCheck) ];
                  }
                ];
              };

          # Registry fan-out (2026-12-03): the entry describes the DASHBOARD,
          # not the sync timer. `pim-sync-ui` binds loopback on pim-sync-ui;
          # Caddy serves it at https://pimsync.<domain>. Layer "protected":
          # LAN clients land on the dashboard's own token login, external
          # clients pass oauth2-proxy first. The Gatus probe reads /login, the
          # one page an anonymous request gets (every other path answers 303
          # to browsers and 401 to API callers).
          # Health signals for the SYNC timer: unit state via system-health
          # (monitored) now; metricsFile + the wrapper's publisher feed the
          # dashboard's leg panels and Prometheus (pim-sync.prom in the
          # textfile dir, 2026-12-07). The published file carries two clocks:
          # pimsync_metrics_published_unix says the timer still runs (it
          # advances on every run); pimsync_leg_last_success_unix says a leg
          # went green and stays 0 until the live flip, because a dry-run
          # never settles it. A freshness check on the first holds under
          # dry-run (pim-sync-metrics-published, since 2026-12-08); one on
          # the second landed 2026-12-31 as the live-only leg-success arm
          # of the SAME expirer: when live, one stale success stamp expires
          # the published copy exactly like a dead publish stamp, so this
          # one presence check pages on the sync's outcome (a dead grant,
          # a down Stalwart) and not only on the timer's liveness. The
          # expirer removes the published copy once its stamp is older
          # than metricsMaxAgeSeconds, so a sync that stopped publishing
          # reads as absent, never as green.
          services.integration = lib.optionalAttrs (options ? services.integration) {
            pim-sync = {
              unit = "pim-sync.service";
              subdomain = "pimsync";
              port = ports.pim-sync-ui;
              vHost.layer = "protected";
              checks = [
                {
                  name = "pim-sync-dashboard";
                  path = "/login";
                }
                {
                  # Presence of the publish stamp in node-exporter's scrape
                  # (2026-12-08): the stamp advances on every sync run, dry
                  # or live, and the expirer removes the published copy once
                  # it is older than metricsMaxAgeSeconds, so this fails
                  # when the timer stopped or the publisher broke. Gatus
                  # cannot compare a timestamp against now; the expirer is
                  # the clock, this check is only its read-out. A timer that
                  # was stopped by hand (the runbook's kill switch) reads the
                  # same as a broken one, so the alert names that probe first.
                  name = "pim-sync-metrics-published";
                  group = "Monitoring";
                  url = "http://localhost:${toString config.services.prometheus.exporters.node.port}/metrics";
                  interval = "5m";
                  conditions = [
                    "[STATUS] == 200"
                    "[BODY] == pat(*\npimsync_metrics_published_unix *)"
                  ];
                  alert = "pim-sync no longer publishes its leg metrics: node-exporter stopped serving pimsync_metrics_published_unix. First read the timer (systemctl is-active pim-sync.timer): inactive means it was stopped by hand (the kill switch), and this alert is expected until systemctl start pim-sync.timer. Active means the timer runs but has not published for longer than the configured max age, or the publisher failed: check journalctl -u pim-sync.service and journalctl -u pim-sync-metrics-expire.service, then the collector file pim-sync.prom in the node-exporter textfile dir. Since 2026-12-31 (live only) the copy is also expired while NO leg has gone green for services.pim-sync.legSuccessMaxAgeSeconds: the sync runs but its outcome fails (a dead Google grant, a down Stalwart) and the journal names the leg. Runbook: docs/services/pim-sync.md.";
                }
              ];
              monitored = true;
              homepage = {
                name = "pim-sync";
                group = "Sync & Backup";
                description = "Contacts sync Google ↔ Stalwart: run receipts and mesh health (read-only)";
                icon = "google-contacts.png";
              };
            };
          };
        })
      ];
    };
}
