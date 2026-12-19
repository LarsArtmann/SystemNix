{
  lib,
  stdenvNoCC,
  makeWrapper,
  writeShellApplication,
  replaceVars,
  coreutils,
  gnugrep,
  gawk,
  gnused,
  openssl,
  openssh,
  src,
  # The television's address comes from hostRecords.television
  # (platforms/common/dns-local.nix) and becomes the script's default host.
  television,
  # The two addresses the hook and the script carry come from the tree's one
  # record of the LAN (networking.local), so neither file holds an address of
  # its own.
  localNetworkModule,
  lanFacts ? (import localNetworkModule { inherit lib; }).options.networking.local,
  dns ? lanFacts.virtualIP.default,
  ownerBox ? lanFacts.lanIP.default,
}:
let
  share = "$out/share/television";
  apply = writeShellApplication {
    name = "television-apply";
    runtimeInputs = [
      coreutils
      gnugrep
      gawk
      gnused
      openssl
      openssh
    ];
    text = builtins.readFile (replaceVars (src + "/apply.sh") { inherit dns ownerBox; });
  };
in
stdenvNoCC.mkDerivation {
  pname = "television";
  version = "1.0.0";

  inherit src;

  # All three become environment variables of the builder, which is how `substitute` reads the two.
  inherit dns ownerBox television;
  nativeBuildInputs = [ makeWrapper ];
  preferLocalBuild = true;
  allowSubstitutes = false;

  installPhase = ''
    runHook preInstall
    mkdir -p "$out/share/television" "$out/bin"
    substitute 50-systemnix "$out/share/television/50-systemnix" --subst-var dns --subst-var ownerBox
    chmod 755 "$out/share/television/50-systemnix"
    cp dnsblockd-ca.pem host-key.sha256 "$out/share/television/"
    makeWrapper "${apply}/bin/television-apply" "$out/bin/television-apply" \
      --set TELEVISION_FILES "${share}" --set-default TELEVISION_HOST "$television"
    # The hook runs under busybox sh on the television: it must parse as plain
    # POSIX shell, and no placeholder may survive the rendering.
    sh -n "$out/share/television/50-systemnix"
    if grep -q '@[A-Za-z]*@' "$out/share/television/50-systemnix"; then
      echo "an address placeholder survived in the hook" >&2
      exit 1
    fi
    runHook postInstall
  '';

  meta = {
    description = "The rooted LG television as SystemNix declares it: its boot hook, the dnsblockd certificate, the host key fingerprint, and the script that puts them on the television and reads them back";
    longDescription = ''
      `nix run .#television` runs the script from evo-x2: it proves the
      television's host key against the fingerprint carried here, writes the
      boot hook, the dnsblockd certificate authority and this host's public
      key, asks the Homebrew Channel to keep LG's updates blocked, runs the
      hook there and compares every fact it can read with what the tree
      carries. `--check` compares only. Runbook: docs/services/lg-tv.md.
    '';
    platforms = lib.platforms.unix;
    mainProgram = "television-apply";
  };
}
