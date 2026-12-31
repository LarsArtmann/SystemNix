# Runbook: docs/services/ai-meter.md
# ai-meter — transparent metering proxy for every AI call on this host.
#
# All OpenAI-compatible traffic (crush providers, paperless-gpt, inboxclean,
# future consumers) flows through ONE loopback endpoint that meters tokens,
# cost, latency and per-client attribution without changing any model name
# or request shape. Routing is path-based:
#
#   http://127.0.0.1:<port>/v1/<upstream>/chat/completions
#
# so a consumer's model vocabulary stays identical (crush still sends
# "glm-5.3-flash" to provider "zai"; only the provider base URL changes).
#
# Surfaces:
#   :8107  proxy (loopback, per-client Bearer keys required)
#   :8108  admin (Prometheus /metrics + /health; scraped by SigNoz)
#   ai-meter.home.lan  static viewer embedding the SigNoz ai-meter
#                      dashboard (registry vHost.root; frameAncestors on
#                      the signoz entry allows the iframe)
#   ai-meter-api.home.lan  the proxy itself behind Caddy, LAN-only and
#                      HTTPS (lanApi.enable): the door for clients on
#                      other hosts. Never a raw port.
#   OTLP/HTTP → SigNoz collector: one GenAI-semconv span per proxied call, so
#                      SigNoz's native AI observability (Overview +
#                      Explorer, signoz.<domain>/ai-observability) covers
#                      every routed model. Metadata only: prompts and
#                      completions never leave the proxy (the ai-meter repository, internal/meter/traces.go).
#
# Division of labour (2026-12-21, the option-path split brain closed): the
# options, the assertions, the proxy-config renderer, the mint and the two
# units are the ai-meter repository's module —
# inputs.ai-meter.nixosModules.ai-meter (nix/nixos-module.nix there;
# docs/NIXOS.md is the option reference and the host recipe). This file
# used to declare the same `options.services.ai-meter` path a second time
# with its own copy of the renderer and the assertions, so two modules
# answered for one option path. SystemNix now layers ONLY the host half:
#   - the upstream table with its evidence, fed to upstream's `upstreams`
#     list. Provider keys ride in as sops placeholders, and the sops
#     template takes upstream's `renderedConfig` (services.ai-meter.
#     renderedConfig) as its content — one renderer, the one that moves
#     with the proxy's schema.
#   - the price table: derived from the catwalk snapshot the crush-config
#     input commits, so a model is never added here by hand.
#   - which crush providers ride the proxy (crushRoutes), asserted against
#     the hosted upstreams: the proxy meters only what is sent through it.
#   - wrapper options only where upstream declares none: lanApi, modelState,
#     upstreamExtras (per-upstream settings keyed by name), crushRoutes and
#     clients.<name>.persistentKey (a submodule extension). Nothing under
#     services.ai-meter is declared twice with a different shape.
#   - the mint that knows persistent keys. It REPLACES the ExecStart of
#     upstream's ai-meter-keys unit: that unit's own mint answers every
#     client with a random key and would write it over the mirror of a
#     persistent key.
#   - the package pin, the port-registry and OTLP endpoints, onFailure, the
#     house hardening fragment, the registry/catalog/gatus wiring and the
#     static viewer page (upstream's `viewer` option is unusable at the
#     locked rev — see the viewer comment in the module body).
#
# Secrets doctrine:
#   - UPSTREAM provider keys: sops-declared COPIES owned by the ai-meter
#     user (crush.yaml's zai/gemini — independent of the source
#     blocks' enablement). openrouter upstream dropped 2026-10-17: its
#     openrouter_api_key was never set in openseo.yaml, so the sops
#     manifest validation refused the copy — re-add only after setting
#     that key. kimi removed 2026-10-27 (owner directive: do not use
#     anymore; zero traffic since the deploy).
#   - CLIENT keys: RUNTIME-MINTED by the ai-meter-keys oneshot
#     (openssl rand, /run/ai-meter-keys, 0400 per consumer user) — the
#     bank-sync runtime-mint pattern; NO client key ever exists in the
#     repo or in sops. Keys live for the boot; consumers read them at
#     start (daemons) or per session (crush via $(cat) in the crushrc).
#     TWO COPIES per client: the consumer copy (consumer-user-owned 0400)
#     and an ai-meter-owned mirror at /run/ai-meter-keys/config/<name>
#     (0400) — the daemon authenticates ONLY against the mirror; it
#     cannot read consumer-owned files (the 2026-10-17 VM start-loop
#     this two-copy mint closed).
#     A client on ANOTHER host has nothing under /run to hand a file to:
#     it gets a PERSISTENT key instead (clients.<name>.persistentKey), a
#     sops secret that both hosts render. That is the one client-key
#     class in the repo, and it is only ever there encrypted.
#
# Origin: the 2026-10-16 Agent Router evaluation (docs/research/
# 2026-10-16_agent-router-deep-dive.html) — owner wants metrics + metering
# for ALL AI calls; Agent Router's packaging cost (no nixpkgs package,
# func-e Envoy downloads) buys governance features this single-user host
# does not need. This proxy is the exact-scope replacement.
{ inputs, ... }:
{
  flake.nixosModules.ai-meter =
    {
      config,
      options,
      pkgs,
      lib,
      ...
    }:
    let
      cfg = config.services.ai-meter;
      inherit (import ../../../lib/default.nix lib)
        harden
        serviceDefaults
        serviceOneshotDefaults
        onFailure
        ports
        ;

      keysDir = "/run/ai-meter-keys";

      # The proxy's own repository (github:LarsArtmann/ai-meter), locked as
      # a flake input: the same store path as `nix build .#ai-meter`. Set
      # explicitly: upstream's module defaults `package` to a build of the
      # same source without the flake's provenance (passthru.commit).
      pkg = inputs.ai-meter.packages.${pkgs.stdenv.hostPlatform.system}.ai-meter;

      primaryUser = config.users.primaryUser;
      # VM tests (test-ai-meter) enable the module on a host without
      # networking.domain — fall back so the viewer URLs and absolute check
      # URLs stay eval-able in isolation (prod hosts set the domain).
      domain = if config.networking.domain != null then config.networking.domain else "home.lan";

      # The local chat brain's own slot count (services.llama-chat.slots
      # renders llama.cpp `--parallel N`). The gate's max_concurrency MUST be
      # that number: a higher one only moves the queue from the proxy into the
      # server, where nothing can see it (ai-meter docs/ADMISSION.md, "No
      # rejection signals"). Derived, not hand-copied, so a slots flip cannot
      # leave the gate behind; a host or VM without the module falls back to
      # the single-slot default.
      llamaChatSlots = if options ? services.llama-chat then config.services.llama-chat.slots else 1;

      # The LAN API's own name under the domain: the viewer entry owns
      # `ai-meter`, and one registry entry is one vHost. The name is a
      # contract with the clients on other hosts, so it lives in one file
      # both sides import.
      lanApiSubdomain = (import ../../../platforms/common/ai-meter-api.nix).subdomain;

      # The SigNoz dashboard comes from the ai-meter repository, rendered
      # with the host's spend table and local-first facts, so the queries
      # move with the code that emits their metrics (SystemNix #151). The
      # old local template is gone; the input's `spec.duration` is still
      # the one source of the range the viewer opens on.
      dashboardFile = inputs.ai-meter.lib.signoz.dashboardTemplate;
      dashboardRange = (builtins.fromJSON (builtins.readFile dashboardFile)).spec.duration;

      # The ai-meter dashboard's SigNoz UUID (provisioned dashboard slug
      # "systemnix-ai-meter"; live lookup: GET
      # http://localhost:${toString ports.signoz}/api/v2/dashboards?limit=100
      # | jq '.data.dashboards[] | select(.name == "systemnix-ai-meter") | .id').
      # The provisioner updates dashboards IN PLACE by slug, so the id is
      # stable across deploys; the "ai-meter dashboard" gatus check below
      # fails loud if a recreation ever mints a new one.
      dashboardId = "01a148a8-81c0-7605-9028-fe0d8ca11832";

      # Static viewer page served at https://ai-meter.<domain>: embeds the
      # SigNoz ai-meter dashboard full-viewport (the signoz registry entry
      # allows this origin via vHost.frameAncestors). Layer 2 protected:
      # LAN bypass, external requests pass oauth2-proxy forward-auth first.
      # The iframe and the link open the dashboard on one fixed range, so the
      # page looks the same in every browser.
      #
      # Rendered here, not through upstream's `viewer`: at the locked rev
      # that option is read-only WITH a default, so the one definition its
      # module adds once dashboardUrl is set makes the module system refuse
      # it ("read-only, but it's set multiple times", reproduced 2026-12-21
      # with the module alone). Until that is fixed upstream,
      # services.ai-meter.dashboardUrl stays unset here and `viewer` stays
      # null; this page is the one the registry serves.
      dashboardUrl = "https://signoz.${domain}/dashboard/${dashboardId}?relativeTime=${dashboardRange}";
      viewer = pkgs.writeTextDir "index.html" ''
        <!doctype html>
        <html lang="en">
        <head>
        <meta charset="utf-8">
        <meta name="viewport" content="width=device-width, initial-scale=1">
        <title>AI Meter - Routed AI Calls</title>
        <style>
          html, body { margin: 0; height: 100%; background: #0b1220; color: #e5e7eb;
            font-family: system-ui, sans-serif; }
          header { display: flex; align-items: baseline; gap: 1rem; padding: .6rem 1rem; }
          header h1 { font-size: 1rem; margin: 0; }
          header a { color: #7dd3fc; font-size: .8rem; }
          iframe { display: block; width: 100%; height: calc(100% - 2.6rem); border: 0; }
        </style>
        </head>
        <body>
        <header>
          <h1>AI Meter</h1>
          <a href="${dashboardUrl}" target="_top">open in SigNoz</a>
        </header>
        <iframe src="${dashboardUrl}"
                title="AI Meter dashboard"></iframe>
        </body>
        </html>
      '';

      # Cloud upstreams (secrets via sops placeholders) + local OpenAI-compat
      # servers (key "unused" — they ignore Authorization). Local ports come
      # from the registry, not the owning modules' options, so this list stays
      # a pure function of lib/ports.nix. It is the module's whole definition
      # of upstream's services.ai-meter.upstreams list.
      upstreams = [
        {
          name = "zai";
          # Coding-plan endpoint, NOT the general /api/paas/v4 one: the
          # account bills via a GLM Coding Plan (Max Yearly) resource
          # package that only applies here. The general endpoint has zero
          # pay-as-you-go balance, so it 429s with code 1113 "Insufficient
          # balance or no resource package" (verified 2026-10-17; coding
          # endpoint returned 200 for glm-5.3 and glm-5.3-flash, general
          # 1113). This also matches crush's built-in zai provider default.
          # The plan covers glm-5.4, glm-5.3 and glm-5.3-flash (older ids
          # auto-route; docs.z.ai/devpack/overview, checked 2026-12-03);
          # concurrency is unpublished ("Max > Pro > Lite", dynamically
          # adjusted); the admission block below is how the proxy lives
          # with that.
          baseUrl = "https://api.z.ai/api/coding/paas/v4";
          # The placeholder travels inside the rendered text; sops-nix
          # substitutes the secret when it renders the template.
          apiKey = config.sops.placeholder.ai-meter-zai-key;
          # Admission control (the ai-meter repository, internal/meter/admission.go). z.ai names no
          # concurrency number and moves it, so the proxy learns it: at
          # most maxConcurrency calls in flight, the rest wait in arrival
          # order, and a "too much at once" 429 is retried by the proxy
          # before the client sees it. The allowance drops by one per such
          # rejection (floor minConcurrency) and grows back after
          # growAfterSeconds without one.
          # Evidence, this host's ledger, 7 days to 2026-11-25 (163,158
          # z.ai calls): 16.9% answered 429. Share rejected by calls
          # already in flight at start: 1 to 4: 1-2%; 5: 3%; 6: 31%;
          # 7-8: 6-8%; 9: 65%; 10: 78%; 11 and more: 82% and up. So 8
          # starts under the cliff, and 2 keeps a probing call alive while
          # the upstream throttles hard.
          # maxWaitSeconds 270 (owner direction 2026-11-26: "like 5
          # minutes"; was 30). The budget has to end before the client's
          # own clock does: crush v0.102.0 abandons a stream that sends no
          # first part within 5 min (internal/agent/request_guard.go,
          # defaultFirstPartTimeout) and cvagent gives one extraction
          # 300 s, so a longer hold cancels calls that still hold their
          # place. The 30 s margin covers the upstream's time to first
          # token (p99 20 s over 5,836 streamed calls, ledger 2026-11-25
          # 19:36 to 2026-11-26 06:54 CET). A call that outlives the
          # budget gets 429 + Retry-After: 1 and re-enters with a new
          # budget and its old place in the queue: about 18 min over
          # crush's 4 attempts, against 2 min before. At 30 s, 42% of the
          # ledger lines of the first 11 live hours were that answer
          # (4,454 of 10,535).
          # 1302/1305: retry and count against the allowance. 1308, 1310,
          # 1316-1321: a usage window is spent; the proxy sends nothing
          # until the reset the answer names, printed in UTC+8.
          # docs.z.ai/devpack/usage-policy, docs.z.ai/api-reference/api-code
          admission = {
            maxConcurrency = 8;
            minConcurrency = 2;
            maxWaitSeconds = 270;
            maxRetries = 6;
            growAfterSeconds = 30;
            retryableCodes = [
              "1302"
              "1305"
            ];
            quotaCodes = [
              "1308"
              "1310"
              "1316"
              "1317"
              "1318"
              "1319"
              "1320"
              "1321"
            ];
            quotaResetUtcOffsetHours = 8;
          };
        }
        {
          # NATIVE Google transport (crush's gemini provider rides
          # google-genai-sdk): bare host — clients append
          # v1beta/models/<model>:streamGenerateContent themselves — and
          # the key forwards as X-Goog-Api-Key (native endpoints reject
          # Bearer API keys). Probe evidence: docs/todo/ai-stack.md gemini
          # row.
          name = "gemini";
          baseUrl = "https://generativelanguage.googleapis.com";
          apiKey = config.sops.placeholder.ai-meter-gemini-key;
          authStyle = "x-goog-api-key";
        }
        {
          # Synthetic (synthetic.new) — OpenAI-compatible, Bearer default.
          # Same base_url the CV openaicompat chat rides direct today
          # (cv.nix 2026-11-02 wiring); the proxy copy meters the CV
          # coaching + tailor surfaces routed here (cv-coaching /
          # cv-tailor clients, 2026-11-11 owner decision: Synthetic is
          # the outbound-drafting provider). Its models are priced by the
          # catalog like z.ai's (catalogCosts below); the cv-site chat is
          # the one surface that still calls the base URL below direct.
          name = "synthetic";
          baseUrl = "https://api.synthetic.new/openai/v1";
          apiKey = config.sops.placeholder.ai-meter-synthetic-key;
        }
        {
          # The local chat brain behind a slot-only gate (2026-12-15). It
          # never answers 429 - llama.cpp queues inside itself - so the gate
          # names no rejection code and is just a slot count. Ungated, three
          # things stay invisible: `queue_ms` is 0 on every ledger line, the
          # admission gauges never move, and a client's local-first fallback
          # is dead (ai-meter docs/ADMISSION.md "No rejection signals").
          # max_wait_seconds 330 covers the brain's 2m29s cold load after its
          # idle unload: the module default 30 would 429 every legitimate
          # cold call, and paperless-triage allows a call 300s.
          name = "llama-chat";
          baseUrl = "http://127.0.0.1:${toString ports.llama-chat}/v1";
          apiKey = "unused";
          admission = {
            slotOnly = true;
            maxConcurrency = llamaChatSlots;
            maxWaitSeconds = 330;
          };
        }
      ]
      # Rendered only while the FastFlowLM server exists. Owner directive
      # 2026-12-14: no NPU-backed AI on this host, the iGPU (llama-chat)
      # is the only local brain, so no client can be routed to :52625.
      ++ lib.optional (config.services.fastflowlm.enable or false) {
        name = "fastflowlm";
        baseUrl = "http://127.0.0.1:${toString ports.fastflowlm}/v1";
        apiKey = "unused";
      }
      ++ [
        {
          name = "llama-embeddings";
          baseUrl = "http://127.0.0.1:${toString ports.llama-embeddings}/v1";
          apiKey = "unused";
        }
      ];

      # The per-upstream overlays the host sets by NAME (services.ai-meter.
      # modelState and services.ai-meter.upstreamExtras), laid onto the list
      # above. Both tables are empty at their defaults, and upstream leaves
      # a null field out of the render, so a host that sets nothing gets
      # the list exactly as written.
      upstreamsWithExtras = map (
        up:
        up
        # A named OpenAI-compatible upstream gains a background read of
        # its model list; the rendered proxy config is the only place this
        # travels.
        // lib.optionalAttrs (cfg.modelState ? ${up.name}) {
          modelState = cfg.modelState.${up.name};
        }
        // lib.optionalAttrs (cfg.upstreamExtras ? ${up.name}) {
          # A null quotaProvider renders nothing, exactly like upstream's.
          quotaProvider = cfg.upstreamExtras.${up.name}.quotaProvider;
        }
      ) upstreams;

      upstreamNames = map (up: up.name) upstreams;

      # The price table is crush's catalog, not a hand copy of it
      # (2026-12-21). The crush-config input commits a byte-for-byte catwalk
      # snapshot per provider (modules/home-manager/catwalk/<provider>.json
      # there, kept out of every formatter), and each record of it carries
      # the model's list price in USD per 1M tokens: pricing.input,
      # pricing.output and pricing.cache_hit. crush shows that record as a
      # session's cost, so the spend panels and crush cannot disagree about
      # a model's price. An upstream of the list with a snapshot is priced
      # whole, every model it lists; one without a snapshot (gemini's native
      # transport, the local servers) has no rows, as before. Nothing is
      # added per model: a model is priced from the day the snapshot carries
      # it, and the ledger replay restates its earlier calls at that start.
      # No number is typed by hand here, so none can be invented.
      catwalkSnapshotDir = "${inputs.crush-config}/modules/home-manager/catwalk";
      catalogPrice =
        pricing:
        let
          price = if pricing == null then { } else pricing;
        in
        {
          # A record without a price (a free model) prices at zero, which is
          # what a model without a row costs.
          input = price.input or 0;
          output = price.output or 0;
          cachedInput = price.cache_hit or 0;
        };
      catwalkCosts =
        provider:
        builtins.listToAttrs (
          map (model: {
            name = model.id;
            value = catalogPrice model.pricing;
          }) (builtins.fromJSON (builtins.readFile "${catwalkSnapshotDir}/${provider}.json")).models
        );
      catalogUpstreams = builtins.filter (
        name: builtins.pathExists "${catwalkSnapshotDir}/${name}.json"
      ) upstreamNames;
      catalogCosts = lib.foldl' (rows: name: rows // catwalkCosts name) { } catalogUpstreams;
      # One row's prices as definitions weaker than any a host writes and
      # stronger than the option's own zero: a host that sets one price
      # (`services.ai-meter.costs.<model>.input`) replaces that price alone
      # and keeps the row's other two and every other row. The module system
      # keeps only the highest-priority definitions of an option before it
      # merges per attribute, so a `lib.mkOptionDefault` around the whole
      # table made one host row drop the other 28 (read on evo-x2's
      # configuration on 2026-12-22); around one price it conflicted with
      # the price option's own default, which sits at that priority too.
      # 1200 lies between a host definition (1000) and an option default
      # (1500).
      catalogPriceDefaults = price: lib.mapAttrs (_: value: lib.mkOverride 1200 value) price;
      renderedUpstreamNames = map (up: up.name) cfg.upstreams;

      # The upstreams that leave this host: one that presents a provider
      # key. The local servers carry the literal key "unused" (they ignore
      # Authorization) or none.
      hostedUpstreams = map (up: up.name) (
        builtins.filter (
          up: (up.apiKey != null && up.apiKey != "unused") || up.apiKeys != null
        ) cfg.upstreams
      );
      # A hosted upstream that no crush provider rides: crush keeps that
      # provider on its direct URL, and none of its calls reach the ledger
      # (synthetic from 2026-11-12 to 2026-12-21, 55,283 crush turns).
      unriddenUpstreams = builtins.filter (
        name:
        !builtins.elem name (builtins.attrValues cfg.crushRoutes)
        && !builtins.elem name cfg.unroutedUpstreams
      ) hostedUpstreams;
      unknownRouteTargets = builtins.filter (name: !builtins.elem name renderedUpstreamNames) (
        (builtins.attrValues cfg.crushRoutes) ++ cfg.unroutedUpstreams
      );

      # A client's user, as the mint needs it: upstream types `user` as a
      # required string, and this module fills "" where the host named none
      # (see the clients option below) — the shape of a persistent key
      # whose consumer is on another host.
      clientUser = client: if client.user == "" then null else client.user;

      clientList = lib.mapAttrsToList (name: client: {
        inherit name;
        user = clientUser client;
        inherit (client) envKey persistentKey;
        # The sops-rendered file of a persistent key, null for a minted one.
        persistentSecret =
          if client.persistentKey == null then
            null
          else
            config.sops.secrets."ai-meter-client-${name}-key".path;
      }) cfg.clients;

      # The sops secrets of the persistent client keys.
      persistentKeySecrets = builtins.listToAttrs (
        lib.mapAttrsToList (name: client: {
          name = "ai-meter-client-${name}-key";
          value = {
            inherit (client.persistentKey) sopsFile key;
            owner = "ai-meter";
            group = "ai-meter";
            mode = "0400";
            restartUnits = [
              "ai-meter-keys.service"
              "ai-meter.service"
            ];
          };
        }) (lib.filterAttrs (_: client: client.persistentKey != null) cfg.clients)
      );

      # Runtime client-key mint: idempotent per boot, root-owned oneshot.
      # Existing keys are NEVER regenerated (running daemons hold them in
      # memory; a silent rotation would 401 every consumer until restart).
      # Each key is mirrored ai-meter-owned into config/ so the daemon can
      # read it; `install` re-syncs the mirror on every run, so the pair can
      # never diverge. This is the SystemNix mint, not upstream's: only this
      # one knows persistentKey (the host's half of the unit, see the header).
      mintScript = pkgs.writeShellApplication {
        name = "ai-meter-keys-mint";
        runtimeInputs = [
          pkgs.coreutils
          pkgs.diffutils
        ];
        text = ''
          umask 077
          mkdir -p ${keysDir}
          chmod 0711 ${keysDir}
          # Daemon-mirror dir: root-owned but group-traversable by ai-meter —
          # the daemon reads mirrors via its group; the mint (root) writes via
          # ownership. Never ai-meter-owned: sandboxed root could not create
          # files inside it.
          mkdir -p ${keysDir}/config
          chown root:ai-meter ${keysDir}/config
          chmod 0750 ${keysDir}/config
        ''
        + lib.concatMapStringsSep "\n" (
          client:
          let
            keyFile = "${keysDir}/${client.name}";
            daemonKeyFile = "${keysDir}/config/${client.name}";
            envFile = "${keysDir}/${client.name}.env";
            runtimeMint = ''
              if [ ! -s ${lib.escapeShellArg keyFile} ]; then
                ${lib.getExe pkgs.openssl} rand -hex 24 > ${lib.escapeShellArg keyFile}
                echo "ai-meter-keys: minted client key for ${client.name}"
              fi
              chown ${lib.escapeShellArg client.user}: ${lib.escapeShellArg keyFile}
              chmod 0400 ${lib.escapeShellArg keyFile}
              install -o ai-meter -g ai-meter -m 0400 ${lib.escapeShellArg keyFile} ${lib.escapeShellArg daemonKeyFile}
            '';
            # A persistent key is not this unit's to make: the sops file is
            # the truth, so a rotated value is picked up by the comparison.
            # Without a user there is no consumer copy on this host (the
            # consumer is elsewhere and renders the same sops file).
            persistentMint = secret: ''
              if [ ! -s ${lib.escapeShellArg daemonKeyFile} ] || ! cmp -s ${lib.escapeShellArg secret} ${lib.escapeShellArg daemonKeyFile}; then
                install -o ai-meter -g ai-meter -m 0400 ${lib.escapeShellArg secret} ${lib.escapeShellArg daemonKeyFile}
                echo "ai-meter-keys: installed the persistent client key for ${client.name}"
              fi
              ${lib.optionalString (client.user != null) ''
                if [ ! -s ${lib.escapeShellArg keyFile} ] || ! cmp -s ${lib.escapeShellArg secret} ${lib.escapeShellArg keyFile}; then
                  install -m 0400 ${lib.escapeShellArg secret} ${lib.escapeShellArg keyFile}
                fi
                chown ${lib.escapeShellArg client.user}: ${lib.escapeShellArg keyFile}
              ''}
            '';
            # Parenthesised on purpose: an `else` branch swallows the `+` that
            # follows it, which would hand the env file to the persistent
            # clients only.
          in
          (if client.persistentKey == null then runtimeMint else persistentMint client.persistentSecret)
          + lib.optionalString (client.envKey != null) ''
            if [ ! -s ${lib.escapeShellArg envFile} ]; then
              printf '%s=%s\n' ${lib.escapeShellArg client.envKey} "$(cat ${lib.escapeShellArg keyFile})" > ${lib.escapeShellArg envFile}
            fi
            chown ${lib.escapeShellArg client.user}: ${lib.escapeShellArg envFile}
            chmod 0400 ${lib.escapeShellArg envFile}
          ''
        ) clientList;
      };

      # Upstream's module refuses at eval what the proxy refuses at start
      # (its assertions: the admission and quota-source contracts, routing,
      # a duplicate upstream name, no upstream, no client). That replaces
      # the old local list; its per-upstream key checks went with it, since
      # every key of the render is now a typed upstream option. What is
      # left is the host half:
      unknownModelState = builtins.filter (name: !builtins.elem name upstreamNames) (
        lib.attrNames cfg.modelState
      );
      unknownExtras = builtins.filter (name: !builtins.elem name upstreamNames) (
        lib.attrNames cfg.upstreamExtras
      );
      # A price is USD per 1M tokens. Upstream types it int or float and
      # leaves the sign to the host: a negative row would reach the ledger
      # replay, so it is refused here.
      negativePrices = lib.filterAttrs (
        _: price: price.input < 0 || price.output < 0 || price.cachedInput < 0
      ) (cfg.costs // cfg.counterfactualCosts);

      assertions = [
        {
          assertion = unknownModelState == [ ];
          message = "services.ai-meter.modelState names an upstream this module does not render; known: ${lib.concatStringsSep ", " upstreamNames}; set: ${lib.concatStringsSep ", " unknownModelState}";
        }
        {
          assertion = unknownExtras == [ ];
          message = "services.ai-meter.upstreamExtras.<name> names an upstream this module does not render; known: ${lib.concatStringsSep ", " upstreamNames}; set: ${lib.concatStringsSep ", " unknownExtras}";
        }
        {
          assertion = negativePrices == { };
          message = "services.ai-meter.costs / counterfactualCosts: a price is USD per 1M tokens and cannot be negative: ${lib.concatStringsSep ", " (lib.attrNames negativePrices)}";
        }
        {
          assertion = builtins.all (client: client.persistentKey != null || client.user != "") (
            lib.attrValues cfg.clients
          );
          message = "services.ai-meter.clients.<name>: a runtime-minted key needs a user to own it (set user, or persistentKey for a client on another host): ${
            lib.concatStringsSep ", " (
              lib.attrNames (
                lib.filterAttrs (_: client: client.persistentKey == null && client.user == "") cfg.clients
              )
            )
          }";
        }
        {
          assertion = builtins.all (client: client.envKey == null || client.user != "") (
            lib.attrValues cfg.clients
          );
          message = "services.ai-meter.clients.<name>.envKey writes that user's env file, so it needs user: ${
            lib.concatStringsSep ", " (
              lib.attrNames (lib.filterAttrs (_: client: client.envKey != null && client.user == "") cfg.clients)
            )
          }";
        }
        {
          # The meter meters only what is sent through it. A hosted upstream
          # that no crush provider rides is a provider crush keeps on its
          # direct URL: tokens, cost and spans of every call to it are
          # nowhere.
          assertion = unriddenUpstreams == [ ];
          message = "services.ai-meter.crushRoutes: a hosted upstream that no crush provider rides keeps that provider on its direct URL in crush, outside the ledger: ${lib.concatStringsSep ", " unriddenUpstreams}; add crushRoutes.<crush provider id> = \"<upstream>\", or name the upstream in unroutedUpstreams when no crush provider may ride it";
        }
        {
          assertion = unknownRouteTargets == [ ];
          message = "services.ai-meter.crushRoutes / unroutedUpstreams names an upstream this module does not render; known: ${lib.concatStringsSep ", " renderedUpstreamNames}; set: ${lib.concatStringsSep ", " unknownRouteTargets}";
        }
      ];
    in
    {
      # Platform-truth catalog entry (ADR-008): unconditional — describes what
      # EXISTS platform-wide. Hosts/VMs importing this module MUST co-import
      # nixosModules.catalog (loud eval failure otherwise).
      imports = [
        inputs.ai-meter.nixosModules.ai-meter
        {
          services.catalog.ai-meter = {
            subdomain = "ai-meter";
            inherit (cfg) port;
            description = "AI metering proxy for all OpenAI-compatible calls (loopback proxies; ai-meter.<domain> is the static viewer page)";
            healthPath = "/health";
          };
        }
      ];

      # Everything else under services.ai-meter is upstream's (enable,
      # package, port, metricsPort, clients, upstreams, costs, the quota
      # source, renderedConfig, configFile, dashboard, viewer, onFailure).
      options.services.ai-meter = {
        # The one extension of an upstream option: clients.<name> gains
        # persistentKey. Declared as the same submodule type, so the module
        # system merges the two option sets; upstream's user, envKey,
        # priority and routing stay exactly as declared there.
        clients = lib.mkOption {
          type = lib.types.attrsOf (
            lib.types.submodule {
              options.persistentKey = lib.mkOption {
                type = lib.types.nullOr (
                  lib.types.submodule {
                    options = {
                      sopsFile = lib.mkOption {
                        type = lib.types.path;
                        description = "The encrypted file holding the key.";
                      };
                      key = lib.mkOption {
                        type = lib.types.str;
                        description = "The key's name in that file.";
                      };
                    };
                  }
                );
                default = null;
                description = ''
                  A key that outlives the boot, for a client on ANOTHER
                  host: the mint cannot hand that host a file under /run.
                  The value is a sops secret that this host and the client's
                  host both render (a scoped creation rule in .sops.yaml);
                  the mint copies it into the daemon's mirror. With `user`
                  set, the consumer's copy on this host comes from the same
                  file. null mints a key per boot instead.
                '';
              };
              # Upstream's `user` is a required string, and a persistent
              # client whose consumer is elsewhere has none to name. Leave
              # it unset for such a client: this fills the empty string,
              # which means "no consumer copy on this host" to the mint and
              # the assertions. The priority sits BELOW mkOptionDefault, so
              # the default crush client below and every host value win.
              config.user = lib.mkOverride 2000 "";
            }
          );
        };

        lanApi = {
          enable = lib.mkEnableOption ''
            the LAN-only HTTPS vHost ai-meter-api.<domain> in front of the
            proxy (Caddy, the registry's plain layer with vHost.lanOnly), so
            clients on other LAN hosts reach it with their client key. The
            proxy keeps its loopback listener; nothing is exposed as a raw
            port
          '';
        };

        modelState = lib.mkOption {
          type = lib.types.attrsOf (
            lib.types.submodule {
              options = {
                path = lib.mkOption {
                  type = lib.types.nullOr lib.types.str;
                  default = null;
                  description = "Model-list path on the upstream's baseUrl; null uses the proxy's /v1/models default.";
                };
                intervalSeconds = lib.mkOption {
                  type = lib.types.nullOr lib.types.int;
                  default = null;
                  description = "Seconds between model-list reads; null uses the proxy's default.";
                };
              };
            }
          );
          default = { };
          description = "Reads of an upstream's model list in the background, keyed by upstream name (a name this module does not render fails evaluation), so the dashboard can warn that the next call pays a cold model load. Never on the call path.";
        };

        upstreamExtras = lib.mkOption {
          type = lib.types.attrsOf (
            lib.types.submodule {
              options = {
                quotaProvider = lib.mkOption {
                  type = lib.types.nullOr lib.types.str;
                  default = null;
                  description = ''
                    The provider id quotaboard tracks for this upstream.
                    Needs quotaSource.enable and an upstream with an admission
                    block (both asserted by upstream's module). null renders
                    nothing.
                  '';
                };
              };
            }
          );
          default = { };
          description = ''
            Per-upstream settings on top of the upstream list the module
            renders, keyed by upstream name (e.g. upstreamExtras.zai.quotaProvider).
            An unknown name fails evaluation (asserted). Upstream's own
            services.ai-meter.upstreams is the list itself and takes no
            per-name settings, hence this table beside it.
          '';
        };

        crushRoutes = lib.mkOption {
          type = lib.types.attrsOf lib.types.str;
          default = {
            zai = "zai";
            gemini = "gemini";
            synthetic = "synthetic";
          };
          description = ''
            The crush providers that ride the proxy: crush provider id ->
            the upstream it rides. The host renders one `provider add <id>
            --base-url .../v1/<upstream>` into the crushrc's meter guard,
            so every model the provider lists is metered whatever its name
            and whichever model comes next. Every hosted upstream (one that
            presents a provider key) must be the target of an entry or be
            named in unroutedUpstreams; both fail evaluation otherwise.
          '';
        };

        unroutedUpstreams = lib.mkOption {
          type = lib.types.listOf lib.types.str;
          default = [ ];
          description = ''
            Hosted upstreams that no crush provider rides, on purpose, each
            with its reason in a comment where it is set (an upstream that
            exists for one application's own key alone). The crushRoutes
            assertion accepts a hosted upstream that stands here.
          '';
        };
      };

      # The assertions hold whenever the service is enabled, whatever else
      # the host sets.
      config = lib.mkMerge [
        {
          inherit assertions;

          # A table from the catalog is empty when the catalog is gone:
          # priced at $0 everywhere, with no line that says so anywhere
          # else.
          warnings = lib.optional (cfg.enable && catalogUpstreams == [ ]) ''
            services.ai-meter: no upstream of the list has a catwalk snapshot under ${catwalkSnapshotDir}, so every model would be priced at $0. The crush-config input moved or renamed its snapshots; the price table follows them.
          '';

          # Option-default priority, like a `default =` in the declarations
          # upstream owns: a host that names its own clients or price table
          # replaces the whole set, one that names neither gets these.
          services.ai-meter = {
            # crush is the one consumer every host with the proxy has: its
            # interactive + daemon sessions read the raw key at session
            # start (crushrc extraRc in home.nix).
            clients = lib.mkOptionDefault {
              crush.user = primaryUser;
            };
            # The catalog's list prices (catalogCosts above) are PAYG
            # REFERENCE costs: what the traffic would cost pay-as-you-go.
            # The z.ai rows are the ones that were hand-verified against
            # docs.z.ai/guides/overview/pricing while this table was typed
            # by hand (glm-5.3 and glm-5.3-flash on 2026-10-17, glm-5.4 on
            # 2026-12-03), and they equal the catalog's records. NOTE: those
            # models are covered by the GLM Coding Plan (Max Yearly), which
            # bills credits, not tokens: real marginal spend is $0. They are
            # deliberate REFERENCE costs, chosen by the owner 2026-10-17 for
            # visibility; spend panels overstate real subscription spend by
            # design.
            # A row that lands after its model was first used IS the backfill
            # (glm-5.4: in use from 2026-11-24, same price row as glm-5.3,
            # published by z.ai by 2026-12-03): the ledger stores tokens only
            # and ai-meter replays it at the current table on every start, so
            # the restart that ships the row prices every earlier call of that
            # model, and the dashboard's spend-rate queries (derived from this
            # table) redraw their whole history. A model the catalog does not
            # list, or lists without a price, meters tokens exactly and costs
            # $0: no number is typed by hand here, so none can be invented.
            costs = lib.mapAttrs (_: catalogPriceDefaults) catalogCosts;
          };
        }

        (lib.mkIf cfg.enable {
          services.ai-meter = {
            package = pkg;
            # Upstream defaults the listeners to the same two numbers; the
            # registry stays the source.
            port = lib.mkDefault ports.ai-meter;
            metricsPort = lib.mkDefault ports.ai-meter-metrics;
            # Span export into SigNoz's native AI observability. The
            # collector's OTLP/HTTP receiver is the registry port
            # (signoz-coverage registers this unit as wiring "config": the
            # runtime collector pages when the spans stop landing).
            otlpEndpoint = lib.mkDefault "http://127.0.0.1:${toString ports.signoz-otlp-http}";
            # quotaboard's loopback listener, from the registry.
            quotaSource.url = lib.mkDefault "http://127.0.0.1:${toString ports.quotaboard}";
            inherit onFailure;
            upstreams = upstreamsWithExtras;
            # (dashboardUrl stays unset: see the viewer page above.)
            # The template carries the placeholders; sops decrypts at
            # activation (upstream's store-file default would hold them
            # unrendered).
            configFile = config.sops.templates."ai-meter-config".path;
          };

          # --- Upstream provider keys (sops copies owned by the service user) --
          # Same encrypted keys as the crush/openseo blocks, re-declared so this
          # module never breaks if those blocks become enablement-guarded.
          sops.secrets = lib.mkMerge [
            (builtins.listToAttrs (
              map
                (
                  {
                    name,
                    sopsFile ? ../../../platforms/nixos/secrets/crush.yaml,
                    key,
                  }:
                  {
                    name = "ai-meter-${name}-key";
                    value = {
                      inherit sopsFile key;
                      owner = "ai-meter";
                      group = "ai-meter";
                      restartUnits = [ "ai-meter.service" ];
                    };
                  }
                )
                [
                  {
                    name = "zai";
                    key = "zai_api_key";
                  }
                  {
                    name = "gemini";
                    key = "gemini_api_key";
                  }
                  {
                    # Remapped copy of crush-daily.yaml's synthetic_api_key
                    # (the same key CV's openaicompat chat copied into
                    # cv.yaml — one subscription, three declarations). The
                    # sops-key-audit validates the yaml key exists.
                    name = "synthetic";
                    key = "synthetic_api_key";
                    sopsFile = ../../../platforms/nixos/secrets/crush-daily.yaml;
                  }
                ]
            ))
            persistentKeySecrets
          ];

          sops.templates."ai-meter-config" = {
            owner = "ai-meter";
            group = "ai-meter";
            mode = "0400";
            restartUnits = [ "ai-meter.service" ];
            # Upstream's render of the options above (the host recipe in
            # the ai-meter repository's docs/NIXOS.md). The daemon reads
            # the ai-meter-owned mirror copies of the client keys, never
            # the consumer-owned 0400 originals.
            content = cfg.renderedConfig;
          };

          # --- Units -------------------------------------------------------------
          # Both units (ordering, start limits, the service user and state
          # directory, OnFailure from the option above) are upstream's. This
          # is the host's fragment on top.
          # A changed mint script (a new client, a fixed step) must re-run
          # at the switch: the unit is a oneshot with RemainAfterExit, so it
          # stays active (exited) on the old script and the new client's
          # key is never written; ai-meter then refuses to start on the
          # missing key_file (2026-12-31, paperless-ai).
          systemd.services.ai-meter-keys.restartTriggers = [ mintScript ];

          systemd.services.ai-meter-keys.serviceConfig = lib.mkMerge [
            {
              # The persistent-key mint replaces upstream's (see the
              # header); mkForce, because upstream sets this key plainly.
              ExecStart = lib.mkForce (lib.getExe mintScript);
            }
            # The mint chowns keys to consumer users and to ai-meter, and
            # chmods files it no longer owns (install runs chown BEFORE
            # chmod; consumer loop runs chmod after chown) — impossible
            # under harden's empty default bounding set. A chown-to-ROOT
            # target is a kernel no-op that hides this (the first VM run
            # passed mint with a root client; the prod-shape clients would
            # have failed). Upstream's unit carries exactly a
            # provisioner's three caps, above this fragment's default:
            #   CAP_CHOWN        - hand keys to consumer users / ai-meter
            #   CAP_DAC_OVERRIDE - re-open 0400 mirrors on converging re-runs
            #   CAP_FOWNER       - chmod files already chowned away
            (harden { ProtectSystem = "strict"; })
            (serviceOneshotDefaults { })
          ];

          systemd.services.ai-meter.serviceConfig = lib.mkMerge [
            (harden { MemoryMax = "256M"; })
            (serviceDefaults { })
          ];

          # --- Registry entry: viewer vHost + loopback checks -------------------
          # ai-meter.<domain> serves the static viewer page (vHost.root, Layer 2
          # protected) embedding the SigNoz ai-meter dashboard. The proxy itself
          # stays loopback-only by design (8107) with the admin plane (8108)
          # scraped by SigNoz. The entry carries NO port (exactly-one assertion:
          # root wins), so the loopback checks below keep their absolute URLs;
          # the two absolute-https checks cover the viewer page itself and the
          # pinned dashboard id (drift detector).
          services.integration =
            lib.optionalAttrs (options ? services.integration) {
              ai-meter = {
                inherit (cfg) enable;
                subdomain = "ai-meter";
                vHost.layer = "protected";
                vHost.root = "${viewer}";
                monitored = true;
                homepage = {
                  group = "AI";
                  icon = "prometheus.png";
                };
                checks = [
                  {
                    name = "ai-meter";
                    group = "AI";
                    url = "http://localhost:${toString cfg.port}/health";
                    interval = "60s";
                    conditions = [
                      "[STATUS] == 200"
                      "[RESPONSE_TIME] < 500"
                    ];
                    alert = "ai-meter proxy down - all routed AI calls (crush, paperless-gpt, inboxclean) are failing. Check: journalctl -u ai-meter -n 50";
                  }
                  {
                    # Functional: the admin plane must actually EXPOSE the metering
                    # families (presence check; values are per-call), including
                    # the span-export outcomes the trace-pipeline alerts read.
                    name = "ai-meter metrics";
                    group = "AI";
                    url = "http://localhost:${toString cfg.metricsPort}/metrics";
                    interval = "60s";
                    conditions = [
                      "[STATUS] == 200"
                      "[BODY] == pat(*ai_meter_requests_total*)"
                      "[BODY] == pat(*# TYPE ai_meter_spans_exported_total counter*)"
                    ];
                    alert = "ai-meter admin plane down - metering metrics are not scrapeable. Check: journalctl -u ai-meter -n 50";
                  }
                  {
                    name = "ai-meter viewer";
                    group = "AI";
                    url = "https://ai-meter.${domain}/";
                    interval = "5m";
                    conditions = [
                      "[STATUS] == 200"
                      # The range parameter is part of the contract: without it the
                      # page opens on whatever range each browser last picked.
                      "[BODY] == pat(*signoz.${domain}/dashboard/${dashboardId}*relativeTime=${dashboardRange}*)"
                    ];
                    alert = "ai-meter viewer page broken - the iframe embed lost its dashboard target or its time range. Check: journalctl -u caddy -n 50 and dashboardId/dashboardFile in modules/nixos/services/ai-meter.nix";
                  }
                  {
                    # Drift detector: fails when the provisioned dashboard is
                    # deleted/recreated (SigNoz mints a NEW id on recreation, so
                    # the pinned dashboardId above must be updated).
                    name = "ai-meter dashboard";
                    group = "AI";
                    url = "https://signoz.${domain}/api/v2/dashboards/${dashboardId}";
                    interval = "30m";
                    conditions = [
                      "[STATUS] == 200"
                      "[BODY] == pat(*systemnix-ai-meter*)"
                    ];
                    alert = "ai-meter SigNoz dashboard drifted - the pinned dashboardId no longer resolves (dashboard deleted/recreated). Look up the new id (see dashboardId comment in modules/nixos/services/ai-meter.nix) and update it";
                  }
                ];
              };
            }
            // lib.optionalAttrs cfg.lanApi.enable {
              # The proxy for clients on other LAN hosts. Plain layer: the
              # proxy authenticates every /v1 call by client key itself, and
              # forward-auth is a browser login. LAN-only (vHost.lanOnly): a
              # plain vHost has no gate of its own, and a VPN client must not
              # reach an API door at all. No tile on purpose, this is an
              # endpoint for programs; the viewer entry above is the page.
              ai-meter-api = {
                inherit (cfg) enable;
                subdomain = lanApiSubdomain;
                # The unit behind the door is the proxy's, not a second daemon.
                unit = "ai-meter";
                inherit (cfg) port;
                vHost.layer = "plain";
                vHost.lanOnly = true;
                noDashboardTile = true;
                checks = [
                  {
                    name = "ai-meter LAN API";
                    group = "AI";
                    url = "https://${lanApiSubdomain}.${domain}/health";
                    interval = "60s";
                    conditions = [
                      "[STATUS] == 200"
                      "[RESPONSE_TIME] < 500"
                    ];
                    alert = "ai-meter LAN API unreachable over HTTPS - clients on other LAN hosts (broadwell's crush) cannot call through the proxy. Check: journalctl -u caddy -n 50 and journalctl -u ai-meter -n 50";
                  }
                ];
              };
            };
        })

        # Catalog twin of the LAN API vHost: every surface that describes
        # the service agrees with what the module serves.
        (lib.mkIf cfg.lanApi.enable {
          services.catalog.ai-meter-api = {
            subdomain = lanApiSubdomain;
            inherit (cfg) port;
            description = "AI metering proxy API for clients on other LAN hosts (HTTPS, LAN-only)";
            healthPath = "/health";
          };
        })
      ];
    };
}
