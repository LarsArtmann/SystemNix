{
  lib,
  buildGo126Module,
  src,
}:

buildGo126Module {
  pname = "infra-health";
  version = "0.1.0";

  inherit src;

  subPackages = [ "cmd/infra-health" ];

  # Stdlib only — no deps to vendor, no FOD, no toolchain-skew re-hash
  # waves (same doctrine as gatus-alert-relay).
  vendorHash = null;

  # The default checkPhase tests only subPackages (cmd/), so ./... is added
  # to run the probe and handler tests.
  checkFlags = [ "./..." ];

  meta = {
    description = "Loopback HTTP health endpoint for infrastructure that speaks no HTTP (PostgreSQL, Redis): 200 when every probed target answers, 503 naming the failures";
    platforms = lib.platforms.unix;
    mainProgram = "infra-health";
  };
}
