# Eval-time audit: INVALID or RACY systemd unit SHAPES that systemd itself
# either refuses to load or accepts while silently arming a failure cascade —
# ten bug classes, all with live incident history (oneshot+invalid-Restart,
# timer+Restart≠no, PathExists path units, literal $HOME in user-unit Exec
# lines, script options nested in serviceConfig, shared RuntimeDirectory,
# unbounded boot-blocking oneshots, OnFailure in serviceConfig,
# [Service]-keys-in-unitConfig, is-active probes vs oneshots). Full class
# narratives: docs/agents/systemd.md gotchas + the collection module header.
#
# DELEGATED (2026-11-13, SUPERB wave A1a): the 10-class walker + its four
# allow* options live in the collection (github:LarsArtmann/nixos-modules,
# modules/systemd-shape-audit — a contract check pinning all ten class
# detections + negative legs travel with it). This layer only imports it;
# evo-x2 consumes it via the modules/nixos auto-discovery map, and the
# fleet-file mutation legs in scripts/negative-test-lints.sh (shapeaudit
# group) keep proving the HOST integration end-to-end through this lock.
#
# HOST-SIDE CLASS 11 (2026-12-12): a `user@<uid>` entry in systemd.services
# without overrideStrategy = "asDropin" is written as a FULL unit file, which
# shadows the user@.service template the systemd package ships and carries no
# ExecStart. systemd then refuses the unit ("Service has no ExecStart="),
# logind cannot start the user manager, session creation fails, SDDM's greeter
# crashes, and the desktop is simply gone after the boot. Live on gen 1044
# (modules/nixos/desktop/audio.nix defined the RT rlimits that way); this
# assertion keeps the next such edit from reaching a deploy.
{
  inputs,
  ...
}:
{
  flake.nixosModules.systemd-shape-audit =
    {
      config,
      lib,
      ...
    }:
    let
      shadowingUserManagers = builtins.filter (
        name:
        builtins.match "user@[0-9]+" name != null
        && config.systemd.services.${name}.overrideStrategy != "asDropin"
      ) (builtins.attrNames config.systemd.services);
    in
    {
      imports = [ inputs.nixos-modules.nixosModules.systemd-shape-audit ];

      config.assertions = [
        {
          assertion = shadowingUserManagers == [ ];
          message = "systemd.services defines ${
            lib.concatStringsSep ", " shadowingUserManagers
          } as a FULL unit instead of a drop-in (overrideStrategy = \"asDropin\"). A full user@<uid>.service shadows the user@.service template and has no ExecStart, so systemd refuses it, logind cannot start the user manager, and SDDM cannot create a session (no desktop). Set overrideStrategy = \"asDropin\" on that entry.";
        }
      ];
    };
}
