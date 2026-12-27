# CI View (github:danielfrg/ciview): a read-only viewer of GitHub Actions and
# Forgejo Actions runs across many repositories. One derivation over two fixed-output steps,
# the same two the Dockerfile of upstream runs: the frontend once with pnpm, the binary with
# cargo, then the layout the binary reads from its working directory
# (ciview, resources/views, public).
#
# The source is the maintained fork github:LarsArtmann/ciview: upstream is archived and
# takes no changes, and the fork carries the three changes this instance needs as commits
# (a Forgejo 404 on the first runs page read as no runs; discovery leaving out repositories
# whose Actions unit is off; the [[runners]] scope reading the runners of a Forgejo source,
# including the instance's own through the admin endpoint). Its main is the pinned upstream
# rev cc63323c18ed plus those commits.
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
  # The repository is archived and carries no release tag: main is its last commit
  # (cc63323c18ed) plus the fork's commits.
  src = fetchFromGitHub {
    owner = "LarsArtmann";
    repo = "ciview";
    rev = "83270eb0b20e1cffb2c5bb5abeb7792d33aabc4a";
    hash = "sha256-Ykykho4qz8+/jsSl6Ayk1VRPdQuXOhYpIlGnii9IzZU=";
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

  # (The two Forgejo patches above lived here as patch files until the fork stood up at the
  # third change, 2026-12-27: they are commits of github:LarsArtmann/ciview now, together
  # with the runner scope. The cargo tests of all three run in this build.)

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
