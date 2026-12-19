{
  pkgs,
  lib,
  uv2nix,
  pyproject-nix,
  pyproject-build-systems,
}:
# GeoMetrikks — access-log geo analytics (github:GilbN/geometrikks), packaged
# from source for services.geometrikks (native Nix replacement of the former
# mkDockerService deployment; see docs/planning/2026-09-29_*GEOMETRIKKS*).
#
# Layout mirrors the upstream Dockerfile's runtime image EXACTLY (that is the
# only proven-good non-source layout):
#   - Python app installed into a uv2nix virtualenv built from uv.lock
#     (wheel-preferred: cryptography/pydantic-core/granian/asyncpg ship
#     manylinux wheels — no native toolchain dance)
#   - $out/share/geometrikks/public/     <- vite build + source-root index.html
#   $out/share/geometrikks/migrations/ + alembic.ini  <- runtime-CWD copies
#   - $out/bin/geometrikks-server / -cli <- litestar CLI wrappers
#
# At runtime the module copies public/, migrations/ and alembic.ini into the
# writable StateDirectory (the app writes .litestar.json + logs there; alembic
# resolves `migrations/` relative to CWD).
#
# UPDATES: bump `version`, refresh the three hashes (src, bunDeps) via the
# got-hash loop, and check upstream CHANGELOG for migration notes.
let
  version = "0.19.0";

  src = pkgs.fetchFromGitHub {
    owner = "GilbN";
    repo = "geometrikks";
    rev = "v${version}";
    hash = "sha256-9aeOeALvSd4kUWM+E+g8yrIY9BkFvkfuHSglfxjJfFo=";
  };

  # Source for the PYTHON venv only: the readability patch (see the file's
  # header) makes the access-log file listing capability-aware. The bun
  # FODs keep the pristine src — the patch touches no file they consume,
  # and their fixed-output hashes must stay tied to the upstream tarball.
  patchedSrc = pkgs.applyPatches {
    name = "geometrikks-${version}-src";
    inherit src;
    patches = [ ./geometrikks-logfile-readability.patch ];
  };

  # ---- Python: uv2nix virtualenv from uv.lock ----
  # The workspaceRoot MUST be the full patchedSrc, not a metadata-only
  # dir: uv2nix derives the workspace member's WHEEL BUILD source from
  # workspaceRoot, so a pyproject.toml+uv.lock dir alone makes
  # hatchling build an empty project (proven live 2026-12-19: the
  # geometrikks-0.19.0 build died in build_wheel under
  # /build/geometrikks-metadata). The eval-time read of those two files
  # from the patched FOD is import-from-derivation; Hydra's evaluator
  # carries allow_import_from_derivation = true for exactly this class
  # (modules/nixos/services/hydra.nix evaluatorSettings, the monitor365
  # prepared-source is the structural sibling). If IFD is ever revoked
  # again, vendor the two files in-tree AND redirect the member build
  # with `geometrikks.overrideAttrs (old: { src = patchedSrc; })`.
  workspace = uv2nix.lib.workspace.loadWorkspace {
    workspaceRoot = patchedSrc;
  };

  overlay = workspace.mkPyprojectOverlay {
    sourcePreference = "wheel";
  };

  # Legacy sdists that use setuptools' legacy backend without declaring it
  # (uv2nix docs "patching deps" pattern: resolveBuildSystem injection).
  pyprojectOverrides = final: prev: {
    geohash2 = prev.geohash2.overrideAttrs (old: {
      nativeBuildInputs =
        (old.nativeBuildInputs or [ ]) ++ final.resolveBuildSystem { setuptools = [ ]; };
    });
    ipy = prev.ipy.overrideAttrs (old: {
      nativeBuildInputs =
        (old.nativeBuildInputs or [ ]) ++ final.resolveBuildSystem { setuptools = [ ]; };
    });
  };

  python = pkgs.python313;

  pythonSet =
    (pkgs.callPackage pyproject-nix.build.packages {
      inherit python;
    }).overrideScope
      (
        lib.composeManyExtensions [
          pyproject-build-systems.overlays.wheel
          overlay
          pyprojectOverrides
        ]
      );

  venv = pythonSet.mkVirtualEnv "geometrikks-${version}-env" workspace.deps.default;

  # ---- bun node_modules FOD (tarball output) ----
  # nixpkgs has no buildBunPackage/fetchBunDeps (verified 2026-09-29), so this
  # is the hand-rolled equivalent of qmd-upstream's bun FOD. --ignore-scripts:
  # every platform binary (esbuild/rolldown/oxide) ships as a prebuilt
  # optionalDependency; postinstalls are unnecessary for `bun run build` and a
  # sandbox hazard.
  #
  # Output is a DETERMINISTIC TAR of node_modules, not a directory: a FOD must
  # not reference store paths, and bun's install rewrites `#!/usr/bin/env X`
  # shebangs to sandbox-resolved store interpreter paths (playwright-core .sh
  # class) while some packages even ship flake.lock files with store pins —
  # both are scrubbed below and the single-file output makes the byte surface
  # exactly what the reference scanner sees.
  bunDeps = pkgs.stdenv.mkDerivation {
    name = "geometrikks-${version}-bun-deps";
    dontUnpack = true;
    nativeBuildInputs = [ pkgs.bun ];

    buildPhase = ''
      runHook preBuild
      export HOME="$TMPDIR"
      export XDG_CACHE_HOME="$TMPDIR/cache"
      export BUN_INSTALL_CACHE_DIR="$TMPDIR/bun-cache"
      cp "${src}/package.json" "${src}/bun.lock" ./
      bun install --frozen-lockfile --ignore-scripts
      runHook postBuild
    '';

    installPhase = ''
      runHook preInstall
      # A fixed-output derivation must not reference store paths. Two classes
      # leak them into a bun-installed node_modules:
      # 1) transitive packages shipping repo flake.lock files with /nix/store
      #    source pins (lodash et al.) — inert for the build, delete them
      # 2) bun rewrites `#!/usr/bin/env X` shebangs of package scripts to the
      #    sandbox-resolved interpreter store path (playwright-core .sh class)
      #    — restore portable env shebangs
      find node_modules -name flake.lock -delete
      # POSIX-portable (phase shells are NOT guaranteed bash — `read -d`
      # broke here first): find -exec sh -c batches the files as args. The
      # head|tr binary guard keeps `$(...)` free of null bytes (dash prints
      # a warning per polluted substitution otherwise).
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
      # Self-test: rc 0 = refs remain (fail), 1 = clean, >1 = grep itself
      # broken — treat as dirty so the FOD can never lie green.
      set +e
      grep -a -r -q "/nix/store" node_modules 2>/dev/null
      grc=$?
      set -e
      case "$grc" in
        0)
          echo "geometrikks-bun-deps: /nix/store references remain after scrub:" >&2
          grep -a -r -l "/nix/store" node_modules 2>/dev/null | head -5 >&2
          exit 1
          ;;
        1) : ;;
        *)
          echo "geometrikks-bun-deps: self-test grep failed rc=$grc (treated as dirty)" >&2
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
    outputHash = "sha256-/BRyoHCvEORS6jNhlHXuyNFV33lVJeQarN7wTQxcvso=";
  };

  # ---- vite frontend build (upstream Dockerfile frontend-builder stage) ----
  frontend = pkgs.stdenv.mkDerivation {
    name = "geometrikks-${version}-frontend";
    dontUnpack = true;
    nativeBuildInputs = [
      pkgs.bun
      pkgs.nodejs # patchShebangs target for #!/usr/bin/env node bins
    ];

    buildPhase = ''
      runHook preBuild
      export HOME="$TMPDIR"
      export XDG_CACHE_HOME="$TMPDIR/cache"
      export BUN_INSTALL_CACHE_DIR="$TMPDIR/bun-cache"
      cp -r "${src}/resources" ./resources
      cp "${src}/package.json" "${src}/bun.lock" "${src}/vite.config.ts" "${src}/tsconfig.json" "${src}/components.json" "${src}/index.html" ./
      mkdir node_modules
      tar -xf "${bunDeps}" -C node_modules
      chmod -R u+w ./node_modules ./resources
      # The sandbox has no /usr/bin/env — rewrite the env-shebangs of package
      # bins (vite, tsc, ...) to the store node interpreter.
      patchShebangs node_modules
      bun run build
      runHook postBuild
    '';

    installPhase = ''
      runHook preInstall
      # Upstream ships the source-root index.html (the SPA shell served at /)
      # as public/index.html — replicate that.
      cp index.html public/index.html
      cp -r public "$out"
      runHook postInstall
    '';
  };
  # ---- wrappers ----
  serverWrapper = pkgs.writeShellScriptBin "geometrikks-server" ''
    exec ${venv}/bin/litestar --app geometrikks.server.core:create_app run \
      --host "''${GEOMETRIKKS_HOST:-127.0.0.1}" \
      --port "''${GEOMETRIKKS_PORT:-8102}" \
      --workers 1 --no-subprocess --workers-kill-timeout 15
  '';

  cliWrapper = pkgs.writeShellScriptBin "geometrikks-cli" ''
    exec ${venv}/bin/litestar --app geometrikks.server.core:create_app "$@"
  '';
