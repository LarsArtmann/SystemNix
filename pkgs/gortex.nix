{
  lib,
  stdenvNoCC,
  fetchurl,
}:
# Gortex (zzet/gortex): code-intelligence engine. It indexes repositories into
# a queryable knowledge graph (tree-sitter AST, call graph, impact/blast
# radius) and serves it to the CLI and to MCP clients from ONE per-user daemon.
#
# PACKAGED AS THE UPSTREAM RELEASE BINARY, not a source build: the tarball is
# the artifact `gortex install` downloads, a static ELF with no interpreter
# and no dynamic section (readelf on v0.64.11), so it runs on NixOS unpatched.
# A source build would need Go 1.27 and a C toolchain to produce the same
# bytes. The release carries a Sigstore-signed checksums.txt (SLSA 3).
#
# NEVER run `gortex install` or `gortex init` on this host: both write
# commands, skills, hooks and AGENTS.md edits into ~/.claude and the repo.
# The Crush MCP is declared per project (.crushrc: `gortex mcp`).
#
# State is per user, never in the repo: tracked repositories in
# ~/.gortex/config.yaml, the graph in ~/.gortex/store/store.sqlite, side
# stores in ~/.gortex/cache/. `gortex mcp` (and the CLI) auto-start the
# daemon; `gortex daemon stop` stops it.
#
# Bump protocol: change `version`, set `hash` to the digest GitHub prints for
# the new `gortex_linux_amd64.tar.gz` asset, then re-verify `gortex version`
# and one MCP `initialize` handshake over `gortex mcp` (the build asserts
# the version itself; a dynamically linked release fails the sandbox run).
stdenvNoCC.mkDerivation (finalAttrs: {
  pname = "gortex";
  version = "0.64.11";

  src = fetchurl {
    url = "https://github.com/zzet/gortex/releases/download/v${finalAttrs.version}/gortex_linux_amd64.tar.gz";
    hash = "sha256-3BNyVNgfodymo9tCOfLTwEXbvKZrCweHC05RLSVqK8c=";
  };

  # The tarball is flat (gortex, LICENSE.md, README.md at its root).
  sourceRoot = ".";
  dontConfigure = true;
  dontBuild = true;
  dontStrip = true;

  installPhase = ''
    runHook preInstall

    install -Dm755 gortex $out/bin/gortex
    install -Dm644 LICENSE.md $out/share/licenses/gortex/LICENSE.md

    # Runs the pinned binary inside the sandbox. Proves it is the claimed
    # version, and that it still executes with no loader or libraries.
    version_output=$($out/bin/gortex version)
    [[ "$version_output" == "gortex v${finalAttrs.version}"* ]] || {
      echo "gortex: unexpected version output: $version_output" >&2
      exit 1
    }

    runHook postInstall
  '';

  meta = {
    description = "Code-intelligence engine with a queryable knowledge graph and an MCP server";
    homepage = "https://github.com/zzet/gortex";
    license = lib.licenses.asl20;
    platforms = [ "x86_64-linux" ];
    mainProgram = "gortex";
  };
})
