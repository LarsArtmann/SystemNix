{
  lib,
  stdenvNoCC,
  makeWrapper,
  writeShellApplication,
  replaceVars,
  busybox,
  coreutils,
  gnugrep,
  gawk,
  gnused,
  openssl,
  openssh,
  fetchurl,
  wol,
  python3,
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
  # The flags the second browser of the set (WebOS Chromium) starts with beside the one that names its certificate
  # store. Its debugging port answers on the loopback of the set alone, which nothing reaches but the root shell
  # the tree already owns, and it is the only way to read what that browser shows (a screenshot, a page's text).
  # One line; an empty string adds none.
  browserFlags ? "--remote-debugging-port=9222 --remote-debugging-address=127.0.0.1",
  # The second browser's package, pinned by hash: the ipk of its release. `television-apply` copies it to the
  # television whole and has the set install it when the version the set names is not this one, so a bump of both
  # values is an update the hook watch carries out; `null` leaves the browser to whatever installed it.
  # What the second browser opens by itself when the set starts (the hook asks for it at its first run of a boot,
  # where the set would show the home screen of LG); an empty string opens nothing.
  bootTarget ? (import ../platforms/common/television-facts.nix).dashboard,
  # The hardware address that wakes the set (platforms/common/television-facts.nix, one record with the house).
  televisionMac ? (import ../platforms/common/television-facts.nix).mac,
  browserVersion ? "1.1.39",
  browserPackage ? fetchurl {
    url = "https://github.com/sarahahzub/WebOS-Chromium/releases/download/v${browserVersion}/io.github.sarahahzub.chromium_${browserVersion}_arm.ipk";
    name = "io.github.sarahahzub.chromium_${browserVersion}_arm.ipk";
    hash = "sha256-j4j2KBL5tnk73HnCEtZfu4nXw8/iFImx8iIofDZRDoc=";
  },
  # The `hwid` CLI for the set (github:LarsArtmann/hardware-identity, its package `hwid-armv7l-static`): the set
  # runs no Nix and its glibc (2.28) is older than any of ours, so the tool arrives as a file, statically linked for
  # armv7l. `television-apply` puts it beside the certificate, reads it back by its hash and, on the set alone, runs
  # it for the set's fingerprint; `null` carries none (the stand-in of the tests is no ARM machine).
  hwidArmv7lStatic ? null,
  # The `btop` resource monitor for the set (packages.btop-armv7l-static of the flake: nixpkgs' btop cross-built
  # statically for armv7l, GPU support off). `television-apply` puts it beside the certificate, writes a launcher
  # into the set's PATH (btop-run) and reads both back by their hashes, and on the set alone runs it once for its
  # version; `null` carries none (the stand-in of the tests is no ARM machine).
  btopArmv7lStatic ? null,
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
    text = builtins.readFile (
      replaceVars (src + "/apply.sh") {
        inherit
          dns
          ownerBox
          browserFlags
          browserVersion
          bootTarget
          ;
      }
    );
  };
  # Wakes the set, opens the dashboard in its second browser (the boot target of the hook) and reads what that
  # browser shows: the Python with the one client of the browser's protocol that is not in its standard library.
  reader = python3.withPackages (ps: [ ps.websocket-client ]);
  open = writeShellApplication {
    name = "television-open";
    runtimeInputs = [
      coreutils
      gnused
      openssh
      wol
      reader
    ];
    text = builtins.readFile (src + "/open.sh");
  };
  lanBroadcast = "${lib.concatStringsSep "." (lib.take 3 (lib.splitString "." ownerBox))}.255";
