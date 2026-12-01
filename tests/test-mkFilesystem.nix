# Tests for lib/filesystems.nix mkFilesystem helper
# Standalone: nix eval --impure --file ./tests/test-mkFilesystem.nix --apply 'f: f { }'
# Registered: tests/default.nix `mkfilesystem` (eval-time — throws on failure)
{
  lib ? (builtins.getFlake (toString /home/lars/projects/SystemNix)).inputs.nixpkgs.lib,
}:
let
  mkFilesystem = import ../lib/filesystems.nix lib;

  assertThrows = name: expr: {
    inherit name;
    passed = !(builtins.tryEval expr).success;
  };

  assertPass = name: expr: {
    inherit name;
    passed = (builtins.tryEval expr).success;
  };

  # Expected-value check: a throwing expression counts as a failure, and so
  # does a value that differs from the expected one.
  assertEquals = name: expected: expr: {
    inherit name;
    passed = (builtins.tryEval expr).success && expr == expected;
  };

  results = [
    # The original bug: discard=async on ext4 MUST throw
    (assertThrows "reject_discard_async_on_ext4" (mkFilesystem {
      device = "/dev/test";
      fsType = "ext4";
      options = [
        "noatime"
        "discard=async"
      ];
    }))

    # Bare discard on ext4 MUST pass
    (assertPass "accept_discard_on_ext4" (mkFilesystem {
      device = "/dev/test";
      fsType = "ext4";
      options = [
        "noatime"
        "discard"
        "nofail"
      ];
    }))

    # discard=async on btrfs MUST pass
    (assertPass "accept_discard_async_on_btrfs" (mkFilesystem {
      device = "/dev/test";
      fsType = "btrfs";
      options = [
        "discard=async"
        "compress=zstd"
        "subvol=@"
        "noatime"
      ];
    }))

    # subvol on ext4 MUST throw
    (assertThrows "reject_subvol_on_ext4" (mkFilesystem {
      device = "/dev/test";
      fsType = "ext4";
      options = [ "subvol=@cache" ];
    }))

    # compress on xfs MUST throw
    (assertThrows "reject_compress_on_xfs" (mkFilesystem {
      device = "/dev/test";
      fsType = "xfs";
      options = [ "compress=zstd" ];
    }))

    # space_cache=v2 on ext4 MUST throw
    (assertThrows "reject_space_cache_on_ext4" (mkFilesystem {
      device = "/dev/test";
      fsType = "ext4";
      options = [ "space_cache=v2" ];
    }))

    # No options at all MUST pass
    (assertPass "accept_no_options" (mkFilesystem {
      device = "/dev/test";
      fsType = "ext4";
    }))

    # Extra fileSystems attrs (neededForBoot, depends, …) MUST pass through.
    # The `…` pattern used to SILENTLY DROP them — accessing a dropped attr
    # throws "attribute missing", which tryEval turns into a failed test.
    (assertPass "passthrough_neededForBoot"
      (mkFilesystem {
        device = "/dev/test";
        fsType = "btrfs";
        options = [ "subvol=@" ];
        neededForBoot = true;
      }).neededForBoot
    )

    # The passed-through value must be the caller's, not clobbered
    (assertPass "passthrough_value_intact" (
      let
        fs = mkFilesystem {
          device = "/dev/test";
          fsType = "btrfs";
          options = [ "subvol=@" ];
          depends = [ "/mnt/pool" ];
        };
      in
      builtins.all (d: builtins.elem d fs.depends) [ "/mnt/pool" ]
    ))

    # 2026-12-01 (nine emergency-mode boots): `nofail` is the DEFAULT for
    # every mount, so a failing mount can never fail local-fs.target.
    (assertEquals "nofail_defaulted"
      [
        "noatime"
        "nofail"
      ]
      (mkFilesystem {
        device = "/dev/test";
        fsType = "ext4";
        options = [ "noatime" ];
      }).options
    )

    # A mount without options gets exactly [ "nofail" ].
    (assertEquals "no_options_get_nofail" [ "nofail" ]
      (mkFilesystem {
        device = "/dev/test";
        fsType = "ext4";
      }).options
    )

    # An explicit `nofail` is never duplicated, wherever the caller put it.
    (assertEquals "nofail_not_duplicated"
      [
        "nofail"
        "noatime"
        "commit=300"
      ]
      (mkFilesystem {
        device = "/dev/test";
        fsType = "ext4";
        options = [
          "nofail"
          "noatime"
          "commit=300"
        ];
      }).options
    )

    # Boot-critical mounts (/, /nix, /boot) stay exactly as declared: a
    # failed mount there IS an unbootable system and must stay Required by
    # local-fs.target.
    (assertEquals "boot_critical_stays_bare"
      [
        "subvol=@"
        "compress=zstd"
      ]
      (mkFilesystem {
        device = "/dev/test";
        fsType = "btrfs";
        options = [
          "subvol=@"
          "compress=zstd"
        ];
        bootCritical = true;
      }).options
    )

    # The flag is a helper argument, never a fileSystems attribute: it must
    # not leak into the module system (it would be rejected as an unknown
    # option at eval time).
    (assertEquals "boot_critical_flag_not_leaked" false (
      builtins.hasAttr "bootCritical" (mkFilesystem {
        device = "/dev/test";
        fsType = "btrfs";
        options = [ "subvol=@" ];
        bootCritical = true;
      })
    ))
  ];

  failures = builtins.filter (r: !r.passed) results;
in
if failures == [ ] then
  "All ${toString (builtins.length results)} tests passed ✓"
else
  builtins.throw "${toString (builtins.length failures)} test(s) failed: ${
    builtins.concatStringsSep ", " (map (r: r.name) failures)
  }"
