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
# The site itself builds OFFLINE in the sandbox, so every registry contact
# sits in a fixed-output derivation or does not happen at all. Observable
# Framework resolves a library from `node_modules` when the project declares
# it (pinned by `observable/bun.lock`) and otherwise from the npm registry
# on a FLOATING range (`latest`, or the newest match of a `^` range): neither
# hermetic nor reproducible (four builds, four hashes; and it dies whenever
# this host's resolver hiccups). Which shape applies is read from upstream:
#
#   importsDeclared   upstream's lockfile lists the libraries the pages
#                     import as direct dependencies and the pages import them
#                     explicitly (first done in knowledge-graph 57d86f1):
#   bunDeps           node_modules from observable/bun.lock (frozen), tarred;
#                     the ONE fixed-output derivation
#   site              sandboxed: node_modules in, Framework's own version
#                     directories seeded (frameworkRegistryLibraries), no
#                     network, and no `_npm` directory in the output
#
#   before that       the pages used `d3`, `Plot` and `html` undeclared:
#   frameworkCache    Framework's resolved-import cache, produced by one
#                     networked `observable build` whose only kept output is
#                     `src/.observablehq/cache`
#   site              sandboxed: both caches in, no network
#                     (delete this branch once the lock floats past 57d86f1)
#
# A source change floats the flake input and rebuilds the site without
# touching a hash. A bun bump or an upstream lockfile change re-hashes
# `bunDeps` (got-hash loop); in the undeclared shape a new release of a
# registry-resolved package or a new import in the pages re-hashes
# `frameworkCache` too.
{
  pkgs,
  src,
  dotgen,
  bunDepsHash ? "sha256-+CWtLQvnoPvUcBiBegEC6qejX2ZXt13hTjV4x3rjKn4=",
  frameworkCacheHash ? "sha256-oL5qZLaQDBTukpr+8C5mPF3TBAMzCPL1nAczIJvh09g=",
}:
let
  inherit (pkgs) lib;

  # Everything before the lockfile's package table is the workspace block:
  # the project's own dependencies, as `bun install` records them.
  upstreamLock = builtins.readFile (src + "/observable/bun.lock");
  workspaceBlock = builtins.head (lib.strings.split ''"packages": *'' upstreamLock);
  declaredByUpstream = name: lib.hasInfix ''"${name}": "^'' workspaceBlock;
  importsDeclared = builtins.all declaredByUpstream [
    "@observablehq/plot"
    "d3"
    "htl"
  ];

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

  # Framework's own client bundle imports its optional libraries by bare
  # name and, while rewriting those import paths, asks the registry for the
  # `latest` version of each unless its cache directory already holds a
  # directory of that name (resolveNpmVersion in @observablehq/framework
  # 1.13.4). The pages use none of them, so an empty directory per name is
  # all the offline build needs. A package node_modules holds is seeded with
  # that version, so the client bundle and the pages name the same one; each
  # other package takes the version pinned here, the registry's answer on
  # 2026-12-12. A Framework release that resolves a further name fails this
  # build with `fetch failed` at `bundle /_observablehq/client.js`: add it.
  frameworkRegistryVersions = {
    "@observablehq/sample-datasets" = "1.0.1";
    apache-arrow = "21.2.0";
    arquero = "8.0.3";
    echarts = "6.1.0";
    leaflet = "1.9.4";
    lodash = "4.18.1";
    "mapbox-gl" = "3.37.0";
    "parquet-wasm" = "0.9.0";
    react = "19.3.1";
    "react-dom" = "19.3.1";
    "topojson-client" = "3.1.0";
  };

  # One `<name>=<version>` line per library; `-` says node_modules holds it.
  frameworkRegistryLibraries = lib.concatStringsSep "\n" (
    map (name: "${name}=${frameworkRegistryVersions.${name} or "-"}") [
      "@observablehq/plot"
      "@observablehq/sample-datasets"
      "apache-arrow"
      "arquero"
      "d3"
      "d3-dsv"
      "echarts"
      "htl"
      "leaflet"
      "lodash"
      "mapbox-gl"
      "parquet-wasm"
      "react"
      "react-dom"
      "topojson-client"
    ]
  );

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

  seedFrameworkRegistry = ''
    mkdir -p src/.observablehq/cache/_npm
    while IFS='=' read -r name version; do
      [ -n "$name" ] || continue
      if [ "$version" = "-" ]; then
        version=$(node -p 'require(process.argv[1]).version' "$PWD/node_modules/$name/package.json")
      fi
      mkdir -p "src/.observablehq/cache/_npm/$name@$version"
    done <<<"$frameworkRegistryLibraries"
  '';

  unpackFrameworkCache = ''
    # Pre-resolved imports: with the cache in place Framework does not
    # contact the registry, so this stage is offline. A new import that is
    # not in the cache fails here (fetch failed) instead of floating the
    # build; fix = refresh frameworkCacheHash.
    mkdir -p src/.observablehq/cache
    tar -xf "${frameworkCache}" -C src/.observablehq/cache
    chmod -R u+w src/.observablehq/cache
  '';

  # No derivation once upstream declares the page libraries: nothing reads
  # it there, and passthru does not offer it.
  frameworkCache = lib.optionalAttrs (!importsDeclared) (
    pkgs.stdenv.mkDerivation {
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
    }
  );
in
pkgs.stdenv.mkDerivation (
  {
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
    + lib.optionalString importsDeclared seedFrameworkRegistry
    + lib.optionalString (!importsDeclared) unpackFrameworkCache
    + ''
      bun run build
    ''
    + lib.optionalString importsDeclared ''
      # The declared shape's claim: Framework resolved every page import from
      # node_modules, so nothing in the output comes from a registry.
      if [ -e dist/_npm ]; then
        echo "knowledge-graph-site: dist/_npm exists, so the build resolved a module through the npm cache although upstream declares the page libraries:" >&2
        find dist/_npm -maxdepth 2 >&2
        exit 1
      fi
    ''
    + ''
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
      inherit bunDeps importsDeclared;
    }
    // lib.optionalAttrs (!importsDeclared) { inherit frameworkCache; };

    meta = {
      description = "Knowledge Graph static web view (Observable Framework build of the dotgen artifact)";
      platforms = lib.platforms.linux;
    };
  }
  // lib.optionalAttrs importsDeclared {
    # An environment string rather than a heredoc in the builder: the list
    # must not depend on the builder text's indentation. Declared shape only,
    # so the undeclared shape's derivation stays byte-identical to the one
    # built before this shape existed.
    inherit frameworkRegistryLibraries;
  }
)
