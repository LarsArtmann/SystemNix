# Pure-eval test for services.stargazer-log (modules/nixos/services/
# stargazer-log.nix, the GitHub stars log of the fleet's public
# repositories). No VM boot here: assertions over the resolved config of
# minimal hosts built with lib.nixosSystem, loaded with the real consumer
# modules the way tests/test-integration.nix does it. The launcher is RUN
# in the derivation with three credential files. The real start of the unit
# under its sandbox is tests/test-stargazer-log-vm.nix.
#
#   1. The unit: `stargazer-log serve` behind the token launcher, on
#      loopback on its registry port, a dynamic user with no directory, the
#      token as a credential, Type=notify with the watchdog the app pings,
#      a read-only system, an inaccessible home, the tree's restart policy,
#      its start limit and a failure route; no credential with tokenFile
#      null.
#   2. The launcher: a real-shaped token is exported trimmed, a placeholder,
#      an empty file and a missing file export nothing.
#   3. The registry fan-out: the protected vHost with forward-auth in front
#      of the proxy, the local name, the liveness and the census check by
#      name and URL, the dashboard tile with the package's own mark and its
#      liveness probe in the rendered services.json, the liveness metric
#      row and the catalog entry.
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

  stargazer =
    (import ../modules/nixos/services/stargazer-log.nix { inherit inputs; })
    .flake.nixosModules.stargazer-log;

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
    { options.users.primaryUser = lib.mkOption { type = lib.types.str; }; }
    { options = lib.recursiveUpdate (lib.recursiveUpdate baseStubs portStubs) siblingEnableStubs; }
    {
      users.primaryUser = "alice";
      networking.domain = "home.lan";
      services.caddy.enable = true;
      services.gatus-config.enable = true;
      services.system-health.enable = true;
      # The token secret the module's tokenFile default names (declared by
      # the sops module on a real host; a fixture file here).
      sops.secrets.stargazer_log_github_token = {
        sopsFile = ./fixtures/sops-fixture.yaml;
        key = "github_token";
      };
      # Options the enabled consumer modules force (caddy TLS cert paths,
      # gatus env template); content is irrelevant in an eval-only test.
      sops.secrets.dnsblockd_server_cert.sopsFile = ./fixtures/sops-fixture.yaml;
      sops.secrets.dnsblockd_server_key.sopsFile = ./fixtures/sops-fixture.yaml;
      sops.templates."gatus-env".content = "";
    }
    stargazer
  ];
  evalConfig =
    extra:
    (lib.nixosSystem {
      inherit system;
      modules = baseModules ++ extra;
    }).config;

  enabled = evalConfig [ { services.stargazer-log.enable = true; } ];
  noToken = evalConfig [
    {
      services.stargazer-log.enable = true;
      services.stargazer-log.tokenFile = null;
    }
  ];
  disabled = evalConfig [ ];

  cfg = enabled.services.stargazer-log;
  unit = enabled.systemd.services.stargazer-log;
  svc = unit.serviceConfig;
  package = inputs.stargazer-log.packages.${system}.default;
  execStart = toString svc.ExecStart;
  secretPath = "/run/secrets/stargazer_log_github_token";

  findCheck = c: name: lib.findFirst (e: e.name == name) null c.services.gatus-config.extraEndpoints;
  livenessCheck = findCheck enabled "stargazer-log";
  censusReason = "the GitHub token is a placeholder until the owner mints a fine-grained PAT";
  censusName = "stargazer-log census (KNOWN-RED: ${censusReason})";
  censusCheck = findCheck enabled censusName;
  tile = lib.findFirst (t: t.name == "stargazer-log") null enabled.services.papdashboard.extraTiles;
  vhost = enabled.services.caddy.virtualHosts."stargazer-log.home.lan".extraConfig;
  inherit (import ../platforms/common/dns-local.nix) localSubdomains;

  checks = {
    # 1. The unit
    enabled = cfg.enable;
    package-is-the-inputs = cfg.package == package;
    port = cfg.port == ports.stargazer-log;
    exec-start-is-the-launcher-then-serve =
      builtins.match "[^ ]*/bin/stargazer-log-launcher .*" execStart != null;
    exec-start-ends-with-the-service = lib.hasSuffix "${lib.getExe package} serve" execStart;
    serve-subcommand = lib.hasInfix " serve" execStart && !lib.hasInfix "doctor" execStart;
    addr-on-loopback = lib.elem "APP_ADDR=127.0.0.1:${toString ports.stargazer-log}" svc.Environment;
    not-upstreams-default-port = !lib.elem "APP_ADDR=:8080" svc.Environment;
    security-posture = lib.elem "APPKIT_SECURITY=standard" svc.Environment;
    ttl-env = lib.elem "APP_STARS_TTL=10m" svc.Environment;
    notifies = svc.Type == "notify";
    watchdog = svc.WatchdogSec == "30s";
    dynamic-user = svc.DynamicUser == true && !(svc ? User) && !(svc ? Group);
    no-directory = !(svc ? StateDirectory) && !(svc ? CacheDirectory) && !(svc ? LogsDirectory);
    credential = svc.LoadCredential == [ "github_token:${secretPath}" ];
    token-file-default = cfg.tokenFile == secretPath;
    no-credential-without-a-file =
      !(noToken.systemd.services.stargazer-log.serviceConfig ? LoadCredential)
      || noToken.systemd.services.stargazer-log.serviceConfig.LoadCredential == [ ];
    read-only-system = svc.ProtectSystem == "strict";
    home-inaccessible = svc.ProtectHome == true;
    private-tmp = svc.PrivateTmp == true;
    restarts = svc.Restart == "always";
    start-limit = unit.startLimitBurst == 5 && unit.startLimitIntervalSec == 300;
    failure-route = lib.length unit.onFailure > 0;
    memory-cap = svc.MemoryMax == "256M";
    memory-high-below-the-cap =
      svc.MemoryHigh != null && svc.MemoryHigh != "infinity" && svc.MemoryHigh != svc.MemoryMax;
    wanted-at-boot = unit.wantedBy == [ "multi-user.target" ];
    waits-for-the-network =
      lib.elem "network-online.target" unit.after && lib.elem "network-online.target" unit.wants;

    # 2. The registry fan-out
    entry = enabled.services.integration.stargazer-log.enable;
    # The bare unit name: the registry keys systemd.services, the otel
    # shapes and system-health by it (a ".service" suffix names no unit).
    entry-unit = enabled.services.integration.stargazer-log.unit == "stargazer-log";
    entry-names-no-bogus-unit = !enabled.systemd.services ? "stargazer-log.service";
    entry-subdomain = enabled.services.integration.stargazer-log.subdomain == "stargazer-log";
    entry-port = enabled.services.integration.stargazer-log.port == ports.stargazer-log;
    entry-protected = enabled.services.integration.stargazer-log.vHost.layer == "protected";
    local-name = lib.elem "stargazer-log" localSubdomains;
    vhost-exists = enabled.services.caddy.virtualHosts ? "stargazer-log.home.lan";
    vhost-has-forward-auth = lib.hasInfix "forward_auth" vhost;
    vhost-proxies-the-port = lib.hasInfix "reverse_proxy localhost:${toString ports.stargazer-log}" vhost;
    gatus-liveness-check = livenessCheck != null;
    gatus-liveness-url =
      livenessCheck.url == "http://127.0.0.1:${toString ports.stargazer-log}/healthz";
    gatus-liveness-conditions =
      livenessCheck.conditions == [
        "[STATUS] == 200"
        "[BODY] == pat(*\"status\":\"pass\"*)"
      ];
    # Liveness never touches the sweep: a health path, no census path.
    gatus-liveness-cheap =
      lib.hasSuffix "/healthz" livenessCheck.url && !lib.hasInfix "/api/stars" livenessCheck.url;
    gatus-census-check = censusCheck != null;
    gatus-census-url = censusCheck.url == "http://127.0.0.1:${toString ports.stargazer-log}/api/stars";
    gatus-census-conditions =
      censusCheck.conditions == [
        "[STATUS] == 200"
        "[BODY] == pat(*\"owner\":\"LarsArtmann\"*)"
      ];
    gatus-census-outwaits-the-server = censusCheck.client.timeout == "45s";
    # KNOWN-RED until the owner sets the token: a check that fails on
    # purpose carries the reason in its name and the gatus tag (the marker
    # the chronic-red escalation reads) and pages nobody. The day it first
    # reads green the reason is stale: drop knownRed, give the check its
    # alert back.
    gatus-census-known-red-named = lib.hasPrefix "stargazer-log census (KNOWN-RED: " censusCheck.name;
    gatus-census-known-red-tag = censusCheck.tags == [ "known-red" ];
    gatus-census-pages-nobody = censusCheck.alerts == [ ];
    gatus-rides-the-pipeline =
      builtins.all (name: builtins.any (e: e.name == name) enabled.services.gatus.settings.endpoints)
        [
          "stargazer-log"
          censusName
        ];
    tile-present = tile != null;
    tile-group = tile.group == "Development";
    tile-href = tile.href == "https://stargazer-log.home.lan";
    tile-icon = tile.icon == "stargazer-log.svg";
    # The package's own mark rides into the icon pack under the tile's icon
    # name (the registry's iconFile fan-out).
    tile-mark-is-the-package-s = lib.hasSuffix "/mark.svg" (
      toString enabled.services.papdashboard.extraIcons."stargazer-log.svg"
    );
    # The tile probes liveness, never the page (a page probe sweeps GitHub).
    tile-probes-liveness = tile.checkUrl == "http://127.0.0.1:${toString ports.stargazer-log}/healthz";
    monitored = builtins.elem "stargazer-log" enabled.services.system-health.extraMonitoredServices;
    catalog-subdomain = enabled.services.catalog.stargazer-log.subdomain == "stargazer-log";
    catalog-port = enabled.services.catalog.stargazer-log.port == ports.stargazer-log;
    catalog-health = enabled.services.catalog.stargazer-log.healthPath == "/healthz";

    # 4. Disabled
    disabled-no-unit = !disabled.systemd.services ? stargazer-log;
    disabled-no-vhost = !disabled.services.caddy.virtualHosts ? "stargazer-log.home.lan";
    disabled-no-check = findCheck disabled "stargazer-log" == null;

    # The integration and caddy assertions are the fan-out's own contract.
    no-failing-assertions =
      builtins.filter (
        a:
        !a.assertion && (lib.hasPrefix "integration:" a.message || lib.hasPrefix "caddy-config:" a.message)
      ) enabled.assertions == [ ];
  };

  failed = lib.filterAttrs (_: v: !v) checks;

  # The rendered dashboard config is a real derivation: prove the tile
  # lands in the services.json PapDashboard serves, and RUN the launcher.
  json =
    (evalConfig [
      {
        services.stargazer-log.enable = true;
        services.papdashboard.enable = true;
        services.papdashboard.package = pkgs.hello;
        sops.templates."papdashboard-env".content = "";
      }
    ]).environment.etc."papdashboard/services.json".source;
