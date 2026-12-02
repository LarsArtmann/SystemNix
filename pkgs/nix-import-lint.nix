{
  lib,
  buildGo126Module,
  git,
  src,
}:

buildGo126Module {
  pname = "nix-import-lint";
  version = "0.1.0";

  inherit src;

  # The binary lives under cmd/ (clean module root, house rule 008/021).
  subPackages = [ "cmd/nix-import-lint" ];

  # Stdlib only — no deps to vendor, no FOD, no toolchain-skew re-hash
  # waves (same doctrine as gatus-alert-relay).
  vendorHash = null;

  # go test ./... runs in the build: the table tests, the house-rule
  # self-check (internal/selftest) and the mutation proof (every mutant
  # must be killed by a failing test) are build-time verified. The default
  # checkPhase tests only subPackages (cmd/, 0.1 s), so ./... is added. The
  # mutation proof makes a rebuild cost about 26 s in the sandbox.
  doCheck = true;
  checkFlags = [ "./..." ];

  # The inventory tests build throw-away git checkouts.
  nativeCheckInputs = [ git ];

  meta = {
    description = "Finds .nix files that nothing imports, references or discovers, dangling imports and stale intentional-orphan declarations in a Nix flake repository";
    platforms = lib.platforms.unix;
    mainProgram = "nix-import-lint";
  };
}
