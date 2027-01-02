# Port registry — the single allocator for every TCP port this fleet
# binds or dials (Critical Rule: never hardcode localhost:PORT).
#
# INVARIANTS (enforced at import — lib/ports.nix is a bare attrset import,
# so validation runs on EVERY consumer, zero call-site changes):
#   - every value is an INT in 1..65535 (mkPort-class range guarantee,
#     plan T11 2026-11-08: validation-on-import instead of an mkPort
#     wrapper over 78 call sites — same invariant, no churn)
#   - value-uniqueness stays in lib/default.nix (needs lib)
{
  ports =
    let
      raw = {
        pocket-id = 1411;
        pocket-id-metrics = 9464;
        oauth2-proxy = 4180;
        caddy-metrics = 2019;

        # NetBird mesh VPN client (outbound WireGuard tunnel wt0 — see
        # modules/nixos/services/netbird.nix; control plane on the pbx server)
        netbird = 51820;
        # NetBird client local Prometheus /metrics endpoint (netbird >=0.67,
        # `--enable-local-metrics` / config.json LocalMetrics*). 9465, NOT the
        # netbird default 9191: ocis binds the whole 9100-9304 loopback band at
        # startup (see the gatus band-vacation note below; monitor365 paid for
        # exactly this collision 2026-10-27).
        netbird-metrics = 9465;

        dns-blocker = 53;
        dns-blocker-stats = 9090;
        dns-blocker-block = 8050;

        # NTP (RFC 5905): chronyd on rpi3-dns answers UDP here for the LAN
        # (modules/nixos/services/time-server.nix).
        ntp = 123;

        forgejo = 3000;

        # NATS JetStream — the ADR-0009 mesh broker (services.nats, brought up
        # by journal-mesh.nix). 4222 is the NATS client default; journal-mesh
        # pins settings.host = 127.0.0.1 (loopback ONLY — no vHost, no
        # external client, and the binding does not rely on the firewall).
        nats = 4222;

        # SMTP submission from local services to the Postfix null-client relay
        # (modules/nixos/services/mail-relay.nix) — loopback only, never exposed.
        mail-relay = 25;

        immich = 2283;
        redis = 6379;
        # PostgreSQL's listening port: the nixpkgs default of
        # services.postgresql.settings.port, which this repo does not
        # override. Registered like cvagent-dashboard (an upstream default
        # the registry owns): the infra-health bridge dials it as an
        # outbound probe target, so the port-registry audit must know it.
        postgresql = 5432;

        paperless = 2892;
        tika = 9998;
        gotenberg = 3199;

        monitor365-server = 3001;
        # Moved 9191 → 9421 (2026-10-27): ocis binds the whole 9100-9304 loopback
        # band; the fleet vacates it (see the band-vacation note at gatus).
        monitor365-metrics = 9421;

        openseo = 3002;

        signoz = 8080;
        signoz-otlp-grpc = 4317;
        signoz-otlp-http = 4318;
        # Moved 9100 → 9400 (2026-10-27): ocis's web service binds the ocis-default
        # loopback 9100 (its whole internal band is 9100-9304); the collector
        # metrics endpoint vacates the band.
        signoz-node-exporter = 9400;
        signoz-collector-metrics = 8888;
        signoz-clickhouse = 9000;
        # ClickHouse HTTP interface (the /ping gatus check and any HTTP client);
        # the native TCP protocol keeps 9000 above.
        signoz-clickhouse-http = 8123;
        signoz-clickhouse-metrics = 9363;
        signoz-clickhouse-keeper = 9181;
        # Moved 9234 → 9239 → 9430 (2026-10-26/27): opencloud's embedded NATS
        # binds the ocis-default loopback 9234 and opencloud 7.2.4 ignores
        # NATS_PORT. 9239 turned out to ALSO be inside ocis's 9100-9304 internal
        # band, so keeper raft lands at 9430, fully outside it.
        signoz-clickhouse-raft = 9430;

        taskchampion = 10222;

        # Band vacation (2026-10-27): opencloud (ocis) binds ~86 loopback ports
        # across 9100-9304 at startup (binary defaults, not configurable en
        # masse; NATS_PORT was a verified no-op in 7.2.4). Every fleet listener
        # that lived in that band moved to 94xx, keeping pairs adjacent:
        # gatus 9110 → 9410, relay 9111 → 9411, pma 9190 → 9420,
        # monitor365-metrics 9191 → 9421, collector metrics 9100 → 9400,
        # keeper raft → 9430. Do NOT register new fleet ports inside 9100-9304.
        gatus = 9410;
        # Local Discord-webhook gate for gatus alerts (loopback only; T-007).
        gatusAlertRelay = 9411;

        emeet-pixyd = 8090;

        minecraft = 25565;

        crush-daily = 8081;

        # nextd dispatch queue daemon — browser UI loopback listener (nextd
        # serve spawns it beside the unix socket, default 127.0.0.1:7673,
        # landed upstream 2026-12-09). nextd.home.lan proxies this port; the
        # daemon's lease surface stays on the unix socket (no port).
        nextd-ui = 7673;

        bank-sync = 8097;

        overview = 8083;
        # Moved 9190 → 9420 (2026-10-27): inside ocis's 9100-9304 internal band
        # (thumbnails service binds 9190); see the band-vacation note at gatus.
        pma-health = 9420;

        activitywatch = 5600;

        discordsync-api = 8085;

        # Reserved for the upstream llamaServer unit (services.vision-review-agent).
        # evo-x2 does NOT enable it — the daemon reviews via llama-vlm's e4b
        # endpoint — but the wrapper module still defaults the option to the
        # registered port so a future llamaServer.enable stays registry-correct.
        visionreviewd-llama = 8390;

        file-and-image-renamer-health = 8086;

        # Upstream renamer's watcher health endpoint (watcherHealthAddr,
        # ADR-0005) defaulted to 127.0.0.1:8087 — browser-history's registered
        # port; the 2026-10-29 gen-965 switch lost the bind race (EADDRINUSE
        # killed browser-history). Dedicated registry port instead.
        file-and-image-renamer-watcher = 8089;

        browser-history = 8087;

        papdashboard = 8088;

        # pbx-artmann's PapDashboard REPLICA (federation two-node posture,
        # plan 2026-11-16 00-37): the replica listens on its NetBird mesh IP
        # only; evo-x2's forwarder POSTs here and gatus probes it over the
        # mesh. Registered so the mesh URLs in papdashboard.nix don't trip
        # the port-registry audit.
        papdashboard-pbx-replica = 8412;

        searxng = 8889;

        # journal (Hauptbuch dashboard) — `journal serve` systemd unit binds
        # loopback ONLY (upstream refuses non-loopback until T16 auth); the
        # registry vHost (journal.home.lan, protected layer) fronts it via
        # oauth2-proxy on the same host. Upstream CLI default, now deploy-owned.
        journalServe = 8484;

        # media-atlas (MediaAtlas federation hub) — `atlas serve` systemd unit
        # binds loopback ONLY; the hub's own session login gates /api, /events,
        # /thumb and /metrics, so the registry vHost (map.home.lan, plain
        # layer — caddy-side auth would double-gate) fronts it TLS-only. Dev
        # instances squat 8491/8492 by convention; production takes the next
        # free 84xx.
        media-atlas = 8493;

        # storbi — inventory web app (items, stock, orders, packages), the
        # next free 84xx: loopback bind behind the protected registry vHost
        # storbi.home.lan (no app auth — journal-serve posture). Upstream
        # module owns the unit, user, state dir and the readiness gate.
        storbi = 8494;

        # Immich machine-learning service (the hub dials it for text-query
        # embeddings, --immich-ml-url; Immich's own upstream default, dial-only
        # from the hub — immich.nix owns the bind).
        immich-ml = 3003;

        # FastFlowLM NPU LLM server (OpenAI-compatible) — socket-activated frontend
        # on 52625, backend on 52626. The proxy unit forwards only when the
        # backend binds, so 52626 is internal.
        fastflowlm = 52625;
        fastflowlm-backend = 52626;

        # Review-only systemd tooling — exposed on LAN for ops review, no auth.
        # systemd-graph serves the live D-Bus-driven dependency graph UI.
        # systemd-timer-monitor is a static HTML report refreshed by a timer
        # (no port needed; served as a static dir by Caddy via the file_server).
        systemd-graph = 8847;

        # llama.cpp RAG servers (ROCm GPU) — embeddings for Paperless AI and
        # broader RAG pipelines. Two separate instances because llama.cpp's
        # --embedding and --reranking modes are mutually exclusive per server
        # instance. RERANKER LEG DROPPED 2026-10-02 (plan A13, consumerless —
        # zero /v1/rerank callers exist); the port stays RESERVED so the
        # dark-guard keeps catching rogues on it and no other service claims it.
        llama-embeddings = 8848;
        llama-reranker = 8849;

        # llama-rag soak-test server instance (scripts/llama-rag-soak.sh
        # default; registered by the script-port-audit sweep 2026-11-08 —
        # a real listener target needs an owner of record).
        llama-soak = 18848;

        # llama.cpp chat server (CPU, socket-activated since 2026-11-18) —
        # the interactive agent brain for InboxClean's dashboard chat
        # (services.llama-chat). OpenAI-compatible /v1 with native tool
        # calls; public socket + private backend (the socat bridge forwards
        # only when the backend binds), same hop shape as llama-vlm's
        # 812x/813x pair. Distinct from FastFlowLM's socket-activated NPU
        # endpoint (:52625, async workloads only).
        llama-chat = 8850;
        llama-chat-backend = 8851;

        # llama.cpp server of the kaby host (the retired gaming PC, CPU-only
        # posture — platforms/nixos/kaby/default.nix). A plain always-on
        # listener on all interfaces, not the socket-activated 8850/8851 hop
        # pair evo-x2 runs: kaby has no InboxClean, no socat bridge and no
        # psi-wait-gate, so that extra hop would buy nothing there.
        llama-kaby = 8852;

        # Ad-hoc personal chat server launcher `llamacpp-server`
        # (modules/nixos/services/ai-stack.nix), loopback only (binds
        # 127.0.0.1), the endpoint of the crush `llamacpp` provider.
        # Distinct from the service-backed llama-chat pair 8850/8851.
        llamacpp = 8899;

        # llama.cpp vision-language server (socket-activated; iGPU on evo-x2):
        # the vision model visionreviewd reviews with (services.llama-vlm).
        # Public socket on 812x, internal backend on 813x (the socat bridge
        # forwards only when the backend binds). NOTE: 8123 is
        # signoz-clickhouse-http; never use 812x for anything
        # ClickHouse-adjacent.
        llama-vlm-e4b = 8127;
        llama-vlm-e4b-backend = 8137;

        # Kith CRM — LarsArtmann's own event-sourced CRM (services.crm-server,
        # modules/nixos/services/crm.nix), loopback-only behind the crm vHost.
        # Same port the pre-module deploy unit and the CV syncer's base_url
        # always used (2026-09-18 standing decision) — the registry entry makes
        # it eval-enforced instead of hardcoded.
        crm = 8091;

        # CV — resume generator + career pipeline server (services.cv-server)
        cv = 8098;

        # InboxClean — Gmail AI assistant web dashboard (services.inboxclean)
        inboxclean = 8099;

        # go-taskqueue — read-only tq serve dashboard (services.tq-agent-pool)
        tq = 8100;

        # go-taskqueue — token-gated tq write API (services.tq-agent-pool,
        # systemd.services.tq-api): task enqueue + incident error reports
        # (ADR-0021 /api/v1/errors; the gatus-alert-relay sink and the
        # problems.home.lan browser beacon post here). Loopback-only.
        tqApi = 8112;

        # Miniflux — self-hosted RSS reader (services.miniflux), loopback-only;
        # Caddy proxies rss.home.lan to it.
        miniflux = 8101;

        # mr-sync — read-only repo-portfolio web dashboard
        # (services.mr-sync-dashboard), loopback-only; Caddy proxies
        # mr-sync.home.lan to it. 7331 is the tool's own default port
        # (mr-sync dashboard).
        mr-sync = 7331;

        # summit-planner — conference-attendance & budget planner
        # (services.summit-planner). The unit binds 127.0.0.1 (loopback);
        # Caddy serves it LAN-wide at summit-planner.home.lan. 7612 is the
        # tool's own default port.
        summit-planner = 7612;

        # GeoMetrikks — reverse-proxy access-log geo analytics (services.geometrikks),
        # loopback-only; Caddy proxies geo.home.lan to it.
        geometrikks = 8102;

        # health-dashboard — federated go-health hub (services.health-dashboard),
        # loopback-only; Caddy proxies health.home.lan to it. Serves the merged
        # dashboard + kubelet probes; its readiness merges every federated remote.
        health-dashboard = 8103;

        # nsfw-classifier — NSFW image-filter server (services.nsfw-classifier),
        # bound to all interfaces so the browser extension's auto-discovery can
        # reach it at nsfw.home.lan:<port> (nsfw-extension/url-utils.js
        # DEFAULT_SERVER_URLS); the /classify endpoints gate on the pairing
        # token from --pair-token auto.
        nsfw = 8104;

        # indexer-web — event-sourced docs index WebUI (services.indexer-web),
        # loopback-only; Caddy proxies index.home.lan to it. Binary from the
        # index flake (github:LarsArtmann/index).
        indexer-web = 8105;

        # paperless-gpt — AI metadata enrichment + custom-field extraction
        # bridge (services.paperless-gpt). Loopback ONLY: the embedded web UI
        # has NO built-in auth, so it must never gain a vHost.
        paperless-gpt = 8106;

        # CrowdSec security engine (services.crowdsec) — agent + LAPI (SQLite
        # decisions DB). Loopback ONLY: GeoMetrikks and the future firewall
        # bouncer are same-host consumers. 8080 is the upstream default but is
        # SigNoz's here; 8082 is the first live-free loopback port.
        crowdsec-lapi = 8082;

        # CrowdSec Prometheus endpoint (level=full, loopback-only). Upstream
        # default 6060 is TAKEN by an unidentified Go pprof listener on *:6060
        # (live-probed 2026-10-14, /debug/pprof/ answers 200) — do NOT reuse it.
        crowdsec-metrics = 6061;

        # ai-meter — transparent metering proxy for every OpenAI-compatible AI
        # call on the host (services.ai-meter). Proxy on 8107 (per-client
        # Bearer keys), admin plane (Prometheus /metrics + /health) on 8108 —
        # both loopback-only, no vHost by design.
        ai-meter = 8107;
        ai-meter-metrics = 8108;

        # quotaboard, the AI coding-plan quota dashboard (always-on user
        # service from the quotaboard flake input, wired in
        # desktop/quickshell.nix). Loopback bind, fronted by the quotaboard
        # vHost (Layer 2 protectedVHost: the web UI has no auth of its own;
        # modules/nixos/services/quotaboard.nix); the DMS bar widget reads
        # the JSON API here. 8791 is the app's own compiled-in default;
        # registering it makes the eval-enforced port registry the single
        # owner of record.
        quotaboard = 8791;

        # project-discovery-admin — WebUI bridge for the project-discovery
        # daemon (services.project-discovery-daemon.admin): serves the
        # embedded dashboard + /api/{health,metrics,events} and gives gatus
        # its first HTTP window into the daemon (unix-socket-only until
        # now). The bridge has NO auth of its own and binds loopback only;
        # the public name discover.<domain> is a protected-layer vHost
        # (forward-auth for external clients, LAN bypass) in the service
        # module's integration entry. 8765 is the bridge's own compiled-in
        # default; registering it makes the eval-enforced port registry the
        # single owner of record.
        project-discovery-admin = 8765;

        # OpenCloud — self-hosted file sync & share platform. Moved 9100 → 9500
        # (2026-11-02, strace + /proc/net/tcp proven): the standalone `web`
        # service binds the ocis-compiled default loopback 9100 at startup, and
        # under deploy-time load it wins the race against the proxy — whose
        # PROXY_HTTP_ADDR IS honored (bind attempts follow the configured port
        # exactly) — so the proxy bind fails EADDRINUSE → CSP-reload panic
        # cascade → process exit. The 2026-10-27 "proxy ignores env, binds
        # compiled-in 9100" note misread that web listener as the proxy. 9500
        # sits outside the ocis 9100-9304 internal band, so proxy (9500) and
        # web (ocis default 9100) no longer collide; loopback-only, Caddy
        # proxies cloud.home.lan here.
        opencloud = 9500;

        # OpenCloud's embedded NATS JetStream — binds its compiled-in loopback
        # default 9233 in opencloud 7.2.4 (live 2026-10-27: NATS INFO answers on
        # 9233; 9234 is an ocis HTTP service); NATS_PORT is a NO-OP. Registered
        # so the listener has an owner of record.
        opencloud-nats = 9233;

        # timesheets — event-sourced timesheet API server (services.timesheets,
        # `timesheet serve`), loopback-only; Caddy proxies
        # timesheets.home.lan to it (protected layer — billing data).
        timesheets = 8109;

        # invoices-dashboard — read-model dashboard over the invoice SQLite
        # DB (services.invoices-dashboard, `invoices dashboard`), loopback-only
        # by upstream design; Caddy proxies invoices.home.lan to it
        # (protected layer — billing data).
        invoices-dashboard = 8110;

        # reports-system — report management web app (`server`,
        # services.reports-system, upstream nixosModules.reports-system
        # unit), loopback-only; Caddy proxies reports.home.lan to it
        # (protected layer; the app's own login page: Pocket ID button
        # beside its passkey form).
        # 8113, NOT the upstream module default 8080.
        reports-system = 8113;

        # pim-sync dashboard — read-only receipt/metrics WebUI (`pim-sync ui`,
        # upstream nixosModules.pim-sync dashboard unit), loopback bind on
        # evo-x2 behind Caddy (https://pimsync.<domain>) with bearer-token
        # login (upstream eval assertion refuses non-loopback without a
        # token). 8111, NOT the upstream default
        # 8099: inboxclean owns 8099 on this host — the collision would
        # have failed the ui unit's bind at the pim-sync flip.
        pim-sync-ui = 8111;

        # cvagent dashboard — read-only CV-facts web UI (`cvagent serve`,
        # upstream nixosModules serve unit), loopback-only; Caddy proxies
        # cvagent.home.lan to it (protected layer — names repositories,
        # file paths, authors). 8787 is the upstream CLI/module default,
        # registered so the eval-enforced port registry is the owner of
        # record (quotaboard precedent).
        cvagent-dashboard = 8787;

        # audiblesync — event-sourced Audible library tracker WebUI
        # (services.audiblesync, single Go binary), loopback-only; Caddy
        # proxies audiblesync.home.lan to it (protected layer — the app has
        # no auth of its own, cqrs-htmx Path A). 8481 is the upstream CLI
        # default, registered so the eval-enforced port registry is the
        # owner of record (cvagent-dashboard precedent).
        audiblesync = 8481;

        # infra-health — loopback HTTP health bridge for infrastructure
        # that speaks no HTTP (services.infra-health): Gatus and the
        # PapDashboard dots read /postgres and /redis off this port.
        infra-health = 8114;

        # parca — continuous profiling (services.parca): the Parca server
        # (UI, query API and gRPC share it) on one loopback port, the eBPF
        # sampling agent's own /metrics endpoint on the next.
        parca = 8115;
        parca-agent = 8116;

        # home-assistant — Home Assistant (services.home-assistant) on the
        # loopback port Caddy proxies hass.<domain> to. Not upstream's 8123:
        # signoz-clickhouse-http owns that one on this host.
        home-assistant = 8117;

        # wyoming-piper — the local text-to-speech server behind Home
        # Assistant's announcements (services.home-assistant.announcements),
        # loopback only. Not upstream's 10200: the first-party daemons of
        # this host sit in this band.
        wyoming-piper = 8119;

        # home-assistant-media — a plain-HTTP listener on the LAN address
        # through which the Google Cast speaker fetches the clips Home
        # Assistant synthesizes for it: it resolves no LAN name and trusts
        # no private certificate (Caddy site of the home-assistant module,
        # the clip path only).
        home-assistant-media = 8120;

        # television-dashboard — the screen of the owner's television
        # (services.television-dashboard): time, weather, a ledger of Home
        # Assistant readings and a few buttons. Loopback only; Caddy proxies
        # tv.<domain> to it (plain, LAN only). It is not 8124: the trial ran
        # there, and paperless-facts took that port in between.
        television-dashboard = 8125;

        # tracking-papers-web — print-log history + gallery viewer
        # (services.tracking-papers-web), loopback-only; Caddy proxies
        # tracking-papers.home.lan to it (plain layer — no app auth).
        tracking-papers = 8118;

        # hydra — the Hydra CI web UI (services.hydra, enabled through
        # services.hydra-ci), loopback-only; Caddy proxies hydra.<domain> to
        # it. Not upstream's 3000: forgejo owns that one on this host.
        hydra = 8121;

        # hydra-queue-runner — the queue runner's REST socket (queue state),
        # and on the next port its Prometheus metrics listener. Both
        # loopback-only. Not upstream's 8080 and 9198: signoz owns 8080 here
        # and 9198 is already bound on this host.
        hydra-queue-runner = 8122;

        # hydra-queue-runner-grpc — the queue runner's gRPC listener, to
        # which this host's own builder connects (loopback, token
        # authenticated). Upstream's default, registered so the unit text
        # passes the port audit.
        hydra-queue-runner-grpc = 50051;

        # paperless-facts: the invoice and receipt fact service over the
        # Paperless corpus (services.paperless-facts). The HTTP API,
        # loopback-only; Caddy proxies paperless-facts.<domain> to it.
        paperless-facts = 8124;

        # lead-engine — read-only web UI over the sales-lead journal (`lead-engine
        # serve`, the Go CLI of github:LarsArtmann/lead-engine,
        # services.lead-engine), loopback-only; Caddy proxies
        # lead-engine.<domain> to it. 8126 is the CLI's own default, and
        # free: home-assistant-media (8120), hydra (8121), llama-vlm-e4b
        # (8127), paperless-facts (8124) and television-dashboard (8125)
        # take the neighbors around it.
        lead-engine-web = 8126;

        # ciview: CI View, the Forgejo Actions overview of every repository
        # of the owner (services.ciview). The web UI, loopback-only; Caddy
        # proxies ciview.<domain> to it.
        ciview = 8128;

        # business-networking: the read-only web dashboard of the
        # birthday-driven networking CLI (`bn web`,
        # services.business-networking), loopback-only; Caddy proxies
        # bn.<domain> to it. Not upstream's 7337: the loopback services of
        # this host sit in this block.
        business-networking = 8129;

        # grimmory: the Grimmory ebook service (services.grimmory),
        # loopback-only; Caddy proxies grimmory.<domain> to it. Not 6060:
        # that port is occupied live by an unidentified Go pprof listener,
        # and 6061 is taken by crowdsec-metrics.
        grimmory = 8130;

        # stargazer-log: the GitHub stars log of the fleet's public
        # repositories (services.stargazer-log), loopback-only; Caddy
        # proxies stargazer-log.<domain> to it. Not upstream's 8080: the
        # loopback services of this host sit in this block.
        stargazer-log = 8131;

        # The four services of the 2026-12-31 data-mesh intake, loopback
        # only (two of them through the cgroup address filter of their
        # unit, because their binaries bind every interface); Caddy proxies
        # the first three to their subdomain. Not upstream's 8080 or 8081:
        # the loopback services of this host sit in this block.
        # gmbhg: the HGB annual-statements engine (services.gmbhg).
        gmbhg = 8132;
        # contract-automation: the intercompany contract calculator and
        # document renderer (services.contract-automation).
        contract-automation = 8133;
        # legal-graph: the e-invoicing law knowledge graph with its search
        # over the case corpus (services.legal-graph).
        legal-graph = 8134;
        # ksef-sandbox: the offline KSeF v2 emulator the invoices CLI is
        # tested against (services.ksef-sandbox); no vHost.
        ksef-sandbox = 8135;

        # google-cloud-inventory: metadata-only GCP inventory dashboard +
        # daily scan (services.google-cloud-inventory), loopback-only; Caddy
        # proxies inventory.<domain> to it.
        google-cloud-inventory = 8136;

        # project-dependency-graph: the webUI of the Go monorepo's
        # dependency graph (`depgraph serve`; the upstream CLI's default
        # port is 8080), loopback-only; Caddy proxies depgraph.<domain> to
        # it (services.project-dependency-graph).
        project-dependency-graph = 8139;

        # mysql: the local MariaDB database of services.grimmory, its
        # nixpkgs default port, loopback-only.
        mysql = 3306;

      };
      inRange = p: builtins.isInt p && p >= 1 && p <= 65535;
      invalid = builtins.concatLists (
        builtins.attrValues (builtins.mapAttrs (n: v: if inRange v then [ ] else [ n ]) raw)
      );
    in
    if invalid != [ ] then
      builtins.throw "lib/ports.nix: port value(s) not an int in 1..65535: ${builtins.concatStringsSep ", " invalid}"
    else
      raw;
}
