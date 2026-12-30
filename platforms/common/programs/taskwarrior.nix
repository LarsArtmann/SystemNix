{
  pkgs,
  lib,
  config,
  ...
}:
let
  machineSeed = "${config.home.username}@${pkgs.stdenv.hostPlatform.system}";

  toVariantNibble = {
    "0" = "8";
    "1" = "9";
    "2" = "a";
    "3" = "b";
    "4" = "8";
    "5" = "9";
    "6" = "a";
    "7" = "b";
    "8" = "8";
    "9" = "9";
    "a" = "a";
    "b" = "b";
    "c" = "8";
    "d" = "9";
    "e" = "a";
    "f" = "b";
  };

  deriveUuid =
    seed:
    let
      h = builtins.hashString "sha256" "taskchampion-${seed}";
      p1 = lib.strings.substring 0 8 h;
      p2 = lib.strings.substring 8 4 h;
      p3 = builtins.substring 0 3 (lib.strings.substring 12 4 h) + "4";
      p4raw = lib.strings.substring 16 4 h;
      p4 = toVariantNibble.${builtins.substring 0 1 p4raw} + builtins.substring 1 3 p4raw;
      p5 = lib.strings.substring 20 12 h;
    in
    "${p1}-${p2}-${p3}-${p4}-${p5}";
  taskwarrior = pkgs.taskwarrior3.overrideAttrs (old: {
    doCheck = false;
    # MERGE, not replace (2026-11-12 fixwave3b): the taskchampion
    # pkg-config overlay carries a CMAKE_EXE_LINKER_FLAGS leg that the
    # attrset form here silently dropped.
    cmakeFlags = (old.cmakeFlags or [ ]) ++ [
      (pkgs.lib.cmakeBool "SYSTEM_CORROSION" true)
      (pkgs.lib.cmakeBool "ENABLE_TLS_NATIVE_ROOTS" true)
    ];
    # taskwarrior 3.6.0 ships cxxbridge-cmd 1.0.205 whose embedded
    # Cargo.lock pins clap 4.6.7; nixpkgs' root-lock cargo vendor has 4.6.6
    # (same for indexmap/syn/unicode-ident). Rewrite that lock in the
    # writable vendor copy so Corrosion's cargo install resolves offline;
    # drop when nixpkgs patches the crate.
    preConfigure = (old.preConfigure or "") + ''
      cxxbridge_lock="$NIX_BUILD_TOP/taskwarrior-3.6.0-vendor/source-registry-0/cxxbridge-cmd-1.0.205/Cargo.lock"
      substituteInPlace "$cxxbridge_lock" \
        --replace-fail 'version = "4.6.7"' 'version = "4.6.6"' \
        --replace-fail 'aa8876b300ab35ba921adea3dfd70157a46249b33f95c9084ae5709785478946' '473c7e07f409a8d772161724aa8db6a765a2532a70f9667eeb7b49d3d02fbdca' \
        --replace-fail 'ec0797fb7aeb1406c84efac526901f7ec3ead2124f946b494e72879d4b54704d' '7b48fea5a88e9ae728a2dcbedbfc0e730f7d60da42e1cb049a83c9fb8b789889' \
        --replace-fail 'version = "1.1.1"' 'version = "1.1.0"' \
        --replace-fail '1c133bc6a41be0d194c306b5506d15e6feeea7b1d6604bd3f8310dfb2ca96486' 'c8d4a3bb8b1e0c1050499d1815f5ab16d04f0959b233085fb31653fbfc9d98f9' \
        --replace-fail 'version = "2.14.2"' 'version = "2.14.0"' \
        --replace-fail 'cc4e190f5d26ca7051642629da2c52fc03bde85a03197c99408dcd291734c855' 'd466e9454f08e4a911e14806c24e16fba1b4c121d1ea474396f396069cf949d9' \
        --replace-fail 'version = "3.0.7"' 'version = "3.0.3"' \
        --replace-fail 'd62a2e0561533f2ca2561d0cf27fd9fedb640a1bf2616ff5d5c80d99017faadc' '53e9bae58849f64dfa4f5d5ae372c8341f7305f82a3868709269343628b659a3' \
        --replace-fail 'version = "1.0.26"' 'version = "1.0.24"' \
        --replace-fail 'd245f478577f809a851594d02313b640fb437e0bb33866753cff937863096954' 'e6e4313cd5fcd3dad5cafa179702e2b244f760991f45397d14d4ebf38247da75'
    '';
  });
