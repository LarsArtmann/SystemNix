# Pure-eval test for services.infra-health (the loopback HTTP health bridge
# for PostgreSQL and Redis, modules/nixos/services/infra-health.nix).
# No VM boot: assertions over the resolved config of minimal hosts built
# with lib.nixosSystem (same pattern as tests/test-nsfw-classifier.nix).
#
#   1. Enabled, with PostgreSQL on its default port and two Redis servers
#      (one TCP, one unix-socket-only like the host's redis-paperless): the
#      unit exists, its ExecStart carries exactly those targets with the
#      right transports, the socket server's group rides
#      SupplementaryGroups, the start limit is 5 starts per 300 s and the
#      unit has no network-online dependency.
#   2. Disabled: no unit.
#   3. The PapDashboard "PostgreSQL" and "Redis" tiles carry the bridge
#      routes as checkUrl only while the bridge is enabled.
#   4. The Gatus TCP fallback check on the Redis port exists only while the
#      bridge is disabled; with the bridge up the registry entry owns both
#      routes.
#   5. The enabled and disabled hosts resolve to different configurations,
#      so a case that ignored `enable` could not pass both branches.
{
  pkgs,
  inputs,
  system,
}:
let
  lib = inputs.nixpkgs.lib;
  # shared.mod loads the flake-parts wrapper modules (plain attrsets and
  # inputs-taking shapes alike), the loader test-integration.nix uses for
  # the consumer modules.
  shared = import ./shared.nix lib;
  mod = shared.mod inputs;

  infraHealth =
    (import ../modules/nixos/services/infra-health.nix { inherit inputs; })
    .flake.nixosModules.infra-health;
  # The registry entry lands in services.integration on every real host
  # (flake.nix auto-imports the full module set); the minimal eval must
  # declare the option for the same reason test-nsfw-classifier imports
  # integration.nix.
  integrationModule =
    (import ../modules/nixos/services/integration.nix { }).flake.nixosModules.integration;
  gatusCoverageAuditModule =
    (import ../modules/nixos/services/gatus-coverage-audit.nix { inherit inputs; })
    .flake.nixosModules.gatus-coverage-audit;

  # The real nixpkgs modules the unit dials. They are already in
  # nixosSystem's base list; importing them explicitly mirrors the fixture's
  # intent and is deduplicated by the module system (same store path, same
  # module key).
  nixosServiceModule = name: "${inputs.nixpkgs}/nixos/modules/${name}";

  inherit ((import ../lib/default.nix lib)) ports;

  evalConfig =
    extra:
    (lib.nixosSystem {
      inherit system;
      modules = [
        { system.stateVersion = "26.11"; }
        (nixosServiceModule "services/databases/postgresql.nix")
        (nixosServiceModule "services/databases/redis.nix")
        integrationModule
        gatusCoverageAuditModule
        infraHealth
      ]
      ++ extra;
    }).config;

  # The host's database shape: PostgreSQL on the nixpkgs default port,
  # Immich's Redis with a TCP listener (modules/nixos/services/immich.nix),
  # Paperless's Redis socket-only (the nixpkgs paperless module creates
  # services.redis.servers.paperless with port = 0 and default socket).
  databases = {
    services.postgresql.enable = true;
    services.redis.servers.immich = {
      enable = true;
      port = ports.redis;
    };
    services.redis.servers.paperless.enable = true;
  };

  enabled = evalConfig [
    databases
    { services.infra-health.enable = true; }
  ];
  disabled = evalConfig [ databases ];

  # Host for the consumer surfaces (dashboard tiles, gatus endpoints): the
  # real in-tree consumer modules, loaded the way tests/test-integration.nix
  # does it. papdashboard stays DISABLED (its tile checkUrl comes from the
  # groups option default, which depends only on the bridge) while
  # gatus-config is enabled (its endpoint list is what the fallback case
  # pins); the sibling stubs cover the options those modules read unguarded.
  dashboardBase = [
    { system.stateVersion = "26.11"; }
    (nixosServiceModule "services/databases/postgresql.nix")
    (nixosServiceModule "services/databases/redis.nix")
    inputs.sops-nix.nixosModules.sops
    (mod "caddy.nix" "caddy")
    (mod "gatus-config.nix" "gatus-config")
    (mod "papdashboard.nix" "papdashboard")
    (mod "pocket-id.nix" "pocket-id")
    (mod "integration.nix" "integration")
    {
      options = lib.recursiveUpdate (lib.recursiveUpdate shared.baseStubs shared.portStubs) shared.siblingEnableStubs;
    }
    {
      networking.domain = "home.lan";
      services.gatus-config.enable = true;
      sops.templates."gatus-env".content = "";
    }
    gatusCoverageAuditModule
    infraHealth
  ];

  evalDashboard =
    extra:
    (lib.nixosSystem {
      inherit system;
      modules = dashboardBase ++ extra;
    }).config;

  dashboardEnabled = evalDashboard [
    databases
    { services.infra-health.enable = true; }
  ];
  dashboardDisabled = evalDashboard [ databases ];

  # The PostgreSQL and Redis tiles ride the groups option default in both
  # hosts; only their checkUrl differs with the bridge.
  papTile =
    name: cfg:
    lib.findFirst (t: t.name == name) null (
      lib.concatLists (map (g: g.tiles) cfg.services.papdashboard.dashboard.groups)
    );
  tileCheckUrl =
    name: cfg:
    let
      t = papTile name cfg;
    in
    if t == null then "no tile" else toString (t.checkUrl or "no attr");

  gatusEndpoints = cfg: cfg.services.gatus.settings.endpoints;
  endpointByUrl = url: cfg: lib.findFirst (ep: ep.url or "" == url) null (gatusEndpoints cfg);
  endpointNamed = name: cfg: lib.findFirst (ep: ep.name or "" == name) null (gatusEndpoints cfg);

  unit = enabled.systemd.services.infra-health;
  sc = unit.serviceConfig;
  execStart = sc.ExecStart;

  # Arguments of one repeatable flag in the ExecStart command line. The
  # module shell-quotes every target with escapeShellArg, so one whitespace
  # token is one argument.
  flagArgs =
    flag: command:
    let
      unquote = s: lib.removePrefix "'" (lib.removeSuffix "'" s);
      step =
        acc: rest:
        if builtins.length rest < 2 then
          acc
        else if builtins.head rest == flag then
          step (acc ++ [ (unquote (builtins.elemAt rest 1)) ]) (builtins.tail (builtins.tail rest))
        else
          step acc (builtins.tail rest);
    in
    step [ ] (lib.splitString " " command);

  # No dependency direction may drag the boot sequence through
  # network-online.target (the module's comment: loopback only, so there is
  # nothing to wait for at boot).
  dependencyTargets = lib.concatLists (
    map (key: unit.${key} or [ ]) [
      "after"
      "wants"
      "requires"
      "requisite"
      "bindsTo"
      "partOf"
    ]
  );

  cases = [
    {
      name = "enabled-unit-exists";
      msg = "systemd.services.infra-health must exist when the bridge is enabled";
      ok = enabled.systemd.services ? infra-health;
    }
    {
      name = "postgres-target-default-port";
      msg = "ExecStart must probe exactly PostgreSQL on 127.0.0.1:5432, got flags: ${
        lib.generators.toPretty { } (flagArgs "-postgres" execStart)
      }";
      ok = flagArgs "-postgres" execStart == [ "127.0.0.1:5432" ];
    }
    {
      name = "two-redis-targets-right-transports";
      # Immich's server on the registered TCP port (default bind), Paperless's
      # socket-only server (port = 0) via its unix socket path.
      msg =
        "ExecStart must probe exactly the TCP (127.0.0.1:6379) and unix-socket"
        + " (/run/redis-paperless/redis.sock) Redis servers, got flags: ${
           lib.generators.toPretty { } (flagArgs "-redis" execStart)
         }";
      ok =
        # Both sides sorted: the flag order follows the servers' attrset
        # order and must not be pinned.
        lib.sort (a: b: a < b) (flagArgs "-redis" execStart) == lib.sort (a: b: a < b) [
          "127.0.0.1:6379"
          "/run/redis-paperless/redis.sock"
        ];
    }
    {
      name = "loopback-listen-registered-port";
      msg =
        "the bridge must listen on 127.0.0.1:8114 with the 3s probe budget,"
        + " got: ${
           lib.generators.toPretty { } (flagArgs "-listen" execStart ++ flagArgs "-timeout" execStart)
         }";
      ok =
        flagArgs "-listen" execStart == [ "127.0.0.1:${toString ports.infra-health}" ]
        && flagArgs "-timeout" execStart == [ "3s" ];
    }
    {
      name = "socket-server-group-supplementary";
      # A port = 0 Redis server is reachable only through its group: the
      # nixpkgs module creates the socket 0660 inside a 0750 runtime
      # directory, both owned by that group.
      msg = "SupplementaryGroups must contain the redis-paperless group, got: ${
        lib.generators.toPretty { } (sc.SupplementaryGroups or [ ])
      }";
      ok = builtins.elem "redis-paperless" (sc.SupplementaryGroups or [ ]);
    }
    {
      name = "start-limit-5-per-300s";
      msg =
        "startLimitBurst/startLimitIntervalSec must be 5 starts per 300 s,"
        + " got ${toString (unit.startLimitBurst or 0)}/${toString (unit.startLimitIntervalSec or 0)}";
      ok = (unit.startLimitBurst or 0) == 5 && (unit.startLimitIntervalSec or 0) == 300;
    }
    {
      name = "no-network-online-dependency";
      msg =
        "the unit must not depend on network-online.target in any direction,"
        + " got targets: ${lib.generators.toPretty { } dependencyTargets}";
      ok = !(builtins.elem "network-online.target" dependencyTargets);
    }
    {
      name = "disabled-no-unit";
      msg =
        "systemd.services.infra-health (and its registry entry) must not"
        + " exist when the bridge is disabled, even with PostgreSQL and Redis up";
      ok = !(disabled.systemd.services ? infra-health) && !(disabled.services.integration ? infra-health);
    }
    {
      # Branch distinctness: the two hosts above differ in resolved VALUES,
      # not just in which assertions were written about them. If a future
      # edit made evalConfig ignore services.infra-health.enable (both
      # branches collapsing onto the same configuration), the unit cases
      # could pass or fail together; this case pins the branches apart.
      name = "branches-distinct";
      msg =
        "the enabled and disabled hosts must resolve to different"
        + " configurations (services.infra-health.enable must actually flip"
        + " the unit and the registry entry)";
      ok =
        enabled.services.infra-health != disabled.services.infra-health
        && (enabled.systemd.services ? infra-health) != (disabled.systemd.services ? infra-health)
        && (enabled.services.integration ? infra-health) != (disabled.services.integration ? infra-health);
    }
    {
      name = "dashboard-tiles-bridge-routes-when-enabled";
      msg =
        "the PostgreSQL and Redis tiles must carry the bridge routes as"
        + " checkUrl while the bridge is enabled (got"
        + " PostgreSQL: ${tileCheckUrl "PostgreSQL" dashboardEnabled},"
        + " Redis: ${tileCheckUrl "Redis" dashboardEnabled})";
      ok =
        let
          pg = papTile "PostgreSQL" dashboardEnabled;
          redis = papTile "Redis" dashboardEnabled;
        in
        pg != null
        && pg.checkUrl == "http://127.0.0.1:8114/postgres"
        && redis != null
        && redis.checkUrl == "http://127.0.0.1:8114/redis";
    }
    {
      # Without the bridge the tiles are probed by nothing: checkUrl must be
      # null and the tiles must not fall back to an href either.
      name = "dashboard-tiles-unprobed-when-disabled";
      msg =
        "the PostgreSQL and Redis tiles must carry no checkUrl (and no"
        + " href) while the bridge is disabled (got"
        + " PostgreSQL: ${tileCheckUrl "PostgreSQL" dashboardDisabled},"
        + " Redis: ${tileCheckUrl "Redis" dashboardDisabled})";
      ok =
        let
          pg = papTile "PostgreSQL" dashboardDisabled;
          redis = papTile "Redis" dashboardDisabled;
        in
        pg != null
        && pg.checkUrl == null
        && pg.href == null
        && redis != null
        && redis.checkUrl == null
        && redis.href == null;
    }
    {
      name = "gatus-redis-tcp-fallback-when-disabled";
      msg =
        "the Gatus TCP fallback on the Redis port must exist while the"
        + " bridge is disabled, and PostgreSQL must have no endpoint then"
        + " (Redis tcp endpoint: ${
           if endpointByUrl "tcp://127.0.0.1:6379" dashboardDisabled != null then "present" else "missing"
         })";
      ok =
        let
          fallback = endpointByUrl "tcp://127.0.0.1:6379" dashboardDisabled;
        in
        fallback != null
        && fallback.name == "Redis"
        && fallback.group == "Infrastructure"
        && fallback.conditions == [ "[CONNECTED] == true" ]
        && endpointNamed "PostgreSQL" dashboardDisabled == null;
    }
    {
      name = "gatus-fallback-gone-bridge-routes-when-enabled";
      msg =
        "with the bridge enabled the TCP fallback must be gone and the"
        + " registry checks must own both routes on 127.0.0.1:8114 (Redis"
        + " endpoint url: ${
           let
             r = endpointNamed "Redis" dashboardEnabled;
           in
           if r == null then "no Redis endpoint" else toString (r.url or "no attr")
         })";
      ok =
        let
          redis = endpointNamed "Redis" dashboardEnabled;
          pg = endpointNamed "PostgreSQL" dashboardEnabled;
        in
        endpointByUrl "tcp://127.0.0.1:6379" dashboardEnabled == null
        && redis != null
        && redis.url == "http://127.0.0.1:8114/redis"
        && pg != null
        && pg.url == "http://127.0.0.1:8114/postgres";
    }
  ];

  failed = builtins.filter (c: !c.ok) cases;
  okLines = lib.concatStringsSep "\n" (map (c: "OK   ${c.name}") cases) + "\n";
  report =
    "infra-health eval test FAILED: ${toString (builtins.length failed)} of"
    + " ${toString (builtins.length cases)} cases\n"
    + lib.concatMapStrings (c: "FAIL ${c.name}: ${c.msg}\n") failed;
in
if failed == [ ] then
  pkgs.runCommand "infra-health-eval-test"
    {
      inherit okLines;
      passAsFile = [ "okLines" ];
    }
    ''
      cat "$okLinesPath"
      echo "infra-health eval test: all ${toString (builtins.length cases)} cases OK"
      touch $out
    ''
else
  pkgs.runCommand "infra-health-eval-test"
    {
      inherit report;
      passAsFile = [ "report" ];
    }
    ''
      cat "$reportPath"
      exit 1
    ''