in
if failed != { } then
  pkgs.runCommand "stargazer-log-test" { } ''
    echo "services.stargazer-log FAILED checks: ${toString (builtins.attrNames failed)}"
    echo "monitored by system-health: ${toString enabled.services.system-health.extraMonitoredServices}"
    exit 1
  ''
else
  pkgs.runCommand "stargazer-log-test"
    {
      inherit json;
      bash = "${pkgs.bash}/bin/bash";
      # The whole ExecStart line: its context carries both store paths.
      execStart = lib.elemAt (lib.toList svc.ExecStart) 0;
      service = "${lib.getExe package} serve";
    }
    ''
      fail() { echo "FAIL: $*" >&2; exit 1; }
      grep -q '"name": "stargazer-log"' "$json" || fail "the stargazer-log tile is missing from the rendered services.json"
      grep -q '"name": "Development"' "$json" || fail "the Development group is missing from the rendered services.json"
      grep -q '"icon": "stargazer-log.svg"' "$json" || fail "the stargazer-log tile icon is missing from the rendered services.json"

      # The launcher: the first word of ExecStart, run against a bash that
      # prints what it was handed.
      launcher=''${execStart%% *}
      args="''${execStart#* }"
      [ -x "$launcher" ] || fail "the launcher is not executable: $launcher"
      [ "$args" = "$service" ] || fail "the launcher runs '$args', not '$service'"
      handed='printf "[%s]" "''${GITHUB_TOKEN-}"'
      work="$(mktemp -d)"
      run() {
        CREDENTIALS_DIRECTORY="$1" "$launcher" "$bash" -c "$handed" 2>>"$work/launcher.log" || {
          cat "$work/launcher.log" >&2
          fail "the launcher did not run"
        }
      }

      # A token shape is derived here, never written into the tree.
      hex="$(head -c 18 /dev/urandom | od -An -tx1 | tr -d ' \n')"
      mkdir "$work/real" "$work/fine" "$work/placeholder" "$work/empty"
      printf 'ghp_%s\n' "$hex" >"$work/real/github_token"
      printf 'github_pat_%s\r\n' "$hex" >"$work/fine/github_token"
      printf 'PLACEHOLDER\n' >"$work/placeholder/github_token"
      : >"$work/empty/github_token"

      got="$(run "$work/real")"
      [ "$got" = "[ghp_$hex]" ] || fail "a classic token with a line feed is not exported trimmed: $got"
      got="$(run "$work/fine")"
      [ "$got" = "[github_pat_$hex]" ] || fail "a fine-grained token with CRLF is not exported trimmed: $got"
      got="$(run "$work/placeholder")"
      [ "$got" = "[]" ] || fail "a placeholder is exported: $got"
      grep -q "holds no GitHub token" "$work/launcher.log" || fail "the placeholder run says nothing in the journal"
      got="$(run "$work/empty")"
      [ "$got" = "[]" ] || fail "an empty file is exported: $got"
      got="$(run "$work/missing")"
      [ "$got" = "[]" ] || fail "a missing credential directory is exported: $got"
      touch "$out"
    ''
