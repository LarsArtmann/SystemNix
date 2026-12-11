# Runbook: docs/services/signoz-coverage.md
# SigNoz service telemetry coverage audit — the "register EVERY service FULLY" rail.
#
# WHY THIS EXISTS (2026-08-31): SigNoz's Services page is TRACE-driven — a
# service appears there only if its binary actively pushes OTLP spans. The
# journald logs pipeline covers 80+ units and the prometheus receiver scrapes
# 9 jobs, but only 6 services ever sent spans (cv-application, crush-daily,
# browser-history, discordsync, file-and-image-renamer, gotenberg) because:
#
#   - dnsblockd: otlp_endpoint YAML key was never set (traces silently off)
#     + the exporter forced TLS. RESOLVED: key live since 2026-08-31,
#     scheme-aware fix shipped upstream (dnsblockd 70ca2ea, pushed), spans
#     verified flowing 2026-09-13 (flipped to wiring "config"). dnsblockd
#     ALSO ships native OTLP logs (SDK-set trace_id/span_id fields,
#     21.7k trace'd lines/24h live 2026-11-12; log→trace pivot to
#     signoz_traces.signoz_index_v3 verified) — the fleet's only
#     working drilldown; the rest of the fleet is 0%.
#   - bank-sync: cqrsotel.Setup wired for stdout/noop only. RESOLVED
#     2026-08-31: OTLP/HTTP export added upstream (901978e), flipped to
#     "env", spans reporting
#   - overview / projects-management-automation: TracerProvider initialized
#     ("OTel tracing enabled" in the journal) but ZERO span sites in the
#     codebase — the env var is a perfect noop
#   - papdashboard: OTel METRICS only, no trace SDK
#   - hermes: Python, otel SDK not wired
#   - fastflowlm: prebuilt binary, no OTel at all (noop env since removed)
#
# The otel-endpoint-audit catches wrong endpoint SHAPES at eval time; it
# cannot know whether a binary actually emits. This module closes the loop:
#
#   1. EVAL-TIME: a declarative registry (services.signoz-coverage.expected)
#      keyed by systemd unit. Entries with wiring "env"/"upstream" MUST set
#      OTEL_EXPORTER_OTLP_ENDPOINT on that unit (catches forgotten wiring);
#      conversely ANY unit setting the env var MUST be registered (catches
#      silent noops like the fastflowlm one, untracked list excepted).
#   2. RUNTIME: signoz-coverage-metrics (5 min textfile collector) reads
#      ClickHouse DIRECTLY (never the SigNoz API — same doctrine as the
#      gatus sqlite meta-check) for the last-seen span per registered
#      service and the global logs-pipeline freshness, emitting
#      signoz_traces_reporting / signoz_traces_missing /
#      signoz_logs_pipeline_stale / signoz_coverage_scrape_errors.
#      Fail-closed: query failure writes scrape_errors 1 and forces
#      missing to the full enforced count — never a phantom green.
#   3. Gatus checks (added in gatus-config.nix) + SigNoz alert rules
#      (_signoz-alerts.nix) page on missing/stale/errors.
#
# wiring semantics:
#   "env"      — enforced: unit carries OTEL env, spans MUST flow within
#                maxAgeHours (alert when they don't)
#   "config"   — enforced: traces are enabled via service-native config
#                (dnsblockd otlp_endpoint YAML key), no env assertion
#   "upstream" — KNOWN GAP: env is set (or will be) but the binary cannot
#                emit yet. Counted in signoz_traces_upstream_gaps so the
#                debt stays visible on dashboards without paging. Flip to
#                "env" when upstream instrumentation lands.
# flake-parts wrapper note: files under modules/nixos/{services,desktop}/
# are imported into the flake-parts module set — a bare NixOS module here
# evaluates its let-bindings in the WRONG context (config.systemd.services
# missing → every nix command fails, deploy 2026-08-31 19:35). The wrapper
# below is the documented pattern (session-boot-audit.nix / gate-timeout-audit.nix).
{
  flake.nixosModules.signoz-coverage =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      inherit (import ../../../lib/default.nix lib)
        harden
        serviceOneshotDefaults
        onFailure
        mkStateDir
        ;

      cfg = config.services.signoz-coverage;

      textfileDir = "/var/lib/prometheus-node-exporter/textfile_collectors";

      expectedJson = pkgs.writeText "signoz-coverage-expected.json" (
        builtins.toJSON (
          # One metrics row per SERVICE: units that share a serviceName (the
          # main unit + its -health sister run the same binary) would otherwise
          # emit duplicate series, which node_exporter's registry rejects with
          # a gather ERROR on every scrape. First entry in attrset order wins.
          lib.foldl' (acc: e: if lib.any (x: x.service == e.service) acc then acc else acc ++ [ e ]) [ ] (
            lib.mapAttrsToList (unit: e: {
              service = e.serviceName;
              inherit unit;
              inherit (e) wiring;
              maxAgeSeconds = e.maxAgeHours * 3600;
              # Freshness enforcement applies ONLY to continuous services.
              # "event" entries are wired and verified but work-driven: any
              # finite budget is a standing page between conversions.
              enforced = e.wiring == "env" || e.wiring == "config";
            }) cfg.expected
          )
        )
      );

      coverageCollector = pkgs.writeShellApplication {
        name = "signoz-coverage-metrics";
        runtimeEnv = {
          MAX_UPSTREAM_GAPS = toString cfg.maxUpstreamGaps;
        };
        runtimeInputs = [
          pkgs.clickhouse
          pkgs.jq
          pkgs.gawk
          pkgs.coreutils
          pkgs.gnugrep
        ];
        text = ''
          OUT="${textfileDir}/signoz-coverage.prom"
          # Unique tmp per run (mktemp) + CAP_FOWNER on the unit: in this
          # sticky 1777 dir a fixed/pid tmp can collide with FOREIGN-owned
          # leftovers, and rename-over-foreign needs CAP_FOWNER (the
          # 2026-09-02..06 mail-relay outage class — harden{} strips every
          # capability, even for root). The old pid-suffix + stray-reap
          # scheme only ever cleaned this unit's OWN files.
          mkdir -p "${textfileDir}"
          TMP="$(mktemp "${textfileDir}/signoz-coverage.prom.XXXXXX")"
          chmod 644 "$TMP"
          trap 'rm -f "$TMP"' EXIT

          # Every unit script must list every binary it execs (gawk lesson,
          # 2026-08-31): timeout is coreutils, clickhouse-client is pkgs.clickhouse.
          ch_query() {
            timeout 45 clickhouse-client --format TSVRaw --query "$1"
          }

          # ClickHouse "active" only means the listener exists; metadata may
          # still be loading right after boot. Retry instead of paging at boot.
          ready=false
          for _attempt in 1 2 3; do
            if ch_query "SELECT 1" >/dev/null 2>&1; then
              ready=true
              break
            fi
            sleep 20
          done

          ERRORS=0
          TRACES_TSV=""
          LOGS_LAST_MS=""

          # last-seen lookup: serviceName -> epoch ms (awk map from the TSV)
          last_ms_of() {
            if [ -z "$TRACES_TSV" ]; then
              echo ""
            else
              printf '%s\n' "$TRACES_TSV" | awk -F '\t' -v svc="$1" '$1 == svc { print $2; exit }'
            fi
          }

          if [ "$ready" != true ]; then
            echo "signoz-coverage: clickhouse not ready after 3 attempts" >&2
            ERRORS=1
          else
            # Enforced budgets top out at 26h, so the recent window answers
            # every freshness question. The old 40d full scan read ~240 MB
            # per run and, under IO pressure, crossed the 45s client timeout
            # three runs in a row (2026-12-07 22:23-22:34); the fail-closed
            # textfile then paged "SigNoz Traces Coverage" at 22:37. The
            # filtered 40d fallback keeps exact last-seen ages for services
            # absent from the recent window (the upstream and event-driven
            # entries in the healthy case) and reads ~27 MB instead of the
            # full scan.
            TRACES_TSV=$(ch_query "SELECT serviceName, max(toUnixTimestamp64Milli(timestamp)) FROM signoz_traces.distributed_signoz_index_v3 WHERE timestamp > now() - INTERVAL 26 HOUR GROUP BY serviceName") || ERRORS=1
            if [ "$ERRORS" = 0 ]; then
              MISSING_SERVICES=""
              for service in $(jq -r '.[].service' ${expectedJson} | sort -u); do
                if [ -z "$(last_ms_of "$service")" ]; then
                  MISSING_SERVICES="''${MISSING_SERVICES}''${MISSING_SERVICES:+,}'$service'"
                fi
              done
              if [ -n "$MISSING_SERVICES" ]; then
                OLDER_TSV=$(ch_query "SELECT serviceName, max(toUnixTimestamp64Milli(timestamp)) FROM signoz_traces.distributed_signoz_index_v3 WHERE timestamp > now() - INTERVAL 40 DAY AND serviceName IN ($MISSING_SERVICES) GROUP BY serviceName") || ERRORS=1
                if [ -n "$OLDER_TSV" ]; then
                  TRACES_TSV="$TRACES_TSV"$'\n'"$OLDER_TSV"
                fi
              fi
            fi
            # logs_v2.timestamp is UInt64 NANOSECONDS (unlike the traces index's
            # DateTime64) — intDiv to ms, filter in ns.
            LOGS_LAST_MS=$(ch_query "SELECT intDiv(max(timestamp), 1000000) FROM signoz_logs.distributed_logs_v2 WHERE timestamp > toUnixTimestamp(now() - INTERVAL 1 DAY) * 1000000000") || ERRORS=1
          fi

          now_ms=$(date +%s%3N)

          ENFORCED_TOTAL=$(jq '[.[] | select(.enforced)] | length' ${expectedJson})
          UPSTREAM_GAPS=$(jq '[.[] | select(.wiring == "upstream")] | length' ${expectedJson})
          # Budget ratchet: a registry that GROWS its upstream-gap count past
          # maxUpstreamGaps must consciously raise the budget — a Gatus check
          # pages on the breach (new silent noops may not slip in unnoticed).
          GAPS_OVER=0
          if [ "$UPSTREAM_GAPS" -gt "''${MAX_UPSTREAM_GAPS:-9999}" ]; then
            GAPS_OVER=1
          fi

          MISSING=0
          {
            echo "# HELP signoz_coverage_scrape_errors 1 if the ClickHouse coverage queries failed, healthy value is zero"
            echo "# TYPE signoz_coverage_scrape_errors gauge"

            if [ "$ERRORS" = 1 ]; then
              # Fail-closed: force the coverage check red by claiming every
              # enforced service missing. The collector itself being broken
              # must never read as "all services healthy". (No early exit —
              # the block's redirect must still reach the mv below.)
              echo "signoz_coverage_scrape_errors 1"
              echo "signoz_traces_missing $ENFORCED_TOTAL"
              echo "signoz_traces_upstream_gaps $UPSTREAM_GAPS"
              echo "signoz_traces_upstream_gaps_over_threshold $GAPS_OVER"
            else
            echo "signoz_coverage_scrape_errors 0"

            echo "# HELP signoz_traces_expected 1 for every service the registry demands traces from"
            echo "# TYPE signoz_traces_expected gauge"
            echo "# HELP signoz_traces_reporting 1 if the service sent a span within its freshness budget"
            echo "# TYPE signoz_traces_reporting gauge"
            echo "# HELP signoz_traces_last_span_age_seconds seconds since the newest span of this service (negative means never seen)"
            echo "# TYPE signoz_traces_last_span_age_seconds gauge"

            for row in $(jq -r '.[] | @base64' ${expectedJson}); do
              entry=$(printf '%s' "$row" | base64 -d)
              service=$(printf '%s' "$entry" | jq -r '.service')
              budget=$(printf '%s' "$entry" | jq -r '.maxAgeSeconds')
              enforced=$(printf '%s' "$entry" | jq -r '.enforced')

              last_ms=$(last_ms_of "$service") || true || true
              if [ -n "$last_ms" ] && [ "$last_ms" -gt 0 ] 2>/dev/null; then
                age_s=$(( (now_ms - last_ms) / 1000 ))
                reporting=0
                [ "$age_s" -le "$budget" ] && reporting=1
              else
                age_s=-1
                reporting=0
              fi

              if [ "$enforced" = true ] && [ "$reporting" = 0 ]; then
                MISSING=$((MISSING + 1))
              fi

              echo "signoz_traces_expected{service=\"''${service}\"} 1"
              echo "signoz_traces_reporting{service=\"''${service}\"} ''${reporting}"
              echo "signoz_traces_last_span_age_seconds{service=\"''${service}\"} ''${age_s}"
            done

            echo "# HELP signoz_traces_missing enforced services without a span inside their budget, healthy value is zero"
            echo "# TYPE signoz_traces_missing gauge"
            echo "signoz_traces_missing $MISSING"
            echo "# HELP signoz_traces_upstream_gaps services whose binaries cannot emit traces yet (upstream instrumentation debt)"
            echo "# TYPE signoz_traces_upstream_gaps gauge"
            echo "signoz_traces_upstream_gaps $UPSTREAM_GAPS"
            echo "# HELP signoz_traces_upstream_gaps_over_threshold 1 if upstream gaps exceed the budget (ratchet: lower the budget as gaps close, never let it grow silently), healthy value is zero"
            echo "# TYPE signoz_traces_upstream_gaps_over_threshold gauge"
            echo "signoz_traces_upstream_gaps_over_threshold $GAPS_OVER"

            logs_age_s=-1
            if [ -n "$LOGS_LAST_MS" ] && [ "$LOGS_LAST_MS" -gt 0 ] 2>/dev/null; then
              logs_age_s=$(( (now_ms - LOGS_LAST_MS) / 1000 ))
            fi
            logs_stale=0
            if [ "$logs_age_s" -lt 0 ] || [ "$logs_age_s" -gt 1800 ]; then
              logs_stale=1
            fi

            echo "# HELP signoz_logs_pipeline_age_seconds seconds since the newest ingested log record (any service)"
            echo "# TYPE signoz_logs_pipeline_age_seconds gauge"
            echo "signoz_logs_pipeline_age_seconds ''${logs_age_s}"
            echo "# HELP signoz_logs_pipeline_stale 1 if the journald logs pipeline stopped ingesting, healthy value is zero"
            echo "# TYPE signoz_logs_pipeline_stale gauge"
            echo "signoz_logs_pipeline_stale ''${logs_stale}"
            fi
          } > "$TMP"

          mv "$TMP" "$OUT"
        '';
      };

      # ── Eval-time wiring checks ─────────────────────────────────────────────
      # environment is attrsOf (either str (listOf str)); serviceConfig.Environment
      # is nullOr (either str (listOf "K=V")). Normalize both to a K=V list.
      unitOtelEntries =
        unit:
        let
          svc = config.systemd.services.${unit};
          fromAttrs = lib.mapAttrsToList (k: v: "${k}=${toString v}") (
            lib.filterAttrs (n: _: n == "OTEL_EXPORTER_OTLP_ENDPOINT") svc.environment
          );
          scEnv = svc.serviceConfig.Environment or null;
          scList =
            if scEnv == null then
              [ ]
            else if builtins.isString scEnv then
              [ scEnv ]
            else
              lib.filter builtins.isString scEnv;
          fromServiceConfig = lib.filter (e: lib.hasPrefix "OTEL_EXPORTER_OTLP_ENDPOINT=" e) scList;
        in
        # An entry with an EMPTY value ("OTEL_EXPORTER_OTLP_ENDPOINT=") is not
        # wiring — a mkForce "" override must still count as missing.
        lib.filter (e: builtins.match "OTEL_EXPORTER_OTLP_ENDPOINT=..*" e != null) (
          fromAttrs ++ fromServiceConfig
        );

      unitHasOtelEnv = unit: (unitOtelEntries unit) != [ ];

      # Reverse scan: EVERY unit carrying the env var must be a registry key (or
      # explicitly untracked) — the structural "no silent noop" rule.
      unitsWithOtelEnv = lib.filter unitHasOtelEnv (builtins.attrNames config.systemd.services);

      unregisteredOtelUnits = lib.filter (
        unit: !(cfg.expected ? ${unit}) && !(builtins.elem unit cfg.untrackedOtelUnits)
      ) unitsWithOtelEnv;

      # Forward scan: wiring="env" entries whose unit exists must carry the
      # env var ("config"/"upstream" entries carry their wiring elsewhere or
      # are pending — the runtime collector is their guard).
      envViolations = lib.concatMap (
        unit:
        let
          entry = cfg.expected.${unit};
          unitExists = config.systemd.services ? ${unit};
        in
        lib.optional (unitExists && entry.wiring == "env" && !unitHasOtelEnv unit)
          "signoz-coverage: registry demands traces from unit \"${unit}\" (wiring=${entry.wiring}, serviceName=${entry.serviceName}) but the unit sets no OTEL_EXPORTER_OTLP_ENDPOINT — spans can never reach SigNoz. Set the env var (Go otlptracehttp: localhost:4318, no scheme) or reclassify wiring."
      ) (builtins.attrNames cfg.expected);

      reverseViolations = lib.map (
        unit:
        "signoz-coverage: systemd unit \"${unit}\" sets OTEL_EXPORTER_OTLP_ENDPOINT but is NOT in services.signoz-coverage.expected — if the binary cannot emit spans the env var is a silent noop (the fastflowlm/overview class). Register it with the right wiring (\"env\"/\"config\"/\"upstream\"/\"event\") or add it to untrackedOtelUnits with a reason."
      ) unregisteredOtelUnits;
    in
    {
      options.services.signoz-coverage = {
        enable = lib.mkEnableOption "SigNoz service telemetry coverage audit (registry + eval assertions + runtime freshness collector)";

        expected = lib.mkOption {
          type =
            with lib.types;
            attrsOf (submodule {
              options = {
                serviceName = lib.mkOption {
                  type = str;
                  description = "resource.service.name the binary reports to SigNoz (NOT necessarily the unit name — cv-server reports cv-application).";
                };
                wiring = lib.mkOption {
                  type = enum [
                    "env"
                    "config"
                    "upstream"
                    "event"
                  ];
                  description = ''
                    How traces are wired: "env" = unit sets OTEL_EXPORTER_OTLP_ENDPOINT
                    and spans are ENFORCED within maxAgeHours; "config" = traces enabled
                    via service-native config (no env assertion, still enforced);
                    "upstream" = KNOWN GAP, binary cannot emit yet (env is set in
                    anticipation) — visible via signoz_traces_upstream_gaps, not alerting;
                    "event" = env-wired and verified EMITTING, but spans only occur when
                    actual work happens at an unpredictable cadence, so freshness is
                    reported (expected/reporting gauges) and never paged — availability
                    stays owned by the service's own health check.
                  '';
                };
                maxAgeHours = lib.mkOption {
                  type = int;
                  default = 26;
                  description = "Span freshness budget (enforced wiring only). Dense services: 26h. Event-driven with regular work (renamer): 720h. Unpredictable-cadence emitters belong in wiring \"event\", not a bigger budget.";
                };
              };
            });
          description = "Registry of services that must be FULLY registered with SigNoz (traces). Keyed by systemd unit name.";
        };

        untrackedOtelUnits = lib.mkOption {
          type = with lib.types; listOf str;
          default = [ ];
          description = ''
            Units allowed to set OTEL_EXPORTER_OTLP_ENDPOINT without a registry
            entry. Intended for units whose binary is verified to emit spans but
            that are tracked elsewhere, e.g.:
              untrackedOtelUnits = [ "some-unit" ]; # emits via <where>, reason
            Adding a unit here to silence the reverse assertion for a binary
            that does NOT emit is reintroducing the fastflowlm noop class —
            register it with wiring "upstream" instead so it stays counted.
          '';
        };

        maxUpstreamGaps = lib.mkOption {
          type = with lib.types; int;
          default = 5;
          description = ''
            Budget for signoz_traces_upstream_gaps. When the registry's
            upstream-wired entry count exceeds this, the collector emits
            signoz_traces_upstream_gaps_over_threshold 1 and a Gatus check
            pages — a NEW silent noop may not enter the registry unnoticed.
            Ratchet DOWN as gaps close (flip wiring to env/config); raising it
            is a conscious decision that belongs in a commit message.
          '';
        };
      };

      config = lib.mkIf cfg.enable {
        # The registry: evo-x2 truth as of 2026-08-31. Keep in sync when services
        # are added — the reverse assertion below refuses silent noops.
        services.signoz-coverage.expected =
          let
            env = serviceName: maxAgeHours: {
              inherit serviceName maxAgeHours;
              wiring = "env";
            };
          in
          {
            # ── Enforced, emitting today ──
            # Onboarding checklist for NEW entries (the "4 remaining trace-gap
            # flips" TODO, closed 2026-09-19): to land a service on the SigNoz
            # Services page it needs (1) real span sites in the binary, (2) the
            # OTLP wiring (env or service-native config), (3) a registry entry
            # here with the right wiring — the reverse assertion refuses silent
            # noops. `signoz_traces_expected` is the onboarding checklist: at 0
            # upstream gaps the gap-budget check below stays alive at 0 as the
            # permanent silent-noop tripwire.
            cv-server = env "cv-application" 26; # upstream hardcodes the service name
            browser-history = env "browser-history" 26;
            discordsync = env "discordsync" 26;
            crush-daily = env "crush-daily" 26;
            # Reclassified to wiring "event" 2026-09-19 (the missing-3 TODO,
            # docs/todo/monitoring.md): the renamer is env-wired and HAS
            # emitted spans (pre-2026-09 rename work), but zero renames in
            # 40+ days left it silently over even the generous 720h budget —
            # the gotenberg 2026-09-17 class: work-driven cadence, any finite
            # budget is a standing false page. Liveness/availability stays
            # owned by the service's own Gatus checks.
            file-and-image-renamer = {
              serviceName = "file-and-image-renamer";
              wiring = "event";
              maxAgeHours = 720;
            };
            # Same binary (health subcommand), same serviceName — spans of both
            # units are attributed to "file-and-image-renamer".
            file-and-image-renamer-health = {
              serviceName = "file-and-image-renamer";
              wiring = "event";
              maxAgeHours = 720;
            };
            # Reclassified to "event" 2026-09-17: 0 spans ALL-TIME in the
            # retention window (ClickHouse distributed_signoz_index_v3) while
            # the exporter wiring is proven (it emitted spans pre-2026-09
            # whenever paperless converted office docs). Zero conversions in
            # 30d+ is the service working as designed, not a dark exporter —
            # any freshness budget on this cadence is a standing false page
            # (the "SigNoz Trace Coverage Missing" firing >24h class).
            # Liveness stays owned by the gotenberg /health Gatus check.
            gotenberg = {
              serviceName = "gotenberg";
              wiring = "event";
              maxAgeHours = 720;
            };

            # FLIPPED to enforced 2026-09-13 (task queue): the flip's own
            # prerequisites were already satisfied when audited — the
            # scheme-aware exporter fix shipped upstream (dnsblockd 70ca2ea,
            # 2026-09-01, pushed via 8aa005f) and the lock carried it since
            # 94c9cb93 (2026-09-06); otlp_endpoint is live in dns-blocker.nix
            # since 2026-08-31. Spans verified flowing live 2026-09-13
            # (signoz_traces_reporting{service="dnsblockd"} 1 against the
            # deployed dnsblockd-94c9cb9). Config-key wiring, so no env
            # assertion; the runtime collector enforces freshness.
            dnsblockd = {
              serviceName = "dnsblockd";
              wiring = "config";
              # Dense always-on emitter (spans every few seconds) — 6h budget
              # catches the :9090-wedge class (a wedged daemon stops emitting
              # while the process stays alive) 4x faster than the 26h default
              # (2026-09-13 freshness-budget TODO). Request-driven services
              # (cv, browser-history, crush-daily) KEEP 26h: an overnight or
              # weekend without requests is healthy, not dark.
              maxAgeHours = 6;
            };
            # FLIPPED to enforced 2026-08-31: upstream 901978e (pushed) added
            # OTLP/HTTP trace export (DiscordSync pattern); flake input bumped
            # same day. Spans must now flow within the 6h budget — the sync
            # timer fires every 5 min, so 6h means ~70 missed syncs (dense
            # always-on budget, same rationale as dnsblockd above).
            bank-sync = {
              serviceName = "bank-sync";
              wiring = "env";
              maxAgeHours = 6;
            };

            # FLIPPED to enforced 2026-09-29: upstream fff1035 added
            # traceMiddleware (HTTP server spans; span name = mux route
            # pattern so spanmetrics cardinality stays bounded). Overview
            # serves traffic continuously (Gatus checks + dashboard use) —
            # 26h budget, the request-driven default.
            overview = {
              serviceName = "overview";
              wiring = "env";
              maxAgeHours = 26;
            };
            # Caddy edge spans (tracing directive on every vHost, env-wired
            # gRPC exporter). Request-driven traffic: gatus checks hit the
            # backends DIRECTLY, so spans flow on human browsing + deploy
            # smokes — 26h request-driven budget (an overnight without
            # requests is healthy, not dark; dnsblockd doctrine).
            caddy = env "caddy" 26;
            # ai-meter (2026-11-25): one OTLP/JSON GenAI span per routed call,
            # posted by the proxy's own stdlib exporter to the collector
            # (pkgs/ai-meter/traces.go). Config-key wiring (otlp_endpoint in
            # the sops-rendered config), so no env assertion. Request-driven
            # on an agent cadence: 6k-52k calls every day for 30 days with a
            # longest quiet stretch of 4h (store query 2026-11-25), so the 26h
            # request-driven budget holds with more than 6x margin. The tight
            # tripwires are the traffic-gated ai-span-export-* and
            # ai-traces-not-landing rules (_signoz-alerts.nix); this entry is
            # the 26h backstop.
            ai-meter = {
              serviceName = "ai-meter";
              wiring = "config";
              maxAgeHours = 26;
            };
            # ── Known upstream gaps (binary cannot emit yet) ──
            projects-management-automation = {
              serviceName = "projects-management-automation";
              wiring = "upstream"; # same class as overview
            };
            papdashboard = {
              serviceName = "papdashboard";
              # OTel METRICS only (prometheus registry), no trace SDK upstream.
              wiring = "upstream";
            };
            hermes = {
              serviceName = "hermes";
              # Python; opentelemetry-sdk not wired into the agent runtime.
              wiring = "upstream";
            };
          };

        # Ratchet DOWN with the registry: overview flipped to enforced
        # 2026-09-29 and verified reporting live 2026-10-10 (T1 battery:
        # signoz_traces_reporting{service="overview"} = 1).
        #
        # 4 as of 2026-10-29: projects-management-automation, papdashboard,
        # hermes, and monitor365-server — the last one MOVED here from
        # "env"/enforced, because the server process cannot initialise a
        # tracer at all (source + artefact + 40 days of empty ClickHouse
        # evidence in monitor365.nix at the registry entry). It had pinned
        # signoz_traces_missing at 1 permanently, which is worse than an
        # honest gap: a red leg nobody can ever clear. Raising the budget is
        # the conscious half of the deal — any OTHER new silent noop still
        # trips the check. LIFT: flip monitor365-server back to "env" and drop
        # this to 3 once crates/server initialises OTel upstream.
        services.signoz-coverage.maxUpstreamGaps = 4;

        assertions = map (msg: {
          assertion = false;
          message = msg;
        }) (envViolations ++ reverseViolations);

        systemd = {
          tmpfiles.rules = [
            (mkStateDir textfileDir "1777" "nobody" "nogroup")
          ];

          services.signoz-coverage-metrics = {
            description = "SigNoz telemetry coverage collector (traces freshness per registered service)";
            inherit onFailure;
            after = [ "clickhouse.service" ];
            serviceConfig = lib.mkMerge [
              # 2G (2026-12-10, was 256M): each run invokes clickhouse-client
              # 3 times (a 738 MiB binary) plus jq; page cache from the store
              # reads is charged to the cgroup, and a small budget forced
              # cold re-reads per run (unit-budget thrash, stability.md).
              # The measured heap peak stays ~100M.
              (harden {
                MemoryMax = "2G";
                # Sticky-dir rename over a foreign-owned prom (mail-relay class).
                CapabilityBoundingSet = "CAP_FOWNER";
              })
              (serviceOneshotDefaults { })
              {
                Type = "oneshot";
                ExecStart = lib.getExe coverageCollector;
                ReadWritePaths = [ textfileDir ];
                # Explicit ceiling: a wedged collection must land in onFailure
                # alerting, not sit in "activating" (global DefaultTimeoutStartSec
                # was proven phantom 2026-08-31).
                TimeoutStartSec = "3min";
              }
            ];
          };

          timers.signoz-coverage-metrics = {
            description = "Collect SigNoz coverage metrics every 5 minutes";
            wantedBy = [ "timers.target" ];
            timerConfig = {
              OnBootSec = "2min";
              OnUnitActiveSec = "5min";
            };
          };
        };
      };
    };
}
