# disko geometry spec for the Samsung 970 EVO Plus 1TB (evo-x2, `tlc`).
#
# Deliberately NOT imported by nixosConfigurations (the flake-discovery
# trap: an imported module makes `disko --flake .#<host>` apply destructive
# modes). This is an eval-checked executable spec of the LIVE layout —
# a reinstall/rescue reference (destructive disko is rescue-only, never on
# disks with data). Plan:
# docs/planning/archived/2026-09-14_13-27_SAMSUNG-PHASE2-HOT-DB-NATIVE-PARETO-PLAN.md
# (T16); live-geometry source of truth: /etc/fstab (subvol=nix, hot
# toplevel) + platforms/nixos/system/boot-mirror.nix (SAMSUNG-EFI).
#
# Geometry notes:
# - Device pinned by-id: kernel NVMe enumeration FLIPS across boots.
# - p1 = 4G FAT32 `SAMSUNG-EFI` (boot-mirror target; mounted by the QLC
#   primary's fstab, so disko leaves it unmounted).
# - p2 = btrfs `-L tlc`; TOPLEVEL (subvolid=5) mounts at /mnt/hot — the
#   hot-db bootstrap creates `hot/<name>` service subvolumes through it
#   (modules/nixos/services/hot-db.nix), so /mnt/hot must NOT be a named
#   subvolume.
{
  disko.devices.disk.samsung-tlc = {
    type = "disk";
    device = "/dev/disk/by-id/nvme-Samsung_SSD_970_EVO_Plus_1TB_S4EWNX0RA01856V";
    content = {
      type = "gpt";
      partitions = {
        esp = {
          type = "EF00";
          size = "4G";
          label = "esp";
          priority = 1;
          content = {
            type = "filesystem";
            format = "vfat";
            mountpoint = null; # mounted by the primary boot's fstab (boot-mirror)
            extraArgs = [
              "-n"
              "SAMSUNG-EFI"
            ];
          };
        };
        main = {
          size = "100%";
          label = "main";
          content = {
            type = "btrfs";
            extraArgs = [
              "-L"
              "tlc"
            ];
            mountpoint = "/mnt/hot"; # toplevel (subvolid=5), nofail in live fstab
            mountOptions = [
              "compress=zstd"
              "noatime"
              "nodiscard"
              "space_cache=v2"
            ];
            subvolumes = {
              "/nix" = {
                mountpoint = "/nix";
                mountOptions = [
                  "compress=zstd"
                  "noatime"
                  "nodiscard"
                  "space_cache=v2"
                ];
              };
              "/users/lars/cache/nix" = {
                mountpoint = "/home/lars/.cache/nix";
                mountOptions = [
                  "compress=zstd"
                  "noatime"
                  "nodiscard"
                ];
              };
              # ~/tmp: agent scratch + Go-cache redirect target (E6 fix,
              # 2026-10-26) — live wiring is the hot-user-caches automount;
              # created on the live disk by scripts/migrate-user-tmp-hot.sh.
              "/users/lars/tmp" = {
                mountpoint = "/home/lars/tmp";
                mountOptions = [
                  "compress=zstd"
                  "noatime"
                  "nodiscard"
                ];
              };
              # Go caches (2026-11-05): the hot-user-caches go-build entry
              # UN-PARKED — the 2026-09-20 blocker (HM symlink canonicalizing
              # the mount unit into the buildcache autofs) is resolved by
              # removing the symlink in the same change that adds these
              # mounts. go-build exists on the live disk since 2026-09-20
              # (was out-of-band and undeclared — declared here so a
              # re-provision recreates it); go-mod + golangci-lint are created
              # by scripts/migrate-go-caches-hot.sh prepare. Live wiring is
              # the hot-user-caches automount; compress=zstd stays (write-once
              # content-addressed cache = the /nix workload shape, measured
              # 1.89x there — NOT the +C log family).
              "/users/lars/cache/go-build" = {
                mountpoint = "/home/lars/.cache/go-build";
                mountOptions = [
                  "compress=zstd"
                  "noatime"
                  "nodiscard"
                ];
              };
              "/users/lars/cache/go-mod" = {
                mountpoint = "/home/lars/.cache/go-mod";
                mountOptions = [
                  "compress=zstd"
                  "noatime"
                  "nodiscard"
                ];
              };
              "/users/lars/cache/golangci-lint" = {
                mountpoint = "/home/lars/.cache/golangci-lint";
                mountOptions = [
                  "compress=zstd"
                  "noatime"
                  "nodiscard"
                ];
              };
              # cv-go (2026-11-29): the CV project's per-project Go caches
              # (CV scripts/go-env.sh points GOCACHE/GOMODCACHE/TMPDIR/lint
              # here). It sat as a plain dir inside the unsnapshotted @cache-home
              # on the QLC root and grew to 54G (30G build cache + 17G tmp).
              # Created on the live disk by hand; live wiring is the
              # hot-user-caches automount.
              "/users/lars/cache/cv-go" = {
                mountpoint = "/home/lars/.cache/cv-go";
                mountOptions = [
                  "compress=zstd"
                  "noatime"
                  "nodiscard"
                ];
              };
              # Live subvols created OUT-OF-BAND (migrate scripts, not disko)
              # — declared here so a reinstall/rescue re-provision recreates
              # them; mount wiring + +C (nodatacow, inexpressible in disko)
              # live in the owning module/script pairs:
              #   /journal     — platforms/nixos/system/journal-hot.nix
              #                  + scripts/migrate-journal-hot.sh (2026-09-14)
              #   /caddy-logs  — platforms/nixos/system/caddy-logs-hot.nix
              #                  + scripts/migrate-caddy-logs-hot.sh (2026-10-01)
              #   /users/lars/projects — platforms/nixos/system/snapshots.nix
              #                  (projectsHomeMount) + scripts/migrate-projects-subvol.sh
              #                  (2026-10-28; +C deliberately NOT applied — Set B
              #                  snapshotted source-of-truth, not a +C cache tree)
              "/journal" = {
                mountpoint = null;
              };
              "/caddy-logs" = {
                mountpoint = null;
              };
              "/users/lars/projects" = {
                mountpoint = null;
              };
            };
          };
        };
      };
    };
  };
}
