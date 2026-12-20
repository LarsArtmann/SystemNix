# Runbook: docs/services/television-dashboard.md
#
# The screen of the owner's television, served by evo-x2 at tv.<domain>.
#
# One Go service (pkgs/television-dashboard) shows the time, the weather at
# home, a ledger of what Home Assistant knows and a few buttons, as one page
# that never scrolls at television sizes. It decides nothing on its own:
# every reading and every button comes from the layout this module renders
# from services.television-dashboard, and a button reaches only an entity
# that layout lists, called from the page's own origin.
#
#   services.television-dashboard              options, the layout among them
#   television-dashboard.service               127.0.0.1:<ports.television-dashboard>
#   Caddy site tv.<domain>                     plain, LAN only (the registry entry)
#   /var/lib/...                               nothing: the service keeps no state
#
# The token of Home Assistant is the owner's long-lived token
# (~/.config/home-assistant/api-token, the Home Assistant runbook), handed
# to the unit through LoadCredential: the service never opens the file under
# /home itself, and the value is on no command line.
_: {
  flake.nixosModules.television-dashboard =
    {
      config,
      lib,
      options,
      pkgs,
      ...
    }:
    let
      inherit (import ../../../lib/default.nix lib)
        harden
        ioTier
        onFailure
        serviceDefaults
        serviceTypes
        ports
        ;

      cfg = config.services.television-dashboard;
      name = "television-dashboard";
      subdomain = "tv";
      domain = config.networking.domain;
      origin = "https://${subdomain}.${domain}";

      # The package file filters its own source (code and page, no prose).
      pkg = pkgs.callPackage ../../../pkgs/television-dashboard.nix {
        directory = ../../../pkgs/television-dashboard;
        inter = pkgs.inter;
      };

      # The layout as the service reads it, and the same file after the
      # service's own check has passed: a layout the screen could not show
      # fails the build here, not the unit at start.
      layoutFile = pkgs.writeText "${name}-layout.json" (builtins.toJSON cfg.layout);
      layoutChecked = pkgs.runCommand "${name}-layout-checked.json" { nativeBuildInputs = [ pkg ]; } ''
        television-dashboard -layout ${layoutFile} -check-config
        cp ${layoutFile} "$out"
      '';

      entityId = lib.types.strMatching "[a-z_][a-z0-9_]*\\.[a-z0-9_]+";
      item = lib.types.submodule {
        options = {
          entity = lib.mkOption {
            type = entityId;
            description = "The entity of Home Assistant, as domain.object.";
          };
          label = lib.mkOption {
            type = lib.types.str;
            default = "";
            description = "The words on the screen; empty uses Home Assistant's own name.";
          };
        };
      };
      group = lib.types.submodule {
        options = {
          name = lib.mkOption {
            type = lib.types.nonEmptyStr;
            description = "The line above the readings.";
          };
          readings = lib.mkOption {
            type = lib.types.nonEmptyListOf item;
            description = "The readings of the group, in the order of the screen.";
          };
        };
      };
      layout = lib.types.submodule {
        options = {
          title = lib.mkOption {
            type = lib.types.str;
            default = "Home";
            description = "The title of the page.";
          };
          weather = lib.mkOption {
            type = lib.types.bool;
            default = true;
            description = "Whether the forecast at home is shown.";
          };
          groups = lib.mkOption {
            type = lib.types.listOf group;
            default = [ ];
            description = "The ledger: sets of readings that belong together.";
          };
          toggles = lib.mkOption {
            type = lib.types.listOf item;
            default = [ ];
            description = "Buttons that call homeassistant.toggle.";
          };
          scripts = lib.mkOption {
            type = lib.types.listOf (
              lib.types.submodule {
                options = {
                  entity = lib.mkOption {
                    type = lib.types.strMatching "script\\.[a-z0-9_]+";
                    description = "A script of Home Assistant.";
                  };
                  label = lib.mkOption {
                    type = lib.types.str;
                    default = "";
                    description = "The words on the button.";
                  };
                };
              }
            );
            default = [ ];
            description = "Buttons that run a script.";
          };
          announce = lib.mkOption {
            type = lib.types.nullOr (
              lib.types.submodule {
                options = {
                  script = lib.mkOption {
                    type = lib.types.strMatching "script\\.[a-z0-9_]+";
                    description = "The script that speaks; it takes the text as message.";
                  };
                  label = lib.mkOption {
                    type = lib.types.str;
                    default = "Say something";
                    description = "The words on the button.";
                  };
                };
              }
            );
            default = null;
            description = "A text field that speaks its text on a speaker.";
          };
          mediaPlayer = lib.mkOption {
            type = lib.types.either entityId (lib.types.str "");
            default = "";
            description = "The media player the media buttons drive (power, volume, mute, play or pause); empty shows none.";
          };
        };
      };

      healthy = [
        "[STATUS] == 200"
        "[BODY] == pat(*ok*)"
      ];
    in
    {
      # Platform-truth catalog entry (ADR-008): unconditional, as every
      # service module does; a host without the catalog module fails loudly.
      imports = [
        {
          services.catalog.${name} = {
            inherit subdomain;
            port = ports.television-dashboard;
            description = "The screen of the owner's television: time, weather, readings, buttons (LAN only)";
            healthPath = "/readyz";
          };
        }
      ];

      options.services.television-dashboard = {
        enable = lib.mkEnableOption "the screen of the owner's television at tv.<domain>";

        port = serviceTypes.servicePort ports.television-dashboard "Loopback HTTP port of the dashboard";

        homeAssistant = lib.mkOption {
          type = lib.types.strMatching "https?://.+";
          default = "http://127.0.0.1:${toString ports.home-assistant}";
          description = "The address of Home Assistant the dashboard asks.";
        };

        tokenFile = lib.mkOption {
          type = lib.types.path;
          # primaryUser is declared by platforms/nixos/system/primary-user.nix,
          # which evo-x2 imports; a host without it reads the default here.
          default = "/home/${config.users.primaryUser or "lars"}/.config/home-assistant/api-token";
          description = ''
            A long-lived access token of Home Assistant (the owner's, of the
            Home Assistant runbook). The service manager reads it for the unit
            (LoadCredential); the unit itself never opens the file. A new
            token is read at the next start of the unit.
          '';
        };

        layout = lib.mkOption {
          type = layout;
          default = {
            groups = [
              {
                name = "The desk";
                readings = [
                  {
                    entity = "sensor.metered_plug_power";
                    label = "Power now";
                  }
                  {
                    entity = "sensor.metered_plug_cost_today";
                    label = "Cost today";
                  }
                  {
                    entity = "sensor.metered_plug_cost_this_month";
                    label = "This month";
                  }
                  {
                    entity = "sensor.metered_plug_hours_under_load_today";
                    label = "On today";
                  }
                ];
              }
              {
                name = "Screens";
                readings = [
                  {
                    entity = "sensor.monitor_state";
                    label = "Monitor";
                  }
                  {
                    entity = "sensor.monitor_brightness";
                    label = "Brightness";
                  }
                  {
                    entity = "sensor.monitor_hours_showing_today";
                    label = "Monitor today";
                  }
                  {
                    entity = "sensor.tv_hours_showing_today";
                    label = "TV today";
                  }
                ];
              }
              {
                name = "You";
                readings = [
                  {
                    entity = "sensor.body_weight";
                    label = "Weight";
                  }
                  {
                    entity = "sensor.weight_change_in_7_days";
                    label = "In 7 days";
                  }
                  {
                    entity = "sensor.steps";
                    label = "Steps";
                  }
                  {
                    entity = "sensor.active_calories";
                    label = "Active";
                  }
                  {
                    entity = "input_select.lars_sleep";
                    label = "Sleep";
                  }
                  {
                    entity = "sensor.lars_time_in_bed";
                    label = "In bed";
                  }
                  {
                    entity = "input_datetime.lars_wake_time";
                    label = "Wake-up";
                  }
                ];
              }
            ];
            toggles = [
              {
                entity = "switch.shellyplugmg3_70af09f3e538_lg_monitor_1_left";
                label = "Monitor";
              }
            ];
            scripts = [
              {
                entity = "script.lars_go_to_sleep";
                label = "Sleep now";
              }
              {
                entity = "script.lars_wake_up";
                label = "Wake up now";
              }
            ];
            announce = {
              script = "script.announce";
              label = "Say something on the speaker";
            };
            mediaPlayer = "media_player.television";
          };
          description = ''
            What the television shows and what it may switch: the layout of
            the screen. Every reading and every button is one line here; the
            service adds none of its own. Checked by the service's own
            check at build time.
          '';
        };

        pollSeconds = lib.mkOption {
          type = lib.types.ints.positive;
          default = 2;
          description = "How often Home Assistant is asked.";
        };

        weatherEveryMinutes = lib.mkOption {
          type = lib.types.ints.positive;
          default = 15;
          description = "How often the forecast is asked.";
        };

        timeoutSeconds = lib.mkOption {
          type = lib.types.ints.positive;
          default = 5;
          description = "The budget of one request to Home Assistant or the forecast service.";
        };
      };

      config = lib.mkIf cfg.enable {
        systemd.services.${name} = {
          description = "The screen of the owner's television (tv.${domain})";
          wantedBy = [ "multi-user.target" ];
          after = [ "network.target" ];
          inherit onFailure;
          startLimitBurst = 5;
          startLimitIntervalSec = 300;
          serviceConfig = lib.mkMerge [
            (harden { MemoryMax = "128M"; })
            (serviceDefaults { })
            ioTier.service
            {
              DynamicUser = true;
              # The service manager reads the token for the unit; the service
              # finds it under %d and reads it again for every request.
              LoadCredential = "token:${cfg.tokenFile}";
              ExecStart = lib.escapeShellArgs [
                (lib.getExe pkg)
                "-listen"
                "127.0.0.1:${toString cfg.port}"
                "-home-assistant"
                cfg.homeAssistant
                "-token-file"
                "%d/token"
                "-layout"
                layoutChecked
                "-origin"
                origin
                "-font-file"
                "${pkg}/share/television-dashboard/font.ttf"
                "-poll"
                "${toString cfg.pollSeconds}s"
                "-weather-every"
                "${toString cfg.weatherEveryMinutes}m"
                "-timeout"
                "${toString cfg.timeoutSeconds}s"
              ];
            }
          ];
        };

        # Registry entry (docs/agents/integration-registry.md step 6): a
        # plain site with no auth of its own, whose page presses buttons that
        # act in the home, so nobody outside the LAN reaches it.
        services.integration = lib.optionalAttrs (options ? services.integration) {
          ${name} = {
            inherit subdomain;
            port = cfg.port;
            vHost.layer = "plain";
            vHost.lanOnly = true;
            monitored = true;
            homepage = {
              icon = "${name}.svg";
              iconFile = "${pkg}/share/television-dashboard/mark.svg";
              description = "The screen of the television";
            };
            checks = [
              {
                # The service answers, and Home Assistant answered it: 503
                # with the reason means the screen shows its last picture.
                name = "Television Dashboard";
                path = "/readyz";
                interval = "60s";
                conditions = healthy ++ [ "[RESPONSE_TIME] < 2000" ];
                alert = "The dashboard of the television is down, or it gets no answer from Home Assistant (its screen keeps the last picture and says so). Check: systemctl status television-dashboard, journalctl -u television-dashboard -n 50";
              }
              {
                name = "Television Dashboard Page";
                path = "/";
                interval = "5m";
                conditions = [
                  "[STATUS] == 200"
                  "[BODY] == pat(*<main class=*)"
                ];
                alert = "The dashboard of the television serves no page at tv.<domain>. Check: journalctl -u television-dashboard -n 50";
              }
            ];
          };
        };
      };
    };
}
