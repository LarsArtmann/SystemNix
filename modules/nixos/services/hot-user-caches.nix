# User cache subvolumes on the Samsung TLC hot disk (by-label tlc).
#
# The 2026-09-18/19 IO audit (docs/status/2026-09-19_11-08_io-pressure-audit-
# and-cache-relocation.md) pinned ~8.7 GB of nix fetch cache (gitv3 6.3 G +
# tarballs 2.1 G) on the saturated QLC root NVMe inside the automounted
# @cache-home subvolume. snapshots.nix kept @cache-home only because those
# caches had "no off-NVMe home" — this module is that home: each listed cache
# gets a dedicated subvolume on the TLC disk, mounted AT its existing path.
#
# Doctrine (2026-09-29, after FOUR failed boots — see history below):
# - Subvolumes are PROVISIONING state. disko/samsung-tlc.nix declares every
#   cache subvolume (flake geometryGuards assert them at eval time), so a
#   provisioned disk ALWAYS carries them. fstab just mounts. NOTHING runtime
#   may sit between an automount and its mount — same shape as snapshots.nix
#   cacheSubvolumes (@cache-home), which has run cleanly since forever.
# - Missing subvol (drifted/misprovisioned disk) = mount fails FAST and LOUD
#   ("subvol not found" in the journal, autofs returns an error to the
#   waiter). x-systemd.mount-timeout bounds even a pathological mount job.
#   Honest failure beats silent healing — especially healing that, in
#   practice, never ran.
# - Adding a cache entry: add the subvolume to disko/samsung-tlc.nix (it is
#   created at next provision; on the LIVE disk create it once by hand:
#   `btrfs subvolume create /mnt/hot/<subvol>`), then list it here.
#
# Mounts follow the snapshots.nix cacheSubvolumes family (noauto +
# x-systemd.automount + idle-timeout), NOT the hermes plain-mount style:
# hermes needed tmpfiles to see the mounted subvolume (automount+tmpfiles is
# the shadow-dir class), while caches have no tmpfiles rules and WANT the
# lazy mount so both this subvol and the @cache-home parent can expire idle.
# The mount shadows any pre-existing directory content at the mount point
# (the ClickHouse shadow-dir class): move old cache content aside BEFORE the
# first activation — it is regenerable cache, not state.
# Caches must never join a btrbk leg (snapshot churn); the users/ tree has
# no legs — keep it that way when adding entries.
#
# Incident history — the deleted runtime bootstrap (2026-09-20 → 2026-09-29):
# fstab cannot create subvolumes, so v1/v2 wired a just-in-time oneshot
# (`hot-user-caches-<name>-bootstrap`) that idempotently created the leaf
# subvol through /mnt/hot before the automount ever answered a lookup. It
# NEVER completed successfully — 0 for 4 boots — and each failure wedged the
# automount, parking every process touching the path in eternal autofs_wait
# D-state (on this host: EVERY nix invocation — flake check, build,
# print-devenv, direnv):
#   2026-09-20 11:41 — ordering cycle at activation ("Transaction order is
#     cyclic"); chmod EPERM (CapabilityBoundingSet gap) → exit-4 loop.
#   2026-09-24 22:35 — cycle inside the boot transaction; systemd deleted
#     systemd-tmpfiles-setup.service to break it → /run/binfmt etc. never
#     existed; every sandboxed nix build died. (Fix attempt #1: pull the
#     bootstrap from the .mount instead of the .automount.)
#   2026-09-27 17:57 & 20:34 — same cycle class again (fix not yet live),
#     bootstrap hung pre-exec both boots; the cache mount NEVER ran.
#   2026-09-29 09:58 — fix live: no boot-transaction cycle, but btop's
#     first walk into /home/lars/.cache/nix pulled the bootstrap into the
#     automount transaction, where its child hung PRE-EXEC (empty
#     /proc/<pid>/cmdline — forked, never exec'd; sandbox namespace
#     construction × the pending direct-autofs). SIGKILL undeliverable,
#     TimeoutStartSec unable to complete the job → mount job "waiting"
#     forever → 84 D-state processes, load 86, boot transaction stuck
#     3+h before anyone noticed. The subvol existed the whole time; the
#     script had been a no-op-to-be since 2026-09-20.
# Removed 2026-09-29. If a runtime provisioner is EVER reintroduced here,
# it must carry JobTimeoutSec + JobRunningTimeoutSec AND must not be
# ordered against any mount/automount unit.
_: {
  flake.nixosModules.hot-user-caches =
    {
      lib,
      config,
      ...
    }:
    let
      inherit (config.users) primaryUser;
      cfg = config.services.hot-user-caches;
      inherit (import ../../../lib/default.nix lib) mkFilesystem;
      # Plain attrset read of the rescue/reinstall geometry spec (NOT a module
      # import — see the cross-guard assertion below).
      diskoSpec = import ../../../disko/samsung-tlc.nix;
      diskoSubvolumes =
        diskoSpec.disko.devices.disk.samsung-tlc.content.partitions.main.content.subvolumes;
    in
    {
      options.services.hot-user-caches = {
        enable = lib.mkEnableOption "user cache subvolumes on the Samsung TLC hot disk (IO-audit relocation)";

        device = lib.mkOption {
          type = lib.types.str;
          default = "/dev/disk/by-label/tlc";
          description = "Device hosting the cache subvolumes (device names swap across boots — always by-label).";
        };

        caches = lib.mkOption {
          type =
            with lib.types;
            attrsOf (submodule {
              options.subvol = lib.mkOption {
                type = str;
                description = "Subvolume path on the hot disk filesystem. MUST also be declared in disko/samsung-tlc.nix — provisioning creates it, this module only mounts it.";
              };
              options.mountPoint = lib.mkOption {
                type = str;
                description = "Path the subvolume mounts at (existing cache directory).";
              };
            });
          description = "Cache directories to relocate onto the hot disk.";
          default = {
            nix = {
              subvol = "users/${primaryUser}/cache/nix";
              mountPoint = "/home/${primaryUser}/.cache/nix";
            };
            # ~/tmp (2026-10-26): agent scratch + the cv/go-cqrs Go-cache
            # redirect target. It sat inside snapshotted @, so every cache
            # rewrite pinned its OLD extents for the 3d root snapshot window —
            # churn double-billed the QLC root straight into the 2026-10-26
            # 98%-full class. Unsnapshotted hot subvol = the E6 structural fix
            # (docs/status/2026-10-25_20-21_qlc-root-space-root-causes-agent-reclaim.md §E6).
            # PRE-ACTIVATION: scripts/migrate-user-tmp-hot.sh prepare (the
            # automount SHADOWS whatever stays in the @-side dir — content must
            # move first). Work products living in tmp lose ALL backup (no
            # snapshots, no btrbk leg): precious things must not live in tmp.
            tmp = {
              subvol = "users/${primaryUser}/tmp";
              mountPoint = "/home/${primaryUser}/tmp";
            };
            # go-build/go-mod/golangci-lint (2026-11-05): the 2026-09-20
            # go-build PARKING is lifted. The old blocker — ~/.cache/go-build
            # was an HM mkOutOfStoreSymlink → /mnt/buildcache/go-build, and
            # systemd canonicalizes mount units through symlinks, so the
            # entry materialized as mnt-buildcache-go\x2dbuild.automount
            # nested INSIDE the buildcache autofs (exit-4 on every
            # activation) — is resolved by removing the symlink in the same
            # change that adds these mounts (home.nix): the unit now
            # materializes at its real path, and HM activates before the
            # switch reloads units. go-build's subvol exists on the live disk
            # since 2026-09-20 (lars-owned, was empty); go-mod + golangci-lint
            # are created by scripts/migrate-go-caches-hot.sh prepare (root,
            # one time). CoW + compress=zstd on purpose: cache entries are
            # write-once content-addressed — the /nix workload shape (1.89x
            # compression measured there) — NOT the +C in-place-churn family.
            # USB buildcache stays the home of pnpm/playwright/npm/pip; the
            # abandoned Go trees on it are reclaimed by
            # migrate-go-caches-hot.sh reclaim-usb after the soak.
            go-build = {
              subvol = "users/${primaryUser}/cache/go-build";
              mountPoint = "/home/${primaryUser}/.cache/go-build";
            };
            go-mod = {
              subvol = "users/${primaryUser}/cache/go-mod";
              mountPoint = "/home/${primaryUser}/.cache/go-mod";
            };
            golangci-lint = {
              subvol = "users/${primaryUser}/cache/golangci-lint";
              mountPoint = "/home/${primaryUser}/.cache/golangci-lint";
            };
            # cv-go (2026-11-29): the CV project's per-project Go caches
            # (CV scripts/go-env.sh: GOCACHE, GOMODCACHE, TMPDIR, lint, GOPATH).
            # It sat as a plain dir inside @cache-home on the QLC root and grew
            # to 54G. Unlike go-build it also carries work products (the e2e
            # pipeline.sqlite, logs, playwright browsers): same exposure as
            # before (unsnapshotted, no btrbk leg), nothing is lost by the
            # move. The automount SHADOWS whatever stays in the @cache-home
            # dir, so the old dir is deleted BEFORE the first activation.
            cv-go = {
              subvol = "users/${primaryUser}/cache/cv-go";
              mountPoint = "/home/${primaryUser}/.cache/cv-go";
            };
          };
        };
      };

      config = lib.mkIf cfg.enable {
        # Eval cross-guard (2026-10-27 plan S20): every cache subvol must be
        # declared in disko/samsung-tlc.nix, so a re-provisioned disk always
        # carries it (the module doctrine above: missing subvol = automount
        # fails at boot). The disko spec is deliberately NOT imported into
        # nixosConfigurations (destructive-mode trap) — read it as a plain
        # attrset instead. Negative-tested in scripts/negative-test-lints.sh
        # (group usertmpguard).
        assertions = lib.mapAttrsToList (name: cache: {
          assertion = builtins.hasAttr "/${cache.subvol}" diskoSubvolumes;
          message = "hot-user-caches entry '${name}' (subvol ${cache.subvol}) is not declared in disko/samsung-tlc.nix — add it there so a re-provisioned Samsung recreates it, else the automount fails at boot";
        }) cfg.caches;

        fileSystems = lib.mapAttrs' (
          _name: cache:
          lib.nameValuePair cache.mountPoint (mkFilesystem {
            inherit (cfg) device;
            fsType = "btrfs";
            options = [
              "subvol=${cache.subvol}"
              "compress=zstd"
              "noatime"
              "nodiscard"
              "commit=300"
              "noauto"
              "x-systemd.automount"
              "x-systemd.idle-timeout=10min"
              # Bounds the mount JOB itself (e.g. a btrfs mount hung on an
              # early-boot replay window): after the timeout the job fails
              # and autofs returns an error to waiters instead of parking
              # them in autofs_wait forever (2026-09-29 class).
              "x-systemd.mount-timeout=90s"
            ];
          })
        ) cfg.caches;
      };
    };
}
