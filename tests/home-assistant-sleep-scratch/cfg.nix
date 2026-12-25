# The sleep detection (modules/nixos/services/home-assistant-sleep.nix) as a
# scratch instance of Home Assistant loads it: the real automations, scripts,
# helpers and sensors of this checkout's evo-x2 configuration, with
# thresholds of one and two minutes so that a night takes minutes; the phone
# replaced by template entities that the driver moves; script.announce by a
# script that writes its message into a helper.
#
# Run by scripts/home-assistant-sleep-scratch.sh, which passes the checkout
# (root), its run directory (runDir, whose desk-state file stands in for the
# the desk witness's) and the loopback port. The output holds the
# configuration (configuration.yaml and custom_templates/) and http, the
# instance's HTTP settings as its own store keeps them, so that it starts on
# the port at once: a YAML http: block would be a trial of five minutes on
# this version (2026.12), unconfirmed with nobody signed in, after which the
# instance reverts to the default port and restarts.
{
  root,
  runDir,
  port,
}:
let
  f = builtins.getFlake ("git+file://" + toString root);
  lib = f.inputs.nixpkgs.lib;
  pkgs = f.inputs.nixpkgs.legacyPackages.x86_64-linux;
  short = {
    services.home-assistant.sleep.settleMinutes = 1;
    services.home-assistant.sleep.confirmMinutes = 2;
    # Three, the least the module allows: the tick counts whole minutes.
    services.home-assistant.sleep.arousalMinutes = 3;
    services.home-assistant.sleep.announceAfterMinutes = 3;
  };
  c = (f.nixosConfigurations.evo-x2.extendModules { modules = [ short ]; }).config;
  cfg = c.services.home-assistant.config;
  person = c.services.home-assistant.sleep.person;
  phone = c.services.home-assistant.phone;
  # The HTTP settings store, rendered by Home Assistant's own store code at
  # the version under test (the module renders the live instance's the same
  # way): a config directory with the YAML migrated and promoted.
  httpStore =
    pkgs.runCommand "home-assistant-sleep-scratch-http-store"
      {
        pythonWithHa = c.services.home-assistant.finalPackage.python3Packages.python.withPackages (ps: [
          ps.homeassistant
        ]);
        script = pkgs.writeText "home-assistant-sleep-scratch-http-store.py" ''
          """Render a Home Assistant HTTP settings store from a YAML-shaped config.

          Usage: python <script> <scratch config dir> <config.json>

          The two steps the http component runs for an http: block (validate
          into the pending slot, then promote to stable), so the output is what
          an admin's confirmation leaves in .storage/http.
          """

          import asyncio
          import json
          import sys
          from pathlib import Path

          from homeassistant.components.http import config as http_config
          from homeassistant.core import HomeAssistant


          async def render(config_dir, yaml_config):
              hass = HomeAssistant(config_dir)
              store = http_config.HTTPConfigStore(hass)
              await store.async_load()
              await store.async_migrate_yaml(yaml_config)
              await store.async_promote_pending()


          config_dir, config_json = sys.argv[1:3]
          yaml_config = json.loads(Path(config_json).read_text())
          asyncio.run(render(config_dir, yaml_config))
          print(json.dumps(json.loads(Path(config_dir, ".storage", "http").read_text()), indent=2))
        '';
      }
      ''
        set -eu
        export HOME=$TMPDIR
        mkdir config
        PYTHONPATH=${c.services.home-assistant.finalPackage.pythonPath} \
          $pythonWithHa/bin/python "$script" "$PWD/config" ${
            pkgs.writeText "http.json" (
              builtins.toJSON {
                server_host = "127.0.0.1";
                server_port = port;
              }
            )
          } > $out
      '';
  pick =
    set: keys: lib.genAttrs keys (k: set.${k} or (throw "services.home-assistant.config lacks ${k}"));
  sleepSensors = lib.filter (s: lib.hasPrefix "sensor.${person}_" (s.default_entity_id or "")) (
    cfg.template.sensor or [ ]
  );
  desk =
    lib.findFirst (s: s.unique_id or "" == "desk_input_age")
      (throw "no desk sensor in services.home-assistant.config")
      (lib.flatten (map (e: e.sensor or [ ]) cfg.command_line));
  stand = name: uid: entity: expr: {
    name = name;
    unique_id = uid;
    default_entity_id = entity;
    state = expr;
  };
  standSensor =
    name: uid: entity: expr: attrs:
    (stand name uid entity expr) // { attributes = attrs; };