in
stdenvNoCC.mkDerivation {
  pname = "television";
  version = "1.0.0";

  inherit src;

  # All six become environment variables of the builder, which is how `substitute` reads them.
  inherit
    dns
    ownerBox
    television
    browserFlags
    bootTarget
    televisionMac
    ;
  # BusyBox is not on the builder's PATH (its cp would shadow the one of the stdenv): the install check names it.
  nativeBuildInputs = [ makeWrapper ];
  preferLocalBuild = true;
  allowSubstitutes = false;

  installPhase = ''
    runHook preInstall
    mkdir -p "$out/share/television" "$out/bin"
    substitute 50-systemnix "$out/share/television/50-systemnix" --subst-var dns --subst-var ownerBox --subst-var browserFlags --subst-var bootTarget
    chmod 755 "$out/share/television/50-systemnix"
    cp dnsblockd-ca.pem host-key.sha256 install-browser.sh read-page.py btop-run profile "$out/share/television/"
    chmod 755 "$out/share/television/btop-run"
    ${lib.optionalString (browserPackage != null) ''
      ln -s "${browserPackage}" "$out/share/television/browser.ipk"
    ''}
    ${lib.optionalString (hwidArmv7lStatic != null) ''
      ln -s "${hwidArmv7lStatic}/bin/hwid" "$out/share/television/hwid"
    ''}
    ${lib.optionalString (btopArmv7lStatic != null) ''
      ln -s "${btopArmv7lStatic}/bin/btop" "$out/share/television/btop"
    ''}
    makeWrapper "${apply}/bin/television-apply" "$out/bin/television-apply" \
      --set TELEVISION_FILES "${share}" --set-default TELEVISION_HOST "$television"
    makeWrapper "${open}/bin/television-open" "$out/bin/television-open" \
      --set TELEVISION_FILES "${share}" --set-default TELEVISION_HOST "$television" \
      --set-default TELEVISION_TARGET "$bootTarget" --set-default TELEVISION_MAC "$televisionMac" \
      --set-default TELEVISION_LAN_BROADCAST "$lanBroadcast"
    # The hook runs under busybox sh on the television: it must parse as plain
    # POSIX shell, and no placeholder may survive the rendering.
    sh -n "$out/share/television/50-systemnix"
    if grep -q '@[A-Za-z]*@' "$out/share/television/50-systemnix"; then
      echo "an address placeholder survived in the hook" >&2
      exit 1
    fi
    runHook postInstall
  '';

  # The fixup phase rewrites every shebang under $out into the store, which is right for the wrapper and was
  # fatal for the hook: on the television that path does not exist, so its boot runner answered "can't execute
  # ... No such file or directory" at every boot from 2026-12-18 to 2026-12-21 while a run through `sh <file>`
  # passed. The hook keeps the one interpreter the television has.
  postFixup = ''
    sed -i '1s|^#!.*$|#!/bin/sh|' "$out/share/television/50-systemnix" "$out/share/television/btop-run"
  '';

  doInstallCheck = true;
  installCheckPhase = ''
    runHook preInstallCheck
    hook="$out/share/television/50-systemnix"
    if [ "$(head -n 1 "$hook")" != "#!/bin/sh" ]; then
      echo "the hook's first line is not #!/bin/sh: $(head -n 1 "$hook")" >&2
      exit 1
    fi
    if grep -q '/nix/store' "$hook"; then
      echo "the hook names a store path, and none exists on the television:" >&2
      grep -n '/nix/store' "$hook" >&2
      exit 1
    fi
    # It runs under BusyBox's ash there, so BusyBox parses it here, not bash.
    "${busybox}/bin/busybox" sh -n "$hook"
    "${busybox}/bin/busybox" sh -n "$out/share/television/install-browser.sh"
    # The launcher goes to the set's /home/root/.local/bin: it must parse under BusyBox's ash there, keep the
    # interpreter of the set and name no store path.
    launcher="$out/share/television/btop-run"
    if [ "$(head -n 1 "$launcher")" != "#!/bin/sh" ]; then
      echo "the launcher's first line is not #!/bin/sh: $(head -n 1 "$launcher")" >&2
      exit 1
    fi
    if grep -q '/nix/store' "$launcher"; then
      echo "the launcher names a store path, and none exists on the television:" >&2
      grep -n '/nix/store' "$launcher" >&2
      exit 1
    fi
    "${busybox}/bin/busybox" sh -n "$launcher"
    # The login profile runs under the set's BusyBox ash too, and names no store path.
    profile_file="$out/share/television/profile"
    if grep -q '/nix/store' "$profile_file"; then
      echo "the profile names a store path, and none exists on the television:" >&2
      grep -n '/nix/store' "$profile_file" >&2
      exit 1
    fi
    "${busybox}/bin/busybox" sh -n "$profile_file"
    # The reader is Python: the interpreter of the package that ships it must be able to parse it.
    "${reader}/bin/python" -c 'import ast, sys; ast.parse(open(sys.argv[1]).read())' "$out/share/television/read-page.py"
    check_arm_elf() {
      label="$1"
      file="$2"
      # An ELF of a 32-bit ARM machine (e_machine, bytes 18 and 19, little endian): a package of another platform
      # lands on the set whole and fails there as "not found", the kernel's text for a foreign binary, which no
      # reading of the package would show.
      if [ "$(head -c 4 "$file")" != "$(printf '\177ELF')" ]; then
        echo "the $label carried to the television is not an ELF file" >&2
        exit 1
      fi
      set -- $(od -An -tu1 -j18 -N2 "$file")
      if [ "$(($1 + 256 * $2))" != 40 ]; then
        echo "the $label carried to the television is not an ARM binary (e_machine $(( $1 + 256 * $2 )), the set needs 40)" >&2
        exit 1
      fi
    }
    ${lib.optionalString (hwidArmv7lStatic != null) ''
      check_arm_elf hwid "$out/share/television/hwid"
    ''}
    ${lib.optionalString (btopArmv7lStatic != null) ''
      check_arm_elf btop "$out/share/television/btop"
    ''}
    # The Homebrew Channel spawns its startup script with three variables and no PATH, and that script ends with
    # run-parts: start the hook the same way. Its commands find nothing in this sandbox and fail one by one; what
    # this reads is whether the file starts at all (a broken shebang is "can't execute", and nothing else).
    scratch="$(mktemp -d)"
    cp "$hook" "$scratch/50-systemnix"
    chmod 755 "$scratch/50-systemnix"
    status=0
    output="$(env -i "${busybox}/bin/busybox" run-parts "$scratch" 2>&1)" || status=$?
    case "$output" in
      *"can't execute"*)
        echo "$output" >&2
        echo "run-parts cannot start the hook: its shebang names an interpreter the television does not have" >&2
        exit 1
        ;;
    esac
    if [ "$status" -eq 0 ]; then
      # Every command of the hook must fail here: a zero would mean it found the television's tools on this host.
      echo "the hook ran to its end in the build sandbox, where it must find nothing" >&2
      exit 1
    fi
    runHook postInstallCheck
  '';

  meta = {
    description = "The rooted LG television as SystemNix declares it: its boot hook, the dnsblockd certificate, the host key fingerprint, and the script that puts them on the television and reads them back";
    longDescription = ''
      `nix run .#television` runs the script from evo-x2: it proves the
      television's host key against the fingerprint carried here, writes the
      boot hook, the dnsblockd certificate authority and this host's public
      key, asks the Homebrew Channel to keep LG's updates blocked, starts the
      hook the way the boot does (BusyBox's run-parts) and compares every fact
      it can read with what the tree carries, among them that the hook ran
      since the kernel of the television started. It also puts the `hwid`
      CLI of hardware-identity and the `btop` resource monitor on the set,
      both built statically for armv7l, reads them back by their hashes and
      runs them there (the fingerprint, and btop's version beside a launcher
      on the set's PATH). `--check` compares only.
      Runbook: docs/services/lg-tv.md.
    '';
    platforms = lib.platforms.unix;
    mainProgram = "television-apply";
  };
}