in
{
  programs.taskwarrior = {
    enable = true;
    package = taskwarrior;

    config = {
      confirmation = false;
      recurrence = {
        enabled = "yes";
        confirmation = false;
      };

      report = {
        minimal = {
          filter = "status:pending";
          columns = "id,project,tags,start.age,description";
          labels = "ID,Project,Tags,Started,Description";
          sort = "project+,description+";
        };

        next = {
          filter = "status:pending limit:20";
          columns = "id,start.age,entry.age,project,tags,recur,wait.remaining,scheduled,urgency,due,description";
          labels = "ID,Active,Age,Project,Tag,Recur,Wait,Sched,Urg,Due,Description";
          sort = "urgency-";
        };

        agent = {
          filter = "status:pending +agent limit:50";
          columns = "id,source,start.age,description";
          labels = "ID,Source,Active,Description";
          sort = "entry+";
        };
      };

      uda.source.type = "string";
      uda.source.label = "Source";

      sync = {
        server = {
          url = "https://tasks.home.lan";
          client_id = deriveUuid machineSeed;
        };
      };
    };

    # The sync encryption secret is per-host private material (sops on
    # NixOS) and is never written into the generated taskrc, which lives in
    # the world-readable store. NixOS renders it as an included fragment.
    extraConfig =
      lib.optionalString pkgs.stdenv.hostPlatform.isLinux ''
        include /run/secrets/taskwarrior-sync-config
      ''
      + ''
        # Catppuccin Mocha color theme (xterm-256 palette)
        color.title=on color0
        color.header=on color0
        color.footnote=on color0
        color.message=on color0
        color.error=on color0
        color.debug=on color0

        color.overdue=color203
        color.due.today=color222
        color.due=color222
        color.scheduled=color115
        color.active=color147
        color.recurring=color183
        color.blocked=color203
        color.blocking=color216

        color.tagged=on color238
        color.tag.none=
        color.project.none=

        color.uda.priority.H=color203
        color.uda.priority.M=color222
        color.uda.priority.L=color115

        color.summary.background=on color236
        color.summary.bar=on color75
        color.history.add=color115
        color.history.done=color115
        color.history.delete=color203

        color.burndown.pending=color75
        color.burndown.done=color115
        color.burndown.started=color216

        color.sync.added=color115
        color.sync.changed=color222
        color.sync.rejected=color203

        color.calendar.today=color232 on color222
        color.calendar.due=color232 on color203
        color.calendar.overdue=color232 on color203
        color.calendar.weekend=color244
        color.calendar.holiday=color183

        color.report.minimal.filter=on color242
        color.report.next.filter=on color242
        color.report.agent.filter=on color242

        color.alternate=on color238
      '';
  };

  systemd.user = lib.mkIf pkgs.stdenv.hostPlatform.isLinux {
    services = {
      taskwarrior-backup = {
        Unit = {
          Description = "Taskwarrior backup — export all tasks as JSON";
          OnFailure = [ "taskwarrior-backup-failure.service" ];
        };
        Service = {
          Type = "oneshot";
          ExecStart =
            let
              taskwarriorBackup = pkgs.writeShellApplication {
                name = "taskwarrior-backup";
                runtimeInputs = [
                  taskwarrior
                  pkgs.coreutils
                  pkgs.findutils
                ];
                text = ''
                  BACKUP_DIR="$HOME/backups/taskwarrior"
                  mkdir -p "$BACKUP_DIR"
                  STAMP="$(date '+%Y-%m-%d_%H-%M-%S')"
                  task export > "$BACKUP_DIR/tasks-$STAMP.json"
                  find "$BACKUP_DIR" -name "tasks-*.json" -mtime +30 -delete
                  echo "taskwarrior-backup: exported to tasks-$STAMP.json"
                '';
              };
            in
            "${taskwarriorBackup}/bin/taskwarrior-backup";
        };
      };
      taskwarrior-backup-failure = {
        Unit = {
          Description = "Notify on taskwarrior backup failure";
        };
        Service = {
          Type = "oneshot";
          ExecStart = "${lib.getExe pkgs.libnotify} -u critical 'Taskwarrior backup failed' 'Check systemctl --user status taskwarrior-backup'";
        };
      };
    };
    timers.taskwarrior-backup = {
      Unit = {
        Description = "Daily Taskwarrior backup timer";
      };
      Timer = {
        OnCalendar = "daily";
        Persistent = true;
        RandomizedDelaySec = "30m";
      };
      Install = {
        WantedBy = [ "timers.target" ];
      };
    };
  };
}
