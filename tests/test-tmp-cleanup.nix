# VM test for the tmp-cleanup systemd-private-* guard.
#
# Regression test for the 2026-08-18..30 incident: the tmp-cleanup timer
# globbed /tmp/* without excluding systemd-private-* (PrivateTmp backing
# dirs) — forgejo mirrors died for 12 days (16,318 errors), discordsync
# dropped 550 attachment downloads, paperless celery and immich-ml crashed.
#
# Exercises the REAL deployed unit (imported from
# platforms/nixos/system/scheduled-tasks.nix, not a copy) against REAL
# systemd, plus proves the causal mechanism itself:
#
#   1. Fixtures: an artificially AGED systemd-private-* fixture must survive
#      a tmp-cleanup run while equally-aged junk is removed. Aging is the
#      deterministic re-creation of the incident condition (an idle/broken
#      service's backing dir ALWAYS profiles as stale — its mtime protection
#      can never fire).
#   2. Mechanism: a sacrificial PrivateTmp service; deleting its backing dir
#      from the host side must make every file creation inside the unit's
#      private /tmp fail (the forgejo "open /tmp/forgejo-clone-credentials-N:
#      no such file or directory" signature). This is the live repro the
#      incident report could only infer from correlation.
#   3. Tmpfs trash (the 2026-12-04 "/tmp TmpFS Usage" alert, second occurrence
#      of the 2026-09-17 class): trash-cli parks /tmp trash ON the tmpfs and
#      the dotfile skip preserved it forever. An entry deleted more than the
#      grace period ago must be purged (files/ + info/ pair) even when the
#      trash dir is FOREIGN-owned; a late one and an undatable one must
#      survive. Age is trash-cli's DeletionDate, never the payload's mtime.
{ pkgs, inputs }:
{
  name = "tmp-cleanup";

  nodes.machine =
    { lib, ... }:
    {
      imports = [
        # The REAL host module (bare NixOS module — platforms/ files are not
        # flake-parts wrappers) + the users.primaryUser option it reads.
        (import ../platforms/nixos/system/scheduled-tasks.nix)
        (import ../platforms/nixos/system/primary-user.nix)
      ];
      # The failure toast the module renders quotes journal lines, so the
      # module requires crush-config's redaction program (its own
      # assertion): a bare test host hands the input over here.
      _module.args.inputs = { inherit (inputs) crush-config; };
      # The module resolves config.users.users.<primaryUser>.uid at eval
      # time — root exists in every VM; the default "lars" does not.
      users.primaryUser = "root";

      # Foreign owner for the tmpfs-trash fixture: the real trash dir is the
      # primary user's 0700 dir, so the purge must ride the unit's
      # CAP_DAC_OVERRIDE, which a root-owned fixture would never exercise.
      users.users.trashowner = {
        isSystemUser = true;
        group = "trashowner";
      };
      users.groups.trashowner = { };

      # scheduled-tasks references the host-overlay package
      # pkgs.nur.repos.charmbracelet.crush (crush-update-providers unit);
      # runNixOSTest injects read-only nixpkgs (read-only.nix pins
      # nixpkgs.overlays with a unique type — a test-side overlay definition
      # collides with "defined multiple times"), so stub the UNIT instead of
      # the package. The unit never fires in this test (timer 00:00); it only
      # needs to render.
      systemd.services.crush-update-providers.serviceConfig.ExecStart =
        lib.mkForce "${pkgs.coreutils}/bin/true";

      # Sacrificial PrivateTmp victim for the mechanism proof (scenario 2).
      systemd.services.private-tmp-probe = {
        description = "sacrificial PrivateTmp probe (deleted-backing-dir mechanism)";
        wantedBy = [ "multi-user.target" ];
        serviceConfig = {
          Type = "simple";
          PrivateTmp = true;
          ExecStart = "${pkgs.coreutils}/bin/sleep infinity";
        };
      };

      system.stateVersion = "25.11";
    };

  testScript = ''
    machine.start()
    machine.wait_for_unit("multi-user.target")
    machine.wait_for_unit("private-tmp-probe.service")

    # ---- Scenario 1: the real tmp-cleanup unit preserves systemd-private-* ----
    # Aged 5h: looks EXACTLY like an idle/broken service's backing dir — the
    # mtime escape hatch must NOT save it; only the exclusion may.
    priv_fixture = "/tmp/systemd-private-0123456789abcdef0123456789abcdef-test-victim.service-FiXtUrE"
    machine.succeed(f"mkdir -p {priv_fixture} && touch {priv_fixture}/stale-inside")
    machine.succeed("mkdir -p /tmp/aged-junk-dir && touch /tmp/aged-junk-dir/inner")
    machine.succeed("touch /tmp/aged-file /tmp/fresh-file /tmp/.dotfile-aged")
    machine.succeed(
        "touch -m -d '5 hours ago' "
        f"{priv_fixture} {priv_fixture}/stale-inside "
        "/tmp/aged-junk-dir /tmp/aged-junk-dir/inner /tmp/aged-file /tmp/.dotfile-aged"
    )

    machine.succeed("systemctl start tmp-cleanup.service")

    machine.fail("test -e /tmp/aged-junk-dir")        # aged junk is removed
    machine.fail("test -e /tmp/aged-file")
    machine.succeed("test -e /tmp/fresh-file")        # fresh entries survive
    machine.succeed("test -e /tmp/.dotfile-aged")     # dotfiles are protected
    # THE regression assertion: maximally stale, still alive.
    machine.succeed(f"test -e {priv_fixture}")

    # ---- Scenario 1b: the real unit purges AGED tmpfs trash and nothing else ----
    # (Scenario 1 ran with no trash dir at all: the arm is a no-op there.)
    # trash-cli's same-fs rule parks /tmp trash ON the tmpfs; the dotfile skip
    # preserved it forever (35 GiB hoard at the 2026-09-17 alert, 9.0 GiB of
    # the 38 GiB at the 2026-12-04 one). Age is trash-cli's DeletionDate,
    # never the payload mtime (a trashed file keeps its old one).
    aged_deletion = machine.succeed("date -d '5 hours ago' +%Y-%m-%dT%H:%M:%S").strip()
    fresh_deletion = machine.succeed("date +%Y-%m-%dT%H:%M:%S").strip()
    machine.succeed("install -d -m 700 /tmp/.Trash-1234/files /tmp/.Trash-1234/info")
    # the payload is a tree with a READ-ONLY subdirectory: the Go module cache
    # layout that blocked an owner-side purge of the live hoard (2026-12-05)
    machine.succeed("mkdir -p /tmp/.Trash-1234/files/aged.2/ro && echo x > /tmp/.Trash-1234/files/aged.2/ro/f && chmod -R a-w /tmp/.Trash-1234/files/aged.2/ro")
    machine.succeed(f"printf '[Trash Info]\\nPath=aged\\nDeletionDate={aged_deletion}\\n' > /tmp/.Trash-1234/info/aged.2.trashinfo")
    # deleted just now, but its payload carries a 5h-old mtime
    machine.succeed("echo fresh > /tmp/.Trash-1234/files/fresh.1 && touch -m -d '5 hours ago' /tmp/.Trash-1234/files/fresh.1")
    machine.succeed(f"printf '[Trash Info]\\nPath=fresh\\nDeletionDate={fresh_deletion}\\n' > /tmp/.Trash-1234/info/fresh.1.trashinfo")
    # no DeletionDate at all: cannot be judged, must stay
    machine.succeed("echo undated > /tmp/.Trash-1234/files/undated.3 && touch -m -d '5 hours ago' /tmp/.Trash-1234/files/undated.3")
    machine.succeed("printf '[Trash Info]\\nPath=undated\\n' > /tmp/.Trash-1234/info/undated.3.trashinfo")
    # a dot-named record: the glob * skips dotfiles, so the arm needs its own
    # pattern for them (found in the live hoard 2026-12-05: a .dockerignore)
    machine.succeed("echo dot > /tmp/.Trash-1234/files/.dot-aged.4")
    machine.succeed(f"printf '[Trash Info]\\nPath=.dot-aged\\nDeletionDate={aged_deletion}\\n' > /tmp/.Trash-1234/info/.dot-aged.4.trashinfo")
    # the whole trash dir belongs to another user, 0700 like trash-cli leaves it
    machine.succeed("chown -R trashowner:trashowner /tmp/.Trash-1234")

    machine.succeed("systemctl start tmp-cleanup.service")

    machine.fail("test -e /tmp/.Trash-1234/files/aged.2")          # aged: payload gone
    machine.fail("test -e /tmp/.Trash-1234/info/aged.2.trashinfo") # ...with its record
    machine.succeed("test -e /tmp/.Trash-1234/files/fresh.1")      # a late deletion survives
    machine.succeed("test -e /tmp/.Trash-1234/info/fresh.1.trashinfo")
    machine.succeed("test -e /tmp/.Trash-1234/files/undated.3")    # so does an undatable one
    machine.succeed("test -e /tmp/.Trash-1234/info/undated.3.trashinfo")
    machine.fail("test -e /tmp/.Trash-1234/files/.dot-aged.4")           # a dot-named aged entry goes too
    machine.fail("test -e /tmp/.Trash-1234/info/.dot-aged.4.trashinfo")
    machine.succeed("test -d /tmp/.Trash-1234")                    # the trash dir itself stays
    machine.succeed("journalctl -u tmp-cleanup.service | grep -- 'purged 2 aged trash entries'")

    # ---- Scenario 2: mechanism — deleting a PrivateTmp backing dir kills /tmp in the namespace ----
    pid = machine.succeed("systemctl show -p MainPID --value private-tmp-probe.service").strip()
    assert pid not in ("", "0"), "probe has no MainPID"

    backing = machine.succeed("ls -d /tmp/systemd-private-*private-tmp-probe*").strip()
    machine.succeed(f"echo before > /proc/{pid}/root/tmp/before")
    # the write landed INSIDE the private tmp, not the host /tmp:
    machine.succeed(f"test -e {backing}/tmp/before")

    # Simulate the pre-fix tmp-cleanup (host-side rm of the backing dir).
    machine.succeed(f"rm -rf {backing}")

    # Forensics: is the namespace /tmp still listable, or gone outright?
    listable = machine.succeed(f"test -d /proc/{pid}/root/tmp && echo listable || echo gone").strip()
    print(f"private /tmp after backing-dir deletion: {listable}")

    # Every file creation inside the unit's private /tmp now fails — the
    # exact forgejo "no such file or directory" signature (unlinked bind
    # source → create returns ENOENT).
    machine.fail(f"echo after > /proc/{pid}/root/tmp/after")
    # ...and the pre-deletion file is gone with the backing dir:
    machine.fail(f"test -e /proc/{pid}/root/tmp/before")
  '';
}
