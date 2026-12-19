# Runbook: docs/services/mr-sync.md
# mr-sync — read-only repo-portfolio web dashboard.
#
# DELEGATED to the upstream module (inputs.mr-sync.nixosModules.dashboard,
# repo module-dashboard.nix — VM-tested via the repo's checks.dashboard-vm):
# options, unit definition, hardening, the cache-dir prep oneshot, and the
# git/gh PATH wiring all live upstream. This file layers ONLY the
# SystemNix-specific concerns, per the DiscordSync/Monitor365 pattern
# (docs/agents/integration-registry.md):
#   - package wiring incl. the vendorHash float-shim (SystemNix lock graph)
#   - port from the central registry + primaryUser
#   - sops GITHUB_TOKEN env file
#   - onFailure alert routing, Restart defaults, ioTier (idle class, M15)
#   - TimeoutStartSec on the upstream prep oneshot (house floor, audit class 7)
#   - integration-registry entry (vHost, Gatus check, tile, monitoring)
#
#   - Binds 127.0.0.1:${ports.mr-sync}. No --token: the bearer token is only
#     REQUIRED for non-localhost binds (upstream errTokenRequired), and the
#     vHost is Layer 2 protectedVHost — oauth2-proxy gates external access
#     via Pocket ID; LAN bypass mirrors the tq-serve / Homepage posture.
#   - Runs as the primary user: the dashboard reads ~/.mrconfig,
#     ~/.config/mr-sync/config.json (the user's LIVE config — mrconfig_path,
#     scan_dirs, exclude_repos, path_overrides), and fully walks
#     ~/projects + ~/forks for per-repo disk sizes. /home/lars is 0700, so
#     any other user could not traverse (browser-history-agent / tq-serve
#     precedent: run as primaryUser). Upstream ProtectHome=read-only keeps
#     that access one-way; the dashboard is documented read-only upstream.
#   - GITHUB_TOKEN comes from sops (env-file format). Upstream hard-requires
#     it for the GitHub fetch; until a real PAT is pasted the dashboard
#     degrades gracefully (FetchError banner, data filled from .mrconfig +
#     local scan only — verified in dashboard_data.go fillFromMrconfig).
#   - Data collection is cached (60s TTL, 5s on fetch errors, single-flight)
#     and rebuilt synchronously by any page or API route on a cache miss,
#     so the Gatus check probes the one route that never touches the
#     collector (/favicon.ico), see the check below.
{ inputs, ... }: {
  flake.nixosModules.mr-sync =
    {
      config,
      options,
      pkgs,
      lib,
      ...
    }:
    let
      cfg = config.services.mr-sync-dashboard;
      primaryUser = config.users.primaryUser or "lars";
      inherit (import ../../../lib/default.nix lib)
        harden
        serviceDefaults
        onFailure
        ioTier
        ports
        ;
    in
    {
      imports = [ inputs.mr-sync.nixosModules.dashboard ];

      config = lib.mkIf cfg.enable {
        services.mr-sync-dashboard = {
          # Same source the PATH CLI rides (lib/lars-packages.nix flakePkg) —
          # lars packages are flake outputs, NOT pkgs attributes.
          # TEMPORARY vendorHash shim DROPPED (2026-10-15 fleet wave →
          # 2026-10-17 drop): upstream flake.nix:126 at tip 71d6b0d4 bakes
          # the shim's own KaDlWefE… value (lock == tip, bit-neutral
          # override; lars-packages surface dropped in the same pass).
          # Re-add ONLY via nix-hash-fix evidence, never by hand.
          # RE-ADDED 2026-10-19 wave: keep-going toplevel enumeration
          # (/tmp/toplevel-build-20261019.log) mismatched upstream-baked
          # KaDlWefE… at locked rev d409f9f; got yB73mr06… (same value as
          # the re-pinned lars-packages surface).
          # RE-STALE 2026-10-26 lock float: spec yB73mr06, got TENDT6NZ
          # (float-proof-20261026-174429.log — the 16:10 enumeration's
          # module surface; the PATH surface rode the same value).
          # RE-STALE 2026-10-27 lock float: spec TENDT6NZ, got p4C0Ob7i
          # (float-proof-20261027-172949.log — same value as the
          # lars-packages surface).
          # RE-STALE 2026-11-06 lock float: mr-sync@ffae30f spec p4C0Ob7i,
          # got z7ABeNjz (float-proof-20261106-000533.log); both surfaces
          # updated in the same pass.
          # RE-STALE 2026-11-12 cache-eviction re-enumeration: at 6df95cc9
          # spec 1M7bvzM3, got kwqwPdAi (cqrs-shim-toplevel-proof.log); both
          # surfaces updated in the same pass.
          # SHIM DROPPED 2026-11-12 daemon-float re-stale (treadmill
          # drop-protocol): the go-cqrs-lite float moved mr-sync to
          # 2ed7e7d1, re-staling kwqwPdAi hours after this morning's
          # paste (got bARGjKuO), and upstream 2ed7e7d1 ALREADY BAKES
          # exactly bARGjKuO — both surfaces un-shimmed in the same pass.
          package = inputs.mr-sync.packages.${pkgs.stdenv.hostPlatform.system}.default;
          user = primaryUser;
          port = ports.mr-sync;
          githubTokenFile = config.sops.secrets.mr_sync_github_token.path;
        };

        sops.secrets.mr_sync_github_token = {
          sopsFile = ../../../platforms/nixos/secrets/mr-sync.yaml;
          # Root-owned 0400: systemd (PID 1) reads EnvironmentFile as root and
          # injects GITHUB_TOKEN into the primary-user process — the dashboard
          # itself never needs file access.
          restartUnits = [ "mr-sync-dashboard.service" ];
        };

        systemd.services.mr-sync-dashboard = {
          inherit onFailure;
          serviceConfig = lib.mkMerge [
            (harden {
              # Same bound the hand-roll carried (upstream sets 512M plain
              # too; this restores SystemNix's MemoryHigh watermark + CPU
              # cap + ProtectHostname that the upstream table omits).
              MemoryMax = "512M";
              # Read ~/.mrconfig + ~/.config/mr-sync/config.json + walk
              # ~/projects, ~/forks. One-way: the dashboard never writes.
              # (Upstream declares plain read-only — same value, no drift.)
              ProtectHome = "read-only";
            })
            (serviceDefaults { })
            ioTier.background
            {
              # M15 (2026-10-28 stability plan): the standing ~19 MB/s
              # forever-read (computeDirSize walk) drops from BE/6 to the
              # IDLE class entirely — storm nights proved BE/6 still
              # competes for the QLC's 620/295 QD1 IOPS; idle starves the
              # dashboard exactly when the box needs it to.
              IOSchedulingClass = lib.mkForce "idle";
              IOSchedulingPriority = lib.mkForce 0;
            }
          ];
        };

        # Upstream's cache-dir prep oneshot is boot-started (multi-user) —
        # give it the house TimeoutStartSec floor (audit class 7) and an io
        # tier (io-tier-coverage-audit: mkdir/chown only, BE/6 background).
        systemd.services.mr-sync-dashboard-prep.serviceConfig = lib.mkMerge [
          { TimeoutStartSec = lib.mkDefault "5min"; }
          ioTier.background
        ];

        # Service-integration registry entry (modules/nixos/services/
        # integration.nix): ONE declaration fans out to the Caddy vHost
        # (Layer 2 protected), the Gatus check, the homepage tile, and
        # system-health monitoring. Replaces rows in caddy.nix /
        # gatus-config.nix / homepage.nix / system-health.nix. No backup
        # (read-only, no state), no OIDC (bearer-token-capable but the
        # protected layer owns external auth), no OTel (binary has none —
        # miniflux doctrine).
        services.integration = lib.optionalAttrs (options ? services.integration) {
          mr-sync-dashboard = {
            subdomain = "mr-sync";
            port = ports.mr-sync;
            vHost.layer = "protected";
            checks = [
              {
                # Liveness on the one route that never touches the data
                # collector. `/` and every /api/* route rebuild the whole
                # portfolio synchronously on a cache miss (60s TTL,
                # single-flight; disk scan + git subprocesses across
                # ~/projects + ~/forks on the QLC). That rebuild took
                # about 25s live (2026-11-17) and 15.4s / 53s in two cold
                # replays under io PSI ~45% (2026-11-25 01:03-01:17); the
                # 53s one outran the server's own 30s WriteTimeout and came
                # back empty. The former `/` probe ([RESPONSE_TIME] <
                # 15000, 20s timeout) therefore straddled the rebuild time
                # and paged "down" 12x between 2026-11-17 and 2026-11-24
                # (11 of them between 21:00 and 09:00) while the process was
                # healthy. /favicon.ico serves the embedded SVG without any
                # rebuild: 4ms under that same storm. The slow rebuild
                # itself is upstream work (serve stale + background
                # rebuild, docs/todo/services.md).
                name = "mr-sync Dashboard";
                group = "Development";
                path = "/favicon.ico";
                # 5m stays on purpose: a deploy can stop this unit for
                # minutes (3m03s on 2026-11-24) and a faster cadence would
                # read that gap as three consecutive failures.
                interval = "5m";
                conditions = [
                  "[STATUS] == 200"
                  "[BODY] == pat(*<svg*)"
                  # No disk or network on this route, so the bound is tight.
                  # Must stay under the client timeout below.
                  "[RESPONSE_TIME] < 2000"
                ];
                client = {
                  timeout = "5s";
                };
                alert = "mr-sync dashboard down — the repo portfolio at mr-sync.home.lan is unreachable. Check: systemctl status mr-sync-dashboard, journalctl -u mr-sync-dashboard -n 100.";
              }
            ];
            homepage = {
              name = "mr-sync";
              group = "Sync & Backup";
              description = "Repo Portfolio Dashboard";
              icon = "git.png";
            };
            monitored = true;
          };
        };
      };
    };
}
