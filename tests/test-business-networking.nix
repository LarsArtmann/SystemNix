# Pure-eval test for services.business-networking (modules/nixos/services/
# business-networking.nix, the bn web dashboard).
# No VM boot: assertions over the resolved config of minimal hosts built
# with lib.nixosSystem, loaded with the real consumer modules the way
# tests/test-integration.nix does it. The real start of the service, the
# path unit and the try-restart are tests/test-business-networking-vm.nix.
#
#   1. The unit: `bn web` on loopback on its registry port, reading the two
#      CSV files of the checkout, as the primary user under a read-only
#      home and system, with neither --token nor --allow-lan, the tree's
#      restart policy, its start limit and a failure route.
#   2. The refresh pair: a path unit on the two files and a root oneshot
#      that try-restarts the dashboard; both gone with refreshOnChange off.
#   3. The registry fan-out: the protected vHost with forward-auth in front
#      of the proxy, the local name, the two page checks by name and
#      URL, the dashboard tile and its icon in the rendered services.json,
#      the liveness metric row and the catalog entry.
#   4. Disabled: no unit, no vHost.
{
  pkgs,
  inputs,
  system,
}:
let
  lib = inputs.nixpkgs.lib;
  shared = import ./shared.nix lib;
  mod = shared.mod inputs;
  inherit (shared)
    baseStubs
    portStubs
    siblingEnableStubs
    ;
  inherit ((import ../lib/default.nix lib)) ports;

  bn =
    (import ../modules/nixos/services/business-networking.nix { inherit inputs; })
    .flake.nixosModules.business-networking;

  baseModules = [
    { system.stateVersion = "26.11"; }
    inputs.sops-nix.nixosModules.sops
    (mod "catalog.nix" "catalog")
    (mod "caddy.nix" "caddy")
    (mod "gatus-config.nix" "gatus-config")
    (mod "papdashboard.nix" "papdashboard")
    (mod "system-health.nix" "system-health")
    (mod "pocket-id.nix" "pocket-id")
    (mod "integration.nix" "integration")
    { options = lib.recursiveUpdate (lib.recursiveUpdate baseStubs portStubs) siblingEnableStubs; }
    { options.users.primaryUser = lib.mkOption { type = lib.types.str; }; }
    {
      users.primaryUser = "alice";
      networking.domain = "home.lan";
      services.caddy.enable = true;
      services.gatus-config.enable = true;
      services.system-health.enable = true;
      # Options the enabled consumer modules force (caddy TLS cert paths,
      # gatus env template); content is irrelevant in an eval-only test.
      sops.secrets.dnsblockd_server_cert.sopsFile = ./fixtures/sops-fixture.yaml;
      sops.secrets.dnsblockd_server_key.sopsFile = ./fixtures/sops-fixture.yaml;
      sops.templates."gatus-env".content = "";
    }
    bn
  ];
  evalConfig =
    extra:
    (lib.nixosSystem {
      inherit system;
      modules = baseModules ++ extra;
    }).config;

  enabled = evalConfig [ { services.business-networking.enable = true; } ];
  noRefresh = evalConfig [
    {
      services.business-networking.enable = true;
      services.business-networking.refreshOnChange = false;
    }
  ];
  disabled = evalConfig [ ];

  cfg = enabled.services.business-networking;
  unit = enabled.systemd.services.business-networking;
  svc = unit.serviceConfig;
  dataDir = "/home/alice/projects/business-networking";
  package = inputs.business-networking.packages.${system}.default;

  findCheck = c: name: lib.findFirst (e: e.name == name) null c.services.gatus-config.extraEndpoints;
  dashboardCheck = findCheck enabled "bn dashboard";
  prospectsCheck = findCheck enabled "bn prospects";
  tile = lib.findFirst (t: t.name == "bn") null enabled.services.papdashboard.extraTiles;
  vhost = enabled.services.caddy.virtualHosts."bn.home.lan".extraConfig;
  inherit (import ../platforms/common/dns-local.nix) localSubdomains;

  checks = {
    # 1. The unit
    enabled = cfg.enable;
    package-is-the-inputs = cfg.package == package;
    port = cfg.port == ports.business-networking;
    # The unit names the checkout and no file: bn's bare defaults are an
    # empty table when they are missing, a path that is passed and missing
    # is a hard error (checks.business-networking-cli proves both on the
    # binary). tests/test-business-networking-vm.nix runs the real start.
    exec-start =
      toString svc.ExecStart == lib.escapeShellArgs [
        (lib.getExe package)
        "web"
        "--addr"
        "127.0.0.1:${toString ports.business-networking}"
      ];
    names-no-csv-path =
      !lib.hasInfix "--contacts" (toString svc.ExecStart)
      && !lib.hasInfix "--prospects" (toString svc.ExecStart);
    listens-on-loopback = lib.hasInfix "127.0.0.1:${toString ports.business-networking}" (
      toString svc.ExecStart
    );
    # No access token on the listener: the proxy in front signs users in.
    bare-listener = !lib.hasInfix "--token" (toString svc.ExecStart);
    loopback-only-flag = !lib.hasInfix "--allow-lan" (toString svc.ExecStart);
    no-browser-flag = !lib.hasInfix "--open" (toString svc.ExecStart);
    runs-as-the-primary-user = svc.User == "alice" && svc.Group == "users";
    working-directory = svc.WorkingDirectory == dataDir;
    read-only-home = svc.ProtectHome == "read-only";
    read-only-system = svc.ProtectSystem == "strict";
    restarts = svc.Restart == "always";
    start-limit = unit.startLimitBurst == 5 && unit.startLimitIntervalSec == 300;
    failure-route = lib.length unit.onFailure > 0;
    memory-cap = svc.MemoryMax == "256M";
    wanted-at-boot = unit.wantedBy == [ "multi-user.target" ];

    # 2. The refresh pair
    path-watches-both-files =
      enabled.systemd.paths.business-networking-refresh.pathConfig.PathModified == [
        "${dataDir}/contacts.csv"
        "${dataDir}/prospects.csv"
      ];
    path-triggers-the-refresh =
      enabled.systemd.paths.business-networking-refresh.pathConfig.Unit
      == "business-networking-refresh.service";
    path-wanted-at-boot =
      enabled.systemd.paths.business-networking-refresh.wantedBy == [ "multi-user.target" ];
    refresh-try-restarts = lib.hasInfix " try-restart business-networking.service" (
      toString enabled.systemd.services.business-networking-refresh.serviceConfig.ExecStart
    );
    refresh-is-a-oneshot-that-never-restarts =
      enabled.systemd.services.business-networking-refresh.serviceConfig.Type == "oneshot"
      && enabled.systemd.services.business-networking-refresh.serviceConfig.Restart == "no";
    refresh-runs-as-root = !(enabled.systemd.services.business-networking-refresh.serviceConfig ? User);
    no-refresh-when-off =
      !noRefresh.systemd.services ? business-networking-refresh
      && !noRefresh.systemd.paths ? business-networking-refresh;
    no-refresh-leaves-the-dashboard = noRefresh.systemd.services ? business-networking;

    # 3. The registry fan-out
    entry = enabled.services.integration.business-networking.enable;
    entry-subdomain = enabled.services.integration.business-networking.subdomain == "bn";
    entry-port = enabled.services.integration.business-networking.port == ports.business-networking;
    entry-protected = enabled.services.integration.business-networking.vHost.layer == "protected";
    local-name = lib.elem "bn" localSubdomains;
    vhost-exists = enabled.services.caddy.virtualHosts ? "bn.home.lan";
    vhost-has-forward-auth = lib.hasInfix "forward_auth" vhost;
    vhost-proxies-the-port = lib.hasInfix "reverse_proxy localhost:${toString ports.business-networking}" vhost;
    gatus-dashboard-check = dashboardCheck != null;
    gatus-dashboard-url =
      dashboardCheck.url == "http://127.0.0.1:${toString ports.business-networking}/";
    gatus-dashboard-conditions =
      dashboardCheck.conditions == [
        "[STATUS] == 200"
        "[BODY] == pat(*<title>Dashboard *)"
        "[BODY] == pat(*bn</title>*)"
      ];
    gatus-dashboard-alert =
      (lib.head dashboardCheck.alerts).description
      == "bn dashboard down: bn.home.lan no longer renders its dashboard page. Check: systemctl status business-networking, journalctl -u business-networking -n 50.";
    gatus-prospects-check =
      prospectsCheck.url == "http://127.0.0.1:${toString ports.business-networking}/prospects";
    gatus-rides-the-pipeline = builtins.any (
      e: e.name == "bn dashboard"
    ) enabled.services.gatus.settings.endpoints;
    tile-present = tile != null;
    tile-group = tile.group == "Career & CRM";
    tile-href = tile.href == "https://bn.home.lan";
    tile-icon = tile.icon == "linkedin.png";
    monitored = builtins.elem "business-networking" enabled.services.system-health.extraMonitoredServices;
    catalog-subdomain = enabled.services.catalog.business-networking.subdomain == "bn";
    catalog-port = enabled.services.catalog.business-networking.port == ports.business-networking;

    # 4. Disabled
    disabled-no-unit = !disabled.systemd.services ? business-networking;
    disabled-no-vhost = !disabled.services.caddy.virtualHosts ? "bn.home.lan";
    disabled-no-check = findCheck disabled "bn dashboard" == null;

    # The integration and caddy assertions are the fan-out's own contract.
    no-failing-assertions =
      builtins.filter (
        a:
        !a.assertion && (lib.hasPrefix "integration:" a.message || lib.hasPrefix "caddy-config:" a.message)
      ) enabled.assertions == [ ];
  };

  failed = lib.filterAttrs (_: v: !v) checks;

  # The rendered dashboard config is a real derivation: prove the tile
  # lands in the services.json PapDashboard serves (the test-integration
  # pattern: the package is a cheap stub, the module stays untouched).
  json =
    (evalConfig [
      {
        services.business-networking.enable = true;
        services.papdashboard.enable = true;
        services.papdashboard.package = pkgs.hello;
        sops.templates."papdashboard-env".content = "";
      }
    ]).environment.etc."papdashboard/services.json".source;
in
if failed != { } then
  pkgs.runCommand "business-networking-test" { } ''
    echo "services.business-networking FAILED checks: ${toString (builtins.attrNames failed)}"
    exit 1
  ''
else
  pkgs.runCommand "business-networking-test" { inherit json; } ''
    fail() { echo "FAIL: $*" >&2; exit 1; }
    grep -q '"name": "bn"' "$json" || fail "the bn tile is missing from the rendered services.json"
    grep -q '"name": "Career & CRM"' "$json" || fail "the Career & CRM group is missing from the rendered services.json"
    grep -q '"icon": "linkedin.png"' "$json" || fail "the bn tile icon is missing from the rendered services.json"
    touch "$out"
  ''
