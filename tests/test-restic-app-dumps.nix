# VM test for the restic-app-dumps module.
#
# Verifies the runtime risks that eval CANNOT check (library entry
# docs/todo/storage.md, 2026-09-22):
#   1. Password bootstrap: created at boot, non-empty, mode 0600, IDEMPOTENT
#      on re-run (searxng-secret-key pattern — a rotated-by-rerun password
#      would orphan the repo).
#   2. `restic init` on the missing repo rides the nixpkgs preStart
#      (`restic cat config || restic init`, initialize = true) — the lost-pool
#      re-initialization contract.
#   3. Backup lands: a real snapshot for the seeded dump dir is provable via
#      the restic CLI against the same password file the unit uses.
#   4. `.last_success` marker appears ONLY on success: a wrong-password run
#      FAILS the unit (preStart cannot unlock) and must NOT touch the marker;
#      restoring the password converges the next run.
#   5. backup-coordination registry fan-out: the integration `backup` row
#      makes the collector report backup_healthy=1 from the marker's mtime.
#   6. Unit shape: mount gating (RequiresMountsFor=/mnt/pool), bounded prune
#      (--keep-daily), the 05:45 timer with Persistent catch-up.
#   7. A dump dir that joins keeps yesterday's snapshot as the parent: the
#      unit's own backup command line, run by hand over an includes file
#      with a second dir, reports the first snapshot as its parent, and the
#      same line under restic's default grouping reports none (the control).
#
# Pool simulation is the test-cv.nix pattern: a real btrfs disk mounted
# by-label at /mnt/pool (virtualisation.fileSystems, NOT fileSystems —
# qemu-vm.nix mkVMOverride would silently drop a plain entry).
{ pkgs }:
let
  # Extract the NixOS module from the flake-parts wrapper.
  resticFlakeOutput = import ../modules/nixos/services/restic-app-dumps.nix { };
  resticNixosModule = resticFlakeOutput.flake.nixosModules.restic-app-dumps;
