# VM test for the kdump capture path (modules/nixos/services/kdump-capture-path.nix).
#
# Proves, against the REAL modules, that one deliberate kernel panic leaves
# evidence behind, and that the 2026-11-25 defect reproduces without the fix:
#
#   node `fixed`  imports kdump-capture-path. After the crash the box comes
#                 back with /var/crash/<ts>/vmcore-dmesg.txt containing the
#                 main kernel's panic line, and /var/lib/systemd-pstore holds
#                 the main kernel's pstore dump (crash_kexec_post_notifiers).
#   node `broken` imports only _kdump-capture-units (the capture-side units
#                 without the two legs). The capture kernel inherits
#                 vm.min_free_kbytes from the host sysctl bag, a watermark
#                 larger than its own RAM, right after "Apply Kernel
#                 Variables" (5.2 s): nothing lands in /var/crash and the box
#                 only comes back through the capture kernel's own panic
#                 (kernel.panic=10 from the same bag). That is the live
#                 signature of the cuts #61, #62, #64 and #65. On the host the
#                 capture kernel additionally OOM-panics loudly and its log
#                 lands in EFI pstore; under OVMF a kexec-ed kernel cannot
#                 write EFI variables, so the VM asserts the empty
#                 /var/crash only.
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
in
{
  name = "kdump-capture-boot";

  nodes = {
    fixed.imports = [ capturePath ];
    broken.imports = [ captureUnits ];
    splash = {
      imports = [
        capturePath
        bootSplash
        # The capture boot's own journal is the only trace of what its units
        # did; the default volatile journal drops it at the forced reboot.
        { services.journald.settings.Journal.Storage = "persistent"; }
      ];
      boot.crashDump.reservedMemory = pkgs.lib.mkForce "384M";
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
    def crash_cycle(machine, reservation):
        machine.wait_for_unit("multi-user.target")
        machine.succeed("test \"$(cat /sys/kernel/kexec_crash_loaded)\" = 1")
        machine.succeed("grep -q crashkernel=%s /proc/cmdline" % reservation)
        machine.execute("echo c > /proc/sysrq-trigger", check_return=False, check_output=False)
        machine.wait_for_shutdown()
        machine.start()


    start_all()

    with subtest("main boot: the sysctl bag is applied and the crash image is loaded"):
        for node in (fixed, broken):
            node.wait_for_unit("multi-user.target")
            node.succeed("test \"$(cat /proc/sys/vm/min_free_kbytes)\" = 314572")

    with subtest("fixed: capture-path legs are present in the main boot"):
        fixed.succeed("grep -q crash_kexec_post_notifiers /proc/cmdline")
        fixed.succeed("systemctl cat systemd-sysctl.service | grep -q 'ConditionPathExists=!/proc/vmcore'")
        fixed.succeed("systemctl is-active systemd-sysctl.service")
        fixed.fail("systemctl is-active --quiet kdump-capture-boot-sysctl.service")

    with subtest("broken: the control node has neither leg"):
        broken.fail("grep -q crash_kexec_post_notifiers /proc/cmdline")

    with subtest("fixed: the panic is captured"):
        crash_cycle(fixed, "256M")
        fixed.wait_for_unit("multi-user.target")
        dump = fixed.succeed("ls -1 /var/crash | tail -1").strip()
        fixed.succeed("test -s /var/crash/%s/vmcore-dmesg.txt" % dump)
        fixed.succeed("grep -q 'sysrq triggered crash' /var/crash/%s/vmcore-dmesg.txt" % dump)
        fixed.succeed("test -s /var/crash/%s/capture-boot-meminfo.txt" % dump)
        fixed.log("capture-boot memory: " + fixed.succeed("grep -E 'MemTotal|MemAvailable' /var/crash/%s/capture-boot-meminfo.txt | tr '\\n' ' '" % dump).strip())
        fixed.succeed("grep -rq 'sysrq triggered crash' /var/lib/systemd/pstore/")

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
        dump = splash.succeed("ls -1 /var/crash | tail -1").strip()
        splash.succeed("test -s /var/crash/%s/vmcore-dmesg.txt" % dump)
        splash.succeed("grep -q 'sysrq triggered crash' /var/crash/%s/vmcore-dmesg.txt" % dump)
        splash.succeed("test -s /var/crash/%s/capture-boot-meminfo.txt" % dump)
        # The failure mode this node was sized against.
        splash.fail("grep -q 'Initramfs unpacking failed' /var/crash/%s/capture-boot-dmesg.txt" % dump)
        splash.log("capture-boot memory (splash): " + splash.succeed("grep -E 'MemTotal|MemAvailable' /var/crash/%s/capture-boot-meminfo.txt | tr '\\n' ' '" % dump).strip())
        # The guard's trail in the capture boot: systemd skips the system-side
        # plymouth units and the skip reaches kmsg (the initrd-side skip of
        # "Show Plymouth Boot Screen" goes to the initrd journal instead).
        splash.succeed("grep -q 'Requests to Plymouth.*skipped, unmet condition check ConditionPathExists=!/proc/vmcore' /var/crash/%s/capture-boot-dmesg.txt" % dump)
        splash.fail("grep -q -E 'Started (Show Plymouth|Forward Password Requests to Plymouth)' /var/crash/%s/capture-boot-dmesg.txt" % dump)
        splash.succeed("grep -rq 'sysrq triggered crash' /var/lib/systemd/pstore/")

    with subtest("broken: without the module the capture boot dies and nothing is captured"):
        crash_cycle(broken, "256M")
        broken.wait_for_unit("multi-user.target")
        broken.succeed("test -z \"$(ls -1 /var/crash)\"")
        broken.log("pstore archive after the unfixed crash: " + broken.execute("ls -R /var/lib/systemd/pstore")[1].strip()[:300])
        broken.fail("grep -rq 'sysrq triggered crash' /var/lib/systemd-pstore/")
  '';
}
