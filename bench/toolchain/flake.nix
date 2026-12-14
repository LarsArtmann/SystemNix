# nix-import-lint: intentional-orphan
# reason: a flake of its own with its own lock, on purpose: the tools stay on the nixpkgs revision the recorded runs were measured with, whatever this tree's nixpkgs does
# lift: the toolchain becomes an output of the root flake, behind a pinned input of its own
# since: 2026-12-14

{
  description = "Pinned toolchain for bench-run, the CPU benchmark suite; one build of every tool for every machine that gets measured";

  inputs.nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";

  outputs =
    { self, nixpkgs }:
    let
      systems = [
        "x86_64-linux"
        "aarch64-linux"
      ];
      benchToolNames = [
        "sysbench"
        "stress-ng"
        "_7zz"
        "openssl"
        "zstd"
        "xz"
        "gzip"
        "bzip2"
        "hyperfine"
        "fio"
        "nbench"
        "stressapptest"
        "dmidecode"
        "lshw"
        "lm_sensors"
        "smartmontools"
        "util-linux"
        "pciutils"
      ];
      forAllSystems = nixpkgs.lib.genAttrs systems;
    in
    {
      lib = { inherit benchToolNames; };

      packages = forAllSystems (
        system:
        let
          pkgs = import nixpkgs {
            inherit system;
            config.allowUnfree = true;
          };
          pin = pkgs.writeTextDir "bench-tools-pin" ''
            nixpkgs ${nixpkgs.sourceInfo.rev} (${nixpkgs.lib.version})
            ${builtins.concatStringsSep " " benchToolNames}
          '';
          benchTools = pkgs.buildEnv {
            name = "bench-tools";
            paths = map (name: pkgs.${name}) benchToolNames ++ [ pin ];
          };
        in
        {
          inherit benchTools;
          default = benchTools;
          bench-tools-unixbench = pkgs.buildEnv {
            name = "bench-tools-unixbench";
            paths = [ pkgs.unixbench ];
          };
          bench-tools-geekbench = pkgs.buildEnv {
            name = "bench-tools-geekbench";
            paths = [ pkgs.geekbench ];
          };
        }
      );
    };
}
