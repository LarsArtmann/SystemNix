# scripts/broadwell-deploy.sh against a scripted machine: what it refuses and
# before what, what it feeds the machine on stdin, and its exit code. The
# fakes and the scenarios are tests/broadwell-deploy-scenarios.sh. `nix`,
# `nixos-rebuild` and `ssh` never reach a store or a network; `ssh-to-age`
# derives real recipients from key pairs made in the build. Seconds, where
# tests/test-broadwell-boot.nix needs minutes for the machine itself.
{ pkgs, self }:
pkgs.runCommand "broadwell-deploy-script-check"
  {
    nativeBuildInputs = with pkgs; [
      gnugrep
      jq
      openssh # ssh-keygen
      ssh-to-age
    ];
    deployScript = ../scripts/broadwell-deploy.sh;
    verifyScript = ../scripts/broadwell-verify.sh;
    app = self.apps.x86_64-linux.deploy-broadwell.program;
  }
  ''
    # The verdicts go to the log as well as to $out: a failure is read where
    # it happened, not reconstructed from a store path that was never kept.
    bash ${./broadwell-deploy-scenarios.sh} | tee $out
    exit "''${PIPESTATUS[0]}"
  ''
