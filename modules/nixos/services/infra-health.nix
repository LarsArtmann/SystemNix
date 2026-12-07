# Runbook: docs/services/infra-health.md
# Loopback HTTP health bridge for shared infrastructure that speaks no HTTP:
# PostgreSQL and every Redis instance on the host. Gatus reads it (the
# Infrastructure checks "Infra Health Bridge", "PostgreSQL" and "Redis",
# declared in the services.integration entry below) and the PapDashboard
# tiles "PostgreSQL" and "Redis" carry its routes as checkUrl, so their
# dots are live.
#
#   GET /postgres  200 when every PostgreSQL target answers an SSLRequest
#   GET /redis     200 when every Redis target answers PING with PONG
#   GET /{$}       both
#   GET /healthz   200 whenever the bridge itself runs (no target is probed)
#
# A failing target turns the route into 503 with one line per failure naming
# the target and the error. A route with nothing configured answers 200.
_: {
  flake.nixosModules.infra-health =
    {
      config,
      lib,
      options,
      pkgs,
      ...
    }:
    let
      cfg = config.services.infra-health;
      inherit (import ../../../lib/default.nix lib)
        harden
        serviceDefaults
        serviceTypes
        onFailure
        ioTier
        ports
        ;
      pkg = pkgs.callPackage ../../../pkgs/infra-health.nix {
        src = lib.sources.cleanSource ../../../pkgs/infra-health;
      };
      postgres = config.services.postgresql;
      # Both transports the nixpkgs Redis module offers: a server with a TCP
      # port is probed over TCP, one with port = 0 (the Paperless cache) over
      # its unix socket.
      redisServers = lib.filterAttrs (_: server: server.enable) config.services.redis.servers;
      redisAddress =
        server:
        if server.port != 0 then
          "${if server.bind != null then server.bind else "127.0.0.1"}:${toString server.port}"
        else
          server.unixSocket;
      postgresTargets = lib.optionals postgres.enable [
        "127.0.0.1:${toString postgres.settings.port}"
      ];
      redisTargets = map redisAddress (builtins.attrValues redisServers);
      targetFlags =
        flag: targets: lib.concatMapStrings (target: " ${flag} ${lib.escapeShellArg target}") targets;
      # The bridge answers 200 with the body "ok" and nothing else on
      # success; a 503 carries one line per failing target.
      bridgeHealthy = [
        "[STATUS] == 200"
        "[BODY] == pat(*ok*)"
      ];
    in
    {
      options.services.infra-health = {
        enable = lib.mkEnableOption "loopback HTTP health bridge for PostgreSQL and Redis";

        port = serviceTypes.servicePort ports.infra-health "Loopback HTTP port of the bridge";

        probeTimeoutSeconds = lib.mkOption {
          type = lib.types.ints.positive;
          default = 3;
          description = "Budget for all probes behind one request.";
        };
      };

      config = lib.mkIf cfg.enable {
        # PostgreSQL's port and the TCP Redis ports appear in this unit's
        # ExecStart only as OUTBOUND probe targets, never as listeners. Gatus
        # reaches them through this bridge's own routes (the integration
        # entry's checks), so a direct probe would be a weaker duplicate.
        services.gatus-coverage-audit.allowPorts =
          lib.optionals postgres.enable [ postgres.settings.port ]
          ++ map (server: server.port) (
            lib.filter (server: server.port != 0) (builtins.attrValues redisServers)
          );

        systemd.services.infra-health = {
          description = "Loopback HTTP health bridge for PostgreSQL and Redis";
          wantedBy = [ "multi-user.target" ];
          # Loopback only, so there is nothing to wait for at boot. Ordered
          # before gatus so its first checks find the bridge listening.
          before = [ "gatus.service" ];
          inherit onFailure;
          startLimitBurst = 5;
          startLimitIntervalSec = 300;
          serviceConfig = lib.mkMerge [
            (harden { MemoryMax = "64M"; })
            (serviceDefaults { })
            ioTier.service
            {
              DynamicUser = true;
              # A unix-socket Redis server (port = 0) is reachable only
              # through its group: the nixpkgs module creates the socket 0660
              # inside a 0750 runtime directory, both owned by that group.
              SupplementaryGroups = map (server: server.group) (builtins.attrValues redisServers);
              RestrictAddressFamilies = [
                "AF_INET"
                "AF_INET6"
                "AF_UNIX"
              ];
              ExecStart =
                "${lib.getExe pkg} -listen 127.0.0.1:${toString cfg.port}"
                + " -timeout ${toString cfg.probeTimeoutSeconds}s"
                + targetFlags "-postgres" postgresTargets
                + targetFlags "-redis" redisTargets;
            }
          ];
        };

        # Registry entry (docs/agents/integration-registry.md step 6): no
        # vHost and no subdomain, loopback only, so it carries the Gatus
        # checks and the unit-state monitoring and nothing else.
        services.integration = lib.optionalAttrs (options ? services.integration) {
          infra-health = {
            vHost.layer = "none";
            inherit (cfg) port;
            monitored = true;
            checks = [
              {
                # Bridge liveness, separate from the two target checks: when
                # this one fails together with them, the bridge is the fault
                # and the databases are fine.
                name = "Infra Health Bridge";
                path = "/healthz";
                interval = "60s";
                conditions = bridgeHealthy;
                alert = "The infra-health bridge is down or wedged: the PostgreSQL and Redis checks and their dashboard dots read red until it returns, whether or not the databases are fine. Check: systemctl status infra-health, journalctl -u infra-health -n 50";
              }
              {
                name = "PostgreSQL";
                path = "/postgres";
                interval = "60s";
                conditions = bridgeHealthy;
                alert = "PostgreSQL is not accepting connections on loopback: every database-backed service (Immich, Paperless, Forgejo, Pocket ID) is failing or stalling. Gatus shows the failing target in the result body. If the Infra Health Bridge check fails too, the bridge is the fault. Check: journalctl -u postgresql -n 50";
              }
              {
                name = "Redis";
                path = "/redis";
                interval = "60s";
                conditions = bridgeHealthy;
                alert = "A Redis instance is down (Immich's: ML pipeline and caching broken; Paperless's: document task queue stalled). Gatus shows the failing instance in the result body. If the Infra Health Bridge check fails too, the bridge is the fault. Check: journalctl -u redis-immich -u redis-paperless -n 50";
              }
            ];
          };
        };
      };
    };
}