in
{
  name = "restic-app-dumps";

  nodes.machine =
    { ... }:
    {
      imports = [
        resticNixosModule
        # co-import: the module declares a services.integration entry
        # (mkIf-wrapped options?-guard caveat, 2026-09-15)
        (import ../modules/nixos/services/integration.nix { }).flake.nixosModules.integration
        (import ../modules/nixos/services/backup-coordination.nix { })
        .flake.nixosModules.backup-coordination
        ./mock-sops.nix
        ./test-helpers.nix
        # --- pool simulation (tests/shared.nix poolDiskFixture, test-cv pattern) ---
        (import ./shared.nix pkgs.lib).poolDiskFixture
      ];

      services.restic-app-dumps = {
        enable = true;
        # One seeded dir keeps the VM closure light; production mirrors ten.
        paths = [ "/mnt/pool/backups/cv" ];
      };

      # Collector half of assertion 5 (registry row -> backups attrset fan-out
      # -> textfile metrics).
      services.backup-coordination.enable = true;

      # Direct CLI assertions (snapshot listing) alongside the module's own
      # `restic-app-dumps` wrapper.
      environment.systemPackages = [ pkgs.restic ];
    };

  testScript = ''
    machine.start()

    # 1. Password bootstrap at boot: exists, non-empty, 0600, idempotent.
    machine.wait_for_unit("restic-app-dumps-setup.service")
    machine.succeed("test -s /var/lib/restic-app-dumps/password")
    mode = machine.succeed("stat -c %a /var/lib/restic-app-dumps/password").strip()
    assert mode == "600", f"password mode {mode!r} != 600"
    pw_before = machine.succeed(
      "sha256sum /var/lib/restic-app-dumps/password | cut -d' ' -f1"
    ).strip()
    machine.succeed("systemctl restart restic-app-dumps-setup.service")
    pw_after = machine.succeed(
      "sha256sum /var/lib/restic-app-dumps/password | cut -d' ' -f1"
    ).strip()
    assert pw_before == pw_after, "password bootstrap is not idempotent — a re-run must never rotate the repo password"

    # 6. Unit shape: mount gating, bounded prune, staggered persistent timer.
    machine.wait_for_unit("mnt-pool.mount")
    machine.succeed(
      "systemctl cat restic-backups-app-dumps.service | grep -q 'RequiresMountsFor=/mnt/pool'"
    )
    machine.succeed(
      "systemctl cat restic-backups-app-dumps.service | grep -q -- '--keep-daily'"
    )
    machine.wait_for_unit("restic-backups-app-dumps.timer")
    machine.succeed(
      "systemctl cat restic-backups-app-dumps.timer | grep -q '05:45:00'"
    )
    machine.succeed(
      "systemctl cat restic-backups-app-dumps.timer | grep -q 'Persistent=true'"
    )
    machine.succeed(
      "systemctl cat restic-backups-app-dumps.service | grep -q -- '--group-by host,tags'"
    )

    # 2+3. Seed a dump source, run the backup once: restic init rides the
    # preStart on the missing repo, the snapshot lands, the marker appears.
    machine.succeed("mkdir -p /mnt/pool/backups/cv")
    machine.succeed(
      "dd if=/dev/urandom of=/mnt/pool/backups/cv/pipeline-20260922.sqlite bs=4k count=4 status=none"
    )
    machine.succeed("systemctl start restic-backups-app-dumps.service")
    # The listing is read from a file: `restic snapshots | grep -q` exits
    # grep at the first match and the writer behind it dies of SIGPIPE
    # (141) whenever its table is still being written.
    machine.succeed(
      "restic -r /mnt/pool/backups/restic-app-dumps --password-file /var/lib/restic-app-dumps/password snapshots > /tmp/snapshots.txt"
    )
    machine.succeed("grep -q '/mnt/pool/backups/cv' /tmp/snapshots.txt")
    machine.succeed("test -f /mnt/pool/backups/restic-app-dumps/.last_success")

    # 4. Marker ONLY on success: a wrong password fails preStart (cannot
    # unlock the existing repo) and must NOT leave a fresh marker. Restoring
    # the password converges the next run (backup + marker back).
    machine.succeed("rm -f /mnt/pool/backups/restic-app-dumps/.last_success")
    machine.succeed("cp /var/lib/restic-app-dumps/password /root/pw.bak")
    machine.succeed("echo definitely-the-wrong-password > /var/lib/restic-app-dumps/password")
    machine.fail("systemctl start restic-backups-app-dumps.service")
    machine.fail("test -e /mnt/pool/backups/restic-app-dumps/.last_success")
    machine.succeed("cp /root/pw.bak /var/lib/restic-app-dumps/password")
    machine.succeed("systemctl start restic-backups-app-dumps.service")
    machine.succeed("test -f /mnt/pool/backups/restic-app-dumps/.last_success")

    # 5. backup-coordination fan-out: the registry `backup` row resolves the
    # marker's mtime into freshness metrics (healthy=1, timestamp > 0). The
    # textfile directory is the node exporter's on the host; this VM runs
    # no exporter, and the collector's ReadWritePaths on a missing path
    # fails the unit at NAMESPACE (226) before its own mkdir.
    machine.succeed("mkdir -p /var/lib/prometheus-node-exporter/textfile_collectors")
    machine.succeed("systemctl start backup-health-metrics.service")
    machine.wait_for_file(
      "/var/lib/prometheus-node-exporter/textfile_collectors/backups.prom"
    )
    prom = "/var/lib/prometheus-node-exporter/textfile_collectors/backups.prom"
    machine.succeed(f"grep -q 'backup_healthy{{backup=\"restic-app-dumps\"}} 1' {prom}")
    ts = machine.succeed(
      f"grep 'backup_last_success_timestamp{{backup=\"restic-app-dumps\"}}' {prom}"
    ).strip().split()[-1]
    assert int(ts) > 0, f"marker mtime not picked up, got {ts!r}"

    # 7. A dump dir that joins must not cost a full re-read. restic 0.20
    # looks for the parent snapshot in the group --group-by names, and its
    # default (host,paths) makes every path set its own group: 2026-12-27
    # the unit read 391,938 files, 501.6 GiB, in 3 h 41 min and the
    # freshness row was red for 2 h 23 min. Each run below is the FIRST
    # snapshot of its path set, so each stands where the night after a
    # change stands. Control: the unit's own backup command line under the
    # default grouping over a wider includes file finds no parent. Fixed:
    # a third dir joins and the command line as the unit renders it takes
    # the control's snapshot (a path set of its own) as the parent.
    def seed(name):
        machine.succeed(f"mkdir -p /mnt/pool/backups/{name}")
        machine.succeed(
            f"dd if=/dev/urandom of=/mnt/pool/backups/{name}/db-20261228.sqlite bs=4k count=4 status=none"
        )

    env = "RESTIC_REPOSITORY=/mnt/pool/backups/restic-app-dumps RESTIC_PASSWORD_FILE=/var/lib/restic-app-dumps/password"
    backup_cmd = machine.succeed(
      "systemctl cat restic-backups-app-dumps.service | sed -n 's/^ExecStart=\\(.*restic backup .*\\)$/\\1/p'"
    ).strip()
    assert "--group-by host,tags" in backup_cmd, f"the backup line carries no --group-by host,tags: {backup_cmd}"
    includes = "/run/restic-backups-app-dumps/includes"

    seed("miniflux")
    machine.succeed("printf '%s\\n' /mnt/pool/backups/cv /mnt/pool/backups/miniflux > /tmp/includes-wider")
    control_cmd = backup_cmd.replace(includes, "/tmp/includes-wider").replace(
      "--group-by host,tags", "--group-by host,paths"
    )
    out = machine.succeed(f"{env} {control_cmd}")
    assert "no parent snapshot found, will read all files" in out, f"the control leg kept a parent:\n{out}"

    seed("paperless")
    machine.succeed(
      "printf '%s\\n' /mnt/pool/backups/cv /mnt/pool/backups/miniflux /mnt/pool/backups/paperless > /tmp/includes-widest"
    )
    fixed_cmd = backup_cmd.replace(includes, "/tmp/includes-widest")
    assert fixed_cmd != backup_cmd, f"the backup line names no includes file: {backup_cmd}"
    out = machine.succeed(f"{env} {fixed_cmd}")
    assert "using parent snapshot" in out, f"a joined dump dir lost the parent snapshot:\n{out}"
    assert "no parent snapshot found" not in out, out
    files_line = [line.strip() for line in out.splitlines() if line.strip().startswith("Files:")][0]
    unmodified = int(files_line.split("unmodified")[0].split(",")[-1])
    assert unmodified >= 2, f"the parent was not used for the files it holds: {files_line}"
  '';
}
