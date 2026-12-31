let
  # SOURCE OF TRUTH MOVED TO GITHUB pinned-commit raw (2026-11-24, third
  # mirror burn): the GitLab mirror served (1) oscillating snapshots at a
  # pinned commit (2026-11-06), (2) drifting content at the re-pinned HEAD
  # (2026-11-12), and (3) finally 429→404 rate-limit storms on parallel
  # fetches PLUS the permanent removal of the hosts/ and domains/ output
  # formats (2026-11-24) — upstream hagezi/dns-blocklists now ships only
  # adblock/adguard/controld/dnsmasq/ips/rpz/share/wildcard. All former
  # hosts/<list>.txt entries were re-pathed to dnsmasq/<list>.txt (the
  # dnsblockd processor + the SystemNix whitelist filter both parse
  # dnsmasq `local=/domain/` lines — verified 2026-11-24); HaGeZi-dga7 was
  # RETIRED (upstream removed the DGA list; no surviving equivalent).
  # raw.githubusercontent.com at a commit SHA is immutable and
  # burst-tolerant; the original GitHub-fraud-lock concern applied to the
  # repo page, not pinned-SHA raw (the StevenBlack list below has fetched
  # from raw.githubusercontent for years). A moving ref with pinned hashes
  # stays a self-arming deploy bomb: bump this commit + every hash
  # together. The durable flake-input fix stays queued in
  # docs/todo/pipeline.md.
  hagezi =
    subpath:
    "https://raw.githubusercontent.com/hagezi/dns-blocklists/4efe36574890b5ceacfb0ca8c693fee5c7395fb6/${subpath}";
