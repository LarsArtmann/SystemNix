# scripts/rpi3-deploy.sh against a stand-in machine: what it refuses and
# before what, what it feeds the Pi on stdin, the order of its post-switch
# probe legs (the resolver is waited for before the DNS legs and the block
# page are read) and its exit code. The fakes and the scenarios are
# tests/rpi3-deploy-scenarios.sh; `nix`, `nixos-rebuild` and `ssh` never reach
# a store or a network. Seconds.
{ pkgs, self }:
pkgs.runCommand "rpi3-deploy-script-check"
  {
    nativeBuildInputs = with pkgs; [
      coreutils
      gnugrep
      gnused
    ];
    deployScript = ../scripts/rpi3-deploy.sh;
    app = self.apps.x86_64-linux.deploy-rpi3.program;
  }
  ''
    # The verdicts go to the log as well as to $out: a failure is read where
    # it happened, not reconstructed from a store path that was never kept.
    bash ${./rpi3-deploy-scenarios.sh} | tee $out
    exit "''${PIPESTATUS[0]}"
  ''
