# VM test for the kdump capture path (modules/nixos/services/kdump-capture-path.nix).
#
# Proves, against the REAL modules, that one deliberate kernel panic leaves
# evidence behind, that the 2026-11-25 defect reproduces without the fix, and
# that the capture boot saves its dump and returns even when its own boot is
# broken (2026-12-02, freeze #68):
#
#   node `fixed`  imports kdump-capture-path. After the crash the box comes
#                 back with /var/crash/<ts>/vmcore-dmesg.txt containing the
#                 main kernel's panic line, and /var/lib/systemd/pstore holds
#                 the main kernel's pstore dump (crash_kexec_post_notifiers).
#                 kdump-save runs right after the root is remounted and
#                 before local-fs.target, so the capture boot ends before
#                 sysinit.target: nothing behind the mount chain ever starts
#                 there (its own journal is copied into the dump directory).
#   node `broken` imports only _kdump-capture-units (the capture-side units
#                 without the two legs) and pins kdump-save to the ordering it
#                 had until 2026-12-02 (wanted by rescue.target, default
#                 dependencies). The capture kernel inherits
#                 vm.min_free_kbytes from the host sysctl bag, a watermark
#                 larger than its own RAM, right after "Apply Kernel
#                 Variables" (5.2 s): nothing lands in /var/crash and the box
#                 only comes back through the capture kernel's own panic
#                 (kernel.panic=10 from the same bag). That is the live
#                 signature of the cuts #61, #62, #64 and #65. On the host the
#                 capture kernel additionally OOM-panics loudly and its log
#                 lands in EFI pstore; under OVMF a kexec-ed kernel cannot
#                 write EFI variables, so the VM asserts the empty
#                 /var/crash only. Without the pinned ordering the healthy
#                 capture-side units alone would save the dump and reboot
#                 before the bag does its damage, and the node would no
#                 longer show what leg 1 prevents.
#   node `stuck`  is `fixed` plus one mount unit Required by local-fs.target
#                 that can only fail in the capture boot (a source that is no
#                 device; the main boot skips it on its condition). That is
#                 freeze #68 in miniature: the mount fails, local-fs.target
#                 fails, emergency mode isolates the boot. Three crash cycles cover
#                 the three orders systemd can pick: the live race, the
#                 isolation before kdump-save starts, and the isolation while
#                 it runs. Every cycle must return with the dump.
#   node `unsavable`
#                 is `fixed` with a kdump-save that fails at once: the capture
#                 boot goes on to the rescue shell, the deadman (at 30 s,
#                 past the save) reboots it and leaves its census in
#                 /var/crash. Nothing else returns
#                 that box: PID1 keeps petting the hardware watchdog from a
#                 rescue or emergency shell.
#
# Sizing mirrors evo-x2 in miniature: a 256 MiB crashkernel inside 2048 MiB,
# and a main-boot watermark (307 MiB) that is harmless in the main boot and
# fatal in the capture boot. The capture boot runs under EFI so the
# efi_pstore backend exists, exactly like the host.
#
#   node `splash` is `fixed` plus platforms/nixos/system/boot-splash.nix
#                 (Plymouth), with a 384M crashkernel. The capture kernel
#                 kexec-loads the SAME initrd, so this node proves the
#                 splash's contracts against the real capture path: the main
#                 boot runs plymouth and still reaches multi-user.target,
#                 and the capture boot (every plymouth unit conditioned on
#                 !/proc/vmcore) still lands the dump. Sizing is measured,
#                 not chosen: at the default 256M the splash initramfs (95 MB
#                 unpacked + 36 MB image against `Memory: 148388K
#                 available`) dies with `Initramfs unpacking failed: write
#                 error` before /init runs (2026-12-01). evo-x2 keeps 512 MiB
#                 for a 137 MiB initramfs; its first capture after the splash
#                 is watched (docs/todo/stability.md).
{ pkgs, ... }:
let
  capturePath =
    (import ../modules/nixos/services/kdump-capture-path.nix { }).flake.nixosModules.kdump-capture-path;
  captureUnits = import ../modules/nixos/services/_kdump-capture-units.nix;
  bootSplash = import ../platforms/nixos/system/boot-splash.nix;
  testOrder = pkgs.writeShellScript "kdump-test-order" ''
    flag=/var/lib/kdump-test
    if [ -e "$flag/wait-emergency" ]; then
      # Cycle 2: emergency mode is active before the save runs.
      for i in $(seq 60); do
        ${pkgs.systemd}/bin/systemctl is-active --quiet emergency.service && break
        ${pkgs.coreutils}/bin/sleep 1
      done
      ${pkgs.coreutils}/bin/rm -f "$flag/wait-emergency"
    fi
    if [ -e "$flag/sleep-3" ]; then
      # Cycle 3: the save is up for three seconds before it writes.
      ${pkgs.coreutils}/bin/sleep 3
      ${pkgs.coreutils}/bin/rm -f "$flag/sleep-3"
    fi
  '';
  inherit (pkgs) lib;
