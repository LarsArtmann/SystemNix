# Render pin for the browser policies Helium reads from
# /etc/chromium/policies/managed/ (2026-12-07).
#
# WHY: a managed policy that Chromium silently refuses looks exactly like a
# working one in the tree. The KeePassXC-Browser passkey policy was rendered
# with a "policy" wrapper from 2026-10-05 to 2026-12-06; Chromium's
# config-directory loader (ConfigDirPolicyLoader::Merge3rdPartyPolicy) drops
# that key as one bogus policy and chrome://policy read "No policies set". The
# Local Network Access override for the dnsblockd block IP failed the same
# way (bare "<ip>=public", "Value doesn't match format"). The modules now
# assert both shapes at eval time, which is the deploy gate
# (scripts/negative-test-lints.sh, groups `passkeypolicy` and `lnaformat`);
# this check is the second line. It reads the JSON that evo-x2 actually
# renders, independent of how the modules compute it:
#
#   1. KeePassXC-Browser: settings.passkeys and settings.passkeysFallback are
#      both true, and no entry under "3rdparty".extensions carries a
#      "policy" key.
#   2. LocalNetworkAccessIpAddressSpaceOverrides: every entry is a CIDR or an
#      ip:port form with a public, local or loopback target.
#   3. No policy file is rendered under /etc/helium/policies: Helium reads
#      /etc/chromium/policies only (policy_paths.cc, tag 158.0.8127.88); the
#      /etc/helium twin emitted until 2026-12-07 was never read.
{ inputs, lib, ... }:
{
  perSystem =
    { pkgs, system, ... }:
    lib.mkIf (system == "x86_64-linux") (
      let
        etc = inputs.self.nixosConfigurations.evo-x2.config.environment.etc;
        extra = builtins.fromJSON etc."chromium/policies/managed/extra.json".text;
        lna = builtins.fromJSON etc."chromium/policies/managed/dnsblockd-lna.json".text;
        extensions = extra."3rdparty".extensions or { };
        wrapped = lib.filterAttrs (_: entry: lib.isAttrs entry && entry ? policy) extensions;
        settings = extensions."oboonakemofpalcgghocfoadofidjkkk".settings or { };
        # Chromium 158 policy definition: [cidr]=[public|local|loopback]
        # or [ip-address]:[port]=[public|local|loopback].
        entryShape = "([^=/]+/[0-9]{1,3}|[^=:]+:[0-9]{1,5}|[[][^]]+[]]:[0-9]{1,5})=(public|local|loopback)";
        rejected = builtins.filter (entry: builtins.match entryShape entry == null) (
          lna.LocalNetworkAccessIpAddressSpaceOverrides or [ ]
        );
        # policy_paths.cc (tag 158.0.8127.88): Helium reads /etc/chromium/policies
        # only, so a file under /etc/helium/policies would be read by nothing.
        heliumPolicyTwin = etc ? "helium/policies/managed/dnsblockd-lna.json";
        # 4. macOS parity (2026-12-08): Chromium on a Mac has no policy
        # directory. The policy is a managed-preference plist in the domain
        # "<application id>.extensions.<id>", and its keys ARE the policies
        # (policy_loader_mac.mm, LoadPolicyForComponent, tag 158.0.8127.107).
        # Exactly one such plist is rendered, it carries one key, and that
        # key equals the Linux value above.
        darwinEtc = inputs.self.darwinConfigurations."Lars-MacBook-Air".config.environment.etc;
        darwinPlists = lib.filterAttrs (
          name: _: lib.hasPrefix "chromium-managed-preferences/" name
        ) darwinEtc;
        darwinPlistNames = lib.attrNames darwinPlists;
        darwinPlistText = lib.concatStrings (
          lib.concatMap (entry: lib.splitString "\n" entry.text) (lib.attrValues darwinPlists)
        );
        darwinSettingsRaw = builtins.match ".*<key>settings</key>[[:space:]]*<string>(.*)</string>.*" darwinPlistText;
        darwinSettings =
          if darwinSettingsRaw == null then null else builtins.fromJSON (builtins.head darwinSettingsRaw);
        darwinKeyCount = builtins.length (lib.splitString "<key>" darwinPlistText) - 1;
        darwinParityOk =
          darwinPlistNames == [
            "chromium-managed-preferences/org.chromium.Chromium.extensions.oboonakemofpalcgghocfoadofidjkkk.plist"
          ]
          && darwinKeyCount == 1
          && darwinSettings == settings;
        # 5. KeePassXC's own settings, per platform (2026-12-10). Owner ruling
        # O1: where the autostart unit exists the vault never locks while idle
        # and locks with the session; every host without the unit, the
        # MacBook included, keeps KeePassXC's idle lock. Pinned because the
        # proof of 2026-12-09 was hollow for this file: three toplevels
        # evaluated green while the Linux ini had lost LockDatabaseScreenLock (a
        # `//` over dotted keys had replaced the whole Security section).
        # home-manager renders the file through pkgs.formats.ini, whose
        # `generate` is lib.generators.toINI {} into pkgs.writeText
        # (pkgs/pkgs-lib/formats/ini/default.nix), so the text is re-rendered
        # here from the option value. The Linux artefact is an input of the
        # build and the builder compares it with that text. The macOS artefact
        # is an aarch64-darwin build and cannot be built on this host
        # ("platform mismatch", 2026-12-10), so its text stands in for it.
        evoHome = inputs.self.nixosConfigurations.evo-x2.config.home-manager.users.lars;
        darwinHome = builtins.head (
          builtins.attrValues inputs.self.darwinConfigurations."Lars-MacBook-Air".config.home-manager.users
        );
        linuxKeepassxcIni = evoHome.xdg.configFile."keepassxc/keepassxc.ini".source;
        linuxKeepassxcIniText = lib.generators.toINI { } evoHome.programs.keepassxc.settings;
        darwinKeepassxcIniText = lib.generators.toINI { } darwinHome.programs.keepassxc.settings;
        report = {
          passkeys = settings.passkeys or null;
          passkeysFallback = settings.passkeysFallback or null;
          wrappedExtensions = lib.attrNames wrapped;
          rejectedLnaEntries = rejected;
          inherit heliumPolicyTwin;
          darwinPolicyPlists = darwinPlistNames;
          inherit darwinSettings darwinKeyCount;
          keepassxcIniLinux = toString linuxKeepassxcIni;
        };
        ok =
          report.passkeys == true
          && report.passkeysFallback == true
          && wrapped == { }
          && rejected == [ ]
          && !heliumPolicyTwin
          && darwinParityOk;
      in
      {
        checks.browser-policy-guards =
          pkgs.runCommand "browser-policy-guards"
            {
              report = builtins.toJSON report;
              pass = builtins.toJSON ok;
              inherit linuxKeepassxcIni linuxKeepassxcIniText darwinKeepassxcIniText;
            }
            ''
              if [ "$pass" != true ]; then
                echo "browser-policy-guards: the rendered browser policies are wrong: $report" >&2
                exit 1
              fi

              # [Section] body of an ini text, one key=value line per line.
              section() {
                awk -v heading="[$1]" '$0 == heading { inside = 1; next } /^\[/ { inside = 0 } inside && NF'
              }
              # expectLine <what> <section text> <line>
              expectLine() {
                if ! grep -qxF -- "$3" <<<"$2"; then
                  echo "browser-policy-guards: $1 lacks '$3'; it renders:" >&2
                  printf '%s\n' "$2" >&2
                  exit 1
                fi
              }
              # noLine <what> <section text> <line>
              noLine() {
                if grep -qxF -- "$3" <<<"$2"; then
                  echo "browser-policy-guards: $1 must not carry '$3'; it renders:" >&2
                  printf '%s\n' "$2" >&2
                  exit 1
                fi
              }

              expected=$(mktemp)
              printf '%s' "$linuxKeepassxcIniText" > "$expected"
              if ! cmp -s "$linuxKeepassxcIni" "$expected"; then
                echo "browser-policy-guards: the Linux KeePassXC ini artefact differs from lib.generators.toINI of its option value, which the darwin text relies on:" >&2
                diff -u "$linuxKeepassxcIni" "$expected" >&2 || true
                exit 1
              fi

              for platform in linux darwin; do
                if [ "$platform" = linux ]; then
                  text=$linuxKeepassxcIniText
                else
                  text=$darwinKeepassxcIniText
                fi
                expectLine "the $platform KeePassXC ini, [Browser]" "$(section Browser <<<"$text")" UnlockDatabase=true
                expectLine "the $platform KeePassXC ini, [Security]" "$(section Security <<<"$text")" LockDatabaseScreenLock=true
              done
              expectLine "the linux KeePassXC ini, [Security]" "$(section Security <<<"$linuxKeepassxcIniText")" LockDatabaseIdle=false
              noLine "the darwin KeePassXC ini, [Security]" "$(section Security <<<"$darwinKeepassxcIniText")" LockDatabaseIdle=false
              echo "browser-policy-guards ok: $report" > "$out"
            '';
      }
    );
}
