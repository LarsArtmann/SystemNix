# Runbook: docs/services/home-assistant.md
# home-assistant — Home Assistant on the nixpkgs module (upstream's
# "Core" install form, unsupported by the Home Assistant project since
# 2025.12), adopted 2026-12-11 for one job: meter the display behind a
# Shelly Plug M Gen3 and turn its kWh into PLN.
#
# Wraps the nixpkgs module (services.home-assistant) with SystemNix wiring:
#   - configuration.yaml rendered from Nix (services.home-assistant.config):
#     loopback HTTP behind the registry vHost, the shelly + energy
#     components, one price helper and the "metered plug" sensors.
#   - A build-time gate: the rendered configuration.yaml must pass Home
#     Assistant's own config check at the version being deployed.
#   - Loopback only; Caddy (hass.<domain>, plain vHost: Home Assistant signs
#     users in itself) is the only way in.
#
# Facts measured before this module landed (2026-12-11, Home Assistant
# 2026.11.3 from the locked nixpkgs, scratch boots on evo-x2; the narrative
# is in docs/services/home-assistant.md "Measured"):
#
#   - `hass --script check_config` cannot run from the nixpkgs package: it
#     insists on installing colorlog at one exact upstream pin through
#     pip/uv before it starts. The gate calls the same check function.
#   - That check reports a rejected component config three ways: collected
#     errors (result["except"]), collected warnings keyed by the component
#     (result["warn"]), and "Invalid config for ..." lines it only logs (the
#     template schema does that). A gate that reads result["except"] alone is
#     green on a typo that switches every metered plug sensor off (proven
#     2026-12-11: an unknown key in a template sensor left the old gate at
#     exit 0). The gate fails on all three.
#   - nixpkgs ships some component packages at another version than Home
#     Assistant's pin (2026-12-11: openai 3.14.1 against the 3.26.0 pin,
#     dbus-fast, zeroconf, pymicro-vad, file-read-backwards, PyTurboJPEG).
#     The check then refuses to process a component with such a pin and
#     whoever depends on it (default_config), and says so in one warning.
#     The gate accepts such a pin when the package is present at any
#     version, and installs nothing: its installer is a stub.
#   - /api/discovery_info answers 404 on this version. The unauthenticated
#     probes that work are / (frontend HTML) and /auth/providers.
#   - The unit runs with --skip-pip (the nixpkgs wrapper), so Home Assistant
#     checks no integration requirement pin at runtime.
#   - Jinja binds `| filter` tighter than `*`: a cost template needs the
#     whole product in parentheses before `| round(2)` (the first scratch
#     render returned 0.43992 where 0.44 was meant).
#   - An anonymous /api/ call is no probe: the http component's ban
#     middleware logs every 401 as "Login attempt or request with invalid
#     authentication" and raises a "Login attempt failed" notification in
#     the UI (2026.12.1). The Gatus check reads /auth/providers instead, a
#     view that needs no token (400 until the owner account exists, 200
#     after).
#   - The http: block is read once: Home Assistant imports it into
#     /var/lib/hass/.storage/http at the first start and ignores the YAML
#     from then on, so a later change here does not reach a running
#     instance (the assertions below still guard the YAML).
#   - With the shelly component loaded the upstream module grants
#     CAP_NET_ADMIN + CAP_NET_RAW (it files shelly under its Bluetooth
#     users) and switches hardware.bluetooth on.
_: {
  flake.nixosModules.home-assistant =
    {
      config,
      lib,
      options,
      pkgs,
      ...
    }:
    let
      cfg = config.services.home-assistant;
      inherit (config.networking) domain;
      inherit (import ../../../lib/default.nix lib)
        harden
        serviceDefaults
        onFailure
        ioTier
        ports
        ;
      port = ports.home-assistant;
      url = "https://hass.${domain}";

      # Sums one sensor class over every entity of the shelly integration,
      # so the sensors below never depend on the name the owner gives the
      # plug. A second Shelly device joins the sum.
      sumShellyClass = deviceClass: ''
        {% set ns = namespace(total = 0) %}
        {% for entity_id in integration_entities('shelly') %}
          {% if state_attr(entity_id, 'device_class') == '${deviceClass}' %}
            {% set ns.total = ns.total + (states(entity_id) | float(0)) %}
          {% endif %}
        {% endfor %}
        {{ ns.total | round(3) }}
      '';
      costOfEnergy = entity: ''
        {{ ((states('${entity}') | float(0)) * (states('input_number.electricity_price') | float(0))) | round(2) }}
      '';
      costOfPower = hours: ''
        {{ ((states('sensor.metered_plug_power') | float(0)) * ${hours} / 1000 * (states('input_number.electricity_price') | float(0))) | round(2) }}
      '';

      haConfig = {
        homeassistant = {
          name = "Home";
          unit_system = "metric";
          currency = "PLN";
          country = "PL";
          internal_url = url;
          external_url = url;
        };
        default_config = { };
        http = {
          server_host = "127.0.0.1";
          server_port = port;
          # Caddy is the only client; without these two keys every browser
          # would share the proxy's address (one banned client bans the LAN).
          use_x_forwarded_for = true;
          trusted_proxies = [
            "127.0.0.1"
            "::1"
          ];
        };
        input_number.electricity_price = {
          name = "Electricity price";
          mode = "box";
          unit_of_measurement = "PLN/kWh";
          min = 0;
          max = 10;
          step = 0.01;
          initial = cfg.energyPrice;
          icon = "mdi:cash";
        };
        template.sensor = [
          {
            name = "Metered plug power";
            unique_id = "metered_plug_power";
            unit_of_measurement = "W";
            device_class = "power";
            state_class = "measurement";
            state = sumShellyClass "power";
          }
          {
            name = "Metered plug energy";
            unique_id = "metered_plug_energy";
            unit_of_measurement = "kWh";
            device_class = "energy";
            state_class = "total_increasing";
            state = sumShellyClass "energy";
          }
          {
            name = "Metered plug cost today";
            unique_id = "metered_plug_cost_today";
            unit_of_measurement = "PLN";
            state = costOfEnergy "sensor.metered_plug_energy_daily";
          }
          {
            name = "Metered plug cost this month";
            unique_id = "metered_plug_cost_this_month";
            unit_of_measurement = "PLN";
            state = costOfEnergy "sensor.metered_plug_energy_monthly";
          }
          {
            # 24 h: what the load behind the plug costs per day if it never
            # switches off. Read it while the display is in the state in
            # question.
            name = "Metered plug cost per day at current power";
            unique_id = "metered_plug_cost_per_day";
            unit_of_measurement = "PLN";
            state = costOfPower "24";
          }
          {
            # 730.5 h: the mean month.
            name = "Metered plug cost per month at current power";
            unique_id = "metered_plug_cost_per_month";
            unit_of_measurement = "PLN";
            state = costOfPower "730.5";
          }
        ];
        utility_meter = builtins.listToAttrs (
          map
            (cycle: {
              name = "metered_plug_energy_${cycle}";
              value = {
                source = "sensor.metered_plug_energy";
                name = "Metered plug energy ${cycle}";
                inherit cycle;
              };
            })
            [
              "hourly"
              "daily"
              "monthly"
            ]
        );
      };

      # Home Assistant's own config check (what `hass --script check_config`
      # runs) without the CLI wrapper around it. Reads every class the
      # check can report, and installs nothing.
      configCheckScript = pkgs.writeText "home-assistant-config-check.py" ''
        """Build-time gate over the configuration.yaml the home-assistant unit starts from.

        Runs Home Assistant's own config check (the function behind
        `hass --script check_config`) at the version being deployed.

        Fails on every class the check can produce:
          - errors it collects (result["except"]),
          - warnings it collects (result["warn"]), except the one class below,
          - "Invalid config for ..." and any other ERROR or CRITICAL log record
            (some component schemas only log their rejection).

        Tolerated: nixpkgs ships a Python package at another version than the
        exact pin Home Assistant asks for. Such a pin passes when the deployed
        package carries the package at any version; a package that is missing
        altogether fails.

        Nothing is installed: Home Assistant's package installer is replaced
        by a stub, so the check can only see what the deployed package carries.

        Exit 1 on failure, 0 otherwise; a JSON report goes to stdout.
        """

        import json
        import logging
        import re
        import sys
        from importlib import metadata
        from unittest.mock import patch

        from homeassistant.scripts import check_config
        from homeassistant.util import package as pkg_util

        GENERAL_WARNINGS = "General Warnings"
        # "Integration error: default_config - Requirements for bluetooth not found: ['dbus-fast==5.0.22']."
        VERSION_SKEW = re.compile(
            r"^Integration error: [\w.]+ - Requirements for [\w.]+ not found: \[(?P<requirements>[^\]]*)\]\.$"
        )
        REQUIREMENT_NAME = re.compile(r"^[A-Za-z0-9][A-Za-z0-9._-]*")

        log_records = []


        class Collect(logging.Handler):
            """Keep every log record that reaches the root logger."""

            def emit(self, record):
                log_records.append((record.name, record.levelname, record.getMessage()))


        def installed_version(requirement):
            """Version the deployed package carries for the requirement, None when absent."""
            name = REQUIREMENT_NAME.match(requirement).group(0)
            try:
                return metadata.version(name)
            except metadata.PackageNotFoundError:
                return None


        def never_install(*args, **kwargs):
            """Stand-in for Home Assistant's pip installer inside a Nix build."""
            return False


        def main(config_dir):
            logging.getLogger().addHandler(Collect(level=logging.WARNING))
            with patch.object(pkg_util, "install_package", never_install):
                result = check_config.check(config_dir)

            failures = []
            version_skew = []
            for domain, messages in result["except"].items():
                failures.extend(f"{domain}: {message}" for message in messages)
            for domain, messages in result["warn"].items():
                for message in messages:
                    skew = VERSION_SKEW.match(str(message)) if domain == GENERAL_WARNINGS else None
                    if skew is None:
                        failures.append(f"{domain}: {message}")
                        continue
                    for requirement in re.findall(r"'([^']+)'", skew["requirements"]):
                        version = installed_version(requirement)
                        if version is None:
                            failures.append(
                                f"{GENERAL_WARNINGS}: {message} (not in the deployed package at any version)"
                            )
                        else:
                            version_skew.append({"requirement": requirement, "deployed": version})
            failures.extend(
                f"{logger} ({level}): {message}"
                for logger, level, message in log_records
                if logging.getLevelName(level) >= logging.ERROR
            )

            print(
                json.dumps(
                    {
                        "components": sorted(result["components"].keys()),
                        "version_skew": sorted(version_skew, key=lambda entry: entry["requirement"]),
                        "log_warnings": sorted(
                            {"logger": logger, "message": message}
                            for logger, level, message in log_records
                            if logging.getLevelName(level) == logging.WARNING
                        ),
                        "failures": failures,
                    },
                    indent=2,
                    default=str,
                )
            )
            return 1 if failures else 0


        if __name__ == "__main__":
            sys.exit(main(sys.argv[1]))
      '';
      pythonWithHa = cfg.finalPackage.python3Packages.python.withPackages (ps: [ ps.homeassistant ]);
      configCheck =
        pkgs.runCommand "home-assistant-config-check"
          {
            # The file the unit really starts from, not a second render.
            passedConfigFile = config.environment.etc."home-assistant/configuration.yaml".source;
          }
          ''
            set -eu
            export HOME=$TMPDIR
            mkdir config
            cp "$passedConfigFile" config/configuration.yaml
            status=0
            PYTHONPATH=${cfg.finalPackage.pythonPath} \
              ${pythonWithHa}/bin/python ${configCheckScript} "$PWD/config" > result.json || status=$?
            if [ "$status" -ne 0 ]; then
              echo "home-assistant: configuration.yaml failed Home Assistant's config check" >&2
              cat result.json >&2
              exit 1
            fi
            cat result.json
            touch $out
          '';

      httpCfg = cfg.config.http;
      loopback = [
        "127.0.0.1"
        "::1"
      ];
    in
    {
      # Platform-truth catalog entry (ADR-008): unconditional — describes
      # what EXISTS platform-wide. Hosts/VMs importing this module MUST
      # co-import nixosModules.catalog (loud eval failure otherwise).
      imports = [
        {
          services.catalog.home-assistant = {
            subdomain = "hass";
            port = ports.home-assistant;
            description = "Home Assistant: meters the display behind the Shelly Plug M Gen3 and prices its energy (hass.<domain>)";
            healthPath = "/manifest.json";
          };
        }
      ];

      options.services.home-assistant.energyPrice = lib.mkOption {
        type = lib.types.addCheck lib.types.float (price: price >= 0);
        default = 1.04;
        description = ''
          Price of one kWh in PLN: the number the "metered plug cost"
          sensors multiply energy with. It is the initial value of the
          input_number.electricity_price helper, which the owner edits in
          the UI. The default is the average variable all-in price of a
          Polish household tariff in 2026 (energy 0.62 + distribution and
          per-kWh fees; 0.97-1.10 by operator, URE-approved 2026 tariffs).
        '';
      };

      options.services.home-assistant.configCheck = lib.mkOption {
        type = lib.types.package;
        internal = true;
        readOnly = true;
        default = configCheck;
        description = ''
          Build-time gate over the rendered configuration.yaml (Home
          Assistant's own config check at the deployed version): fails on
          every error and warning the check reports and on the rejections it
          only logs; accepts a Python package at another version than Home
          Assistant's pin when the deployed package carries it. Internal:
          scripts/negative-test-lints.sh builds it directly.
        '';
      };

      config = lib.mkIf cfg.enable {
        assertions = [
          {
            assertion = httpCfg.server_host == "127.0.0.1";
            message = "services.home-assistant: http.server_host must stay \"127.0.0.1\": the registry vHost is the only way in, and a wider bind puts the not-yet-onboarded server on every interface";
          }
          {
            assertion =
              httpCfg.use_x_forwarded_for
              && builtins.all (proxy: builtins.elem proxy loopback) httpCfg.trusted_proxies;
            message = "services.home-assistant: http.trusted_proxies must list loopback addresses only, with use_x_forwarded_for on: a LAN address there lets that client choose its own X-Forwarded-For";
          }
          {
            assertion = httpCfg.server_port == port;
            message = "services.home-assistant: http.server_port must be the registered port (lib/ports.nix home-assistant): the vHost and the Gatus checks dial that number";
          }
          {
            assertion = builtins.elem "shelly" cfg.extraComponents;
            message = "services.home-assistant: extraComponents must carry \"shelly\": it is the integration this deployment exists for and nixpkgs' default component list does not include it";
          }
        ];

        services.home-assistant = {
          config = haConfig;
          # default_config brings the frontend, history and discovery;
          # template, utility_meter and the helpers are picked up from the
          # config keys by the upstream module.
          extraComponents = [
            "default_config"
            "shelly"
            "energy"
          ];
        };

        system.extraDependencies = [ cfg.configCheck ];

        systemd.services.home-assistant = {
          inherit onFailure;
          startLimitBurst = 5;
          startLimitIntervalSec = 300;
          # The sandbox is upstream's (ProtectSystem=strict, closed device
          # policy, its own capability set); this adds the fleet's memory
          # bound, restart policy and I/O tier.
          serviceConfig = lib.mkMerge [
            (harden { MemoryMax = "1G"; })
            (serviceDefaults { })
            ioTier.background
          ];
        };

        # Registry entry (docs/agents/integration-registry.md step 6): a
        # plain vHost because Home Assistant signs users in itself.
        services.integration = lib.optionalAttrs (options ? services.integration) {
          home-assistant = {
            inherit port;
            subdomain = "hass";
            vHost.layer = "plain";
            monitored = true;
            checks = [
              {
                name = "Home Assistant";
                path = "/";
                interval = "60s";
                conditions = [
                  "[STATUS] == 200"
                  "[BODY] == pat(*<title>Home Assistant</title>*)"
                  "[RESPONSE_TIME] < 2000"
                ];
                alert = "Home Assistant down — hass.${domain} unreachable, so the Shelly plug readings stop. Check: systemctl status home-assistant, journalctl -u home-assistant -n 50. Runbook: docs/services/home-assistant.md";
              }
              {
                # A view of the Python backend that needs no token. /api/ is
                # no probe: every anonymous 401 there is logged as a failed
                # login and raises a "Login attempt failed" notification in
                # the UI (the http component's ban middleware). 400 until the
                # owner account exists, 200 after; Caddy's 502 is the failure
                # this check is for.
                name = "Home Assistant Backend";
                path = "/auth/providers";
                interval = "60s";
                conditions = [
                  "[STATUS] < 500"
                  "[RESPONSE_TIME] < 2000"
                ];
                alert = "Home Assistant's backend no longer answers at hass.${domain} (the frontend check can stay green while views fail). Check: journalctl -u home-assistant -n 50. Runbook: docs/services/home-assistant.md";
              }
            ];
            homepage = {
              name = "Home Assistant";
              description = "Shelly plug metering: display power in W, energy and cost in PLN";
              icon = "home-assistant.png";
            };
          };
        };
      };
    };
}
