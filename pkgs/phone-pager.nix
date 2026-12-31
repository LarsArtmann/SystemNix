{
  lib,
  buildGo126Module,
  src,
}:

buildGo126Module {
  pname = "phone-pager";
  version = "0.1.0";

  inherit src;

  # Stdlib only — no deps to vendor, no FOD, no toolchain-skew re-hash
  # waves (same doctrine as gatus-alert-relay and infra-health).
  vendorHash = null;

  # The decision core and the transport are pinned by their tests in the
  # build: every rule of pager.go, the 202-proves-nothing contract of
  # webphone.go, and the HTTP surface over a stand-in webphone.
  doCheck = true;
  checkFlags = [ "./..." ];

  ldflags = [ "-X main.version=${version}" ];

  meta = {
    description = "Turns the page-tier alerts of gatus into a ring on the owner's phone through webphone's wake lane (POST /hooks/ring): one ring per incident, a re-ring while it stays open, stood down on resolve, capped, muteable, armed by a credential";
    platforms = lib.platforms.linux;
    mainProgram = "phone-pager";
  };
}
