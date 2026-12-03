# Knowledge Graph — static web view of github:LarsArtmann/knowledge-graph,
# built from the locked flake rev for services.knowledge-graph (served by
# Caddy file_server at knowledge.<domain>; runbook
# docs/services/knowledge-graph.md).
#
# Build = one Go stage and one Observable Framework stage:
#   1. dotgen (the flake's own Go package) renders the graph artifact
#      `artifacts/knowledge-graph.json` from the committed JSON-LD corpus
#      (ADR-0006 upstream: one Go pipeline feeds every surface).
#   2. Observable Framework (`bun run build`) renders the three pages that
#      read that artifact into `observable/dist`.
#
# Framework resolves the pages' bare imports (d3, htl, ...) and its
# `npm:`/`pnpm:` imports against the npm registry on FLOATING version ranges
# (`npm:htl@latest`), outside node_modules. A site build that goes to the
# registry is neither hermetic nor reproducible (four builds, four hashes;
# and it dies with EAI_AGAIN whenever this host's resolver hiccups). So the
# network touch is isolated in two fixed-output derivations and the site
# itself builds OFFLINE in the sandbox:
#
#   bunDeps          node_modules from observable/bun.lock (frozen), tarred
#   frameworkCache   Framework's resolved-import cache, produced by one
#                    networked `observable build` whose only kept output is
#                    `src/.observablehq/cache`
#   site             sandboxed: both caches in, no network, deterministic
#
# A source change floats the flake input and rebuilds the site without
# touching a hash. A bun bump, an upstream lockfile change, a new release of
# a registry-resolved package, or a new import in the pages re-hashes one of
# the two caches (got-hash loop).
{
  pkgs,
  src,
  dotgen,
  bunDepsHash ? "sha256-+CWtLQvnoPvUcBiBegEC6qejX2ZXt13hTjV4x3rjKn4=",
  frameworkCacheHash ? "sha256-AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA=",
}:
let
  inherit (pkgs) lib;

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

  # Everything a Framework run needs before `bun run build`: the graph
  # artifact, node_modules, a CA store for Node, telemetry off.
  prepareFramework = ''
    export HOME="$TMPDIR"
    export XDG_CACHE_HOME="$TMPDIR/cache"
    export BUN_INSTALL_CACHE_DIR="$TMPDIR/bun-cache"
    export NODE_EXTRA_CA_CERTS="${pkgs.cacert}/etc/ssl/certs/ca-bundle.crt"
    export OBSERVABLE_TELEMETRY_DISABLE="true"

    # dotgen scans the CWD-relative corpus directories and rejects an empty
    # graph, so a broken source fails here instead of shipping an empty site.
    dotgen -format dot

    cd observable
    mkdir node_modules
    tar -xf "${bunDeps}" -C node_modules
    chmod -R u+w ./node_modules
    # The sandbox has no /usr/bin/env: point package bins at the store node.
    patchShebangs node_modules
  '';

  frameworkCache = pkgs.stdenv.mkDerivation {
    name = "knowledge-graph-framework-cache";
    inherit src;
    nativeBuildInputs = [
      pkgs.bun
      pkgs.nodejs
      dotgen
    ];

    buildPhase = ''
      runHook preBuild
    ''
    + prepareFramework
    + ''
      bun run build
      runHook postBuild
    '';

    installPhase = ''
      runHook preInstall
      # Keep ONLY Framework's resolved-import cache; the rendered dist is
      # thrown away (it is the site derivation's output).
      test -d src/.observablehq/cache
      tar --sort=name --mtime='@0' --owner=0 --group=0 --numeric-owner \
        -cf "$out" -C src/.observablehq/cache .
      runHook postInstall
    '';

    outputHashMode = "recursive";
    outputHashAlgo = "sha256";
    outputHash = frameworkCacheHash;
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
  ''
  + prepareFramework
  + ''
    # Pre-resolved imports: with the cache in place Framework does not
    # contact the registry, so this stage is offline. A new import that is
    # not in the cache fails here (fetch failed) instead of floating the
    # build; fix = refresh frameworkCacheHash.
    mkdir -p src/.observablehq/cache
    tar -xf "${frameworkCache}" -C src/.observablehq/cache
    chmod -R u+w src/.observablehq/cache
    bun run build
    runHook postBuild
  '';

  installPhase = ''
    runHook preInstall
    mkdir -p "$out"
    cp -r dist/. "$out/"
    runHook postInstall
  '';

  # The pages are pre-rendered HTML plus content-hashed JS/data assets:
  # nothing to strip, and patching would fight Framework's hashed filenames.
  dontFixup = true;

  passthru = {
    inherit bunDeps frameworkCache;
  };

  meta = {
    description = "Knowledge Graph static web view (Observable Framework build of the dotgen artifact)";
    platforms = lib.platforms.linux;
  };
}
