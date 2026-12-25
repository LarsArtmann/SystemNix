# Pure-eval test for services.television-dashboard (the screen of the owner's
# television, modules/nixos/services/television-dashboard.nix and
# pkgs/television-dashboard). No VM boot: assertions over the resolved
# config of minimal hosts built with lib.nixosSystem (the pattern of
# tests/test-infra-health.nix), then one build that runs the service's own
# check on the layout the module rendered.
#
#   1. Enabled: the unit exists, listens on loopback at the registered port,
#      takes Home Assistant's token through LoadCredential (the command line
#      names %d/token and no file under /home), names the site as the page's
#      origin, the layout file is the one the service's own check passed,
#      and the unit is a dynamic user under the tree's hardening.
#   2. Disabled: no unit, no registry entry.
#   3. The registry entry: subdomain tv, plain site, LAN only, monitored,
#      a tile with the service's own mark, a readiness check and a page check.
#   4. The catalog entry.
#   5. The Gatus endpoints and the dashboard tile the entry renders.
#   6. An option change reaches the command line.
#   7. The build: the checked layout of the module is the layout the module
#      declares (the media player, three groups), and the same binary
#      refuses a layout with an entity that is not one.
#   8. The block about the AI agents: the unit names the AI meter's admin
#      plane and the quota board on loopback at their registered ports with
#      the default cadence; the checked layout carries the block the module
#      declares; ai.enable = false takes the flags and the block away; the
#      words and the windows set reach the layout; the service refuses a
#      provider that names a window but no plan.
#   9. A host is refused whose block reads a plane that does not run on it
#      (the AI meter, the quota board), unless its providers name no window.
{
  pkgs,
  inputs,
  system,
}:
let
  lib = inputs.nixpkgs.lib;
  shared = import ./shared.nix lib;
  mod = shared.mod inputs;

  dashboard =
    (import ../modules/nixos/services/television-dashboard.nix { })
    .flake.nixosModules.television-dashboard;
  catalogModule = (import ../modules/nixos/services/catalog.nix { }).flake.nixosModules.catalog;
  integrationModule =
    (import ../modules/nixos/services/integration.nix { }).flake.nixosModules.integration;
  gatusCoverageAuditModule =
    (import ../modules/nixos/services/gatus-coverage-audit.nix { inherit inputs; })
    .flake.nixosModules.gatus-coverage-audit;

  inherit ((import ../lib/default.nix lib)) ports;

  # The same derivation the module builds (same file, same arguments).
  pkg = pkgs.callPackage ../pkgs/television-dashboard.nix {
    directory = ../pkgs/television-dashboard;
    inter = pkgs.inter;
  };

  # The switches of the two planes the block about the AI agents reads: the
  # AI meter's (a system module on a real host) and the quota board's (a unit
  # of the primary user's home configuration, which the module reads through
  # home-manager.users.<user>, as modules/nixos/services/quotaboard.nix does).
  planeStubs = [
    {
      options.services.ai-meter.enable = lib.mkOption {
        type = lib.types.bool;
        default = false;
      };
    }
    {
      options.home-manager.users = lib.mkOption {
        type = lib.types.attrsOf (
          lib.types.submodule {
            options.services.quotaboard.enable = lib.mkOption {
              type = lib.types.bool;
              default = false;
            };
          }
        );
        default = { };
      };
    }
  ];
  planes = {
    services.ai-meter.enable = true;
    home-manager.users.lars.services.quotaboard.enable = true;
  };

  base = [
    { system.stateVersion = "26.11"; }
    # Declared on evo-x2 by platforms/nixos/system/primary-user.nix; the
    # module reads it with a default, and the test host names it.
    {
      options.users.primaryUser = lib.mkOption {
        type = lib.types.str;
        default = "lars";
      };
    }
    catalogModule
    integrationModule
    dashboard
  ]
  ++ planeStubs;

  evalConfig =
    extra:
    (lib.nixosSystem {
      inherit system;
      modules = base ++ extra;
    }).config;

  # A host with both planes on: what evo-x2 is.
  enabled = evalConfig [
    {
      networking.domain = "home.lan";
      services.television-dashboard.enable = true;
    }
    planes
  ];
  disabled = evalConfig [ { networking.domain = "home.lan"; } ];
  slower = evalConfig [
    {
      networking.domain = "home.lan";
      services.television-dashboard = {
        enable = true;
        pollSeconds = 4;
      };
    }
    planes
  ];
  plain = evalConfig [
    {
      networking.domain = "home.lan";
      services.television-dashboard = {
        enable = true;
        ai.enable = false;
      };
    }
  ];
  custom = evalConfig [
    {
      networking.domain = "home.lan";
      services.television-dashboard = {
        enable = true;
        ai = {
          name = "Agents";
          busy = "In flight";
          agents = [ "crush" ];
          providers = [
            {
              upstream = "zai";
              label = "Z.ai";
              quota = "zai";
              windows = [ "Weekly credits" ];
            }
            {
              upstream = "llama-chat";
              label = "Brain";
            }
          ];
          quotasEverySeconds = 7;
        };
      };
    }
    planes
  ];
  withoutMeter = evalConfig [
    {
      networking.domain = "home.lan";
      services.television-dashboard.enable = true;
      home-manager.users.lars.services.quotaboard.enable = true;
    }
  ];
  withoutBoard = evalConfig [
    {
      networking.domain = "home.lan";
      services.television-dashboard.enable = true;
      services.ai-meter.enable = true;
    }
  ];
  withoutBoardOrWindows = evalConfig [
    {
      networking.domain = "home.lan";
      services.television-dashboard.enable = true;
      services.ai-meter.enable = true;
      services.television-dashboard.ai.providers = [
        {
          upstream = "zai";
          label = "Z.ai";
        }
      ];
    }
  ];

  # The messages of the assertions a host fails that are this module's (a
  # host of this test has no root file system and no boot loader: those two
  # failures belong to the base system and are not read here).
  refused =
    host:
    builtins.filter (lib.hasPrefix "services.television-dashboard") (
      map (assertion: assertion.message) (
        builtins.filter (assertion: !assertion.assertion) host.assertions
      )
    );

  # Host for the consumer surfaces (the Gatus endpoints, the dashboard
  # tile), loaded the way tests/test-infra-health.nix loads them.
  surfaces = [
    { system.stateVersion = "26.11"; }
    {
      options.users.primaryUser = lib.mkOption {
        type = lib.types.str;
        default = "lars";
      };
    }
    inputs.sops-nix.nixosModules.sops
    (mod "caddy.nix" "caddy")
    (mod "gatus-config.nix" "gatus-config")
    (mod "papdashboard.nix" "papdashboard")
    (mod "pocket-id.nix" "pocket-id")
    (mod "catalog.nix" "catalog")
    (mod "integration.nix" "integration")
    {
      options = lib.recursiveUpdate (lib.recursiveUpdate shared.baseStubs shared.portStubs) shared.siblingEnableStubs;
    }
    {
      networking.domain = "home.lan";
      services.gatus-config.enable = true;
      sops.templates."gatus-env".content = "";
      services.television-dashboard.enable = true;
      services.ai-meter.enable = true;
      home-manager.users.lars.services.quotaboard.enable = true;
    }
    gatusCoverageAuditModule
    dashboard
  ]
  ++ planeStubs;
  rendered =
    (lib.nixosSystem {
      inherit system;
      modules = surfaces;
    }).config;

  unit = enabled.systemd.services.television-dashboard;
  sc = unit.serviceConfig;
  execStart = sc.ExecStart;

  # Arguments of one flag in a command line (every argument is one
  # shell-quoted token, or a plain store path).
  flagIn =
    command: flag:
    let
      parts = lib.splitString " " command;
      unquote = s: lib.removePrefix "'" (lib.removeSuffix "'" s);
      find =
        rest:
        if rest == [ ] then
          null
        else if builtins.head rest == flag then
          unquote (builtins.elemAt rest 1)
        else
          find (builtins.tail rest);
    in
    find parts;
  flagArg = flagIn execStart;
  flagOf = host: flag: flagIn host.systemd.services.television-dashboard.serviceConfig.ExecStart flag;

  entry = enabled.services.integration.television-dashboard or { };
  checkPaths = map (check: check.path or "") (entry.checks or [ ]);
  # The registry entry lands in the tiles the dashboard module adds to its own groups.
  tile = lib.findFirst (t: t.name == "tv") null rendered.services.papdashboard.extraTiles;
  endpointNamed =
    name:
    lib.findFirst (
      endpoint: endpoint.name or "" == name
    ) null rendered.services.gatus.settings.endpoints;
  ready = endpointNamed "Television Dashboard";
  page = endpointNamed "Television Dashboard Page";

  layoutPath = flagArg "-layout";
  plainLayoutPath = flagOf plain "-layout";
  customLayoutPath = flagOf custom "-layout";

  cases = [
    {
      name = "enabled-unit-exists";
      msg = "systemd.services.television-dashboard must exist when the dashboard is enabled";
      ok = enabled.systemd.services ? television-dashboard;
    }
    {
      name = "loopback-listen-registered-port";
      msg = "-listen must be 127.0.0.1:${toString ports.television-dashboard}, got ${toString (flagArg "-listen")}";
      ok = flagArg "-listen" == "127.0.0.1:${toString ports.television-dashboard}";
    }
    {
      name = "token-through-credential";
      msg = "LoadCredential must carry the token file and -token-file must name %d/token, got ${
        lib.generators.toPretty { } {
          credentials = sc.LoadCredential or [ ];
          flag = flagArg "-token-file";
        }
      }";
      ok =
        lib.toList (sc.LoadCredential or [ ]) == [ "token:/home/lars/.config/home-assistant/api-token" ]
        && flagArg "-token-file" == "%d/token";
    }
    {
      name = "origin-is-the-site";
      msg = "-origin must be https://tv.home.lan, got ${toString (flagArg "-origin")}";
      ok = flagArg "-origin" == "https://tv.home.lan";
    }
    {
      name = "layout-is-the-checked-file";
      msg = "-layout must be the layout after the service's own check, got ${toString layoutPath}";
      ok = layoutPath != null && lib.hasSuffix "television-dashboard-layout-checked.json" layoutPath;
    }
    {
      name = "home-assistant-address";
      msg = "-home-assistant must be Home Assistant on loopback, got ${toString (flagArg "-home-assistant")}";
      ok = flagArg "-home-assistant" == "http://127.0.0.1:${toString ports.home-assistant}";
    }
    {
      name = "dynamic-user-under-hardening";
      msg = "the unit must be a dynamic user under the tree's hardening, got ${
        lib.generators.toPretty { } {
          dynamic = sc.DynamicUser or null;
          protectSystem = sc.ProtectSystem or null;
          noNewPrivileges = sc.NoNewPrivileges or null;
          memoryMax = sc.MemoryMax or null;
        }
      }";
      ok =
        sc.DynamicUser or null == true
        && (sc.ProtectSystem or "") == "full"
        && (sc.NoNewPrivileges or null) == true
        && (sc.MemoryMax or "") == "128M";
    }
    {
      name = "start-limit-5-per-300s";
      msg = "startLimitBurst/startLimitIntervalSec must be 5 starts per 300 s";
      ok = (unit.startLimitBurst or 0) == 5 && (unit.startLimitIntervalSec or 0) == 300;
    }
    {
      name = "no-home-on-the-command-line";
      msg = "the command line must name no file under /home (the token comes through the credential)";
      ok =
        builtins.match ".*(/home/|api-token).*" (builtins.unsafeDiscardStringContext execStart) == null;
    }
    {
      name = "registry-entry";
      msg = "the registry entry must be the plain LAN-only site tv with its tile and checks, got ${
        lib.generators.toPretty { } {
          inherit (entry) subdomain port;
          layer = entry.vHost.layer or null;
          lanOnly = entry.vHost.lanOnly or null;
          inherit (entry) monitored;
          icon = (entry.homepage or { }).icon or null;
        }
      }";
      ok =
        entry.subdomain or null == "tv"
        && entry.port or null == ports.television-dashboard
        && entry.vHost.layer or null == "plain"
        && entry.vHost.lanOnly or null == true
        && entry.monitored or null == true
        && (entry.homepage or { }).icon or null == "television-dashboard.svg"
        && lib.hasSuffix "/share/television-dashboard/mark.svg" ((entry.homepage or { }).iconFile or "")
        &&
          checkPaths == [
            "/readyz"
            "/"
          ];
    }
    {
      name = "catalog-entry";
      msg = "the catalog entry must name the subdomain and the port";
      ok =
        enabled.services.catalog.television-dashboard.subdomain == "tv"
        && enabled.services.catalog.television-dashboard.port == ports.television-dashboard;
    }
    {
      name = "gatus-endpoints";
      msg = "Gatus must get the readiness check and the page check on the registered port, got ${
        lib.generators.toPretty { } {
          ready = ready.url or null;
          page = page.url or null;
        }
      }";
      ok =
        ready != null
        && ready.url == "http://127.0.0.1:${toString ports.television-dashboard}/readyz"
        && page != null
        && page.url == "http://127.0.0.1:${toString ports.television-dashboard}/";
    }
    {
      name = "dashboard-tile";
      msg = "the dashboard tile must link the site and carry the service's own mark, got ${
        lib.generators.toPretty { } {
          href = tile.href or null;
          icon = tile.icon or null;
        }
      }";
      ok = tile != null && tile.href == "https://tv.home.lan" && tile.icon == "television-dashboard.svg";
    }
    {
      name = "disabled-no-unit";
      msg = "the unit and its registry entry must not exist when the dashboard is disabled";
      ok =
        !(disabled.systemd.services ? television-dashboard)
        && !(disabled.services.integration ? television-dashboard);
    }
    {
      name = "option-reaches-the-command-line";
      msg = "pollSeconds = 4 must render -poll 4s, got ${toString (flagIn slower.systemd.services.television-dashboard.serviceConfig.ExecStart "-poll")}";
      ok = flagIn slower.systemd.services.television-dashboard.serviceConfig.ExecStart "-poll" == "4s";
    }
    {
      name = "branches-distinct";
      msg = "the enabled and disabled hosts must resolve to different configurations";
      ok =
        enabled.systemd.services ? television-dashboard
        && !(disabled.systemd.services ? television-dashboard);
    }
    {
      name = "agents-block-names-the-two-planes";
      msg = "-ai-meter, -quotaboard and -quotas-every must name the two planes on loopback at their registered ports at the default cadence, got ${
        lib.generators.toPretty { } {
          meter = flagArg "-ai-meter";
          board = flagArg "-quotaboard";
          every = flagArg "-quotas-every";
        }
      }";
      ok =
        flagArg "-ai-meter" == "http://127.0.0.1:${toString ports.ai-meter-metrics}"
        && flagArg "-quotaboard" == "http://127.0.0.1:${toString ports.quotaboard}"
        && flagArg "-quotas-every" == "30s";
    }
    {
      name = "agents-block-off";
      msg = "ai.enable = false must take the three flags off the command line and need neither plane, got ${
        lib.generators.toPretty { } {
          meter = flagOf plain "-ai-meter";
          board = flagOf plain "-quotaboard";
          every = flagOf plain "-quotas-every";
          refused = refused plain;
        }
      }";
      ok =
        flagOf plain "-ai-meter" == null
        && flagOf plain "-quotaboard" == null
        && flagOf plain "-quotas-every" == null
        && refused plain == [ ]
        && plainLayoutPath != null;
    }
    {
      name = "agents-block-cadence";
      msg = "quotasEverySeconds = 7 must render -quotas-every 7s, got ${toString (flagOf custom "-quotas-every")}";
      ok = flagOf custom "-quotas-every" == "7s" && customLayoutPath != null;
    }
    {
      name = "a-host-without-the-meter-is-refused";
      msg = "a block that reads the AI meter on a host without it must fail an assertion, got ${
        lib.generators.toPretty { } (refused withoutMeter)
      }";
      ok = builtins.any (
        message:
        lib.hasPrefix "services.television-dashboard.ai reads the live table of the AI meter" message
      ) (refused withoutMeter);
    }
    {
      name = "a-host-without-the-board-is-refused";
      msg = "quota windows on a host without the quota board must fail an assertion, got ${
        lib.generators.toPretty { } (refused withoutBoard)
      }";
      ok = builtins.any (
        message:
        lib.hasPrefix "services.television-dashboard.ai names quota windows and reads the quota board" message
      ) (refused withoutBoard);
    }
    {
      name = "a-host-without-the-board-and-without-windows-is-taken";
      msg = "no window named is no quota board needed, got ${
        lib.generators.toPretty { } (refused withoutBoardOrWindows)
      }";
      ok = refused withoutBoardOrWindows == [ ];
    }
  ];

  failed = builtins.filter (case: !case.ok) cases;
  okLines = lib.concatStringsSep "\n" (map (case: "OK   ${case.name}") cases) + "\n";
  report =
    "television-dashboard eval test FAILED: ${toString (builtins.length failed)} of"
    + " ${toString (builtins.length cases)} cases\n"
    + lib.concatMapStrings (case: "FAIL ${case.name}: ${case.msg}\n") failed;
