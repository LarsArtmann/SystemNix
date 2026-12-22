# Runbook: docs/services/dnsblockd.md
# DNS blocker: dnsblockd (embedded recursive resolver) + blocklists + block page + stats API
#
# dnsblockd is the sole DNS resolver on :53 with an embedded recursive resolver
# (IANA root hints + DNSSEC), local zones, LAN ACLs, DoT/DoH forwarding, and
# blocklist matching.
# The block-page HTTP server runs on the block IP (:80/:443). It also hosts the
# scoped filter proxy (ADR-0018): opted-in domains resolve to the block IP and
# the L7 proxy serves the real upstream with the classifier script injected.
#
# Two listeners, two audiences. The block listener (blockIP:blockPort and
# :blockTLSPort) serves ONLY the block page and its visitor form endpoints
# (/api/allow|revoke|report|csp-report). The dashboard and admin API sit on
# the stats listener, whose address this module pins to 127.0.0.1. Opening the
# block ports in a firewall therefore exposes no admin surface.
#
# dnsBlockResponse "zero_ip" is upstream's historical name for the ADDRESS
# answer: blocked names resolve to blockIP, never to 0.0.0.0, and that answer
# is the only thing that sends a browser to the block page. Both hosts run it
# (checks.dnsblockd-block-listener pins that); under "nxdomain" nothing ever
# reaches the block listener.
#
# Blocklist files are fetched at eval time (pkgs.fetchurl) and passed directly
# to dnsblockd via the dns_blocklists config key — dnsblockd parses them natively
# at startup and hot-reloads them on interval. The dnsblockd process subcommand
# runs at build time to generate mapping.json (domain → source → category)
# used by the HTTP block page for category display. The unbound.conf output is
# a required positional argument of `dnsblockd process` but is unused at runtime.
_: {
  flake.nixosModules.dns-blocker =
    {
      config,
      options,
      lib,
      pkgs,
      ...
    }:
    let
      cfg = config.services.dns-blocker;
      inherit (lib) mkEnableOption mkOption types;
      inherit (import ../../../lib/default.nix lib)
        harden
        serviceDefaults
        serviceOneshotDefaults
        ioTier
        onFailure
        onFailureP0
        mkStateDir
        mkPoolDirUnit
        ports
        ;

      goMemLimit =
        ceiling:
        let
          match = builtins.match "([0-9]+)(K|M|G|T)?" ceiling;
          suffix = builtins.elemAt match 1;
          multiplier =
            {
              "" = 1;
              K = 1024;
              M = 1024 * 1024;
              G = 1024 * 1024 * 1024;
              T = 1024 * 1024 * 1024 * 1024;
            }
            .${if suffix == null then "" else suffix};
          bytes = builtins.fromJSON (builtins.elemAt match 0) * multiplier * 3 / 4;
          whole = size: bytes - (bytes / size) * size == 0;
        in
        if whole 1073741824 then
          "${toString (bytes / 1073741824)}GiB"
        else if whole 1048576 then
          "${toString (bytes / 1048576)}MiB"
        else
          "${toString bytes}B";

      categoriesJSON = pkgs.writeText "dnsblockd-categories.json" (builtins.toJSON cfg.categories);

      # Idempotent helper to attach the block IP to the configured interface.
      # Runs as a systemd oneshot ordered after the interface .device unit so
      # dnsblockd never starts before its listen address exists.
      attachIPScript = pkgs.writeShellApplication {
        name = "dnsblockd-attach-ip";
        runtimeInputs = [
          pkgs.iproute2
          pkgs.gnugrep
        ];
        text = ''
          if ip addr show "${cfg.blockInterface}" | grep -qF "${cfg.blockIP}/${toString cfg.blockIPPrefix}"; then
            echo "IP ${cfg.blockIP} already attached to ${cfg.blockInterface}"
            exit 0
          fi
          exec ip addr add "${cfg.blockIP}/${toString cfg.blockIPPrefix}" dev "${cfg.blockInterface}"
        '';
      };

      # Fetch each blocklist file at eval time (fast - just metadata lookup)
      fetchedRawBlocklists = map (bl: {
        inherit (bl) name;
        file = pkgs.fetchurl {
          inherit (bl) url;
          inherit (bl) hash;
          name = "${bl.name}-raw";
        };
      }) cfg.blocklists;

      # Filter out whitelisted domains (and their subdomains) from each blocklist
      # at eval time. dnsblockd's runtime blocklist matcher walks up the dot
      # hierarchy, so a whitelisted `discord.com` must also strip `*.discord.com`
      # entries — otherwise `foo.discord.com` still matches its own blocklist
      # row. This complements the build-time processor whitelist (which only
      # affects mapping.json) by making the allowlist effective at runtime.
      whitelistFileForFilter = pkgs.writeText "dns-blocker-filter-whitelist.txt" (
        lib.concatLines cfg.whitelist
      );

      filterScript = pkgs.writeText "dns-blocker-filter.py" ''
        import sys, os

        whitelist_path = os.environ["WHITELIST_FILE"]
        src_path = os.environ["SRC_FILE"]
        dst_path = os.environ["DST_FILE"]

        def normalize(d):
            d = d.strip().rstrip(".").lower()
            return d

        whitelist = set()
        with open(whitelist_path) as f:
            for line in f:
                line = line.strip()
                if not line or line.startswith("#"):
                    continue
                norm = normalize(line)
                if norm:
                    whitelist.add(norm)

        def is_whitelisted(domain):
            if not domain:
                return False
            d = normalize(domain)
            if d in whitelist:
                return True
            # Walk up parent domains: foo.bar.discord.com is covered by
            # whitelist entry "discord.com" or "bar.discord.com".
            parts = d.split(".")
            for i in range(1, len(parts)):
                parent = ".".join(parts[i:])
                if parent in whitelist:
                    return True
            return False

        def extract_domain(line):
            s = line.strip()
            if not s or s.startswith("#") or s.startswith("!"):
                return ""
            if s.startswith("address=/") or s.startswith("local=/"):
                rest = s[len("address=/"):] if s.startswith("address=/") else s[len("local=/"):]
                return rest.rstrip("/")
            if s.startswith("||"):
                rest = s[2:]
                if "^" in rest:
                    rest = rest[:rest.index("^")]
                return rest
            fields = s.split()
            if len(fields) >= 2:
                return fields[1]
            if len(fields) == 1:
                return fields[0]
            return ""

        kept = 0
        skipped = 0
        with open(src_path) as src, open(dst_path, "w") as dst:
            for line in src:
                original = line.rstrip("\n")
                domain = extract_domain(original)
                if is_whitelisted(domain):
                    skipped += 1
                    continue
                dst.write(original + "\n")
                kept += 1

        print(f"kept={kept} skipped={skipped}", file=sys.stderr)
      '';

      filterBlocklist =
        name: srcPath:
        pkgs.runCommand "${name}-filtered" { } ''
          mkdir -p $out
          WHITELIST_FILE=${whitelistFileForFilter} \
          SRC_FILE=${srcPath} \
          DST_FILE=$out/${name} \
            ${pkgs.python3}/bin/python3 ${filterScript}
        '';

      # Apply the whitelist filter to every fetched blocklist.
      # The runtime DNS engine and the build-time processor both consume these.
      fetchedBlocklists = map (bl: {
        inherit (bl) name;
        file = filterBlocklist bl.name (toString bl.file);
      }) fetchedRawBlocklists;

      # extraDomains → a synthetic hosts-format blocklist, appended AFTER the
      # fetched lists. dns_blocklists order is load-bearing for source
      # attribution (the first list containing a domain wins the dedup), so
      # fetched sources keep attribution for overlaps — reddit.com is already
      # in StevenBlack-everything. The option fed NOTHING before 2026-09-30
      # (declared, never rendered — the phantom-config class): the documented
      # 2026-09-16 owner decision to block us.i.posthog.com at DNS level was
      # silently NOT in effect (mapping.json-verified: reddit incidentally
      # covered, posthog not). The same whitelist filter as the fetched lists
      # keeps allow semantics uniform across every source.
      extraDomainsBlocklist = lib.optional (cfg.extraDomains != [ ]) {
        name = "systemnix-extra";
        file = filterBlocklist "systemnix-extra" (
          toString (
            pkgs.writeText "dns-blocker-extra-domains" (
              lib.concatLines (map (d: "0.0.0.0 ${d}") (lib.unique cfg.extraDomains))
            )
          )
        );
      };

      allBlocklists = fetchedBlocklists ++ extraDomainsBlocklist;

      # Whitelist file (used by dnsblockd process for mapping.json generation)
      whitelistFile = pkgs.writeText "dns-blocker-whitelist.txt" (lib.concatLines cfg.whitelist);

      # The keys without a dot that are kept on purpose, one `key<TAB>reason`
      # per line, for the whole-TLD gate of the mapping's build.
      singleLabelAllowlistFile = pkgs.writeText "dns-blocker-single-label-allowlist.tsv" (
        lib.concatLines (
          lib.mapAttrsToList (key: reason: "${key}\t${reason}") cfg.singleLabelKeys
        )
      );

      # Build processor arguments: blocklist-file name pairs.
      # NOTE: bl.file is the derivation OUTPUT (a directory) from filterBlocklist;
      # the actual hosts file lives at $out/${name} inside it. Pointing at the
      # directory silently yielded 0 entries (dnsblockd could not read a dir as a
      # hosts file), so mapping.json came out empty {} and runtime blocking was
      # inactive. Always reference the file inside the dir.
      processorArgs = lib.concatStringsSep " " (
        lib.concatMap (bl: [
          (toString "${bl.file}/${bl.name}")
          bl.name
        ]) allBlocklists
      );

      # Run processor at build time to generate mapping.json (domain → source → category).
      # unbound.conf is a required CLI positional argument but unused at runtime.
      processedBlocklist =
        pkgs.runCommand "dns-blocker-processed"
          {
            nativeBuildInputs = [
              pkgs.dnsblockd
              pkgs.jq
            ];
          }
          ''
            mkdir -p $out
            # The unbound output is a REQUIRED positional argument that nothing
            # reads: dnsblockd's runtime blocklist comes from the raw hosts
            # files, not from this file, and no unit in the repo references it
            # (grep for unbound.conf finds only this line). Left in $out it was
            # 103 795 620 bytes — 57% of the derivation's 182 MB — shipped into
            # every generation and onto rpi3-dns's SD card. Write it to the
            # build sandbox instead: $TMPDIR is discarded with the build.
            dnsblockd process \
              ${cfg.blockIP} \
              ${whitelistFile} \
              "$TMPDIR/unbound.conf" \
              $out/mapping.json \
              ${processorArgs}

            # Fail the build if mapping.json is empty — this catches the
            # blocklist-dir-vs-file path bug and any future regression where
            # dnsblockd silently reads 0 entries. An empty mapping.json means
            # ZERO domains are blocked at runtime.
            MAPPING_SIZE=$(wc -c < $out/mapping.json)
            if [ "$MAPPING_SIZE" -lt 10 ]; then
              echo "ERROR: mapping.json is only $MAPPING_SIZE bytes — blocklist processing produced no entries." >&2
              echo "Check that processorArgs reference files inside filterBlocklist dirs (\''${bl.file}/\''${bl.name}), not the dirs themselves." >&2
              exit 1
            fi
            echo "mapping.json: $MAPPING_SIZE bytes — blocklist processing OK"

            # The whole-TLD gate (2026-12-19: the row `www.be` was stored as the
            # key `be` and every `.be` name answered the block IP). A key of the
            # mapping that has no dot and is not on singleLabelKeys fails the
            # build here, so the next such row of a refreshed list fails the
            # deploy build instead of a household's DNS.
            bash ${../../../scripts/lib/dns-blocker-single-label-gate.sh} \
              $out/mapping.json ${singleLabelAllowlistFile}
          '';

      # Blocklist file paths for dnsblockd's native DNS blocklist loader.
      # When tempAllowAll is true, pass an empty list so nothing is blocked.
      # Reference the file INSIDE the filtered derivation dir (see processorArgs
      # note above) — passing the dir itself loads 0 entries.
      blocklistPaths =
        if cfg.tempAllowAll then [ ] else map (bl: toString "${bl.file}/${bl.name}") allBlocklists;

      # The FETCHED lists only, for the freshness gauge. The in-repo
      # systemnix-extra list changes only when someone edits this module, so
      # its age says nothing about upstream freshness: a per-list gauge that
      # included it would page every 30 days over a list nobody refreshes.
      fetchedBlocklistPaths =
        if cfg.tempAllowAll then [ ] else map (bl: toString "${bl.file}/${bl.name}") fetchedBlocklists;

      # Sops secret paths and generated YAML config — in outer scope so that
      # restartTriggers can reference the config file, forcing a service restart
      # whenever the binary, config, or blocklists change.
      # Without restartTriggers, switch-to-configuration may not detect unit-file
      # changes on certain deploys (observed during the unbound→dnsblockd migration:
      # the running process kept old config while unbound was stopped, leaving :53 unbound).
      # OIDC client-secret env file, written by the dnsblockd-oidc-secret
      # oneshot (StateDirectory-scoped, separate from dnsblockd's own state).
      oidcEnvFile = "/var/lib/dnsblockd-oidc/client-secret.env";
      caCert = config.sops.secrets.dnsblockd_ca_cert.path;
      caKey = config.sops.secrets.dnsblockd_ca_key.path;
      dnsblockdConfigFile = pkgs.writeText "dnsblockd-config.yaml" (
        lib.generators.toYAML { } (
          {
            listen_addr = cfg.blockIP;
            port = cfg.blockPort;
            tls_port = cfg.blockTLSPort;
            # HTTP/3 (QUIC) on the same port number as tls_port (upstream
            # errH3RequiresTLSPort rejects tls_h3_enabled with tls_port <= 0 —
            # asserted below). Inert: false matches the upstream default.
            tls_h3_enabled = cfg.tlsH3Enabled;
            stats_addr = "127.0.0.1";
            stats_port = cfg.statsPort;
          }
          // lib.optionalAttrs cfg.pprofEnabled {
            # Profiles on the loopback stats listener, auth-gated upstream.
            # Optional (not defaulted) so the rendered YAML stays
            # byte-identical while the switch is off.
            pprof_enabled = true;
          }
          // lib.optionalAttrs (cfg.otelEndpoint != null) {
            # OTLP trace export (Go otlptracehttp: bare host:port, no scheme —
            # dnsblockd strips an optional http:// itself,
            # internal/otel/otel.go:97). Full instrumentation exists upstream
            # (tracking.Dispatch / tracking.batchFlush + stats-API handler
            # spans) but was dark until this key was set (2026-08-31 coverage
            # audit). Metrics cardinality concerns do NOT apply to spans — span
            # attributes never create unbounded metric series.
            #
            # Optional, like pprof above: `null` omits the key so the export is
            # off instead of retrying a dead collector forever. With the default
            # set the rendered YAML stays byte-identical.
            otlp_endpoint = cfg.otelEndpoint;
          }
          // {
            ca_cert_file = "${caCert}";
            ca_key_file = "${caKey}";
            blocklist_mapping_file = "${processedBlocklist}/mapping.json";
            temp_allowlist_path = "/var/lib/dnsblockd/temp-allowlist";
            # Permanent allowlist persistence. Without this key the dashboard's
            # "Always allow" verdicts and POST /api/allowlist entries live in
            # memory ONLY — every restart (and restartTriggers restarts the
            # unit on every deploy) wipes them, so the same false positives
            # must be re-allowed over and over (deep-dive 2026-09-30, finding
            # #1: the only gap in the config that actively loses data, daily).
            allowlist_path = "/var/lib/dnsblockd/allowlist";
            tracking_mode = cfg.trackingMode;
            tracking_db_path = "/var/lib/dnsblockd/tracking.db";
            # Operator WAL (CQRS journal) — owner-enabled 2026-10-07 (the
            # evo-x2 enablement decision from the 2026-10-06 WAL landing's
            # open questions, dnsblockd TODO T354): append-only Command+
            # Events+Queries journal riding BESIDE the tracking tables.
            # audit_entries stays the evidence doctrine; nothing serves
            # analytics reads from the WAL. Engine/durability/query-log/
            # retention ride upstream defaults (sqlite, normal, off, 30d).
            # The DSN is absolute: the koanf default is CWD-relative.
            # Inspect: `dnsblockd journal status|replay|verify -c <this
            # file>` (read-only open, safe against the live DB).
            journal_enabled = cfg.journal.enable;
            journal_dsn = "/var/lib/dnsblockd/journal.db";
            # Journal-flood control: the first 500 messages per message+level
            # pass unsampled, then 1-in-100. Guards the blocked-domain burst
            # class — a client hammering blocked domains emits one log line
            # per query straight into the journal (→ SigNoz) otherwise.
            log_sampling_threshold = 500;
            log_sampling_rate = 100;

            # ── Reverse proxy for temp-allowed domains ──
            proxy_enabled = cfg.proxyEnabled;
            proxy_tls_passthrough = cfg.proxyTLSPassthrough;
            proxy_connect_timeout = cfg.proxyConnectTimeout;
            # CSP stripping applies only to injected filter-proxy responses;
            # rendered unconditionally so the deployed config stays explicit.
            proxy_inject_strip_csp = cfg.proxyInjectStripCSP;

            # Double-submit CSRF protection for the dashboard's action forms
            # (allow/report/bulk). Requires dnsblockd >= v0.9.3 (T300 fixed the
            # token-login 403 that made csrf+API-tokens mutually exclusive —
            # the lock is past it). csrf_cookie_secure stays at its default
            # true: the dashboard is served HTTPS via Caddy, and the DMS widget
            # authenticates with a Bearer token, not cookies, so both flows
            # coexist with csrf on.
            csrf_enabled = true;

            # ── Embedded DNS resolver ──
            dns_enabled = true;
            dns_exit_on_failure = true;
            dns_listen_addr = "0.0.0.0";
            dns_port = ports.dns-blocker;
            dns_block_ip = cfg.blockIP;
            dns_block_response = cfg.dnsBlockResponse;
            dns_blocklists = blocklistPaths;
            dns_dnssec_enabled = cfg.enableDNSSEC;
            dns_ipv6_enabled = cfg.dnsIPv6Enabled;
            dns_ecs_enabled = cfg.dnsEcsEnabled;
            dns_reload_interval = cfg.dnsReloadInterval;
            dns_block_ttl = cfg.dnsBlockTTL;
            dns_resolve_timeout = cfg.dnsResolveTimeout;
            dns_restart_backoff = cfg.dnsRestartBackoff;
            dns_rate_limit_per_sec = cfg.dnsRateLimitPerSec;
            dns_rate_limit_burst = cfg.dnsRateLimitBurst;
            dns_rate_limit_max_clients = cfg.dnsRateLimitMaxClients;
          }
          // lib.optionalAttrs (cfg.blocklistTrialUrls != [ ]) {
            dns_blocklist_trial_urls = cfg.blocklistTrialUrls;
          }
          // lib.optionalAttrs (cfg.blocklistCacheDir != "") {
            # Persistent URL-blocklist cache. Defaulted (not optional) —
            # see the blocklistCacheDir option: an unset dir silently means
            # os.TempDir(), which PrivateTmp wipes on every restart.
            dns_blocklist_cache_dir = cfg.blocklistCacheDir;
          }
          // lib.optionalAttrs (cfg.dnsEcsIpv4PrefixLen != 0) {
            dns_ecs_ipv4_prefix_len = cfg.dnsEcsIpv4PrefixLen;
          }
          // lib.optionalAttrs (cfg.dnsEcsIpv6PrefixLen != 0) {
            dns_ecs_ipv6_prefix_len = cfg.dnsEcsIpv6PrefixLen;
          }
          // lib.optionalAttrs cfg.dnsTLSEnabled {
            dns_tls_enabled = true;
            dns_tls_port = cfg.dnsTLSPort;
          }
          // lib.optionalAttrs cfg.dnsDOHEnabled {
            dns_doh_enabled = true;
            dns_doh_port = cfg.dnsDOHPort;
            dns_doh_path = cfg.dnsDOHPath;
          }
          // lib.optionalAttrs (cfg.trustedProxies != [ ]) {
            trusted_proxies = cfg.trustedProxies;
          }
          // lib.optionalAttrs (cfg.dnsDOHTrustedProxies != [ ]) {
            dns_doh_trusted_proxies = cfg.dnsDOHTrustedProxies;
          }
          // lib.optionalAttrs (cfg.proxyUpstreamDNS != [ ]) {
            proxy_upstream_dns = cfg.proxyUpstreamDNS;
          }
          // lib.optionalAttrs (cfg.proxyFilterDomains != [ ]) {
            proxy_filter_domains = cfg.proxyFilterDomains;
          }
          // lib.optionalAttrs (cfg.dnsForwarders != [ ]) {
            dns_forwarders = cfg.dnsForwarders;
          }
          // lib.optionalAttrs (cfg.localRecords != { }) {
            dns_local_records = cfg.localRecords;
          }
          // lib.optionalAttrs (cfg.localZones != [ ]) {
            dns_local_zones = cfg.localZones;
          }
          // lib.optionalAttrs (cfg.allowedNetworks != [ ]) {
            dns_allowed_networks = cfg.allowedNetworks;
          }
          // lib.optionalAttrs (cfg.categories != { }) {
            categories_file = "${categoriesJSON}";
          }
          // lib.optionalAttrs (cfg.oidcIssuerURL != "") {
            # OIDC single sign-on for the dashboard (Pocket ID). The client
            # secret rides the DNSBLOCKD_OIDC_CLIENT_SECRET env var, bridged
            # from Pocket ID's client-secrets provisioning by the
            # dnsblockd-oidc-secret oneshot below.
            oidc_enabled = true;
            oidc_issuer_url = cfg.oidcIssuerURL;
            oidc_client_id = cfg.oidcClientID;
            oidc_redirect_url = cfg.oidcRedirectURL;
            oidc_scopes = [
              "openid"
              "profile"
              "email"
            ];
            oidc_session_ttl = "12h";
          }
          // lib.optionalAttrs (cfg.oidcButtonText != "") {
            # Provider-specific SSO button label (dnsblockd ≥ this version
            # falls back to "Sign in with SSO" when unset).
            oidc_button_text = cfg.oidcButtonText;
          }
          // lib.optionalAttrs (cfg.devices != [ ]) {
            # Household device registry (see the devices option). group is
            # omitted entirely when null — dnsblockd treats an empty-string
            # group differently from an absent one.
            devices = map (
              d:
              {
                inherit (d) id name ips;
              }
              // lib.optionalAttrs (d.group != null) { inherit (d) group; }
            ) cfg.devices;
          }
          // lib.optionalAttrs (cfg.users != [ ]) {
            inherit (cfg) users;
          }
          // lib.optionalAttrs (cfg.policies != [ ]) {
            # Per-device/group policies (see the policies option). Rendered
            # verbatim — the submodule defaults already drop empty lists
            # only via cfg-level omission; per-policy empty arcs stay []
            # which upstream treats as "no entries".
            inherit (cfg) policies;
          }
          // lib.optionalAttrs cfg.gatewayEnabled {
            # Gateway mode (ADR-0011): DNS-lie capture. Keys render ONLY
            # while enabled — an inert host must produce a config without
            # any gateway key at all (the render test pins the absence).
            # gateway_mode is always the literal "flow": it is the only
            # posture upstream implements, and the validation layer rejects
            # anything else ("TLS decryption is the gateway_decrypt_* overlay,
            # ADR-0021 — not a capture mode").
            gateway_enabled = true;
            gateway_mode = "flow";
            gateway_ipv4 = cfg.gatewayIpv4;
            gateway_ttl = cfg.gatewayTtl;
            gateway_max_connections = cfg.gatewayMaxConnections;
            gateway_block_external_doh = cfg.gatewayBlockExternalDoh;
          }
          # IPv6 renders separately: null (the default) means AAAA answers
          # empty NOERROR while lying — an explicit null key would only
          # obscure the "no AAAA lie configured" state.
          // lib.optionalAttrs (cfg.gatewayEnabled && cfg.gatewayIpv6 != null) {
            gateway_ipv6 = cfg.gatewayIpv6;
          }
          // lib.optionalAttrs (cfg.gatewayEnabled && cfg.gatewayLanRanges != [ ]) {
            # SSRF-floor widening: private destinations the splice may dial
            # INTO (split-horizon/hairpin answers). Without a range the floor
            # refuses every private destination; entries stay SPLICE-ONLY.
            gateway_lan_ranges = cfg.gatewayLanRanges;
          }
          # Decrypt overlay (ADR-0021) renders only while armed AND any list
          # is set — an inert host (or a flow-only gateway) must produce NO
          # gateway_decrypt_* key at all (the render test pins the absence;
          # upstream newDecryptPolicy returns nil for all-empty lists).
          # Keys render together: upstream builds ONE policy from all three.
          # gateway_mode stays "flow" — decryption is an overlay on the flow
          # posture, never a capture mode (upstream validation rejects else).
          //
            lib.optionalAttrs
              (
                cfg.gatewayEnabled
                && (
                  cfg.gatewayDecryptDomains != [ ]
                  || cfg.gatewayDecryptDevices != [ ]
                  || cfg.gatewayDecryptExcludeDomains != [ ]
                )
              )
              {
                gateway_decrypt_domains = cfg.gatewayDecryptDomains;
                gateway_decrypt_devices = cfg.gatewayDecryptDevices;
                gateway_decrypt_exclude_domains = cfg.gatewayDecryptExcludeDomains;
              }
        )
      );

      # dnsblockd-wait-listener poll budget (seconds) — the ExecStartPost
      # readiness gate below. 600s is JOURNAL-MEASURED, not a guess: healthy
      # storm-profile starts routinely run the 3.9M-entry blocklist load far
      # past the original 60s guess — observed healthy tail (start→listeners
      # wall time): 255.5s (2026-10-18 01:42:40 boot, server_init 246.4s),
      # 115.5s (2026-10-19 04:05:12 boot, server_init 109.8s), 220s
      # (2026-11-10 19:01:54, server_init 220.2s), plus a 61-79s cluster on
      # 10-18/10-19. The original 60s AND a 150s first re-size sat INSIDE the
      # healthy distribution and would have killed the resolver mid-load →
      # restart churn → StartLimitBurst → sole-resolver downtime caused by its
      # own guard; the same trap bit at 300s on 2026-11-11 00:45-01:12: with
      # fstrim (new unit, first full-pool trim) + deploy converge pinning disk
      # PSI at ~50%, init read at ~1.6MB/s against a 9.7G journal.db + 3.3G
      # tracking.db and FOUR consecutive starts died at the gate with
      # server_init still incomplete — a start needing >300s under load can
      # NEVER complete while Restart=always + the gate recycle it. 600s =
      # 2.3× the observed healthy worst; the cost of a TRUE wedge (the
      # 2026-10-12 never-completing class) grows 5→10min per cycle, acceptable
      # against an unrecoverable-under-load outage, and wedge PAGING stays on
      # the gatus/SigNoz legs (~1-2 min), not this budget. Strictly inside
      # the start-job envelope (assertion pins it).
      listenerWaitBudgetSec = 600;
      timeoutStartBudgetSec = 660;

      # Pool-side copy target for the permanent allowlist (see the
      # dnsblockd-allowlist-backup unit below).
      allowlistBackupDir = "/mnt/pool/backups/dnsblockd";
    in
    {
      options.services.dns-blocker = {
        enable = mkEnableOption "DNS blocker with embedded resolver + block page";

        blockInterface = mkOption {
          type = types.str;
          default = "lo";
          description = "Network interface for block IP address";
        };

        allowlistBackup = {
          enable = mkEnableOption "daily pool-side copy of the permanent allowlist (hosts with /mnt/pool only)";
        };

        blockIPPrefix = mkOption {
          type = types.int;
          default = 8;
          description = "Network prefix length for block IP";
        };

        blockIP = mkOption {
          type = types.str;
          default = "127.0.0.2";
          description = "IP address for blocked domains (dnsblockd listens here)";
        };

        blockPort = mkOption {
          type = types.port;
          default = 80;
          description = "TCP port of the block-page HTTP listener on blockIP";
        };

        blockTLSPort = mkOption {
          type = types.port;
          default = 443;
          description = ''
            TCP port of the block-page HTTPS listener on blockIP. Its
            certificate is signed by the block-page CA (caCert, caKey), so it
            validates only on devices that enrolled that CA and a visit to the
            bare blockIP always warns.
          '';
        };

        openFirewall = mkOption {
          type = types.bool;
          default = true;
          description = ''
            Open blockPort and blockTLSPort (TCP) in networking.firewall.
            The listener binds the specific blockIP, so a host firewall
            without them turns every block page into a connection timeout.
            Leave on unless the host lists the ports itself.
          '';
        };

        statsPort = mkOption {
          type = types.port;
          default = ports.dns-blocker-stats;
          description = "Port for dnsblockd stats API (localhost only)";
        };

        otelEndpoint = mkOption {
          type = types.nullOr types.str;
          default = "localhost:${toString ports.signoz-otlp-http}";
          description = ''
            Upstream koanf key `otlp_endpoint`: where the OTLP/HTTP span
            exporter sends traces (Go otlptracehttp — bare `host:port`, NO
            scheme; dnsblockd strips an optional `http://` itself).

            `null` renders NO `otlp_endpoint` key, which disables span export
            on that host. Use it where no collector listens: every export then
            fails, so the work is pure waste — a goroutine that keeps retrying
            a connection that can never succeed, plus every span encoded and
            buffered for a sink that does not exist. Measured on rpi3-dns
            2026-12-07, whose `ss -ltn` showed zero listeners on 4318: over the
            first 400 s of uptime the exporter goroutine held 1926 of the
            process's CPU ticks against the main goroutine's 2115. No
            steady-state share is claimed — the unit's own CPU is bursty (0.76%
            of a core averaged over 10 h, 4.7% inside a 90 s window), so what is
            provable is the boot window and the certainty that nothing can ever
            be delivered. On evo-x2 the collector is local, so the default costs
            nothing there; a host that WANTS traces from a remote collector
            sets that endpoint explicitly instead of leaving this pointed at a
            loopback nobody listens on.
          '';
        };

        otelObserver = {
          enable = mkOption {
            type = types.bool;
            default = true;
            description = ''
              The `dnsblockd-otel-observer` oneshot plus its 60 s timer: sample
              the exporter's error counter and the blocklist ages into
              `/var/lib/prometheus-node-exporter/textfile_collectors` for a
              node_exporter textfile collector.

              Turn it OFF where nothing scrapes that directory. The unit is not
              free: 12.1 s wall / ~1.9 s CPU / 8.8 MB read per fire at a 60 s
              interval, i.e. a ~20% duty cycle and roughly 3% of a core
              continuously (rpi3-dns 2026-12-07 — its `CPUUsageNSec` for the
              one-shot run; the unit is separate, so this cost never appears in
              dnsblockd's own counters), and on a host without the textfile
              collector it spends all of it writing a file no reader opens. That
              host's stats API also wedges intermittently (the 2026-08-27 /
              2026-09-06 class), so those samples fail closed and the artifact
              carries only `observer_ok 0`.
            '';
          };
        };

        pprofEnabled = mkOption {
          type = types.bool;
          default = false;
          description = ''
            Mount Go pprof profiles (`/debug/pprof/*`: goroutine, heap, CPU)
            on the stats listener (upstream koanf key `pprof_enabled`, T212).
            OFF by default, matching upstream. The listener is loopback-bound
            AND every pprof route is dashboard-auth gated (upstream
            `registerPprofHandlers` wraps them in `authed(...)`), so arming it
            exposes nothing to the LAN without the bearer token.

            Why this switch matters here: the only forensic channel for the
            2026-08-27 / 2026-09-06 stats-API wedge class is
            `scripts/dnsblockd-goroutine-dump.sh`, which reads stacks by
            sending SIGQUIT, i.e. by KILLING the process and losing the live
            state. With pprof armed, `go tool pprof
            http://127.0.0.1:<statsPort>/debug/pprof/goroutine?debug=2`
            (bearer token) captures the same stacks from a RUNNING instance.
            Owner-gated: leaving it off costs one restart per wedge diagnosis
            and nothing else.
          '';
        };

        trackingMode = mkOption {
          type = types.enum [
            "METRICS_ONLY"
            "METADATA_ONLY"
            "METADATA_AND_DNS"
            "METADATA_AND_DNS_AND_HEADERS"
            "FULL"
            "BLOCKS_ONLY"
          ];
          default = "METADATA_ONLY";
          description = ''
            Upstream `tracking_mode` rung (internal/tracking/mode.go): what each
            stored request row carries. Each rung adds to the one before it.
            METADATA_ONLY: method, path, client IP, user agent.
            METADATA_AND_DNS: + queried domain and blocklist category, which
            lights up Top Domains, Query Log, the client page's per-domain
            history, Likely-Broken Sites and device × domain.
            METADATA_AND_DNS_AND_HEADERS: + HTTP request headers, with auth,
            cookie and CSRF values stored as [REDACTED]. FULL: + request and
            response bodies, each capped at upstream `max_payload_bytes`
            (default 1 MiB). BLOCKS_ONLY sits beside the ladder: blocked events
            only. Headers and bodies exist only on HTTP flows through the
            dnsblockd listeners (block page, temp-allow proxy, decrypted
            overlay flows); DNS rows carry neither.
            The rung does not keep domain names off disk for DNS rows: at the
            locked upstream rev the DNS observer persists the queried domain
            at every rung and only the HTTP middleware and the dashboard read
            APIs consult it, so a lower rung hides domains in the dashboard
            instead of not storing them. Rows stay in the local tracking.db
            under upstream retention (30d). NO_TRACK is not selectable: this
            wrapper enables the journal by default and upstream rejects that
            pair at startup (journal_needs_tracking); the enum stays closed
            on hosts that disable the journal too. A privacy stance per host,
            moved only on an owner decision.
          '';
        };

        journal = {
          enable = mkOption {
            type = types.bool;
            default = true;
            description = ''
              Upstream `journal_enabled`: the operator write-ahead log that
              records every command, event and query beside the tracking
              tables. Enabled by the owner decision of 2026-10-07. Disable
              it per host where the state directory sits on flash media the
              WAL would wear (rpi3-dns, owner decision 2026-12-03): a
              failover peer whose analytics nobody reads loses only the
              journal, and every analytics path stays on evo-x2.
            '';
          };
        };

        memoryMax = mkOption {
          type = types.str;
          default = "4G";
          description = ''
            The unit's memory ceiling, in the vocabulary of the `harden`
            helper (a number of bytes, or one with K, M, G, T). The cgroup's
            soft watermark is 80 % of it and Go's GOMEMLIMIT 75 %, so the
            collector tightens before the cgroup throttles and the ceiling
            stays the limit it never reaches. Lower it per host to what the
            machine can spare: the live heap is about 370 MiB with the full
            blocklist set (evo-x2, 2026-12-04), and a 1 GB host such as
            rpi3-dns has nothing like the default to give.
          '';
        };

        trustedProxies = mkOption {
          type = types.listOf types.str;
          default = [ ];
          description = ''
            Proxy IPs/CIDRs whose X-Forwarded-For / X-Real-IP headers dnsblockd
            trusts for client-IP attribution (audit log, rate limiting).
            Only set this for proxies that cannot be bypassed — the stats API
            binds to 127.0.0.1, so listing 127.0.0.1 (Caddy) is spoof-safe.
          '';
        };

        blocklists = mkOption {
          type = types.listOf (
            types.submodule {
              options = {
                name = mkOption {
                  type = types.str;
                  description = "Blocklist name";
                };
                url = mkOption {
                  type = types.str;
                  description = "URL to fetch hosts file";
                };
                hash = mkOption {
                  type = types.str;
                  description = "SHA256 hash of fetched file";
                };
              };
            }
          );
          default = [ ];
          description = "Blocklists to fetch (hosts format)";
        };

        whitelist = mkOption {
          type = types.listOf types.str;
          default = [ ];
          description = "Domains to never block (whitelist)";
        };

        extraDomains = mkOption {
          type = types.listOf types.str;
          default = [ ];
          description = "Additional domains to block (not in blocklists)";
        };

        singleLabelKeys = mkOption {
          type = types.attrsOf types.nonEmptyStr;
          default = {
            local = "left as it is: whether names under .local resolve is the owner's decision (question 2 of the 2026-12-20 youtu.be status report); the list StevenBlack-everything carries the row `local`";
            sex = "kept: an adult TLD blocked whole is what the porn list is for (StevenBlack-everything row `www.sex`)";
            xxx = "kept: an adult TLD blocked whole is what the porn list is for (StevenBlack-everything row `www.xxx`)";
            broadcasthost = "kept: the hosts-file name of 255.255.255.255, a bare name nothing asks for (StevenBlack-everything row `broadcasthost`; a key of the mappings of 2026-12-12 and of generation 1080 alike)";
          };
          description = ''
            Keys of the processed mapping without a dot that are kept on
            purpose, each with its reason. dnsblockd strips one leading
            `www.` from every list row and its matcher walks up the labels,
            so such a key blocks every name under it: the row `www.be` became
            the key `be` and blocked the whole .be TLD (2026-12-19). The build
            of the mapping fails on any other key without a dot, naming the
            key and its list (scripts/lib/dns-blocker-single-label-gate.sh).
          '';
        };

        blocklistTrialUrls = mkOption {
          type = types.listOf types.str;
          default = [ ];
          example = [ "https://s3.amazonaws.com/lists.disconnect.me/simple_tracking.txt" ];
          description = ''
            TRIAL blocklist sources (upstream T197 — shadow evaluation
            only): fetched into a separate blocklist that feeds ONLY
            request_tracks.would_block with source prefix "trial:", never
            enforcing blocks. Observe verdicts on the dashboard before
            promoting a list into extraDomains or a fetched blocklist.

            Entries must be http(s) URLs with a host (the fetcher speaks
            nothing else); mirrors upstream's dns_blocklist_urls
            validation at eval time.
          '';
        };

        blocklistCacheDir = mkOption {
          type = types.str;
          default = "/var/lib/dnsblockd/blocklist-cache";
          description = ''
            Persistent home for the URL-blocklist last-known-good cache
            (dns_blocklist_cache_dir). The default lives under the unit's
            StateDirectory: a reboot combined with an upstream outage
            then still boots the CACHED blocklist instead of an empty one
            (PrivateTmp eats /tmp, so upstream's default cache location
            never survives a restart). Set to "" to restore upstream's
            os.TempDir() behavior. Must be absolute when set.
          '';
        };

        categories = mkOption {
          type = types.attrsOf types.str;
          default = { };
          description = "Domain suffix -> category for block page";
        };

        tempAllowAll = mkOption {
          type = types.bool;
          default = false;
          description = "Temporarily allow all DNS queries (skip blocklist loading). When true, dnsblockd resolves all queries without blocking.";
        };

        # ── DNS resolver options ──

        enableDNSSEC = mkOption {
          type = types.bool;
          default = true;
          description = "Enable DNSSEC validation in the embedded resolver";
        };

        dnsForwarders = mkOption {
          type = types.listOf types.str;
          default = [ ];
          description = ''
            Upstream DNS forwarders (tls://, https://, or host:port format).
            When empty (default), the embedded resolver performs full root recursion
            using IANA root hints and DNSSEC — no third-party dependency, maximum privacy.

            Set to forward through a trusted resolver when:
            - Behind a VPN/firewall that blocks port 53
            - ISP injects fake DNS responses
            - You want the speed of a caching forwarder

            Example: ["tls://194.242.2.2" "tls://9.9.9.9"]
          '';
        };

        localRecords = mkOption {
          type = types.attrsOf types.str;
          default = { };
          example = {
            "forgejo.home.lan." = "192.168.1.150";
          };
          description = "Static DNS A/AAAA records (domain → IP). Answered before blocklist or resolver lookup.";
        };

        localZones = mkOption {
          type = types.listOf types.str;
          default = [ ];
          example = [ "home.lan." ];
          description = "Local zone boundaries — returns NXDOMAIN for unknown names within these zones (like Unbound local-zone static). Prevents internal naming from leaking upstream.";
        };

        allowedNetworks = mkOption {
          type = types.listOf types.str;
          default = [ "127.0.0.0/8" ];
          description = "CIDR networks allowed to query the DNS resolver. Prevents open-resolver abuse.";
        };

        dnsIPv6Enabled = mkOption {
          type = types.bool;
          default = true;
          description = "Enable IPv6 upstream DNS resolution. Set to false on networks without global IPv6 (matches Unbound's do-ip6 = false).";
        };

        dnsEcsEnabled = mkOption {
          type = types.bool;
          default = false;
          description = ''
            Attach an EDNS Client Subnet (ECS) option to forwarded queries,
            masked to the configured prefix length (upstream never forwards
            the client's full IP). INERT by default (owner nod 2026-09-30):
            enabling trades privacy for CDN geo-routing accuracy — the
            forwarder (or authoritative server) learns the client's /24
            (IPv4) or /56 (IPv6) network locality instead of the resolver's
            address. Only worth enabling when recursive answers visibly
            geo-miss (e.g. CDN nodes continents away).
          '';
        };

        dnsEcsIpv4PrefixLen = mkOption {
          type = types.int;
          default = 0;
          description = ''
            IPv4 ECS prefix length. 0 (default) keeps upstream's /24 —
            the RFC 7871 sweet spot: one more bit would pin the client
            to a single address; fewer bits blur geo-routing gains.
          '';
        };

        dnsEcsIpv6PrefixLen = mkOption {
          type = types.int;
          default = 0;
          description = ''
            IPv6 ECS prefix length. 0 (default) keeps upstream's /56 —
            a typical end-site allocation (RFC 6177), matching the /24
            IPv4 choice in specificity.
          '';
        };

        tlsH3Enabled = mkOption {
          type = types.bool;
          default = false;
          description = ''
            Serve dnsblockd's own HTTP surfaces (block page, dashboard)
            over HTTP/3 (QUIC) in addition to HTTP/2, on the SAME port
            number as blockTLSPort (upstream koanf key tls_h3_enabled).
            INERT by default (owner-gated 2026-09-30): QUIC advertisement
            mainly helps high-latency links; on LAN the TCP block page is
            already sub-millisecond. Enabling adds a UDP listener on
            <blockTLSPort> — at the default 443 that port is already open
            host-wide (caddy h3 precedent; dropping UDP/443 once sent
            Alt-Svc-following clients into a blackhole), and the block
            page binds the SPECIFIC blockIP (192.168.1.200), so it
            coexists with caddy's wildcard UDP/443 bind. A non-default
            blockTLSPort needs <port>/udp opened in networking.firewall
            for off-LAN clients (LAN rides the trusted interface).
          '';
        };

        dnsReloadInterval = mkOption {
          type = types.str;
          default = "1h";
          description = "Blocklist hot-reload interval (Go duration format).";
        };

        dnsBlockResponse = mkOption {
          type = types.enum [
            "zero_ip"
            "nxdomain"
          ];
          default = "zero_ip";
          description = ''
            DNS response for blocked names. `zero_ip` is upstream's historical
            name for the ADDRESS answer: the name resolves to blockIP (never to
            0.0.0.0), which is what sends a browser to the block-page listener.
            `nxdomain` returns NXDOMAIN: faster, no block page, and nothing ever
            connects to blockIP.
          '';
        };

        dnsBlockTTL = mkOption {
          type = types.ints.positive;
          default = 60;
          description = "TTL (seconds) for block response DNS records. Lower values propagate policy changes faster at the cost of more client re-queries.";
        };

        dnsResolveTimeout = mkOption {
          type = types.str;
          default = "10s";
          description = "Per-query resolver timeout (Go duration). A SERVFAIL is sent to the client if no upstream response arrives in time. Increase for slow links.";
        };

        dnsRestartBackoff = mkOption {
          type = types.str;
          default = "1s";
          description = "Initial restart backoff after a DNS listener crash (Go duration). Doubles per failed attempt up to 10s, with ±20% jitter.";
        };

        dnsRateLimitPerSec = mkOption {
          type = types.ints.unsigned;
          default = 0;
          description = ''
            Maximum DNS queries per second per client IP (DoS protection).
            0 = disabled (default, matches upstream). Clients exceeding the limit
            receive REFUSED. Enable on any resolver reachable beyond a single
            trusted host.
          '';
        };

        dnsRateLimitBurst = mkOption {
          type = types.ints.unsigned;
          default = 0;
          description = ''
            Burst allowance for DNS rate limiting. 0 = disabled (default, matches upstream).
            Must be set when dnsRateLimitPerSec > 0.
          '';
        };

        dnsRateLimitMaxClients = mkOption {
          type = types.ints.positive;
          default = 10000;
          description = "Maximum tracked client IPs for rate limiting. Oldest entries are evicted when the table fills.";
        };

        # ── DNS-over-TLS (DoT) ──

        dnsTLSEnabled = mkOption {
          type = types.bool;
          default = false;
          description = "Enable DNS-over-TLS (DoT) listener on port 853. Requires ca_cert_file/ca_key_file (wired automatically via sops).";
        };

        dnsTLSPort = mkOption {
          type = types.port;
          default = 853;
          description = "Port for DNS-over-TLS listener.";
        };

        # ── DNS-over-HTTPS (DoH, RFC 8484) ──

        dnsDOHEnabled = mkOption {
          type = types.bool;
          default = false;
          description = "Enable DNS-over-HTTPS (DoH) listener. Requires ca_cert_file/ca_key_file (wired automatically via sops).";
        };

        dnsDOHPort = mkOption {
          type = types.port;
          default = 8443;
          description = "Port for DNS-over-HTTPS listener (must differ from tls_port and dnsTLSPort).";
        };

        dnsDOHPath = mkOption {
          type = types.str;
          default = "/dns-query";
          description = "URL path for DoH queries (RFC 8484 default).";
        };

        dnsDOHTrustedProxies = mkOption {
          type = types.listOf types.str;
          default = [ ];
          description = ''
            CIDR ranges trusted to set X-Forwarded-For for DoH ACL evaluation.
            Empty = never trust XFF (all queries appear to come from the proxy IP).
            Set when behind a known reverse proxy (e.g. ["10.0.0.0/8"]).
          '';
        };

        # ── Reverse proxy for temp-allowed domains ──

        proxyEnabled = mkOption {
          type = types.bool;
          default = false;
          description = ''
            Reverse-proxy temp-allowed domains to their real backend.
            Browsers cache the block IP, so after temp-allowing a domain the user
            often cannot reach the real site. The proxy fetches content transparently
            so the "Continue to site" link works immediately. SSRF-protected (blocks
            RFC1918, loopback, link-local, and CGNAT IPs); response body capped at 10MB.
          '';
        };

        oidcIssuerURL = mkOption {
          type = types.str;
          default = "";
          description = ''
            OIDC issuer URL for dashboard single sign-on (e.g.
            "https://auth.example.com"). Empty disables SSO; the auth token
            stays the only gate. The client secret is bridged from Pocket ID
            client-secrets provisioning (requires pocket-id-config.provision).
          '';
        };

        oidcClientID = mkOption {
          type = types.str;
          default = "dnsblockd";
          description = "OIDC client ID registered at the provider";
        };

        oidcRedirectURL = mkOption {
          type = types.str;
          default = "";
          description = ''
            External SSO callback URL, e.g.
            "https://dnsblock.example.com/auth/oidc/callback" (required when
            oidcIssuerURL is set).
          '';
        };

        oidcButtonText = mkOption {
          type = types.str;
          default = "";
          description = ''
            Optional provider-specific label for the SSO login button (e.g.
            "Sign in with Pocket ID"). Empty uses dnsblockd's generic
            "Sign in with SSO" default.
          '';
        };

        proxyConnectTimeout = mkOption {
          type = types.str;
          default = "10s";
          description = "Timeout for connecting to the real backend through the proxy (Go duration).";
        };

        proxyUpstreamDNS = mkOption {
          type = types.listOf types.str;
          default = [ ];
          description = ''
            DNS servers used by the proxy to resolve real backend IPs.
            Must bypass dnsblockd's own resolver to prevent loops.
            When empty, dnsblockd uses its compiled-in defaults (Cloudflare, Google, Quad9).
            Example: ["1.1.1.1:53" "8.8.8.8:53"]
          '';
        };

        proxyTLSPassthrough = mkOption {
          type = types.bool;
          default = true;
          description = ''
            Splice HTTPS connections for temp-allowed domains to the real backend
            at the TCP layer (SNI routing), so browsers get the backend's real
            certificate without trusting the dnsblockd CA. Filter domains
            (proxyFilterDomains) never splice regardless — their TLS must
            terminate on the operator CA for script injection (ADR-0018).
          '';
        };

        # ── Scoped filter proxy (ADR-0018) ──

        proxyFilterDomains = mkOption {
          type = types.listOf types.str;
          default = [ ];
          description = ''
            Registrable-domain suffixes answered with the block IP so the L7
            proxy can serve the real upstream and inject the classifier script
            (ADR-0018 scoped DNS lie). TLS for these domains always terminates
            on the operator CA — devices must trust the dnsblockd CA. Empty =
            feature off. Precedence: allowlist > filter > block. Requires
            dnsBlockResponse "zero_ip" (a lie needs an address; upstream
            rejects the NXDOMAIN combination at startup). The filter set is
            read at startup — changes restart the service (blocklist feeds
            keep their own hot reload).
          '';
        };

        proxyInjectScriptURL = mkOption {
          type = types.nullOr types.str;
          default = null;
          description = ''
            Script injected into strict text/html 200 responses (<=2MB) on
            filter domains — typically the nsfw-classifier's
            http://<host>:<port>/inject/filter.js. Empty disables injection
            (zero-touch passthrough). Passed via the DNSBLOCKD_PROXY_INJECT_SCRIPT_URL
            env var, NOT the YAML: the config file lands world-readable in the
            Nix store and the URL can carry a sensitive host:port (same rule
            as upstream's auth_token).
          '';
        };

        proxyInjectStripCSP = mkOption {
          type = types.bool;
          default = true;
          description = "Strip upstream Content-Security-Policy headers on injected filter-proxy responses only (inert while proxyInjectScriptURL is null).";
        };

        # ── Gateway mode (ADR-0011, default OFF) ──

        gatewayEnabled = mkOption {
          type = types.bool;
          default = false;
          description = ''
            Gateway mode (ADR-0011): DNS-lie capture. While enabled, every
            non-blocked, non-allowlisted A/AAAA answer points at gatewayIpv4
            and the widened SNI splice / L7 proxy carry the resulting traffic
            content-blind, one flow row per connection. Capture authority is
            DNS trust, not network position: hardcoded-IP apps, device-level
            DoH/DoT, and UDP flows bypass by construction (residual-bypass
            matrix, ADR-0011). Requires proxyEnabled and gatewayIpv4
            (asserted). By-name non-TLS protocols (SSH to public hosts)
            refuse loudly at the gateway — the local-zone record is the
            escape hatch; the gateway host itself should resolve through the
            gateway-free failover peer (dns-resolver.nix) to keep operator
            SSH working.
          '';
        };

        gatewayIpv4 = mkOption {
          type = types.nullOr types.str;
          default = null;
          description = ''
            IPv4 address the DNS lie hands out (required when gatewayEnabled,
            asserted): must be the address the block-page/splice TLS
            listener answers on — in this wrapper that is always blockIP,
            and the assertion pins the equality (a lie pointing anywhere
            else lands where nothing listens).
          '';
        };

        gatewayIpv6 = mkOption {
          type = types.nullOr types.str;
          default = null;
          description = ''
            IPv6 address handed out for AAAA while lying. Null answers AAAA
            empty NOERROR (clients fall back to the A lie at the cost of
            happy-eyeballs latency on dual-stack clients). Leave null on
            hosts without global IPv6.
          '';
        };

        gatewayTtl = mkOption {
          type = types.int;
          default = 60;
          description = ''
            TTL (seconds) stamped on lie answers (upstream bounds 5-3600).
            Bounds off-switch recovery — clients re-resolve within this TTL
            after POST /api/gateway/off — and lie staleness while enabled.
          '';
        };

        gatewayMaxConnections = mkOption {
          type = types.int;
          default = 2048;
          description = ''
            Cap on concurrent gateway connections (splice + L7; upstream
            bounds 1-65535). Overflow is rejected with a counter, never
            silently evicted. The unit's LimitNOFILE scales from this (two
            sockets per flow) when the gateway is enabled.
          '';
        };

        gatewayLanRanges = mkOption {
          type = types.listOf types.str;
          default = [ ];
          description = ''
            CIDRs the gateway may splice-dial INTO (NAS, printers,
            self-hosted services; upstream caps 64 entries and rejects
            0.0.0.0/0 and ::/0 — LAN trust is an explicit allow-set). Without
            a range the SSRF floor refuses every private destination.
            Splice-only trust: traffic to these ranges is relayed
            content-blind, never terminated.
          '';
        };

        gatewayBlockExternalDoh = mkOption {
          type = types.bool;
          default = false;
          description = ''
            Block the well-known external DoT/DoH provider endpoints
            (dns.google, cloudflare-dns.com, dns.quad9.net, ...) while the
            gateway lies, so configured devices cannot route encrypted DNS
            around the capture. Endpoints answer as BLOCKED; a policy allow
            never reopens them (only the operator allowlist outranks the
            preset). IP-hardened endpoints bypass by construction regardless
            — the README residual-bypass matrix documents that half. Upstream
            warns while the lie is armed without this preset.
          '';
        };

        gatewayDecryptDomains = mkOption {
          type = types.listOf types.str;
          default = [ ];
          description = ''
            TLS decryption overlay (ADR-0021), operator opt-in, default off:
            suffix list of domains whose captured flows TERMINATE on the
            operator CA (ca_cert_file/ca_key_file) instead of splicing. The
            request rides the L7 proxy and tracking records it at the
            tracking_mode rung (URLs/headers/bodies per mode). Clients must
            trust the CA or TLS fails loudly (same class as block certs);
            enrolled devices come from dnsblockd-cert-trust (Firefox policy
            + NSS import) — list ONLY devices whose browsers trust the CA
            (Android Chrome ignores user certs for browsing: never list a
            phone). Single-label entries ("com") are valid suffixes — they
            match every host under the TLD (filterdomain walks parent
            labels). The control tier always wins: paused devices and
            policy-blocked domains never decrypt. Requires gatewayEnabled
            and blockTLSPort > 0 (asserted); caps at 256 entries (upstream
            maxGatewayDecryptDomains).
          '';
        };

        gatewayDecryptDevices = mkOption {
          type = types.listOf types.str;
          default = [ ];
          description = ''
            Device IDs (services.dns-blocker.devices) that decrypt. Empty
            (default) = the domain grant applies to EVERY lied client —
            including unenrolled ones, whose TLS then fails loudly; non-empty
            = only the listed devices decrypt, everyone else splices
            (single-operator posture: list the CA-enrolled devices). Entries
            must reference declared device ids (asserted); cap 64 (upstream
            maxGatewayDecryptDevices).
          '';
        };

        gatewayDecryptExcludeDomains = mkOption {
          type = types.listOf types.str;
          default = [ ];
          description = ''
            Pinning/bot-wall escape hatch (ADR-0021): suffix list that WINS
            over gatewayDecryptDomains — excluded domains always splice with
            real certificates so certificate-pinned apps and fingerprint-
            sensitive origins (Cloudflare-class bot walls rejecting the
            re-originated Go TLS client) keep working. Cap 256 (upstream
            maxGatewayDecryptDomains, the same bound as the decrypt list).
          '';
        };

        # ── Device + user registry (household attribution) ──

        devices = mkOption {
          type = types.listOf (
            types.submodule {
              options = {
                id = mkOption {
                  # Upstream cap: lowercase-slug ids, max 256 devices.
                  type = types.strMatching "[a-z0-9]([a-z0-9-]*[a-z0-9])?";
                  description = "Stable device id (lowercase slug). Only the id is persisted in tracking rows; name/group are config-owned display data.";
                };
                name = mkOption {
                  type = types.str;
                  description = "Display name shown in the dashboard Top Clients table.";
                };
                group = mkOption {
                  type = types.nullOr types.str;
                  default = null;
                  description = "Optional group tag (e.g. \"kids\") addressable by policies.";
                };
                ips = mkOption {
                  type = types.listOf types.str;
                  default = [ ];
                  description = "Stable IP addresses or CIDRs of this device (max 16; merged into one dashboard row).";
                };
              };
            }
          );
          default = [ ];
          description = ''
            Device registry for per-device attribution. DNS and HTTP tracking
            rows carry the device id so the dashboard can answer "which device
            queried it"; declaring devices also enables per-device pause and
            device-scoped temp-allows. Requires dnsblockd >= v0.9.3 (T309: a
            configured device's block-page Allow never unblocked it before).
            DHCP-lease discovery: GET /api/devices/candidates lists active
            leases not yet covered here.
          '';
        };

        users = mkOption {
          type = types.listOf (
            types.submodule {
              options = {
                name = mkOption {
                  type = types.str;
                  description = "Owner display name (max 64 chars, PII — redacted below METADATA_AND_DNS like device names).";
                };
                devices = mkOption {
                  type = types.listOf types.str;
                  default = [ ];
                  description = "Device ids owned by this user (must resolve to declared devices; each device at most one owner).";
                };
              };
            }
          );
          default = [ ];
          description = "Static users: persons who own declared devices. Renders an owner chip next to devices in Top Clients / Device Activity.";
        };

        policies = mkOption {
          type = types.listOf (
            types.submodule {
              options = {
                name = mkOption {
                  # Upstream policy.ValidSlug: 1-64 chars of a-z, 0-9, dashes.
                  type = types.strMatching "[a-z0-9-]{1,64}";
                  description = "Unique policy name (lowercase slug).";
                };
                groups = mkOption {
                  type = types.listOf types.str;
                  default = [ ];
                  description = "Device group tags the policy targets (each must be the group value of at least one declared device).";
                };
                devices = mkOption {
                  type = types.listOf types.str;
                  default = [ ];
                  description = "Device ids the policy targets (must resolve to declared devices).";
                };
                allow = mkOption {
                  type = types.listOf types.str;
                  default = [ ];
                  description = "Domains always allowed for the targets while the schedule is active (max 512, upstream cap).";
                };
                block = mkOption {
                  type = types.listOf types.str;
                  default = [ ];
                  description = "Domains always blocked for the targets while the schedule is active (max 512, upstream cap).";
                };
                schedule = mkOption {
                  type = types.str;
                  default = "";
                  description = ''
                    Active window(s), comma-separated HH:MM-HH:MM
                    ("22:00-07:00,12:00-13:00"; max 16 windows, zero-padded
                    clock form). Empty = always active; outside the window
                    the policy is inert.
                  '';
                };
              };
            }
          );
          default = [ ];
          description = ''
            Per-device/group policies: scheduled allow/block lists layered
            over the global blocklists. Policies in config are enforced on
            their targets within the schedule (no separate enabled flag
            upstream — remove a policy to stop enforcing it). Tuning:
            GET /api/policies/shadow (Bearer token, same as the dashboard
            API) aggregates would-have-blocked verdicts on allowed queries
            per source; GET /api/policies/shadow/impact aggregates verdict
            deltas — measure coverage before/after tightening a policy.
          '';
        };
      };

      config = lib.mkIf cfg.enable {
        # The mapping derivation with its whole-TLD gate: the handle for the
        # fixture check that pins the gate's wiring and for a build of the
        # mapping alone (a list refresh).
        system.build.dnsBlockerMapping = processedBlocklist;

        networking.firewall.allowedTCPPorts = lib.mkIf cfg.openFirewall (
          lib.optional (cfg.blockPort > 0) cfg.blockPort
          ++ lib.optional (cfg.blockTLSPort > 0) cfg.blockTLSPort
        );

        assertions = [
          {
            assertion = builtins.all (key: builtins.match "[a-z0-9]([a-z0-9-]*[a-z0-9])?" key != null) (
              builtins.attrNames cfg.singleLabelKeys
            );
            message = "services.dns-blocker.singleLabelKeys: every key must be one label without a dot (a-z, 0-9 and inner hyphens), because the gate compares them with the mapping keys that have no dot: ${toString (builtins.attrNames cfg.singleLabelKeys)}";
          }
          {
            assertion = cfg.allowedNetworks != [ ];
            message = "services.dns-blocker.allowedNetworks must not be empty — an empty ACL makes dnsblockd an open resolver.";
          }
          {
            assertion = cfg.localZones != [ ] || cfg.localRecords == { };
            message = "services.dns-blocker.localZones must be set when localRecords has entries — without zone boundaries, unknown names in local zones leak upstream.";
          }
          {
            # Upstream NewHandler rejects filter domains under NXDOMAIN block
            # mode (ErrFilterNeedsAddressResponse): the scoped DNS lie needs an
            # address to answer with. Fail at eval instead of crash-looping
            # the sole LAN resolver at boot.
            assertion = cfg.proxyFilterDomains == [ ] || cfg.dnsBlockResponse == "zero_ip";
            message = "services.dns-blocker.proxyFilterDomains requires dnsBlockResponse \"zero_ip\" (upstream ErrFilterNeedsAddressResponse: a DNS lie needs an address).";
          }
          {
            # SystemNix-side assert because UPSTREAM HAS NONE (verified
            # 2026-10-28 at lock rev f9bb6477: SetInjectScript, server/proxy.go:154,
            # assigns the string and returns — no scheme, host or reachability
            # check). A typo'd URL therefore does not fail the unit or any
            # check: the injection simply never becomes valid markup, the page
            # renders as if the filter were off, and nothing reports it (the
            # fail-open-with-no-signal class). Require the shape the proxy can
            # actually emit into a src="" attribute.
            assertion =
              cfg.proxyInjectScriptURL == null
              || builtins.match "https?://[^[:space:]\"]+" cfg.proxyInjectScriptURL != null;
            message = "services.dns-blocker.proxyInjectScriptURL must be an http(s) URL with a host (upstream validates NOTHING here — a typo fails open at runtime with no signal).";
          }
          {
            # Gateway mode hard rules (mirrored from upstream validation.go +
            # nix/modules/nixos/assertions.nix — the sole resolver must fail
            # at eval, never crash-loop at boot). The capture authority IS
            # the DNS lie, so every rule is about WHERE the lie points and
            # what must exist behind it.
            assertion =
              !cfg.gatewayEnabled
              || (
                cfg.proxyEnabled
                && cfg.gatewayIpv4 != null
                && cfg.gatewayIpv4 == cfg.blockIP
                && cfg.gatewayTtl >= 5
                && cfg.gatewayTtl <= 3600
                && cfg.gatewayMaxConnections >= 1
                && cfg.gatewayMaxConnections <= 65535
                && builtins.length cfg.gatewayLanRanges <= 64
              );
            message = ''
              services.dns-blocker gateway violations: gatewayEnabled requires proxyEnabled (upstream: the splice/L7 proxy carries the captured traffic),
              requires gatewayIpv4, pins gatewayIpv4 == blockIP (this wrapper's block-page/splice TLS listener answers ONLY on blockIP — a lie pointing
              anywhere else lands where nothing listens), gatewayTtl within 5-3600 and gatewayMaxConnections within 1-65535 (upstream hard bounds),
              gatewayLanRanges capped at 64 (upstream cap).
            '';
          }
          {
            # Upstream rejects 0.0.0.0/0 and ::/0 in gateway_lan_ranges
            # (LAN trust is an explicit allow-set, never the internet).
            assertion = builtins.all (r: r != "0.0.0.0/0" && r != "::/0") cfg.gatewayLanRanges;
            message = "services.dns-blocker.gatewayLanRanges must never contain 0.0.0.0/0 or ::/0 (LAN trust is an explicit allow-set — upstream rejects the any-range).";
          }
          {
            # Decrypt overlay hard rules (mirrored from upstream
            # validation.go validateGatewayDecryptRules — the overlay is
            # meaningless outside an armed gateway with a TLS listener, and
            # device scoping must name declared devices; caps keep the
            # bounded-memory posture). Tracking-rung rule: mirrored as a
            # warning below, advisory like upstream's gateway_decrypt_tracking_rung.
            assertion =
              (
                cfg.gatewayDecryptDomains == [ ]
                && cfg.gatewayDecryptDevices == [ ]
                && cfg.gatewayDecryptExcludeDomains == [ ]
              )
              || (
                cfg.gatewayEnabled
                && cfg.blockTLSPort > 0
                && builtins.length cfg.gatewayDecryptDomains <= 256
                && builtins.length cfg.gatewayDecryptDevices <= 64
                && builtins.length cfg.gatewayDecryptExcludeDomains <= 256
                && builtins.all (id: builtins.elem id (map (d: d.id) cfg.devices)) cfg.gatewayDecryptDevices
              );
            message = ''
              services.dns-blocker decrypt-overlay violations: any gatewayDecrypt* list requires gatewayEnabled (the overlay is
              meaningless without the DNS lie — upstream gateway_decrypt_requires_gateway) and blockTLSPort > 0 (termination
              rides the TLS listener — upstream gateway_decrypt_requires_tls); gatewayDecryptDomains/excludes capped at 256 and
              devices at 64 (upstream maxGatewayDecrypt*); gatewayDecryptDevices must reference declared services.dns-blocker.devices
              ids (upstream gateway_decrypt_devices_known).
            '';
          }
          {
            assertion = !(cfg.dnsRateLimitPerSec > 0) || cfg.dnsRateLimitBurst > 0;
            message = "services.dns-blocker.dnsRateLimitBurst must be > 0 when dnsRateLimitPerSec is enabled.";
          }
          {
            # The wait-listener gate must stay strictly inside the start-job
            # envelope: ExecStartPre + poll share TimeoutStartSec, and a poll
            # budget at/over the envelope turns a healthy-but-slow boot into
            # a timeout kill (sole-resolver downtime from its own guard —
            # the 2026-10-20 budget-verification finding in reverse).
            assertion = listenerWaitBudgetSec < timeoutStartBudgetSec;
            message = "dnsblockd-wait-listener poll budget (${toString listenerWaitBudgetSec}s) must stay strictly inside TimeoutStartSec (${toString timeoutStartBudgetSec}s) — a poll that can outlive the envelope kills healthy slow boots.";
          }
          {
            assertion = !cfg.dnsTLSEnabled || cfg.dnsTLSPort != cfg.dnsDOHPort || !cfg.dnsDOHEnabled;
            message = "services.dns-blocker.dnsTLSPort and dnsDOHPort must differ to avoid bind conflict.";
          }
          {
            assertion = !cfg.dnsDOHEnabled || cfg.dnsDOHPort != cfg.blockTLSPort;
            message = "services.dns-blocker.dnsDOHPort must differ from blockTLSPort to avoid bind conflict.";
          }
          {
            # Upstream hard-caps (config load fails beyond them) — fail at
            # eval instead of at boot, where the sole DNS resolver would die.
            assertion =
              builtins.length cfg.devices <= 256 && builtins.all (d: builtins.length d.ips <= 16) cfg.devices;
            message = "services.dns-blocker.devices exceeds upstream caps (256 devices, 16 IPs each).";
          }
          {
            assertion = lib.unique (map (d: d.id) cfg.devices) == map (d: d.id) cfg.devices;
            message = "services.dns-blocker.devices has duplicate ids.";
          }
          {
            # Overlapping exact IPs/CIDRs across devices would race the
            # attribution walk; identical strings are always wrong, subnet
            # overlap is the config author's judgment.
            assertion =
              lib.unique (lib.concatMap (d: d.ips) cfg.devices) == lib.concatMap (d: d.ips) cfg.devices;
            message = "services.dns-blocker.devices has duplicate IPs across devices.";
          }
          {
            assertion =
              let
                declared = map (d: d.id) cfg.devices;
                dangling = lib.subtractLists declared (lib.concatMap (u: u.devices) cfg.users);
              in
              dangling == [ ];
            message = "services.dns-blocker.users references undeclared devices.";
          }
          {
            # Upstream: each device has at most one owner.
            assertion =
              lib.unique (lib.concatMap (u: u.devices) cfg.users) == lib.concatMap (u: u.devices) cfg.users;
            message = "services.dns-blocker.users assigns a device to more than one owner.";
          }
          {
            # Upstream policy caps (policy.MaxPolicies 64, MaxDomainsPerArc
            # 512, MaxWindows 16) — config load fails beyond them; fail at
            # eval instead of at boot, where the sole DNS resolver would die.
            assertion =
              builtins.length cfg.policies <= 64
              && builtins.all (
                p:
                builtins.length p.allow <= 512
                && builtins.length p.block <= 512
                && (p.schedule == "" || builtins.length (lib.splitString "," p.schedule) <= 16)
              ) cfg.policies;
            message = "services.dns-blocker.policies exceeds upstream caps (64 policies, 512 domains per allow/block list, 16 schedule windows).";
          }
          {
            # Upstream ErrDuplicateName.
            assertion = lib.unique (map (p: p.name) cfg.policies) == map (p: p.name) cfg.policies;
            message = "services.dns-blocker.policies has duplicate names.";
          }
          {
            # Upstream ErrNoTargets: a policy without devices or groups is
            # dead config (never applies to anyone).
            assertion = builtins.all (p: p.devices != [ ] || p.groups != [ ]) cfg.policies;
            message = "services.dns-blocker.policies: every policy must target at least one device or group.";
          }
          {
            assertion =
              let
                declared = map (d: d.id) cfg.devices;
                dangling = lib.subtractLists declared (lib.concatMap (p: p.devices) cfg.policies);
              in
              dangling == [ ];
            message = "services.dns-blocker.policies references undeclared devices.";
          }
          {
            assertion =
              let
                knownGroups = lib.filter (g: g != null) (map (d: d.group) cfg.devices);
                dangling = lib.subtractLists knownGroups (lib.concatMap (p: p.groups) cfg.policies);
              in
              dangling == [ ];
            message = "services.dns-blocker.policies references device groups that no declared device carries.";
          }
          {
            # Upstream ParseWindows accepts zero-padded HH:MM-HH:MM windows
            # (Atoi also takes unpadded forms; the wrapper pins the canonical
            # padded form so configs stay uniform).
            assertion = builtins.all (
              p:
              p.schedule == ""
              || builtins.all (
                w: builtins.match "([01][0-9]|2[0-3]):[0-5][0-9]-([01][0-9]|2[0-3]):[0-5][0-9]" w != null
              ) (lib.splitString "," p.schedule)
            ) cfg.policies;
            message = "services.dns-blocker.policies schedule must be comma-separated zero-padded HH:MM-HH:MM windows (e.g. \"22:00-07:00\").";
          }
          {
            # Upstream errInvalidBlocklistURL applies to dns_blocklist_urls;
            # trial URLs ride the SAME fetcher — reject unloadable entries
            # at eval instead of at first reload.
            assertion = builtins.all (u: builtins.match "https?://[^/]+.*" u != null) cfg.blocklistTrialUrls;
            message = "services.dns-blocker.blocklistTrialUrls entries must be http(s) URLs with a host (the upstream fetcher speaks nothing else).";
          }
          {
            # Upstream errInvalidBlocklistCacheDir.
            assertion = cfg.blocklistCacheDir == "" || lib.hasPrefix "/" cfg.blocklistCacheDir;
            message = "services.dns-blocker.blocklistCacheDir must be an absolute path (a relative path would silently land outside persisted storage).";
          }
          {
            # Upstream ecs.go masks client IPs to the prefix length; a
            # prefix past the address family's bit length is nonsense
            # config (ipv4BitLength 32 / ipv6BitLength 128). No
            # config-level validation upstream — fail at eval instead.
            assertion =
              (cfg.dnsEcsIpv4PrefixLen == 0 || (cfg.dnsEcsIpv4PrefixLen >= 1 && cfg.dnsEcsIpv4PrefixLen <= 32))
              && (
                cfg.dnsEcsIpv6PrefixLen == 0 || (cfg.dnsEcsIpv6PrefixLen >= 1 && cfg.dnsEcsIpv6PrefixLen <= 128)
              );
            message = "services.dns-blocker ECS prefix lengths must be 0 (upstream default) or within the address family (IPv4 1-32, IPv6 1-128).";
          }
          {
            # Upstream errH3RequiresTLSPort (validation.go
            # tls_h3_requires_tls_port): HTTP/3 terminates QUIC on the same
            # port number as the HTTPS block page listener — h3 without a
            # TLS port is rejected at startup, so fail at eval instead.
            assertion = !cfg.tlsH3Enabled || cfg.blockTLSPort > 0;
            message = "services.dns-blocker.tlsH3Enabled requires blockTLSPort > 0 (upstream: HTTP/3 terminates QUIC on the same port number as the HTTPS block page listener).";
          }
        ];

        # Advisory warnings, advisory because the failure mode is degradation,
        # not crash. First: an address-less block answer leaves the block-page
        # listener without traffic. The gateway ones (upstream nix
        # assertions.nix carries the same two as lib.optional warnings):
        # encrypted-DNS bypass traffic simply escapes the capture, and
        # CA-terminated gateway HTTPS simply breaks untrusting clients loudly.
        warnings =
          lib.optional (cfg.dnsBlockResponse == "nxdomain")
            "services.dns-blocker: dnsBlockResponse is \"nxdomain\": blocked names get no address, so no client is ever sent to the block-page listener on ${cfg.blockIP}:${toString cfg.blockPort}; its open ports serve nothing."
          ++ lib.optionals cfg.gatewayEnabled (
            (lib.optional (!cfg.gatewayBlockExternalDoh) ''
              services.dns-blocker: gateway_enabled with gateway_block_external_doh=false — configured devices can route encrypted DNS around the lie and bypass the capture entirely; the DNS-tier preset costs nothing, enable it.
            '')
            ++ (lib.optional (!cfg.proxyTLSPassthrough) ''
              services.dns-blocker: gateway_enabled with proxy_tls_passthrough=false — gateway HTTPS is L7-terminated on your CA, so every client must trust the dnsblockd CA or the site breaks loudly (the splice default avoids this).
            '')
            ++ (lib.optional (cfg.dnsIPv6Enabled && cfg.gatewayIpv6 == null) ''
              services.dns-blocker: gateway_enabled with dns_ipv6_enabled but no gateway_ipv6 — AAAA answers empty NOERROR while lying and dual-stack clients pay happy-eyeballs latency per connection; set gateway_ipv6 to lie v6 too.
            '')
          )
          ++ (lib.optional (cfg.gatewayDecryptDomains != [ ] && cfg.trackingMode == "METRICS_ONLY") ''
            services.dns-blocker: gateway_decrypt_domains set with trackingMode = "METRICS_ONLY" — below METADATA_ONLY a decrypted flow records no URL-level truth at all; raise trackingMode or decrypt knowingly blind (upstream gateway_decrypt_tracking_rung, ADR-0021).
          '');

        # lib.mkMerge, NOT `{ … } // (lib.mkIf …)`: `//` is a SHALLOW merge,
        # so the conditional allowlist-backup leg's `services.<unit>` keys
        # REPLACED the whole resolver `services` attrset (and, worse, its
        # mkIf attrset made the module system treat the ENTIRE `systemd`
        # value as conditional on cfg.allowlistBackup.enable — so on pool
        # hosts the only surviving units were the backup pair, and on
        # pool-less hosts dnsblockd had no unit at all). Live 2026-10-28:
        # evo-x2 built etc/systemd/system/dnsblockd.service with NO
        # ExecStart, and flake/parts/checks/dnsblockd-guards.nix went red on
        # the missing ExecStartPost. mkMerge merges the nested option paths
        # deeply, which is what both legs need.
        systemd = lib.mkMerge [
          {
            services = {
              # Bridges the Pocket ID client secret into an env file dnsblockd
              # can consume (LoadCredential pattern — mirrors browser-history).
              # When the secret is missing the unit exits 0 WITHOUT writing the
              # env file, so SSO stays off instead of crash-looping the DNS
              # path.
              dnsblockd-oidc-secret =
                lib.mkIf (cfg.oidcIssuerURL != "" && (config.services.pocket-id-config.provision.enable or false))
                  {
                    description = "dnsblockd — Pocket ID OIDC client secret provisioning";
                    after = [ "pocket-id-provision.service" ];
                    wants = [ "pocket-id-provision.service" ];
                    before = [ "dnsblockd.service" ];
                    wantedBy = [ "dnsblockd.service" ];
                    startLimitBurst = 5;
                    startLimitIntervalSec = 300;

                    serviceConfig = {
                      Type = "oneshot";
                      RemainAfterExit = true;
                      StateDirectory = "dnsblockd-oidc";
                      LoadCredential = [
                        "pocket-id-secret:${
                          config.services.pocket-id.dataDir or "/var/lib/pocket-id"
                        }/client-secrets/${cfg.oidcClientID}"
                      ];
                    };

                    path = [ pkgs.coreutils ];

                    script = ''
                      SECRET_FILE="$CREDENTIALS_DIRECTORY/pocket-id-secret"

                      if [ ! -s "$SECRET_FILE" ]; then
                        echo "dnsblockd-oidc-secret: Pocket ID secret not found — removing env file so SSO stays off"
                        rm -f "${oidcEnvFile}"
                        exit 0
                      fi

                      install -d -m 0755 "$(dirname "${oidcEnvFile}")"
                      echo "DNSBLOCKD_OIDC_CLIENT_SECRET=$(cat "$SECRET_FILE")" > "${oidcEnvFile}"
                      chmod 600 "${oidcEnvFile}"
                      echo "dnsblockd-oidc-secret: Pocket ID client secret written"
                    '';
                  };

              dnsblockd-attach-ip = {
                description = "Attach dnsblockd block IP to ${cfg.blockInterface}";
                wantedBy = [ "multi-user.target" ];
                after = [
                  "sys-subsystem-net-devices-${cfg.blockInterface}.device"
                  "network-online.target"
                ];
                wants = [
                  "sys-subsystem-net-devices-${cfg.blockInterface}.device"
                  "network-online.target"
                ];
                inherit onFailure;
                startLimitBurst = 5;
                startLimitIntervalSec = 300;
                restartTriggers = [ (lib.getExe attachIPScript) ];
                serviceConfig = lib.mkMerge [
                  {
                    Type = "oneshot";
                    RemainAfterExit = true;
                    ExecStart = lib.getExe attachIPScript;
                  }
                  (harden {
                    ProtectHome = false;
                    CapabilityBoundingSet = "CAP_NET_ADMIN";
                    NoNewPrivileges = false;
                  })
                  (serviceOneshotDefaults { })
                ];
              };

              dnsblockd = {
                description = "DNS Block Page Server + Embedded Resolver";
                after = [
                  "dnsblockd-attach-ip.service"
                  "sops-nix.service"
                ]
                ++ lib.optionals (cfg.oidcIssuerURL != "") [ "dnsblockd-oidc-secret.service" ];
                wants = [
                  "dnsblockd-attach-ip.service"
                  "sops-nix.service"
                ]
                ++ lib.optionals (cfg.oidcIssuerURL != "") [ "dnsblockd-oidc-secret.service" ];
                wantedBy = [ "multi-user.target" ];
                # P0: Discord page alongside the desktop toast — the sole
                # resolver's death must not depend on the desktop session.
                onFailure = onFailureP0;
                restartTriggers = [
                  dnsblockdConfigFile
                  pkgs.dnsblockd
                ];
                unitConfig = {
                  StartLimitBurst = 10;
                  StartLimitIntervalSec = 120;
                };

                serviceConfig =
                  let
                    initScript = pkgs.writeShellApplication {
                      name = "dnsblockd-init";
                      runtimeInputs = [ pkgs.coreutils ];
                      text = ''
                        install -d -m 0755 -o root -g root /var/lib/dnsblockd
                        for db in tracking.db journal.db; do
                          for path in "/var/lib/dnsblockd/$db" "/var/lib/dnsblockd/$db-wal" "/var/lib/dnsblockd/$db-shm" "/var/lib/dnsblockd/$db-journal"; do
                            if [ -e "$path" ]; then
                              chown root:root "$path"
                              chmod 0644 "$path"
                            fi
                          done
                        done
                      '';
                    };
                    secretCheck = pkgs.writeShellApplication {
                      name = "dnsblockd-wait-secrets";
                      runtimeInputs = [ pkgs.coreutils ];
                      text = ''
                        for _ in $(seq 1 30); do
                          if [ -s "${caCert}" ] && [ -s "${caKey}" ]; then
                            exit 0
                          fi
                          sleep 1
                        done
                        echo "ERROR: sops secrets not available after 30s: ${caCert}, ${caKey}" >&2
                        exit 1
                      '';
                    };
                    # Readiness smoke for the 2026-10-12 13:06 startup-hang class:
                    # a wedged init logs phases 1-3 then never reaches
                    # listeners_start, and with Type=simple the unit reads
                    # "active" immediately so TimeoutStartSec NEVER fires — the
                    # resolver died silently for 8+ minutes host-wide. Bounded
                    # poll (listenerWaitBudgetSec, journal-sized — see the
                    # module let): no listener = fail the
                    # start job → Restart=always retries + OnFailure alerts,
                    # instead of an invisible outage. If the probe tooling
                    # itself cannot run inside the sandbox, fail OPEN (warn) —
                    # a monitoring blind spot must never kill the sole DNS
                    # resolver.
                    # The observed contract is DNS on `ports.dns-blocker` (53)
                    # over UDP and TCP — the same value the render writes into
                    # dns_port, so gate and binary cannot drift apart. A single
                    # transport is warned, not failed: a degraded resolver is
                    # not a dead one, and killing it is the outage class this
                    # gate exists to prevent. checks.dnsblockd-readiness-gate
                    # proves both verdicts against fixture listener maps.
                    # Poll budget: 300s, JOURNAL-MEASURED (2026-10-20 task-queue
                    # verification of the original 60s guess — which sat INSIDE
                    # the healthy-but-slow distribution and would have killed
                    # the resolver mid-load: observed healthy tail spans 61.5s
                    # to 255.5s start→listeners (worst: the 2026-10-18 01:42:40
                    # boot, server_init 246.4s, the 3.9M-entry blocklist load;
                    # second-worst 115.5s on 2026-10-19 04:05). A killed healthy
                    # start restart-churns to
                    # StartLimitBurst = sole-resolver downtime caused by its own
                    # guard — the exact heavyDB-gate class this budget had to
                    # respect. Binding + envelope relationship live at the
                    # module let (listenerWaitBudgetSec/timeoutStartBudgetSec).
                    listenerWait = pkgs.writeShellApplication {
                      name = "dnsblockd-wait-listener";
                      runtimeInputs = [
                        pkgs.coreutils
                        pkgs.iproute2
                      ];
                      text = ''
                        # Port contract: the gate proves the port the binary
                        # ACTUALLY serves DNS on, never the block page. This
                        # probed cfg.blockPort until 2026-10-28 — a Caddy-adjacent
                        # proxy port — leaving the sole-resolver contract
                        # unwatched by its own gate (review issue #2).
                        dnsPort="${toString ports.dns-blocker}"
                        # Test seams, set ONLY by checks.dnsblockd-readiness-gate.
                        # Production resolves both from these defaults; the unit
                        # inherits no ambient environment.
                        budget="''${DNSBLOCKD_LISTENER_WAIT_BUDGET:-${toString listenerWaitBudgetSec}}"
                        ssCmd="''${DNSBLOCKD_LISTENER_WAIT_SS:-ss}"

                        # ss -ltnu = listening TCP + UDP, numeric. The local-address
                        # column ends at whitespace, so suffix-matching ":<port>" is
                        # exact (:5355 ends in 5355, never in ":53").
                        # A function, not `$( "$var" … )`: the repo's nullglob audit
                        # rejects command indirection through a variable (an empty
                        # $var silently runs nothing).
                        ssProbe() {
                          "$ssCmd" -ltnuH
                        }
                        probe() {
                          dnsTcp=0
                          dnsUdp=0
                          local proto _state _recvq _sendq localAddr _peer
                          while read -r proto _state _recvq _sendq localAddr _peer; do
                            case "$localAddr" in
                              *":$dnsPort") ;;
                              *) continue ;;
                            esac
                            case "$proto" in
                              tcp) dnsTcp=1 ;;
                              udp) dnsUdp=1 ;;
                            esac
                          done <<< "$listeners"
                        }
                        sample() {
                          if ! listeners="$(ssProbe 2>/dev/null)"; then
                            return 2
                          fi
                          probe
                        }

                        if ! sample; then
                          echo "WARNING: ss probe unavailable in sandbox — listener smoke skipped" >&2
                          exit 0
                        fi
                        for _ in $(seq 1 "$budget"); do
                          if [ "$dnsTcp" = 1 ] && [ "$dnsUdp" = 1 ]; then
                            exit 0
                          fi
                          if [ "$dnsTcp" = 1 ] || [ "$dnsUdp" = 1 ]; then
                            # A serving resolver that answers on ONE transport is
                            # degraded (oversized answers SERVFAIL), not dead.
                            # Failing the start job here would restart-churn to
                            # StartLimitBurst — the outage this gate exists to
                            # prevent. Warn loudly, keep serving.
                            echo "WARNING: dnsblockd answers :$dnsPort on one transport only (tcp=$dnsTcp udp=$dnsUdp) after ${toString listenerWaitBudgetSec}s budget" >&2
                            exit 0
                          fi
                          sleep 1
                          sample || true
                        done
                        echo "ERROR: no :$dnsPort listener (UDP or TCP) after ''${budget}s — init wedged before listeners_start. Discriminator: journalctl -u dnsblockd | grep 'startup phase complete' (3 of 5 phases, or 5/5 with no bound port = bind failure, not a hang)" >&2
                        exit 1
                      '';
                    };
                  in
                  lib.mkMerge [
                    (harden {
                      MemoryMax = cfg.memoryMax;
                      ProtectSystem = "strict";
                      CapabilityBoundingSet = [ "CAP_NET_BIND_SERVICE" ];
                      AmbientCapabilities = [ "CAP_NET_BIND_SERVICE" ];
                    })
                    (lib.mkIf cfg.gatewayEnabled {
                      # Gateway flows hold TWO sockets each (client + spliced/
                      # proxied backend), so the fd ceiling must cover 2x
                      # gateway_max_connections on top of listeners, the SQLite
                      # pool, and epoll fds — upstream's exact formula
                      # (nix/modules/nixos/config.nix). At the 2048 default the
                      # 65536 floor wins with ample headroom; the max() only
                      # raises the ceiling when the connection cap grows past
                      # what a fixed 65536 can carry (2x65535 would exhaust it).
                      LimitNOFILE = lib.max 65536 (2 * cfg.gatewayMaxConnections + 4096);
                    })
                    (serviceDefaults { RestartSec = "3s"; })
                    # BE/5 heavyDB: the boot-time 3.9M-entry blocklist build is a
                    # bulk read (the 2026-08-31 gate class: ~2min under IO load)
                    # and the resolver is latency-sensitive while it serves —
                    # exactly the heavyDB contract (llama-chat/clickhouse tier).
                    ioTier.heavyDB
                    {
                      Type = "simple";
                      # OOM-kill immunity for the sole DNS resolver. dnsblockd was
                      # oomd-killed 730x/day at the old 50%/20s threshold (2026-08-04
                      # root cause); the 60%/30s threshold + MemoryMax=4G +
                      # GOMEMLIMIT below tamed it, but under /system.slice PSI
                      # >60%/30s oomd still ranks it by memory.current. Killing DNS
                      # cascades: local *.home.lan zones die, deploys block on
                      # cache.home.lan resolution (2026-09-02 class), and
                      # sev1/Discord alerting goes blind with the resolver down.
                      #   ManagedOOMPreference = "omit": oomd NEVER selects this
                      #     unit as a kill candidate (nix-daemon + PMA precedent;
                      #     the directive DEFAULT "auto" means oomd WILL kill).
                      #   OOMScoreAdjust = -1000: the kernel global-OOM killer
                      #     picks it last (nix-daemon doctrine). A kernel kill
                      #     costs ~2min of DNS while the 3.9M-entry blocklist
                      #     reloads, and a kill loop hits StartLimitBurst →
                      #     start-limit-hit → dead sole resolver.
                      ManagedOOMPreference = "omit";
                      OOMScoreAdjust = -1000;
                      # Journal spam gate (2026-10-28 queue item): while the
                      # SigNoz collector is down (docs/todo/monitoring.md
                      # SEV1), the exporter logs one ERROR per export attempt —
                      # 1/min for hours (900+ in a single boot) — burying the
                      # very journal whose phase lines are the startup-hang
                      # discriminator. The failure itself stays ALARMED
                      # out-of-band (dnsblockd-otel-observer + Gatus "DNS
                      # Blocker OTel Export", dnsblockd_otel_export_broken), so
                      # this journal copy is redundant signal: deny exactly the
                      # dead-endpoint dial line, keep every other OTel error
                      # class visible. LogFilterPatterns is POSIX ERE since the
                      # systemd float landed 2026-11-04 19:06 (boot -4; glob
                      # forms now fail "quantifier does not follow a repeatable
                      # item" and the filter silently stops applying) — the
                      # .*-wrapped form matches under search AND full-match
                      # semantics.
                      LogFilterPatterns = [ "~.*4318: connect: connection refused.*" ];
                      # GOMEMLIMIT forces Go GC to run aggressively before MemoryMax.
                      # dnsblockd's METRICS cardinality was fixed upstream (2026-08):
                      # the unbounded dns_domain/http_path/proxy_domain labels were
                      # dropped and domains bucketed into domain_category; a
                      # regression test (internal/server/cardinality_regression_test.go)
                      # guards it. Span attributes are exempt (never create metric
                      # series). The SQLite tracking-write pressure remains: without
                      # GOMEMLIMIT, Go's default GOGC=100 doesn't trigger GC until
                      # heap doubles (~1.2G from 600M base), but MemoryMax kills first.
                      Environment = [
                        "GOMEMLIMIT=${goMemLimit cfg.memoryMax}"
                        # Full goroutine dump on SIGQUIT (kill -QUIT) — the
                        # 2026-08-27 stats-API wedge healed before a dump could
                        # be taken; "all" ensures every goroutine's stack lands
                        # in the journal when the runbook fires it (default
                        # GOTRACEBACK=single shows only the signal-handling
                        # goroutine, which says nothing about a mutex deadlock).
                        "GOTRACEBACK=all"
                      ]
                      ++ lib.optionals (cfg.proxyInjectScriptURL != null) [
                        # proxy_inject_script_url rides the env, never the YAML:
                        # the config file is world-readable in the Nix store and
                        # the URL can carry a sensitive host:port (same rule as
                        # upstream's auth_token). Koanf's flat env mapping turns
                        # DNSBLOCKD_PROXY_INJECT_SCRIPT_URL into the
                        # proxy_inject_script_url config key.
                        "DNSBLOCKD_PROXY_INJECT_SCRIPT_URL=${cfg.proxyInjectScriptURL}"
                      ];
                      EnvironmentFile = lib.optionals (cfg.oidcIssuerURL != "") [ oidcEnvFile ];
                      ExecStartPre = [
                        "+-${lib.getExe initScript}"
                        "${lib.getExe secretCheck}"
                      ];
                      ExecStartPost = [ "${lib.getExe listenerWait}" ];
                      # Rendered from timeoutStartBudgetSec (the wait-listener
                      # poll's envelope ceiling — assertion below keeps the two
                      # coherent). 330s = above the measured 255.5s healthy tail
                      # so the POLL, not the envelope, is what expires first.
                      TimeoutStartSec = "${toString timeoutStartBudgetSec}s";
                      ExecStart = "${lib.getExe pkgs.dnsblockd} serve -c ${dnsblockdConfigFile}";
                      StateDirectory = "dnsblockd";
                      WorkingDirectory = "/var/lib/dnsblockd";
                      RestrictAddressFamilies = [
                        "AF_INET"
                        "AF_INET6"
                        "AF_NETLINK"
                      ];
                    }
                  ];
              };
            };

            # ── dnsblockd freshness observer (2026-10-28 plan T05 + T14) ──
            # WHY: the OTel exporter's failure is currently reported BY the
            # exporter, so when the collector dies the only metric that knows is
            # the one that cannot be delivered (`/health` read 46,764
            # `otelInternalErrors` while 964 refusals piled up in one boot, and
            # `signoz-coverage` still claimed `wiring = "config"`). The stats API
            # (:9090) keeps serving during exactly that failure, so sampling the
            # exporter's own error counter from it — into the node_exporter
            # textfile dir, which Gatus reads out-of-band — makes the breakage
            # visible without SigNoz.
            # Same unit also ages the loaded blocklists. Every list is SRI-pinned
            # to a commit, so it moves only when its pin moves: the weekly
            # blocklist-auto-update timer advances StevenBlack, and the HaGeZi
            # pin is moved by hand (scripts/dns-update.sh --bump-hagezi). Nothing
            # else in the system knows how old the blocking data is.
            # Fail-CLOSED: any sampling failure writes observer_ok 0 rather than
            # leaving the last good file in place (a frozen gauge is the
            # phantom-green class this repo keeps re-learning).
            # Threshold: 30 days, PER LIST (2026-11-26). The first version hashed
            # the whole loaded set, which any single refresh reset, so with the
            # timer moving StevenBlack every week a HaGeZi pin nobody bumped
            # would never have aged out. The gauge is the age of the STALEST
            # list, computed by scripts/lib/blocklist-freshness.sh (fixture-
            # tested in checks.dnsblockd-blocklist-freshness-selftest).
            services.dnsblockd-otel-observer = lib.mkIf cfg.otelObserver.enable {
              description = "dnsblockd OTel-export + blocklist-freshness gauges for node_exporter";
              inherit onFailure;
              serviceConfig = {
                Type = "oneshot";
                StateDirectory = "dnsblockd-otel";
                # Below the 60s sampling interval: a hung sample must not freeze
                # the gauges (the stats API wedges under IO starvation — the
                # 2026-08-27/09-06 class).
                TimeoutStartSec = "45s";
                ExecStart =
                  let
                    # The per-list staleness input, a script of its own so the
                    # fixture selftest can drive it with an injected clock. The
                    # SAME file checks.dnsblockd-blocklist-freshness-selftest
                    # runs is what the observer executes here.
                    freshness = pkgs.writeShellApplication {
                      name = "dnsblockd-blocklist-freshness";
                      runtimeInputs = [
                        pkgs.coreutils
                        pkgs.gnugrep
                        pkgs.gnused
                      ];
                      text = builtins.readFile ../../../scripts/lib/blocklist-freshness.sh;
                    };
                    observer = pkgs.writeShellApplication {
                      name = "dnsblockd-otel-observer";
                      runtimeInputs = [
                        pkgs.coreutils
                        pkgs.curl
                        pkgs.gnugrep
                        pkgs.gawk
                        freshness
                      ];
                      text = ''
                        OUT_DIR="/var/lib/prometheus-node-exporter/textfile_collectors"
                        OUT="$OUT_DIR/dnsblockd-freshness.prom"
                        STATE="/var/lib/dnsblockd-otel/last-errors"
                        FRESHNESS_STATE_DIR="/var/lib/dnsblockd-otel"
                        # State of the retired whole-set gauge (2026-11-26):
                        # removed on sight so nothing reads a frozen leftover.
                        RETIRED_HASH_FILE="/var/lib/dnsblockd-otel/blocklist-set-hash"
                        RETIRED_SINCE_FILE="/var/lib/dnsblockd-otel/blocklist-set-since"
                        STATS="http://127.0.0.1:${toString ports.dns-blocker-stats}/metrics"
                        STALE_SECONDS=$((30 * 86400))
                        fetched_blocklists=(${lib.concatStringsSep " " (map (p: "'${p}'") fetchedBlocklistPaths)})

                        observer_ok=0
                        errors_now=""
                        body="$(curl -fsS --max-time 10 "$STATS" 2>/dev/null)" && observer_ok=1 || observer_ok=0
                        if [ -n "$body" ]; then
                          errors_now="$(printf '%s\n' "$body" | grep -m1 '^dnsblockd_otel_errors_total' | awk '{print $NF}' || true)"
                        fi
                        # digits only — validated with grep because the shell
                        # case-glob for an empty alternative needs two single
                        # quotes, which Nix's indented-string escapes swallow
                        printf '%s' "$errors_now" | grep -Eq '^[0-9]+$' || observer_ok=0

                        prev=0
                        if [ -r "$STATE" ]; then
                          prev="$(cat "$STATE" 2>/dev/null || true)"
                        fi
                        printf '%s' "$prev" | grep -Eq '^[0-9]+$' || prev=0
                        export_broken=0
                        if [ "$observer_ok" = 1 ]; then
                          # A counter that MOVED means the exporter failed since
                          # the previous sample (it only increments on export
                          # errors) — the dead-collector signature.
                          if [ "$errors_now" -gt "$prev" ]; then
                            export_broken=1
                          fi
                          printf '%s\n' "$errors_now" > "$STATE"
                        else
                          # Blind sample: assume broken so the alarm fires.
                          export_broken=1
                        fi

                        # Nix store files carry mtime = 1 (reproducibility), so
                        # the FILE age says nothing. What is measurable is the
                        # first moment this observer saw each list's CURRENT
                        # path: the freshness helper remembers that PER LIST and
                        # reports the age of the stalest one. Per list, not per
                        # set: the weekly timer moves StevenBlack on its own and
                        # must not reset the age of a HaGeZi pin nobody bumps.
                        # Only the FETCHED lists are aged (the in-repo extra list
                        # has no refresh cadence). tempAllowAll loads none at
                        # all, so staleness is not a failure mode there (-1).
                        rm -f "$RETIRED_HASH_FILE" "$RETIRED_SINCE_FILE" 2>/dev/null || true
                        now_epoch="$(date +%s)"
                        blocklist_age=-1
                        refresh_stale=0
                        if [ "''${#fetched_blocklists[@]}" -gt 0 ]; then
                          # A helper failure is a blind sample: observer_ok 0
                          # fails closed (the freshness check itself stays 0).
                          if ! freshness="$(dnsblockd-blocklist-freshness \
                            --state-dir "$FRESHNESS_STATE_DIR" \
                            --stale-after "$STALE_SECONDS" \
                            --now "$now_epoch" \
                            "''${fetched_blocklists[@]}")"; then
                            observer_ok=0
                            freshness="-1 0"
                          fi
                          read -r blocklist_age refresh_stale <<<"''${freshness}"
                        fi

                        # Pool-copy freshness (2026-11-08 queue item): the
                        # backup-coordination row fires at deploy time
                        # only, so a dead daily copy between deploys was
                        # invisible. Same mtime logic as the blocklist
                        # block above, but on the POOL copy (the backup
                        # unit's mv target).
                        ${lib.optionalString cfg.allowlistBackup.enable ''
                          backup_file="${allowlistBackupDir}/allowlist"
                          if [ -r "$backup_file" ]; then
                            backup_age=$((now_epoch - $(stat -c %Y "$backup_file")))
                          else
                            backup_age=-1
                          fi
                          backup_stale=0
                          if [ "$backup_age" -ge $((25 * 3600)) ] || [ "$backup_age" -eq -1 ]; then backup_stale=1; fi
                        ''}

                        mkdir -p "$OUT_DIR"
                        TMP="$(mktemp "$OUT_DIR/dnsblockd-freshness.prom.XXXXXX")"
                        chmod 644 "$TMP"
                        trap 'rm -f "$TMP"' EXIT
                        {
                          echo "# HELP dnsblockd_otel_errors_total Export errors the dnsblockd exporter itself counted (source: stats API, survives a dead collector)"
                          echo "# TYPE dnsblockd_otel_errors_total counter"
                          echo "dnsblockd_otel_errors_total ''${errors_now:-0}"
                          echo "# HELP dnsblockd_otel_export_broken 1 when the exporter failed since the last sample or the sample was blind"
                          echo "# TYPE dnsblockd_otel_export_broken gauge"
                          echo "dnsblockd_otel_export_broken $export_broken"
                          echo "# HELP dnsblockd_otel_observer_ok 0 when this observer could not read the stats API (gauges are blind)"
                          echo "# TYPE dnsblockd_otel_observer_ok gauge"
                          echo "dnsblockd_otel_observer_ok $observer_ok"
                          echo "# HELP dnsblockd_blocklist_age_seconds Age in seconds of the STALEST loaded blocklist, i.e. since the list that moved least recently last changed (store mtimes are always 1; -1 = no blocklist loaded)"
                          echo "# TYPE dnsblockd_blocklist_age_seconds gauge"
                          echo "dnsblockd_blocklist_age_seconds $blocklist_age"
                          echo "# HELP dnsblockd_blocklist_refresh_stale 1 when any loaded blocklist has not changed in 30 days (per list: one refreshed list no longer hides a frozen one)"
                          echo "# TYPE dnsblockd_blocklist_refresh_stale gauge"
                          echo "dnsblockd_blocklist_refresh_stale $refresh_stale"
                          ${lib.optionalString cfg.allowlistBackup.enable ''
                            echo "# HELP dnsblockd_allowlist_backup_age_seconds Seconds since the pool-side allowlist copy was last replaced (-1 = copy absent)"
                            echo "# TYPE dnsblockd_allowlist_backup_age_seconds gauge"
                            echo "dnsblockd_allowlist_backup_age_seconds $backup_age"
                            echo "# HELP dnsblockd_allowlist_backup_stale 1 when the pool-side allowlist copy is older than 25h or absent"
                            echo "# TYPE dnsblockd_allowlist_backup_stale gauge"
                            echo "dnsblockd_allowlist_backup_stale $backup_stale"
                          ''}
                        } > "$TMP"
                        mv "$TMP" "$OUT"
                      '';
                    };
                  in
                  "${lib.getExe observer}";
              };
            };
            timers.dnsblockd-otel-observer = lib.mkIf cfg.otelObserver.enable {
              description = "Sample dnsblockd exporter + blocklist freshness gauges";
              wantedBy = [ "timers.target" ];
              timerConfig = {
                OnBootSec = "90s";
                OnUnitActiveSec = "60s";
                AccuracySec = "10s";
              };
            };

            # ── Permanent-allowlist backup (2026-10-28 queue item) ──
            # The allowlist (dashboard "Always allow" judgement) is the only
            # irreversible dnsblockd artifact, and it lives on hot/dnsblockd —
            # an UNSNAPSHOTTED subvol (doctrine C; btrbk covers hot/forgejo
            # only). A daily copy onto the HDD pool (restic-app-dumps dir,
            # backup-coordination freshness row) gives it an independent,
            # pool-side copy; tracking/journal loss stays acceptable analytics
            # loss and is deliberately NOT copied.
            # Units are enable-gated: pool-less hosts (rpi3) never get
            # RequiresMountsFor dependencies on a mount that does not exist
            # (browser-history dbBackup precedent).
            tmpfiles.rules = [
              (mkStateDir "/var/lib/dnsblockd" "0755" "root" "root")
              (mkStateDir "/var/lib/dnsblockd-otel" "0755" "root" "root")
            ];
          }
          (lib.mkIf cfg.allowlistBackup.enable {
            services.dnsblockd-allowlist-backup-dir = mkPoolDirUnit {
              description = "Create dnsblockd allowlist backup directory on the HDD pool";
              directory = allowlistBackupDir;
            };

            services.dnsblockd-allowlist-backup = {
              description = "Copy the permanent dnsblockd allowlist onto the HDD pool";
              after = [
                "dnsblockd.service"
                "dnsblockd-allowlist-backup-dir.service"
              ];
              wants = [ "dnsblockd-allowlist-backup-dir.service" ];
              unitConfig.RequiresMountsFor = [ allowlistBackupDir ];
              inherit onFailure;
              startLimitBurst = 5;
              startLimitIntervalSec = 300;
              serviceConfig = lib.mkMerge [
                {
                  Type = "oneshot";
                  ExecStart = pkgs.writeShellScript "dnsblockd-allowlist-backup" ''
                    set -euo pipefail
                    src="/var/lib/dnsblockd/allowlist"
                    if [ ! -s "$src" ]; then
                      # An empty/missing allowlist is a legitimate state (no
                      # "Always allow" verdict yet) — never overwrite the last
                      # good copy with nothing.
                      echo "dnsblockd-allowlist-backup: no allowlist content yet — keeping last copy"
                      exit 0
                    fi
                    # Atomic replace so a reader (or a torn run) never sees a
                    # half-written allowlist. mktemp'd name (sticky-dir
                    # collision class) + trap so a torn run leaves no litter.
                    tmp="$(mktemp "${allowlistBackupDir}/.allowlist.tmp.XXXXXX")"
                    trap 'rm -f "$tmp"' EXIT
                    install -m 600 "$src" "$tmp"
                    mv -f "$tmp" "${allowlistBackupDir}/allowlist"
                    echo "dnsblockd-allowlist-backup: copied allowlist ($(stat -c %s "$src") bytes)"
                  '';
                  ReadWritePaths = [ allowlistBackupDir ];
                  # Freshness marker (offsite-borg .last_success precedent):
                  # touched only after a SUCCESSFUL run, including the
                  # legitimate empty-allowlist path, so the freshness row
                  # means "the leg ran recently", not "a file exists".
                  # Without it, an allowlist that never had content left the
                  # row red forever — a chronic false red feeding the
                  # aggregate check (2026-11-04 diagnosis).
                  ExecStartPost = "${pkgs.coreutils}/bin/touch ${allowlistBackupDir}/.last_success";
                }
                (harden { MemoryMax = "256M"; })
                (serviceOneshotDefaults { })
                ioTier.background
              ];
            };

            timers.dnsblockd-allowlist-backup = {
              description = "Daily permanent-allowlist copy to the HDD pool";
              wantedBy = [ "timers.target" ];
              after = [ "mnt-pool.mount" ];
              timerConfig = {
                # 02:55 — staggered off browser-history (02:15) and miniflux
                # (02:45); clear of the 03:00-04:00 heavy dump cluster.
                OnCalendar = "*-*-* 02:55:00";
                Persistent = true;
              };
            };
          })
        ];

        # Service-integration registry entry: unit-state monitoring + the Pocket
        # ID OIDC client (native OIDC in dnsblockd itself —
        # authorization-code + PKCE S256). The dnsblock/dnsblockd vHosts
        # stay hand-written in caddy.nix (redirect pair), and the stats
        # API health check stays in gatus-config.nix's DNS section.
        services.integration = lib.optionalAttrs (options ? services.integration) {
          dnsblockd = {
            inherit (cfg) enable;
            # Subdomain added 2026-10-25 (§g.2 owner answer: subdomain ⇒
            # dashboard). "dnsblock" (the stats UI) is the dashboard-facing
            # name; the "dnsblockd" vHost stays blind in caddy.nix — it is
            # the DoH/DoT endpoint pair-mate, not a dashboard destination.
            # vHost.layer stays "none": the dnsblock/dnsblockd vHosts stay
            # hand-written in caddy.nix (redirect pair).
            subdomain = "dnsblock";
            homepage = {
              name = "DNS Blocker";
              group = "Infrastructure";
              description = "DNS Block Stats";
              checkUrl = "http://127.0.0.1:${toString ports.dns-blocker-stats}/";
              icon = "blocky.png";
            };
            vHost.layer = "none";
            monitored = true;
            # Allowlist pool-copy freshness (dnsblockd-allowlist-backup,
            # 02:55 daily) — gated so pool-less hosts register no phantom
            # backup row (browser-history precedent).
            backup =
              # A plain null (not mkIf) keeps the registry row ABSENT on
              # pool-less hosts — a mkIf-false submodule would leave the
              # backup-coordination options unset instead of absent.
              if cfg.allowlistBackup.enable then
                {
                  directory = allowlistBackupDir;
                  filePattern = ".last_success";
                  maxAgeHours = 25;
                }
              else
                null;
            # to the core gatus list (2026-10-28 review issue #10: the entry
            # carried zero checks while three hand-written ones lived in
            # gatus-config.nix). Only the HTTP /health probe moves: the raw
            # DNS protocol probes (`DNS Resolver`, `DNS Resolver TCP`,
            # `DNS Blocking Active`) stay in the core list on purpose — they
            # assert the :53 contract, which has no endpoint/URL shape this
            # schema can express, and they must survive a dnsblockd vHost
            # change. URL/interval/conditions are byte-identical to the check
            # they replace (verified by diffing the rendered endpoint set).
            checks = [
              {
                name = "DNS Blocker";
                group = "Infrastructure";
                url = "http://localhost:${toString ports.dns-blocker-stats}/health";
                interval = "30s";
                conditions = [
                  "[STATUS] == 200"
                  "[RESPONSE_TIME] < 500"
                ];
                alert = "DNS blocker down — no ad/malware blocking";
              }
              {
                # Out-of-band by design: this reads the node_exporter textfile
                # the observer writes, NOT SigNoz — the exporter's failure is
                # exactly what SigNoz cannot report while the collector is
                # down (the 2026-10-27→28 outage: 964 refusals in one boot,
                # invisible).
                name = "DNS Blocker OTel Export";
                group = "Infrastructure";
                url = "http://127.0.0.1:${toString ports.signoz-node-exporter}/metrics";
                interval = "60s";
                conditions = [
                  # newline-anchored like the neighbouring textfile checks:
                  # an unanchored pattern would also match "10"/"11".
                  "[BODY] == pat(*\ndnsblockd_otel_observer_ok 1\n*)"
                  "[BODY] == pat(*\ndnsblockd_otel_export_broken 0\n*)"
                ];
                alert = "dnsblockd's OTel exporter is failing (or the observer went blind) — traces/logs from the resolver are being dropped; check the collector (docs/todo/monitoring.md SEV1) and journalctl -u dnsblockd | grep 4318";
              }
              {
                # The blocking data is the only artifact in this service with
                # no age signal of its own: the gauge is the age of the STALEST
                # loaded list (per list since 2026-11-26, so the weekly
                # StevenBlack advance cannot hide a frozen HaGeZi pin). The
                # drill below is the one scripts/dns-update.sh really offers.
                name = "DNS Blocker Blocklist Freshness";
                group = "Infrastructure";
                url = "http://127.0.0.1:${toString ports.signoz-node-exporter}/metrics";
                interval = "5m";
                conditions = [ "[BODY] == pat(*\ndnsblockd_blocklist_refresh_stale 0\n*)" ];
                alert = "a dnsblockd blocklist has not changed in 30+ days (stale lists mean new ad/malware domains resolve). Refresh: scripts/dns-update.sh --bump-hagezi latest moves the HaGeZi pin and its hashes in one transaction, and scripts/dns-update.sh with no flag does the same for StevenBlack; review git diff, then nix run .#deploy. dnsblockd_blocklist_age_seconds on this page names the stalest age";
              }
            ]
            # Pool-copy freshness threshold (2026-11-08 queue item): the
            # backup-coordination row (§19) fires at deploy time only, so a
            # dead daily copy between deploys was invisible. The observer
            # publishes dnsblockd_allowlist_backup_stale (1 = pool copy
            # older than 25h or absent); this check turns it red. Gated so
            # pool-less hosts register no phantom row. Fail-closed: the
            # presence pattern makes an absent metric line RED (the
            # phantom-green class — forgejo_subvol_backup precedent).
            ++ lib.optionals cfg.allowlistBackup.enable [
              {
                name = "DNS Blocker Allowlist Backup Freshness";
                group = "Infrastructure";
                url = "http://127.0.0.1:${toString ports.signoz-node-exporter}/metrics";
                interval = "5m";
                conditions = [
                  "[BODY] == pat(*\ndnsblockd_allowlist_backup_stale *)"
                  "[BODY] != pat(*\ndnsblockd_allowlist_backup_stale 1\n*)"
                ];
                alert = "dnsblockd allowlist pool-copy stale (>25h or absent) — the daily dnsblockd-allowlist-backup leg is dead between deploys. Check: journalctl -u dnsblockd-allowlist-backup --since -26h, ls -la /mnt/pool/backups/dnsblockd, mount | grep /mnt/pool (pool down = the ONLY irreversible dnsblockd artifact has no fresh copy)";
              }
            ];
            oidc = {
              name = "dnsblockd";
              clientId = "dnsblockd";
              launchURL = "https://dnsblock.${config.networking.domain}";
              callbackURLs = [ "https://dnsblock.${config.networking.domain}/auth/oidc/callback" ];
              pkceEnabled = true;
            };
          };
        };
      };
    };
}
