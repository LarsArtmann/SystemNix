# Pure-eval test for where the `hwid` CLI lives (the hardware-identity
# input; owner, 2026-12-19: every computer of the fleet has it installed).
# No VM boot.
#
#   1. Every system this flake builds lists the package on its system PATH,
#      read from the evaluated configuration: each nixosConfigurations.*,
#      the kaby install image included, and the darwin host. evo-x2 and
#      darwin take it from lib/lars-packages.nix, rpi3-dns, kaby and
#      broadwell name it in systems/.
#   2. What a host lists is the input's `hwid` package for that host's own
#      system, exactly once.
#   3. The predicate reads an absence: a PATH without the package, or with
#      another package under its name, fails the same leg.
#   4. The binary runs: the package of the building system is executed in
#      the sandbox and prints its usage.
#   5. The rooted television runs no Nix and is no system of this flake:
#      its package (pkgs/television.nix) carries the tool as a file built
#      statically for armv7l, and television-apply puts it on the set. When
#      the input of this lock carries that output, building this check builds
#      the television package and proves that its share/television/hwid is
#      the static package's file (a derivation gives no list of its inputs
#      to a pure evaluation). A lock whose hardware-identity input carries no
#      such output yet (its master not pushed, the input not floated) reads
#      PENDING, a line and not a failure: the input's rev decides.
#
# A host added to the flake fails the first leg until its name and platform
# are listed here; the per-host legs below already read it.
{
  pkgs,
  inputs,
  system,
}:
let
  lib = inputs.nixpkgs.lib;

  hosts =
    lib.mapAttrs' (
      name: host: lib.nameValuePair "nixosConfigurations.${name}" host.config
    ) inputs.self.nixosConfigurations
    // lib.mapAttrs' (
      name: host: lib.nameValuePair "darwinConfigurations.${name}" host.config
    ) inputs.self.darwinConfigurations;

  knownHosts = [
    "darwinConfigurations.Lars-MacBook-Air"
    "nixosConfigurations.broadwell"
    "nixosConfigurations.evo-x2"
    "nixosConfigurations.kaby"
    "nixosConfigurations.kaby-iso"
    "nixosConfigurations.rpi3-dns"
  ];

  # The platform each system builds for, as its assembly declares it
  # (hostPlatform in systems/ and the darwin system). A configuration does
  # not give its platform away: nixpkgs.* is closed to readers.
  hostSystem = {
    "darwinConfigurations.Lars-MacBook-Air" = "aarch64-darwin";
    "nixosConfigurations.broadwell" = "x86_64-linux";
    "nixosConfigurations.evo-x2" = "x86_64-linux";
    "nixosConfigurations.kaby" = "x86_64-linux";
    "nixosConfigurations.kaby-iso" = "x86_64-linux";
    "nixosConfigurations.rpi3-dns" = "aarch64-linux";
  };

  hwid = platform: inputs.hardware-identity.packages.${platform}.hwid;

  listed = packages: builtins.filter (package: (package.pname or null) == "hwid") packages;

  # Exactly one package of that name, and it is the input's for `platform`.
  onPath =
    platform: packages:
    builtins.length (listed packages) == 1
    && (builtins.head (listed packages)).outPath == (hwid platform).outPath;

  describe =
    name:
    let
      packages = hosts.${name}.environment.systemPackages;
    in
    "${name} (${hostSystem.${name}}) lists ${toString (builtins.length (listed packages))} package(s) named hwid; expected exactly the input's package ${hwid hostSystem.${name}}.outPath";

  # Another package that answers to the name, so the predicate is proven to
  # compare more than a name.
  impostor = pkgs.hello.overrideAttrs (_: {
    pname = "hwid";
  });

  runs = pkgs.runCommand "hwid-runs" { nativeBuildInputs = [ (hwid system) ]; } ''
    hwid -h | grep -q '^usage: hwid'
    touch $out
  '';

  # The package of the television and the static package it must carry (the same one the call sites of
  # pkgs/television.nix name). The proof is the package's own link, read after both are built: it resolves to
  # the static package's binary, or the build of the check fails.
  television = inputs.self.packages.${system}.television;
  staticHwid = inputs.hardware-identity.packages.${system}.hwid-armv7l-static or null;
  televisionCarries = pkgs.runCommand "hwid-on-the-television-package" { } ''
    carried="$(readlink -f ${television}/share/television/hwid)"
    wanted="$(readlink -f ${staticHwid}/bin/hwid)"
    if [ "$carried" != "$wanted" ]; then
      echo "the television package carries $carried, not the input's static hwid ($wanted)" >&2
      exit 1
    fi
    echo "$carried" > $out
  '';

  cases = [
    {
      name = "the-fleets-hosts";
      msg = "the flake must build the systems this test knows; a host added to it is listed here with its platform, and the legs below read it";
      ok = builtins.attrNames hosts == knownHosts;
    }
    {
      name = "the-predicate-reads-an-absence";
      msg = "a PATH without the package, and a PATH with another package under its name, must fail the same predicate";
      ok = !onPath system [ ] && !onPath system [ impostor ];
    }
  ]
  ++ lib.optional (pkgs.stdenv.hostPlatform.isLinux && staticHwid == null) {
    name = "the-television-carries-hwid";
    pending =
      "the hardware-identity input of this lock carries no hwid-armv7l-static (its master must be pushed and "
      + "the input floated); the television package carries nothing to the set until then";
  }
  ++ builtins.map (name: {
    name = "hwid-on-${name}";
    msg = describe name;
    ok = onPath hostSystem.${name} hosts.${name}.environment.systemPackages;
  }) knownHosts;

  # A pending case is a line, not a failure; it names what is not there and what makes it arrive.
  failed = builtins.filter (c: !(c ? pending) && !c.ok) cases;
  pending = builtins.filter (c: c ? pending) cases;
  describeCase = c: if c ? pending then "PENDING ${c.name}: ${c.pending}" else "OK   ${c.name}";
  okLines = lib.concatStringsSep "\n" (map describeCase cases) + "\n";
  summary =
    "${toString (builtins.length cases - builtins.length pending)} cases OK"
    + lib.optionalString (
      pending != [ ]
    ) ", ${toString (builtins.length pending)} pending (named above)";
  report =
    "hardware-identity eval test FAILED: ${toString (builtins.length failed)} of"
    + " ${toString (builtins.length cases)} cases\n"
    + "fleet: ${lib.concatStringsSep ", " (builtins.attrNames hosts)}\n"
    + lib.concatMapStrings (c: "FAIL ${c.name}: ${c.msg}\n") failed;
in
if failed == [ ] then
  pkgs.runCommand "hardware-identity-eval-test"
    {
      inherit okLines;
      passAsFile = [ "okLines" ];
    }
    ''
      cat "$okLinesPath"
      # Building this line built the package for ${system} and ran it.
      test -e ${runs}
      # And on Linux, when the input carries the static package, this one built the television package and read
      # its hwid link.
      ${lib.optionalString (
        pkgs.stdenv.hostPlatform.isLinux && staticHwid != null
      ) "test -e ${televisionCarries}"}
      echo "hardware-identity eval test: ${summary} of ${toString (builtins.length cases)}"
      touch $out
    ''
else
  pkgs.runCommand "hardware-identity-eval-test"
    {
      inherit report;
      passAsFile = [ "report" ];
    }
    ''
      cat "$reportPath"
      exit 1
    ''
