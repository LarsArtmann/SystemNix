# Runbook: docs/services/display-telemetry.md
# Samples what the displays of this host are doing and publishes one JSON
# file on tmpfs (/run/display-telemetry/telemetry.json): per configured DRM
# connector the kernel's view (connected, enabled, dpms, EDID model and
# serial number) and, for the connectors listed with ddc = true, what the
# display reports over DDC/CI while the desktop drives it (power mode,
# brightness, color preset, input source, volume, mute, its own usage-hour
# counter, its firmware level).
#
# Home Assistant reads the file (services.home-assistant.displays) and turns
# a sample older than its staleness budget into unavailable sensors, so a
# dead sampler cannot pass old values off as current ones.
#
# DDC/CI needs the i2c group (hardware.i2c.enable): the sampler runs as a
# dynamic user with that supplementary group and never as root. It reads; it
# never writes a VCP feature.
_: {
  flake.nixosModules.display-telemetry =
    {
      config,
      lib,
      options,
      pkgs,
      ...
    }:
    let
      cfg = config.services.display-telemetry;
      inherit (import ../../../lib/default.nix lib)
        harden
        serviceDefaults
        onFailure
        ioTier
        ;
      inherit ((import ./_display-telemetry-scripts.nix { inherit pkgs; })) sampler;
      runtimeDir = "display-telemetry";
      telemetryFile = "/run/${runtimeDir}/telemetry.json";
      # "DP-1:ddc DP-2:plain" on the command line.
      displayArgs = lib.concatStringsSep " " (
        lib.mapAttrsToList (name: display: name + (if display.ddc then ":ddc" else ":plain")) cfg.displays
      );
      ddcWanted = lib.any (display: display.ddc) (builtins.attrValues cfg.displays);
    in
    {
      options.services.display-telemetry = {
        enable = lib.mkEnableOption "display telemetry sampler (DRM connector state and DDC/CI readings in one JSON file)";

        file = lib.mkOption {
          type = lib.types.str;
          default = telemetryFile;
          readOnly = true;
          description = "The JSON file the sampler publishes.";
        };

        intervalSeconds = lib.mkOption {
          type = lib.types.ints.positive;
          default = 15;
          description = "Seconds between two samples.";
        };

        displays = lib.mkOption {
          type = lib.types.attrsOf (
            lib.types.submodule {
              options.ddc = lib.mkOption {
                type = lib.types.bool;
                default = false;
                description = "Read the display's own settings over DDC/CI while the desktop drives it.";
              };
            }
          );
          default = { };
          example = {
            "DP-1".ddc = true;
            "DP-2".ddc = false;
          };
          description = "The displays to sample, by DRM connector name as niri spells it (DP-1, HDMI-A-1).";
        };
      };

      config = lib.mkIf cfg.enable {
        assertions = [
          {
            assertion = cfg.displays != { };
            message = "services.display-telemetry: name at least one display in services.display-telemetry.displays";
          }
          {
            assertion = builtins.all (name: builtins.match "[A-Za-z0-9-]+" name != null) (
              builtins.attrNames cfg.displays
            );
            message = "services.display-telemetry.displays: connector names are letters, digits and hyphens only (DP-1, HDMI-A-1)";
          }
          {
            assertion = !ddcWanted || config.hardware.i2c.enable;
            message = "services.display-telemetry: a display with ddc = true needs hardware.i2c.enable (the i2c group and its /dev/i2c-* permissions)";
          }
          {
            # The sampler pings the watchdog from a forked systemd-notify, and
            # the service manager accepts a child's ping only under "all": a
            # merge that drops the setting makes the manager drop every ping
            # and kill the unit at every timeout (generation 1055 looped about
            # sixty times in one night, 2026-12-14/15).
            assertion = config.systemd.services.display-telemetry.serviceConfig.NotifyAccess == "all";
            message = "services.display-telemetry: the unit sets WatchdogSec and pings from a forked child, so NotifyAccess must stay \"all\" (under main or exec every ping is dropped and the watchdog kills the unit every two minutes)";
          }
        ];

        systemd.services.display-telemetry = {
          description = "Samples the displays (DRM connectors, DDC/CI) and publishes ${telemetryFile}";
          wantedBy = [ "multi-user.target" ];
          inherit onFailure;
          startLimitBurst = 5;
          startLimitIntervalSec = 300;
          serviceConfig = lib.mkMerge [
            (harden { MemoryMax = "64M"; })
            (serviceDefaults { })
            ioTier.background
            {
              DynamicUser = true;
              # The directory is the sampler's; the file inside is world
              # readable (umask 0022), which is how Home Assistant's own
              # user reads it.
              SupplementaryGroups = lib.optionals ddcWanted [ "i2c" ];
              RuntimeDirectory = runtimeDir;
              RuntimeDirectoryMode = "0755";
              # ddcutil refuses to start without a cache directory for its
              # adaptive-sleep statistics ("Unable to determine dynamic
              # sleep stats file name"), and a dynamic user has no home.
              CacheDirectory = runtimeDir;
              CacheDirectoryMode = "0700";
              Environment = "XDG_CACHE_HOME=/var/cache/${runtimeDir}";
              UMask = "0022";
              # Before the sampler starts, the udev rules are applied once more
              # to the i2c device nodes. hardware.i2c.enable ships the rule that
              # gives the i2c group its devices, but udev applies a rule when a
              # device event fires: a switch that adds the rule leaves the nodes
              # that already exist as they were (root, 0600) until a reboot, so
              # the sampler could not open the bus (generation 1055, 2026-12-15).
              # The nodes belong to the i2c-dev subsystem; --subsystem-match=i2c
              # names the adapters and reaches none of them. The "+" prefix runs
              # the command as root outside the sandbox, because udevadm writes
              # to /sys.
              ExecStartPre = lib.optionals ddcWanted [
                "+${pkgs.systemd}/bin/udevadm control --reload"
                "+${pkgs.systemd}/bin/udevadm trigger --action=change --subsystem-match=i2c-dev"
              ];
              # The sampler pings the watchdog after every sample; a sample is
              # seconds (a DDC/CI read gives up after 20 s), so two minutes of
              # silence is a wedged sampler. The ping is a forked
              # systemd-notify, and the service manager accepts WATCHDOG=1 from
              # a child process only under NotifyAccess = "all": under "main"
              # and "exec" every ping is dropped and the unit is killed at
              # every timeout (generation 1055; probed with transient units on
              # 2026-12-15). The limit stays the configured one, it does not
              # shrink to twice the ping interval (same probe).
              NotifyAccess = "all";
              WatchdogSec = "2min";
              ExecStart = "${sampler}/bin/display-telemetry loop ${telemetryFile} ${toString cfg.intervalSeconds} ${displayArgs}";
            }
          ];
        };

        # Registry entry (docs/agents/integration-registry.md step 6): no
        # vHost, no port and no tile, so it carries the unit-state monitoring
        # and nothing else. A failed unit raises the failure toast through
        # onFailure; a wedged one is stopped by its watchdog, which lands in
        # the same place.
        services.integration = lib.optionalAttrs (options ? services.integration) {
          display-telemetry = {
            vHost.layer = "none";
            monitored = true;
          };
        };
      };
    };
}
