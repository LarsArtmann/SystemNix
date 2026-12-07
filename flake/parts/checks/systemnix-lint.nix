# One gate set, tree scope: systemnix-lint over the flake source.
#
# The shell gates this replaces are wired into three surfaces that barely
# overlap (pkgs/systemnix-lint/README.md has the inventory). Eight of the ten
# have no flake entry at all, and the two that do are only ever EVALUATED:
# the pre-commit hook and every workflow run `nix flake check --no-build`, so
# a check whose script logic is broken still passes. Realizing this derivation
# is what executes the rules, which is why .githooks/pre-commit builds it.
#
# Tree scope only. The rules that read the git index or the history
# (todo-bulk, pin-row-replacement) fail open in a store copy, which has no
# .git; their enforcement is the hook's `-staged` call, not this check.
{ root, ... }:
{
  perSystem =
    {
      pkgs,
      lib,
      self',
      ...
    }:
    {
      # Linux-only: the package sits in the isLinux block of
      # flake/parts/packages.nix (nix-import-lint precedent), so on
      # aarch64-darwin there is no package to build.
      checks = lib.optionalAttrs pkgs.stdenv.hostPlatform.isLinux {
        systemnix-lint =
          pkgs.runCommandNoCC "systemnix-lint-check"
            {
              nativeBuildInputs = [ self'.packages.systemnix-lint ];
            }
            ''
              systemnix-lint -root ${root}
              touch $out
            '';
      };
    };
}
