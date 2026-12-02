# Import-graph gate: nix-import-lint over the whole flake source.
#
# The tree scope fails on every finding: a .nix file that nothing imports,
# references or discovers (NIL001), a stale, malformed or expired
# intentional-orphan declaration (NIL002-NIL004), an import whose target does
# not exist (NIL005), a discovery rule that no longer matches (NIL007). The
# 2026-12-01 sweep found lib/default.nix still importing the deleted
# lib/images.nix behind a lazy attribute nobody forced (NIL005).
#
# NIL006 (an untracked .nix file) needs a git checkout: the store copy this
# check reads has no .git, so that rule is the pre-commit leg's job
# (.githooks/pre-commit, staged scope).
#
# Self-lint: this file, pkgs/nix-import-lint.nix and every module file are
# .nix files of the tree, so the wiring itself must stay reachable from
# flake.nix or the check fails on its own files.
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
      # flake/parts/packages.nix (gatus-alert-relay precedent), so on
      # aarch64-darwin there is no package to build.
      checks = lib.optionalAttrs pkgs.stdenv.hostPlatform.isLinux {
        nix-import-lint =
          pkgs.runCommandNoCC "nix-import-lint-check"
            {
              nativeBuildInputs = [ self'.packages.nix-import-lint ];
            }
            ''
              nix-import-lint -root ${root}
              touch $out
            '';
      };
    };
}
