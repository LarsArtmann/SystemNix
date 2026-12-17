# Runbook: docs/services/home-assistant.md
#
# Home Assistant health: the body and activity series the phone uploads (the companion
# app reading Health Connect, where openScale writes its weigh-ins) as sensors a person
# can read, and a second dashboard for them.
#
# The app registers its sensors after the device name, in base units and without a state
# class (sensor.<phone>_weight is 114700 g): they get no long-term statistics, and no
# tile shows a number anyone wants to read. This module derives from them and sends
# nothing to the phone:
#   - body sensors in kg and %, each with a state class, so they get long-term statistics
#     and history graphs
#   - the body mass index from that weight and a height set once in Home Assistant
#   - the weight's change and mean over seven days, and its change over four weeks
#   - the day's steps as a sensor of their own, the tile of the Overview
#     (services.home-assistant.overview)
#   - the YAML dashboard "Health" (https://hass.home.lan/health-overview): its own file and sidebar
#     entry beside the energy dashboard, so the two never share a rendered file
_: {
  flake.nixosModules.home-assistant-health =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      cfg = config.services.home-assistant.health;
      ha = config.services.home-assistant;
      phoneSensor = suffix: "sensor.${cfg.phone}_${suffix}";
      dashboardId = "health-overview";
      dashboardFile = "${dashboardId}.yaml";

      # Jinja for a sensor derived from one numeric phone sensor: the value is divided by
      # `scale` and rounded to `digits` decimals (none at 0). A source that is unknown,
      # unavailable, missing or not a number renders `none`, which the template sensor
      # publishes as unknown, never as a zero that reads like a measurement.
      derivedState =
        {
          source,
          scale ? "1",
          digits ? 1,
        }:
        let
          rounding = if digits == 0 then "round(0) | int" else "round(${toString digits})";
        in
        "{% set value = states('${source}') | float(none) %}{{ (value / (${scale})) | ${rounding} if value is not none else none }}";

      # The phone's height (metres) when Health Connect has one; else the height the owner
      # set once in the "Body height" helper (centimetres); else no height and the index
      # stays unknown. float(0) here on purpose: an unknown helper must not be divided.
      bodyMassIndexState = ''
        {% set weight = states('sensor.body_weight') | float(none) -%}
        {% set metres = states('${phoneSensor "height"}') | float(none) -%}
        {% if not metres %}{% set metres = (states('input_number.body_height') | float(0)) / 100 %}{% endif -%}
        {{ (weight / (metres * metres)) | round(1) if weight is not none and metres > 0 else none }}'';

      # The weigh-in time is the phone sensor's `date` attribute: the moment the scale
      # sync wrote the sample. Not `last_changed`: Home Assistant sets that to the
      # restart second for every restored state, so the sensor read the restart for the
      # whole first night (2026-12-15T21:14:58Z was a restart, the weigh-in was 01:15Z).
      lastWeighedState = ''
        {% set weighed = state_attr('${phoneSensor "weight"}', 'date') -%}
        {{ (weighed | as_datetime | as_local).isoformat() if weighed is string and weighed is match('^\d{4}-\d{2}-\d{2}T') and states('${phoneSensor "weight"}') not in ['unknown', 'unavailable'] else none }}'';

      templateSensors =
        map
          (
            sensor:
            (builtins.removeAttrs sensor [
              "source"
              "scale"
              "digits"
              "noStateClass"
            ])
            // {
              state =
                sensor.state or (derivedState (builtins.intersectAttrs (lib.functionArgs derivedState) sensor));
            }
            // lib.optionalAttrs (!(sensor.noStateClass or false)) {
              state_class = sensor.state_class or "measurement";
            }
          )
          [
            {
              name = "Body weight";
              unique_id = "health_body_weight";
              default_entity_id = "sensor.body_weight";
              icon = "mdi:scale-bathroom";
              unit_of_measurement = "kg";
              source = phoneSensor "weight";
              scale = "1000";
            }
            {
              name = "Body mass index";
              unique_id = "health_body_mass_index";
              default_entity_id = "sensor.body_mass_index";
              icon = "mdi:human-male-height";
              state = bodyMassIndexState;
            }
            {
              name = "Body fat";
              unique_id = "health_body_fat";
              default_entity_id = "sensor.body_fat";
              icon = "mdi:percent-outline";
              unit_of_measurement = "%";
              source = phoneSensor "body_fat";
            }
            {
              name = "Body water";
              unique_id = "health_body_water";
              default_entity_id = "sensor.body_water";
              icon = "mdi:water";
              unit_of_measurement = "kg";
              source = phoneSensor "body_water_mass";
              scale = "1000";
            }
            {
              name = "Lean body mass";
              unique_id = "health_lean_body_mass";
              default_entity_id = "sensor.lean_body_mass";
              icon = "mdi:human-male";
              unit_of_measurement = "kg";
              source = phoneSensor "lean_body_mass";
              scale = "1000";
            }
            {
              name = "Bone mass";
              unique_id = "health_bone_mass";
              default_entity_id = "sensor.bone_mass";
              icon = "mdi:bone";
              unit_of_measurement = "kg";
              source = phoneSensor "bone_mass";
              scale = "1000";
            }
            {
              name = "Basal metabolic rate";
              unique_id = "health_basal_metabolic_rate";
              default_entity_id = "sensor.basal_metabolic_rate";
              icon = "mdi:fire";
              unit_of_measurement = "kcal/day";
              source = phoneSensor "basal_metabolic_rate";
              digits = 0;
            }
            # Calories in kcal as the phone counts them: the phone's own sensors carry the
            # energy device class, which Home Assistant converts to kWh.
            {
              name = "Active calories";
              unique_id = "health_active_calories";
              default_entity_id = "sensor.active_calories";
              icon = "mdi:run";
              unit_of_measurement = "kcal";
              source = phoneSensor "total_active_calories_burned";
              digits = 0;
              state_class = "total_increasing";
            }
            {
              name = "Total calories";
              unique_id = "health_total_calories";
              default_entity_id = "sensor.total_calories";
              icon = "mdi:fire";
              unit_of_measurement = "kcal";
              source = phoneSensor "total_calories_burned";
              digits = 0;
              state_class = "total_increasing";
            }
            # The day's steps as the phone counts them. The phone's own sensor carries no
            # state class and shows the device's name on a tile; this one gets long-term
            # statistics and a name that fits the Overview's tile.
            {
              name = "Steps";
              unique_id = "health_steps";
              default_entity_id = "sensor.steps";
              icon = "mdi:walk";
              unit_of_measurement = "steps";
              source = phoneSensor "daily_steps";
              digits = 0;
              state_class = "total_increasing";
            }
            {
              name = "Last weighed";
              unique_id = "health_last_weighed";
              default_entity_id = "sensor.last_weighed";
              icon = "mdi:calendar-clock";
              device_class = "timestamp";
              noStateClass = true;
              state = lastWeighedState;
            }
          ];

      # The statistics sensor samples the recorded history of its source at start, so a
      # window survives a restart as long as the recorder keeps it (365 days here). A
      # window shows less than its full length until the source has recorded that long.
      sevenDays = {
        hours = 168;
      };
      fourWeeks = {
        days = 28;
      };
      # Entity id Home Assistant derives from a name (homeassistant/helpers/typing.py
      # slugify, for the names used here): lower case, every other character an
      # underscore.
      slug =
        name:
        lib.concatMapStrings (
          character: (if builtins.match "[A-Za-z0-9]" character != null then lib.toLower character else "_")
        ) (lib.strings.stringToCharacters name);
      statisticsSensorsRaw = [
        {
          platform = "statistics";
          name = "Weight change in 7 days";
          entityId = "sensor.weight_change_in_7_days";
          unique_id = "health_weight_change_7_days";
          entity_id = "sensor.body_weight";
          state_characteristic = "change";
          max_age = sevenDays;
          precision = 1;
          icon = "mdi:trending-down";
        }
        {
          platform = "statistics";
          name = "Weight 7-day average";
          entityId = "sensor.weight_7_day_average";
          unique_id = "health_weight_7_day_average";
          entity_id = "sensor.body_weight";
          state_characteristic = "mean";
          max_age = sevenDays;
          precision = 1;
          icon = "mdi:chart-histogram";
        }
        {
          platform = "statistics";
          name = "Weight change in 28 days";
          entityId = "sensor.weight_change_in_28_days";
          unique_id = "health_weight_change_28_days";
          entity_id = "sensor.body_weight";
          state_characteristic = "change";
          max_age = fourWeeks;
          precision = 1;
          icon = "mdi:calendar-month";
        }
        {
          platform = "statistics";
          name = "Body fat change in 7 days";
          entityId = "sensor.body_fat_change_in_7_days";
          unique_id = "health_body_fat_change_7_days";
          entity_id = "sensor.body_fat";
          state_characteristic = "change";
          max_age = sevenDays;
          precision = 1;
          icon = "mdi:trending-down";
        }
      ];
      # The statistics platform's schema takes neither an icon nor a default entity id
      # (the build-time gate rejects both), so those two stay here for the dashboard
      # and the entity check.
      statisticsSensors = map (
        sensor:
        builtins.removeAttrs sensor [
          "icon"
          "entityId"
        ]
      ) statisticsSensorsRaw;

      # `min: 0` and NO `initial`: 0 centimetres means "not set" and the index
      # stays unknown for it. A configured `initial` is assigned in
      # input_number/entity.py `__init__`, which makes `async_added_to_hass`
      # return before it reads the restored value: every restart then reset a
      # value set in the UI to `initial` (183 -> 0 on 2026-12-16 22:17 and held
      # at 0 through the 2026-12-17 restart). Without `initial` Home Assistant
      # restores the last value, and with none to restore falls back to the
      # minimum, 0. Without `initial` and with a floor of 50 the first start
      # read 50 cm and the index was 458.8 for the first night (2026-12-15).
      heightHelper = {
        name = "Body height";
        min = 0;
        max = 250;
        step = 1;
        unit_of_measurement = "cm";
        mode = "box";
        icon = "mdi:human-male-height";
      };

      heading = text: {
        type = "heading";
        heading = text;
        heading_style = "title";
      };
      tile = entity: name: {
        type = "tile";
        inherit entity name;
      };
      # A tile with its own icon, for entities whose platform has no icon key.
      iconTile = entity: name: icon: {
        type = "tile";
        inherit entity name icon;
      };
      # A section: its heading, then tiles two per row on a desktop.
      grid = cards: {
        type = "grid";
        inherit cards;
        grid_options = {
          columns = 12;
          rows = 1 + (builtins.length cards) / 2;
        };
      };
      statGraph = title: period: statTypes: entities: {
        type = "statistics-graph";
        inherit title entities period;
        stat_types = statTypes;
      };
      namedEntity = entity: name: { inherit entity name; };
      weightSeries = namedEntity "sensor.body_weight" "Weight";
      graphSection = title: period: statTypes: entities: {
        type = "grid";
        cards = [ (statGraph title period statTypes entities) ];
        grid_options = {
          columns = 12;
          rows = 6;
        };
      };

      phoneBinarySensor = suffix: "binary_sensor.${cfg.phone}_${suffix}";
      healthDashboard = {
        title = "Health";
        views = [
          {
            title = "Body";
            type = "sections";
            sections = [
              (grid [
                (heading "Today")
                (tile "sensor.body_weight" "Weight")
                (tile "sensor.body_mass_index" "Body mass index")
                (tile "sensor.body_fat" "Body fat")
                (tile "sensor.body_water" "Body water")
                (tile "sensor.lean_body_mass" "Lean body mass")
                (tile "sensor.bone_mass" "Bone mass")
              ])
              (grid [
                (heading "Trend")
                (iconTile "sensor.weight_change_in_7_days" "Weight change, 7 days" "mdi:trending-down")
                (iconTile "sensor.weight_7_day_average" "Weight, 7-day average" "mdi:chart-histogram")
                (iconTile "sensor.weight_change_in_28_days" "Weight change, 28 days" "mdi:calendar-month")
                (iconTile "sensor.body_fat_change_in_7_days" "Body fat change, 7 days" "mdi:trending-down")
                (tile "sensor.last_weighed" "Last weighed")
                (tile "input_number.body_height" "Body height")
              ])
              (graphSection "Weight by week" "week"
                [ "mean" ]
                [
                  weightSeries
                  (namedEntity "sensor.weight_7_day_average" "7-day average")
                ]
              )
              (graphSection "Weight by month" "month" [ "mean" ] [ weightSeries ])
              (graphSection "Body composition by month" "month"
                [ "mean" ]
                [
                  weightSeries
                  (namedEntity "sensor.lean_body_mass" "Lean body mass")
                  (namedEntity "sensor.body_water" "Body water")
                  (namedEntity "sensor.bone_mass" "Bone mass")
                ]
              )
              (graphSection "Body fat by month" "month"
                [ "mean" ]
                [
                  (namedEntity "sensor.body_fat" "Body fat")
                ]
              )
            ];
          }
          {
            title = "Activity";
            type = "sections";
            sections = [
              (grid [
                (heading "Today")
                (tile (phoneSensor "daily_steps") "Steps")
                (tile (phoneSensor "daily_distance") "Distance")
                (tile "sensor.active_calories" "Active calories")
                (tile "sensor.total_calories" "Total calories")
                (tile "sensor.basal_metabolic_rate" "Basal metabolic rate")
                (tile (phoneSensor "daily_floors") "Floors")
              ])
              (graphSection "Steps by day" "week"
                [ "change" ]
                [
                  (namedEntity (phoneSensor "daily_steps") "Steps")
                ]
              )
              (graphSection "Distance by day" "week"
                [ "change" ]
                [
                  (namedEntity (phoneSensor "daily_distance") "Distance")
                ]
              )
              (graphSection "Active calories by day" "week"
                [ "change" ]
                [
                  (namedEntity "sensor.active_calories" "Active calories")
                ]
              )
            ];
          }
          {
            title = "Phone";
            type = "sections";
            sections = [
              (grid [
                (heading "The phone that reports")
                (tile (phoneSensor "battery_level") "Battery")
                (tile (phoneBinarySensor "is_charging") "Charging")
                (tile (phoneSensor "network_type") "Connection")
                (tile (phoneSensor "detected_activity") "Detected activity")
                (tile (phoneSensor "current_version") "Companion app")
              ])
              {
                type = "grid";
                cards = [
                  {
                    type = "markdown";
                    title = "Data source";
                    content = ''
                      Last report from the phone **{{ relative_time(states.sensor.${cfg.phone}_last_update_trigger.last_updated) }}**.

                      The body values come from Health Connect on the phone (openScale writes its weigh-ins there) through the Home Assistant companion app. This dashboard reads them; nothing here writes to the phone.'';
                  }
                ];
                grid_options = {
                  columns = 12;
                  rows = 3;
                };
              }
            ];
          }
        ];
      };
      dashboardYaml = (pkgs.formats.yaml { }).generate dashboardFile healthDashboard;

      # Every entity id the dashboard names, wherever it sits in the structure.
      collectEntities =
        value:
        if builtins.isAttrs value then
          lib.optional (builtins.isString (value.entity or null)) value.entity
          ++ lib.concatMap collectEntities (builtins.attrValues value)
        else if builtins.isList value then
          lib.concatMap collectEntities value
        else
          [ ];
      dashboardEntities = lib.unique (collectEntities healthDashboard);
      moduleEntities =
        (map (sensor: sensor.default_entity_id) templateSensors)
        ++ (map (sensor: sensor.entityId) statisticsSensorsRaw)
        ++ [ "input_number.body_height" ];
      misnamedStatisticsSensors = lib.filter (
        sensor: sensor.entityId != "sensor.${slug sensor.name}"
      ) statisticsSensorsRaw;
      isPhoneEntity =
        entity:
        lib.any (prefix: lib.hasPrefix prefix entity) [
          "sensor.${cfg.phone}_"
          "binary_sensor.${cfg.phone}_"
        ];
      unknownDashboardEntities = lib.filter (entity: !isPhoneEntity entity) (
        lib.subtractLists moduleEntities dashboardEntities
      );

      healthConfig = {
        template.sensor = templateSensors;
        sensor = statisticsSensors;
        input_number.body_height = heightHelper;
        lovelace.dashboards.${dashboardId} = {
          mode = "yaml";
          filename = dashboardFile;
          title = "Health";
          icon = "mdi:heart-pulse";
          show_in_sidebar = true;
          require_admin = false;
        };
      };
    in
    {
      options.services.home-assistant.health = {
        enable = lib.mkEnableOption "the Health dashboard and the body sensors derived from the phone's Health Connect upload";
        phone = lib.mkOption {
          type = lib.types.strMatching "[a-z0-9_]+";
          default = "motorola_edge_60";
          description = "Entity id part of the phone in Home Assistant: its sensors are sensor.<phone>_<name>.";
        };
      };

      config = lib.mkIf cfg.enable {
        assertions = [
          {
            assertion = config.services.home-assistant.enable;
            message = "services.home-assistant.health needs services.home-assistant.";
          }
          {
            assertion = misnamedStatisticsSensors == [ ];
            message = "services.home-assistant.health: a statistics sensor's entityId is not the entity id Home Assistant derives from its name: ${
              builtins.concatStringsSep ", " (map (sensor: sensor.name) misnamedStatisticsSensors)
            }";
          }
          {
            # The body mass index divides the weight by the helper's value and treats 0
            # as "not set". `initial` must stay absent: a configured initial makes
            # Home Assistant skip the restored value and reset the helper to initial at
            # every start; without it the helper restores the last value and falls back
            # to its minimum, which must be 0.
            assertion = heightHelper.min == 0 && !(heightHelper ? initial);
            message = "services.home-assistant.health: input_number.body_height needs min = 0 and no initial (with initial set Home Assistant never restores a value set in the UI and resets it at every start; without it the helper starts at its minimum, 0, until a value is set)";
          }
          {
            assertion = unknownDashboardEntities == [ ];
            message = "services.home-assistant.health: the Health dashboard names an entity this module neither defines nor reads from the phone: ${builtins.concatStringsSep ", " unknownDashboardEntities}";
          }
        ];

        services.home-assistant.config = healthConfig;

        environment.etc."home-assistant/${dashboardFile}".source = dashboardYaml;

        systemd.services.home-assistant.preStart = ''
          if [ ! -e ${ha.configDir}/${dashboardFile} ] || [ -L ${ha.configDir}/${dashboardFile} ]; then
            ln -sfn /etc/home-assistant/${dashboardFile} ${ha.configDir}/${dashboardFile}
          fi
        '';
      };
    };
}
