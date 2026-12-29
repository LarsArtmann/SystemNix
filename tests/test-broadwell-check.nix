# scripts/broadwell-check.sh against a scripted laptop: what it refuses and
# before what, what it copies, the script it writes for the unit on the
# laptop (run here with its paths moved into a scratch directory), and its
# exit code. The fakes and the scenarios are tests/broadwell-check-scenarios.sh;
# `nix` and `ssh` never reach a store or a machine.
{ pkgs, self }:
pkgs.runCommand "broadwell-check-script-check"
  {
    nativeBuildInputs = with pkgs; [
      gnugrep
      gnused
      jq
    ];
    checkScript = ../scripts/broadwell-check.sh;
    app = self.apps.x86_64-linux.check-on-broadwell.program;
  }
  ''
    # The verdicts go to the log as well as to $out: a failure is read where
    # it happened, not reconstructed from a store path that was never kept.
    bash ${./broadwell-check-scenarios.sh} | tee $out
    exit "''${PIPESTATUS[0]}"
  ''
