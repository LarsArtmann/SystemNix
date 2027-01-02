# Fullscreen shutdown countdown overlay on all monitors (Quickshell layer-shell)
_: {
  flake.nixosModules.shutdown-overlay =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      cfg = config.services.shutdown-overlay;

      # A store-path STRING, not the bare path: restartTriggers fingerprints its
      # value, and a bare path resolves inside the whole flake source, so every
      # unrelated commit would restart the overlay.
      shutdownOverlayShell = "${./shutdown-overlay}";
    in
    {
      options.services.shutdown-overlay = {
        enable = lib.mkEnableOption "Fullscreen shutdown countdown overlay on every monitor, above fullscreen windows";

        thresholdSeconds = lib.mkOption {
          type = lib.types.ints.positive;
          default = 60;
          description = "Show the overlay once the scheduled shutdown is this many seconds away";
        };
      };

      config = lib.mkIf cfg.enable {
        systemd.user.services.shutdown-overlay = {
          description = "Fullscreen shutdown countdown overlay on all monitors";
          # Bind to niri.service after 2026-12-31 display-manager restart left graphical-session.target active
          after = [
            "graphical-session.target"
            "niri.service"
          ];
          partOf = [
            "graphical-session.target"
            "niri.service"
          ];
          wantedBy = [
            "graphical-session.target"
            "niri.service"
          ];

          environment = {
            SHUTDOWN_OVERLAY_THRESHOLD = toString cfg.thresholdSeconds;
          };

          restartTriggers = [ shutdownOverlayShell ];

          serviceConfig = {
            Type = "simple";
            ExecStart = "${lib.getExe pkgs.quickshell} -p ${shutdownOverlayShell}";
            Restart = "always";
            RestartSec = "5s";
            MemoryMax = "256M";
            MemoryLow = lib.mkIf ((config.systemnix.desktopReclaimFloor or "0") != "0") "128M";
          };

          unitConfig = {
            StartLimitBurst = 5;
            StartLimitIntervalSec = 120;
          };
        };
      };
    };
}
