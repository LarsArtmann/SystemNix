# The off-box watchdog: a timer on this machine that pages Discord when
# evo-x2 or the DNS of the LAN stops answering. Runbook:
# docs/services/broadwell.md, "The watchdog".
#
# Why here: every alert of evo-x2 is sent by evo-x2, and this machine is the
# other one that is on at the desk, with its own route to the LAN's gateway
# and to the Pi's DNS (owner ruling 2026-12-28).
#
# How it is built: one run a minute of scripts/broadwell-watchdog.sh. It pings
# evo-x2, reaches its ssh port and asks the DNS virtual address for one name;
# three bad runs in a row page, then one page every half hour, and one line
# when it answers again. The webhook is a secret this machine may hold
# (platforms/nixos/secrets/broadwell-watchdog.yaml), handed to the unit as a
# credential; until the file is armed for this host the probes run and the
# journal says that a page was not sent, which is how the runner's
# registration token was armed too.
#
# What proves it: tests/test-broadwell-config.nix pins the unit, the timer and
# the arming rule; tests/broadwell-watchdog-test.sh runs the built script with
# a ping, a dig, a tcp-probe and a curl that answer from files; the
# `watchdog` section of scripts/broadwell-verify.sh proves it on the laptop.
{
  config,
  lib,
  options,
  pkgs,
  ...
}:
let
  cfg = config.broadwell.watchdog;

  name = "broadwell-watchdog";
  stateDir = "/var/lib/${name}";
  secret = "broadwell-watchdog-webhook";
  webhookFile = ../../../platforms/nixos/secrets/broadwell-watchdog.yaml;

  sopsRecipients = import ./sops-recipients.nix;

  script = pkgs.writeShellApplication {
    name = "broadwell-watchdog";
    runtimeInputs = [ pkgs.jq ];
    text = builtins.readFile ../../../scripts/broadwell-watchdog.sh;
  };

  # Whether an address takes a connection on one port: three seconds, then
  # not. A host that is down gives no answer at all, so the bound is what
  # says fail.
  tcpProbe = pkgs.writeShellScriptBin "tcp-probe" ''
    [ $# -eq 2 ] || { echo "usage: tcp-probe <address> <port>" >&2; exit 2; }
    exec ${pkgs.coreutils}/bin/timeout --kill-after=1 3 ${pkgs.bash}/bin/bash -c 'exec 3<>"/dev/tcp/$1/$2"' probe "$1" "$2"
  '';
in
{
  options.broadwell.watchdog = {
    enable = lib.mkEnableOption "the off-box watchdog for evo-x2";

    webhookFile = lib.mkOption {
      type = lib.types.nullOr lib.types.path;
      default = if builtins.pathExists webhookFile then webhookFile else null;
      description = ''
        The encrypted file holding the Discord webhook (`discord_webhook`),
        or null before it exists.
      '';
    };

    webhookArmed = lib.mkOption {
      type = lib.types.bool;
      readOnly = true;
      default =
        cfg.webhookFile != null
        && cfg.ageRecipient != ""
        && builtins.elem cfg.ageRecipient (sopsRecipients.ofFile cfg.webhookFile);
      description = ''
        True once the webhook file exists and carries the age recipient
        .sops.yaml binds to `&broadwell`. The secret is declared only then:
        sops-nix installs every declared secret in one transaction, so a file
        this host cannot decrypt would fail the activation.
      '';
    };

    ageRecipient = lib.mkOption {
      type = lib.types.str;
      readOnly = true;
      default = config.broadwell.crush.ageRecipient;
      description = ''
        The age recipient .sops.yaml binds to `&broadwell`, empty while the
        anchor does not exist (the value the runner's token is armed by too).
      '';
    };

    watchedAddress = lib.mkOption {
      type = lib.types.str;
      default = "192.168.1.150";
      description = "evo-x2's address on the LAN (networking.local.lanIP there).";
    };

    dnsAddress = lib.mkOption {
      type = lib.types.str;
      default = config.networking.local.virtualIP;
      description = "The virtual address of the LAN's DNS: whichever of evo-x2 and the Pi holds it answers.";
    };

    dnsName = lib.mkOption {
      type = lib.types.str;
      default = "forgejo.${config.networking.domain}";
      description = "The name the DNS of the LAN is asked for: a local zone entry, which every node answers without an upstream.";
    };

    interval = lib.mkOption {
      type = lib.types.str;
      default = "1min";
      description = "The time between two runs.";
    };

    failAfter = lib.mkOption {
      type = lib.types.ints.positive;
      default = 3;
      description = "How many bad runs in a row page.";
    };

    remindAfter = lib.mkOption {
      type = lib.types.ints.positive;
      default = 1800;
      description = "After how many seconds a page is repeated while the readings stay bad.";
    };

    unit = lib.mkOption {
      type = lib.types.str;
      readOnly = true;
      default = "${name}.service";
      description = "The watchdog's unit, for the verify script and the docs.";
    };

    timer = lib.mkOption {
      type = lib.types.str;
      readOnly = true;
      default = "${name}.timer";
      description = "The timer that starts the watchdog, for the verify script and the docs.";
    };

    stateDir = lib.mkOption {
      type = lib.types.str;
      readOnly = true;
      default = stateDir;
      description = "Where a run writes its state and its last reading.";
    };
  };

  config = lib.mkIf cfg.enable (
    {
      assertions = [
        {
          assertion = builtins.match "[0-9]+(s|min|h)" cfg.interval != null;
          message = "broadwell.watchdog.interval must be one number with s, min or h, got '${cfg.interval}'";
        }
        {
          assertion = !cfg.webhookArmed || (options ? sops);
          message = "broadwell.watchdog is armed with a webhook file and renders it through sops-nix: import sops-nix.nixosModules.sops (systems/broadwell-modules.nix).";
        }
      ];

      systemd.services.${name} = {
        description = "Page when evo-x2 or the DNS of the LAN stops answering";
        # The commands the script names: the nixpkgs wrappers put their own
        # inputs first, and these come from the unit, where the test can
        # replace them.
        path = [
          pkgs.iputils
          pkgs.bind.dnsutils
          pkgs.curl
          tcpProbe
        ];
        serviceConfig = {
          Type = "oneshot";
          DynamicUser = true;
          StateDirectory = name;
          LoadCredential = lib.optionals cfg.webhookArmed [
            "webhook:${config.sops.secrets.${secret}.path}"
          ];
          ExecStart =
            "${lib.optionalString cfg.webhookArmed "${pkgs.coreutils}/bin/env WEBHOOK_FILE=%d/webhook "}${lib.getExe script}"
            + " ${stateDir} ${cfg.watchedAddress} ${cfg.dnsAddress} ${cfg.dnsName}"
            + " ${toString cfg.failAfter} ${toString cfg.remindAfter}";
          MemoryMax = "256M";
          MemorySwapMax = "0";
          NoNewPrivileges = true;
          PrivateTmp = true;
          ProtectSystem = "strict";
          ProtectHome = true;
          ProtectKernelTunables = true;
          ProtectKernelModules = true;
          ProtectControlGroups = true;
          RestrictAddressFamilies = [
            "AF_INET"
            "AF_INET6"
            "AF_UNIX"
            "AF_NETLINK"
          ];
          RestrictNamespaces = true;
          RestrictRealtime = true;
          LockPersonality = true;
        };
      };

      systemd.timers.${name} = {
        description = "Probe evo-x2 and the DNS of the LAN every minute";
        wantedBy = [ "timers.target" ];
        timerConfig = {
          OnBootSec = "2min";
          OnUnitActiveSec = cfg.interval;
          AccuracySec = "1s";
        };
      };
    }
    // lib.optionalAttrs (options ? sops) {
      # Inside the `mkIf`, as forgejo-runner.nix has it: beside it these lines
      # are a module of their own, and a system that is armed declares no
      # secret.
      sops.secrets = lib.optionalAttrs cfg.webhookArmed {
        ${secret} = {
          sopsFile = cfg.webhookFile;
          key = "discord_webhook";
          mode = "0400";
        };
      };
    }
  );
}
