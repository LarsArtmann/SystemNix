# DNS Blocker - Declarative DNS with ad blocking and block pages
# Uses dnsblockd (embedded sdns recursive resolver + Go HTTP server for block pages)
#
# Coverage: ~4M+ unique domains across 23 blocklists
# - Ads, malware, phishing, scams, fakenews, gambling, porn, social trackers
# - DNS-over-HTTPS/VPN/TOR/Proxy bypass prevention
# - Native telemetry: Apple, Amazon, Samsung, Xiaomi, Huawei, LG WebOS,
#   Oppo/Realme, Roku, Vivo, Windows/Office, TikTok
# - DGA/NRD blocking, anti-piracy, NSFW, social, gambling, URL shorteners
# - Dynamic DNS, badware hosters, safesearch enforcement
#
# Blocklists are shared with rpi3-dns via platforms/common/dns-blocklists.nix
# Local DNS records are in platforms/common/dns-local.nix
# DNS resolution: forwarded via DNS-over-TLS to Cloudflare + Quad9 — a
# deliberate choice (filtered upstream, no root-server exposure). Root
# recursion WORKS without forwarders since dnsblockd 8e598c01 (T299,
# resolver seams wired; deployed with lock rev f625cfee 2026-09-30) — drop
# the forwarders block only if a future owner decision wants full recursion.
{
  config,
  lib,
  ...
}:
let
  inherit (config.networking) domain;
  inherit (config.networking.local)
    blockIP
    subnet
    virtualIP
    cloudDomain
    ;
  blocklists = import ../../common/dns-blocklists.nix;
  inherit (import ../../../lib/default.nix lib) ports;
  dnsLocal = import ../../common/dns-local.nix;
  lanIP = builtins.head config.networking.interfaces.eno1.ipv4.addresses;
  serverIP = lanIP.address;
