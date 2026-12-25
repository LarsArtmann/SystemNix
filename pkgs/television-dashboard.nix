{
  lib,
  buildGo127Module,
  inter,
  directory,
}:

# The package is built from the module's code and the page's files, never
# from its prose: an edit of README.md or STACK.md rebuilds nothing (until
# 2026-12-20 each change to a document made a new derivation of the package).
let
  src = lib.fileset.toSource {
    root = directory;
    fileset = lib.fileset.unions [
      (lib.fileset.fileFilter (
        file: file.hasExt "go" || file.hasExt "mod" || file.hasExt "svg"
      ) directory)
      (directory + "/internal/page/index.html")
      (directory + "/internal/page/app.css")
      (directory + "/internal/page/app.js")
    ];
  };
in
# Go 1.27: the page's JSON is encoding/json/v2, which nixpkgs' go_1_26
# (1.26.12) still keeps behind its build tag (2026-12-20: every package
# failed "setup failed" under buildGo126Module).
buildGo127Module {
  pname = "television-dashboard";
  version = "0.1.0";

  inherit src;

  subPackages = [ "cmd/television-dashboard" ];

  # Stdlib only: nothing to vendor, no fixed-output derivation, no re-hash
  # wave when the toolchain moves (the doctrine of infra-health and
  # gatus-alert-relay). STACK.md in the source records what was left out.
  vendorHash = null;

  # The tests of every package, the end-to-end run of the command included.
  # Not the builder's own phase: it reads a failed `go test` as "no test
  # files here" whenever the failure text says "build constraints exclude all
  # Go files" (buildGoDir in nixpkgs' go/module.nix), which is how a missing
  # import reads. On 2026-12-20 that turned seven failed packages into a
  # green build. This phase fails on any failure and counts the packages.
  checkPhase = ''
    runHook preCheck
    export GOFLAGS=''${GOFLAGS//-trimpath/}
    go test -v ./... 2>&1 | tee "$TMPDIR/go-test.log"
    # One ok line per package with tests: aimeter, cmd, homeassistant,
    # layout, page, poller, quotaboard, server, view, weather.
    test "$(grep -c '^ok ' "$TMPDIR/go-test.log")" = 10
    if grep -qE '^(FAIL|--- FAIL|panic:)' "$TMPDIR/go-test.log"; then
      echo "a test failed (see above)" >&2
      exit 1
    fi
    runHook postCheck
  '';

  postInstall = ''
    install -Dm644 ${inter}/share/fonts/truetype/InterVariable.ttf $out/share/television-dashboard/font.ttf
    install -Dm644 internal/page/mark.svg $out/share/television-dashboard/mark.svg
  '';

  meta = {
    description = "The screen of the owner's television: time, weather, a ledger of Home Assistant readings and a few buttons, served as one page";
    license = lib.licenses.mit;
    platforms = lib.platforms.unix;
    mainProgram = "television-dashboard";
  };
}
