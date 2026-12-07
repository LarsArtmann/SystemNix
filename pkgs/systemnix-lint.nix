{
  lib,
  buildGo126Module,
  git,
  src,
}:

buildGo126Module {
  pname = "systemnix-lint";
  version = "0.1.0";

  inherit src;

  # The binary lives under cmd/ (clean module root, house rule 008/021).
  subPackages = [ "cmd/systemnix-lint" ];

  # Stdlib only — no deps to vendor, no FOD, no toolchain-skew re-hash
  # waves (same doctrine as nix-import-lint and gatus-alert-relay).
  vendorHash = null;

  # go test ./... runs in the build: the rule table tests and the selftest
  # harness (exit-contract proof) are build-time verified. The default
  # checkPhase tests only subPackages (cmd/), so ./... is added.
  doCheck = true;
  checkFlags = [ "./..." ];

  # The inventory and staged-mode tests build throw-away git checkouts.
  nativeCheckInputs = [ git ];

  meta = {
    description = "One gate set for the SystemNix repository: the shell gates that must run identically under nix flake check, the pre-commit hook and CI";
    platforms = lib.platforms.unix;
    mainProgram = "systemnix-lint";
  };
}
