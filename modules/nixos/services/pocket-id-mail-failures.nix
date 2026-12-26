# Pocket ID mail send failures: a textfile collector for node_exporter.
#
# Pocket ID sends straight to Resend on :465 (implicit TLS), outside the
# mail relay, so the relay's bounce rule never sees its failures, and the
# Gatus "Pocket ID" probe reads /healthz. A broken SMTP path sat from
# 2026-08-18 to 2026-09-06 with zero alerts. This collector reads the unit's
# journal for the two error fragments every failed send carries in 2.19.3
# ("failed to send email", "failed to configure emailer") and exports
# counters and a gauge (scripts/pocket-id-mail-failures-collector.sh).
#
# SPLIT with services.pocket-id's own units (different concern, different
# prom file, one owner per file): Pocket ID serves OIDC; this reads what its
# journal says about mail it could not send.
#
# Alerting: the SigNoz rule "Pocket ID Mail Send Failed" pages on
# increase(node_pocket_id_mail_failed_total[10m]); the Gatus check "Pocket ID
# Mail" reads the prom lines (a failure in the window, or a collector that
# stopped writing).
_: {
  flake.nixosModules.pocket-id-mail-failures =
    {
      config,
      pkgs,
      lib,
      ...
    }:
    let
      inherit (import ../../../lib/default.nix lib)
        harden
        serviceOneshotDefaults
        onFailure
        ;

      cfg = config.services.pocket-id-mail-failures;

      textfileDir = "/var/lib/prometheus-node-exporter/textfile_collectors";
    in
    {
      options.services.pocket-id-mail-failures = {
        enable = lib.mkEnableOption "Pocket ID mail send failure metrics (its journal → node_exporter textfile)";

        windowSeconds = lib.mkOption {
          type = lib.types.ints.positive;
          default = 3600;
          description = "Rolling window for the failure-count gauge, in seconds.";
        };

        interval = lib.mkOption {
          type = lib.types.str;
          default = "2min";
          description = "Collection interval (OnUnitActiveSec).";
        };
      };

      config = lib.mkIf cfg.enable {
        systemd.services.pocket-id-mail-failures = {
          description = "Pocket ID mail send failure metrics collector (textfile)";
          startLimitBurst = 5;
          startLimitIntervalSec = 300;
          inherit onFailure;
          after = [ "pocket-id.service" ];
          path = [
            pkgs.systemd
            pkgs.gnugrep
            pkgs.gawk
            pkgs.coreutils
          ];
          serviceConfig = lib.mkMerge [
            {
              Type = "oneshot";
              User = "root";
              StateDirectory = "pocket-id-mail-failures";
            }
            (harden {
              ReadWritePaths = [ textfileDir ];
              # CAP_FOWNER for the sticky-dir rename over a foreign-owned
              # prom (mail-relay class). No device access needed.
              CapabilityBoundingSet = "CAP_FOWNER";
              MemoryMax = "512M";
            })
            (serviceOneshotDefaults { })
          ];
          script = ''
            OUT="${textfileDir}/pocket-id-mail-failures.prom" \
            TEXTFILE_DIR="${textfileDir}" \
            STATE_DIR="''${STATE_DIRECTORY:-/var/lib/pocket-id-mail-failures}" \
            WINDOW=${toString cfg.windowSeconds} \
            exec ${pkgs.bash}/bin/bash ${../../../scripts/pocket-id-mail-failures-collector.sh}
          '';
        };

        systemd.timers.pocket-id-mail-failures = {
          description = "Collect Pocket ID mail send failures every ${cfg.interval}";
          wantedBy = [ "timers.target" ];
          timerConfig = {
            OnBootSec = "3min";
            OnUnitActiveSec = cfg.interval;
            Persistent = true;
          };
        };
      };
    };
}
