# scripts/broadwell-watchdog.sh against commands that answer from files: the
# built script is the one the installed laptop's unit names, and so is its
# tcp-probe, read out of the broadwell configuration (tests/broadwell-watchdog-
# test.sh). No network and no store are touched. Seconds, where the boot tests
# need minutes for the machine itself.
{ pkgs, inputs }:
let
  lib = inputs.nixpkgs.lib;
  service = inputs.self.nixosConfigurations.broadwell.config.systemd.services.broadwell-watchdog;
  # With the webhook armed the line starts with env; the script is the word
  # that names it, wherever it stands.
  script = lib.findFirst (word: lib.hasInfix "/bin/broadwell-watchdog" word) null (
    lib.splitString " " service.serviceConfig.ExecStart
  );
  tcpProbe = lib.findFirst (
    package: (package.pname or package.name) == "tcp-probe"
  ) null service.path;
in
pkgs.runCommand "broadwell-watchdog-script-check"
  {
    nativeBuildInputs = with pkgs; [
      coreutils
      gnused
      jq
      netcat
    ];
    watchdogScript = script;
    tcpProbe = "${tcpProbe}/bin/tcp-probe";
  }
  ''
    # The verdicts go to the log as well as to $out: a failure is read where
    # it happened, not reconstructed from a store path that was never kept.
    bash ${./broadwell-watchdog-test.sh} | tee $out
    exit "''${PIPESTATUS[0]}"
  ''
