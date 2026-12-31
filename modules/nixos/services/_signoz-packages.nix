# SigNoz package derivations: signoz, otel-collector, schema-migrator
# Extracted from signoz.nix to keep the module focused on service configuration.
{
  inputs,
  lib,
}:
let
  inherit ((import ../../../lib/default.nix lib)) ports;
  version = inputs.signoz-src.shortRev or "latest";
  collectorVersion = inputs.signoz-collector-src.shortRev or "latest";
in
pkgs:
let
  src = inputs.signoz-src;
  collectorSrc = inputs.signoz-collector-src;

  # go_1_25 was removed from nixpkgs (EOL 2026-09). Until 2026-12-01 the
  # pinned collector revs needed a source patch: their transitive
  # bytedance/sonic v1.14.x does not compile on Go >= 1.26 (undefined
  # GoMapIterator; sonic added Go 1.26 support in v1.15.0). The pinned rev
  # 850fd2d carries sonic v1.15.5 and loader v0.5.3 on its own (go 1.27.0
  # in its go.mod), so the collector needs no patch any more; the old patch
  # stopped applying on 2026-12-01 and failed the toplevel in patchPhase.
  # Re-add one (regenerated against the new rev, never hand-edited) only
  # if a future pin carries a sonic older than v1.15.0 again.
  collectorSrcPatched = collectorSrc;
  # Sonic patch RETIRED 2026-12-22: rev b578dad carries sonic v1.15.5 and
  # loader v0.5.3 on its own (like the collector since 850fd2d), so the
  # Go-1.26 patch stopped applying in patchPhase (go.sum context moved) and
  # its LIFT condition (sonic >= 1.15 upstream) fired. Re-add one
  # (regenerated against the new rev, never hand-edited) only if a future
  # pin carries a sonic older than v1.15.0 again.
  srcPatched = src;

  # The main source bumped to go 1.27.0 at b578dad (the collector's
  # 850fd2d did the same on 2026-12-01): the Go-1.26 toolchain stops in
  # configurePhase (GOTOOLCHAIN=local), so both builders ride go_1_27.
  buildGoModule = pkgs.buildGoModule.override { go = pkgs.go_1_27; };
  collectorBuildGoModule = pkgs.buildGoModule.override { go = pkgs.go_1_27; };

  # SigNoz frontend: pnpm 10 workspace (engines pin ">=10 <11"), rolldown-vite
  # (npm-aliased as "vite"), built to a static dist served by the Go binary
  # via web.directory (default /etc/signoz/web) when web.enabled=true.
  # postinstall (ignored under --ignore-scripts) generates
  # i18n-translations-hash.json, which src/ReactI18 imports — run it manually.
  frontend = pkgs.stdenv.mkDerivation (finalAttrs: {
    pname = "signoz-frontend";
    inherit version;
    inherit src;
    sourceRoot = "source/frontend";

    pnpmDeps = pkgs.fetchPnpmDeps {
      inherit (finalAttrs) src sourceRoot pname;
      pnpm = pkgs.pnpm_10;
      fetcherVersion = 3;
      # STAMPED 2026-11-18: the signoz-src float to b106d86 changed the
      # frontend lockfile (adds moment@2.31.0 — the old hash died
      # ERR_PNPM_NO_OFFLINE_TARBALL in the 12:1x keep-going enumeration).
      # Probe-then-stamp per the fetchPnpmDeps failure recipe: hash ""
      # build at xiwhlhap…-signoz-frontend-pnpm-deps got KWzSc1U4
      # (first-hand, ~/.cache/toplevel-fix-20261118/signoz-pnpm-probe.log).
      # npm tarballs are immutable, so unlike the private-Go FODs this
      # stamp is deterministic — no flap risk.
      # RE-STALE 2026-11-24 nixpkgs-root float wave: spec KWzSc1U4, got
      # rYGPHPNb (first-hand keep-going,
      # ~/.cache/gtd-pipeline/toplevel-build3.log).
      # RE-STALE 2026-11-27 lock wave to b1f271a: spec rYGPHPNb, got VA/pHhxy
      # — the frontend lockfile gained @signozhq/ui 0.4.1-rc.2
      # (ERR_PNPM_NO_OFFLINE_TARBALL), first-hand empty-hash probe.
      # RE-STALE 2026-12-18 float wave to f23dbf1: spec zGcqSi8Z, got tjNpROuV
      # — the frontend lockfile gained @signozhq/noz-client 1.15.0
      # (ERR_PNPM_NO_OFFLINE_TARBALL), first-hand empty-hash probe
      # (~/.cache/signoz-pnpm-probe-2026-12-18.log, 2h42m keep-going run).
      # RE-STALE 2026-12-22 lock wave to afb7844: spec tjNpROuV, got 7kVGW9FQ
      # (first-hand keep-going pre-build, ~/.cache/deploy-2026-12-22/m-build.err).
      # RE-STALE 2026-12-31 lock wave to 73076e3: spec 7kVGW9FQ, got 3IYV/t/n
      # — the frontend lockfile gained @signozhq/noz-client 1.17.0
      # (ERR_PNPM_NO_OFFLINE_TARBALL), first-hand empty-hash probe
      # (~/.cache/signoz-pnpm-probe-20261231.log).
      hash = "sha256-3IYV/t/ntbiFknXgRiZXCv3Oki8+yNOPsyWGuzgD3gc=";
    };

    nativeBuildInputs = [
      pkgs.nodejs_22
      pkgs.pnpm_10
      pkgs.pnpmConfigHook
      pkgs.autoPatchelfHook
    ];

    # Native napi addons (rolldown, sharp, lightningcss, esbuild) need libstdc++.
    buildInputs = [ pkgs.stdenv.cc.cc.lib ];

    preBuild = ''
      export LD_LIBRARY_PATH="${
        pkgs.lib.makeLibraryPath [ pkgs.stdenv.cc.cc.lib ]
      }''${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"
      node ./i18-generate-hash.cjs
    '';

    buildPhase = ''
      runHook preBuild
      CI=1 NODE_OPTIONS=--max-old-space-size=8192 pnpm run build
      runHook postBuild
    '';

    installPhase = ''
      runHook preInstall
      mkdir -p $out/share/signoz
      cp -r build $out/share/signoz/web
      runHook postInstall
    '';

    meta = {
      description = "SigNoz frontend (community edition)";
      homepage = "https://signoz.io";
      license = lib.licenses.asl20;
      platforms = lib.platforms.linux;
    };
  });

  # RE-PINNED 2026-10-07 wave (first-hand keep-going enumeration, got
  # R0nm9HFa… at locked signoz-otel-collector rev e0c4766,
  # /tmp/toplevel-fix-20261007.log) — the signoz-* sources ride ?ref=main
  # and the lock wave re-vendored both module graphs.
  # RE-STALE 2026-11-27 lock wave to rev 92583fe: spec R0nm9HFa, got
  # 7hR35BnA — the regenerated sonic-go126 patch (go.sum context moved)
  # plus the moved graph, first-hand `nix build .#signoz-otel-collector`.
  collectorVendorHash = "sha256-FRriIf87Y7TL5HQANqoCr5IPobZaPN9Ut4QoCSrkiLc=";

  # The standalone signoz-schema-migrator binary is GONE upstream (rev
  # 92583fe): cmd/signozschemamigrator is a library package now and the
  # migrations run through `signoz-otel-collector migrate …` (which is what
  # the signoz-collector preStart already invokes). Do not resurrect a
  # subPackages entry for it — `no Go files in …/cmd/signozschemamigrator`
  # failed the 2026-11-27 deploy wave.
  otelCollector = collectorBuildGoModule {
    pname = "signoz-otel-collector";
    version = collectorVersion;
    src = collectorSrcPatched;
    vendorHash = collectorVendorHash;
    subPackages = [ "cmd/signozotelcollector" ];
    proxyVendor = true;
    ldflags = [
      "-s"
      "-w"
    ];
    postInstall = "mv $out/bin/signozotelcollector $out/bin/signoz-otel-collector";
    meta.mainProgram = "signoz-otel-collector";
  };

  signoz = buildGoModule {
    pname = "signoz";
    inherit version;
    src = srcPatched;
    # RE-PINNED 2026-10-07 wave (got 4SEPk/O9… at locked signoz rev
    # bb62c9c; same enumeration as collectorVendorHash above).
    # RE-STALE 2026-11-12 cache-eviction re-enumeration: at 88e9ad7 spec
    # 4SEPk/O9, got GBAtMNzj (cqrs-shim-toplevel-proof.log).
    # RE-STALE 2026-11-12 daemon float: at d00471c spec GBAtMNzj, got
    # 5o/Yfxo3 (toplevel-proof-20261112-drop.log). Tree-side hash —
    # SigNoz is not ours; this file is the fix locus.
    # RE-STALE 2026-11-14 (rev-independent class): at d038407 spec
    # 5o/Yfxo3, got 7NLbdQuy; IDENTICAL got at ca7daf8 too — the FOD
    # re-resolves dep content from the module proxy, so it can go stale
    # WITHOUT a rev move (keepgoing-pre.log + audiblesync triage 08-43).
    # RE-STALE 2026-11-24 nixpkgs-root float wave: spec 7NLbdQuy, got
    # wHHylQe3 (first-hand keep-going, toplevel-build3.log).
    # RE-STALE 2026-12-22 b578dad float (sonic patch retired, go 1.27):
    # spec XaC3OHUk, got vglYw+8T (first-hand realise,
    # sib-signoz-realise.log).
    vendorHash = "sha256-rZqK8aUTfR0zEWIJCa/hIkLSYX+Ift3E5/0UEhOgbnc=";
    subPackages = [ "cmd/community" ];
    proxyVendor = true;
    tags = [ "timetzdata" ];

    ldflags = [
      "-s"
      "-w"
      "-X github.com/SigNoz/signoz/pkg/version.version=${version}"
      "-X github.com/SigNoz/signoz/pkg/version.variant=community"
      "-X github.com/SigNoz/signoz/pkg/version.hash=nix"
      "-X github.com/SigNoz/signoz/pkg/version.time=1970-01-01T00:00:00Z"
      "-X github.com/SigNoz/signoz/pkg/version.branch=nix"
      "-X github.com/SigNoz/signoz/pkg/query-service/constants.HTTPHostPort=0.0.0.0:${toString ports.signoz}"
    ];

    postInstall = ''
      mv $out/bin/community $out/bin/signoz
      mkdir -p $out/share/signoz
      cp -r $src/conf $out/share/signoz/ 2>/dev/null || true
      cp -r $src/templates $out/share/signoz/ 2>/dev/null || true
    '';

    meta = with lib; {
      description = "SigNoz observability platform (community edition)";
      homepage = "https://signoz.io";
      license = licenses.asl20;
      platforms = platforms.linux;
      mainProgram = "signoz";
    };
  };
in
{
  inherit
    signoz
    frontend
    otelCollector
    ;
}
