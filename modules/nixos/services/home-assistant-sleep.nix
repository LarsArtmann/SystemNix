# Runbook: docs/services/home-assistant.md
#
# Home Assistant sleep: the bedtime, the wake-up time, the time in bed and the
# measured sleep of one person, read from the phone's sleep classification,
# from what the phone does and from the desk; a dashboard for them; and a
# wake-up the speaker says.
#
# The owner has no schedule, so nothing here reads a clock. Three witnesses
# decide, and each has a limit another covers:
#   - Android's sleep classification (sensor.<phone>_sleep_confidence): high
#     in a night, and high too one evening while its owner sat awake at a PC
#     in a dark room (89 to 95, 2026-12-15). After a real wake-up it reports
#     2 to 21 within minutes, with light; the dips inside a night stay above
#     40, and the alarm glanced at one night was followed by no report at all
#   - what the phone does: its screen, lock, foreground app, zone and movement
#   - the desk (sensor.desk_input_age, written by desk-activity.service): the
#     last key, pointer move or scroll on the seat. Work from another device
#     over SSH is not seen: bytes from a client are no hand on a keyboard
#     here (every command of an agent session is a session with a terminal,
#     and a full-screen program left open answers its terminal's queries at
#     about 140 bytes a second; read on 2026-12-21), so the house follows the
#     phone for that
# Nobody asleep types or walks, so desk input and walking end a period at
# once; a use of the phone only opens an episode, judged once the phone has
# been quiet again for ten minutes.
# So:
#   - the logic is one Jinja file (custom_templates/sleep.jinja), a pure function
#     of what the instance sees, so a recorded night can run through the same
#     code on the same engine
#   - the state has three values: awake, settling (maybe a night) and asleep
#     (the house's working definition of sleep)
#   - nothing is said at bedtime: it is known only in hindsight. The one spoken
#     thing is the wake-up: said after a period of three hours and more, and
#     always when "Wake up now" is pressed by hand
#   - nothing here writes to the phone
_: {
  flake.nixosModules.home-assistant-sleep =
    {
      config,
      lib,
      options,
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
      inherit (import ../../../lib/default.nix lib)
        harden
        serviceDefaults
        onFailure
        ioTier
        ;

      sleepState = "input_select.${person}_sleep";
      bedtimeHelper = "input_datetime.${person}_bedtime";
      wakeHelper = "input_datetime.${person}_wake_time";
      # Epoch seconds of the first evidence of an episode of the phone in use
      # while asleep; 0 when no episode is open.
      stirredHelper = "input_number.${person}_sleep_stirred";
      confidenceEntity = "sensor.${phone}_sleep_confidence";
      segmentEntity = "sensor.${phone}_sleep_segment";
      # Helper and script keys carry the bare name (Home Assistant derives
      # the entity id from it: a key with a dot in it is an invalid slug).
      announceToggleName = "sleep_announce_wake";
      announceToggle = "input_boolean.${announceToggleName}";
      wakeScriptName = "${person}_wake_up";
      sleepScriptName = "${person}_go_to_sleep";
      wakeScript = "script.${wakeScriptName}";
      sleepScript = "script.${sleepScriptName}";

      # The desk witness: a system unit that reads the seat's devices and
      # writes one file under its runtime directory, and a sensor that reads
      # the file: the seconds since the last input.
      deskUnit = "desk-activity";
      deskFile = "/run/${deskUnit}/last-input";
      deskSensorId = "sensor.desk_input_age";
      deskWitness = import ./_home-assistant-desk-activity.nix { inherit pkgs; };

      # The logic: linked into the instance and imported by the templates
      # below. Read here for the assertion that the names the templates call
      # exist, so an edited file cannot fail at the first minute of the night.
      jinjaFile = ./home-assistant-sleep.jinja;
      jinja = builtins.readFile jinjaFile;

      # The phone's location flaps to away for seconds at night (seven times
      # in one night, 2026-12-19): away is leaving once it holds this long.
      awayMinutes = 15;

      importSleep = ''
        {% import 'sleep.jinja' as sleep %}
      '';
      # The thresholds as the macros take them.
      thresholds = ''
        {
          "settle": ${toString cfg.settleMinutes},
          "confirm": ${toString cfg.confirmMinutes},
          "arousal": ${toString cfg.arousalMinutes},
          "away": ${toString awayMinutes},
          "announce_after": ${toString cfg.announceAfterMinutes},
          "longest": ${toString cfg.longestMinutes},
          "confidence": ${toString cfg.confidence},
          "awake": ${toString cfg.awake}
        }
      '';

      # A helper that has never held a time reads midnight of the day the
      # instance started on (an input_datetime without initial starts there,
      # not at unknown), so exactly midnight is shown as no time.
      timestampOf = entity: ''
        {% set stored = states('${entity}') | as_datetime %}
        {{ (stored | as_local).isoformat() if stored is not none and (stored | as_local).strftime("%H:%M:%S") != "00:00:00" else none }}
      '';

      # What the phone's sleep segment sensor holds: known while the phone has
      # delivered a segment, its length in minutes and its end as epoch
      # seconds.
      segmentKnown = "(states('${segmentEntity}') not in [\"unknown\", \"unavailable\", \"none\"] and state_attr('${segmentEntity}', 'end') is not none)";
      segmentMinutes = "((states('${segmentEntity}') | float(0)) / 60000)";
      segmentEnd = "(state_attr('${segmentEntity}', 'end') | float(0) / 1000)";

      # The phone's figure for the period a `bedtime` names, in minutes, or -1
      # when the phone's newest segment is not that period's. One macro
      # decides, for the sensor and for the wake-up message alike.
      measuredOfPeriod = "sleep.segment_of_period(${segmentMinutes} if ${segmentKnown} else none, ${segmentEnd} if ${segmentKnown} else none, bedtime, wake, now() | as_timestamp)";

      # The sleep the phone measured: the length of the sleep segment of the
      # period the bedtime helper names, in minutes. Nothing while the phone's
      # newest segment belongs to another period (its sensor keeps that
      # segment for days) or the helper holds no bedtime.
      measuredSleepState = ''
        {% set stored = states('${bedtimeHelper}') | as_datetime %}
        {% set bedtime = (stored | as_local | as_timestamp) if stored is not none and (stored | as_local).strftime("%H:%M:%S") != "00:00:00" else none %}
        {% set w = states('${wakeHelper}') | as_datetime %}
        {% set wake = (w | as_local | as_timestamp) if w is not none and bedtime is not none and (w | as_local | as_timestamp) > bedtime else none %}
        {% set n = ${measuredOfPeriod} | int(-1) %}
        {{ n if n >= 0 else none }}
      '';

      # The same figure at the wake-up. `open` and `wake` are the script's
      # variables: the period is still open when the message is composed.
      measuredAtWake = "${importSleep}" + ''
        {% set parsed = states('${bedtimeHelper}') | as_datetime %}
        {% set bedtime = parsed | as_local | as_timestamp if parsed is not none else none %}
        {{ (${measuredOfPeriod} | int(-1)) if open | int(0) == 1 else -1 }}'';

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
          name = "${label} measured sleep";
          default_entity_id = "sensor.${person}_measured_sleep";
          unit_of_measurement = "min";
          icon = "mdi:sleep";
          state = importSleep + measuredSleepState;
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

      # The desk witness's file, read every quarter minute. Its state is the
      # seconds since the last input; unknown while the witness has seen
      # nothing since its start (rendered as none: the word "unknown" from a
      # sensor with a unit is a warning in the log at every start), and
      # unavailable once its heartbeat is stale, so a dead witness cannot
      # pass an old time off as current. The sleep logic reads an unknown or
      # unavailable desk as no evidence: it blocks nothing.
      deskSensor = {
        name = "Desk input age";
        unique_id = lib.removePrefix "sensor." deskSensorId;
        icon = "mdi:keyboard-outline";
        unit_of_measurement = "s";
        state_class = "measurement";
        command = "${pkgs.coreutils}/bin/cat ${deskFile} 2>/dev/null || echo {}";
        command_timeout = 5;
        json_attributes = [
          "seen_at"
          "burst_since"
        ];
        # `value_json is defined` first: a file that is empty for a moment
        # renders an undefined value_json, and a rule that reads it fails
        # with an error in the log at every poll until the file is whole.
        value_template = "{{ ((as_timestamp(now()) - (value_json.last_input | float(0))) | round(0)) if value_json is defined and value_json.last_input | default(0) | float(0) > 0 else none }}";
        availability = "{{ value_json is defined and as_timestamp(now()) - (value_json.seen_at | default(0) | float(0)) < 90 }}";
        scan_interval.seconds = 15;
      };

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
        # All restore their last value: none carries an initial, so a restart
        # inside a night keeps the times of that night.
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
        input_number."${person}_sleep_stirred" = {
          name = "${label}: sleep episode";
          min = 0;
          max = 4102444800;
          step = 1;
          mode = "box";
          icon = "mdi:bell-sleep";
        };
      };

      nowTimestamp = "{{ as_timestamp(now()) }}";
      setHelper = entity: timestamp: {
        action = "input_datetime.set_datetime";
        target.entity_id = entity;
        data.timestamp = timestamp;
      };
      setStirred = value: {
        action = "input_number.set_value";
        target.entity_id = stirredHelper;
        data.value = value;
      };
      setState = value: {
        action = "input_select.select_option";
        target.entity_id = sleepState;
        data.option = value;
      };

      scripts = {
        # Ends a period: records the wake-up time and says the message. The
        # tick passes the wake-up it found (the time the waking began) and
        # its source; a call from the dashboard or the tag has neither.
        ${wakeScriptName} = {
          alias = "${label}: wake up now";
          description = "Ends the sleep period: records the wake-up time and says the message on the speaker. Pressed by hand it always speaks; called by the sleep tick it speaks after a period of the announce length, and only while the toggle is on.";
          icon = "mdi:weather-sunny";
          mode = "single";
          fields = {
            source = {
              name = "Source";
              description = "What ended the period: manual, phone, desk, motion or left.";
              required = false;
              selector.text.type = "text";
            };
            wake = {
              name = "Wake-up time";
              description = "The time to record, in seconds since the epoch. Now when not given.";
              required = false;
              selector.text.type = "text";
            };
          };
          # A template answers text, so the flags are 1 and 0 and the minutes
          # are read as numbers.
          sequence = [
            {
              variables = {
                source = ''{{ source | default("manual") }}'';
                open = "{{ 1 if is_state('${sleepState}', 'settling') or is_state('${sleepState}', 'asleep') else 0 }}";
                wake = "{{ wake | default(as_timestamp(now())) | float(0) }}";
              };
            }
            {
              variables = {
                # Minutes in bed: from the bedtime to the wake-up while a
                # period is open, else 0.
                slept = ''
                  {% set parsed = states('${bedtimeHelper}') | as_datetime %}
                  {% set bedtime = parsed | as_local | as_timestamp if parsed is not none else none %}
                  {{ ((wake - bedtime) / 60) | round(0) | int(0) if open | int(0) == 1 and bedtime is not none else 0 }}'';
                # The sleep the phone measured for this period; -1 when the
                # phone's newest segment is not this period's (the same macro
                # as the sensor).
                measured = measuredAtWake;
              };
            }
            { variables.message = cfg.wakeMessage; }
            {
              "if" = [
                {
                  condition = "template";
                  value_template = "{{ open | int(0) == 1 }}";
                }
              ];
              "then" = [ (setHelper wakeHelper "{{ wake }}") ];
            }
            (setStirred "0")
            (setState "awake")
          ]
          ++ lib.optionals speech.enable [
            {
              "if" = [
                {
                  # Pressed by hand: always. By the tick: while the toggle
                  # is on, and after a period of the announce length.
                  condition = "template";
                  value_template = ''{{ source == "manual" or (is_state('${announceToggle}', "on") and slept | int(0) >= ${toString cfg.announceAfterMinutes}) }}'';
                }
              ];
              "then" = [
                {
                  action = "script.announce";
                  data.message = "{{ message }}";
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
            (setStirred "0")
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
          description = "Every minute: settles a quiet evening, confirms the period, follows the episodes of the phone in use, and ends the period at the wake-up.";
          mode = "single";
          triggers = [
            {
              trigger = "time_pattern";
              minutes = "/1";
            }
          ];
          actions = [
            {
              variables.verdict = "${importSleep}{{ sleep.tick(sleep.observe('${phone}', '${person}', '${deskSensorId}') | from_json, ${thresholds}) | from_json }}";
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
                    (setStirred "0")
                    (setState "settling")
                  ];
                }
                {
                  # The quiet period is over without an event.
                  conditions = [
                    {
                      condition = "template";
                      value_template = "{{ verdict.decision == 'awake' }}";
                    }
                  ];
                  sequence = [
                    (setStirred "0")
                    (setState "awake")
                  ];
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
                  # The phone was used: the episode is open until it is judged.
                  conditions = [
                    {
                      condition = "template";
                      value_template = "{{ verdict.decision == 'stirred' }}";
                    }
                  ];
                  sequence = [ (setStirred "{{ verdict.stirred }}") ];
                }
                {
                  # The episode was an arousal: forgotten.
                  conditions = [
                    {
                      condition = "template";
                      value_template = "{{ verdict.decision == 'arousal' }}";
                    }
                  ];
                  sequence = [ (setStirred "0") ];
                }
                {
                  # The wake-up: recorded at the time the waking began.
                  conditions = [
                    {
                      condition = "template";
                      value_template = "{{ verdict.decision == 'wake' }}";
                    }
                  ];
                  sequence = [
                    {
                      action = wakeScript;
                      data.source = "{{ verdict.source }}";
                      data.wake = "{{ verdict.wake }}";
                    }
                  ];
                }
                {
                  # A period past the longest: over without a wake-up time.
                  conditions = [
                    {
                      condition = "template";
                      value_template = "{{ verdict.decision == 'stale' }}";
                    }
                  ];
                  sequence = [
                    (setStirred "0")
                    (setState "awake")
                  ];
                }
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
                (tile "sensor.${person}_measured_sleep" "Measured sleep")
              ])
              (grid (
                [
                  (heading "By hand")
                  (button sleepScript "Sleep now")
                  (button wakeScript "Wake up now")
                ]
                ++ lib.optionals speech.enable [ (tile announceToggle "Say the wake-up automatically") ]
              ))
              (grid (
                [
                  (heading "The witnesses")
                  (tile confidenceEntity "Sleep confidence (the phone)")
                ]
                ++ lib.optionals cfg.desk.enable [ (tile deskSensorId "Seconds since desk input") ]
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
                      The phone and the desk are the witnesses. No clock is read.

                      - **Settling** begins when the phone has been quiet for ${toString cfg.settleMinutes} minutes: at home, locked and off, with a sleep confidence of ${toString cfg.confidence} and no input at the desk.
                      - **Asleep** follows ${toString cfg.confirmMinutes} minutes later.
                      - **Wake-up** is input at the desk, walking or leaving home, at once; or a use of the phone once it has been quiet again for ${toString cfg.arousalMinutes} minutes and its newest report reads awake. An alarm glanced at is forgotten.

                      The speaker says the wake-up after ${
                        toString (cfg.announceAfterMinutes / 60)
                      } hours in bed${lib.optionalString speech.enable ", while **Say the wake-up automatically** is on"}. **Wake up now** always speaks.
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
      # What the dashboard may name: the entities this module defines, the
      # phone's sleep confidence and, when it runs, the desk witness's sensor.
      moduleEntities =
        (map (sensor: sensor.default_entity_id) templateSensors)
        ++ [
          sleepState
          wakeScript
          sleepScript
          confidenceEntity
        ]
        ++ lib.optionals cfg.desk.enable [ deskSensorId ]
        ++ lib.optionals speech.enable [ announceToggle ];
      unknownDashboardEntities = lib.subtractLists moduleEntities dashboardEntities;
      # Every macro the templates call, and every macro those call in turn.
      missingMacros = lib.filter (macro: !lib.hasInfix "{% macro ${macro}(" jinja) [
        "observe"
        "tick"
        "minutes"
        "after_bedtime"
        "segment_of_period"
        "reads_awake"
        "report_reads_awake"
      ];
      # A macro answers text: every place the tick reads one as a truth value
      # says so, or a "False" would be true.
      bareMacroCalls = lib.filter (
        line:
        # Doubled backslashes: a Nix string drops one before a brace. The
        # parenthesis is the end of the name (the engine knows no \\b).
        lib.strings.match
          ".*\\{%-? *(if|elif) .*(minutes|after_bedtime|segment_of_period|reads_awake|report_reads_awake)\\(.*"
          line != null
        && !lib.hasInfix "| int" line
      ) (lib.splitString "\n" jinja);

      sleepConfig = {
        template.sensor = templateSensors;
        input_select = helpers.input_select;
        input_datetime = helpers.input_datetime;
        input_number = helpers.input_number;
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
          name = "Say the wake-up automatically";
          icon = "mdi:speaker-wireless";
          # The first value is on: a wake-up that is silent until somebody
          # finds a switch reads as a wake-up that does not work (2026-12-20).
          initial = cfg.announce;
        };
      }
      // lib.optionalAttrs cfg.desk.enable { command_line = [ { sensor = deskSensor; } ]; };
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
          description = "Minutes the phone must be quiet, at home, locked and off, before a period begins.";
        };
        confirmMinutes = lib.mkOption {
          type = lib.types.ints.between 2 720;
          default = 30;
          description = "Minutes after the bedtime before the period counts as sleep.";
        };
        arousalMinutes = lib.mkOption {
          type = lib.types.ints.between 1 120;
          default = 10;
          description = "Minutes the phone must be quiet again after a use while asleep, before that use is judged: the wake-up when its newest report then reads awake or the phone is in use, otherwise an arousal that is forgotten. At least 3: the tick runs once a minute and counts whole minutes, so a shorter one is judged before an episode opens.";
        };
        announceAfterMinutes = lib.mkOption {
          type = lib.types.ints.between 0 720;
          default = 180;
          description = "Length of a period from which the speaker says the wake-up the house detected itself. Pressed by hand, the wake-up is always said.";
        };
        longestMinutes = lib.mkOption {
          type = lib.types.ints.between 60 1440;
          default = 960;
          description = "Longest sleep period. Beyond it the period ends without a wake-up time: the phone was left behind.";
        };
        confidence = lib.mkOption {
          type = lib.types.ints.between 1 100;
          default = 70;
          description = "Sleep confidence from which the phone counts as asleep. A night reads 93 to 97; a nap 50 to 70.";
        };
        awake = lib.mkOption {
          type = lib.types.ints.between 0 99;
          default = 30;
          description = "Sleep confidence up to which a report that is newer than the evidence counts as awake. After a real wake-up the phone reports 2 to 21; the dips inside a night stay above 40.";
        };
        announce = lib.mkOption {
          type = lib.types.bool;
          default = true;
          description = "The first value of the toggle: whether the speaker says the wake-ups the house detects itself. The toggle in the dashboard decides from then on; a wake-up pressed by hand is always said.";
        };
        wakeMessage = lib.mkOption {
          type = lib.types.str;
          default = "Good morning. It is {{ now().strftime('%H:%M') }}.{% if measured | int(-1) >= 0 %} You slept {{ (measured | int(0) / 60) | int }} hours and {{ measured | int(0) % 60 }} minutes.{% elif slept | int(0) > 0 %} You were in bed for {{ (slept | int(0) / 60) | int }} hours and {{ slept | int(0) % 60 }} minutes.{% endif %}";
          description = "What the speaker says at the wake-up. A Jinja template: `slept` is the minutes in bed, `measured` the minutes of sleep the phone measured inside the period (-1 when it measured none) and `source` is what ended the period.";
        };
        tagId = lib.mkOption {
          type = lib.types.nullOr (lib.types.strMatching "[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}");
          default = null;
          description = "Id of the NFC tag by the bed, as it stands in Home Assistant's tag list: a scan starts a period while awake and ends one otherwise. Null for no tag.";
        };
        desk = {
          enable =
            (lib.mkEnableOption "the desk witness (desk-activity.service and sensor.desk_input_age)")
            // {
              default = true;
            };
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
            assertion = cfg.confidence > cfg.awake;
            message = "services.home-assistant.sleep: confidence (${toString cfg.confidence}) must be greater than awake (${toString cfg.awake}).";
          }
          {
            # The tick runs once a minute and counts whole minutes. With
            # less than three the first tick after a use of the phone can
            # already find the quiet longer than the arousal, and it then
            # judges an episode that none opened: nothing happens, and the
            # period never ends (the scratch run of 2026-12-21).
            assertion = cfg.arousalMinutes >= 3;
            message = "services.home-assistant.sleep: arousalMinutes (${toString cfg.arousalMinutes}) must be at least 3: the tick runs once a minute and counts whole minutes.";
          }
          {
            assertion = cfg.announceAfterMinutes <= cfg.longestMinutes;
            message = "services.home-assistant.sleep: announceAfterMinutes (${toString cfg.announceAfterMinutes}) must not be greater than longestMinutes (${toString cfg.longestMinutes}).";
          }
          {
            assertion = unknownDashboardEntities == [ ];
            message = "services.home-assistant.sleep: the Sleep dashboard names an entity this module does not define: ${builtins.concatStringsSep ", " unknownDashboardEntities}";
          }
          {
            assertion = missingMacros == [ ];
            message = "services.home-assistant.sleep: home-assistant-sleep.jinja lacks a macro the templates call: ${builtins.concatStringsSep ", " missingMacros}";
          }
          {
            # Both readers of the phone's figure go through the one macro. On
            # 2026-12-24 the sensor showed a segment from the afternoon
            # before beside a nap of four hours and nineteen minutes, while
            # the wake-up message, with its own rule, had left it out.
            assertion =
              lib.count (
                sensor: sensor ? state && lib.hasInfix "sleep.segment_of_period(" sensor.state
              ) templateSensors == 1
              && lib.hasInfix "sleep.segment_of_period(" (builtins.toJSON scripts);
            message = "services.home-assistant.sleep: the measured sleep sensor and the wake-up message must both read the phone's segment through the macro segment_of_period (a segment from another day stood on the dashboard on 2026-12-24)";
          }
          {
            assertion = bareMacroCalls == [ ];
            message = "services.home-assistant.sleep: home-assistant-sleep.jinja reads the text of a macro as a condition without | int: ${builtins.concatStringsSep " / " bareMacroCalls}";
          }
        ];

        services.home-assistant.config = sleepConfig;

        systemd.services.${deskUnit} = lib.mkIf cfg.desk.enable {
          description = "The time of the last input at the desk (the seat's devices)";
          wantedBy = [ "multi-user.target" ];
          after = [ "systemd-udev-trigger.service" ];
          inherit onFailure;
          startLimitBurst = 5;
          startLimitIntervalSec = 300;
          serviceConfig = lib.mkMerge [
            (harden {
              MemoryMax = "128M";
            })
            (serviceDefaults { })
            ioTier.background
            {
              # The seat's devices belong to the input group.
              SupplementaryGroups = [ "input" ];
              RuntimeDirectory = deskUnit;
              RuntimeDirectoryMode = "0755";
              UMask = "0022";
              ExecStart = "${deskWitness}/bin/${deskUnit} ${deskFile} 15";
            }
          ];
        };

        # Registry entry (docs/agents/integration-registry.md step 6): no
        # vHost, no port and no tile, so it carries the unit-state monitoring
        # and nothing else. A failed unit raises the failure toast through
        # onFailure.
        services.integration = lib.mkIf cfg.desk.enable (
          lib.optionalAttrs (options ? services.integration) {
            ${deskUnit} = {
              vHost.layer = "none";
              monitored = true;
            };
          }
        );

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
