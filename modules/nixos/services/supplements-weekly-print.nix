# Runbook: docs/services/supplements-weekly-print.md
# supplements-weekly-print — print the current ISO week's supplement-stack
# sheet every Monday 00:00 local through the tracking-papers print-safe
# pipeline (brief: tracking-papers
# docs/planning/2026-10-04_print-mechanism-brief.md, Option 2; Lars picked
# automation 2026-11-24).
#
# Why the pipeline lives in tracking-papers: the print pipeline is that
# repo's product concern (print-safe mirror, the generator, the gray-flood
# incident record). SystemNix owns only the schedule. The unit calls the
# flake-built app, which dry-run-validates before ink, verifies completion
# (print-safe's exit does NOT prove paper: the held-job mode), runs the
# bounded held-job release loop for an asleep printer, and records the
# outcome in the printer log.
#
# Alerting: Discord direct (onFailureP0), not toast-only. A 00:00 failure
# fires while nobody is at the desktop, so a toast is guaranteed unseen;
# this is the 2026-10-12 gatus-sole-resolver lesson (toast-only = one
# DND-suppressible signal) applied to a unit whose whole purpose is
# cadence guarantee.
#
# Not web-facing: no port, no vHost, no integration registry entry, no
# dashboard tile (tile coverage asserts only subdomain'd entries).
{ inputs, ... }:
{
  flake.nixosModules.supplements-weekly-print =
    {
      config,
      pkgs,
      lib,
      ...
    }:
    let
      cfg = config.services.supplements-weekly-print;
      primaryUser = config.users.primaryUser;
      primaryHome = config.users.users.${primaryUser}.home;
      # Upstream's own print-supplements-weekly bakes upstream's
      # tracking-papers CLI, and at the locked rev that CLI cannot build: its
      # flake's vendorHash literal no longer matches the module's go.mod, so
      # nix serves a module tree from the older go.mod and `go build
      # -mod=vendor` refuses the pair (the trap the upstream flake's own
      # comment describes, hit again). The hash below is a FIRST-HAND probe on
      # evo-x2 (specified AAAA -> got kVRWFARY…); DROP the override when the
      # CLI's failing FOD reports that `got` equals upstream's bake
      # (lib/lars-packages.nix "SHIM DOCTRINE").
      trackingPapers =
        inputs.tracking-papers.packages.${pkgs.stdenv.hostPlatform.system}.tracking-papers.overrideAttrs
          {
            vendorHash = "sha256-exHj0k/GnHvKagBrUWuvfy8uXH3lJ8LQVAQoAyGBtrQ=";
          };
      app = pkgs.callPackage "${inputs.tracking-papers}/pkgs/print-supplements-weekly.nix" {
        tracking-papers = trackingPapers;
        print-safe = inputs.tracking-papers.packages.${pkgs.stdenv.hostPlatform.system}.print-safe;
        weasyprint = pkgs.python312Packages.weasyprint;
      };
      inherit (import ../../../lib/default.nix lib)
        harden
        ioTier
        mkStateDir
        serviceOneshotDefaults
        onFailureP0
        ;
    in
    {
      options.services.supplements-weekly-print = {
        enable = lib.mkEnableOption "the Monday 00:00 supplement-stack sheet auto-print (tracking-papers print-safe pipeline)";

        onCalendar = lib.mkOption {
          type = lib.types.str;
          default = "Mon *-*-* 00:00:00";
          description = "OnCalendar schedule (default: Monday 00:00 local; Persistent replays a missed week at the next boot/resume).";
        };
      };

      config = lib.mkIf cfg.enable {
        systemd.tmpfiles.rules = [
          # Base dir for the staged weekly artifacts the app renders into
          # (sheets/ is deliberately untouched: gallery catalog edits stay
          # conscious). The app mkdir -p's the -sheets leaf itself.
          (mkStateDir "${primaryHome}/.local/state/tracking-papers" "0750" primaryUser "users")
        ];

        systemd.services.supplements-weekly-print = {
          description = "Print this ISO week's supplement-stack sheet (print-safe pipeline)";
          after = [ "cups.service" ];
          wants = [ "cups.service" ];
          onFailure = onFailureP0;
          serviceConfig = lib.mkMerge [
            {
              Type = "oneshot";
              ExecStart = lib.getExe app;
              User = primaryUser;
              # systemd does not export HOME for system services; WeasyPrint
              # (fontconfig/Pango) needs one. NEVER `%h`: in a system unit the
              # specifier resolves to the home of the user running systemd
              # (root), not the User= account — the 2026-11-30 first fire
              # died on `mkdir: cannot create directory '/root'` (exit 1
              # before rendering). Static path, like every sibling unit.
              Environment = [ "HOME=${primaryHome}" ];
              # generator + WeasyPrint + print-safe (<=600s printer wait)
              # + release loop (<=600s): the 5min oneshot floor is too short.
              TimeoutStartSec = "25min";
            }
            (harden {
              MemoryMax = "512M";
              # read-only, not the harden default `true`: with /home fully
              # hidden the ReadWritePaths below grant nothing (rehearsed
              # 2026-12-01 under the real sandbox: `mkdir: cannot create
              # directory '/home'` even with HOME fixed). read-only keeps the
              # rest of /home visible and the listed carve-outs writable.
              ProtectHome = "read-only";
              ReadWritePaths = [
                "${primaryHome}/projects/tracking-papers/docs"
                "${primaryHome}/.local/state/tracking-papers"
                "${primaryHome}/.cache/fontconfig"
              ];
            })
            ioTier.background
            (serviceOneshotDefaults { })
          ];
        };

        systemd.timers.supplements-weekly-print = {
          description = "Weekly supplement sheet print cadence (Monday 00:00 local)";
          wantedBy = [ "timers.target" ];
          timerConfig = {
            OnCalendar = cfg.onCalendar;
            Persistent = true;
          };
        };
      };
    };
}
