# bench/redact-run.sh on made-up run directories: what it takes out, what it
# leaves, that the checksum list still passes, that a second pass changes
# nothing, and what it refuses. The scenarios are tests/bench-redact-test.sh.
# Nothing under bench/results is read: the recorded runs stay as they are.
{ pkgs }:
pkgs.runCommand "bench-redact-script-check"
  {
    nativeBuildInputs = with pkgs; [
      coreutils
      diffutils
      findutils
      gawk
      gnugrep
      jq
    ];
    redactScript = ../bench/redact-run.sh;
  }
  ''
    # The verdicts go to the log as well as to $out: a failure is read where
    # it happened, not reconstructed from a store path that was never kept.
    bash ${./bench-redact-test.sh} | tee $out
    exit "''${PIPESTATUS[0]}"
  ''
