# VM test for the ai-meter service module (modules/nixos/services/ai-meter.nix).
#
# The full metering behavior (streaming usage capture, injection, cost math,
# ledger) is covered by the Go test suite (buildflow -s test-race) against a
# fake upstream — duplicating that in a VM buys nothing. This test verifies
# what only the assembled SYSTEM can prove:
#   1. The ai-meter-keys oneshot mints a per-client key with the right
#      owner (root) and mode (0400) in /run/ai-meter-keys, PLUS the
#      ai-meter-owned daemon mirror (config/<name>, 0400) the proxy
#      actually authenticates against.
#   2. The daemon boots against a store-rendered config at the sops
#      template path (mock-sops path-override pattern) and binds both
#      loopback ports.
#   3. Auth is enforced on the proxy port (401 without key), unknown
#      upstreams 404, and a BAD upstream key yields 502 with the request
#      still RECORDED (metering must never break the call).
#   4. The admin plane exposes the ai_meter_* Prometheus families.
#   5. The HARDENED unit can post its span export to the collector's OTLP
#      port: the recorded call arrives at the fake endpoint as a GenAI span
#      (the wire contract itself is covered by traces_test.go; this proves
#      the sandbox, the rendered otlp_endpoint and the async worker).
#   6. Cost survives a restart inside the HARDENED unit: the cost counter is
#      replayed from the ledger at every start, and nothing else is.
#   7. A price row that lands after a call was made restates that call: the
#      same binary, user and ledger with only the price table changed.
#   8. The module's own renderer: every optional proxy field it can set
#      (client priority, priority_aging_seconds, interactive_reserve,
#      quota_source, quota_provider) is absent at the defaults — the
#      default render is pinned byte for byte — and lands exactly where the
#      proxy reads it once set, with nothing else moving. The real binary
#      then boots on the part of that render the locked proxy knows.
#   9. Clients and the LAN API door (2026-12-13): at the defaults none of it
#      exists and `lanApi.enable` alone changes nothing in the proxy's
#      config. A client on ANOTHER host renders like a local one and gets its
#      key from a sops secret both hosts render, copied into the mirror only
#      (no consumer copy without a user), and that key authenticates. A
#      LOCAL client that asks for an env file gets it: the first cut of the
#      persistent-key mint dropped every env file for local clients (an
#      `else` branch swallows the `+` after it), so the file is the fact.
#      The registry and catalog entries of the door are pinned by shape.
#  10. The price table is the catalog's (2026-12-21): one row per model of
#      every catwalk snapshot the crush-config input commits for an
#      upstream of the default list, each priced as its record, and no
#      other row. Every hosted upstream of that list is ridden by a crush
#      provider (crushRoutes): the proxy meters only what is sent through
#      it.
{
  pkgs,
  inputs,
  ...
}:
let
  inherit (import ../lib/default.nix pkgs.lib) ports;
  inherit (pkgs) lib;

  # The derivation the unit runs (the ai-meter flake input's package), so
  # the restatement leg starts the real binary by hand.
  aiMeterExe = pkgs.lib.getExe inputs.ai-meter.packages.${pkgs.stdenv.hostPlatform.system}.ai-meter;
  aiMeterFlakeOutput = import ../modules/nixos/services/ai-meter.nix { inherit inputs; };
  aiMeterModule = aiMeterFlakeOutput.flake.nixosModules.ai-meter;

  catalogModule = (import ../modules/nixos/services/catalog.nix { }).flake.nixosModules.catalog;
  integrationModule =
    (import ../modules/nixos/services/integration.nix { }).flake.nixosModules.integration;

  # Fake OpenAI-compatible upstream: answers every chat completion with the
  # usage block of one 100/20/50-token call, which prices at 0.00037 USD.
  fakeUpstream = pkgs.writeText "fake-upstream.py" ''
    import http.server

    class Handler(http.server.BaseHTTPRequestHandler):
        def do_POST(self):
            self.rfile.read(int(self.headers.get("Content-Length", "0")))
            body = b'{"choices":[],"usage":{"prompt_tokens":100,"completion_tokens":50,"total_tokens":150,"prompt_tokens_details":{"cached_tokens":20}}}'
            self.send_response(200)
            self.send_header("Content-Type", "application/json")
            self.send_header("Content-Length", str(len(body)))
            self.end_headers()
            self.wfile.write(body)

        def log_message(self, *args):
            pass

    http.server.ThreadingHTTPServer(("127.0.0.1", ${toString ports.llama-chat}), Handler).serve_forever()
  '';

  # Fake OTLP/HTTP endpoint: answers every export and appends its body to
  # /tmp/otlp-spans.jsonl, so the test can read the span the proxy sent.
  otlpSink = pkgs.writeText "otlp-sink.py" ''
    import http.server

    class Handler(http.server.BaseHTTPRequestHandler):
        def do_POST(self):
            body = self.rfile.read(int(self.headers.get("Content-Length", "0")))
            with open("/tmp/otlp-spans.jsonl", "a") as sink:
                sink.write(body.decode() + "\n")
            self.send_response(200)
            self.send_header("Content-Type", "application/json")
            self.end_headers()
            self.wfile.write(b'{"partialSuccess":{}}')

        def log_message(self, *args):
            pass

    http.server.ThreadingHTTPServer(("127.0.0.1", 4318), Handler).serve_forever()
  '';

  # A client on ANOTHER host (broadwell's crush on evo-x2): its key is a
  # sops secret both hosts render. The content is a fixture; nothing here
  # decrypts it. The VM reads it from its own file (mock-sops cannot
  # decrypt), see the node below.
  farawayKeyFile = pkgs.writeText "ai-meter-faraway.yaml" ''
    sops:
      age:
        - recipient: age1ffffffffffffffffffffffffffffffffffffffffffffffffffffffffffff
          enc: |
            LS0tCg==
      mac: ENC[AES256_GCM,data:x]
    client_key: ENC[AES256_GCM,data:y]
  '';

  # Same shape the sops template renders; keys are fake (the VM never talks
  # to a real upstream: the "dead" upstream points at a closed port, and the
  # fake one stands in for a local model server, on llama-chat's registered
  # port). The price table is the only difference between the config the
  # unit deploys with and the one the restatement leg starts by hand.
  mkVmConfig =
    costs:
    pkgs.writeText "ai-meter-config.json" (
      builtins.toJSON {
        listen = "127.0.0.1:8107";
        metrics_listen = "127.0.0.1:8108";
        ledger_path = "/var/lib/ai-meter/usage.jsonl";
        inject_stream_usage = true;
        clients = [
          {
            name = "vmtest";
            key_file = "/run/ai-meter-keys/config/vmtest";
          }
          {
            name = "faraway";
            key_file = "/run/ai-meter-keys/config/faraway";
          }
        ];
        upstreams = [
          {
            name = "dead";
            base_url = "http://127.0.0.1:9";
            api_key = "unused";
          }
          {
            name = "fake";
            base_url = "http://127.0.0.1:${toString ports.llama-chat}";
            api_key = "unused";
          }
        ];
        inherit costs;
        otlp_endpoint = "http://127.0.0.1:4318";
        deployment_environment = "vmtest";
      }
    );
  vmConfig = mkVmConfig { };
  vmPricedConfig = mkVmConfig {
    m = {
      input = 2;
      output = 4;
      cached_input = 0.5;
    };
  };

  # The key of the client on another host, as its host's sops would render
  # it: any non-empty string. Written into the VM's stand-in for the secret.
  farawayTestKey = "faraway-test-key-0123456789abcdef0123456789";

  # --- The module's own renderer -------------------------------------------
  # proxyConfig is not an option; the content of the sops template is the
  # one place the rendered JSON shows up. Evaluated in isolation with the
  # same stubs the VM node below uses (mock-sops placeholders, catalog
  # module). The module's own assertions are NOT checked here: they fire in
  # the VM node's system build, which is what the negative legs
  # (scripts/negative-test-lints.sh, group aimeter) build.
  renderConfigAt =
    llamaChatSlots: settings:
    (pkgs.nixos {
      imports = [
        aiMeterModule
        catalogModule
        # The ai-meter module's registry entry is guarded on the option's
        # existence; without this module the guard emits an EMPTY mkIf'd
        # definition and the eval rejects it ("option does not exist").
        integrationModule
        ../tests/mock-sops.nix
        (
          { lib, config, ... }:
          {
            config.sops.placeholder = lib.mapAttrs (_: _: "") config.sops.secrets;
            options.sops.placeholder = lib.mkOption {
              type = lib.types.attrsOf lib.types.str;
              default = { };
            };
            # SystemNix's option — stock NixOS does not carry it, and the
            # ai-meter module reads it for its service-user default.
            options.users.primaryUser = lib.mkOption { type = lib.types.str; };
            # services.llama-chat's slot count: the module derives the
            # llama-chat gate's max_concurrency from it when the option
            # exists. The stub stands in for the brain's module (a VM has no
            # llama-chat) and sits above the host-wide interactiveReserve = 2
            # so that assertion stays satisfiable beside the gate; the
            # coupling leg re-renders it at 2.
            options.services.llama-chat.slots = lib.mkOption {
              type = lib.types.ints.positive;
              default = llamaChatSlots;
            };
          }
        )
        {
          users.primaryUser = "root";
          # Deep merge, not `//`: a setting under clients.<name> must not
          # replace the whole clients set and drop vmtest's user (found
          # 2026-12-13, when the first setting under a second client came).
          services.ai-meter = lib.recursiveUpdate {
            enable = true;
            clients.vmtest.user = "root";
          } settings;
        }
      ];
    }).config;
  renderConfig = renderConfigAt 4;
  renderModule = settings: (renderConfig settings).sops.templates."ai-meter-config".content;

  defaultRender = renderModule { };
  defaultConfig = builtins.fromJSON defaultRender;
  defaultMachine = renderConfig { };

  # The LAN API door, on, with one client on another host (no user here).
  lanConfig = renderConfig {
    lanApi.enable = true;
    clients.faraway.persistentKey = {
      sopsFile = farawayKeyFile;
      key = "client_key";
    };
    clients.faraway.priority = "interactive";
  };
  lanParsed = builtins.fromJSON lanConfig.sops.templates."ai-meter-config".content;
  lanEntry = lanConfig.services.integration.ai-meter-api;
  lanSecret = lanConfig.sops.secrets.ai-meter-client-faraway-key;
  faraway = lib.findFirst (client: client.name == "faraway") null lanParsed.clients;
  # The LAN render with the new client lifted back out, serialized the way
  # the module serializes: must equal the default render byte for byte.
  lanWithoutFaraway = builtins.toJSON (
    lanParsed
    // {
      clients = lib.filter (client: client.name != "faraway") lanParsed.clients;
    }
  );

  # Every optional field the module can set, at values that differ from the
  # proxy's own defaults so a dropped field cannot pass as a default. The VM
  # node sets the same options, so the module's assertions hold them too.
  newOptions = {
    clients.vmtest.priority = "interactive";
    priorityAgingSeconds = 45;
    interactiveReserve = 2;
    quotaSource = {
      enable = true;
      pollSeconds = 20;
      staleSeconds = 400;
    };
    upstreamExtras.zai.quotaProvider = "zai";
  };
  fullConfig = builtins.fromJSON (renderModule newOptions);
  upstreamByName = builtins.listToAttrs (
    map (up: {
      inherit (up) name;
      value = up;
    }) fullConfig.upstreams
  );

  # The full render with the new fields lifted back out, serialized the way
  # the module serializes: must equal the default render byte for byte.
  strippedRender = builtins.toJSON (
    removeAttrs fullConfig [ "quota_source" ]
    // {
      clients = map (client: removeAttrs client [ "priority" ]) fullConfig.clients;
      upstreams = map (
        up:
        removeAttrs up [ "quota_provider" ]
        // lib.optionalAttrs (up ? admission) {
          admission = removeAttrs up.admission [
            "priority_aging_seconds"
            "interactive_reserve"
          ];
        }
      ) fullConfig.upstreams;
    }
  );

  # The default render with the catalog's price rows lifted out. The pin is
  # a sha256 of THAT text, evaluated through the same renderModule with the
  # same stubs. It started 2026-11-28 as the sha256 of the whole default
  # render (2a4fd586…, still reproduced at 0c76dba83), moved on 2026-12-03
  # for the glm-5.4 price row (280ec90d7) and on 2026-12-14 when the
  # fastflowlm upstream left the defaults (owner directive: no FastFlowLM
  # AI, iGPU only; it renders only while services.fastflowlm.enable is
  # true), to de738f92… . On 2026-12-21 the price table became the
  # catalog's (one row per model of the catwalk snapshots in the
  # crush-config input), so the pin stopped covering `costs`: a price that
  # moves in the catalog must not fail a byte pin of this module's own
  # render, and the table has its own check below (expectedCosts). The
  # pinned value is the de738f92… render with its three then-hand-typed
  # rows lifted out, computed with the same stubs on the revision before.
  # Any intended change to the other rendered defaults (an upstream, a
  # client field) updates it: compute the new hash with the same stubs,
  # after confirming the old one on the previous revision. An unintended
  # change is meant to fail here, before the VM boots. REPAIRED 2026-12-13:
  # the forcing at testScript below (`map (_: "")`) never evaluated these
  # elements from 2026-12-03 on, so no check failed; testScript forces the
  # list with deepSeq now, and every check was green on the day of the
  # repair.
  defaultRenderWithoutCosts = builtins.toJSON (defaultConfig // { costs = { }; });
  defaultRenderHash = "c2858a3750e852570ccdc0678b1a4fb80f2523f54edf8a4046360af7caba17a6";

  # The price table is the catalog's, restated here from the snapshot files
  # alone: every upstream of the default render that has a catwalk snapshot
  # under the crush-config input's modules/home-manager/catwalk/ is priced
  # whole, one row per model of the snapshot, each priced as its record.
  # The equality below fails on a dropped row, an extra one or a misread
  # record. It cannot fail on a catalog that vanished (both sides would be
  # empty), which is what the two named snapshots below are for.
  catwalkSnapshotDir = "${inputs.crush-config}/modules/home-manager/catwalk";
  catalogPrice =
    pricing:
    let
      price = if pricing == null then { } else pricing;
    in
    {
      input = price.input or 0;
      output = price.output or 0;
      cached_input = price.cache_hit or 0;
    };
  expectedCosts = lib.foldl' (
    rows: up:
    rows
    // lib.optionalAttrs (builtins.pathExists "${catwalkSnapshotDir}/${up.name}.json") (
      builtins.listToAttrs (
        map (model: {
          name = model.id;
          value = catalogPrice model.pricing;
        }) (builtins.fromJSON (builtins.readFile "${catwalkSnapshotDir}/${up.name}.json")).models
      )
    )
  ) { } defaultConfig.upstreams;

  renderChecks = map (a: if a.assertion then null else throw "ai-meter module render: ${a.message}") [
    {
      assertion = strippedRender == defaultRender;
      message = "the new fields must be the only difference between the default and the full render";
    }
    {
      assertion = builtins.hashString "sha256" defaultRenderWithoutCosts == defaultRenderHash;
      message = "the default render without its price rows is no longer byte-identical to the pinned one (sha256 ${builtins.hashString "sha256" defaultRenderWithoutCosts}, pinned ${defaultRenderHash})";
    }
    {
      assertion = builtins.all (provider: builtins.pathExists "${catwalkSnapshotDir}/${provider}.json") [
        "zai"
        "synthetic"
      ];
      message = "the crush-config input must carry a catwalk snapshot for zai and synthetic (modules/home-manager/catwalk/<provider>.json): the price table follows them, and an empty catalog prices every model at $0";
    }
    {
      assertion = defaultConfig.costs == expectedCosts;
      message = "the default price table must be one row per model of every upstream's catwalk snapshot in the crush-config input, each priced as its record (pricing.input, pricing.output, pricing.cache_hit as cached_input)";
    }
    {
      # The catalog's prices are definitions weaker than a host's, field by
      # field: one host price replaces the catalog's price of that model and
      # field alone. Around the whole table, the module system's default
      # made one host row drop every other row (2026-12-22).
      assertion =
        let
          asJson = settings: builtins.toJSON (builtins.fromJSON (renderModule settings)).costs;
          withPrice = asJson { costs.${"glm-5.4"}.input = 9; };
          wantPrice = builtins.toJSON (
            expectedCosts
            // {
              ${"glm-5.4"} = expectedCosts.${"glm-5.4"} // {
                input = 9;
              };
            }
          );
          withRow = asJson {
            costs.${"a-hand-model"} = {
              input = 1;
              output = 2;
            };
          };
          wantRow = builtins.toJSON (
            expectedCosts
            // {
              ${"a-hand-model"} = {
                input = 1;
                output = 2;
                cached_input = 0.0;
              };
            }
          );
        in
        withPrice == wantPrice && withRow == wantRow;
      message = "a host price must replace the catalog's price of that model and field alone and keep every other row and price (services.ai-meter.costs.<model>.<field>): one host row must not drop the catalog's table";
    }
    {
      assertion =
        defaultMachine.services.ai-meter.crushRoutes == {
          zai = "zai";
          gemini = "gemini";
          synthetic = "synthetic";
        }
        && defaultMachine.services.ai-meter.unroutedUpstreams == [ ];
      message = "crushRoutes must carry one route for every hosted upstream of the default list (zai, gemini, synthetic) and no unrouted one: a provider without a route stays on its direct URL in crush, outside the ledger";
    }
    {
      assertion =
        !lib.hasInfix "quota_source" defaultRender && !lib.hasInfix "quota_provider" defaultRender;
      message = "the default render must carry no quota_source and no quota_provider";
    }
    {
      assertion = builtins.all (
        up:
        !(up ? quota_provider)
        && (
          !(up ? admission)
          || (!(up.admission ? priority_aging_seconds) && !(up.admission ? interactive_reserve))
        )
      ) defaultConfig.upstreams;
      message = "no default upstream may carry quota_provider, priority_aging_seconds or interactive_reserve";
    }
    {
      assertion = builtins.all (client: !(client ? priority)) defaultConfig.clients;
      message = "no default client may carry a priority";
    }
    {
      assertion =
        defaultConfig.clients == [
          {
            name = "vmtest";
            key_file = "/run/ai-meter-keys/config/vmtest";
          }
        ];
      message = "the default client entry must be exactly name and key_file";
    }
    {
      assertion =
        fullConfig.clients == [
          {
            name = "vmtest";
            key_file = "/run/ai-meter-keys/config/vmtest";
            priority = "interactive";
          }
        ];
      message = "a client with priority set must render it third, after name and key_file";
    }
    {
      assertion = upstreamByName.zai.quota_provider == "zai";
      message = "upstreams.zai.quotaProvider must render as quota_provider on the zai upstream";
    }
    {
      assertion =
        upstreamByName.zai.admission.priority_aging_seconds == 45
        && upstreamByName.zai.admission.interactive_reserve == 2
        && upstreamByName.zai.admission.max_concurrency == 8
        && upstreamByName.zai.admission.quota_reset_utc_offset_hours == 8;
      message = "priorityAgingSeconds and interactiveReserve must land inside the zai admission block beside its existing keys";
    }
    {
      # The default render (no host extras) is the gate's own shape; the
      # class-queue settings the host sets land on every gated upstream,
      # this one included, which is why the server's slot count has to stay
      # above any interactiveReserve.
      assertion =
        let
          gate = lib.findFirst (up: up.name == "llama-chat") null defaultConfig.upstreams;
        in
        gate.admission == {
          slot_only = true;
          max_concurrency = 4;
          max_wait_seconds = 330;
        };
      message = "llama-chat must carry a slot-only gate of slots x 1 and the 330s cold-load budget, with no rejection code";
    }
    {
      assertion =
        upstreamByName.llama-chat.admission.interactive_reserve == 2
        && upstreamByName.llama-chat.admission.priority_aging_seconds == 45;
      message = "interactiveReserve and priorityAgingSeconds must reach the llama-chat gate too (they are host-wide class settings)";
    }
    {
      assertion =
        lib.sort builtins.lessThan (
          map (up: up.name) (builtins.filter (up: up ? admission) defaultConfig.upstreams)
        ) == [
          "llama-chat"
          "zai"
        ];
      message = "only zai (learned allowance) and llama-chat (slot-only) may carry an admission block by default";
    }
    {
      # The gate follows services.llama-chat.slots (the server's own
      # --parallel): a higher gate would only move the queue into the server.
      assertion =
        let
          gate =
            lib.findFirst (up: up.name == "llama-chat") null
              (builtins.fromJSON (renderConfigAt 2 { }).sops.templates."ai-meter-config".content).upstreams;
        in
        gate != null && gate.admission.max_concurrency == 2;
      message = "the llama-chat gate must follow services.llama-chat.slots (a slots flip cannot leave it behind)";
    }
    {
      assertion =
        !builtins.any (name: upstreamByName.${name} ? quota_provider) (
          builtins.attrNames (removeAttrs upstreamByName [ "zai" ])
        );
      message = "no other upstream may carry a quota_provider";
    }
    {
      assertion =
        fullConfig.quota_source == {
          url = "http://127.0.0.1:8791";
          poll_seconds = 20;
          stale_seconds = 400;
        };
      message = "quota_source must render url (the quotaboard default), poll_seconds and stale_seconds";
    }
    {
      assertion =
        !(defaultMachine.services.integration ? ai-meter-api)
        && !(defaultMachine.services.catalog ? ai-meter-api)
        &&
          lib.sort builtins.lessThan (builtins.attrNames defaultMachine.sops.secrets) == [
            "ai-meter-gemini-key"
            "ai-meter-synthetic-key"
            "ai-meter-zai-key"
          ];
      message = "at the defaults there is no LAN API entry, no catalog entry for it and no persistent client secret";
    }
    {
      assertion = renderModule { lanApi.enable = true; } == defaultRender;
      message = "the LAN API door is a Caddy and registry fan-out: it must not change the proxy's own config";
    }
    {
      assertion =
        faraway == {
          name = "faraway";
          key_file = "/run/ai-meter-keys/config/faraway";
          priority = "interactive";
        };
      message = "a client on another host must render like a local one: the mirror's key file, then its priority";
    }
    {
      assertion = lanWithoutFaraway == defaultRender;
      message = "the new client must be the only difference between the default and the LAN render";
    }
    {
      assertion =
        lanSecret.sopsFile == farawayKeyFile
        && lanSecret.key == "client_key"
        && lanSecret.owner == "ai-meter"
        && lanSecret.group == "ai-meter"
        && lanSecret.mode == "0400";
      message = "a persistent client key must be one sops secret, ai-meter-owned and 0400";
    }
    {
      assertion =
        lanEntry.subdomain == "ai-meter-api"
        && lanEntry.unit == "ai-meter"
        && lanEntry.port == 8107
        && lanEntry.vHost.layer == "plain"
        && lanEntry.vHost.lanOnly
        && lanEntry.noDashboardTile
        && lanEntry.homepage == null
        && !lanEntry.monitored
        && lanEntry.oidc == null
        && map (check: check.url) lanEntry.checks == [ "https://ai-meter-api.home.lan/health" ];
      message = "the LAN API entry must be a plain, LAN-only, tile-less door to the proxy with one HTTPS health check";
    }
    {
      assertion =
        lanConfig.services.catalog.ai-meter-api.subdomain == "ai-meter-api"
        && lanConfig.services.catalog.ai-meter-api.port == 8107
        && lanConfig.services.catalog.ai-meter-api.healthPath == "/health";
      message = "the catalog entry of the LAN API door must agree with the registry entry";
    }
  ];

  # The full render minus the quota pair (quota_source and quota_provider),
  # the one part of it the VM has no counterpart for (no quotaboard listens
  # there). The real binary boots on this in the VM. The two keys leave
  # together: a quota provider without its source is a config the proxy
  # refuses at start ("needs quota_source"). On 2026-12-21 the per-upstream
  # overlay was renamed from `upstreams` to `upstreamExtras` and this list
  # kept the old name, so the render carried the provider alone and the
  # subtest below waited 900 s for a unit that had exited at once.
  bootableConfig = pkgs.writeText "ai-meter-module-config.json" (
    renderModule (
      removeAttrs newOptions [
        "quotaSource"
        "upstreamExtras"
      ]
    )
  );