in
pkgs.runCommand "home-assistant-sleep-scratch-config" { } ''
  mkdir -p $out/custom_templates
  ln -s ${
    c.environment.etc."home-assistant/custom_templates/sleep.jinja".source
  } $out/custom_templates/sleep.jinja
  ln -s ${
    (pkgs.formats.yaml { }).generate "configuration.yaml" {
      homeassistant = {
        name = "Scratch";
        unit_system = "metric";
        time_zone = "Europe/Warsaw";
        latitude = 52.2297;
        longitude = 21.0122;
        elevation = 100;
      };
      input_select = (pick cfg.input_select [ "${person}_sleep" ]) // {
        scr_zone.options = [
          "home"
          "away"
        ];
      };
      input_datetime = pick cfg.input_datetime [
        "${person}_bedtime"
        "${person}_wake_time"
      ];
      input_boolean = pick cfg.input_boolean [ "sleep_announce_wake" ] // {
        scr_screen.name = "scr screen";
        scr_locked.name = "scr locked";
      };
      input_number = pick cfg.input_number [ "${person}_sleep_stirred" ] // {
        scr_brightness = {
          name = "scr brightness";
          min = 0;
          max = 255;
          step = 1;
          initial = 0;
        };
        scr_confidence = {
          name = "scr confidence";
          min = 0;
          max = 100;
          step = 1;
          initial = 10;
        };
        scr_light = {
          name = "scr light";
          min = 0;
          max = 10;
          step = 1;
          initial = 4;
        };
        scr_segment_end = {
          name = "scr segment end";
          min = 0;
          max = 4102444800;
          step = 1;
          initial = 0;
        };
        scr_segment_start = {
          name = "scr segment start";
          min = 0;
          max = 4102444800;
          step = 1;
          initial = 0;
        };
        scr_segment = {
          name = "scr segment";
          min = 0;
          max = 100000000;
          step = 1;
          initial = 0;
        };
      };
      input_text = {
        scr_app.name = "scr app";
        scr_feed.name = "scr feed";
        scr_activity.name = "scr activity";
        # A helper holds a hundred characters by default on 2026.12; two
        # announcements need more.
        scr_announced = {
          name = "scr announced";
          max = 255;
        };
      };
      script =
        (pick cfg.script [
          "${person}_wake_up"
          "${person}_go_to_sleep"
        ])
        // {
          # One line per announcement: a run counts what was said.
          announce = {
            alias = "announce";
            sequence = [
              {
                action = "input_text.set_value";
                target.entity_id = "input_text.scr_announced";
                data.value = "{{ ((states('input_text.scr_announced') ~ '\n') if has_value('input_text.scr_announced') and states('input_text.scr_announced') | length > 0 else '') }}{{ now().timestamp() | round(0) | int }}: {{ message }}";
              }
            ];
          };
        };
      automation = builtins.filter (a: a.id == "${person}_sleep_tick") cfg.automation;
      template = [
        { sensor = sleepSensors; }
        {
          binary_sensor = [
            (stand "scr interactive" "scr_interactive" "binary_sensor.${phone}_interactive"
              "{{ is_state('input_boolean.scr_screen', 'on') }}"
            )
            (stand "scr locked" "scr_locked" "binary_sensor.${phone}_device_locked"
              "{{ is_state('input_boolean.scr_locked', 'on') }}"
            )
          ];
        }
        {
          sensor = [
            (standSensor "scr brightness" "scr_brightness" "sensor.${phone}_screen_brightness"
              "{{ states('input_number.scr_brightness') | int }}"
              { }
            )
            (standSensor "scr app" "scr_app" "sensor.${phone}_last_used_app"
              "{{ states('input_text.scr_app') }}"
              { }
            )
            (standSensor "scr feed" "scr_feed" "sensor.${phone}_last_update_trigger"
              "{{ states('input_text.scr_feed') }}"
              { }
            )
            (standSensor "scr activity" "scr_activity" "sensor.${phone}_detected_activity"
              "{{ states('input_text.scr_activity') }}"
              { }
            )
            (standSensor "scr confidence" "scr_confidence" "sensor.${phone}_sleep_confidence"
              "{{ states('input_number.scr_confidence') | int }}"
              {
                light = "{{ states('input_number.scr_light') | int }}";
              }
            )
            (standSensor "scr segment" "scr_segment" "sensor.${phone}_sleep_segment"
              "{{ states('input_number.scr_segment') | int }}"
              {
                start = "{{ states('input_number.scr_segment_start') | int * 1000 }}";
                end = "{{ states('input_number.scr_segment_end') | int * 1000 }}";
              }
            )
          ];
        }
        {
          # The phone's zone: home while the helper says so, not home otherwise.
          device_tracker = [
            {
              name = "scr tracker";
              unique_id = "scr_tracker";
              default_entity_id = "device_tracker.${phone}";
              location_accuracy = "{{ 10 }}";
              in_zones = "{{ ['zone.home'] if is_state('input_select.scr_zone', 'home') else [] }}";
            }
          ];
        }
      ];
      command_line = [
        {
          sensor = desk // {
            command = "cat ${runDir}/desk-state 2>/dev/null || echo {}";
          };
        }
      ];
    }
  } $out/configuration.yaml
  ln -s ${httpStore} $out/http
  ln -s ${pkgs.writeText "scratch.json" (builtins.toJSON { inherit person phone; })} $out/scratch.json
''