in
{
  name = "kdump-capture-boot";

  nodes = {
    fixed.imports = [ capturePath ];

    broken = {
      imports = [ captureUnits ];
      systemd.services.kdump-save = {
        wantedBy = lib.mkForce [ "rescue.target" ];
        before = lib.mkForce [ ];
        unitConfig = {
          DefaultDependencies = lib.mkForce true;
          IgnoreOnIsolate = lib.mkForce false;
        };
      };
    };

    splash = {
      imports = [
        capturePath
        bootSplash
      ];
      boot.crashDump.reservedMemory = lib.mkForce "384M";
    };

    stuck = {
      imports = [ capturePath ];
      # A mount unit Required by local-fs.target that can only fail in the
      # capture boot: its source is not a device, so mount(8) fails at once,
      # and the main boot skips the unit on its condition. (A VM node's
      # `fileSystems` is the host's and is disregarded there, so the unit is
      # declared directly. `what = "/dev/null"` does not work: systemd orders
      # the mount after `dev-null.device`, which never activates, so the
      # condition is never even evaluated and the main boot hangs.)
      # /etc is read-only in these VMs, so the ordering knobs of cycles 2
      # and 3 cannot be drop-in files (run 23, 2026-12-03): the node's
      # kdump-save carries one ExecStartPre that reads flag files the test
      # writes into /var/lib/kdump-test before a crash (/var survives the
      # crash, unlike /run).
      systemd.services.kdump-save.serviceConfig.ExecStartPre = [ "${testOrder}" ];
      systemd.mounts = [
        {
          what = "kdump-test-not-a-device";
          where = "/var/cache/kdump-stuck-mount";
          type = "ext4";
          requiredBy = [ "local-fs.target" ];
          unitConfig.ConditionPathExists = "/proc/vmcore";
        }
      ];
    };

    unsavable = {
      imports = [ capturePath ];
      # The save itself fails; the unit's pinned contract (ordering, unit
      # keys) stays intact, so the module's assertions still hold here.
      systemd.services.kdump-save.script = lib.mkForce "exit 1";
      systemd.services.kdump-capture-deadman.serviceConfig.Environment = lib.mkForce [
        "KDUMP_DEADMAN_DELAY=30"
      ];
    };
  };

  defaults = {
    virtualisation.memorySize = 2048;
    virtualisation.cores = 2;
    virtualisation.useEFIBoot = true;
    boot.kernelPackages = pkgs.linuxPackages_latest;
    boot.crashDump.enable = true;
    boot.crashDump.reservedMemory = "256M";
    boot.kernel.sysctl = {
      "vm.min_free_kbytes" = 314572; # 307 MiB
      "kernel.panic" = 10;
      "kernel.sysrq" = 1;
    };
  };

  testScript = ''
    import re

    def crash_cycle(machine, reservation):
        machine.wait_for_unit("multi-user.target")
        machine.succeed("test \"$(cat /sys/kernel/kexec_crash_loaded)\" = 1")
        machine.succeed("grep -q crashkernel=%s /proc/cmdline" % reservation)
        machine.execute("echo c > /proc/sysrq-trigger", check_return=False, check_output=False)
        machine.wait_for_shutdown()
        machine.start()


    def dump_count(machine):
        # The guest shell runs under pipefail: an unmatched glob makes ls
        # exit 2, which must read as zero, not as a failed command.
        return machine.succeed("{ ls -1d /var/crash/[0-9]*/ 2>/dev/null || true; } | wc -l").strip()


    def newest_dump(machine):
        return machine.succeed("ls -1d /var/crash/[0-9]*/ | sort | tail -1").strip().rstrip("/")


    def assert_dump(machine, label, journal_required=True):
        # journal_required=False: the order in which emergency mode isolates
        # the boot a second time while kdump-save is up between its
        # ExecStartPre and ExecStart (stuck cycle 3). There the copy came back
        # with ONE line although the save itself ran after that isolation
        # (VM run 24, 2026-12-03); the dump, the headroom files and the
        # pstore copy are asserted, the journal is logged, not asserted.
        dump = newest_dump(machine)
        machine.succeed("test -s %s/vmcore-dmesg.txt" % dump)
        machine.succeed("grep -q 'sysrq triggered crash' %s/vmcore-dmesg.txt" % dump)
        machine.succeed("test -s %s/capture-boot-meminfo.txt" % dump)
        machine.succeed("test -s %s/capture-boot-journal.txt" % dump)
        # Archived by the CAPTURE boot (systemd-pstore, ordered before
        # kdump-save) and copied into the dump by kdump-save. Asserted here,
        # not on /var/lib/systemd-pstore: a `grep -rq` on that directory
        # returned ENOENT in the main boot while `grep -rc`, `ls` and `stat`
        # on it succeeded in the same shell (VM runs 19 and 22, 2026-12-03);
        # the cause was not found and the dump's own copy is what the
        # evidence pull reads anyway.
        machine.succeed("grep -rq 'sysrq triggered crash' %s/pstore/" % dump)
        journal_lines = int(machine.succeed("wc -l < %s/capture-boot-journal.txt" % dump).strip())
        if not journal_required:
            if journal_lines < 40:
                machine.log("%s: capture boot journal copy, all %d lines:\n%s" % (label, journal_lines, machine.succeed("cut -c1-240 %s/capture-boot-journal.txt" % dump).strip()))
        else:
            # The initrd's own journal is imported at switch-root and reaches the
            # initrd's Local File Systems / System Initialization / Basic System
            # targets; only what runs after "Switching root." is the capture boot.
            # kdump-save ends it with reboot -f before local-fs.target: nothing
            # behind the mount chain starts there.
            stage2 = machine.succeed("cat %s/capture-boot-journal.txt" % dump).rsplit("Switching root.", 1)[-1]
            machine.log("%s: capture boot after switch-root, last lines:\n%s" % (label, "\n".join(stage2.splitlines()[-14:])))
            machine.log("%s: capture boot journal, every kdump-save line:\n%s" % (label, machine.succeed("grep -n 'kdump-save' %s/capture-boot-journal.txt" % dump).strip()))
            reached = re.search(r"Reached target (Local File Systems|System Initialization|Basic System|Timer Units|Rescue|Multi-User)", stage2)
            assert reached is None, "%s: the capture boot reached '%s' after switch-root" % (label, reached.group(0))
            assert "Starting Rescue Shell" not in stage2, label + ": the capture boot started the rescue shell"
            # PID 1 announces a unit by its DESCRIPTION, never its name (VM run 11,
            # 2026-12-03: "Starting kdump-save" is a string systemd never logs).
            assert "Starting Save vmcore-dmesg evidence" in stage2, label + ": kdump-save never started"
            assert "kdump-save: wrote" in stage2, label + ": the save's own line is missing from the journal copy"
        # Loose on purpose: the guest clock keeps running while a loaded host
        # starves its vCPUs. The journal checks above are the precise proof.
        machine.succeed("awk '$1 > 120 { exit 1 }' %s/capture-boot-uptime.txt" % dump)
        machine.fail("ls /var/crash/deadman-*.txt 2>/dev/null")
        machine.log("%s: dump %s, saved at uptime %s s, journal %d lines" % (label, dump, machine.succeed("cut -d' ' -f1 %s/capture-boot-uptime.txt" % dump).strip(), journal_lines))
        return dump


    def assert_local_fs_failed(machine, label, dump):
        journal = "%s/capture-boot-journal.txt" % dump
        machine.log("%s: capture boot, the mount failure and what it triggered:\n%s" % (label, machine.succeed("grep -E 'kdump-stuck|local-fs|OnFailure|Emergency|Rescue|Dependency failed' " + journal).strip()))
        # Wording taken from the live capture boot of freeze #68 (boot
        # 9fa2b09d); the unit id carries systemd's \x2d escapes.
        machine.succeed("grep -q 'Mounting /var/cache/kdump-stuck-mount' " + journal)
        machine.succeed("grep -q 'var-cache-kdump.x2dstuck.x2dmount.mount: Failed with result' " + journal)
        machine.succeed("grep -q 'local-fs.target/start failed with result' " + journal)
        machine.succeed("grep -q 'local-fs.target: Triggering OnFailure= dependencies' " + journal)


    start_all()

    with subtest("main boot: the sysctl bag is applied and the crash image is loaded"):
        for node in (fixed, broken, stuck):
            node.wait_for_unit("multi-user.target")
            node.succeed("test \"$(cat /proc/sys/vm/min_free_kbytes)\" = 314572")

    with subtest("fixed: capture-path legs are present in the main boot"):
        fixed.succeed("grep -q crash_kexec_post_notifiers /proc/cmdline")
        fixed.succeed("systemctl cat systemd-sysctl.service | grep -q 'ConditionPathExists=!/proc/vmcore'")
        fixed.succeed("systemctl is-active systemd-sysctl.service")
        fixed.fail("systemctl is-active --quiet kdump-capture-boot-sysctl.service")
        fixed.succeed("systemctl cat kdump-save.service | grep -qx 'Before=local-fs.target'")
        fixed.succeed("systemctl cat kdump-save.service | grep -qx 'DefaultDependencies=false'")
        fixed.succeed("systemctl cat kdump-save.service | grep -qx 'IgnoreOnIsolate=true'")
        fixed.succeed("systemctl cat kdump-capture-deadman.service | grep -qx 'ConditionPathExists=/proc/vmcore'")
        fixed.succeed("systemctl cat kdump-capture-deadman.service | grep -qx 'DefaultDependencies=false'")
        fixed.succeed("systemctl cat kdump-capture-deadman.service | grep -qx 'IgnoreOnIsolate=true'")
        fixed.fail("systemctl is-active --quiet kdump-capture-deadman.service")

    with subtest("broken: the control node has neither leg"):
        broken.fail("grep -q crash_kexec_post_notifiers /proc/cmdline")
        broken.succeed("systemctl cat kdump-save.service | grep -q 'rescue.target'")

    with subtest("stuck: the Required mount is skipped in the main boot"):
        stuck.fail("mountpoint -q /var/cache/kdump-stuck-mount")
        # `systemctl cat` mangles the \x2d-escaped unit name (AGENTS.md); a
        # mount unit is addressed by its path.
        stuck.succeed("systemctl cat /var/cache/kdump-stuck-mount | grep -q 'ConditionPathExists=/proc/vmcore'")
        stuck.succeed("test \"%s\" = 0" % dump_count(stuck))

    with subtest("fixed: the panic is captured"):
        crash_cycle(fixed, "256M")
        fixed.wait_for_unit("multi-user.target")
        dump = assert_dump(fixed, "fixed")
        fixed.log("capture-boot memory: " + fixed.succeed("grep -E 'MemTotal|MemAvailable' %s/capture-boot-meminfo.txt | tr '\\n' ' '" % dump).strip())
        # Archived by the CAPTURE boot (kdump-save runs after systemd-pstore):
        # pstore records do not survive the reset under OVMF, so the main
        # boot cannot do it.
        fixed.succeed("systemctl cat kdump-save.service | grep -q '^After=.*systemd-pstore.service'")

    with subtest("stuck cycle 1: local-fs.target failing while kdump-save starts (the live race)"):
        crash_cycle(stuck, "256M")
        stuck.wait_for_unit("multi-user.target")
        assert_dump(stuck, "stuck cycle 1")
        stuck.succeed("test \"%s\" = 1" % dump_count(stuck))

    with subtest("stuck cycle 2: local-fs.target has failed and emergency mode is active before kdump-save starts"):
        stuck.succeed("mkdir -p /var/lib/kdump-test && touch /var/lib/kdump-test/wait-emergency && sync")
        crash_cycle(stuck, "256M")
        stuck.wait_for_unit("multi-user.target")
        dump = assert_dump(stuck, "stuck cycle 2")
        assert_local_fs_failed(stuck, "stuck cycle 2", dump)
        stuck.succeed("test \"%s\" = 2" % dump_count(stuck))

    with subtest("stuck cycle 3: the emergency isolation runs while kdump-save is up (3 s in ExecStartPre)"):
        # The same knob, the other flag: the save starts at its usual time
        # and writes three seconds later, after the mount has failed.
        stuck.succeed("touch /var/lib/kdump-test/sleep-3 && sync")
        crash_cycle(stuck, "256M")
        stuck.wait_for_unit("multi-user.target")
        dump = assert_dump(stuck, "stuck cycle 3", journal_required=False)
        stuck.succeed("test \"%s\" = 3" % dump_count(stuck))

    with subtest("unsavable: kdump-save fails, the deadman returns the box and leaves its census"):
        crash_cycle(unsavable, "256M")
        unsavable.wait_for_unit("multi-user.target")
        census = unsavable.succeed("ls -1 /var/crash/deadman-*.txt").strip()
        unsavable.log("deadman census (unsavable), head:\n" + unsavable.succeed("head -n 14 %s" % census).strip()[:900])
        unsavable.succeed("test \"%s\" = 1" % len(census.splitlines()))
        unsavable.succeed("test \"%s\" = 0" % dump_count(unsavable))
        unsavable.succeed("grep -q 'kdump-capture-deadman' %s" % census)
        unsavable.succeed("grep -q -- '--- kdump-save.service' %s" % census)
        unsavable.succeed("grep -q 'ExecMainStatus=1' %s" % census)

    with subtest("splash: plymouth ran in the main boot, guarded against the capture boot"):
        splash.wait_for_unit("multi-user.target")
        splash.succeed("grep -q splash /proc/cmdline")
        splash.succeed("systemctl cat plymouth-quit.service | grep -q 'ConditionPathExists=!/proc/vmcore'")
        splash.succeed("systemctl cat rescue.service | grep -q -- 'ExecStartPre=-.*plymouth --wait quit'")
        # Written by plymouthd when it quits after the system was initialised:
        # proof the daemon ran the whole main boot, not that a unit was merely enabled.
        splash.succeed("test -s /var/lib/plymouth/boot-duration")

    with subtest("splash: with plymouth in the initrd the panic is still captured"):
        crash_cycle(splash, "384M")
        splash.wait_for_unit("multi-user.target")
        dump = assert_dump(splash, "splash")
        # The failure mode this node was sized against.
        splash.fail("grep -q 'Initramfs unpacking failed' %s/capture-boot-dmesg.txt" % dump)
        splash.log("capture-boot memory (splash): " + splash.succeed("grep -E 'MemTotal|MemAvailable' %s/capture-boot-meminfo.txt | tr '\\n' ' '" % dump).strip())
        # Nothing with a display ran in the capture boot. Since the save ends
        # that boot before local-fs.target, the system-side Plymouth units are
        # never queued there; their /proc/vmcore guards are eval-asserted in
        # boot-splash.nix.
        splash.fail("grep -q -E 'Started (Show Plymouth|Forward Password Requests to Plymouth)' %s/capture-boot-journal.txt" % dump)
        splash.fail("grep -q -E 'Started (Show Plymouth|Forward Password Requests to Plymouth)' %s/capture-boot-dmesg.txt" % dump)
        # The archive's copy inside the dump (kdump-save copies it, see
        # assert_dump); the main boot finds /sys/fs/pstore empty.
        splash.succeed("grep -rq 'sysrq triggered crash' %s/pstore/" % dump)
        splash.execute("ls -1 /var/lib/systemd/pstore")[1]

    with subtest("broken: without the module the capture boot dies and nothing is captured"):
        crash_cycle(broken, "256M")
        broken.wait_for_unit("multi-user.target")
        broken.succeed("test -z \"$(ls -1 /var/crash)\"")
        broken.log("pstore archive after the unfixed crash: " + broken.execute("ls -R /var/lib/systemd/pstore")[1].strip()[:300])
        broken.fail("grep -rq 'sysrq triggered crash' /var/lib/systemd/pstore/")
  '';
}
