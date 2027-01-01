# legal-graph: the service form of legal-graph-ai-system
# (github:LarsArtmann/legal-graph-ai-system) — the search API and the graph
# page over a corpus of legal documents.
#
# What the binary is, read in its sources at ce07172 (the locked revision):
#   - It listens where its config says: `Addr: fmt.Sprintf("%s:%d",
#     cfg.Server.Host, cfg.Server.Port)` (cmd/server/main.go:138). The
#     rendered config names loopback.
#   - It reads two things relative to its working directory: web/static
#     (cmd/server/main.go:171) and docs/openapi.yaml
#     (internal/web/visualization.go:216): the unit works in the flake
#     input's root.
#   - Its index is built from the corpus at every start (corpus.prewarm), in
#     memory: ready in 28 to 32 s on the owner's corpus, a peak of 303 MB
#     (2026-12-31). Without the prewarm the first search builds it and the
#     client gets nothing (37 s against the handler's 30 s limit).
#   - It writes nothing as configured here. Its two writers each sit behind
#     a path option that stays empty: the lexical snapshot
#     (internal/search/service.go:809, corpus.store_path) and the evidence
#     ledger (internal/corpus/evidence.go:181, corpus.evidence_path). The
#     snapshot also cannot encode one document of the corpus (a UTF-8
#     warning at every start), so it buys nothing here. No state, no
#     StateDirectory, no backup: the corpus is the truth (the checkout of
#     the legal-cases repository), the index is derived and rebuilt.
#   - One outbound client exists, the local reranker
#     (internal/search/rerank.go:63), made only when corpus.rerank.base_url
#     is set; the default embedding provider ("hash") is offline. So the
#     unit runs under the kernel's address filter: loopback allowed (a
#     reranker or an embedding endpoint on this host would still answer),
#     every other address refused.
#   - Its API subrouter is rate limited to 60 requests a minute per client
#     (internal/web/legal_graph.go:14-15) and takes the client address from
#     the proxy on loopback (api.rate_limit.trusted_proxies).
#   - It has no sign-in; its API key guards the reload route alone. The door
#     is the vHost's: forward-auth outside the LAN, the LAN trusted.
{
  inputs,
  ...
}:
{
  flake.nixosModules.legal-graph =
    {
      config,
      options,
      pkgs,
      lib,
      ...
    }:
    let
      cfg = config.services.legal-graph;
      inherit (import ../../../lib/default.nix lib)
        harden
        serviceDefaults
        onFailure
        ports
        ioTier
        ;
      unit = "legal-graph";
      subdomain = "legal-graph";
      publicHost = "${subdomain}.${config.networking.domain}";
      src = inputs.legal-graph-ai-system;
      bin = lib.getExe cfg.package;
      readyUrl = "http://127.0.0.1:${toString cfg.port}/health/ready";

      # The corpus, bound read-only into the unit (the paperless-facts
      # roster pattern), with a check that fails loudly on a corpus the
      # server could not index.
      corpusMount = "/run/legal-graph-corpus";
      corpusCheck = pkgs.writeShellApplication {
        name = "legal-graph-check-corpus";
        runtimeInputs = [
          pkgs.coreutils
          pkgs.findutils
        ];
        text = ''
          dir=${corpusMount}
          # What the loader reads (internal/corpus/corpus.go: readableExtensions,
          # dot-directories skipped): .md, .txt and .html outside a dot
          # directory. A checkout is never empty to ls (.git stays), and a
          # corpus of other files yields no index either.
          if [ -z "$(find "$dir" -name '.*' -prune -o -type f \( -name '*.md' -o -name '*.txt' -o -name '*.html' \) -print -quit 2>/dev/null)" ]; then
            echo "legal-graph: no readable documents (.md, .txt, .html) at $dir (bound from ${cfg.corpus}); the search would answer that the corpus yielded nothing, and the index would be empty. The service is not started. Fix: the checkout at ${cfg.corpus} must exist and hold the corpus." >&2
            exit 1
          fi
        '';
      };

      # The one query of the functional check: a plain word of the domain,
      # the same at every corpus; the check reads the shape of the answer,
      # never its hits.
      searchPath = "/api/legal-graph/search?q=faktura&limit=1";

      configFile = (pkgs.formats.yaml { }).generate "${unit}.yaml" {
        server = {
          host = "127.0.0.1";
          inherit (cfg) port;
          read_timeout = 30;
          write_timeout = 30;
          idle_timeout = 120;
          shutdown_timeout = 10;
        };
        database.dsn = "";
        api = {
          auth.api_key = "";
          rate_limit = {
            enabled = true;
            requests = 60;
            window = 60;
            # The vHost's proxy speaks from loopback.
            trusted_proxies = [ "127.0.0.1" ];
          };
        };
        log = {
          level = "info";
          format = "json";
        };
        corpus = {
          root = corpusMount;
          store_path = "";
          evidence_path = "";
          prewarm = true;
          embedding.provider = "hash";
          rerank.base_url = "";
        };
      };

      startContract = {
        Type = "exec";
        # Ready took 28 to 32 s on the owner's corpus; the budget is a
        # cushion for a larger one, not a measurement.
        TimeoutStartSec = "5min";
        ExecStartPost = "${lib.getExe pkgs.curl} -sf -o /dev/null --max-time 3 --retry 60 --retry-delay 5 --retry-all-errors ${readyUrl}";
      };
      svc = config.systemd.services.${unit}.serviceConfig;
    in
    {
      imports = [
        {
          services.catalog.${unit} = {
            inherit subdomain;
            port = ports.${unit};
            description = "Search API and graph over the legal-cases corpus";
            healthPath = "/health/ready";
          };
        }
      ];
      options.services.${unit} = {
        enable = lib.mkEnableOption "legal-graph, the search API and graph over the legal-cases corpus";
        package = lib.mkOption {
          type = lib.types.package;
          default = src.packages.${pkgs.stdenv.hostPlatform.system}.default;
          description = "The legal-graph package (the server binary).";
        };
        port = lib.mkOption {
          type = lib.types.port;
          default = ports.${unit};
          description = "Loopback port of the server (lib/ports.nix).";
        };
        corpus = lib.mkOption {
          type = lib.types.str;
          default = "/home/lars/projects/legal-cases";
          description = ''
            The corpus: the checkout of the legal-cases repository, bound
            read-only into the unit. Its content is that repository's truth;
            the index is rebuilt from it at every start, so a change of the
            checkout reaches the service with a restart.
          '';
        };
      };
      config = lib.mkIf cfg.enable (
        lib.mkMerge [
          (lib.optionalAttrs (options ? services.integration) {
            services.integration.${unit} = {
              enable = true;
              inherit subdomain;
              inherit unit;
              inherit (cfg) port;
              vHost.layer = "protected";
              vHost.probePaths = [ "/health/ready" ];
              checks = [
                {
                  name = "${unit}";
                  group = "Documents";
                  path = "/health";
                  interval = "60s";
                  conditions = [
                    "[STATUS] == 200"
                    "[BODY] == pat(*\"status\":\"healthy\"*)"
                  ];
                  alert = "${unit} down: ${publicHost} no longer answers healthy. Check: systemctl status ${unit}, journalctl -u ${unit}";
                }
                {
                  # Ready means the index is built (prewarm done). While it
                  # rebuilds, or after a corpus that yielded nothing, the
                  # answer says otherwise.
                  name = "${unit} ready";
                  group = "Documents";
                  path = "/health/ready";
                  interval = "60s";
                  conditions = [
                    "[STATUS] == 200"
                    "[BODY] == pat(*\"status\":\"ready\"*)"
                  ];
                  alert = "${unit} not ready: /health/ready no longer says ready — the index is not built. Check: journalctl -u ${unit} (the corpus is bound from ${cfg.corpus})";
                }
                {
                  # The compute path: a search answers from the index with
                  # its embeddings whole (degraded false). The same search
                  # is run in tests/test-legal-graph-vm.nix.
                  name = "${unit} search";
                  group = "Documents";
                  path = searchPath;
                  interval = "5m";
                  conditions = [
                    "[STATUS] == 200"
                    "[BODY] == pat(*\"hits\"*)"
                    "[BODY] == pat(*\"degraded\":false*)"
                  ];
                  alert = "${unit} search broken: GET ${searchPath} no longer answers a search result with its embeddings whole. Check: journalctl -u ${unit}, and the version of ${unit}";
                }
              ];
              homepage = {
                name = "Legal Graph";
                group = "Documents";
                description = "Search and graph over the legal-cases corpus";
                href = "https://${publicHost}/legal-graph";
                icon = "${unit}.svg";
                iconFile = ./legal-graph.svg;
                checkUrl = readyUrl;
              };
              monitored = true;
            };
          })
          {
            assertions = [
              {
                assertion = svc.DynamicUser or false;
                message = "services.${unit}: the unit must run under DynamicUser — the server keeps no state (both store paths stay empty).";
              }
              {
                assertion =
                  lib.toList svc.IPAddressAllow == [ "localhost" ] && lib.toList svc.IPAddressDeny == [ "any" ];
                message = "services.${unit}: the unit must keep IPAddressAllow=localhost with IPAddressDeny=any — the server calls no host (the reranker stays off, the embedder is offline); the filter keeps a later edit from making a call, and keeps the LAN out of the listener beside its bind address.";
              }
              {
                assertion = lib.hasInfix " -config " (lib.concatStringsSep " " (lib.toList svc.ExecStart));
                message = "services.${unit}: ExecStart must pass the rendered config file (-config …), or the server starts on its defaults: every interface, port 8080, no corpus.";
              }
              {
                assertion = lib.any (b: lib.hasPrefix "${cfg.corpus}:${corpusMount}" b) (
                  lib.toList (svc.BindReadOnlyPaths or [ ])
                );
                message = "services.${unit}: the corpus must be bound read-only into the unit at ${corpusMount} (BindReadOnlyPaths) — the config names that path and the home is hidden under ProtectHome.";
              }
            ];
            systemd.services.${unit} = {
              description = "${unit}: the search API and graph over the legal-cases corpus";
              wantedBy = [ "multi-user.target" ];
              # Every start builds the index: few restarts, well apart.
              startLimitBurst = 3;
              startLimitIntervalSec = 600;
              inherit onFailure;
              restartTriggers = [
                cfg.package
                configFile
              ];
              serviceConfig = lib.mkMerge [
                {
                  ExecStartPre = lib.getExe corpusCheck;
                  ExecStart = "${bin} -config ${configFile}";
                  # The page's static files and the OpenAPI document are read
                  # relative to where the server runs.
                  WorkingDirectory = src.outPath;
                  DynamicUser = true;
                  # The corpus lives under the primary user's home, which
                  # ProtectHome hides: the bind is resolved on the host
                  # before the service user exists in the namespace.
                  BindReadOnlyPaths = [ "${cfg.corpus}:${corpusMount}" ];
                  # Containment, both ways (the same filter as gmbhg's
                  # unit, which the VM test pins with a wildcard listener).
                  IPAddressAllow = "localhost";
                  IPAddressDeny = "any";
                }
                startContract
                (harden {
                  # A peak of 303 MB during the load of the owner's corpus
                  # (2026-12-31); the VM test reads MemoryCurrent after the
                  # prewarm and two searches.
                  MemoryMax = "1G";
                  ProtectSystem = "strict";
                })
                (serviceDefaults { })
                ioTier.service
              ];
            };
          }
        ]
      );
    };
}
