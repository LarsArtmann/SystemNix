# Pure-eval regression test for the split-horizon cloud domain
# (larsartmann.cloud alias zone — brainstorming 2026-09-30). Asserted against
# the REAL evo-x2 + rpi3-dns configurations (inputs.self) — no stubs, so this
# also guards the integrated host eval, not an isolated reconstruction.
#
#   1. dnsblockd carries cloud twin RECORDS on BOTH DNS hosts (no wildcard
#      record — explicit aliases by design), but the cloud zone is NOT a
#      closed localZone: since 2026-10-23 unknown cloud names FORWARD to the
#      encrypted upstreams (Unbound local-zone "transparent" semantics —
#      records win, misses resolve normally). home.lan stays closed.
#   2. Caddy mirrors every home.lan vHost under the cloud domain, plus a
#      cloud catch-all serving the branded 404 page (both zones).
#   3. TLS comes from the boot-minted dual-zone cert: vHosts reference
#      /run/dnsblockd-certs, the mint unit exists, orders itself before
#      Caddy, after sops-nix, and its SAN list covers both zones.
#   4. oauth2-proxy whitelists the cloud domain (post-login redirects from
#      *.larsartmann.cloud origins must pass the whitelist gate).
#   5. The NetBird client stays gated OFF (Phase 2 delivers the setup key)
#      and its port is registered in lib/ports.nix.
{
  pkgs,
  inputs,
  ...
}:
let
  home = "home.lan";
  cloud = "larsartmann.cloud";
  subdomains = (import ../platforms/common/dns-local.nix).localSubdomains;
  inherit ((import ../lib/ports.nix)) ports;
  lib = inputs.nixpkgs.lib;

  evox2 = inputs.self.nixosConfigurations.evo-x2.config;
  rpi3 = inputs.self.nixosConfigurations.rpi3-dns.config;
  cloudPublic = (import ../platforms/common/dns-local.nix).cloudPublicRecords;

  dnsRecords = evox2.services.dns-blocker.localRecords;
  zones = evox2.services.dns-blocker.localZones;
  vhosts = evox2.services.caddy.virtualHosts;
  mint = evox2.systemd.services.dnsblockd-cert-mint;
  tls = vhosts."auth.${home}".extraConfig;

  # True when every `handle_errors 404 { ... }` block of a vHost config
  # declares a `root *` between its own braces. The blocks hold no nested
  # brace, so each one ends at the first closing brace after its head.
  handlerDeclaresRoot =
    cfg:
    let
      blocks = builtins.tail (lib.splitString "handle_errors 404 {" cfg);
    in
    blocks != [ ]
    && builtins.all (block: builtins.match "[^}]*root [*] [^}]*[}].*" block != null) blocks;

  missingDnsRecords = builtins.filter (s: !dnsRecords ? "${s}.${cloud}.") subdomains;
  mirroredFrom = builtins.filter (s: vhosts ? "${s}.${home}" && !vhosts ? "${s}.${cloud}") subdomains;
  rpi3MissingCloud = builtins.filter (
    s: !rpi3.services.dns-blocker.localRecords ? "${s}.${cloud}."
  ) subdomains;
  # Public hosts pinned as explicit records (see dns-local.nix
  # cloudPublicRecords): auth is load-bearing (its alias twin would shadow
  # the public pbx record — found live 2026-10-12); netbird/relay are
  # redundant since the 2026-10-23 boundary drop (forwarding answers them)
  # but stay pinned as explicit intent.
  missingPublicCloud = builtins.filter (
    s: !(dnsRecords ? "${s}.${cloud}.") || dnsRecords."${s}.${cloud}." != cloudPublic.${s}
  ) (builtins.attrNames cloudPublic);
  rpi3MissingPublicCloud = builtins.filter (
    s:
    !(rpi3.services.dns-blocker.localRecords ? "${s}.${cloud}.")
    || rpi3.services.dns-blocker.localRecords."${s}.${cloud}." != cloudPublic.${s}
  ) (builtins.attrNames cloudPublic);
  rpi3ZonesOk =
    rpi3.services.dns-blocker.localZones == [
      "${home}."
    ];

  # Per-host records (dns-local.nix hostRecords): every host must be in both
  # resolvers' local records with its own address, and no host may also be a
  # service subdomain (the exact record would then shadow the service).
  inherit ((import ../platforms/common/dns-local.nix)) hostRecords;
  hostNames = builtins.attrNames hostRecords;
  shadowedHosts = builtins.filter (h: builtins.elem h subdomains) hostNames;
  hostsNotOnEvox2 = builtins.filter (
    h: !(dnsRecords ? "${h}.${home}.") || dnsRecords."${h}.${home}." != hostRecords.${h}
  ) hostNames;
  hostsNotOnRpi3 = builtins.filter (
    h:
    !(rpi3.services.dns-blocker.localRecords ? "${h}.${home}.")
    || rpi3.services.dns-blocker.localRecords."${h}.${home}." != hostRecords.${h}
  ) hostNames;
  # Hosts whose address another host record names too: one address, one host.
  hostsSharingAddress = builtins.filter (
    h: builtins.length (builtins.filter (other: hostRecords.${other} == hostRecords.${h}) hostNames) > 1
  ) hostNames;

  checks = [
    {
      # 2026-10-23 invariant: home.lan closed, cloud zone GONE from the
      # closed boundaries (records + forwarding instead — the NXDOMAIN
      # burn class and the MX defect died with the boundary; re-adding
      # it needs a conscious revert of this pin and the rationale in
      # dns-blocker-config.nix).
      ok =
        zones == [
          "${home}."
        ];
      msg = "evo-x2 dnsblockd localZones must be home.lan ONLY — the cloud zone rides records + forwarding (adding it back re-opens the NXDOMAIN/MX burn class)";
    }
    {
      ok =
        !builtins.elem "${cloud}." zones && !builtins.elem "${cloud}." rpi3.services.dns-blocker.localZones;
      msg = "the cloud zone must NOT be a closed localZone on either host (records win, misses forward — since 2026-10-23)";
    }
    {
      ok = missingDnsRecords == [ ];
      msg = "subdomains missing cloud DNS records: ${toString missingDnsRecords}";
    }
    {
      ok = rpi3MissingCloud == [ ] && rpi3ZonesOk;
      msg = "rpi3-dns failover parity broken: missing ${toString rpi3MissingCloud}";
    }
    {
      ok = missingPublicCloud == [ ] && rpi3MissingPublicCloud == [ ];
      msg = "cloudPublicRecords drift (evo-x2: ${toString missingPublicCloud}, rpi3: ${toString rpi3MissingPublicCloud}) — auth's alias twin would shadow the public pbx record";
    }
    {
      # 2026-12-10: hostRecords are merged LAST on both resolvers, so
      # kaby.home.lan answers kaby's own address instead of the *.home.lan
      # wildcard, and a failover to rpi3-dns changes nothing for it.
      ok = shadowedHosts == [ ] && hostsNotOnEvox2 == [ ] && hostsNotOnRpi3 == [ ];
      msg = "hostRecords drift (also a subdomain: ${toString shadowedHosts}; missing or wrong on evo-x2: ${toString hostsNotOnEvox2}, on rpi3-dns: ${toString hostsNotOnRpi3})";
    }
    {
      # 2026-12-11: one address, one host. Two host records sharing an
      # address would answer both names with one machine, and nothing else
      # in the tree would notice a copied row (kaby was the first record
      # added beside rpi3-dns).
      ok = hostsSharingAddress == [ ];
      msg = "hostRecords: one address, one host is broken by ${toString hostsSharingAddress}";
    }
    {
      ok = mirroredFrom == [ ];
      msg = "home.lan vHosts without cloud mirror: ${toString mirroredFrom}";
    }
    {
      ok = vhosts ? "https://*.${cloud}";
      msg = "cloud catch-all vHost missing";
    }
    {
      # 2026-10-07: the catch-alls serve a real 404 page (was: redirect to
      # dash). A builtins.match pattern must cover the whole config; `.`
      # crosses newlines. A reintroduced redir breaks the contract the gatus
      # "Caddy Catch-All 404" check enforces at runtime.
      ok =
        let
          homeCatchAll = vhosts."https://*.${home}".extraConfig or "";
          cloudCatchAll = vhosts."https://*.${cloud}".extraConfig or "";
          serves404Page =
            cfg: builtins.match ".*error 404.*" cfg != null && builtins.match ".*handle_errors.*" cfg != null;
          redirectsToDash = cfg: builtins.match ".*redir.*dash.*" cfg != null;
        in
        serves404Page homeCatchAll
        && serves404Page cloudCatchAll
        && !redirectsToDash homeCatchAll
        && !redirectsToDash cloudCatchAll;
      msg = "catch-alls must serve the 404 page (error 404 + handle_errors), not redirect to dash";
    }
    {
      # 2026-12-20: the catch-alls' 404 handler declares its own root. A
      # handle_errors route belongs to the whole listener and answers every
      # site that raises a 404 without a handler of its own (knowledge,
      # catalog, the ai-meter viewer). Rendered without a root until this
      # date, it served the erroring site's index page under the 404. The VM
      # test knowledge-graph-vm pins the served body; this pins the config.
      ok =
        handlerDeclaresRoot vhosts."https://*.${home}".extraConfig
        && handlerDeclaresRoot vhosts."https://*.${cloud}".extraConfig;
      msg = "a catch-all's handle_errors 404 block must declare its own root: it answers the sites that have no handler of their own";
    }
    {
      # The legacy alerts alias used to ride the catch-all redirect; with
      # the catch-all serving 404s it needs its own vHost in BOTH zones.
      ok = vhosts ? "alerts.${home}" && vhosts ? "alerts.${cloud}";
      msg = "legacy alerts alias vHosts missing (the catch-all no longer redirects)";
    }
    {
      ok = builtins.match ".*tls /run/dnsblockd-certs/server.crt.*" tls != null;
      msg = "vHosts do not reference the minted dual-zone cert";
    }
    {
      ok = mint != null && builtins.elem "caddy.service" mint.before;
      msg = "dnsblockd-cert-mint not ordered before caddy";
    }
    {
      ok = mint != null && builtins.elem "sops-nix.service" mint.after;
      msg = "dnsblockd-cert-mint must start after sops-nix (reads CA secrets)";
    }
    {
      ok = mint != null && builtins.match ".*DNS:\\*\\.${cloud}.*" (mint.script or "") != null;
      msg = "mint SAN list does not cover *.${cloud}";
    }
    {
      ok = builtins.elem ".${cloud}" (evox2.services.oauth2-proxy.extraConfig.whitelist-domain or [ ]);
      msg = "oauth2-proxy whitelist missing the cloud domain";
    }
    {
      # Phase 2 flipped 2026-10-06: the sops setup key exists
      # (platforms/nixos/secrets/netbird.yaml) and the pbx provisioner is
      # green — the client must now be ON.
      ok = evox2.services.netbird-client.enable or false;
      msg = "netbird client must be ON (Phase 2 flipped 2026-10-06: sops netbird_setup_key present, pbx provisioner green)";
    }
    {
      # Positive surface probe: the pinned nixpkgs client module shape
      # (services.netbird.clients.<name> + login.setupKeyFile) must accept
      # the gated config when enabled — catches option renames that a
      # disabled mkIf would silently hide.
      ok =
        let
          enabled =
            (inputs.self.nixosConfigurations.evo-x2.extendModules {
              modules = [ { services.netbird-client.enable = true; } ];
            }).config;
        in
        enabled.services.netbird.clients ? evox2
        && enabled.services.netbird.clients.evox2.port == ports.netbird
        && (enabled.systemd.services ? "netbird-evox2-login")
        # routing-peer wiring: without "both", VPN→LAN forwarding (server
        # arm: ip_forward) and LAN-local P2P answers on the 100.x address
        # (client arm: loose rp_filter) both silently break
        && (enabled.services.netbird.useRoutingFeatures or null) == "both"
        # management URL rides the NB_MANAGEMENT_URL env var (wrapper maps
        # NB_* env onto CLI flags); netbird >=0.80 parses ManagementURL as a
        # url.URL OBJECT — a string in the `config` fragment crashes the
        # daemon at startup (2026-10-06 phase-2 flip incident)
        && enabled.services.netbird.clients.evox2.environment ? "NB_MANAGEMENT_URL"
        && !(enabled.services.netbird.clients.evox2.config ? "ManagementUrl");
      msg = "netbird client module surface mismatch (services.netbird.clients)";
    }
    {
      # 2026-10-29 leverage pass pins: the local metrics endpoint (netbird
      # >=0.67 fragment keys, PascalCase Go field names — source-verified
      # v0.81.0) + the parameterized instance name (evox2 default; the
      # hostName-derived default was REJECTED — renaming moves
      # /var/lib/netbird-<name> and orphans the enrolled dashboard peer).
      # The metrics endpoint is the 2026-10-17 8h-outage blind-spot signal:
      # regression here goes back to daemon-alive-but-invisible.
      ok =
        let
          enabled =
            (inputs.self.nixosConfigurations.evo-x2.extendModules {
              modules = [ { services.netbird-client.enable = true; } ];
            }).config;
          renamed =
            (inputs.self.nixosConfigurations.evo-x2.extendModules {
              modules = [
                {
                  services.netbird-client.enable = true;
                  services.netbird-client.name = "rpi3";
                }
              ];
            }).config;
          netbirdPorts = (import ../lib/ports.nix).ports;
        in
        # fragment keys present + registered non-ocis-band port
        enabled.services.netbird.clients.evox2.config ? "LocalMetricsEnabled"
        && enabled.services.netbird.clients.evox2.config.LocalMetricsEnabled == true
        && enabled.services.netbird.clients.evox2.config ? "LocalMetricsAddress"
        &&
          builtins.match "127.0.0.1:9465" enabled.services.netbird.clients.evox2.config.LocalMetricsAddress
          != null
        && netbirdPorts ? netbird-metrics
        && netbirdPorts.netbird-metrics == 9465
        # gatus mesh-connection check rides the registry entry (anchored
        # pair: presence-with-1 + explicit-0 negative leg)
        && enabled.services.integration.netbird.checks != [ ]
        && builtins.any (
          c: c.url or null == "http://127.0.0.1:9465/metrics"
        ) enabled.services.integration.netbird.checks
        # daemon restarts on fragment-only changes (nixpkgs wires no
        # restartTriggers — source-verified pinned rev)
        && enabled.systemd.services."netbird-evox2".restartTriggers != [ ]
        # login-unit dependency render pin (2026-10-15 dangling-Require
        # incident): the oneshot must Require ONLY the daemon — the
        # nixpkgs doc-example systemdDependencies value (sops-install-
        # secrets.service, not-found in this flake's activation-script
        # sops mode) must never return; also the 2min start bound
        && (enabled.systemd.services."netbird-evox2-login".requires or null) == [ "netbird-evox2.service" ]
        && (enabled.systemd.services."netbird-evox2-login".after or [ ]) == [ "netbird-evox2.service" ]
        && enabled.systemd.services."netbird-evox2-login".serviceConfig.TimeoutStartSec == "2min"
        # name parameterization: the suffix flows into unit + fragment paths
        && (renamed.services.netbird.clients ? rpi3)
        && (renamed.systemd.services ? "netbird-rpi3-login")
        && renamed.services.netbird.clients.rpi3.config.LocalMetricsEnabled == true;
      msg = "netbird local-metrics/name-parameterization surface mismatch (2026-10-29 leverage pass)";
    }
    {
      ok = ports.netbird == 51820;
      msg = "netbird port not registered in lib/ports.nix";
    }
  ];

  failed = builtins.filter (c: !c.ok) checks;
in
if failed != [ ] then
  pkgs.runCommand "cloud-domain-test" { } ''
    echo "cloud-domain regression failures:"
    # A message is shell-quoted as one argument: an apostrophe in it used to
    # end the quoted echo and print a bash parse error instead (2026-12-20).
    ${builtins.concatStringsSep "\n" (map (c: "echo ${lib.escapeShellArg " - ${c.msg}"}") failed)}
    exit 1
  ''
else
  pkgs.runCommand "cloud-domain-test" { } ''
    echo "split-horizon cloud domain: DNS both hosts, Caddy mirror, dual-zone cert, oauth2 whitelist, netbird client enabled OK" > $out
  ''
