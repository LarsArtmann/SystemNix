# Knowledge Graph — static web view of github:LarsArtmann/knowledge-graph,
# built from the locked flake rev for services.knowledge-graph (served by
# Caddy file_server at knowledge.<domain>; runbook
# docs/services/knowledge-graph.md).
#
# Build = two stages, both hermetic:
#   1. dotgen (the flake's own Go package) renders the graph artifact
#      `artifacts/knowledge-graph.json` from the committed JSON-LD corpus
#      (ADR-0006 upstream: one Go pipeline feeds every surface).
#   2. Observable Framework (`bun run build`) renders the three pages that
#      read that artifact into `observable/dist`.
#
# bun node_modules come from a fixed-output derivation (tar of node_modules,
# the geometrikks.nix shape: `--ignore-scripts`, store refs scrubbed). Bun's
# version is SystemNix's nixpkgs one, so a bun bump can re-hash the FOD:
# refresh `bunDepsHash` via the got-hash loop. A source or lockfile change
# floats the flake input and rebuilds without touching any hash.
{
  pkgs,
  src,
  dotgen,
  bunDepsHash ? "sha256-+CWtLQvnoPvUcBiBegEC6qejX2ZXt13hTjV4x3rjKn4=",
}:
let
  bunDeps = pkgs.stdenv.mkDerivation {
    name = "knowledge-graph-observable-bun-deps";
    dontUnpack = true;
    nativeBuildInputs = [ pkgs.bun ];

    buildPhase = ''
      runHook preBuild
      export HOME="$TMPDIR"
      export XDG_CACHE_HOME="$TMPDIR/cache"
      export BUN_INSTALL_CACHE_DIR="$TMPDIR/bun-cache"
      cp "${src}/observable/package.json" "${src}/observable/bun.lock" ./
      bun install --frozen-lockfile --ignore-scripts
      runHook postBuild
    '';

    installPhase = ''
      runHook preInstall
      # A fixed-output derivation must not reference store paths: bun
      # rewrites `#!/usr/bin/env X` shebangs of package scripts to the
      # sandbox-resolved interpreter, and some packages ship repo lock
      # files with store pins (geometrikks.nix class).
      find node_modules -name flake.lock -delete
      find node_modules -type f -exec sh -c '
        for f do
          case "$(head -c 2 "$f" | tr -d "\0" 2>/dev/null)" in
            "#!") ;;
            *) continue ;;
          esac
          first=$(sed -n "1p" "$f" 2>/dev/null) || continue
          case "$first" in
            "#!/nix/store/"*/bin/sh) repl="#!/usr/bin/env sh" ;;
            "#!/nix/store/"*/bin/bash) repl="#!/usr/bin/env bash" ;;
            "#!/nix/store/"*/bin/node) repl="#!/usr/bin/env node" ;;
            *) continue ;;
          esac
          printf "%s\n" "$repl" > "$f.tmp" && tail -n +2 "$f" >> "$f.tmp" && mv "$f.tmp" "$f"
        done
      ' sh {} +
      # rc 0 = refs remain (fail), 1 = clean, >1 = grep itself broken.
      set +e
      grep -a -r -q "/nix/store" node_modules 2>/dev/null
      grc=$?
      set -e
      case "$grc" in
        1) : ;;
        *)
          echo "knowledge-graph-observable-bun-deps: /nix/store references remain after scrub (grep rc=$grc):" >&2
          grep -a -r -l "/nix/store" node_modules 2>/dev/null | head -5 >&2
          exit 1
          ;;
      esac
      cp -r node_modules "$out.tmp-tree"
      tar --sort=name --mtime='@0' --owner=0 --group=0 --numeric-owner \
        -cf "$out" -C "$out.tmp-tree" .
      rm -rf "$out.tmp-tree"
      runHook postInstall
    '';

    outputHashMode = "recursive";
    outputHashAlgo = "sha256";
    outputHash = bunDepsHash;
  };
in
pkgs.stdenv.mkDerivation {
  name = "knowledge-graph-site";
  inherit src;

  nativeBuildInputs = [
    pkgs.bun
    pkgs.nodejs
    dotgen
  ];

  buildPhase = ''
    runHook preBuild
    export HOME="$TMPDIR"
    export XDG_CACHE_HOME="$TMPDIR/cache"
    export BUN_INSTALL_CACHE_DIR="$TMPDIR/bun-cache"

    # dotgen scans the CWD-relative corpus directories and rejects an empty
    # graph, so a broken source fails here instead of shipping an empty site.
    dotgen -format dot

    cd observable
    tar -xf ${bunDeps}
    # The Framework CLI directly: `bun run build` does not put the tarball's
    # node_modules/.bin on PATH inside the sandbox.
    bun ./node_modules/@observablehq/framework/dist/bin/observable.js build
    runHook postBuild
  '';

  installPhase = ''
    runHook preInstall
    mkdir -p "$out"
    cp -r dist/. "$out/"
    runHook postInstall
  '';

  # The pages are pre-rendered HTML plus hashed JS/data assets: nothing to
  # strip, and patching would break Framework's content-hashed filenames.
  dontFixup = true;

  meta = {
    description = "Knowledge Graph static web view (Observable Framework build of the dotgen artifact)";
    platforms = pkgs.lib.platforms.linux;
  };
}
