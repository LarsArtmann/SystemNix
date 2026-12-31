# perSystem packages — mkLarsPackages (the LarsArtmann tools, mostly Go; single
# source of truth in lib/lars-packages.nix) + nixpkgs picks + Linux-only source
# builds. Split out of flake.nix 2026-10-08.
{
  inputs,
  root,
  mkLarsPackages,
  ...
}:
{
  perSystem =
    {
      pkgs,
      system,
      lib,
      ...
    }:
    let
      # btop for the rooted television (armv7l, glibc 2.28, no Nix): statically linked against musl, cross-built from
      # the root nixpkgs. GPU support is off: the set has no /sys/class/drm and a GPU-enabled build's Intel probe
      # prints "opendir: No such file or directory" over the screen at every start (docs/services/lg-tv.md, "btop").
      btopArmv7lStatic =
        let
          cross = import inputs.nixpkgs {
            localSystem = system;
            crossSystem = {
              isStatic = true;
              config = "armv7l-unknown-linux-musleabihf";
            };
          };
        in
        cross.btop.overrideAttrs (old: {
          cmakeFlags = (old.cmakeFlags or [ ]) ++ [ "-DBTOP_GPU=OFF" ];
        });
    in
    {
      packages =
        (mkLarsPackages system)
        // {
          inherit (pkgs)
            aw-watcher-utilization
            govalid
            jscpd
            sqlc
            systemd-timer-monitor
            ;

          # Third-party source build (tag-pinned input, see
          # inputs.paperless-gpt-src). The paperless-gpt module
          # callPackages the SAME file with the same src → identical store
          # path on both surfaces. Lives in the isLinux block below: the
          # package meta pins platforms to x86_64-linux and the module is
          # NixOS-only — an unconditional exposure trips the meta.platforms
          # assert on the darwin `flake check --all-systems` leg.

          # Pre-deploy batch build (Pareto T17/F65): ONE command
          # surfaces every stale vendorHash / FOD breakage in the
          # LarsArtmann Go set BEFORE `nix run .#deploy` pays for a
          # full toplevel build mid-switch — the domino-deploy class
          # (2026-08-27: four sequential switch attempts, each dying
          # at the next FOD; --keep-going enumerates, this PREVENTS).
          # NOT included: bank-sync (rides the bank-sync home-manager
          # module import in systems/evo-x2.nix, not mkLarsPackages;
          # the old vendorHash-override exclusion reason died with the
          # override itself, dropped 2026-09-03 — the daemon build is
          # exercised by every `nixos-rebuild switch`), monitor365 (master-
          # tracking heavy Rust workspace — kept out of the Go-focused
          # batch after the 2026-10-18 service re-enable: the toplevel
          # build/§11 dry-run surfaces its FODs at deploy time; a full
          # Rust rebuild inside every pre-deploy batch is freeze-class
          # build load, not early signal), cv (built with its
          # real module-level package by checks.x86_64-linux.cv), hermes
          # (Python/uv2nix, not a vendorHash class).
          quick-go = pkgs.symlinkJoin {
            name = "quick-go-batch";
            paths =
              (builtins.attrValues (mkLarsPackages system))
              ++ lib.optionals pkgs.stdenv.hostPlatform.isLinux [
                pkgs.dnsblockd
                pkgs.emeet-pixyd
                pkgs.file-and-image-renamer
                pkgs.crush-daily
              ];
          };
        }
        // lib.optionalAttrs pkgs.stdenv.hostPlatform.isLinux {
          # monitor365 back on the surface 2026-10-18 — the 2026-09-15
          # removal premise ("prepared source permanently unbuildable,
          # private wireguard-collector crate") is obsolete: upstream
          # restructured to the preparedSrc pattern (family crates as flake
          # inputs fetched OUTSIDE the sandbox), locked here since
          # 2026-10-16 (d2c77df8c). Still excluded from quick-go (see
          # comment above).
          inherit (pkgs)
            monitor365
            openaudible
            openseo
            dnsblockd
            netwatch
            systemd-graph
            systemd-graph-webui
            emeet-pixyd
            file-and-image-renamer
            crush-daily
            fastflowlm
            ;
          # btop for the television: the static armv7l build the set runs (pkgs/television.nix, `btopArmv7lStatic`).
          btop-armv7l-static = btopArmv7lStatic;
          paperless-gpt = pkgs.callPackage (root + "/pkgs/paperless-gpt.nix") {
            src = inputs.paperless-gpt-src;
          };
          # qmd-gpu — the flake-input qmd with a WORKING Vulkan backend
          # (iGPU inference for embed/rerank/expansion; upstream's vulkan
          # prebuilt is broken and silently falls back to CPU — see the
          # root-cause header in pkgs/qmd-gpu.nix). Consumed by
          # configuration.nix systemPackages in place of the raw input
          # package; same bin name `qmd` (crushrc MCP spawns `qmd mcp`).
          qmd-gpu = pkgs.callPackage (root + "/pkgs/qmd-gpu.nix") {
            qmd = inputs.qmd.packages.${system}.default;
          };
          # ai-meter — its own repository (github:LarsArtmann/ai-meter),
          # consumed as a flake input. The same store path serves
          # `nix build .#ai-meter`, the NixOS module and the VM test.
          ai-meter = inputs.ai-meter.packages.${system}.ai-meter;
          # gatus-alert-relay — in-tree Go source (pkgs/gatus-alert-relay/),
          # stdlib only, vendorHash = null forever (ai-meter doctrine).
          # Gates gatus' Discord webhook: boot grace, SEV1 parent-incident
          # mute, flap collapse, re-arm guard (T-007, 2026-10-24).
          gatusAlertRelay = pkgs.callPackage (root + "/pkgs/gatus-alert-relay.nix") {
            src = lib.sources.cleanSource (root + "/pkgs/gatus-alert-relay");
          };
          # nix-import-lint — in-tree Go source (pkgs/nix-import-lint/),
          # stdlib only. Flags .nix files nothing imports (NIL001..NIL007);
          # run by checks.nix-import-lint and the pre-commit hook (-staged).
          nix-import-lint = pkgs.callPackage (root + "/pkgs/nix-import-lint.nix") {
            src = lib.sources.cleanSource (root + "/pkgs/nix-import-lint");
          };
          # systemnix-lint — in-tree Go source (pkgs/systemnix-lint/), stdlib
          # only. One gate set for the shell rules that must give the same
          # verdict under flake check, the pre-commit hook (-staged) and CI
          # (the 2026-12-07 superb plan, W2).
          systemnix-lint = pkgs.callPackage (root + "/pkgs/systemnix-lint.nix") {
            src = lib.sources.cleanSource (root + "/pkgs/systemnix-lint");
          };
          # infra-health — in-tree Go source (pkgs/infra-health/), stdlib
          # only. Turns the PostgreSQL/Redis probes into HTTP for Gatus and
          # the PapDashboard dots (modules/nixos/services/infra-health.nix).
          infra-health = pkgs.callPackage (root + "/pkgs/infra-health.nix") {
            src = lib.sources.cleanSource (root + "/pkgs/infra-health");
          };
          # television-dashboard — in-tree Go source (pkgs/television-dashboard/),
          # stdlib only. The screen of the owner's television at
          # tv.<domain> (modules/nixos/services/television-dashboard.nix);
          # the Inter font of the page ships beside the binary.
          television-dashboard = pkgs.callPackage (root + "/pkgs/television-dashboard.nix") {
            directory = root + "/pkgs/television-dashboard";
            inter = pkgs.inter;
          };
          # television — the rooted LG television as SystemNix declares it
          # (pkgs/television/): its boot hook, the dnsblockd certificate, the
          # hwid CLI, btop and the script that puts them there and reads them back.
          # The flake app of the same name runs that script from evo-x2; the
          # module of the hook watch builds it too; all call this file with
          # the same arguments, so the store path is one.
          television = pkgs.callPackage (root + "/pkgs/television.nix") {
            src = root + "/pkgs/television";
            television = (import (root + "/platforms/common/dns-local.nix")).hostRecords.television;
            localNetworkModule = root + "/platforms/nixos/system/local-network.nix";
            hwidArmv7lStatic = inputs.hardware-identity.packages.${system}.hwid-armv7l-static or null;
            btopArmv7lStatic = btopArmv7lStatic;
          };
          # ciview — CI View, a read-only viewer of GitHub Actions and Forgejo
          # Actions runs across many repositories (pkgs/ciview.nix; the source
          # is fetched by rev, the frontend and the binary are built here). The
          # service module (modules/nixos/services/ciview.nix) callPackages the
          # SAME file, so `nix build .#ciview` and the unit share one path.
          ciview = pkgs.callPackage (root + "/pkgs/ciview.nix") { };
          freebsd-zfs-vm = import (root + "/pkgs/freebsd-zfs-vm.nix") { inherit pkgs; };
          # Native GeoMetrikks (uv2nix + bun frontend; the Docker→native
          # migration pilot — see docs/planning/2026-09-29_*GEOMETRIKKS*).
          # The service module builds its own instance from the same file;
          # exposed here for `nix build .#geometrikks` FOD/dep-drift
          # probing (the quick-go doctrine for non-vendorHash packages).
          geometrikks = import (root + "/pkgs/geometrikks.nix") {
            inherit pkgs lib;
            inherit (inputs) uv2nix pyproject-nix pyproject-build-systems;
          };
        };

    };
}