in
if failed == [ ] then
  pkgs.runCommand "television-dashboard-eval-test"
    {
      nativeBuildInputs = [
        pkg
        pkgs.jq
      ];
      inherit okLines layoutPath;
      plainLayout = plainLayoutPath;
      customLayout = customLayoutPath;
      passAsFile = [
        "okLines"
        "plainLayout"
        "customLayout"
      ];
    }
    ''
      cat "$okLinesPath"
      # The checked layout is the layout the module declares.
      jq -e '.title == "Home" and .weather == true and .mediaPlayer == "media_player.television"
             and (.groups | length == 3) and (.groups | map(.readings | length) == [ 4, 4, 7 ])
             and (.toggles | length == 1) and (.scripts | length == 2)
             and .announce.script == "script.announce"' "$layoutPath" > /dev/null
      # ... with the block about the AI agents the module declares.
      jq -e '.ai.name == "AI agents" and .ai.busy == "Busy now"
             and .ai.agents == [ "crush" "crush-broadwell" ]
             and .ai.providers == [
               {"upstream": "zai", "label": "Z.ai", "quota": "zai", "windows": ["5-hour burst"]},
               {"upstream": "synthetic", "label": "Synthetic.new", "quota": "synthetic", "windows": ["Weekly credits"]},
               {"upstream": "llama-chat", "label": "Local brain", "quota": null, "windows": []}
             ]' "$layoutPath" > /dev/null
      # A screen without the block has no line of it; the words and the
      # windows set reach the one with it.
      jq -e 'has("ai") | not' "$plainLayoutPath" > /dev/null
      jq -e '.ai.name == "Agents" and .ai.busy == "In flight" and .ai.agents == ["crush"]
             and (.ai.providers | map(.windows) == [["Weekly credits"], []])' "$customLayoutPath" > /dev/null
      # The service refuses a provider that names a window but no plan.
      jq '.ai.providers[0].quota = null' "$layoutPath" > "$TMPDIR/no-plan.json"
      if television-dashboard -layout "$TMPDIR/no-plan.json" -check-config; then
        echo "the service took a provider that names a window and no plan" >&2
        exit 1
      fi
      # The service passes it, and refuses a layout with an entity that is not one.
      television-dashboard -layout "$layoutPath" -check-config
      printf '%s' '{"groups": [{"name": "A", "readings": [{"entity": "no"}]}]}' > "$TMPDIR/broken.json"
      if television-dashboard -layout "$TMPDIR/broken.json" -check-config; then
        echo "the service took a layout with an entity that is not one" >&2
        exit 1
      fi
      echo "television-dashboard eval test: all cases OK, the layout checked"
      touch $out
    ''
else
  pkgs.runCommand "television-dashboard-eval-test"
    {
      inherit report;
      passAsFile = [ "report" ];
    }
    ''
      cat "$reportPath"
      exit 1
    ''
