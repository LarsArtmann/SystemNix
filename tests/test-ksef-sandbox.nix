# The resolved shape of services.ksef-sandbox on a minimal host: the unit,
# the registry fan-out (a monitored-only tile: no subdomain, no vHost, no
# name in local DNS), the two body patterns of its checks through the pinned
# gatus's own matcher, beside the YAML layer, and the module's own assertions
# tripped once each. A VM runs the real binary: tests/test-ksef-sandbox-vm.nix.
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
  module =
    (import ../modules/nixos/services/ksef-sandbox.nix { inherit inputs; })
    .flake.nixosModules.ksef-sandbox;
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
      users.users.alice = {
        isNormalUser = true;
        uid = 1000;
      };
      networking.domain = "home.lan";
      services.caddy.enable = true;
      services.gatus-config.enable = true;
      services.system-health.enable = true;
      sops.secrets.dnsblockd_server_cert.sopsFile = ./fixtures/sops-fixture.yaml;
      sops.secrets.dnsblockd_server_key.sopsFile = ./fixtures/sops-fixture.yaml;
      sops.templates."gatus-env".content = "";
    }
    module
  ];
  evalConfig =
    extra:
    (lib.nixosSystem {
      inherit system;
      modules = baseModules ++ extra;
    }).config;
  unit = "ksef-sandbox";
  serviceUnit = "${unit}.service";
  on = [
    { services.${unit}.enable = true; }
  ];
  enabled = evalConfig on;
  disabled = evalConfig [ ];
  noFilter = evalConfig (
    on
    ++ [
      { systemd.services.${unit}.serviceConfig.IPAddressDeny = lib.mkForce [ ]; }
    ]
  );
  noDemoMode = evalConfig (
    on
    ++ [
      {
        systemd.services.${unit}.serviceConfig.ExecStart = lib.mkForce "${
          lib.getExe inputs.ksef-sandbox.packages.${system}.default
        } serve";
      }
    ]
  );
  stopFails = evalConfig (
    on
    ++ [
      { systemd.services.${unit}.serviceConfig.SuccessExitStatus = lib.mkForce [ ]; }
    ]
  );
  noState = evalConfig (
    on
    ++ [
      { systemd.services.${unit}.serviceConfig.StateDirectory = lib.mkForce [ ]; }
    ]
  );
  cfg = enabled.services.${unit};
  svc = enabled.systemd.services.${unit}.serviceConfig;
  package = inputs.ksef-sandbox.packages.${system}.default;
  port = toString ports.${unit};
  healthUrl = "http://127.0.0.1:${port}/healthz";
  stateDir = "/var/lib/${unit}";
  storePath = "${stateDir}/state.json";
  findCheck = c: name: lib.findFirst (e: e.name == name) null c.services.gatus-config.extraEndpoints;
  liveness = findCheck enabled unit;
  challenge = findCheck enabled "${unit} auth challenge";
  tile = lib.findFirst (t: t.icon == "${unit}.svg") null enabled.services.papdashboard.extraTiles;
  entry = enabled.services.integration.${unit};
  inherit (import ../platforms/common/dns-local.nix) localSubdomains;
  tripped = c: prefix: lib.any (a: !a.assertion && lib.hasPrefix prefix a.message) c.assertions;
  failing = c: builtins.filter (a: !a.assertion) c.assertions;
  clean-failing = builtins.length (failing enabled);
  gatusYaml = (pkgs.formats.yaml { }).generate "gatus.yaml" enabled.services.gatus.settings;
  conditionsHold = shared.gatusConditionsHold pkgs unit {
    ${unit} = liveness.conditions;
    "${unit} auth challenge" = challenge.conditions;
  } gatusYaml;
  patOf = cond: lib.removeSuffix ")" (lib.removePrefix "[BODY] == pat(" cond);
  # The bodies follow the emulator's own encoder: a Go map, so its keys
  # sorted, read from internal/ksef/emulator/routes.go at fe338df
  # (handleEmulatorHealth, handleChallenge).
  healthBody = ''{"activeSessions":0,"emulatedRoutes":["POST /v2/auth/challenge"],"schema":"KSeF v2 (gobl.ksef-compatible)","service":"ksef-sandbox v2 emulator","status":"ready","storedInvoices":0,"timestamp":"2027-01-01T00:00:00Z"}'';
  challengeBody = ''{"challenge":"a1b2c3d4e5f6","timestamp":"2027-01-01T00:00:00Z"}'';
  patternCases = [
    {
      name = "health: ready";
      pattern = patOf (lib.elemAt liveness.conditions 1);
      body = healthBody;
      want = true;
    }
    {
      name = "health: a gateway page";
      pattern = patOf (lib.elemAt liveness.conditions 1);
      body = "<html><body>502 Bad Gateway</body></html>";
      want = false;
    }
    {
      name = "health: another service on the port";
      pattern = patOf (lib.elemAt liveness.conditions 1);
      body = ''{"service":"something-else","status":"ready"}'';
      want = false;
    }
    {
      name = "health: not ready";
      pattern = patOf (lib.elemAt liveness.conditions 2);
      body = ''{"service":"ksef-sandbox v2 emulator","status":"starting"}'';
      want = false;
    }
    {
      name = "challenge: a challenge";
      pattern = patOf (lib.elemAt challenge.conditions 1);
      body = challengeBody;
      want = true;
    }
    {
      name = "challenge: an error body";
      pattern = patOf (lib.elemAt challenge.conditions 1);
      body = ''{"error":"unauthorized"}'';
      want = false;
    }
  ];
  patternCheck = shared.gatusPatternCheck pkgs unit patternCases;
  checks = {
    enabled = cfg.enable;
    disabled-leaves-nothing =
      !disabled.services.${unit}.enable
      && !(disabled.systemd.services ? ${serviceUnit})
      && !(disabled.services.caddy.virtualHosts ? "${unit}.home.lan");
    package-is-the-inputs = cfg.package == package;
    port = cfg.port == ports.${unit};

    # The unit.
    start-contract-is-exec = svc.Type == "exec";
    start-contract-has-its-budget = svc.TimeoutStartSec == "90s";
    start-contract-polls-health = lib.any (l: lib.hasInfix healthUrl l) (lib.toList svc.ExecStartPost);
    runs-as-its-user = svc.User == unit && svc.Group == unit;
    state-directory = lib.toList svc.StateDirectory == [ unit ] && svc.StateDirectoryMode == "0700";
    works-in-its-state = svc.WorkingDirectory == stateDir;
    filter =
      lib.toList svc.IPAddressAllow == [ "localhost" ] && lib.toList svc.IPAddressDeny == [ "any" ];
    memory-max = svc.MemoryMax == "256M";
    # A stop ends with status 1 in this binary: it must not count as a
    # failure (OnFailure, an activation's exit code).
    a-stop-is-not-a-failure = lib.toList svc.SuccessExitStatus == [ 1 ];
    restarts-on-the-package = lib.elem package (
      lib.toList enabled.systemd.services.${unit}.restartTriggers
    );
    restarts-are-far-apart =
      enabled.systemd.services.${unit}.startLimitBurst == 5
      && enabled.systemd.services.${unit}.startLimitIntervalSec == 300;
    no-backup-unit =
      !(enabled.systemd.services ? "${unit}-backup") && !(enabled.systemd.timers ? "${unit}-backup");
    no-secret =
      builtins.attrNames (lib.filterAttrs (n: _: lib.hasPrefix unit n) enabled.sops.secrets) == [ ];
    no-template =
      builtins.attrNames (lib.filterAttrs (n: _: lib.hasPrefix unit n) enabled.sops.templates) == [ ];
    command =
      (lib.toList svc.ExecStart)
      == [ "${lib.getExe package} serve --mode ksef-demo --port ${port} --store ${storePath}" ];

    # The registry fan-out: a monitored-only tile.
    liveness-check =
      liveness.url == healthUrl && liveness.interval == "60s" && liveness.group == "Finance";
    liveness-conditions =
      liveness.conditions == [
        "[STATUS] == 200"
        "[BODY] == pat(*\"service\":\"ksef-sandbox v2 emulator\"*)"
        "[BODY] == pat(*\"status\":\"ready\"*)"
      ];
    challenge-check =
      challenge.url == "http://127.0.0.1:${port}/v2/auth/challenge"
      && challenge.method == "POST"
      && challenge.interval == "5m"
      && challenge.group == "Finance";
    challenge-conditions =
      challenge.conditions == [
        "[STATUS] == 200"
        "[BODY] == pat(*\"challenge\":\"*)"
      ];
    gatus-five-conditions = builtins.length (liveness.conditions ++ challenge.conditions) == 5;
    tile-is-monitored-only =
      tile != null && tile.name == "KSeF Sandbox" && tile.group == "Finance" && tile.href == null;
    tile-icon-ships = enabled.services.papdashboard.extraIcons ? "${unit}.svg";
    tile-probes-health = tile != null && tile.checkUrl == healthUrl;
    no-vhost = !(enabled.services.caddy.virtualHosts ? "${unit}.home.lan");
    entry =
      entry.port == ports.${unit}
      && entry.monitored
      && entry.subdomain == null
      && entry.vHost.layer == "none";
    not-a-local-name = !(lib.elem unit localSubdomains);

    # The module's own assertions, one at a time.
    no-filter-trips-it = tripped noFilter "services.${unit}: the unit must keep IPAddressAllow";
    no-filter-costs-one-more = builtins.length (failing noFilter) == clean-failing + 1;
    no-demo-mode-trips-it = tripped noDemoMode "services.${unit}: ExecStart must pass serve --mode ksef-demo";
    no-demo-mode-costs-one-more = builtins.length (failing noDemoMode) == clean-failing + 1;
    no-state-trips-it = tripped noState "services.${unit}: the unit must run as ${unit} with StateDirectory";
    no-state-costs-one-more = builtins.length (failing noState) == clean-failing + 1;
    stop-fails-trips-it = tripped stopFails "services.${unit}: SuccessExitStatus must hold 1";
    stop-fails-costs-one-more = builtins.length (failing stopFails) == clean-failing + 1;
  };
  failed = lib.filterAttrs (_: v: !v) checks;
in
if failed != { } then
  pkgs.runCommand "ksef-sandbox-test" { } ''
    echo "services.${unit} FAILED checks: ${toString (builtins.attrNames failed)}"
    exit 1
  ''
else
  pkgs.runCommand "ksef-sandbox-test"
    {
      # Inputs, not files the script reads: building these builds the two
      # gatus legs, and their failure is this check's.
      patterns = patternCheck;
      conditions = conditionsHold;
    }
    ''
      fail() { echo "FAIL: $*" >&2; exit 1; }
      test -n "${challenge.url}" || fail "the challenge check names no url"
      touch "$out"
    ''
