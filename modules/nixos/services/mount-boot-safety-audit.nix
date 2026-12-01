# Eval-time audit: every non-boot-critical fileSystems entry must be
# boot-optional (`nofail`).
#
# Why (2026-11-30 14:13 .. 2026-12-01 03:34, nine boots of evo-x2): the
# systemd fstab generator wires a mount WITHOUT `nofail` as
# Requires=local-fs.target, and for `x-systemd.automount` entries it is the
# generated .automount unit that gets that edge. One failing automount then
# fails local-fs.target, and systemd isolates emergency.target: no
# multi-user.target, no graphical.target, no Desktop, SDDM never starts.
#
# The live shape: generations 1034-1036 still carried automounts at
# /home/lars/.cache/{go-build,go-mod,golangci-lint} (the retired Samsung
# Go-cache detour) while Home Manager had placed out-of-store symlinks at
# exactly those paths (-> /mnt/buildcache/...). systemd refuses an automount
# on a symlink ("Mount path ... is not canonical (contains a symlink)"),
# local-fs.target failed, every boot ended in the emergency shell.
#
# Rule: an entry must carry `nofail`, unless it is boot-critical
# (neededForBoot, the x-initrd.mount option, or one of the boot-critical
# mount points), or it is `noauto` WITHOUT `x-systemd.automount` (no unit is
# generated for it at all).
#
# `noauto` alone is NOT enough: with `x-systemd.automount` the automount unit
# still joins local-fs.target. The pre-deploy "mount safety" check accepted
# `noauto` and passed exactly those generations.
#
# Negative-tested in scripts/negative-test-lints.sh (group mountnofail);
# the boot proof is the hot-user-caches VM test (symlink at a mount point,
# reboot must still reach multi-user.target).
_: {
  flake.nixosModules.mount-boot-safety-audit =
    {
      lib,
      config,
      ...
    }:
    let
      inherit (config.boot.loader.efi) efiSysMountPoint;

      # Mount points the system cannot boot without. Everything else is
      # optional by definition: a desktop that boots with a dead cache disk
      # beats an emergency shell.
      bootCriticalPoints = [
        "/"
        "/nix"
        "/boot"
      ]
      ++ lib.optional (efiSysMountPoint != null) efiSysMountPoint;

      hasOption = option: fs: builtins.elem option (fs.options or [ ]);

      isBootCritical =
        mountPoint: fs:
        builtins.elem mountPoint bootCriticalPoints
        || (fs.neededForBoot or false)
        || hasOption "x-initrd.mount" fs;

      isBootOptional =
        fs: hasOption "nofail" fs || (hasOption "noauto" fs && !hasOption "x-systemd.automount" fs);

      mountPoints = lib.attrNames config.fileSystems;

      offenderNames = builtins.filter (
        mountPoint:
        let
          fs = config.fileSystems.${mountPoint};
        in
        !isBootCritical mountPoint fs && !isBootOptional fs
      ) mountPoints;

      offenderLines = map (
        mountPoint:
        let
          fs = config.fileSystems.${mountPoint};
        in
        "  ${mountPoint} (${fs.fsType or "?"} on ${fs.device or "?"}, options: ${
            lib.concatStringsSep "," (fs.options or [ ])
          })"
      ) offenderNames;
    in
    {
      config.assertions = [
        {
          assertion = offenderNames == [ ];
          message = ''
            mount-boot-safety-audit: non-boot-critical fileSystems entry without `nofail`:
            ${lib.concatStringsSep "\n" offenderLines}
            Without `nofail` systemd wires this mount (or its automount) as
            Requires=local-fs.target, so one failing mount puts the machine
            into emergency mode instead of booting the Desktop (evo-x2,
            2026-11-30/12-01: nine emergency boots). Add `nofail` to the
            entry (mkFilesystem adds it unless bootCritical = true), or mark
            the mount neededForBoot / x-initrd.mount when the system truly
            cannot boot without it. `noauto` alone is not enough together
            with x-systemd.automount.'';
        }
      ];
    };
}
