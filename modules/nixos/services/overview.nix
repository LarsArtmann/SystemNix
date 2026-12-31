# Runbook: docs/services/overview.md
# Overview — SystemNix wrapper around the upstream overview module.
#
# Two problems make Overview return HTTP 503 after every deploy:
#   1. Overview runs project discovery exactly ONCE at startup and never retries.
#   2. Its discovery request to the PMA project-discovery daemon times out
#      (~2 min) whenever PMA is mid-scan on restart (PMA re-scans ~293 projects,
#      which is slow). Overview then caches a nil result and 503s forever.
#
# Mitigations layered here:
#   - ExecStartPre gate: wait for the daemon socket to answer before starting.
#     Fails (exit 1) with a clear warning if the daemon is not available,
#     preventing overview from starting and immediately crashing with exit 69.
#   - Eval-time assertion: if daemon mode is enabled but PMA is not, fail the
#     build with an actionable message instead of deploying a crash-loop.
#   - partOf PMA: restart Overview whenever PMA restarts (re-discover after PMA
#     recovers).
#   - discovery-watchdog timer: if Overview is 503 while the daemon is healthy
#     (PMA's scan finished), restart Overview so it re-discovers successfully.
#     This converges on its own once PMA settles, with no extra deploy.
#   - StartLimitBurst/StartLimitIntervalSec: placed at the top-level (maps to
#     [Unit] section) because upstream sets them in serviceConfig ([Service])
#     where systemd 261+ silently ignores them, causing infinite crash-loops.
{ inputs, ... }:
{
  flake.nixosModules.overview =
    {
      config,
      options,
      pkgs,
      lib,
      larsPackages,
      ...
    }:
    let
      cfg = config.services.overview;
      inherit (import ../../../lib/default.nix lib) ports;
      domain = config.networking.domain;
      daemonSock = "/run/project-discovery/daemon.sock";
      daemonMode = cfg.daemonSocket != "";

      primaryUser = config.users.primaryUser;

      # overview@b560694 and index@91a3026 have placeholder templ CLI and
      # vendorHash values committed upstream (2026-12-29 lock wave). Rebuild
      # the templ CLI from the go.mod version and override the package so the
      # deploy does not touch either upstream input; drop this shim when the
      # upstream lock moves past the fixed revisions.
      templCli = pkgs.templ.overrideAttrs (_old: rec {
        version = "0.3.1100";
        src = pkgs.fetchFromGitHub {
          owner = "a-h";
          repo = "templ";
          tag = "v${version}";
          hash = "sha256-QViQAMtCqaXS4GodlSCW/nE4Sox+EF49sbb7h9RBIS0=";
        };
        vendorHash = "sha256-MMAoHofeZzGNFsjxY4nrPRyaiKOk4fLYY+kIVmdAL3g=";
      });
      overviewBase = inputs.overview.packages.${pkgs.stdenv.hostPlatform.system}.default;
      overviewPackage = overviewBase.overrideAttrs {
        nativeBuildInputs = map (p: if (p.pname or "") == "templ" then templCli else p) (
          overviewBase.nativeBuildInputs or [ ]
        );
        vendorHash = "sha256-M/XS1mi/7BTMWYiezS3HA+hJ9NxQHNnztzbVY1aLAbM=";
      };

      # ── Compliance evidence (BuildFlow) ───────────────────────────────────
      # The unprivileged overview user cannot read BuildFlow's state DB (it
      # lives under the primary user's 0700 home), so the documented daemon
      # recipe applies instead of the in-process source: a timer running AS
      # the primary user renders the frozen v1 JSON contract to a file the
      # service CAN read. Active exactly when the host points the upstream
      # option at that file (configuration.nix), so a host that leaves
      # complianceSource empty pays nothing.
      evidenceDir = "/var/lib/overview-evidence";
      complianceEvidenceFile = "${evidenceDir}/compliance.json";
      complianceEvidenceEnabled = cfg.complianceSource == "file:${complianceEvidenceFile}";
      # Single source of truth for Lars tool packages (lib/lars-packages.nix)
      # — the same derivations the fleet installs on PATH, shims included, so
      # the units can never drift from the CLI the owner has.
      inherit (larsPackages) buildflow;
      # Code-risk hotspot support (go-hotspot) was removed 2026-12-10 by
      # owner ruling (hotspotSource stays off/empty in configuration.nix):
      # upstream fired one ~16.5 GiB fleet pass per 5-minute discovery
      # commit (29.42 TiB read in 7.3 days, 40 % of all disk reads) while
      # the data went unread. Do not re-add the sandbox/PATH/env legs
      # unless hotspotSource becomes "auto" again; plan and evidence:
      # docs/planning/2026-12-10_02-42_SUPERB-io-performance-stop-unrequested-readers-keep-the-page-cache-keep-it-so.md
      waitDaemonReady = pkgs.writeShellApplication {
        name = "overview-wait-daemon";
        runtimeInputs = [ pkgs.curl ];
        text = ''
          end=$((SECONDS + 60))
          while [ $SECONDS -lt $end ]; do
            if curl -sf --max-time 2 --unix-socket ${daemonSock} \
              http://localhost/v1/health >/dev/null 2>&1; then
              exit 0
            fi
            sleep 1
          done
          echo "overview: project-discovery daemon not available at ${daemonSock} after 60s — not starting overview." >&2
          echo "Enable services.project-discovery-daemon or set services.overview.daemonSocket = \"\" for in-process discovery." >&2
          exit 1
        '';
      };
      # Overview caches a failed discovery and never retries. If it is 503 while
      # the daemon is healthy (PMA finished its startup scan), restart Overview
      # so it re-discovers. Runs as root so it can call systemctl restart.
      discoveryWatchdog = pkgs.writeShellApplication {
        name = "overview-discovery-watchdog";
        runtimeInputs = [
          pkgs.curl
          pkgs.systemd
        ];
        text = ''
          set -u
          ov_status=$(curl -s -o /dev/null -w "%{http_code}" --max-time 3 http://127.0.0.1:${toString ports.overview}/ 2>/dev/null || echo 000)
          # Only act on an explicit 503. Other codes (200, 000/down, redirects)
          # mean Overview is fine or not worth restarting.
          [ "$ov_status" = "503" ] || exit 0
          if ! curl -sf --max-time 3 --unix-socket ${daemonSock} http://localhost/v1/health >/dev/null 2>&1; then
            # Daemon not healthy either — restart would not help. Wait.
            exit 0
          fi
          echo "overview is 503 but the discovery daemon is healthy — restarting overview to re-discover"
          systemctl restart overview.service
        '';
      };

      # Renders the BuildFlow compliance evidence the dashboard's /compliance
      # heatmap consumes. Atomic (temp file + rename) because the service
      # re-reads the file on its TTL: a half-written JSON body would flip the
      # whole heatmap to Unknown.
      complianceEvidence = pkgs.writeShellApplication {
        name = "overview-compliance-evidence";
        runtimeInputs = [
          buildflow
          pkgs.coreutils
        ];
        text = ''
          set -euo pipefail
          tmp="$(mktemp "${evidenceDir}/compliance.XXXXXXXX")"
          trap 'rm -f "$tmp"' EXIT
          buildflow compliance --json --since 14d --stale-after 336h >"$tmp"
          chmod 0644 "$tmp"
          mv -f "$tmp" "${complianceEvidenceFile}"
          trap - EXIT
        '';
      };

    in
    {
      imports = [ inputs.overview.nixosModules.default ];

      config = lib.mkIf cfg.enable {
        services.overview.package = lib.mkForce overviewPackage;

        # The "Overview vHost" check below asks an absolute URL. Its name is
        # pinned here, read through /etc/hosts before any resolver is asked
        # (nsswitch: files before dns), so a dnsblockd restart no longer
        # fails the check while Overview itself is up (2026-12-22; the same
        # pin as knowledge-graph.nix). Only a host that declares its LAN
        # address gets it; on any other host this block is empty.
        networking.hosts = lib.optionalAttrs (options ? networking.local.lanIP) {
          ${config.networking.local.lanIP} = [ "overview.${domain}" ];
        };

        # The package is pinned to the placeholder-free override at the top of
        # this module; upstream currently commits sha256-AAAA placeholders for
        # both its templ CLI and vendorHash.nix at the locked revision.

        assertions = lib.optional daemonMode {
          assertion =
            (config.services.project-discovery-daemon.enable or false)
            || (config.services.projects-management-automation.enableDiscoveryDaemon or false);
          message = ''
            overview.service is configured with daemonSocket = "${cfg.daemonSocket}"
            but no discovery daemon is enabled.
            The socket at ${daemonSock} is owned by the standalone
            project-discovery-daemon service (2026-09-07 flip) — either:
              1. Enable it: services.project-discovery-daemon.enable = true
              2. Use in-process discovery: services.overview.daemonSocket = ""
          '';
        };

        systemd = {
          services.overview = {
            # The socket consumer depends on the SOCKET OWNER, not PMA
            # (2026-10-08 ghost-socket fix completing the 2026-09-07 flip):
            # partOf PMA bounced overview on every PMA deploy/restart — the
            # exact coupling the standalone-daemon flip removed. PMA is just
            # another client of the daemon socket now.
            after = [ "project-discovery-daemon.service" ];
            wants = [ "project-discovery-daemon.service" ];
            partOf = [ "project-discovery-daemon.service" ];
            # Fix: upstream sets these in serviceConfig ([Service] section)
            # where systemd 261+ silently ignores them. Top-level options
            # map to [Unit] where they actually take effect.
            # NOTE: do NOT try to null out the upstream serviceConfig entries —
            # nixpkgs renders null as an empty key ("StartLimitBurst="), which
            # systemd rejects with a parse warning. Upstream moved them to the
            # top level (see LarsArtmann/overview module.nix); once the flake
            # input is bumped past ac307aa8 the stale [Service] copies vanish.
            startLimitBurst = 3;
            startLimitIntervalSec = 60;
            serviceConfig = {
              ExecStartPre = lib.mkIf daemonMode "+${lib.getExe waitDaemonReady}";
              TimeoutStartSec = "3min";
            };
            environment = {
              OTEL_EXPORTER_OTLP_ENDPOINT = lib.mkDefault "localhost:${toString ports.signoz-otlp-http}";
            };
          };

          services.overview-discovery-watchdog = {
            description = "Restart Overview when it is 503 but the discovery daemon is healthy";
            serviceConfig = {
              Type = "oneshot";
              ExecStart = lib.getExe discoveryWatchdog;
            };
          };

          timers.overview-discovery-watchdog = {
            description = "Periodically recover Overview from a stale 503 discovery failure";
            wantedBy = [ "timers.target" ];
            timerConfig = {
              OnBootSec = "3min";
              OnUnitActiveSec = "2min";
              AccuracySec = "30s";
            };
          };

          # Compliance evidence refresher — the producer half of the
          # `file:` source documented upstream. Runs AS the primary user:
          # BuildFlow's state DB lives under that user's home (0700, so the
          # service cannot reach it) and its SQLite WAL needs writable
          # sidecars — a root run would leave root-owned -wal/-shm files in
          # the user's state dir.
          services.overview-compliance-evidence = lib.mkIf complianceEvidenceEnabled {
            description = "Render BuildFlow fleet-compliance evidence for Overview";
            serviceConfig = {
              Type = "oneshot";
              User = primaryUser;
              # `+` = privileged: the evidence dir must belong to the primary
              # user for the atomic rename, and tmpfiles application has
              # proven unreliable across switches (2026-11-04 lesson).
              ExecStartPre = "+${pkgs.coreutils}/bin/install -d -m 0750 -o ${primaryUser} -g ${cfg.group} ${evidenceDir}";
              ExecStart = lib.getExe complianceEvidence;
              TimeoutStartSec = "10min";
              PrivateTmp = true;
              NoNewPrivileges = true;
              ProtectSystem = "full";
            };
          };

          timers.overview-compliance-evidence = lib.mkIf complianceEvidenceEnabled {
            description = "Refresh Overview's BuildFlow compliance evidence";
            wantedBy = [ "timers.target" ];
            timerConfig = {
              OnBootSec = "15min";
              OnUnitActiveSec = "6h";
              AccuracySec = "5min";
            };
          };
        };

        # Service-integration registry entry: the Overview homepage tile, the
        # overview vHost (Layer 2 — no native auth), and the Gatus checks
        # (backend :8083 liveness + full-chain vHost probe).
        services.integration = lib.optionalAttrs (options ? services.integration) {
          overview = {
            inherit (cfg) enable;
            subdomain = "overview";
            port = ports.overview;
            vHost.layer = "protected";
            checks = [
              {
                name = "Overview";
                group = "Productivity";
                url = "http://localhost:${toString ports.overview}";
                interval = "5m";
                conditions = [
                  "[STATUS] == 200"
                  "[RESPONSE_TIME] < 500"
                  "[BODY] == pat(*<html*)"
                ];
                alert = "Overview dashboard down — project stats unavailable";
              }
              {
                # Full serving-chain probe (dnsblockd TLS + Caddy + LAN-bypass
                # forward-auth + backend) — catches the auth-gateway 502 class
                # while :8083 is green. Title-anchored body so a Caddy or
                # oauth2-proxy error page cannot phantom-green on status alone.
                name = "Overview vHost";
                group = "Productivity";
                url = "https://overview.${domain}/";
                interval = "5m";
                conditions = [
                  "[STATUS] == 200"
                  "[RESPONSE_TIME] < 2000"
                  "[BODY] == pat(*<title>Overview*)"
                ];
                # Names its causes (2026-12-17; pin added 2026-12-22). Until
                # the pin the probe needed dnsblockd to answer its name, so it
                # paged with ~20 sibling checks whenever the resolver was down
                # or the host stormed while Overview itself was up: the pages
                # of 2026-12-15, 2026-12-16 and 2026-12-21 (docs/services/
                # overview.md, "Monitoring").
                alert = "Overview vHost failed: overview.${domain} did not answer 200 with the Overview title within 2 s. This module pins the name in /etc/hosts (nsswitch reads files before dns), so a dnsblockd restart no longer fails this check: of its three pages before the pin (2026-12-15 16:39, 2026-12-16 20:58, 2026-12-21 11:20) Overview itself answered 200 in every window, and the two later ones came from resolver outages of 24 and 19 minutes, which the DNS family pages for. What pages now: (1) Caddy or the LAN-bypass forward-auth in front of the page, the auth-gateway 502 class this check exists for. (2) A host storm of memory or IO pressure slower than 2 s (2026-12-15 16:39 paged beside Memory Pressure; not established). (3) Overview itself, and then the backend check Overview is red too. (4) A stale pin, if the LAN address of this host moved. Two reads separate them: getent hosts overview.${domain} (an address Caddy does not serve on: the pin, in this module), then curl -s -o /dev/null -w '%{http_code}' https://overview.${domain}/ (200: the site is up and the page was a transient of the storm; anything else: Caddy or the backend, journalctl -u caddy -u overview --since -30m)";
              }
            ];
            homepage = {
              name = "Overview";
              group = "Development";
              description = "Project Dashboard (Git Repos, Stats, Activity)";
              icon = "code.png";
            };
          };
        };
      };
    };
}