in
{
  name = "ai-meter";

  nodes.machine =
    { lib, ... }:
    {
      imports = [
        aiMeterModule
        catalogModule
        integrationModule
        ../tests/mock-sops.nix
        # mock-sops declares no sops.placeholder (the real module does) —
        # mirror its contract loosely: every declared secret has a
        # placeholder string (empty here; the VM overrides the template
        # path, so only eval-ability matters).
        (
          {
            config,
            lib,
            ...
          }:
          {
            options.sops.placeholder = lib.mkOption {
              type = lib.types.attrsOf lib.types.str;
              default = { };
            };
            config.sops.placeholder = lib.mapAttrs (_: _: "") config.sops.secrets;
            # The brain's slot option, as the render stubs declare it: the
            # ai-meter module derives the llama-chat gate's slot count from
            # it, and this node sets interactiveReserve = 2 (which must stay
            # below every gated upstream's max_concurrency).
            options.services.llama-chat.slots = lib.mkOption {
              type = lib.types.ints.positive;
              default = 4;
            };
          }
        )
      ];

      services.ai-meter =
        lib.recursiveUpdate
          {
            enable = true;
            clients.vmtest.user = "root";
            # An env file beside the raw key (item 9 in the header).
            clients.vmtest.envKey = "VMTEST_API_KEY";
            # Non-root consumer: exercises the CAP_CHOWN chown path the prod
            # clients (lars, paperless-gpt, inboxclean) actually take — a
            # chown-to-ROOT target is a kernel no-op that would mask a
            # missing capability (exactly how the first mint draft slipped).
            clients.vmtest2.user = "nobody";
            # A client on ANOTHER host: no user here, its key is a sops
            # secret. The LAN API door is on, so the node carries its
            # registry entry too.
            clients.faraway.persistentKey = {
              sopsFile = farawayKeyFile;
              key = "client_key";
            };
            lanApi.enable = true;
          }
          # Deep merge, not `//`: newOptions carries clients.vmtest.priority,
          # and a shallow union replaces the whole clients attrset and drops
          # .user (the serviceConfig = X // Y audit class).
          newOptions;

      # Point the template at the store-rendered config (mock-sops cannot
      # decrypt anything; the module's readOnly configFile follows).
      sops.templates."ai-meter-config".path = toString vmConfig;

      # The other host's key. mock-sops lays every declared secret down
      # EMPTY, and the proxy refuses to start on an empty client key file
      # ("client faraway: key file ... is empty", first run 2026-12-13), so
      # this secret points at a file the test fills instead. tmpfiles `w`
      # truncates and writes its argument whatever mock-sops's own `f` rule
      # for the path did first; the proxy trims the trailing newline.
      sops.secrets."ai-meter-client-faraway-key".path = "/run/ai-meter-test-faraway-key";
      systemd.tmpfiles.rules = [
        "w /run/ai-meter-test-faraway-key 0400 root root - ${farawayTestKey}"
      ];

      # The stand-in for the SigNoz collector's OTLP/HTTP receiver, on the
      # same loopback port the prod module renders.
      systemd.services.otlp-sink = {
        description = "fake OTLP/HTTP receiver for the ai-meter VM test";
        after = [ "network.target" ];
        wantedBy = [ "multi-user.target" ];
        serviceConfig.ExecStart = "${pkgs.python3}/bin/python3 ${otlpSink}";
      };

      systemd.services.ai-meter-fake-upstream = {
        description = "fake OpenAI-compatible upstream for the ai-meter VM test";
        after = [ "network.target" ];
        wantedBy = [ "multi-user.target" ];
        serviceConfig.ExecStart = "${pkgs.python3}/bin/python3 ${fakeUpstream}";
      };

      system.stateVersion = "25.11";
    };

  # renderChecks is a list of nulls once every check passed and a throw at
  # the first failed one. deepSeq forces every element for that reason: the
  # `map (_: "")` that stood here until 2026-12-13 never touched its
  # argument, so no check failed for as long as it did (the note in
  # defaultRenderHash's comment dates from the day that was noticed).
  testScript = (builtins.deepSeq renderChecks "") + ''
    import json

    def cost_of(metrics, upstream):
        for line in metrics.splitlines():
            if line.startswith("ai_meter_cost_usd_total{") and f'upstream="{upstream}",model="m"' in line:
                return float(line.rsplit(" ", 1)[1])
        raise AssertionError(f"no cost series for upstream {upstream}:\n{metrics}")

    machine.start()

    with subtest("client key mint"):
        machine.wait_for_unit("ai-meter-keys.service")
        machine.succeed("stat -c '%U %a' /run/ai-meter-keys/vmtest | grep 'root 400'")
        machine.succeed("stat -c '%U %a' /run/ai-meter-keys/vmtest2 | grep 'nobody 400'")
        machine.succeed("stat -c '%U:%G %a' /run/ai-meter-keys/config | grep 'root:ai-meter 750'")
        machine.succeed("stat -c '%U %a' /run/ai-meter-keys/config/vmtest | grep 'ai-meter 400'")
        machine.succeed("cmp /run/ai-meter-keys/vmtest /run/ai-meter-keys/config/vmtest")

        # An env file for the client that asked for one, and none for the
        # one that did not (2026-12-13: the first persistent-key mint
        # dropped every env file of every LOCAL client).
        machine.succeed("test \"$(stat -c '%U %a' /run/ai-meter-keys/vmtest.env)\" = 'root 400'")
        machine.succeed("grep -qx \"VMTEST_API_KEY=$(cat /run/ai-meter-keys/vmtest)\" /run/ai-meter-keys/vmtest.env")
        machine.fail("test -e /run/ai-meter-keys/vmtest2.env")

        # The client on another host: its key went from the secret into the
        # mirror, and nowhere else (no user on this host owns a copy). The
        # content is compared, not just cmp'd: two EMPTY files compare equal
        # (the first run of 2026-12-13 passed exactly that way).
        machine.succeed("test \"$(cat /run/ai-meter-keys/config/faraway)\" = '${farawayTestKey}'")
        machine.succeed("stat -c '%U %a' /run/ai-meter-keys/config/faraway | grep 'ai-meter 400'")
        machine.fail("test -e /run/ai-meter-keys/faraway")

    with subtest("fake OTLP endpoint is listening"):
        machine.wait_for_unit("otlp-sink.service")
        machine.wait_for_open_port(4318)

    with subtest("daemon boots and binds both loopback ports"):
        machine.wait_for_unit("ai-meter.service")
        machine.wait_for_open_port(8107)
        machine.wait_for_open_port(8108)
        machine.succeed("curl -sf http://127.0.0.1:8107/health | grep ok")
        machine.succeed("curl -sf http://127.0.0.1:8108/health | grep ok")

    with subtest("auth enforced on the proxy port"):
        status = machine.succeed(
          "curl -s -o /dev/null -w '%{http_code}' -XPOST http://127.0.0.1:8107/v1/dead/chat/completions"
          + " -H 'Content-Type: application/json' -d '{\"model\":\"m\"}'"
        )
        assert status.strip() == "401", f"expected 401 without key, got {status}"

    with subtest("unknown upstream 404"):
        status = machine.succeed(
          "curl -s -o /dev/null -w '%{http_code}' -XPOST http://127.0.0.1:8107/v1/nope/chat/completions"
          + " -H 'Authorization: Bearer '$(cat /run/ai-meter-keys/vmtest)"
          + " -H 'Content-Type: application/json' -d '{\"model\":\"m\"}'"
        )
        assert status.strip() == "404", f"expected 404 for unknown upstream, got {status}"

        # The same with the other host's key: it authenticates (404 from the
        # unknown upstream, not 401).
        status = machine.succeed(
            "curl -s -o /dev/null -w '%{http_code}' -XPOST http://127.0.0.1:8107/v1/nope/chat/completions"
            + " -H 'Authorization: Bearer ${farawayTestKey}'"
            + " -H 'Content-Type: application/json' -d '{\"model\":\"m\"}'"
        )
        assert status.strip() == "404", f"expected the other host's key to authenticate, got {status}"

    with subtest("dead upstream yields 502 but the call is metered"):
        status = machine.succeed(
          "curl -s -o /dev/null -w '%{http_code}' -XPOST http://127.0.0.1:8107/v1/dead/chat/completions"
          + " -H 'Authorization: Bearer '$(cat /run/ai-meter-keys/vmtest)"
          + " -H 'Content-Type: application/json' -d '{\"model\":\"m\"}'"
        )
        assert status.strip() == "502", f"expected 502 for dead upstream, got {status}"
        machine.succeed("sleep 1")
        metrics = machine.succeed("curl -sf http://127.0.0.1:8108/metrics")
        assert 'ai_meter_requests_total{client="vmtest",upstream="dead",model="m",code="502"} 1' in metrics, metrics
        assert "ai_meter_unauthorized_total 1" in metrics, metrics

    with subtest("the recorded call reaches the OTLP endpoint as a GenAI span"):
        # The export is asynchronous; bounded wait instead of a fixed sleep.
        machine.succeed("timeout 20 sh -c 'until test -s /tmp/otlp-spans.jsonl; do sleep 0.2; done'")
        exports = machine.succeed("cat /tmp/otlp-spans.jsonl").strip().splitlines()
        assert len(exports) == 1, exports
        export = json.loads(exports[0])
        resource = {a["key"]: a["value"] for a in export["resourceSpans"][0]["resource"]["attributes"]}
        assert resource["service.name"] == {"stringValue": "ai-meter"}, resource
        assert resource["deployment.environment"] == {"stringValue": "vmtest"}, resource
        span = export["resourceSpans"][0]["scopeSpans"][0]["spans"][0]
        assert span["name"] == "chat m", span
        assert span["kind"] == 3, span
        assert "parentSpanId" not in span, span
        assert span["status"]["code"] == 2, span
        attrs = {a["key"]: a["value"] for a in span["attributes"]}
        for key, want in {
            "gen_ai.operation.name": {"stringValue": "chat"},
            "gen_ai.request.model": {"stringValue": "m"},
            "gen_ai.provider.name": {"stringValue": "dead"},
            "gen_ai.response.finish_reasons": {"stringValue": "error"},
            "ai_meter.client": {"stringValue": "vmtest"},
            "error.type": {"stringValue": "ai_meter.upstream_unreachable"},
            "http.response.status_code": {"intValue": "502"},
        }.items():
            assert attrs.get(key) == want, f"{key}: {attrs.get(key)}, want {want}"
        machine.succeed("sleep 1")
        metrics = machine.succeed("curl -sf http://127.0.0.1:8108/metrics")
        assert 'ai_meter_spans_exported_total{outcome="ok"} 1' in metrics, metrics
        assert 'ai_meter_spans_exported_total{outcome="failed"} 0' in metrics, metrics

    with subtest("rejected and unknown calls export no span"):
        # 401 and 404 are answered before any call is recorded.
        machine.succeed("curl -s -o /dev/null -XPOST http://127.0.0.1:8107/v1/dead/chat/completions -d '{\"model\":\"m\"}'")
        machine.succeed("sleep 1")
        assert machine.succeed("wc -l < /tmp/otlp-spans.jsonl").strip() == "1"

    with subtest("ledger records the call"):
        machine.succeed("grep -q '\"client\":\"vmtest\"' /var/lib/ai-meter/usage.jsonl")

    with subtest("admin plane exposes the family surface"):
        machine.succeed("curl -sf http://127.0.0.1:8108/metrics | grep '# TYPE ai_meter_tokens_total counter'")
        machine.succeed("curl -sf http://127.0.0.1:8108/metrics | grep '# TYPE ai_meter_spans_exported_total counter'")

    with subtest("an unpriced call is metered at zero cost"):
        machine.wait_for_unit("ai-meter-fake-upstream.service")
        machine.wait_for_open_port(${toString ports.llama-chat})
        machine.succeed(
            "curl -sf -o /dev/null -XPOST http://127.0.0.1:8107/v1/fake/chat/completions"
            + " -H 'Authorization: Bearer '$(cat /run/ai-meter-keys/vmtest)"
            + " -H 'Content-Type: application/json' -d '{\"model\":\"m\"}'"
        )
        machine.succeed("sleep 1")
        metrics = machine.succeed("curl -sf http://127.0.0.1:8108/metrics")
        assert 'ai_meter_tokens_total{client="vmtest",upstream="fake",model="m",kind="prompt"} 100' in metrics, metrics
        assert cost_of(metrics, "fake") == 0, metrics

    with subtest("the hardened unit replays the ledger at start, cost family only"):
        machine.systemctl("restart ai-meter.service")
        machine.wait_for_unit("ai-meter.service")
        machine.wait_for_open_port(8108)
        # The replay runs alongside serving, so the cost series can land a
        # moment after the port opens.
        machine.succeed("timeout 20 sh -c 'until curl -sf http://127.0.0.1:8108/metrics | grep -q ai_meter_cost_usd_total.; do sleep 0.1; done'")
        metrics = machine.succeed("curl -sf http://127.0.0.1:8108/metrics")
        # No call has been made since the restart, yet both earlier calls have
        # a cost series; the restart-reset families are still empty.
        assert cost_of(metrics, "fake") == 0, metrics
        assert cost_of(metrics, "dead") == 0, metrics
        assert "ai_meter_requests_total{" not in metrics, metrics

    with subtest("a price row that lands later restates the earlier call"):
        machine.systemctl("stop ai-meter.service")
        machine.succeed(
            "systemd-run --unit=ai-meter-priced --uid=ai-meter ${aiMeterExe} -config ${vmPricedConfig}"
        )
        machine.wait_for_unit("ai-meter-priced.service")
        machine.wait_for_open_port(8108)
        machine.succeed("timeout 20 sh -c 'until curl -sf http://127.0.0.1:8108/metrics | grep -q ai_meter_cost_usd_total.; do sleep 0.1; done'")
        metrics = machine.succeed("curl -sf http://127.0.0.1:8108/metrics")
        assert abs(cost_of(metrics, "fake") - 0.00037) < 1e-12, metrics

        # A second start at the same price must not count the call twice...
        machine.systemctl("restart ai-meter-priced.service")
        machine.wait_for_open_port(8108)
        machine.succeed("timeout 20 sh -c 'until curl -sf http://127.0.0.1:8108/metrics | grep -q ai_meter_cost_usd_total.; do sleep 0.1; done'")
        metrics = machine.succeed("curl -sf http://127.0.0.1:8108/metrics")
        assert abs(cost_of(metrics, "fake") - 0.00037) < 1e-12, metrics

        # ...and a call made after the price landed adds on top of it.
        machine.succeed(
            "curl -sf -o /dev/null -XPOST http://127.0.0.1:8107/v1/fake/chat/completions"
            + " -H 'Authorization: Bearer '$(cat /run/ai-meter-keys/vmtest)"
            + " -H 'Content-Type: application/json' -d '{\"model\":\"m\"}'"
        )
        machine.succeed("sleep 1")
        metrics = machine.succeed("curl -sf http://127.0.0.1:8108/metrics")
        assert abs(cost_of(metrics, "fake") - 0.00074) < 1e-12, metrics
        ledger_lines = machine.succeed("wc -l < /var/lib/ai-meter/usage.jsonl").strip()
        assert ledger_lines == "3", f"the ledger must hold exactly the three calls made, has {ledger_lines}"

    with subtest("the proxy boots on the module's own render"):
        # Rendered by the module (not hand-written): the client priority and
        # the zai admission block's priority_aging_seconds and
        # interactive_reserve, as the eval-time checks above pinned them.
        # Both ports have to be free, so the hand-started unit of the previous
        # leg stops first.
        machine.systemctl("stop ai-meter-priced.service")
        machine.succeed(
            "systemd-run --unit=ai-meter-module --uid=ai-meter ${aiMeterExe} -config ${bootableConfig}"
        )
        machine.wait_for_unit("ai-meter-module.service")
        machine.wait_for_open_port(8107)
        machine.wait_for_open_port(8108)
        machine.succeed("curl -sf http://127.0.0.1:8107/health | grep ok")
        # The key file the render names is the one the module's mint wrote:
        # the minted key authenticates (an unknown upstream answers 404, not 401).
        status = machine.succeed(
            "curl -s -o /dev/null -w '%{http_code}' -XPOST http://127.0.0.1:8107/v1/nope/chat/completions"
            + " -H 'Authorization: Bearer '$(cat /run/ai-meter-keys/vmtest)"
            + " -H 'Content-Type: application/json' -d '{\"model\":\"m\"}'"
        )
        assert status.strip() == "404", f"expected 404 with the minted key, got {status}"
  '';
}
