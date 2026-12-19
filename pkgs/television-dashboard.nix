{
  lib,
  buildGo126Module,
  inter,
  src,
}:

buildGo126Module {
  pname = "television-dashboard";
  version = "0.1.0";

  inherit src;

  subPackages = [ "cmd/television-dashboard" ];

  # Stdlib only: nothing to vendor, no fixed-output derivation, no re-hash
  # wave when the toolchain moves (the doctrine of infra-health and
  # gatus-alert-relay). STACK.md in the source records what was left out.
  vendorHash = null;

  # The default checkPhase tests only subPackages, so ./... is added to run
  # every package's tests, the end-to-end run of the command included.
  checkFlags = [ "./..." ];

  postInstall = ''
    install -Dm644 ${inter}/share/fonts/truetype/InterVariable.ttf $out/share/television-dashboard/font.ttf
  '';

  # The page is served from the files embedded in the binary; a smoke test
  # of the binary belongs to the unit-shaped check of the module.
  doCheck = true;

  meta = {
    description = "The screen of the owner's television: time, weather, a ledger of Home Assistant readings and a few buttons, served as one page";
    license = lib.licenses.mit;
    platforms = lib.platforms.unix;
    mainProgram = "television-dashboard";
  };
}
