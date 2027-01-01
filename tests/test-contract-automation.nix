# The resolved shape of services.contract-automation on a minimal host, the
# module's own assertions tripped once each, and the two body patterns of its
# checks through the pinned gatus's own matcher, beside the YAML layer. A VM
# runs the real binary: tests/test-contract-automation-vm.nix.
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
    (import ../modules/nixos/services/contract-automation.nix { inherit inputs; })
    .flake.nixosModules.contract-automation;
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
  unit = "contract-automation";
  serviceUnit = "${unit}.service";
  on = [
    {
      services.contract-automation.enable = true;
      # The module asserts it: the rule that keeps the port to loopback is
      # the firewall's.
      networking.firewall.enable = true;
    }
  ];
  enabled = evalConfig on;
  disabled = evalConfig [ ];
  noFirewall = evalConfig [
    {
      services.contract-automation.enable = true;
      networking.firewall.enable = lib.mkForce false;
    }
  ];
  ruleGone = evalConfig (
    on
    ++ [
      { networking.firewall.extraCommands = lib.mkForce ""; }
    ]
  );
  notDynamic = evalConfig (
    on
    ++ [
      { systemd.services.${unit}.serviceConfig.DynamicUser = lib.mkForce false; }
    ]
  );
  noConfigFlag = evalConfig (
    on
    ++ [
      {
        systemd.services.${unit}.serviceConfig.ExecStart = lib.mkForce (
          lib.getExe inputs.german-business-contract-automation.packages.${system}.default
        );
      }
    ]
  );
  # typst off the unit's path: the unit starts healthy and every PDF is a
  # 503 (the `Path` key a serviceConfig does not have, read in the VM test's
  # guest journal on 2027-01-01).
  noTypst = evalConfig (
    on
    ++ [
      { systemd.services.${unit}.path = lib.mkForce [ ]; }
    ]
  );
  cfg = enabled.services.contract-automation;
  svc = enabled.systemd.services.${unit}.serviceConfig;
  package = inputs.german-business-contract-automation.packages.${system}.default;
  execStart = lib.elemAt (lib.toList svc.ExecStart) 0;
  configFile = lib.last (lib.splitString " " execStart);
  port = toString ports.contract-automation;
  healthUrl = "http://127.0.0.1:${port}/health";
  findCheck = c: name: lib.findFirst (e: e.name == name) null c.services.gatus-config.extraEndpoints;
  liveness = findCheck enabled unit;
  validate = findCheck enabled "${unit} validate";
  tile = lib.findFirst (t: t.icon == "${unit}.svg") null enabled.services.papdashboard.extraTiles;
  entry = enabled.services.integration.contract-automation;
  inherit (import ../platforms/common/dns-local.nix) localSubdomains;
  tripped = c: prefix: lib.any (a: !a.assertion && lib.hasPrefix prefix a.message) c.assertions;
  failing = c: builtins.filter (a: !a.assertion) c.assertions;
  clean-failing = builtins.length (failing enabled);
  # The gatus config as the host renders it (the nixpkgs gatus module's own
  # generator over services.gatus.settings).
  gatusYaml = (pkgs.formats.yaml { }).generate "gatus.yaml" enabled.services.gatus.settings;
  conditionsHold = shared.gatusConditionsHold pkgs unit {
    ${unit} = liveness.conditions;
    "${unit} validate" = validate.conditions;
  } gatusYaml;
  patOf = cond: lib.removeSuffix ")" (lib.removePrefix "[BODY] == pat(" cond);
  # The bodies follow the server's own encoders, read from its sources at
  # da772ed: /health is a map (its keys sorted: "status" before
  # "timestamp", each service's value the words "✅ operational") and the
  # API answers HTML fragments.
  healthBody = ''{"services":{"calculator":"✅ operational","validator":"✅ operational"},"status":"healthy","timestamp":"2027-01-01T00:00:00Z","uptime_seconds":1.5,"version":"1.0.0"}'';
  patternCases = [
    {
      name = "health: healthy";
      pattern = patOf (lib.elemAt liveness.conditions 1);
      body = healthBody;
      want = true;
    }
    {
      name = "health: unhealthy is a 503 with its own word";
      pattern = patOf (lib.elemAt liveness.conditions 1);
      body = ''{"services":{"calculator":"unhealthy: no rule set"},"status":"unhealthy","timestamp":"2027-01-01T00:00:00Z","version":"1.0.0"}'';
      want = false;
    }
    {
      name = "health: a gateway page";
      pattern = patOf (lib.elemAt liveness.conditions 1);
      body = "<html><body>502 Bad Gateway</body></html>";
      want = false;
    }
    {
      name = "validate: the green box";
      pattern = patOf (lib.elemAt validate.conditions 1);
      body = ''<div class="bg-green-50 border border-green-200 rounded-md p-4"><div>✓ Validation successful</div></div>'';
      want = true;
    }
    {
      name = "validate: a red box is not a pass";
      pattern = patOf (lib.elemAt validate.conditions 1);
      body = ''<div class="bg-red-50 border border-red-200 rounded-md p-4">invalid</div>'';
      want = false;
    }
    {
      name = "validate: an error shell";
      pattern = patOf (lib.elemAt validate.conditions 1);
      body = ''{"error":"bad request"}'';
      want = false;
    }
  ];
  patternCheck = shared.gatusPatternCheck pkgs unit patternCases;
  checks = {
    enabled = cfg.enable;
    disabled-leaves-nothing =
      !disabled.services.contract-automation.enable
      && !(disabled.systemd.services ? ${serviceUnit})
      && !lib.hasInfix "--dport ${port} " disabled.networking.firewall.extraCommands;
    package-is-the-inputs = cfg.package == package;
    port = cfg.port == ports.contract-automation;
    exec-start-shape = lib.hasPrefix "${lib.getExe package} serve --config /nix/store/" execStart;
    config-file-is-a-store-file = lib.hasPrefix "/nix/store/" configFile;
    config-says-the-port = lib.hasInfix "port: \"${port}\"" (builtins.readFile configFile);
    config-keeps-loopback-as-a-wish = lib.hasInfix "host: 127.0.0.1" (builtins.readFile configFile);
    config-logs-json = lib.hasInfix "format: json" (builtins.readFile configFile);
    works-in-the-inputs-root =
      lib.toList svc.WorkingDirectory == [ inputs.german-business-contract-automation.outPath ];
    # The unit's `path` is what NixOS renders into the unit's environment.
    # A `Path` in serviceConfig is no [Service] key: systemd ignores it and
    # logs so, and the unit starts healthy without typst (every PDF a 503).
    # The first version of this check read exactly that key, and passed.
    typst-on-the-path = lib.elem pkgs.typst enabled.systemd.services.${unit}.path && !(svc ? Path);
    dynamic-user = svc.DynamicUser;
    no-state-directory = !(svc ? StateDirectory);
    no-backup-unit =
      !(enabled.systemd.services ? "${unit}-backup") && !(enabled.systemd.timers ? "${unit}-backup");
    no-secret =
      builtins.attrNames (lib.filterAttrs (n: _: lib.hasPrefix unit n) enabled.sops.secrets) == [ ];
    no-template =
      builtins.attrNames (lib.filterAttrs (n: _: lib.hasPrefix unit n) enabled.sops.templates) == [ ];
    # The ECB must stay reachable: an address filter would cut it off.
    no-address-filter = !(svc ? IPAddressAllow) && !(svc ? IPAddressDeny);
    memory-cap = svc.MemoryMax == "1G";
    firewall-rule-is-there = lib.hasInfix "ip46tables -w -I nixos-fw 1 -p tcp --dport ${port} ! -i lo -j REJECT" enabled.networking.firewall.extraCommands;
    start-contract-is-exec = svc.Type == "exec";
    start-contract-polls-health = lib.any (l: lib.hasInfix healthUrl l) (lib.toList svc.ExecStartPost);
    restarts-on-the-package = lib.elem package (
      lib.toList enabled.systemd.services.${unit}.restartTriggers
    );
    # The registry renders a check's path into its url
    # (integration.nix checkUrl); the entry has no `path` of its own.
    liveness-check =
      liveness.url == healthUrl && liveness.interval == "60s" && liveness.group == "Finance";
    liveness-conditions =
      liveness.conditions == [
        "[STATUS] == 200"
        "[BODY] == pat(*\"status\":\"healthy\"*)"
      ];
    validate-check-is-a-post =
      validate.method == "POST"
      && validate.url == "http://127.0.0.1:${port}/api/validate"
      && validate.interval == "5m";
    validate-check-sends-a-form =
      validate.headers."Content-Type" == "application/x-www-form-urlencoded";
    validate-check-sends-the-neutral-input = lib.hasPrefix "yaml_content=%23%20Probe%20input%20of%20the%20SystemNix%20checks" validate.body;
    validate-check-body-has-the-placeholders =
      lib.hasInfix "Example%20Alpha%20GmbH" validate.body && lib.hasInfix "HRB%20000000" validate.body;
    validate-conditions =
      validate.conditions == [
        "[STATUS] == 200"
        "[BODY] == pat(*bg-green-50*)"
      ];
    tile-is-the-service =
      tile != null
      && tile.name == "Contract Automation"
      && tile.group == "Finance"
      && tile.href == "https://contracts.home.lan/calculate";
    tile-icon-ships = enabled.services.papdashboard.extraIcons ? "${unit}.svg";
    tile-probes-liveness = tile != null && tile.checkUrl == healthUrl;
    vhost = enabled.services.caddy.virtualHosts ? "contracts.home.lan";
    entry =
      entry.port == ports.contract-automation && entry.monitored && entry.subdomain == "contracts";
    catalog-subdomain-is-a-local-name = lib.elem "contracts" localSubdomains;
    gatus-four-conditions = builtins.length (liveness.conditions ++ validate.conditions) == 4;
    # The module's own assertions, one at a time.
    no-firewall-trips-it = tripped noFirewall "services.contract-automation: the binary binds every interface";
    no-firewall-costs-one-more = builtins.length (failing noFirewall) == clean-failing + 1;
    missing-rule-trips-it = tripped ruleGone "services.contract-automation: the firewall must reject";
    missing-rule-costs-one-more = builtins.length (failing ruleGone) == clean-failing + 1;
    not-dynamic-trips-it = tripped notDynamic "services.contract-automation: the unit must run under DynamicUser";
    not-dynamic-costs-one-more = builtins.length (failing notDynamic) == clean-failing + 1;
    no-config-flag-trips-it = tripped noConfigFlag "services.contract-automation: ExecStart must pass";
    no-config-flag-costs-one-more = builtins.length (failing noConfigFlag) == clean-failing + 1;
    no-typst-trips-it = tripped noTypst "services.contract-automation: typst must be on the unit's path";
    no-typst-costs-one-more = builtins.length (failing noTypst) == clean-failing + 1;
  };
  failed = lib.filterAttrs (_: v: !v) checks;
in
if failed != { } then
  pkgs.runCommand "contract-automation-test" { } ''
    echo "services.contract-automation FAILED checks: ${toString (builtins.attrNames failed)}"
    echo "firewall rule: ${enabled.networking.firewall.extraCommands}"
    exit 1
  ''
else
  pkgs.runCommand "contract-automation-test"
    {
      # Inputs, not files the script reads: building these builds the two
      # gatus legs, and their failure is this check's.
      patterns = patternCheck;
      conditions = conditionsHold;
    }
    ''
      fail() { echo "FAIL: $*" >&2; exit 1; }
      test -n "${validate.body}" || fail "the validate check carries no body"
      touch "$out"
    ''
