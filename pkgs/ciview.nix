# CI View (https://github.com/danielfrg/ciview): a read-only viewer of GitHub Actions and
# Forgejo Actions runs across many repositories. One derivation over two fixed-output steps,
# the same two the Dockerfile of upstream runs: the frontend once with pnpm, the binary with
# cargo, then the layout the binary reads from its working directory
# (ciview, resources/views, public).
#
# It keeps no state: no database, no cache directory, nothing to back up.
# Runbook: docs/services/ciview.md
{
  lib,
  stdenvNoCC,
  rustPlatform,
  fetchFromGitHub,
  fetchPnpmDeps,
  nodejs_26,
  pnpm_10,
  pnpmConfigHook,
  pkg-config,
  aws-lc,
  cacert,
}:
let
  version = "0.1.0-unstable-2026-12-11";
  # The repository is archived and carries no release tag: this is its last commit.
  src = fetchFromGitHub {
    owner = "danielfrg";
    repo = "ciview";
    rev = "cc63323c18ed1f1e8d261316c3bf44a621fa93b8";
    hash = "sha256-zYyK62kaHHdRiHPPY603weB/Ka5XuI5y/SMMCVCD+lI=";
    name = "ciview-${version}-src";
  };
  pnpm = pnpm_10;

  # The Svelte frontend into public/ (a Vite manifest and hashed assets) and the
  # preferences page the build writes into resources/views/.
  web = stdenvNoCC.mkDerivation {
    pname = "ciview-web";
    inherit version src;
    nativeBuildInputs = [
      pnpmConfigHook
      nodejs_26
      pnpm
    ];
    pnpmDeps = fetchPnpmDeps {
      pname = "ciview";
      inherit version src pnpm;
      fetcherVersion = 4;
      hash = "sha256-nt+YsNjzCLojvJky+q71XyLnnZaox4KpTluUlUqu27A=";
    };
    # package.json names pnpm@10.28.0 as its package manager; pnpm would download
    # that exact release at its first command, which the sandbox cannot.
    npm_config_manage_package_manager_versions = "false";
    buildPhase = ''
      runHook preBuild
      export HOME=$TMPDIR
      export XDG_CACHE_HOME=$TMPDIR/cache
      pnpm build
      test -s public/build/manifest.json
      test -s resources/views/preferences.html
      runHook postBuild
    '';
    installPhase = ''
      runHook preInstall
      mkdir -p $out
      cp -r public $out/public
      cp -r resources/views $out/views
      runHook postInstall
    '';
  };
in
rustPlatform.buildRustPackage {
  pname = "ciview";
  inherit version src;

  cargoLock.lockFile = "${src}/Cargo.lock";

  # Forgejo answers 404, not an empty page, to the runs of a repository whose
  # Actions unit is off: every mirror of this instance. Upstream reads that as a
  # failed read and lists each such repository under "Source needs attention"
  # (208 of 214 on the first probe). The patch reads it as an empty history and
  # carries its own test (tests/forgejo_without_actions.rs).
  #
  # Discovery still asked each of those repositories for its workflow
  # directories and its runs on every pass: about 3000 requests to the forge
  # every ten minutes for 487 repositories on the first live day (2026-12-26),
  # which tripped the deploy battery's journal budget for forgejo.service. A
  # listed repository whose Actions unit is off is left out of the inventory
  # now (Forgejo says so in has_actions) and returns at the next discovery
  # once its unit is on; one named in repos stays. Its test is
  # tests/forgejo_discovery_actions_unit.rs.
  patches = [
    ./ciview/forgejo-without-actions.patch
    ./ciview/forgejo-skip-without-actions-unit.patch
  ];

  # rustPlatform exports AWS_LC_SYS_USE_SYSTEM=1 (cargoUseSystemLibs), so the
  # TLS stack (rustls, aws-lc-rs, aws-lc-sys) links the nixpkgs library instead
  # of compiling the C sources of AWS-LC in the sandbox.
  nativeBuildInputs = [
    pkg-config
    cacert
  ];
  buildInputs = [ aws-lc ];
  # The HTTP client loads the system's root certificates when it is built and
  # refuses an empty store (rustls-platform-verifier). The sandbox has no
  # /etc/ssl, so the tests name the nixpkgs bundle through the variable
  # rustls-native-certs reads; the service reads the host's own store.
  SSL_CERT_FILE = "${cacert}/etc/ssl/certs/ca-certificates.crt";

  postInstall = ''
    install -Dm644 ${src}/LICENSE $out/share/licenses/ciview/LICENSE
    mkdir -p $out/opt/ciview/resources $out/opt/ciview/public
    mv $out/bin/ciview $out/opt/ciview/ciview
    rmdir $out/bin
    cp -r ${web}/views $out/opt/ciview/resources/views
    cp -r ${web}/public/. $out/opt/ciview/public/
  '';

  meta = {
    description = "Read-only viewer of GitHub Actions and Forgejo Actions runs across many repositories";
    homepage = "https://github.com/danielfrg/ciview";
    license = lib.licenses.asl20;
    platforms = lib.platforms.linux;
  };
}