in
pkgs.stdenv.mkDerivation {
  pname = "geometrikks";
  inherit version;
  dontUnpack = true;
  dontBuild = true;

  installPhase = ''
    runHook preInstall
    mkdir -p "$out/share/geometrikks" "$out/bin"

    cp -r "${frontend}" "$out/share/geometrikks/public"
    cp -r "${src}/migrations" "$out/share/geometrikks/migrations"
    cp "${src}/alembic.ini" "$out/share/geometrikks/alembic.ini"

    cp "${serverWrapper}/bin/geometrikks-server" "$out/bin/geometrikks-server"
    cp "${cliWrapper}/bin/geometrikks-cli" "$out/bin/geometrikks-cli"

    # Self-test: the readability patch (geometrikks-logfile-readability.patch)
    # must be present in the built venv. A version bump that silently drops it
    # would regress the UI's tailed-access-log list to all-"missing" again.
    # -R (not -r): mkVirtualEnv links parts of site-packages, so recursive
    # search must dereference symlinks to reach the installed module.
    if ! grep -Rq "readable = _is_readable(path)" "${venv}/lib/"; then
      echo "geometrikks: logfile-readability patch missing from the venv" >&2
      exit 1
    fi
    runHook postInstall
  '';

  passthru = {
    inherit venv frontend bunDeps;
  };

  meta = with lib; {
    description = "GeoMetrikks — reverse-proxy access-log geo analytics";
    homepage = "https://github.com/GilbN/geometrikks";
    license = licenses.unfree; # upstream carries no license file at v0.19.0
    mainProgram = "geometrikks-server";
    platforms = platforms.linux;
  };
}
