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
        report = {
          passkeys = settings.passkeys or null;
          passkeysFallback = settings.passkeysFallback or null;
          wrappedExtensions = lib.attrNames wrapped;
          rejectedLnaEntries = rejected;
          inherit heliumPolicyTwin;
        };
        ok =
          report.passkeys == true
          && report.passkeysFallback == true
          && wrapped == { }
          && rejected == [ ]
          && !heliumPolicyTwin;
      in
      {
        checks.browser-policy-guards =
          pkgs.runCommand "browser-policy-guards"
            {
              report = builtins.toJSON report;
              pass = builtins.toJSON ok;
            }
            ''
              if [ "$pass" != true ]; then
                echo "browser-policy-guards: the rendered browser policies are wrong: $report" >&2
                exit 1
              fi
              echo "browser-policy-guards ok: $report" > "$out"
            '';
      }
    );
}
