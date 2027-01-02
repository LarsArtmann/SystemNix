{
  localSubdomains = [
    "auth"
    "immich"
    "paperless"
    "paperless-facts"
    "forgejo"
    "dash"
    "signoz"
    "tasks"
    "crm"
    "status"
    "seo"
    "daily"
    "logs"
    "monitor"
    "discordsync"
    "overview"
    "renamer"
    "history"
    "alerts"
    "dnsblock"
    "dnsblockd"
    "search"
    "banksync"
    "graph"
    "timers"
    "cv"
    "inbox"
    "tq"
    "rss"
    "mr-sync"
    "geo"
    "health"
    "catalog"
    "nsfw"
    "index"
    "emeet-pixyd"
    "llama"
    "cloud"
    "journal"
    "map"
    "timesheets"
    "invoices"
    "bn"
    "cvagent"
    "audiblesync"
    "discover"
    "problems"
    "ai-meter"
    "ai-meter-api"
    "quotaboard"
    "reports"
    "pimsync"
    "summit-planner"
    "knowledge"
    "parca"
    "nextd"
    "hass"
    "tracking-papers"
    "hydra"
    "ciview"
    "storbi"
    "tv"
    "lead-engine"
    "grimmory"
    "stargazer-log"
    "gmbhg"
    "contracts"
    "legal-graph"
    "inventory"
    "depgraph"
  ];

  # Public hosts living UNDER the split-horizon cloud zone. dnsblockd is
  # NOT a closed boundary since 2026-10-23: the cloud zone rides alias twin
  # records (Unbound local-data semantics hold regardless of zone
  # registration) + FORWARDING for unknown names (local-zone "transparent",
  # offline-proven against the live engine) — the closed-zone NXDOMAIN burn
  # class (2026-10-02 netbird/relay, 2026-10-12 auth) and the live MX defect
  # died with the boundary. See dns-blocker-config.nix for the full policy.
  cloudPublicRecords = {
    netbird = "46.62.241.133";
    relay = "46.62.241.133";
    # The pbx Pocket ID (pbx-artmann SSO, 2026-10-12). Same shadow class as
    # netbird/relay but with a twist: "auth" is ALSO a localSubdomain (the
    # evo-x2 Pocket ID at auth.home.lan), so the alias zone maps
    # auth.larsartmann.cloud -> evo-x2 — where nothing serves that origin —
    # while the public record points at the pbx. LAN/VPN browsers would hit
    # the wrong box and every pbx gate login from the LAN dies (found
    # 2026-10-12, TODO §38 row 1). cloudPublicRecords wins over the alias
    # zone (the // chain in dns-blocker-config.nix), so this entry repoints
    # the cloud name at the pbx IdP without touching auth.home.lan.
    auth = "46.62.241.133";
  };

  # Hosts of the LAN that are not evo-x2, by name: the address each one owns.
  # A service subdomain (the list above) resolves to evo-x2; a host record
  # resolves to the host itself, and the exact record wins over the
  # `*.home.lan` wildcard. Both dnsblockd instances (evo-x2 and rpi3-dns)
  # merge this LAST, and the host's own interface configuration reads its
  # address from here, so one line is the whole truth about where a machine
  # is. A name must never be in both lists: the exact record would shadow the
  # service (pinned by tests/test-cloud-domain.nix since 2026-12-10).
  hostRecords = {
    kaby = "192.168.1.152";
    # A static configuration of the laptop's wired connection (owner ruling
    # 2026-12-12: the address must not depend on a lease): the profile
    # `broadwell-lan` takes it from here, and both dnsblockd nodes serve
    # it once they run a generation that carries it
    # (docs/services/broadwell.md).
    broadwell = "192.168.1.47";
    # The rooted LG television on the desk (webOS 6.5.3), on the Wi-Fi by the
    # owner's ruling of 2026-12-18. The name is `television`: `tv` is the
    # connector of evo-x2 that drives the same screen (DP-2) and the subdomain
    # of its dashboard. docs/services/lg-tv.md.
    television = "192.168.1.10";
  };
}
