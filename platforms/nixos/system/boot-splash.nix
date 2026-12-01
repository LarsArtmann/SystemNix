# Boot splash (Plymouth) and the console hand-over of the rescue and
# emergency shells (2026-12-01, owner request: "add plymouth for emergency
# recovery").
#
# What the splash changes on this box: plymouthd owns tty1 from the initrd
# until plymouth-quit, and SDDM starts after that (nixpkgs sddm.nix). The
# boot log that boot.nix keeps on the console is no longer printed by
# default:
#   Esc          toggles plymouth's details view (the console log on tty1)
#   Ctrl+Alt+F2  the kernel console (console=tty2 in boot.nix)
#
# Two contracts ride along, each pinned at eval time further down:
#
#  1. rescue.service and emergency.service start with OR without a splash.
#     Upstream ships `ExecStartPre=-plymouth --wait quit` because the splash
#     is optional: a failing ExecStartPre fails the unit, and a failed unit
#     is no shell. nixpkgs' plymouth module rewrites the line as an
#     UNPREFIXED `plymouth quit --wait` (preStartQuitFixup), flag after the
#     command. Measured on plymouth 26.134.222 with no daemon running:
#     `plymouth quit --wait` exits 1, `plymouth --wait quit` exits 0. So the
#     nixpkgs line fails the shell in every boot that never showed a splash
#     (the kdump capture boot, a plymouthd that failed to start). Upstream's
#     exact line is restored here, for the system and for the initrd.
#
#  2. The kdump capture boot never runs plymouth. boot.crashDump kexec-loads
#     THIS initrd and THIS system and boots them into rescue.target inside a
#     512 MiB kernel (modules/nixos/services/kdump-capture-path.nix). The
#     capture boot of 2026-11-29 had MemAvailable 62808 kB when it wrote the
#     dump (/var/crash/20261129-141702/capture-boot-meminfo.txt). A
#     plymouthd there would re-initialise the GPU in a one-CPU kernel and,
#     with --attach-to-session, redirect the rescue console into its own
#     log. /proc/vmcore exists only in that boot, so every plymouth unit
#     carries ConditionPathExists=!/proc/vmcore. The unit list is checked
#     against the package at build time (the gate further down): a unit
#     added upstream fails the build instead of slipping through.
{
  config,
  lib,
  pkgs,
  ...
}:

let
  # Same discriminator as kdump-capture-path.nix.
  captureBootMarker = "/proc/vmcore";

  skipInCaptureBoot = {
    unitConfig.ConditionPathExists = "!${captureBootMarker}";
  };

  plymouthClient = lib.getExe' config.boot.plymouth.package "plymouth";

  quitSplashBeforeShell = {
    serviceConfig.ExecStartPre = lib.mkForce [
      ""
      "-${plymouthClient} --wait quit"
    ];
  };

  # The units nixpkgs' plymouth module wires in each context (the wantedBy
  # lines of its `systemd.services` and `boot.initrd.systemd.services`
  # blocks). Every name is a unit the plymouth package ships, so each entry
  # renders as a drop-in (overrides.conf); a name without a package unit
  # would render a new, empty unit file instead.
  systemPlymouthUnits = [
    "plymouth-halt"
    "plymouth-kexec"
    "plymouth-poweroff"
    "plymouth-reboot"
    "plymouth-quit"
    "plymouth-quit-wait"
    "plymouth-read-write"
    "plymouth-start"
    "systemd-ask-password-plymouth"
  ];
  initrdPlymouthUnits = [
    "plymouth-halt"
    "plymouth-kexec"
    "plymouth-poweroff"
    "plymouth-reboot"
    "plymouth-quit"
    "plymouth-quit-wait"
    "plymouth-read-write"
    "plymouth-start"
    "plymouth-switch-root"
    "plymouth-switch-root-initramfs"
    "systemd-ask-password-plymouth"
  ];
  guardedUnitNames = systemPlymouthUnits ++ initrdPlymouthUnits;

  isGuarded = unit: (unit.unitConfig.ConditionPathExists or [ ]) == "!${captureBootMarker}";

  quitsSplashFirst =
    unit:
    unit.serviceConfig.ExecStartPre == [
      ""
      "-${plymouthClient} --wait quit"
    ];

  # Contract 2, build-time half: the package ships no unit this module does
  # not know about.
  captureBootGuardGate = pkgs.runCommand "plymouth-capture-boot-guard" { } ''
    set -eu
    units_dir=${config.boot.plymouth.package}/lib/systemd/system
    shipped="$(
      cd "$units_dir" \
        && find . -maxdepth 1 \( -name '*.service' -o -name '*.path' \) -printf '%f\n' | sort
    )"
    if [ -z "$shipped" ]; then
      echo "boot-splash.nix: no units under $units_dir, the capture-boot guard list cannot be checked" >&2
      exit 1
    fi
    guarded=" ${lib.concatStringsSep " " guardedUnitNames} "
    unguarded="$(
      printf '%s\n' "$shipped" | while IFS= read -r unit; do
        name="''${unit%.*}"
        case "$guarded" in
          *" $name "*) ;;
          *) printf '%s ' "$name" ;;
        esac
      done
    )"
    if [ -n "$unguarded" ]; then
      echo "boot-splash.nix: plymouth ships unit(s) this module does not keep out of the kdump capture boot: $unguarded" >&2
      echo "Add each one to the unit list in platforms/nixos/system/boot-splash.nix (ConditionPathExists=!${captureBootMarker})." >&2
      exit 1
    fi
    touch "$out"
  '';
