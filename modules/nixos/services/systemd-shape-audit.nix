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
#
# HOST-SIDE CLASS 12 (2026-12-16): ExecStart given as a list of several
# commands on a unit that is not Type=oneshot. NixOS and home-manager render
# one ExecStart= line per element and systemd takes the LAST line as the
# command: keepassxc.service shipped with three lines on 2026-12-15 (the
# gate, KeePassXC, the vault), systemd refused the unit as bad-setting and
# KeePassXC was down from 22:14 to 04:26 while four assertions compared the
# list elements. Covered: system units, NixOS user units and every
# home-manager user's units.
{
  inputs,
  ...
}:
{
  flake.nixosModules.systemd-shape-audit =
    {
      config,
      lib,
      options,
      ...
    }:
    let
      shadowingUserManagers = builtins.filter (
        name:
        builtins.match "user@[0-9]+" name != null
        && config.systemd.services.${name}.overrideStrategy != "asDropin"
      ) (builtins.attrNames config.systemd.services);
      # The ExecStart= lines a unit renders: one per non-empty element of its
      # list; a bare string is one line and [ "" "one line" ] is the reset idiom.
      execStartLines =
        service:
        builtins.filter (line: line != "") (
          let
            e = service.serviceConfig.ExecStart or (service.Service.ExecStart or null);
          in
          if builtins.isList e then e else [ e ]
        );
      # Units that are not Type=oneshot and render more than one ExecStart= line.
      multiLineStart =
        services:
        builtins.filter (
          name:
          builtins.length (execStartLines services.${name}) > 1
          && (services.${name}.serviceConfig.Type or (services.${name}.Service.Type or "simple")) != "oneshot"
        ) (builtins.attrNames services);
      multiLineStarts =
        map (name: "systemd.services.${name}") (multiLineStart config.systemd.services)
        ++ map (name: "systemd.user.services.${name}") (multiLineStart config.systemd.user.services)
        ++ lib.optionals (options ? home-manager) (
          lib.concatLists (
            lib.mapAttrsToList (
              user: home:
              map (name: "home-manager.users.${user}.systemd.user.services.${name}") (
                multiLineStart home.systemd.user.services
              )
            ) config.home-manager.users
          )
        );
    in
    {
      imports = [ inputs.nixos-modules.nixosModules.systemd-shape-audit ];

      config.assertions = [
        {
          assertion = shadowingUserManagers == [ ];
          message = "systemd.services defines ${lib.concatStringsSep ", " shadowingUserManagers} as a FULL unit instead of a drop-in (overrideStrategy = \"asDropin\"). A full user@<uid>.service shadows the user@.service template and has no ExecStart, so systemd refuses it, logind cannot start the user manager, and SDDM cannot create a session (no desktop). Set overrideStrategy = \"asDropin\" on that entry.";
        }
        {
          assertion = multiLineStarts == [ ];
          message = "systemd-shape-audit: ExecStart of ${lib.concatStringsSep ", " multiLineStarts} is a list of several commands on a unit that is not Type=oneshot. One ExecStart= line is rendered per element and systemd takes the LAST line as the command. Give one string (lib.escapeSystemdExecArgs in NixOS) or [ \"\" \"one line\" ].";
        }
      ];
    };
}
