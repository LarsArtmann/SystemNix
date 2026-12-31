# Consumer shim for github:LarsArtmann/index at locked rev 91a3026.
#
# Both upstream flake.nix and the templ CLI it overlays carry
# sha256-AAAA... placeholders for the templ source hash, templ vendorHash and
# indexer vendorHash. The shim builds templ 0.3.1118 from the go.mod version
# with first-hand probed hashes and swaps it into the indexer package's
# nativeBuildInputs, so both the service module and the Home Manager
# docs-archive-stats package share one derivation. Drop when upstream fixes
# the locked revision and the input floats past it.
{ inputs, pkgs }:
let
  system = pkgs.stdenv.hostPlatform.system;
  templCli = pkgs.templ.overrideAttrs (_old: rec {
    version = "0.3.1118";
    src = pkgs.fetchFromGitHub {
      owner = "a-h";
      repo = "templ";
      rev = "v${version}";
      hash = "sha256-4ARBfwLD37FSCC3pgYWomsXRThl8NkHLte8awD0/Ddo=";
    };
    vendorHash = "sha256-SI3Y7eqw+sLvBmRi7r4Oc30ovIKvFRGxdXF8fyKog9g=";
  });
  shim =
    attr:
    let
      base = inputs.index.packages.${system}.${attr};
    in
    base.overrideAttrs {
      nativeBuildInputs = builtins.map (p: if (p.pname or "") == "templ" then templCli else p) (
        base.nativeBuildInputs or [ ]
      );
      vendorHash = "sha256-QQ1l/1EWodaz7ZeimEXrzlscBE4Va8NIn/tA0PhvCl0=";
    };
in
{
  default = shim "default";
  indexer-web = shim "indexer-web";
}
