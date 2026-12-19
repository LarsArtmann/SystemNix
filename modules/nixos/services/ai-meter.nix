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

      stateDir = "/var/lib/ai-meter";
      keysDir = "/run/ai-meter-keys";

      # The proxy's own repository (github:LarsArtmann/ai-meter), locked as
      # a flake input: the same store path as `nix build .#ai-meter`.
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
      dashboard = inputs.ai-meter.lib.signoz.dashboard {
        inherit (cfg)
          costs
          counterfactualCosts
          localUpstreams
          embeddingUpstreams
          ;
      };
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
      # a pure function of lib/ports.nix.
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
          base_url = "https://api.z.ai/api/coding/paas/v4";
          api_key = "${config.sops.placeholder.ai-meter-zai-key}";
          # Admission control (the ai-meter repository, internal/meter/admission.go). z.ai names no
          # concurrency number and moves it, so the proxy learns it: at
          # most max_concurrency calls in flight, the rest wait in arrival
          # order, and a "too much at once" 429 is retried by the proxy
          # before the client sees it. The allowance drops by one per such
          # rejection (floor min_concurrency) and grows back after
          # grow_after_seconds without one.
          # Evidence, this host's ledger, 7 days to 2026-11-25 (163,158
          # z.ai calls): 16.9% answered 429. Share rejected by calls
          # already in flight at start: 1 to 4: 1-2%; 5: 3%; 6: 31%;
          # 7-8: 6-8%; 9: 65%; 10: 78%; 11 and more: 82% and up. So 8
          # starts under the cliff, and 2 keeps a probing call alive while
          # the upstream throttles hard.
          # max_wait_seconds: 270 (owner direction 2026-11-26: "like 5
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
            max_concurrency = 8;
            min_concurrency = 2;
            max_wait_seconds = 270;
            max_retries = 6;
            grow_after_seconds = 30;
            retryable_codes = [
              "1302"
              "1305"
            ];
            quota_codes = [
              "1308"
              "1310"
              "1316"
              "1317"
              "1318"
              "1319"
              "1320"
              "1321"
            ];
            quota_reset_utc_offset_hours = 8;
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
          base_url = "https://generativelanguage.googleapis.com";
          api_key = "${config.sops.placeholder.ai-meter-gemini-key}";
          auth_style = "x-goog-api-key";
        }
        {
          # Synthetic (synthetic.new) — OpenAI-compatible, Bearer default.
          # Same base_url the CV openaicompat chat rides direct today
          # (cv.nix 2026-11-02 wiring); the proxy copy meters the CV
          # coaching + tailor surfaces routed here (cv-coaching /
          # cv-tailor clients, 2026-11-11 owner decision: Synthetic is
          # the outbound-drafting provider). syn:large:text deliberately
          # has NO costs entry — no verified synthetic.new pricing exists
          # and invented prices are banned (the zai reference-price
          # doctrine); tokens meter exactly, cost stays $0.
          name = "synthetic";
          base_url = "https://api.synthetic.new/openai/v1";
          api_key = "${config.sops.placeholder.ai-meter-synthetic-key}";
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
          base_url = "http://127.0.0.1:${toString ports.llama-chat}/v1";
          api_key = "unused";
          admission = {
            slot_only = true;
            max_concurrency = llamaChatSlots;
            max_wait_seconds = 330;
          };
        }
      ]
      # Rendered only while the FastFlowLM server exists. Owner directive
      # 2026-12-14: no NPU-backed AI on this host, the iGPU (llama-chat)
      # is the only local brain, so no client can be routed to :52625.
      ++ lib.optional (config.services.fastflowlm.enable or false) {
        name = "fastflowlm";
        base_url = "http://127.0.0.1:${toString ports.fastflowlm}/v1";
        api_key = "unused";
      }
      ++ [
        {
          name = "llama-embeddings";
          base_url = "http://127.0.0.1:${toString ports.llama-embeddings}/v1";
          api_key = "unused";
        }
      ];

      # The upstreams the host named for model-state reads, keyed by the
      # upstream's name. A named OpenAI-compatible upstream gains a
      # background read of its model list; the rendered proxy config is
      # the only place this travels.
      upstreamsRenderedWithModelState = map (
        up:
        up
        // lib.optionalAttrs (cfg.modelState ? ${up.name}) {
          model_state =
            { }
            // lib.optionalAttrs (cfg.modelState.${up.name}.path != null) {
              path = cfg.modelState.${up.name}.path;
            }
            // lib.optionalAttrs (cfg.modelState.${up.name}.intervalSeconds != null) {
              interval_seconds = cfg.modelState.${up.name}.intervalSeconds;
            };
        }
      ) upstreamsRendered;

      proxyConfig = builtins.toJSON (
        {
          listen = "127.0.0.1:${toString cfg.port}";
          metrics_listen = "127.0.0.1:${toString cfg.metricsPort}";
          ledger_path = "${stateDir}/usage.jsonl";
          inject_stream_usage = true;
          # Daemon reads the ai-meter-owned mirror copies (see mintScript) —
          # never the consumer-owned 0400 originals.
          clients = lib.mapAttrsToList (
            name: client:
            {
              inherit name;
              key_file = "${keysDir}/config/${name}";
            }
            # The proxy defaults an absent priority to background.
            // lib.optionalAttrs (client.priority != null) {
              inherit (client) priority;
            }
            // lib.optionalAttrs (client.routing != null) {
              routing.local_first = {
                inherit (client.routing.localFirst) local fallback;
                max_prompt_tokens = client.routing.localFirst.maxPromptTokens;
              };
            }
          ) cfg.clients;
          upstreams = upstreamsRenderedWithModelState;
          costs = lib.mapAttrs (_: cost: {
            inherit (cost) input;
            inherit (cost) output;
            cached_input = cost.cachedInput;
          }) cfg.costs;
          # Span export into SigNoz's native AI observability. The collector's
          # OTLP/HTTP receiver is the registry port (signoz-coverage registers
          # this unit as wiring "config": the runtime collector pages when the
          # spans stop landing).
          otlp_endpoint = "http://127.0.0.1:${toString ports.signoz-otlp-http}";
          deployment_environment = "production";
        }
        // quotaSource
      );

      clientList = lib.mapAttrsToList (name: client: {
        inherit name;
        inherit (client) user envKey persistentKey;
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
      # never diverge.
      mintScript = pkgs.writeShellApplication {
        name = "ai-meter-keys-mint";
        runtimeInputs = [ pkgs.coreutils ];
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
      # Per-upstream extras the host may set on the upstream list above
      # (keyed by name; an unknown name fails the assertions below). Only
      # quota_provider exists today.
      upstreamExtras = cfg.upstreams;

      # The upstream list with every optional field the host set. Each new
      # field is absent at the module's defaults, so the rendered config is
      # byte-identical to the one before these options existed.
      upstreamsRendered = map (
        up:
        up
        // lib.optionalAttrs ((upstreamExtras.${up.name}.quotaProvider or null) != null) {
          quota_provider = upstreamExtras.${up.name}.quotaProvider;
        }
        //
          lib.optionalAttrs
            (up ? admission && (cfg.priorityAgingSeconds != null || cfg.interactiveReserve != null))
            {
              admission =
                up.admission
                // lib.optionalAttrs (cfg.priorityAgingSeconds != null) {
                  priority_aging_seconds = cfg.priorityAgingSeconds;
                }
                // lib.optionalAttrs (cfg.interactiveReserve != null) {
                  interactive_reserve = cfg.interactiveReserve;
                };
            }
      ) upstreams;

      # Off by default: rendered (and so read by the proxy) only when the
      # host enables it.
      quotaSource = lib.optionalAttrs cfg.quotaSource.enable {
        quota_source = {
          inherit (cfg.quotaSource) url;
          poll_seconds = cfg.quotaSource.pollSeconds;
          stale_seconds = cfg.quotaSource.staleSeconds;
        };
      };

      # The upstreams that carry an admission block (zai learns its limit
      # from 429s; llama-chat is slot-only). The proxy's class-queue settings
      # live inside that block, so they apply to exactly these.
      gatedUpstreams = builtins.filter (up: up ? admission) upstreams;
      gatedNames = map (up: up.name) gatedUpstreams;
      # Ported from the ai-meter flake's module (nix/nixos-module.nix):
      # a price is USD per 1M tokens — non-negative by type, so a negative
      # cost row cannot reach the ledger replay.
      price = lib.types.numbers.nonnegative;
      routedClients = map (client: client.routing.localFirst) (
        builtins.filter (client: client.routing != null && client.routing.localFirst != null) (
          lib.attrValues cfg.clients
        )
      );
      upstreamNames = map (up: up.name) upstreams;
      providerUpstreams = builtins.attrNames (
        lib.filterAttrs (_: extra: extra.quotaProvider != null) upstreamExtras
      );

      # The keys the proxy's upstream schema knows (the list above; auth_style
      # and admission are documented in docs/services/ai-meter.md).
      # upstreamsRendered passes every attribute of every provider through
      # into the rendered JSON, so a key outside the allowed set would reach
      # the daemon unchecked, and a missing required key only fails at daemon
      # start; the assertions below refuse both at eval.
      allowedUpstreamKeys = [
        "name"
        "base_url"
        "api_key"
        "auth_style"
        "admission"
      ];
      requiredUpstreamKeys = [
        "name"
        "base_url"
        "api_key"
      ];
      providersWithUnknownKeys = builtins.filter (
        up: builtins.any (key: !builtins.elem key allowedUpstreamKeys) (builtins.attrNames up)
      ) upstreams;
      providersMissingRequiredKeys = builtins.filter (
        up: builtins.any (key: !builtins.hasAttr key up) requiredUpstreamKeys
      ) upstreams;
      duplicateUpstreamNames = builtins.filter (
        name: builtins.length (builtins.filter (other: other == name) upstreamNames) > 1
      ) (lib.unique upstreamNames);

      # The proxy refuses each of these at start; a module assertion refuses
      # them at eval, before the unit is ever built.
      assertions = [
        {
          assertion = builtins.all (client: client.routing == null || client.routing.localFirst != null) (
            lib.attrValues cfg.clients
          );
          message = "services.ai-meter.clients.<name>.routing needs a routing.localFirst block: without one it renders nothing the proxy could route by";
        }
        {
          assertion = builtins.all (
            first:
            builtins.elem first.local upstreamNames
            && builtins.elem first.fallback upstreamNames
            && first.local != first.fallback
          ) routedClients;
          message = "services.ai-meter.clients.<name>.routing.localFirst: local and fallback must name two different configured upstreams; the proxy refuses to start otherwise";
        }
        {
          assertion =
            cfg.interactiveReserve == null
            || builtins.all (
              up: cfg.interactiveReserve >= 0 && cfg.interactiveReserve < up.admission.max_concurrency
            ) gatedUpstreams;
          message = "services.ai-meter.interactiveReserve (${toString cfg.interactiveReserve}) must be between 0 and max_concurrency-1 of every gated upstream (${
            lib.concatMapStringsSep ", " (
              up: "${up.name}: ${toString (up.admission.max_concurrency - 1)}"
            ) gatedUpstreams
          }); the proxy refuses to start otherwise";
        }
        {
          assertion = !cfg.quotaSource.enable || cfg.quotaSource.staleSeconds >= cfg.quotaSource.pollSeconds;
          message = "services.ai-meter.quotaSource.staleSeconds (${toString cfg.quotaSource.staleSeconds}) must be at least pollSeconds (${toString cfg.quotaSource.pollSeconds}); the proxy refuses to start otherwise";
        }
        {
          assertion = cfg.quotaSource.enable || providerUpstreams == [ ];
          message = "services.ai-meter.upstreams.<name>.quotaProvider (${lib.concatStringsSep ", " providerUpstreams}) needs services.ai-meter.quotaSource.enable = true; the proxy refuses to start otherwise";
        }
        {
          assertion = builtins.all (name: builtins.elem name gatedNames) providerUpstreams;
          message = "services.ai-meter.upstreams.<name>.quotaProvider is only allowed on an upstream with an admission block (${lib.concatStringsSep ", " gatedNames}); set on: ${lib.concatStringsSep ", " providerUpstreams}";
        }
        {
          assertion = builtins.all (name: builtins.elem name (map (up: up.name) upstreams)) (
            builtins.attrNames upstreamExtras
          );
          message = "services.ai-meter.upstreams.<name> names an upstream this module does not render; known: ${
            lib.concatStringsSep ", " (map (up: up.name) upstreams)
          }";
        }
        {
          assertion = providersWithUnknownKeys == [ ];
          message = "services.ai-meter upstream list has providers with keys the proxy's schema does not know (${
            lib.concatMapStringsSep ", " (
              up:
              "${up.name or "<unnamed>"}: ${
                lib.concatStringsSep ", " (
                  builtins.filter (key: !builtins.elem key allowedUpstreamKeys) (builtins.attrNames up)
                )
              }"
            ) providersWithUnknownKeys
          }); upstreamsRendered passes every attribute into the rendered JSON, so a typo'd key would reach the daemon unnoticed";
        }
        {
          assertion = providersMissingRequiredKeys == [ ];
          message = "services.ai-meter upstream list has providers missing a required key (${
            lib.concatMapStringsSep ", " (
              up:
              "${up.name or "<unnamed>"}: missing ${
                lib.concatStringsSep ", " (builtins.filter (key: !builtins.hasAttr key up) requiredUpstreamKeys)
              }"
            ) providersMissingRequiredKeys
          }); every upstream needs name, base_url and api_key, and the daemon refuses to start without them";
        }
        {
          assertion = builtins.all (client: client.persistentKey != null || client.user != null) (
            lib.attrValues cfg.clients
          );
          message = "services.ai-meter.clients.<name>: a runtime-minted key needs a user to own it (set user, or persistentKey for a client on another host): ${
            lib.concatStringsSep ", " (
              builtins.attrNames (
                lib.filterAttrs (_: client: client.persistentKey == null && client.user == null) cfg.clients
              )
            )
          }";
        }
        {
          assertion = builtins.all (client: client.envKey == null || client.user != null) (
            lib.attrValues cfg.clients
          );
          message = "services.ai-meter.clients.<name>.envKey writes that user's env file, so it needs user: ${
            lib.concatStringsSep ", " (
              builtins.attrNames (
                lib.filterAttrs (_: client: client.envKey != null && client.user == null) cfg.clients
              )
            )
          }";
        }
        {
          assertion = duplicateUpstreamNames == [ ];
          message = "services.ai-meter upstream list has providers sharing a name (${lib.concatStringsSep ", " duplicateUpstreamNames}); services.ai-meter.upstreams.<name> keys per-upstream settings by that name, so two providers with one name are ambiguous";
        }
      ];
    in
    {
      # Platform-truth catalog entry (ADR-008): unconditional — describes what
      # EXISTS platform-wide. Hosts/VMs importing this module MUST co-import
      # nixosModules.catalog (loud eval failure otherwise).
      imports = [
        {
          services.catalog.ai-meter = {
            subdomain = "ai-meter";
            inherit (cfg) port;
            description = "AI metering proxy for all OpenAI-compatible calls (loopback proxies; ai-meter.<domain> is the static viewer page)";
            healthPath = "/health";
          };
        }
      ];

      options.services.ai-meter = {
        enable = lib.mkEnableOption "ai-meter transparent metering proxy for OpenAI-compatible AI calls";

        package = lib.mkOption {
          type = lib.types.package;
          default = pkg;
          description = "ai-meter package (its own repository, flake input ai-meter).";
        };

        port = lib.mkOption {
          type = lib.types.port;
          default = ports.ai-meter;
          description = "Loopback port for the metering proxy.";
        };

        metricsPort = lib.mkOption {
          type = lib.types.port;
          default = ports.ai-meter-metrics;
          description = "Loopback port for the admin plane (/metrics + /health).";
        };

        clients = lib.mkOption {
          type = lib.types.attrsOf (
            lib.types.submodule {
              options = {
                user = lib.mkOption {
                  type = lib.types.nullOr lib.types.str;
                  default = null;
                  description = ''
                    User owning this client's key file on this host (the
                    consumer process's user). null for a persistent key whose
                    consumer is on another host.
                  '';
                };
                persistentKey = lib.mkOption {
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
                envKey = lib.mkOption {
                  type = lib.types.nullOr lib.types.str;
                  default = null;
                  description = ''
                    When set, an additional KEY=value env file is minted at
                    /run/ai-meter-keys/<name>.env for systemd EnvironmentFile
                    consumption (e.g. "OPENAI_API_KEY"). null mints only the
                    raw key file (crush reads it via $(cat) in the crushrc).
                  '';
                };
                priority = lib.mkOption {
                  type = lib.types.nullOr (
                    lib.types.enum [
                      "interactive"
                      "background"
                    ]
                  );
                  default = null;
                  description = ''
                    The client's class at a crowded gate: "interactive" (a
                    person is waiting: served before background work, may use
                    every slot) or "background". null leaves the field out of
                    the config: the proxy then treats the client as background.
                  '';
                };
                routing = lib.mkOption {
                  type = lib.types.nullOr (
                    lib.types.submodule {
                      options = {
                        localFirst = lib.mkOption {
                          type = lib.types.nullOr (
                            lib.types.submodule {
                              options = {
                                local = lib.mkOption {
                                  type = lib.types.str;
                                  description = ''
                                    The upstream the client's base URL names: its
                                    calls arrive under /v1/<local>/.
                                  '';
                                };
                                fallback = lib.mkOption {
                                  type = lib.types.str;
                                  description = ''
                                    The upstream that serves instead: a call goes
                                    here when the local one has no free slot or
                                    the prompt is over maxPromptTokens.
                                  '';
                                };
                                maxPromptTokens = lib.mkOption {
                                  type = lib.types.ints.positive;
                                  description = ''
                                    The prompt estimate over which a call goes to
                                    the fallback (roughly four characters to a
                                    token).
                                  '';
                                };
                              };
                            }
                          );
                          default = null;
                          description = ''
                            Local-first routing: the client keeps calling
                            /v1/<local>/ and the proxy sends the fallback instead
                            when the prompt is over the limit or the local gate
                            has no free slot.
                          '';
                        };
                      };
                    }
                  );
                  default = null;
                  description = ''
                    The client's call-routing policy. null leaves every call on
                    the upstream its path names.
                  '';
                };
              };
            }
          );
          default = {
            crush.user = primaryUser;
          };
          description = "Consuming apps. Each gets a proxy key keyed to its name for attribution: minted per boot, or persistent for a client on another host.";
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

        priorityAgingSeconds = lib.mkOption {
          type = lib.types.nullOr lib.types.ints.unsigned;
          default = null;
          description = ''
            How long a background call may wait at a gated upstream (one with
            an admission block) before it is served ahead of interactive
            calls, so a steady stream of interactive work cannot starve it.
            null leaves the field out of the config: the proxy then uses 60.
          '';
        };

        interactiveReserve = lib.mkOption {
          type = lib.types.nullOr lib.types.ints.unsigned;
          default = null;
          description = ''
            How many slots of each gated upstream's max_concurrency
            background calls may not take, keeping room for interactive
            work. null leaves the field out of the config: the proxy then
            uses 0 (off). Must be below max_concurrency (asserted).
          '';
        };

        quotaSource = lib.mkOption {
          type = lib.types.submodule {
            options = {
              enable = lib.mkEnableOption "reading provider quota windows from quotaboard";

              url = lib.mkOption {
                type = lib.types.strMatching "^https?://.+$";
                default = "http://127.0.0.1:${toString ports.quotaboard}";
                description = ''
                  quotaboard's JSON API (http or https). The default is this
                  host's quotaboard listener.
                '';
              };

              pollSeconds = lib.mkOption {
                type = lib.types.ints.positive;
                default = 30;
                description = "How often the proxy polls quotaboard.";
              };

              staleSeconds = lib.mkOption {
                type = lib.types.ints.positive;
                default = 300;
                description = ''
                  How old a poll result may be before the proxy stops
                  trusting it. Must be at least pollSeconds (asserted).
                '';
              };
            };
          };
          default = { };
          description = ''
            Provider quota windows from quotaboard. Off by default: nothing
            is rendered into the proxy config unless enabled.
          '';
        };

        upstreams = lib.mkOption {
          type = lib.types.attrsOf (
            lib.types.submodule {
              options = {
                quotaProvider = lib.mkOption {
                  type = lib.types.nullOr lib.types.str;
                  default = null;
                  description = ''
                    The provider id quotaboard tracks for this upstream.
                    Needs quotaSource.enable and an upstream with an admission
                    block (both asserted). null renders nothing.
                  '';
                };
              };
            }
          );
          default = { };
          description = ''
            Per-upstream settings on top of the upstream list the module
            renders, keyed by upstream name (e.g. upstreams.zai.quotaProvider).
            An unknown name fails evaluation (asserted).
          '';
        };

        costs = lib.mkOption {
          type = lib.types.attrsOf (
            lib.types.submodule {
              options = {
                input = lib.mkOption {
                  type = price;
                  default = 0.0;
                  description = "USD per 1M prompt tokens.";
                };
                output = lib.mkOption {
                  type = price;
                  default = 0.0;
                  description = "USD per 1M completion tokens.";
                };
                cachedInput = lib.mkOption {
                  type = price;
                  default = 0.0;
                  description = "USD per 1M cached prompt tokens (subset of prompt).";
                };
              };
            }
          );
          default = {
            # PAYG reference prices (docs.z.ai/guides/overview/pricing;
            # glm-5.3 and glm-5.3-flash verified 2026-10-17, glm-5.4
            # 2026-12-03). NOTE: all three models are covered by the GLM
            # Coding Plan (Max Yearly), which bills credits, not tokens:
            # real marginal spend is $0. These entries are deliberate
            # REFERENCE costs (what the traffic would cost pay-as-you-go),
            # chosen by the owner 2026-10-17 for visibility; spend panels
            # therefore overstate real subscription spend by design.
            # glm-5.3-flash mirrors the crush-config model record (the
            # pricing block of the generated crush.json). Extend per model
            # as consumers adopt them; unknown models meter tokens exactly
            # and cost $0.
            # A row that lands after its model was first used IS the
            # backfill (glm-5.4: in use from 2026-11-24, same price row
            # as glm-5.3, published by z.ai by 2026-12-03): the ledger
            # stores tokens only and ai-meter replays it at the current
            # table on every start, so the restart that ships the row
            # prices every earlier call of that model, and the dashboard's
            # spend-rate queries (derived from this table) redraw their
            # whole history. Invented prices are banned: a model without
            # a published price gets no row.
            "glm-5.3" = {
              input = 1.4;
              output = 4.4;
              cachedInput = 0.26;
            };
            "glm-5.3-flash" = {
              input = 0.15;
              output = 0.5;
              cachedInput = 0.03;
            };
            "glm-5.4" = {
              input = 1.4;
              output = 4.4;
              cachedInput = 0.26;
            };
          };
          description = "Per-model cost table (USD per 1M tokens), applied to the WHOLE ledger at every start: adding or changing a row restates all earlier usage. Tokens are always exact; cost only for known models.";
        };

        counterfactualCosts = lib.mkOption {
          type =
            lib.types.attrsOf (lib.types.submodule {
              options = {
                input = lib.mkOption {
                  type = price;
                  description = "USD per 1M prompt tokens at the hosted twin.";
                };
                output = lib.mkOption {
                  type = price;
                  description = "USD per 1M completion tokens at the hosted twin.";
                };
                cachedInput = lib.mkOption {
                  type = price;
                  description = "USD per 1M cached prompt tokens at the hosted twin.";
                };
              };
            });
          default = { };
          description = "What each LOCAL model would cost at the hosted model it replaces (USD per 1M tokens), for the dashboard's Saved By Staying Local panel. A second table on purpose: a row in costs would make a model that runs on this machine report spend.";
        };

        localUpstreams = lib.mkOption {
          type = lib.types.listOf lib.types.str;
          default = [ ];
          description = "Upstream names LOCAL to this host, for the dashboard's offload panels (Local Share, Local Calls / min, Hosted Calls / min).";
        };

        embeddingUpstreams = lib.mkOption {
          type = lib.types.listOf lib.types.str;
          default = [ ];
          description = "Upstream names that serve embeddings; the dashboard keeps them out of its speed panels because their answers carry prompt tokens and no completions.";
        };

        modelState = lib.mkOption {
          type =
            lib.types.attrsOf (lib.types.submodule {
              options = {
                path = lib.mkOption {
                  type = lib.types.nullOr lib.types.str;
                  default = null;
                  description = "Model-list path on the upstream's baseUrl; null uses the proxy's /v1/models default.";
                };
                intervalSeconds = lib.mkOption {
                  type = lib.types.nullOr lib.types.int;
                  default = null;
                  description = "Seconds between model-list reads; null uses the proxy's 30 s default.";
                };
              };
            });
          default = { };
          description = "Reads of an upstream's model list in the background, keyed by upstream name, so the dashboard can warn that the next call pays a cold model load. Never on the call path.";
        };

        configFile = lib.mkOption {
          type = lib.types.path;
          readOnly = true;
          description = "Rendered proxy config (sops template; placeholders decrypted at activation).";
        };

        dashboard = lib.mkOption {
          type = lib.types.path;
          internal = true;
          default = dashboard;
          description = "Rendered SigNoz dashboard: the ai-meter.json template with its spend-rate queries derived from costs.";
        };
      };

      # The assertions hold whenever the service is enabled, whatever else
      # the host sets.
      config = lib.mkMerge [
        { inherit assertions; }
        (lib.mkIf cfg.enable {
          services.ai-meter.configFile = config.sops.templates."ai-meter-config".path;

          users.users.ai-meter = {
            isSystemUser = true;
            group = "ai-meter";
            home = stateDir;
            description = "ai-meter metering proxy";
          };
          users.groups.ai-meter = { };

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
            content = proxyConfig;
          };

          # --- Runtime client-key mint -----------------------------------------
          systemd.services.ai-meter-keys = {
            description = "ai-meter - runtime client key mint";
            wantedBy = [ "multi-user.target" ];
            before = [ "ai-meter.service" ];
            inherit onFailure;
            startLimitBurst = 5;
            startLimitIntervalSec = 300;
            serviceConfig = lib.mkMerge [
              {
                Type = "oneshot";
                RemainAfterExit = true;
                ExecStart = lib.getExe mintScript;
                RuntimeDirectory = "ai-meter-keys";
                RuntimeDirectoryMode = "0711";
                # Re-runs (deploy convergence) must not wipe consumer keys:
                # the dir lives for the boot, not the unit activation.
                RuntimeDirectoryPreserve = true;
                # The mint chowns keys to consumer users and to ai-meter, and
                # chmods files it no longer owns (install runs chown BEFORE
                # chmod; consumer loop runs chmod after chown) — impossible
                # under harden's empty default bounding set. A chown-to-ROOT
                # target is a kernel no-op that hides this (the first VM run
                # passed mint with a root client; the prod-shape clients would
                # have failed). Exactly a provisioner's three caps:
                #   CAP_CHOWN        - hand keys to consumer users / ai-meter
                #   CAP_DAC_OVERRIDE - re-open 0400 mirrors on converging re-runs
                #   CAP_FOWNER       - chmod files already chowned away
                CapabilityBoundingSet = [
                  "CAP_CHOWN"
                  "CAP_DAC_OVERRIDE"
                  "CAP_FOWNER"
                ];
              }
              (harden { ProtectSystem = "strict"; })
              (serviceOneshotDefaults { })
            ];
          };

          # --- Daemon ------------------------------------------------------------
          systemd.services.ai-meter = {
            description = "ai-meter - metering proxy for OpenAI-compatible AI calls";
            after = [
              "network-online.target"
              "ai-meter-keys.service"
            ];
            wants = [ "network-online.target" ];
            requires = [ "ai-meter-keys.service" ];
            wantedBy = [ "multi-user.target" ];
            inherit onFailure;
            startLimitBurst = 5;
            startLimitIntervalSec = 300;
            serviceConfig = lib.mkMerge [
              {
                User = "ai-meter";
                Group = "ai-meter";
                StateDirectory = "ai-meter";
                StateDirectoryMode = "0700";
                ExecStart = "${lib.getExe cfg.package} ${
                  lib.escapeShellArgs [
                    "-config"
                    cfg.configFile
                  ]
                }";
                RestartSec = "3s";
              }
              (harden { MemoryMax = "256M"; })
              (serviceDefaults { })
            ];
          };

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