in
{
  boot.plymouth = {
    enable = true;
    theme = "bgrt";
  };

  systemd = lib.mkMerge [
    { services = lib.genAttrs systemPlymouthUnits (_: skipInCaptureBoot); }
    {
      paths.systemd-ask-password-plymouth = skipInCaptureBoot;

      services = {
        rescue = quitSplashBeforeShell;
        emergency = quitSplashBeforeShell;
      };
    }
  ];

  boot.initrd.systemd = lib.mkMerge [
    { services = lib.genAttrs initrdPlymouthUnits (_: skipInCaptureBoot); }
    {
      paths.systemd-ask-password-plymouth = skipInCaptureBoot;

      services = {
        rescue = quitSplashBeforeShell;
        emergency = quitSplashBeforeShell;
      };
    }
  ];

  system.extraDependencies = [ captureBootGuardGate ];

  assertions = [
    {
      assertion =
        lib.all (name: isGuarded config.systemd.services.${name}) systemPlymouthUnits
        && isGuarded config.systemd.paths.systemd-ask-password-plymouth;
      message = "boot-splash: a system plymouth unit lost its ConditionPathExists=!${captureBootMarker} drop-in (platforms/nixos/system/boot-splash.nix). The kdump capture boot runs this system inside a 512 MiB kernel with /proc/vmcore present; a plymouthd started there re-initialises the GPU and redirects the rescue console into its own log (kdump-capture-path.nix). Restore the drop-in.";
    }
    {
      assertion =
        lib.all (name: isGuarded config.boot.initrd.systemd.services.${name}) initrdPlymouthUnits
        && isGuarded config.boot.initrd.systemd.paths.systemd-ask-password-plymouth;
      message = "boot-splash: an initrd plymouth unit lost its ConditionPathExists=!${captureBootMarker} drop-in (platforms/nixos/system/boot-splash.nix). The kdump capture boot kexec-loads this very initrd; restore the drop-in.";
    }
    {
      assertion = lib.all quitsSplashFirst [
        config.systemd.services.rescue
        config.systemd.services.emergency
        config.boot.initrd.systemd.services.rescue
        config.boot.initrd.systemd.services.emergency
      ];
      message = "boot-splash: rescue.service / emergency.service must run `-${plymouthClient} --wait quit`, upstream's line. nixpkgs ships `plymouth quit --wait` unprefixed; that form exits 1 whenever no splash is running (measured, plymouth 26.134.222), and a failed ExecStartPre is a unit without a shell (platforms/nixos/system/boot-splash.nix).";
    }
  ];
}
