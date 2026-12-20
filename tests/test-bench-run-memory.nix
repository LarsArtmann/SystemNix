# bench/bench-run on the memory floor of 7zip-max: on a board with less
# memory free than its all-thread benchmark holds, the test is skipped, with
# its reason in skipped.txt and no manifest row, and it runs where that much
# is free. The board and the tool are scripted in tests/bench-run-memory-test.sh.
# Nothing under bench/results is read: the recorded runs stay as they are.
{ pkgs }:
pkgs.runCommand "bench-run-memory-check"
  {
    nativeBuildInputs = with pkgs; [
      coreutils
      findutils
      gawk
      gnugrep
      gnused
      openssl
      util-linux
    ];
    runner = ../bench/bench-run;
  }
  ''
    bash ${./bench-run-memory-test.sh} | tee $out
    exit "''${PIPESTATUS[0]}"
  ''