in
{
  blocklists = [
    {
      name = "StevenBlack-everything";
      url = "https://raw.githubusercontent.com/StevenBlack/hosts/518938b16b8d6b9857b835a8d3086ea8193ac2e8/alternates/fakenews-gambling-porn-social/hosts";
      hash = "sha256-dcbgGvk5g/8TpoFkwsXjAhMEQADR3ITcUDDYCoapT84=";
    }
    {
      name = "HaGeZi-ultimate";
      url = hagezi "dnsmasq/ultimate.txt";
      hash = "sha256-aUAJpXiTKZohAW1qkjdjuMIQR09suDmoKj4vk4aQ6wI=";
    }
    {
      name = "HaGeZi-tif";
      url = hagezi "dnsmasq/tif.txt";
      hash = "sha256-igQ6eU7FQLVjlSU7f4pQZ7e2y58LXdrEJutkwYFva0Y=";
    }
    {
      name = "HaGeZi-doh";
      url = hagezi "dnsmasq/doh.txt";
      hash = "sha256-WP8dcztSD4f9uFmroa+pbeHa5E7ArALZWxmy4ZqpgCg=";
    }
    {
      name = "HaGeZi-native-apple";
      url = hagezi "dnsmasq/native.apple.txt";
      hash = "sha256-VyBEpsXoXU9csnGmoenfeD2ej/it8DazTpZygKBhecY=";
    }
    {
      name = "HaGeZi-native-amazon";
      url = hagezi "dnsmasq/native.amazon.txt";
      hash = "sha256-iANmBlHq9ViClIiRb3OcidK+o3Hs/d8ZRdjeLkN8xns=";
    }
    {
      name = "HaGeZi-native-samsung";
      url = hagezi "dnsmasq/native.samsung.txt";
      hash = "sha256-LBkGcUugcjfWMEJ5mewcmrdudU+J5pJaFR/8vYoFMT4=";
    }
    {
      name = "HaGeZi-native-xiaomi";
      url = hagezi "dnsmasq/native.xiaomi.txt";
      hash = "sha256-hLQs68NfNCiZsx2a/GP9WwV8Fpx+tlmGl/QdYN6Pvas=";
    }
    {
      name = "HaGeZi-native-huawei";
      url = hagezi "dnsmasq/native.huawei.txt";
      hash = "sha256-iFn6epdW5EPlj7nq4wwY/WPyr5Q/DAr5Q43G1xYXUeI=";
    }
    {
      name = "HaGeZi-native-lgwebos";
      url = hagezi "dnsmasq/native.lgwebos.txt";
      hash = "sha256-8jhgmfSwFFUgkCYLzYV+04lzwbR+oDepJ+nI+LqSPdA=";
    }
    {
      name = "HaGeZi-native-oppo-realme";
      url = hagezi "dnsmasq/native.oppo-realme.txt";
      hash = "sha256-rs9AX1Y6f6YZMTuTtP7RD05loYr9RhuNmnAP9gQ2Jg0=";
    }
    {
      name = "HaGeZi-native-roku";
      url = hagezi "dnsmasq/native.roku.txt";
      hash = "sha256-lojpYGnYVpYxu0obReXtuSRu5LpeWc4GGOLVhxewugo=";
    }
    {
      name = "HaGeZi-native-vivo";
      url = hagezi "dnsmasq/native.vivo.txt";
      hash = "sha256-1cMY1XIVDH7OgaX4Dx7UQnyCqc4gLKwP9yUp8F/OeJc=";
    }
    {
      name = "HaGeZi-native-winoffice";
      url = hagezi "dnsmasq/native.winoffice.txt";
      hash = "sha256-0Ke3E3Un7v/9uVK948kknZlwOICYXjjM3oLLEHqTB3w=";
    }
    {
      name = "HaGeZi-native-tiktok-extended";
      url = hagezi "dnsmasq/native.tiktok.extended.txt";
      hash = "sha256-1nXxyWtE6iCm3H+oIQ9XVZIxDKD7Y3bu7QHjy1u8eSA=";
    }
    {
      name = "HaGeZi-gambling";
      url = hagezi "dnsmasq/gambling.txt";
      hash = "sha256-68K1Dff0fW59xUWMtaLHWUs+Qm/M8L0sFy6iZDCvMTk=";
    }
    {
      name = "HaGeZi-nsfw";
      url = hagezi "dnsmasq/nsfw.txt";
      hash = "sha256-uAGE08k1xOvtjV42f+6WRSySQ6K2Qx7NrfGZMNLViBI=";
    }
    {
      name = "HaGeZi-social";
      url = hagezi "dnsmasq/social.txt";
      hash = "sha256-3DdjPkejPf5jbQeukLWgtOZ9r+X+wn+DHq5PF/6qe00=";
    }
    {
      name = "HaGeZi-dyndns";
      url = hagezi "dnsmasq/dyndns.txt";
      # Re-pinned 2026-11-12: this hash was STALE SINCE the 2026-11-06
      # commit-pin wave — it kept the 2026-10-16 branch-era value, and the
      # wave never re-measured it because the old content's store path was
      # still warm (FOD sat "satisfied" without fetching). A GC collected the
      # path and the 05:24 deploy's build exposed the truth: content at
      # f8c1f9f8 is c1sqvguO, not the pinned yb9EEGbS. Full pin-set audited
      # against the commit the same day (see 2026-11-12 status); probed
      # STABLE twice 20s apart via nix store prefetch-file before this edit.
      # Commit-pinned URLs are immutable, so no oscillation is possible —
      # future mismatches here mean GitLab history rewrite, not drift.
      hash = "sha256-/f0RNGjB8mPTl37NRTWtoLrGT9HydfUEC8Ls6tkey0Y=";
    }
    {
      name = "HaGeZi-hoster";
      url = hagezi "dnsmasq/hoster.txt";
      # Re-pinned 2026-10-14: upstream content update broke the build with a
      # hash mismatch (old yq5KLUId…); new content probed STABLE twice 20s
      # apart via nix store prefetch-file before this edit.
      hash = "sha256-uvDRPqnSdWO89lI/IShGQgFATC0e4w7AkOPDh4yZHmM=";
    }
    {
      name = "HaGeZi-urlshortener";
      url = hagezi "dnsmasq/urlshortener.txt";
      hash = "sha256-VUwrZYZBlqE+BShtUX81lLcguGUFvHlu9BEZBP6eroc=";
    }
    {
      name = "HaGeZi-nosafesearch";
      url = hagezi "dnsmasq/nosafesearch.txt";
      hash = "sha256-yt1vgcczQJs/74KZf2gR6871sR7xFMUMXoxm9bWeWNk=";
    }
    # HaGeZi-dga7 RETIRED 2026-11-24: upstream removed the domains/ format
    # (and the DGA list with it); threat-intel coverage rides tif.
  ];

  whitelist = [
    "mullvad.net"
    "api.immich.app"
    "immich.app"
    "github.com"
    "github-releases.githubusercontent.com"
    "objects.githubusercontent.com"
    # Google Cloud Monitoring API — the SigNoz GCP integration's collector
    # scrapes this endpoint; blocklists classify it as telemetry and
    # dnsblockd served its block page at 192.168.1.200 (HTTP 200 HTML, so
    # scrapes failed with JSON parse errors, not network errors — found
    # live 2026-09-29 during the integration go-live probe). oauth2.
    # googleapis.com (token endpoint) is NOT blocked, listed nowhere.
    "monitoring.googleapis.com"
    "linkedin.com"
    "linkedin.at"
    "linkedin.be"
    "linkedin.cn"
    "linkedin.nl"
    "licdn.com"
    "lnkd.in"
    "linktr.ee"
    "nominatim.openstreetmap.org"
    "tile.openstreetmap.org"
    "huggingface.co"
    "hf.co"
    "cdn-lfs.huggingface.co"
    "cdn-lfs-us-1.huggingface.co"
    # Discord — always allowed. Covers the full discord brand surface so any
    # subdomain (gateway, CDN, status, media, etc.) resolves. The filter
    # walks parent domains, so `discord.com` alone strips `*.discord.com` but
    # not `discord.gg` / `discordapp.com` — those are listed explicitly.
    "discord.com"
    "discord.gg"
    "discordapp.com"
    "discordapp.net"
    "discordapp.io"
    "discordcdn.com"
    "discordactivities.com"
    "discord-activities.com"
    "discordmerch.com"
    "discordpartygames.com"
    "discordsays.com"
    "discordstatus.com"
    "gateway.discord.gg"
    "discord.co"
    "discord.design"
    "discord.dev"
    "discord.gift"
    "discord.gifts"
    "discord.media"
    "discord.new"
    "discord.store"
    "discord.tools"
    "9gag.com"
    "9cache.com"
    "movieffm.net"
    "www.movieffm.net"
    "deref-mail.com"
    "wbby.co"
    "olevod.com"
    "www.olevod.com"
    "apache.org"
    "www.apache.org"
    "downloads.apache.org"
    "archive.apache.org"
    "maven.apache.org"
    "repo.maven.apache.org"
    "dlcdn.apache.org"
    "myip.is"
    "extreme-ip-lookup.com"
    # Public-IP echo for GeoMetrikks's MAP_PUBLIC_IP_URL default
    # (https://api64.ipify.org?format=json). HaGeZi-ultimate blocks it
    # (telemetry category), so DNS answered 192.168.1.200 and the app's
    # JSON parse died with "Expecting value: line 1 column 1 (char 0)" ->
    # the map-home-undetected advisory + hidden home marker (live
    # 2026-10-14). The filter walks parent domains, so `ipify.org` unblocks
    # api.ipify.org / api64.ipify.org too.
    "ipify.org"
    "itv.com"
    "cpt.itv.com"
    "tom.itv.com"
    "gtm.bde.itv.com"
    "cassiecloud.com"
    "cscript-cdn-irl.cassiecloud.com"
    "splunkcloud.com"
    "http-inputs-itv.splunkcloud.com"
    "toots-a.akamaihd.net"
    "akamaihd.net"
    "region1.analytics.google.com"
    # CrowdSec hub CDN + data hosts (2026-10-16): `cscli hub update` runs
    # start-fatal at every crowdsec start and fetches from cdn-hub.crowdsec.net
    # (Cloudfront) + hub-data.crowdsec.net (Cloudflare); HaGeZi intermittently
    # TLS-intercepts the CDN host ("remote error: tls: internal error",
    # dnsblockd class) — two fatal starts 2026-10-15 22:37/23:30 = ~2h18m
    # engine outage. The www.crowdsec.net whitelist entry misses the CDN;
    # whitelisting makes the start-critical fetch deterministic.
    "cdn-hub.crowdsec.net"
    "hub-data.crowdsec.net"
    # SBS On Demand streaming — required for video playback
    "pubads.g.doubleclick.net"
    "licensing.bitmovin.com"
    "smetrics.sbs.com.au"
    "artmann.tech"
    "baidu.com"
    "www.be"
    "www.cl"
    "www.gd"
    "www.office"
  ];

  extraDomains = [
    "reddit.com"
    "redd.it"
    "redditmedia.com"
    "redditstatic.com"
    # PostHog US analytics ingest (crush telemetry endpoint) — removed from the
    # whitelist 2026-09-16; DO_NOT_TRACK=1 already keeps crush silent, this
    # blocks the endpoint itself at DNS level.
    "us.i.posthog.com"
  ];

  categories = {
    ".doubleclick.net" = "Advertising";
    ".googlesyndication.com" = "Advertising";
    ".googleadservices.com" = "Advertising";
    ".adnxs.com" = "Advertising";
    ".adsrvr.org" = "Advertising";
    ".facebook.net" = "Tracking";
    ".analytics.google.com" = "Analytics";
    ".google-analytics.com" = "Analytics";
    ".pornhub.com" = "Adult Content";
    ".xvideos.com" = "Adult Content";
    ".xnxx.com" = "Adult Content";
    ".redtube.com" = "Adult Content";
    ".onlyfans.com" = "Adult Content";
    ".chaturbate.com" = "Adult Content";
    ".tiktok.com" = "Social Media";
    ".tiktokcdn.com" = "Social Media";
    ".reddit.com" = "Social Media";
    ".redd.it" = "Social Media";
    ".redditmedia.com" = "Social Media";
    ".redditstatic.com" = "Social Media";
  };
}
