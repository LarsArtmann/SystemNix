# Runbook: docs/services/infra-health.md
# Loopback HTTP health bridge for shared infrastructure that speaks no HTTP:
# PostgreSQL and every Redis instance on the host. Gatus reads it (the
# Infrastructure checks "PostgreSQL" and "Redis") and the PapDashboard tiles
# of the same names carry its URLs as checkUrl, so their dots are live.
#
#   GET /postgres  200 when every PostgreSQL target answers an SSLRequest
#   GET /redis     200 when every Redis target answers PING with PONG
#   GET /{$}       both
#   GET /healthz   200 whenever the bridge itself runs (no target is probed)
#
# A failing target turns the route into 503 with one line per failure naming
# the target and the error. Targets with nothing configured answer 200.
_: {
  flake.nixosModules.infra-health =
    {
      config,
      pkgs,
      lib,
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
      redisServers = lib.filterAttrs (_: server: server.enable) config.services.redis.servers;
      redisTargets = lib.concatMap (
        server:
        if server.port != 0 then
          [ "${if server.bind != null then server.bind else "127.0.0.1"}:${toString server.port}" ]
        else
          [ server.unixSocket ]
      ) (builtins.attrValues redisServers);
      postgresTargets = lib.optionals config.services.postgresql.enable [
        "127.0.0.1:${toString config.services.postgresql.port}"
      ];
      redisFlags = lib.concatMapStrings (target: " -redis ${lib.escapeShellArg target}") redisTargets;
      postgresFlags = lib.concatMapStrings (
        target: " -postgres ${lib.escapeShellArg target}"
      ) postgresTargets;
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
        # 5432/6379 appear in this unit's ExecStart only as OUTBOUND probe
        # targets (-postgres/-redis arguments), never as listeners. Gatus
        # reaches both through this bridge's own /postgres and /redis routes
        # (the Infrastructure checks), so a direct probe is wrong: neither
        # speaks HTTP. This is the audit's documented exemption shape.
        services.gatus-coverage-audit.allowPorts =
          lib.optional config.services.postgresql.enable config.services.postgresql.port
          ++ map (server: server.port) (
            lib.filter (server: server.port != 0) (builtins.attrValues redisServers)
          );

        systemd.services.infra-health = {
          description = "Loopback HTTP health bridge for PostgreSQL and Redis";
          after = [ "network-online.target" ];
          wants = [ "network-online.target" ];
          wantedBy = [ "multi-user.target" ];
          before = [ "gatus.service" ];
          inherit onFailure;
          serviceConfig = lib.mkMerge [
            (harden { MemoryMax = "64M"; })
            (serviceDefaults { Restart = "always"; })
            ioTier.service
            {
              DynamicUser = true;
              SupplementaryGroups = map (server: server.group) (builtins.attrValues redisServers);
              RestrictAddressFamilies = [
                "AF_INET"
                "AF_INET6"
                "AF_UNIX"
              ];
              ExecStart =
                "${lib.getExe pkg} -listen 127.0.0.1:${toString cfg.port} -timeout ${toString cfg.probeTimeoutSeconds}s"
                + postgresFlags
                + redisFlags;
            }
          ];
        };
      };
    };
}
