# Runbook: docs/services/home-assistant.md
#
# Home Assistant sleep: the bedtime, the wake-up time and the time in bed of one
# person, read from what the phone does, and stops doing, at night; a dashboard
# for them; and a wake-up the speaker can say.
#
# The phone is the only witness, so the detection is honest about what a phone
# can show. A phone that lies untouched is all a night has in common with an
# evening on the sofa without it, and the sleep classification Android reports
# was 85 out of 100 at 18:54 one evening while its owner sat awake. So:
#   - the logic is one Jinja file (custom_templates/sleep.jinja), a pure function
#     of what the instance sees and of a clock handed to it, so a recorded night
#     can run through the same code on the same engine
#   - the state has three values: awake, settling (the phone has been quiet for
#     the settle minutes: maybe a night) and asleep (quiet for the confirm
#     minutes: the house's working definition of sleep)
#   - nothing is said at bedtime: it is known only in hindsight. The one spoken
#     thing is the wake-up, and only after a confirmed night
#   - the announcement is off until its toggle is switched on in the dashboard
#   - nothing here writes to the phone
_: {
  flake.nixosModules.home-assistant-sleep =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      cfg = config.services.home-assistant.sleep;
      ha = config.services.home-assistant;
      inherit (cfg) person;
      phone = ha.phone;
      speech = ha.announcements;
      label = lib.toUpper (builtins.substring 0 1 person) + builtins.substring 1 (-1) person;

      sleepState = "input_select.${person}_sleep";
      bedtimeHelper = "input_datetime.${person}_bedtime";
      wakeHelper = "input_datetime.${person}_wake_time";
      # Helper and script keys carry the bare name (Home Assistant derives
      # the entity id from it: a key with a dot in it is an invalid slug).
      announceToggleName = "sleep_announce_wake";
      announceToggle = "input_boolean.${announceToggleName}";
      wakeScriptName = "${person}_wake_up";
      sleepScriptName = "${person}_go_to_sleep";
      wakeScript = "script.${wakeScriptName}";
      sleepScript = "script.${sleepScriptName}";

      # The logic: linked into the instance and imported by the templates
      # below. Read here for the assertion that the names the templates call
      # exist, so an edited file cannot fail at the first minute of the night.
      jinjaFile = ./home-assistant-sleep.jinja;
      jinja = builtins.readFile jinjaFile;

      clockType = lib.types.strMatching "([01][0-9]|2[0-3]):[0-5][0-9]:[0-5][0-9]";

      importSleep = ''
        {% import 'sleep.jinja' as sleep %}
      '';
      # The thresholds as the macros take them.
      thresholds = ''
        {
          "settle": ${toString cfg.settleMinutes},
          "confirm": ${toString cfg.confirmMinutes},
          "night_start": "${cfg.nightStart}",
          "earliest": "${cfg.earliestWake}",
          "day": "${cfg.dayStart}"
        }
      '';

      # A helper that has never held a time reads midnight of the day the
      # instance started on (an input_datetime without initial starts there,
      # not at unknown), so exactly midnight is shown as no time.
      timestampOf = entity: ''
        {% set stored = states('${entity}') | as_datetime %}
        {{ (stored | as_local).isoformat() if stored is not none and (stored | as_local).strftime("%H:%M:%S") != "00:00:00" else none }}
      '';

      templateSensors = [
        {
          name = "${label} bedtime";
          default_entity_id = "sensor.${person}_bedtime";
          device_class = "timestamp";
          state = timestampOf bedtimeHelper;
        }
        {
          name = "${label} wake-up";
          default_entity_id = "sensor.${person}_wake_time";
          device_class = "timestamp";
          state = timestampOf wakeHelper;
        }
        {
          # Minutes since the bedtime while settling or asleep; the length of
          # the last period once awake; nothing without both times.
          name = "${label} time in bed";
          default_entity_id = "sensor.${person}_time_in_bed";
          unit_of_measurement = "min";
          state_class = "measurement";
          icon = "mdi:bed-clock";
          state = ''
            {% set bedtime = states('${bedtimeHelper}') | as_datetime %}
            {% set end = states('${wakeHelper}') | as_datetime if is_state('${sleepState}', 'awake') else now() %}
            {{ ((end | as_local - bedtime | as_local).total_seconds() / 60) | round(0) if bedtime is not none and end is not none and (end | as_local) > (bedtime | as_local) else none }}
          '';
        }
        {
          # A constant, written once when the instance starts: its last change
          # is the start, which tells a real change of the phone from the
          # write every entity gets at a start.
          name = "${label} sleep instance";
          default_entity_id = "sensor.${person}_sleep_instance";
          state = ''{{ "started" }}'';
        }
      ];

      helpers = {
        input_select."${person}_sleep" = {
          name = "${label}: sleep";
          options = [
            "awake"
            "settling"
            "asleep"
          ];
          icon = "mdi:bed";
        };
        # Both restore their last value: neither carries an initial, so a
        # restart inside a night keeps the times of that night.
        input_datetime."${person}_bedtime" = {
          name = "${label}: bedtime";
          has_date = true;
          has_time = true;
          icon = "mdi:bed-clock";
        };
        input_datetime."${person}_wake_time" = {
          name = "${label}: wake-up time";
          has_date = true;
          has_time = true;
          icon = "mdi:weather-sunny";
        };
      };

      nowTimestamp = "{{ as_timestamp(now()) }}";
      setHelper = entity: timestamp: {
        action = "input_datetime.set_datetime";
        target.entity_id = entity;
        data.timestamp = timestamp;
      };
      setState = value: {
        action = "input_select.select_option";
        target.entity_id = sleepState;
        data.option = value;
      };

      scripts = {
        # Ends a period: records the wake-up time and, when the toggle is on,
        # says the message. A call from the dashboard or the tag has no source.
        ${wakeScriptName} = {
          alias = "${label}: wake up now";
          description = "Ends the sleep period: records the wake-up time and, when the toggle is on, speaks the wake-up message on the speaker.";
          icon = "mdi:weather-sunny";
          mode = "single";
          fields.source = {
            name = "Source";
            description = "What ended the period: manual, phone or left.";
            required = false;
            selector.text.type = "text";
          };
          sequence = [
            {
              variables = {
                source = ''{{ source | default("manual") }}'';
                slept = "{{ ((as_timestamp(now()) - (states('${bedtimeHelper}') | as_datetime | as_local | as_timestamp)) / 60) | round(0) | int(0) if is_state('${sleepState}', 'settling') or is_state('${sleepState}', 'asleep') else 0 }}";
              };
            }
            (setHelper wakeHelper nowTimestamp)
            (setState "awake")
          ]
          ++ lib.optionals speech.enable [
            {
              "if" = [
                {
                  condition = "state";
                  entity_id = announceToggle;
                  state = "on";
                }
              ];
              "then" = [
                {
                  action = "script.announce";
                  data.message = cfg.wakeMessage;
                }
              ];
            }
          ];
        };
        # Starts a period by hand: the bedtime is now and the state is asleep
        # at once, without the settling.
        ${sleepScriptName} = {
          alias = "${label}: sleep now";
          description = "Starts a sleep period by hand: the bedtime is now and the state is asleep at once.";
          icon = "mdi:bed";
          mode = "single";
          sequence = [
            (setHelper bedtimeHelper nowTimestamp)
            (setState "asleep")
          ];
        };
      };

      # Home Assistant derives an automation's entity id from its alias, not
      # from `id` (a scratch instance, 2026-12-17: "Lars: the phone in use
      # while in bed" was automation.lars_the_phone_in_use_while_in_bed), so
      # each alias is the entity id the runbook names.
      automations = [
        {
          id = "${person}_sleep_tick";
          alias = "${label}: sleep tick";
          description = "Every minute: settles a quiet evening, moves the bedtime, confirms the night, ends it at the day start.";
          mode = "single";
          triggers = [
            {
              trigger = "time_pattern";
              minutes = "/1";
            }
          ];
          actions = [
            {
              variables.verdict = "${importSleep}{{ sleep.tick(sleep.observe('${phone}', '${person}') | from_json, ${thresholds}) | from_json }}";
            }
            {
              choose = [
                {
                  conditions = [
                    {
                      condition = "template";
                      value_template = "{{ verdict.decision == 'settle' }}";
                    }
                  ];
                  sequence = [
                    (setHelper bedtimeHelper "{{ verdict.bedtime }}")
                    (setState "settling")
                  ];
                }
                {
                  conditions = [
                    {
                      condition = "template";
                      value_template = "{{ verdict.decision == 'bedtime' }}";
                    }
                  ];
                  sequence = [ (setHelper bedtimeHelper "{{ verdict.bedtime }}") ];
                }
                {
                  conditions = [
                    {
                      condition = "template";
                      value_template = "{{ verdict.decision == 'asleep' }}";
                    }
                  ];
                  sequence = [ (setState "asleep") ];
                }
                {
                  # The phone was unlocked, or changed its app: the night is
                  # over without an event, and the time of that use is the
                  # wake-up time.
                  conditions = [
                    {
                      condition = "template";
                      value_template = "{{ verdict.decision == 'interrupted' }}";
                    }
                  ];
                  sequence = [
                    (setHelper wakeHelper "{{ verdict.bedtime }}")
                    (setState "awake")
                  ];
                }
                {
                  # A night that ran into the day start has no wake-up time:
                  # the helper keeps what it held.
                  conditions = [
                    {
                      condition = "template";
                      value_template = "{{ verdict.decision == 'day' }}";
                    }
                  ];
                  sequence = [ (setState "awake") ];
                }
              ];
            }
          ];
        }
        {
          id = "${person}_sleep_activity";
          alias = "${label}: sleep activity";
          description = "An unlock, a screen on for two minutes or leaving home while settling or asleep: the wake-up after a confirmed night at or after the earliest wake time, otherwise a silent end.";
          mode = "single";
          triggers = [
            {
              trigger = "state";
              entity_id = "binary_sensor.${phone}_device_locked";
              to = "off";
              id = "phone";
            }
            {
              trigger = "state";
              entity_id = "binary_sensor.${phone}_interactive";
              to = "on";
              for = "00:02:00";
              id = "phone";
            }
            {
              trigger = "state";
              entity_id = "device_tracker.${phone}";
              to = "not_home";
              for = "00:15:00";
              id = "left";
            }
          ];
          conditions = [
            {
              condition = "state";
              entity_id = sleepState;
              state = [
                "settling"
                "asleep"
              ];
            }
          ];
          actions = [
            {
              variables.verdict = ''${importSleep}{{ sleep.wake({ "at": as_timestamp(now()), "state": states('${sleepState}') }, ${thresholds}) | from_json }}'';
            }
            {
              choose = [
                {
                  conditions = [
                    {
                      condition = "template";
                      value_template = "{{ verdict.decision == 'wake' }}";
                    }
                  ];
                  sequence = [
                    {
                      action = wakeScript;
                      data.source = "{{ trigger.id }}";
                    }
                  ];
                }
              ];
              default = [
                (setHelper wakeHelper nowTimestamp)
                (setState "awake")
              ];
            }
          ];
        }
      ]
      ++ lib.optionals (cfg.tagId != null) [
        {
          id = "${person}_sleep_tag";
          alias = "${label}: sleep tag";
          description = "The tag by the bed: asleep at once while awake, awake at once otherwise.";
          mode = "single";
          triggers = [
            {
              trigger = "tag";
              tag_id = cfg.tagId;
            }
          ];
          actions = [
            {
              choose = [
                {
                  conditions = [
                    {
                      condition = "state";
                      entity_id = sleepState;
                      state = [
                        "settling"
                        "asleep"
                      ];
                    }
                  ];
                  sequence = [
                    {
                      action = wakeScript;
                      data.source = "manual";
                    }
                  ];
                }
              ];
              default = [ { action = sleepScript; } ];
            }
          ];
        }
      ];

      heading = text: {
        type = "heading";
        heading = text;
        heading_style = "title";
      };
      tile = entity: name: {
        type = "tile";
        inherit entity name;
      };
      grid = cards: {
        type = "grid";
        inherit cards;
        grid_options = {
          columns = 12;
          rows = 1 + (builtins.length cards) / 2;
        };
      };
      button = entity: name: {
        type = "button";
        inherit entity name;
        tap_action.action = "toggle";
      };
      sleepDashboard = {
        title = "Sleep";
        views = [
          {
            title = "Sleep";
            type = "sections";
            sections = [
              (grid [
                (heading "The night")
                (tile sleepState "Sleep")
                (tile "sensor.${person}_bedtime" "Bedtime")
                (tile "sensor.${person}_wake_time" "Wake-up")
                (tile "sensor.${person}_time_in_bed" "Time in bed")
              ])
              (grid (
                [
                  (heading "By hand")
                  (button sleepScript "Sleep now")
                  (button wakeScript "Wake up now")
                ]
                ++ lib.optionals speech.enable [ (tile announceToggle "Say the wake-up on the speaker") ]
              ))
              {
                type = "grid";
                cards = [
                  {
                    type = "history-graph";
                    title = "The sleep state, two days";
                    entities = [
                      {
                        entity = sleepState;
                        name = "Sleep";
                      }
                    ];
                    hours_to_show = 48;
                  }
                ];
                grid_options = {
                  columns = 12;
                  rows = 4;
                };
              }
              {
                type = "grid";
                cards = [
                  {
                    type = "markdown";
                    title = "How it reads the night";
                    content = ''
                      The phone is the only witness.

                      - **Settling** {{ relative_time(states.${sleepState}.last_changed) if is_state('${sleepState}', 'settling') else "begins" }} when the phone has been quiet for ${toString cfg.settleMinutes} minutes after ${lib.removeSuffix ":00" cfg.nightStart}, at home, with no display showing.
                      - **Asleep** follows ${toString cfg.confirmMinutes} minutes after a bedtime that lies between ${lib.removeSuffix ":00" cfg.nightStart} and ${lib.removeSuffix ":00" cfg.earliestWake}.
                      - **Wake-up** is the first use of the phone after ${lib.removeSuffix ":00" cfg.earliestWake}, or leaving home. A quiet period that was not confirmed ends without a word, as does a night without a wake-up at ${lib.removeSuffix ":00" cfg.dayStart}.

                      ${lib.optionalString speech.enable "The speaker says the wake-up only while **Say the wake-up on the speaker** is on."}"
                    '';
                  }
                ];
                grid_options = {
                  columns = 12;
                  rows = 5;
                };
              }
            ];
          }
        ];
      };
      dashboardId = lib.removePrefix "/" cfg.dashboardPath;
      dashboardFile = "${dashboardId}.yaml";

      collectEntities =
        value:
        if builtins.isAttrs value then
          lib.optional (builtins.isString (value.entity or null)) value.entity
          ++ lib.concatMap collectEntities (builtins.attrValues value)
        else if builtins.isList value then
          lib.concatMap collectEntities value
        else
          [ ];
      dashboardEntities = lib.unique (collectEntities sleepDashboard);
      moduleEntities =
        (map (sensor: sensor.default_entity_id) templateSensors)
        ++ [
          sleepState
          wakeScript
          sleepScript
        ]
        ++ lib.optionals speech.enable [ announceToggle ];
      unknownDashboardEntities = lib.subtractLists moduleEntities dashboardEntities;
      missingMacros = lib.filter (macro: !lib.hasInfix "{% macro ${macro}(" jinja) [
        "observe"
        "tick"
        "wake"
      ];

      sleepConfig = {
        template.sensor = templateSensors;
        input_select = helpers.input_select;
        input_datetime = helpers.input_datetime;
        script = scripts;
        automation = automations;
        lovelace.dashboards.${dashboardId} = {
          mode = "yaml";
          filename = dashboardFile;
          title = "Sleep";
          icon = "mdi:bed";
          show_in_sidebar = true;
          require_admin = false;
        };
      }
      // lib.optionalAttrs speech.enable {
        input_boolean.${announceToggleName} = {
          name = "Say the wake-up on the speaker";
          icon = "mdi:speaker-wireless";
        };
      };
    in
    {
      options.services.home-assistant.sleep = {
        enable = lib.mkEnableOption "the sleep detection, the Sleep dashboard and the wake-up announcement";
        person = lib.mkOption {
          type = lib.types.strMatching "[a-z]+";
          default = "lars";
          description = "Entity id prefix of the person: input_select.<person>_sleep and sensor.<person>_bedtime.";
        };
        settleMinutes = lib.mkOption {
          type = lib.types.ints.between 1 180;
          default = 20;
          description = "Minutes the phone must be quiet, inside the night window, before a period begins.";
        };
        confirmMinutes = lib.mkOption {
          type = lib.types.ints.between 2 720;
          default = 120;
          description = "Minutes after the bedtime, without the phone unlocked or its app changed, before the period counts as sleep.";
        };
        nightStart = lib.mkOption {
          type = clockType;
          default = "20:00:00";
          description = "Clock from which a quiet phone may begin a night.";
        };
        earliestWake = lib.mkOption {
          type = clockType;
          default = "05:00:00";
          description = "Clock from which a use of the phone counts as the wake-up. Before it the period only ends. A night must begin before this clock to be confirmed.";
        };
        dayStart = lib.mkOption {
          type = clockType;
          default = "14:00:00";
          description = "Clock at which a period still open ends, without a wake-up time.";
        };
        wakeMessage = lib.mkOption {
          type = lib.types.str;
          default = "Good morning. It is {{ now().strftime('%H:%M') }}. You were in bed for {{ (slept / 60) | int }} hours and {{ (slept % 60) | int }} minutes.";
          description = "What the speaker says at the wake-up. A Jinja template: `slept` is the minutes in bed and `source` is what ended the period.";
        };
        tagId = lib.mkOption {
          type = lib.types.nullOr (lib.types.strMatching "[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}");
          default = null;
          description = "Id of the NFC tag by the bed, as it stands in Home Assistant's tag list: a scan starts a period while awake and ends one otherwise. Null for no tag.";
        };
        # Read only, for the main module's Overview: the tile of the sleep
        # state and the shortcut to the Sleep dashboard.
        stateEntity = lib.mkOption {
          type = lib.types.str;
          readOnly = true;
          default = "input_select.${cfg.person}_sleep";
          description = "Read only: the entity id of the sleep state (awake, settling, asleep).";
        };
        dashboardPath = lib.mkOption {
          type = lib.types.strMatching "/.*";
          readOnly = true;
          default = "/sleep-overview";
          description = "Read only: the path of the Sleep dashboard.";
        };
      };

      config = lib.mkIf cfg.enable {
        assertions = [
          {
            assertion = config.services.home-assistant.enable;
            message = "services.home-assistant.sleep needs services.home-assistant.";
          }
          {
            assertion = cfg.confirmMinutes > cfg.settleMinutes;
            message = "services.home-assistant.sleep: confirmMinutes (${toString cfg.confirmMinutes}) must be greater than settleMinutes (${toString cfg.settleMinutes}).";
          }
          {
            assertion = cfg.earliestWake < cfg.dayStart && cfg.dayStart < cfg.nightStart;
            message = "services.home-assistant.sleep: the clocks must be ordered earliestWake < dayStart < nightStart (${cfg.earliestWake}, ${cfg.dayStart}, ${cfg.nightStart}).";
          }
          {
            assertion = unknownDashboardEntities == [ ];
            message = "services.home-assistant.sleep: the Sleep dashboard names an entity this module does not define: ${builtins.concatStringsSep ", " unknownDashboardEntities}";
          }
          {
            assertion = missingMacros == [ ];
            message = "services.home-assistant.sleep: home-assistant-sleep.jinja lacks a macro the templates call: ${builtins.concatStringsSep ", " missingMacros}";
          }
        ];

        services.home-assistant.config = sleepConfig;

        environment.etc = {
          "home-assistant/${dashboardFile}".source =
            (pkgs.formats.yaml { }).generate dashboardFile
              sleepDashboard;
          "home-assistant/custom_templates/sleep.jinja".source = jinjaFile;
        };

        systemd.services.home-assistant.preStart = ''
          if [ ! -e ${ha.configDir}/${dashboardFile} ] || [ -L ${ha.configDir}/${dashboardFile} ]; then
            ln -sfn /etc/home-assistant/${dashboardFile} ${ha.configDir}/${dashboardFile}
          fi
          mkdir -p ${ha.configDir}/custom_templates
          if [ ! -e ${ha.configDir}/custom_templates/sleep.jinja ] || [ -L ${ha.configDir}/custom_templates/sleep.jinja ]; then
            ln -sfn /etc/home-assistant/custom_templates/sleep.jinja ${ha.configDir}/custom_templates/sleep.jinja
          fi
        '';
      };
    };
}
