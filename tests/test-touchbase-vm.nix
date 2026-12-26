# VM test for services.touchbase (modules/nixos/services/touchbase.nix, the
# host layer over inputs.touchbase.nixosModules.default).
#
# The resolved shape is tests/test-touchbase.nix; the arming gate against
# fixtures runs there too. This test verifies what only the assembled SYSTEM
# can prove, each leg under the unit's real sandbox:
#   1. A dry run starts at boot: the daemon comes up under upstream's
#      hardening and the tree's, keeps its store in the state directory
#      (0700, the service account), finishes its boot scan and keeps running.
#      The CLI reads the store as the service account.
#   2. Armed with placeholders, the unit is skipped, not failed: inactive,
#      Result=exec-condition, no restart, and the journal names every key.
#   3. The nightly copy skips cleanly while no store exists, and the pool
#      directory is there for the service account.
#   4. With filled credentials the armed daemon starts and keeps its store.
#   5. The nightly copy is a valid copy of the live store, made by the
#      store's owner, leaving no root-owned file in the state directory and
#      no sidecar beside the copies.
#   6. A stop is clean.
{
  pkgs,
  inputs,
  ...
}:
let
  touchbaseModule =
    (import ../modules/nixos/services/touchbase.nix { inherit inputs; }).flake.nixosModules.touchbase;
  # The layer declares its catalog entry unconditionally: a host that
  # imports it co-imports the catalog, as every real host does.
  catalogModule = (import ../modules/nixos/services/catalog.nix { }).flake.nixosModules.catalog;

  # The options of the proxy's client list, in the shape the real module
  # declares them, and two stand-ins for its units: the mint (which writes
  # the client's key file) and the proxy itself. The armed daemon is
  # ordered after both and reads the key file the mint leaves.
  aiMeterStubs = {
    options.services.ai-meter = {
      enable = pkgs.lib.mkOption {
        type = pkgs.lib.types.bool;
        default = false;
      };
      clients = pkgs.lib.mkOption {
        type = pkgs.lib.types.attrsOf (
          pkgs.lib.types.submodule {
            options = {
              user = pkgs.lib.mkOption { type = pkgs.lib.types.str; };
              envKey = pkgs.lib.mkOption { type = pkgs.lib.types.nullOr pkgs.lib.types.str; };
            };
          }
        );
        default = { };
      };
    };
  };
  aiModelStub = {
    options.services.llama-chat.alias = pkgs.lib.mkOption { type = pkgs.lib.types.str; };
  };
  aiMeterUnits = {
    # The client list is what the real mint reads; this stand-in reads it
    # the same way and writes one key file per client.
    systemd.services.ai-meter-keys = {
      description = "stand-in for the mint: one key file per proxy client";
      wantedBy = [ "multi-user.target" ];
      before = [ "touchbase.service" ];
      serviceConfig = {
        Type = "oneshot";
        RemainAfterExit = true;
        ExecStart = pkgs.writeScript "ai-meter-keys-stand-in" ''
          #!${pkgs.runtimeShell}
          set -eu
          install -d -m 0711 /run/ai-meter-keys
          printf 'TOUCHBASE_AI_API_KEY=test-key\n' > /run/ai-meter-keys/touchbase.env
          chown touchbase:touchbase /run/ai-meter-keys/touchbase.env
          chmod 0400 /run/ai-meter-keys/touchbase.env
        '';
      };
    };
    systemd.services.ai-meter = {
      description = "stand-in for the proxy: nothing listens here";
      wantedBy = [ "multi-user.target" ];
      serviceConfig = {
        Type = "oneshot";
        RemainAfterExit = true;
        ExecStart = "${pkgs.coreutils}/bin/true";
      };
    };
  };

  keys = [
    "TOUCHBASE_SENDER_NAME"
    "TOUCHBASE_SENDER_LINES"
    "PINGEN2_CLIENT_ID"
    "PINGEN2_CLIENT_SECRET"
    "PINGEN2_ORGANISATION_ID"
  ];
