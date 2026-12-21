# Pure-eval test for the /etc/hosts pin of the "Overview vHost" check
# (modules/nixos/services/overview.nix). No VM boot: assertions over the
# resolved config of minimal hosts built with lib.nixosSystem (the
# tests/test-knowledge-graph.nix pattern).
#
#   1. Enabled on a host that declares networking.local.lanIP: the module
#      pins overview.<domain> at that address.
#   2. Enabled on a host without that option: no pin and no evaluation error.
#   3. Disabled: no pin.
#   4. The check keeps its absolute URL, its conditions and its interval, and
#      its alert names the pin without a double quote or a backslash (Gatus
#      refuses both in a description).
#
# Why the pin: the check asked dnsblockd for its own name, so every resolver
# outage of three ticks or more paged it while Overview answered 200
# (2026-12-15 16:39, 2026-12-16 20:58, 2026-12-21 11:20), and each page
# minted a fix task. docs/services/overview.md, "Monitoring".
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
    portStubs
    siblingEnableStubs
    ;
  inherit (import ../lib/default.nix lib) ports;

  # The sibling stubs without "overview": the real module (the upstream one
  # it imports) declares services.overview.enable itself.
  siblingStubs = shared.enableStubs (
    lib.remove "overview" (builtins.attrNames siblingEnableStubs.services)
  );

  baseModules = [
    inputs.sops-nix.nixosModules.sops
    (mod "caddy.nix" "caddy")
    (mod "catalog.nix" "catalog")
    (mod "gatus-config.nix" "gatus-config")
    (mod "papdashboard.nix" "papdashboard")
    (mod "pocket-id.nix" "pocket-id")
    (mod "integration.nix" "integration")
    (mod "overview.nix" "overview")
    {
      options = lib.recursiveUpdate (lib.recursiveUpdate shared.baseStubs portStubs) siblingStubs;
    }
    {
      networking.domain = "home.lan";
      services.caddy.enable = true;
      services.gatus-config.enable = true;
      sops.secrets.dnsblockd_server_cert.sopsFile = ./fixtures/sops-fixture.yaml;
      sops.secrets.dnsblockd_server_key.sopsFile = ./fixtures/sops-fixture.yaml;
      sops.templates."gatus-env".content = "";
    }
  ];

  evalConfig =
    extra:
    (lib.nixosSystem {
      inherit system;
      modules = baseModules ++ [ { system.stateVersion = "26.11"; } ] ++ extra;
    }).config;

  lanAddress = {
    options.networking.local.lanIP = lib.mkOption { type = lib.types.str; };
    config.networking.local.lanIP = "192.168.1.150";
  };
  enabled = evalConfig [
    lanAddress
    { services.overview.enable = true; }
  ];
  disabled = evalConfig [ lanAddress ];
  partialLocal = evalConfig [
    { options.networking.local.subnet = lib.mkOption { type = lib.types.str; }; }
    { services.overview.enable = true; }
  ];

  pinnedAddresses = cfg: cfg.networking.hosts."192.168.1.150" or [ ];

  named = name: cfg: builtins.filter (ep: ep.name == name) cfg.services.gatus.settings.endpoints;
  vhostChecks = named "Overview vHost" enabled;
  vhostCheck = if vhostChecks == [ ] then null else builtins.head vhostChecks;
  descriptions = map (a: a.description) (vhostCheck.alerts or [ ]);
  pretty = lib.generators.toPretty { };

  cases = [
    {
      name = "check-host-pinned-in-etc-hosts";
      msg = "networking.hosts at the LAN address must name overview.home.lan, got: ${pretty (pinnedAddresses enabled)}";
      ok = pinnedAddresses enabled == [ "overview.home.lan" ];
    }
    {
      name = "no-pin-without-a-lan-address-option";
      msg = "a host that declares networking.local without lanIP must evaluate and pin nothing, got: ${pretty (pinnedAddresses partialLocal)}";
      ok = partialLocal ? networking && pinnedAddresses partialLocal == [ ];
    }
    {
      name = "disabled-adds-nothing";
      msg = "with the service off nothing may be pinned, got: ${pretty (pinnedAddresses disabled)}";
      ok = pinnedAddresses disabled == [ ];
    }
    {
      name = "one-vhost-check-on-its-absolute-url";
      msg = "exactly one check named Overview vHost on https://overview.home.lan/, got: ${
        pretty (map (ep: ep.url) vhostChecks)
      }";
      ok = builtins.length vhostChecks == 1 && vhostCheck.url == "https://overview.home.lan/";
    }
    {
      name = "probe-unchanged";
      msg = "conditions and interval are the ones of 2026-11-23, got: ${
        pretty ({ inherit (vhostCheck) conditions interval; })
      }";
      ok =
        vhostCheck.conditions == [
          "[STATUS] == 200"
          "[RESPONSE_TIME] < 2000"
          "[BODY] == pat(*<title>Overview*)"
        ]
        && vhostCheck.interval == "5m";
    }
    {
      name = "alert-names-the-pin";
      msg = "every alert description names the pin and holds no double quote or backslash, got: ${pretty descriptions}";
      ok =
        builtins.length descriptions > 0
        && builtins.all (
          d: lib.hasInfix "pins the name in /etc/hosts" d && !lib.hasInfix "\"" d && !lib.hasInfix "\\" d
        ) descriptions;
    }
    {
      name = "backend-check-still-there";
      msg = "the direct backend check Overview must stay beside the vHost check";
      ok = builtins.length (named "Overview" enabled) == 1;
    }
  ];

  failed = builtins.filter (c: !c.ok) cases;
  okLines = lib.concatStringsSep "\n" (map (c: "OK   ${c.name}") cases) + "\n";
  report = builtins.unsafeDiscardStringContext (
    "overview eval test FAILED: ${toString (builtins.length failed)} of"
    + " ${toString (builtins.length cases)} cases\n"
    + lib.concatMapStrings (c: "FAIL ${c.name}: ${c.msg}\n") failed
  );
in
if failed != [ ] then
  pkgs.runCommand "overview-eval-test"
    {
      inherit report;
      passAsFile = [ "report" ];
    }
    ''
      cat "$reportPath"
      exit 1
    ''
else
  pkgs.runCommand "overview-eval-test"
    {
      inherit okLines;
      passAsFile = [ "okLines" ];
    }
    ''
      cat "$okLinesPath"
      echo "overview eval test: all ${toString (builtins.length cases)} cases OK"
      touch $out
    ''