in
{
  services = {
    dns-blocker = {
      enable = true;

      inherit blockIP;
      blockPort = 80;
      blockTLSPort = 443;
      blockInterface = "eno1";
      blockIPPrefix = 24;
      statsPort = ports.dns-blocker-stats;
      # evo-x2 has the pool (rpi3 does not) — the allowlist pool-copy leg
      # (dnsblockd-allowlist-backup, 02:55 daily) is host-opt-in.
      allowlistBackup.enable = true;

      # Caddy reverse-proxies dnsblock.${domain} to the loopback stats API;
      # trust its X-Forwarded-For so the audit log records the real LAN
      # client instead of 127.0.0.1. Spoof-safe: 127.0.0.1 is the stats
      # bind address, so only Caddy (and root-local processes) can connect.
      trustedProxies = [ "127.0.0.1" ];

      inherit (blocklists)
        blocklists
        whitelist
        extraDomains
        categories
        ;

      enableDNSSEC = true;

      # DoS belt: per-client-IP token bucket (50 q/s, burst 100). A single
      # runaway client (browser prefetch storm, misconfigured app) must not
      # be able to starve the sole LAN resolver. The wrapper default stays 0
      # (upstream-matching) — this is an evo-x2 stance; rpi3's failover
      # instance stays unlimited until it ever serves standalone.
      dnsRateLimitPerSec = 50;
      dnsRateLimitBurst = 100;

      # Owner decision 2026-11-29 ("full tracking"): the top rung. Every row
      # carries its queried domain (30d retention), and HTTP flows through the
      # dnsblockd listeners also store request headers (secrets redacted) and
      # request/response bodies up to 1 MiB each. rpi3-dns keeps the module
      # default. Decision memo: docs/services/dnsblockd-tracking-dial.md
      trackingMode = "FULL";

      # Household device registry — named attribution in Top Clients,
      # per-device pause, device-scoped temp-allows. Inventory 2026-09-30
      # (/proc/net/arp + repo knowledge). CORRECTED 2026-10-28: this comment
      # used to promise owner-confirm markers for unknown identities — both
      # were resolved since (pixel6 decommissioned 2026-10-01, .62 confirmed
      # as the MacBook 2026-10-04), so NO unverified entry remains here and a
      # future unknown must get a fresh marker rather than inheriting this
      # claim. The VRRP virtualIP (.53) and blockIP (.200) are NOT devices.
      devices = [
        {
          id = "evo-x2";
          name = "evo-x2 (this host)";
          ips = [ "192.168.1.150" ];
        }
        {
          id = "rpi3-dns";
          name = "Raspberry Pi 3 (DNS failover)";
          ips = [ "192.168.1.151" ];
        }
        {
          id = "lan-router";
          name = "LAN Router / Gateway";
          ips = [ "192.168.1.1" ];
        }
        {
          # Identity CONFIRMED by owner 2026-10-04: .62 is Lars's MacBook
          # Air. The 2026-09-30 ARP inventory guessed "LG TV SSCR2" by
          # elimination — but that TV is evo-x2's DP-2 monitor (niri
          # outputs), and the Realtek NIC (00:e0:4c:…) is the Mac's USB
          # ethernet adapter. Wi-Fi IPs (Apple OUI) are NOT covered: add
          # that IP here too if the Mac roams, or it shows as a raw row.
          id = "macbook";
          name = "MacBook Air";
          ips = [ "192.168.1.62" ];
        }
        {
          # The second x86 box (2026-12-10). Its address is the one both
          # resolvers publish for it (dns-local.nix hostRecords).
          id = "kaby";
          name = "kaby (home server)";
          ips = [ dnsLocal.hostRecords.kaby ];
        }
        {
          # The Latitude E5450 laptop (2026-12-11). Its address is the lease
          # the router hands it, published as its record (dns-local.nix
          # hostRecords).
          id = "broadwell";
          name = "broadwell (laptop)";
          ips = [ dnsLocal.hostRecords.broadwell ];
        }
      ];
      users = [
        {
          name = "Lars";
          devices = [
            "evo-x2"
            "macbook"
          ];
        }
      ];

      # Forward via DNS-over-TLS to trusted resolvers. Root recursion WORKS
      # without forwarders since upstream 8e598c01 (T299) — these are a
      # deliberate owner choice, not a workaround. Local zones, blocklists,
      # and ACLs are still handled by dnsblockd before forwarding.
      dnsForwarders = [
        "tls://1.1.1.1:853"
        "tls://9.9.9.9:853"
      ];

      # Temporarily allow all DNS queries (disable blocking)
      # Set to true to bypass all DNS blocking
      tempAllowAll = false;

      # Local DNS records: home.lan zone with all service subdomains.
      # LIVE 2026-10-12: the *.home.lan wildcard record makes UNKNOWN names
      # resolve to the server so Caddy's catch-all answers them with a real
      # 404 page. The wildcard was configured-but-dead 2026-10-07 → 2026-10-12
      # (dnsblockd's LocalZoneStore was exact-match only — a `*.` key was
      # stored as a literal name no query could hit, so unknown names
      # NXDOMAINed before reaching Caddy); fixed upstream in dnsblockd
      # d5a22a4b (RFC 4592 wildcard lookup + query-name owner synthesis),
      # live-verified end-to-end the same day (unknown name → A answer with
      # synthesised owner → Caddy 404 branded page; apex and exact records
      # still win; AAAA on an A-only wildcard still NXDOMAINs at the zone
      # boundary). NB (CORRECTED 2026-10-28): the original note here said LAN
      # clients with `search home.lan` also resolve
      # <anything>.<failed-tld>.home.lan through the wildcard. The managed
      # resolv.conf DROPPED that `search` line on 2026-10-17
      # (platforms/common/dns-resolver.nix:35-41, deliberate), so NixOS hosts
      # no longer complete bare labels; clients outside this repo (the Mac,
      # DHCP guests) may still carry it and will still reach the wildcard
      # that way. The cloud
      # zone stays wildcard-free BY DESIGN (explicit records only, one
      # namespace for the VPN alias set — not a tooling limitation; the
      # old "sdns ignores wildcard local records" reasoning was wrong: the
      # limit lived in LocalZoneStore, which now supports wildcards).
      localRecords =
        builtins.listToAttrs (
          map (subdomain: {
            name = "${subdomain}.${domain}.";
            value = serverIP;
          }) dnsLocal.localSubdomains
        )
        // {
          "*.${domain}." = serverIP;
          "${domain}." = serverIP;
        }
        # Split-horizon alias zone (brainstorming 2026-09-30): the same
        # service set under the cloud domain so VPN clients get one
        # namespace everywhere. Explicit records only — no wildcard entry
        # (a wildcard WOULD work since dnsblockd d5a22a4b, but explicit
        # aliases beat typos silently landing on the catch-all page).
        # ZONE POLICY (2026-10-23, offline-proven against the live engine):
        # the cloud zone is NOT registered in localZones below — records
        # win (Unbound local-data semantics hold regardless of zone
        # registration), and unknown cloud names FORWARD to the encrypted
        # upstreams instead of NXDOMAINing. That is Unbound local-zone
        # "transparent" behaviour, and it kills the closed-zone burn class
        # at its root: the 2026-10-02 netbird/relay and 2026-10-12 auth
        # NXDOMAINs, and the live MX defect (LAN/VPN senders could not
        # resolve the larsartmann.cloud mail exchanger — probed rcode=3
        # 2026-10-23). New public cloud names now answer via upstream with
        # NO cloudPublicRecords mirror; typos still die (public authority
        # NXDOMAINs names that do not exist). home.lan stays a CLOSED zone:
        # genuinely private, must never leak upstream.
        // builtins.listToAttrs (
          map (subdomain: {
            name = "${subdomain}.${cloudDomain}.";
            value = serverIP;
          }) dnsLocal.localSubdomains
        )
        // {
          "${cloudDomain}." = serverIP;
        }
        # Public hosts that must NOT be shadowed by the alias twins above
        # (see dns-local.nix cloudPublicRecords). auth is LOAD-BEARING:
        # "auth" is also a localSubdomain, so its alias twin would shadow
        # the public pbx record (found live 2026-10-12 — LAN/VPN browsers
        # hit the wrong box and every pbx gate login from the LAN died);
        # the explicit entry wins. netbird/relay are redundant-but-kept
        # since the 2026-10-23 boundary drop (forwarding answers them
        # identically) — they document intent and pin the answers offline.
        // lib.mapAttrs' (
          sub: ip: lib.nameValuePair "${sub}.${cloudDomain}." ip
        ) dnsLocal.cloudPublicRecords
        # Hosts that are not this one (dns-local.nix hostRecords): each
        # resolves to the address it owns, and the exact record wins over the
        # *.home.lan wildcard above. Merged last so nothing can shadow it.
        // lib.mapAttrs' (
          host: ip: lib.nameValuePair "${host}.${domain}." ip
        ) dnsLocal.hostRecords;
      # Closed NXDOMAIN boundaries — home.lan ONLY. The cloud zone rides
      # records + forwarding (see the alias-zone comment above); it must
      # NOT reappear here without re-accepting the closed-zone burn class
      # (pinned by tests/test-cloud-domain.nix since 2026-10-23).
      localZones = [
        "${domain}."
      ];
      allowedNetworks = [
        "127.0.0.0/8"
        "::1/128"
        "${config.networking.local.subnet}"
        "100.64.0.0/10"
      ];
      dnsIPv6Enabled = false; # evo-x2 has no global IPv6

      # Native OIDC SSO for the dashboard via Pocket ID (passkeys).
      # Client secret is bridged by the dnsblockd-oidc-secret oneshot from
      # Pocket ID's client-secrets provisioning; audit entries record the
      # signed-in identity. The Bearer token was RETIRED 2026-08-21: SSO is
      # the only dashboard credential (decision: no LAN bypass — one passkey
      # per 12h everywhere; DMS widget waits for Pocket ID machine creds).
      oidcIssuerURL = "https://auth.${domain}";
      oidcClientID = "dnsblockd";
      oidcRedirectURL = "https://dnsblock.${domain}/auth/oidc/callback";
      oidcButtonText = "Sign in with Pocket ID";

      # Reverse-proxy temp-allowed domains so "Continue to site" works
      # without waiting for the browser's cached block IP to expire.
      # CA cert/key are trusted via security.pki.certificates below.
      proxyEnabled = true;
      proxyConnectTimeout = "10s";
      proxyUpstreamDNS = [
        "1.1.1.1:53"
        "9.9.9.9:53"
      ];

      # ── Gateway mode (ADR-0011 DNS-lie capture) — owner enablement 2026-11-06 ──
      # The lie points at blockIP (.200): the block-page/splice TLS listener
      # already answers there (caddy holds .150), so the widened splice rides
      # the EXISTING listener — no new port, no new bind. The lan range
      # widens the SSRF floor so spliced flows can dial split-horizon/
      # hairpin LAN destinations. The DoH preset keeps configured devices
      # from routing encrypted DNS around the capture (DNS-tier guard; the
      # firewall leg from the upstream bypass matrix does not apply here —
      # evo-x2 is NOT the LAN router, it only sees traffic the lie steers
      # onto it).
      # Consequences accepted + documented in docs/services/dnsblockd.md:
      # by-name non-TLS protocols (SSH to public hosts) refuse loudly; the
      # HOST therefore resolves through the rpi3 failover peer first
      # (dns-resolver.nix) so operator git-over-SSH keeps working — capture
      # is for the household, not the box that deploys this config; and
      # rpi3-dns keeps the gateway OFF (failover = truth = capture gap, the
      # same asymmetry as the scoped filter proxy).
      # atewayEnabled = ;
      gatewayIpv4 = blockIP;
      gatewayLanRanges = [ subnet ];
      gatewayBlockExternalDoh = true;

      # ── Decrypt overlay (ADR-0021) — owner enablement 2026-11-07 ("MITM
      # myself"): URL-level capture for the two CA-ENROLLED devices only.
      # evo-x2 + macbook trust the dnsblockd CA (cert-trust module: Firefox
      # policy + NSS import on the host; macOS keychain import 2026-08-22 on
      # the Mac). The Pixel6 is deliberately ABSENT: Android Chrome ignores
      # user-installed CA certs for browsing — decrypt would break the
      # phone's TLS outright, it stays flow-spliced. Devices list non-empty
      # = single-operator posture (unlisted clients splice, never terminate).
      # Domains: single-label TLD suffixes (filterdomain walks parent labels,
      # so "com" matches every *.com host) = decrypt ALL general browsing for
      # the two enrolled devices; excludes stay empty — the escape hatch for
      # pinned apps / bot-walled origins (SearXNG engine fix is the queued
      # DNS-allowlist row, NOT this list). While rpi3-first resolver order
      # stands (dns-resolver.nix), evo-x2 itself only falls into capture
      # during rpi3-down windows — the overlay then decrypts cleanly instead
      # of PNA-breaking (with the LNA policy from cert-trust armed).
      gatewayDecryptDomains = [

      ];
      gatewayDecryptDevices = [
      ];
      gatewayDecryptExcludeDomains = [ ];
    };

    dnsblockd-cert-trust = {
      enable = true;
      caCertPath = config.sops.secrets.dnsblockd_ca_cert.path;
      # LNA fix for the lie (2026-11-07 github-assets class): reclassify the
      # block IP as public so Chromium (Helium) renders lied subresources —
      # without this, splice AND decrypt postures both ERR_FAILED. The CIDR
      # form is required: Chromium 158 rejects the bare "<ip>=public" entry
      # with "Value doesn't match format" (the override was inert until
      # 2026-12-06); "<ip>/32=public" reads OK.
      localNetworkAccessOverrides = [ "${blockIP}/32=public" ];
    };

    dns-failover = {
      enable = true;
      inherit virtualIP;
      interface = "eno1";
      priority = 100;
      routerID = 53;
      subnetPrefix = 24;
      passwordFile = config.sops.templates."dns-failover-env".path;
    };
  };

  # Caddy serves a catch-all for the split-horizon cloud zone too, but that
  # zone is explicit-record only BY DESIGN (one namespace for the VPN alias
  # set; unknown cloud names forward upstream rather than landing on the 404
  # page). Paired-ness is therefore required for home.lan and explicitly
  # waived here for the cloud domain — see modules/nixos/services/
  # dns-caddy-wildcard-audit.nix.
  services.dns-caddy-wildcard-audit = {
    extraPairedDomains = [ cloudDomain ];
    allowCatchAllWithoutWildcard = [ cloudDomain ];
  };

  security.pki.certificates = [
    ''
      -----BEGIN CERTIFICATE-----
      MIIFSzCCAzOgAwIBAgIUDqspDh2XW/f9Souz6bcD+o2XNzYwDQYJKoZIhvcNAQEL
      BQAwLTEUMBIGA1UECgwLRE5TIEJsb2NrZXIxFTATBgNVBAMMDGRuc2Jsb2NrZC1D
      QTAeFw0yNjA0MTUyMDM5NTFaFw0zNjA0MTIyMDM5NTFaMC0xFDASBgNVBAoMC0RO
      UyBCbG9ja2VyMRUwEwYDVQQDDAxkbnNibG9ja2QtQ0EwggIiMA0GCSqGSIb3DQEB
      AQUAA4ICDwAwggIKAoICAQCmvcU/AZkvI+HjHceuiwDHeGWKpHDX7JTmNwX5qjHL
      H+h6KLW6HfnHEyK95uSNd+yVf9ElWm6SpRS6CqgtGgpcJd+LZz3CJIeVGxl9RElw
      hK2HO6dglKVNQ9cLNfDiAEX3yoK3s6WnALiOxbb+0TKjkthMvOoIUDRfHk1pos+z
      Opyt8UQutHHW/21b+HKK0l9BIQCTh3Z2+psD4HlD5Vr8aVIsNFz2WCDoo3sDcHGh
      O4OnPC4kXBs4niehufYxb50LO2aXsHK5drCi5RKldtleIoRmOkahLHMqdyyd2Cni
      kYuiVNZAc48KbogUylXW0RUPwy4WlSGrOLyNUQMPrv5hm8ssALiYQUJDgBXpNIY2
      O85BJz19PIlNuhQfHgYZtslJLyw3S8ysC374QHuD3ujEaXAo1YvXerYjMhGx9Iaq
      uOL0IVk9rEP6zgJFD8rFiUg4DYL0geaW9OxLB6B7xsyBxTdvCAfqw3H0zC/9qh2D
      AdWX/tTjSMkg1veCFSajWHJgSZ5ifWuupeoGwmCIt+/D5hGlu3/W1vHu/35Lpi38
      ztaLZSbVSt6fPgLkSbvJsCl4c5rAfVFJjEfAOYPqJIsCLiFqk1VbPl+Hq8BhFpM5
      Mmq6flA1saBeGTWjX4WA8jFYoWo9vIiKEk5Vhu4flS5SuqFDNFzjg4tnrGpc0auK
      1QIDAQABo2MwYTAdBgNVHQ4EFgQUBinFT/s3XD7Yev2b7n0lN4x6+wQwHwYDVR0j
      BBgwFoAUBinFT/s3XD7Yev2b7n0lN4x6+wQwDwYDVR0TAQH/BAUwAwEB/zAOBgNV
      HQ8BAf8EBAMCAYYwDQYJKoZIhvcNAQELBQADggIBACjMqd5/Hm3Z+E7umhFmJ+1U
      t8kDoK8QS5GyUY2LKh5mcnYhO875Dtf/PCqwkZPD/BUNULQkzIe6TTJS1zBNx9LJ
      UyCpTQgLnFPY14uAX8PtWs17v8RmMw5l1GA+qLTJUbtKFOke473XRLbUyTgojVcv
      qoGXDyWQCfyFyB0JCpvLnn8EvIkJqHjdOpYSBurhyvbe0TGTExGCAqJU8RquSbkZ
      Yzh+irQOTPAVqcfollcYyHmNmsBO15AH546XQ+/zZbyy+V+y/Edu2yiw7jlGO7ns
      /I0aIzxEqjYoc+97C8Z51ghpbMGxt21nZDFHG5VaarOAYmPog6eYdY9c+kIDXQy5
      OBr5DW9yQdygwrFGO/7G3IfagFAvBFh0eYdb7fLSjALZ10rXpW5cLF4I+JYPpIAF
      Xj0aM0p1W5PUkoaoX/GiqGa16zWIkKOzweSBaoujMG+ECwj7FJ/9pBambugLzLHj
      TIEv0cruwnVH3b2xB7xlJxG+xqOZc9dzwVJBuQrxGy9sBKRkVhZ1jTYpZHiMXkOy
      FfCJC+loveVYUATxtcDodFKdkrPcbRuePq5Gc5hhz6spclnpqU51sNIT9WbnzcNX
      lYZb3Fj7sC81t6Q79iJT0tZYIArAlEuFIMS3gpkJ9OmYnvolhguNYEWOl0DyQomY
      p1rA+kCu1d6iiQ3gN2va
      -----END CERTIFICATE-----
    ''
  ];
}