in
{
  name = "touchbase-vm";

  nodes = {
    dryrun =
      { ... }:
      {
        imports = [
          touchbaseModule
          catalogModule
        ];
        services.touchbase.enable = true;
      };

    armed =
      { ... }:
      {
        imports = [
          touchbaseModule
          catalogModule
          aiMeterStubs
          aiModelStub
          aiMeterUnits
        ];
        services.touchbase = {
          enable = true;
          dryRun = false;
          backup.enable = true;
          # A plain file where the host renders the sops template.
          environmentFile = "/var/lib/touchbase-test/env";
        };
        services.ai-meter.enable = true;
        services.llama-chat.alias = "test-brain";
        environment.systemPackages = [ pkgs.sqlite ];
        # The secret file as a host renders it before the owner fills the
        # sops file: one PLACEHOLDER per key.
        systemd.services.touchbase-test-placeholder = {
          description = "placeholder credentials for the armed leg";
          wantedBy = [ "multi-user.target" ];
          before = [ "touchbase.service" ];
          serviceConfig = {
            Type = "oneshot";
            ExecStart = pkgs.writeScript "touchbase-test-placeholder" ''
              #!${pkgs.runtimeShell}
              set -eu
              install -d -m 0755 /var/lib/touchbase-test
              {
                ${pkgs.lib.concatStringsSep "\n" (
                  map (key: "printf '%s=PLACEHOLDER\\n' ${pkgs.lib.escapeShellArg key}") keys
                )}
              } > /var/lib/touchbase-test/env
              chmod 0644 /var/lib/touchbase-test/env
            '';
          };
        };
        # The pool's mount point, without a pool: the leaf creator runs
        # against it exactly as on the host.
        systemd.tmpfiles.rules = [ "d /mnt/pool 0755 root root -" ];
      };
  };

  testScript = ''
    start_all()

    with subtest("1. a dry run starts at boot under its sandbox and keeps its store"):
        dryrun.wait_for_unit("touchbase.service")
        dryrun.succeed("systemctl is-active --quiet touchbase.service")
        unit = dryrun.succeed("systemctl cat touchbase.service")
        assert "--dry-run" in unit, "the dry-run unit lost its flag:\n" + unit
        # Type=simple: the unit is active before the daemon has said a word.
        dryrun.wait_until_succeeds("journalctl -u touchbase.service --no-pager | grep -c 'msg=\"daemon running\"' >/dev/null")
        journal = dryrun.succeed("journalctl -u touchbase.service --no-pager")
        assert "dry run, the daemon plans and gates only" in journal, journal
        assert 'msg="boot scan complete"' in journal, journal
        assert 'msg="daemon running"' in journal, journal
        dryrun.wait_for_file("/var/lib/touchbase/touchbase.db")
        dryrun.succeed("test \"$(stat -c %U /var/lib/touchbase/touchbase.db)\" = touchbase")
        dryrun.succeed("test \"$(stat -c %a /var/lib/touchbase)\" = 700")
        # The sandbox the unit runs under.
        props = dryrun.succeed(
            "systemctl show -p ProtectSystem -p ProtectHome -p NoNewPrivileges -p MemoryMax"
            " touchbase.service"
        )
        assert "ProtectSystem=strict" in props, props
        assert "NoNewPrivileges=yes" in props, props
        cap = [line for line in props.splitlines() if line.startswith("MemoryMax=")][0]
        assert not cap.endswith("infinity"), "the unit has no memory cap:\n" + props
        # The CLI reads the store as the service account (from /, not
        # from a directory that account may not enter).
        daemon = dryrun.succeed("systemctl show -p ExecStart --value touchbase.service")
        exe = daemon.split("{ path=")[1].split(";")[0]
        listing = dryrun.succeed(f"cd / && runuser -u touchbase -- {exe} --db /var/lib/touchbase/touchbase.db person-list")
        assert "0 person(s)" in listing, listing
        dryrun.succeed("systemctl show -p NRestarts --value touchbase.service | grep -qx 0")
        dryrun.fail("systemctl is-failed --quiet touchbase.service")

    with subtest("2. armed with placeholders the unit is skipped, not failed, and the journal says why"):
        # The unit is skipped by design, so there is no active state to wait
        # for: the boot's start job must have run and left its verdict.
        armed.wait_for_unit("multi-user.target")
        armed.wait_until_succeeds("systemctl show -p Result --value touchbase.service | grep -qx exec-condition")
        state = armed.succeed("systemctl show -p ActiveState -p SubState -p Result -p NRestarts touchbase.service")
        assert "ActiveState=inactive" in state, state
        assert "Result=exec-condition" in state, state
        assert "NRestarts=0" in state, state
        armed.fail("systemctl is-failed --quiet touchbase.service")
        journal = armed.succeed("journalctl -u touchbase.service --no-pager")
        assert "not starting: armed without its credentials" in journal, journal
        for key in ${builtins.toJSON keys}:
            assert "'" + key + "'" in journal, f"the refusal does not name {key}:\n" + journal
        armed.fail("test -e /var/lib/touchbase/touchbase.db")

    with subtest("3. the nightly copy skips cleanly while no store exists, and the pool directory is the owner's"):
        armed.succeed("systemctl start touchbase-backup.service")
        armed.succeed("systemctl show -p Result --value touchbase-backup.service | grep -qx success")
        journal = armed.succeed("journalctl -u touchbase-backup.service --no-pager")
        assert "does not exist yet" in journal, journal
        armed.succeed("test \"$(stat -c %U:%G /mnt/pool/backups/touchbase)\" = touchbase:touchbase")
        armed.succeed("test -z \"$(ls -A /mnt/pool/backups/touchbase)\"")

    with subtest("4. with filled credentials the armed daemon starts and keeps its store"):
        armed.succeed(
            "printf '%s\\n' 'TOUCHBASE_SENDER_NAME=Test Sender' 'TOUCHBASE_SENDER_LINES=Test Sender,Street 1,Town'"
            " 'PINGEN2_CLIENT_ID=c' 'PINGEN2_CLIENT_SECRET=s' 'PINGEN2_ORGANISATION_ID=o'"
            " > /var/lib/touchbase-test/env"
        )
        armed.succeed("systemctl start touchbase.service")
        armed.wait_for_unit("touchbase.service")
        armed.succeed("systemctl is-active --quiet touchbase.service")
        unit = armed.succeed("systemctl cat touchbase.service")
        assert "--dry-run" not in unit, "the armed unit still carries the dry-run flag:\n" + unit
        armed.wait_until_succeeds("journalctl -u touchbase.service --no-pager | grep -c 'msg=\"daemon running\"' >/dev/null")
        journal = armed.succeed("journalctl -u touchbase.service --no-pager")
        assert "armed, the secret file and the AI key are in place" in journal, journal
        assert 'msg="daemon running"' in journal, journal
        armed.wait_for_file("/var/lib/touchbase/touchbase.db")
        armed.succeed("systemctl show -p NRestarts --value touchbase.service | grep -qx 0")

    with subtest("5. the nightly copy is a valid copy of the live store, made by its owner"):
        armed.succeed("systemctl start touchbase-backup.service")
        armed.succeed("systemctl show -p Result --value touchbase-backup.service | grep -qx success")
        copies = armed.succeed("ls -A /mnt/pool/backups/touchbase").splitlines()
        assert len(copies) == 1 and copies[0].startswith("touchbase-db-"), copies
        copy = "/mnt/pool/backups/touchbase/" + copies[0]
        # Opened immutably, as the copy's own check opens it: a plain
        # read-only open would leave -wal/-shm sidecars beside the copy.
        armed.succeed(f"sqlite3 'file:{copy}?immutable=1' 'PRAGMA integrity_check;' | grep -qx ok")
        # The copy holds the store's tables, all of them and no other: its
        # table list equals the live store's, read by the owner.
        tables = "select group_concat(name) from sqlite_master where type='table' order by name;"
        live = armed.succeed(f"runuser -u touchbase -- sqlite3 -readonly /var/lib/touchbase/touchbase.db \"{tables}\"").strip()
        in_copy = armed.succeed(f"sqlite3 'file:{copy}?immutable=1' \"{tables}\"").strip()
        assert "meta_stream_log" in live, "the live store is not an event store:\n" + live
        assert live == in_copy, f"the copy is not the live store:\n{live}\n{in_copy}"
        after = armed.succeed("ls -A /mnt/pool/backups/touchbase").splitlines()
        assert after == copies, "the copy left a file beside itself:\n" + repr(after)
        # Nothing root-owned in the state directory (2026-12-15,
        # home-assistant-backup: the daemon could no longer write its store).
        foreign = armed.succeed("find /var/lib/touchbase ! -user touchbase -print").splitlines()
        assert foreign == [], "the copy left a file of another owner in the state directory:\n" + repr(foreign)
        armed.succeed("systemctl is-active --quiet touchbase.service")
        armed.succeed("systemctl show -p NRestarts --value touchbase.service | grep -qx 0")

    with subtest("6. a stop is clean"):
        armed.succeed("systemctl stop touchbase.service")
        armed.succeed("systemctl show -p Result --value touchbase.service | grep -qx success")
        armed.fail("systemctl is-failed --quiet touchbase.service")
  '';
}
