# ┌─────────────────────────────────────────────────────────────────────────┐
# │ AN OVERLAY IS A LAST RESORT — above all for OUR OWN apps.                │
# └─────────────────────────────────────────────────────────────────────────┘
# Overriding one of our own flakes (monitor365, crush-daily, dnsblockd, ...)
# here is a smell: it means the bug lives in that repo, not in SystemNix.
# Before adding or keeping such an override, in this order:
#   1. FIX IT UPSTREAM in the app's own repo and float the lock — that is the
#      default. An overlay that only re-implements what upstream already does
#      is dead weight and silently clobbers upstream phases; DELETE it.
#      (2026-12-07: monitor365SwaggerUiFixOverlay and crushDailyDoCheckGate
#      were exactly this — both bugs were already fixed upstream.)
#   2. If it truly cannot land upstream yet, FILE A GITHUB ISSUE on the app's
#      repo and LINK IT in the override's comment here, with the LIFT
#      condition (what upstream must do for this overlay to be deleted).
#   3. Only then, and only with FIRST-HAND evidence (an actual failing
#      build/eval, never a guess or an inherited override), add the
#      narrowest override possible.
# Every workaround here MUST state: why it exists, a link (issue or commit),
# and an explicit LIFT condition. Drop it the moment that condition clears.
# Distinguish the two kinds below: the `*.overlays.default` entries are NOT
# overrides — they are the flakes' standard package exports (they are how
# `pkgs.monitor365` etc. exist); leave those alone.
{
  dnsblockd,
  emeet-pixyd,
  monitor365,
  file-and-image-renamer,
  crush-daily,
  bank-sync,
  overview,
  discordsync,
  ...
}:
let
  openaudibleOverlay = _final: prev: {
    openaudible = prev.callPackage ../pkgs/openaudible.nix { };
  };

  netwatchOverlay = _final: prev: {
    netwatch = prev.callPackage ../pkgs/netwatch.nix { };
  };

  # file-and-image-renamer vendorHash shim RESURRECTED 2026-12-12 (the
  # overlay's own 2026-11-02 drop record says "resurrect ONLY if an upstream
  # rev ships a stale baked hash again" — it does): at the locked rev
  # 5f7b237 upstream's flake.nix:145 still bakes `sha256-zrR3zEmu…`, measured
  # for the PREVIOUS source rev, so `file-and-image-renamer-5f7b237-go-modules`
  # fails specified zrR3zEmu… / got 0O/Nf5y… and the package builds for
  # nobody. got read first-hand from the 2026-12-12 03:xx §11 FOD enumeration.
  # Re-pinned 2026-12-15: the input moved to b73172d, whose go-modules hash
  # moved again (specified 0O/Nf5y… / got 6oSJTnzJ…, the day's toplevel
  # build FOD). got confirmed equal to the store's already-built
  # file-and-image-renamer-b73172d-go-modules narHash (nix hash convert).
  # Upstream's own bake at b73172d was not read (private input, not
  # fetched), so the shim stays; drop per the usual protocol once
  # upstream's bake equals this got. The upstream re-bake row is in
  # docs/todo/upstream.md.
  # Must sit AFTER file-and-image-renamer.overlays.default in the list below.
  fileAndImageRenamerVendorHashShim = _final: prev: {
    file-and-image-renamer = prev.file-and-image-renamer.overrideAttrs {
      vendorHash = "sha256-6oSJTnzJZrFaFpL+DDyqbfMhtYc2t7UHPugj2n0aS6M=";
    };
  };

  # print-safe: Canon MG2500 black/white-safe printing (host-coupled: rides
  # the system CUPS filters + PPD). Replaces the hand-installed
  # ~/.local/bin/print-safe (nixified 2026-09-16).
  printSafeOverlay = _final: prev: {
    print-safe = prev.callPackage ../pkgs/print-safe.nix { };
  };

  systemdGraphOverlay = _final: prev: {
    systemd-graph-webui = prev.callPackage ../pkgs/systemd-graph/webui.nix { };
    systemd-graph = prev.callPackage ../pkgs/systemd-graph { };
  };

  # niri-flake's make-niri pins libdisplay-info_0_2 via callPackage.
  # nixpkgs removed the libdisplay-info_0_2 alias (throws).
  # niri's Cargo.lock now uses libdisplay-info-sys 0.3.0 Rust crate,
  # whose build script requires the C library to report < 0.4.0 via pkg-config.
  # The real C library is 0.4.0 (backward compatible — APIs are only added, never removed).
  # This shim: (1) sets derivation version=0.2.0 to pass niri-flake's stale assert,
  # and (2) patches the .pc file to report 0.3.0 so libdisplay-info-sys's pkg-config
  # constraint passes. Remove when niri-flake drops the libdisplay-info_0_2 pinning.
  niriLibdisplayInfoShim = _final: prev: {
    libdisplay-info_0_2 = prev.libdisplay-info.overrideAttrs (old: {
      version = "0.2.0";
      __intentionallyOverridingVersion = true;
      postFixup = (old.postFixup or "") + ''
        for pc in $out/lib/pkgconfig/libdisplay-info*.pc; do
          sed -i 's/^Version: [0-9.]\+$/Version: 0.3.0/' "$pc"
        done
      '';
    });
  };

  bunMemoryLimitOverlay = _final: prev: {
    bun = prev.writeShellApplication {
      name = "bun";
      runtimeInputs = [ prev.systemd ];
      text = ''
        REAL_BUN="${prev.bun}/bin/bun"
        if [ -z "''${XDG_RUNTIME_DIR:-}" ] || ! [ -S "''${XDG_RUNTIME_DIR}/systemd/private" ]; then
          exec "$REAL_BUN" "$@"
        fi
        exec systemd-run --user --quiet --scope --collect \
          -p MemoryMax=8G \
          -p MemorySwapMax=0 \
          ${prev.bash}/bin/bash -c 'echo 1000 > /proc/self/oom_score_adj 2>/dev/null; exec "$@"' _ "$REAL_BUN" "$@"
      '';
    };
  };

  # monitor365SwaggerUiFixOverlay REMOVED 2026-12-07 — stale, fixed upstream.
  # It patched utoipa-swagger-ui's read-only-zip PermissionDenied and libspa's
  # missing SPA_ID_INVALID; monitor365 itself now handles both at the pinned rev
  # (e560922e): the swagger zip is copied to a writable temp and exposed via
  # SWAGGER_UI_DOWNLOAD_URL (upstream 58063dd90), and the libspa/pipewire FFI
  # comes from vendored vendor-patches/libspa-sys + pipewire-sys applied by
  # extraDummyScript (3cd8a3a21, e064f3317, ea7316c89). The overlay's own vendor
  # patch targeted libspa-0.10.0/pipewire-0.10.0 dirs that no longer exist (the
  # crates are 0.10.1; the -sys crates are 0.10.0), so it was a silent no-op
  # that also clobbered upstream's preBuild/cargoArtifacts.buildPhase. Upstream
  # ci.yml builds .#monitor365, .#monitor365-server and .#monitor365-ui at this
  # rev, and monitor365.overlays.default already exports monitor365 (the CLI),
  # monitor365-server and monitor365-ui — the override added nothing.
  # Re-add ONLY if a future monitor365 lock regresses these builds (evidence).
  # fileAndImageRenamerVendorHashShim DROPPED (2026-10-09): its drop
  # condition ("lock moves past an upstream-fixed rev") is met — the lock
  # holds ca734a9, whose flake bakes vendorHash MZFO73xT… upstream
  # ("re-pinned 2026-10-09 after the concurrent x/text+x/term dep sweep"),
  # the same "got" hash the stale shim overrode with IrQ4Zsuw…
  # (first-hand keep-going enumeration, /tmp/toplevel-fix-20261009.log).
  # Re-add ONLY via nix-hash-fix evidence, never by hand.
  # TEMPORARY vendorHash shims — REMAINING TWO DROPPED 2026-10-11 (class
  # comment at lib/lars-packages.nix; drop-protocol,
  # docs/agents/nix-flakes.md): discordsync DROPPED — the lock holds
  # d8f79909, whose vendorHash.nix bakes the shim's own /NYfLmDMx… value
  # (git show d8f79909:vendorHash.nix), so the override was bit-neutral at
  # the current lock. crush-daily DROPPED — the hash leg was already
  # neutral at lock 97e1fdde (upstream vendorHash.nix bakes the shim's
  # xo4ePVg0…), and the doCheck leg's blocker is fixed upstream: a0faf6c
  # migrated the chromedp v0.19 test API (browser suite green, BuildFlow
  # fast 0 failed) and the lock moves past it in the same change.
  # prev (NOT final) — recursion guard no longer needed, both overrides
  # gone. Re-add ONLY via nix-hash-fix evidence, never by hand.
  # dnsblockdVendorHashShim DROPPED (2026-10-11): its drop condition
  # ("lock moves past an upstream-fixed rev") is met — the lock holds
  # 8b8e594, whose nix/vendor-hash.nix bakes vendorHash 0koFfQqs…
  # upstream (the same "got" hash the stale shim overrode with
  # mpNspwwR…; first-hand keep-going enumeration, the user's 2026-10-11
  # nh build log). Re-add ONLY via nix-hash-fix evidence, never by hand.
  # overview shim DROPPED (2026-10-10): its drop condition ("lock moves
  # past an upstream-fixed rev") is met — the lock holds 5730bd9, whose
  # flake bakes vendorHash I+gcCYgO… (the same "got" hash the stale shim
  # overrode with GkGHKtRQ…; first-hand keep-going enumeration,
  # /tmp/toplevel-fix-20261009b.log). Re-add ONLY via nix-hash-fix
  # evidence, never by hand.
  # crushDailyDoCheckGate REMOVED 2026-12-07 — stale. It forced doCheck=false to
  # skip the then-known-red TestGenerator_Generate_GoldenFile, but crush-daily's
  # committed suite is green at the pinned rev (10af6cba): `go test ./...` passes
  # every package in a clean worktree (the golden file now matches, and no sandbox
  # checkPhase blocker remains). Re-add gated on fresh `nix build .#crush-daily`
  # evidence if the sandbox somehow diverges from the local suite again.
  # fleetVendorHashShims REMOVED 2026-12-07 — the attrset was already empty (every
  # shim DROPPED). The per-tool drop records below are preserved for the drop
  # protocol (class comment: lib/lars-packages.nix flakePkgShim,
  # docs/agents/nix-flakes.md). Re-add any shim ONLY via nix-hash-fix evidence,
  # never by hand, as its own overlay placed AFTER the input's overlay.
  # crush-daily shim DROPPED (2026-11-02 04:12 lock float, bit-neutral):
  # upstream 85b1d7a1 bakes iPis8A3A… — the exact value this shim forced
  # since 2026-10-29 (verified by reading upstream's vendorHash.nix at the
  # locked rev); the override only ever re-created a second copy of the
  # same number. Re-add ONLY via nix-hash-fix evidence, never by hand.
  # overview shim DROPPED (2026-11-02 04:12 lock float — drop condition
  # met first-hand): at ef901296 the keep-going enumeration got p91o0rkP…
  # and upstream's vendorHash.nix bakes the SAME p91o0rkP… (its 0.2.130-era
  # re-pin finally matches our graph), so the override was stale-wrong, not
  # neutral — dropping restores the upstream value that the proof verified.
  # (~/.cache/lockfloat/float-proof-20261102-043225-lars.log). Re-add ONLY
  # via nix-hash-fix evidence, never by hand.
  # emeet-pixyd shim RE-ADDED (2026-11-02 04:12 lock float — bootstrap
  # exception): upstream 612e42fa ships a raw sha256-AAAA… placeholder in
  # its go-modules FOD, so a probe is mandatory; got WONlox/C… (first-hand
  # keep-going enumeration, ~/.cache/lockfloat/float-proof-20261102-043225-lars.log).
  # Drop per-tool when upstream bakes the got hash; re-add ONLY via
  # nix-hash-fix evidence, never by hand.
  # emeet-pixyd shim DROPPED (2026-11-06 lock float — drop condition met
  # first-hand): upstream ac1acac2 bakes vrxbBXRo…, the exact got-hash of
  # the 2026-11-06 proof (float-proof-20261106-004759.log, specified
  # WONlox = this shim, got vrxbBXRo = upstream's value) — the override
  # was stale-wrong, not neutral. Dropping restores the upstream value.
  # emeet-pixyd = prev.emeet-pixyd.overrideAttrs {
  #   vendorHash = "sha256-WONlox/C5e5CE7THuJ5+t2I+mK4SGizkRpfrp3Abkew=";
  # };
  # dnsblockd shim DROPPED (2026-11-07 lock float — drop condition met
  # first-hand): dnsblockd@5c84b3a3 upstream bakes my8B+MyY…, the exact
  # got-hash of this float's proof (float-proof-20261107-192958.log,
  # specified QJ1brG = this shim, got my8B+MyY = upstream's own refreshed
  # nix/vendor-hash.nix). Upstream re-pins on every verify now; re-add
  # ONLY via nix-hash-fix evidence, never by hand.
  # file-and-image-renamer shim DROPPED 2026-11-02 as bit-neutral: upstream
  # 43ca9929 bakes vendorHash tvOGnEOv… (pinned by its pin-vendorhashes
  # ritual, proven by last-green-verify + full CI). Six re-stales
  # (2026-10-19/20/26/28/29×2 — see git log) were the lock float moving
  # faster than upstream re-pins; upstream now re-pins on every verify, so
  # the override only ever added a second, staler copy of the same number.
  # Resurrect ONLY if an upstream rev ships a stale baked hash again.
  # TEMPORARY version pin (2026-10-03): nixpkgs 7a0f122f (the 2026-10-01
  # lock) produced clickhouse 26.8.7.19 with a derivation that is ALREADY
  # built in the local store; the 2026-10-02 bump (c59305ba) changed the
  # derivation (same version string) and cache.nixos.org does not carry
  # clickhouse, forcing a ~1.5 h from-source build on every deploy until
  # nixpkgs lands a cached rebuild. Importing that exact rev reproduces the
  # cached derivation bit-for-bit, so this pin costs ZERO builds. Drop when
  # current nixpkgs' clickhouse derivation matches a published binary cache
  # entry (check: nix eval nixpkgs#clickhouse.drvPath vs the pinned drv).
  clickhouseVersionPinOverlay = _final: prev: {
    inherit
      (
        (import
          (builtins.fetchTarball {
            url = "https://github.com/NixOS/nixpkgs/archive/7a0f122f5090cf4c2ade2a13a0e229d4e19ba71f.tar.gz";
            sha256 = "sha256-ZoxIApko70jCdbH3l20HWXOBaT2HZd87orzd2yJ9dVE=";
          })
          {
            system = prev.stdenv.hostPlatform.system;
            config.allowUnfree = true;
          }
        )
      )
      clickhouse
      ;
  };
  # taskchampionPkgConfigOverlay LIFTED 2026-11-20 (the root f4a03c00 pin
  # lifted per owner directive — nixpkgs floats on nixos-unstable again,
  # tip 0bb82723 — and the overlay's own LIFT fired on all three legs,
  # first-hand): (1) tip's taskwarrior3 ALREADY carries the bd86de7
  # system-SQLite fix natively (nix eval …0bb82723#…taskwarrior3.patches
  # lists bd86de7a… + c1958786…, so our duplicate fetchpatch would
  # double-apply and fail); (2) bare probe
  # `nix build github:NixOS/nixpkgs/0bb82723#taskchampion-sync-server`
  # green (0.7.1, cache-served, taskchampion-tip-probe-20261120.log);
  # (3) bare probe `…#trunk` green (trunk-tip-probe-20261120.log). Same
  # three-package family the 2026-11-12 re-add covered — re-add per-package
  # with fresh bare-probe evidence if a future nixpkgs float re-loses
  # pkg-config/sqlite/zstd (the 2026-11-10 f4a03c00-only loss pattern).
  # patchelfDefaultRestoreOverlay LIFTED 2026-11-10 (the self-removal contract
  # was met: the nixpkgs pin re-landed on f9a75f41, whose default patchelf is
  # 0.19.2 — the 0.15.2 mis-routing lived only in f4a03c00). The overlay's
  # final-set gate also never covered hermes-agent: its overlay is a pure
  # alias for their own legacyPackages-built package, so no consumer-side
  # overlay reaches it — a future f4a03c00-style float must be answered by
  # reverting the pin (or an upstream hermes patchelf-arg fix), not by this
  # overlay.
in
[
  clickhouseVersionPinOverlay
  niriLibdisplayInfoShim
  openaudibleOverlay
  dnsblockd.overlays.default
  emeet-pixyd.overlays.default
  monitor365.overlays.default
  netwatchOverlay
  file-and-image-renamer.overlays.default
  fileAndImageRenamerVendorHashShim
  crush-daily.overlays.default
  bank-sync.overlays.default
  overview.overlays.default
  discordsync.overlays.default
  bunMemoryLimitOverlay
  systemdGraphOverlay
  printSafeOverlay
]
