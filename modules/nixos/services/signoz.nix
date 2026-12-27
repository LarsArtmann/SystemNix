# Runbook: docs/services/signoz.md
# SigNoz observability: ClickHouse, OTel collector, dashboards, alerts
# Auth: SigNoz CE OIDC/SAML is Enterprise-only ($4k/mo). Instead, impersonation
# mode disables all internal auth (every request = root admin). The Caddy vHost
# uses protectedVHost (Layer 2): LAN requests bypass auth (direct proxy), external
# requests require oauth2-proxy forward-auth via Pocket ID SSO.
{
  inputs,
  lib,
  ...
}:
let
  mkPackages = import ./_signoz-packages.nix { inherit inputs lib; };
in
{
  perSystem =
    {
      pkgs,
      lib,
      ...
    }:
    let
      packages = mkPackages pkgs;
    in
    {
      packages = lib.optionalAttrs pkgs.stdenv.hostPlatform.isLinux {
        inherit (packages) signoz;
        signoz-frontend = packages.frontend;
        signoz-otel-collector = packages.otelCollector;
      };
    };

  flake.nixosModules.signoz =
    {
      config,
      options,
      pkgs,
      lib,
      ...
    }:
    let
      cfg = config.services.signoz;
      packages = mkPackages pkgs;
      inherit (import ../../../lib/default.nix lib)
        harden
        mkPoolDirUnit
        serviceDefaults
        serviceOneshotDefaults
        serviceTypes
        onFailure
        onFailureP0
        mkStateDir
        ports
        ioTier
        ;
      alerts = import ./_signoz-alerts.nix {
        inherit pkgs lib inputs;
        # The ai-meter module renders its dashboard with spend-rate queries
        # derived from the price table; absent when that module is not
        # imported (the alerts module then ships the unpriced template).
        aiMeterDashboard = (config.services.ai-meter or { }).dashboard or null;
        # The Hydra rules read the hydra-metrics collector's gauges and
        # fire for good on a host that has no Hydra.
        hydraRules = config.services.hydra-ci.enable;
        # The reranker-down rule watches llama-reranker.service, a unit that
        # exists only with the reranking leg (on for hermes's Mnemosyne
        # memory since 2026-12-27).
        rerankerRules = config.services.llama-rag.reranker.enable or false;
      };
      signozScripts = import ./_signoz-scripts.nix { inherit pkgs cfg config; };
      signozMetrics = import ./_signoz-metrics.nix {
        inherit
          cfg
          pkgs
          lib
          config
          harden
          onFailure
          ports
          mkStateDir
          ;
      };
      inherit (signozScripts) waitReadyScript provisionScript;

      # Self-wiring XFS data-mount dependency: hosts that declare a
      # fileSystems."/var/lib/clickhouse" entry (evo-x2: dedicated XFS
      # partition, see hardware-configuration.nix) get clickhouse hard-gated
      # on the mount; hosts without it (VM tests, future hosts) keep the
      # plain directory behavior. This is the anti-contamination rail: with
      # the mount absent (partition missing / fs corrupt), ClickHouse refuses
      # to start instead of silently writing telemetry into the root fs
      # underneath the mountpoint.
      hasClickhouseDataMount = builtins.hasAttr "/var/lib/clickhouse" config.fileSystems;

      # ── Remote node exporter: rpi3-dns (2026-12-07) ──────────────────────
      # The Pi is the one host that cannot run a collector (886 MiB RAM, dnsblockd
      # already holds ~445 MB), so evo-x2 scrapes its node_exporter ACROSS the LAN.
      # Two structural consequences, both probe-verified 2026-12-07 against the
      # pinned collector binary:
      #  1. It gets its OWN receiver, processor chain and pipeline. The shared
      #     `metrics` pipeline ends in resourcedetection, whose `system` detector
      #     reads the COLLECTOR's host — a remote target would be stamped
      #     host.name=evo-x2.home.lan (override=false only spares attributes that
      #     already exist, and the prometheus receiver sets service.* but never
      #     host.name). The Pi pipeline sets host.name/host.arch itself.
      #  2. Its series are RENAMED node_* → rpi3_node_* (metrics_transform).
      #     PromQL label matchers cannot reference the dotted store labels
      #     (host.name/service.instance.id → 400 parser error, monitoring.md
      #     2026-08-27) and there is no `instance` label, so two hosts on the
      #     node_* namespace blend in every bare aggregation — `avg by (instance)`
      #     is `avg by ()` here. The prefix keeps every existing evo-x2 rule and
      #     panel byte-identical; the Pi's rules + dashboard use the prefix.
      piNodeExporterTarget =
        let
          piIP = config.networking.local.piIP or null;
        in
        lib.optional (piIP != null) "${piIP}:${toString ports.signoz-node-exporter}";

      # Pool-side ClickHouse backup target (clickhouse-db-backup.timer).
      # The XFS telemetry partition is invisible to btrbk by design, so this
      # is the ONLY backup leg SigNoz has — a recovery point must exist
      # before any SigNoz upgrade runs its ClickHouse schema migrations.
      chBackupDir = "/mnt/pool/backups/clickhouse";

      # ── GCP Cloud Monitoring integration ─────────────────────────────────
      # Same mechanism as SigNoz's documented GCP integration (Enterprise /
      # SigNoz Cloud UI flow), self-hosted: named `googlecloudmonitoring`
      # receiver instances in the EXISTING collector pull Cloud Monitoring
      # metrics over the public Monitoring API and land them in the local
      # metrics pipeline. Zero new services, ports, or exporters.
      #
      # Contrib-version note (source-verified 2026-09-29 against the locked
      # fork rev 29e18e65): the fork pins otel-collector-contrib v0.144.0,
      # below the v0.158.0 floor SigNoz's docs demand — but that floor
      # exists for exactly ONE fix (contrib PR #49826: CUMULATIVE metrics
      # were not marked IsMonotonic, breaking rate() on cumulative
      # counters). The DELTA conversion path (ConvertDeltaToMetrics) is
      # IDENTICAL at 0.144 and at main — delta sums are non-monotonic at
      # every version and are queried by direct aggregation, not rate().
      # Every preset below is DELTA or GAUGE kind; do NOT add CUMULATIVE
      # GCP metrics (e.g. cloudsql .../database/uptime) without either
      # switching to a standalone collector ≥ 0.158.0 or accepting broken
      # rate() on them. Auth: ADC via GOOGLE_APPLICATION_CREDENTIALS —
      # google.FindDefaultCredentials runs at receiver Start(), so an
      # UNPARSEABLE key would kill the whole collector at boot; the shipped
      # placeholder is a structurally-valid throwaway key that fails 403 at
      # scrape time instead (see docs/services/signoz-gcp-monitoring.md).
      gcpRunMetrics = [
        "run.googleapis.com/container/billable_instance_time"
        "run.googleapis.com/container/containers"
        "run.googleapis.com/request_count"
        "run.googleapis.com/request_latencies"
        "run.googleapis.com/container/network/received_bytes_count"
        "run.googleapis.com/container/network/sent_bytes_count"
      ];
      gcpFunctionsMetrics = [
        "cloudfunctions.googleapis.com/function/execution_count"
        "cloudfunctions.googleapis.com/function/execution_times"
        "cloudfunctions.googleapis.com/function/active_instances"
      ];
      gcpStorageMetrics = [
        # total_bytes / total_count are measured once per DAY by Cloud
        # Storage (repeated every 300s in between); api/network are 60s
        # samples. Kept on their own slower receiver interval.
        "storage.googleapis.com/storage/v2/total_bytes"
        "storage.googleapis.com/storage/v2/total_count"
        "storage.googleapis.com/api/request_count"
        "storage.googleapis.com/network/received_bytes_count"
      ];

      # One named receiver per project (receiver names become
      # receiver="googlecloudmonitoring/<id>" labels on the collector's own
      # otelcol_* self-metrics). Two tiers per project: a fast receiver
      # (run/functions, 300s) and a slow `-storage` receiver (1800s) —
      # the receiver's collection_interval applies to its whole metric
      # list, and polling daily-measured gauges at 300s only burns
      # Monitoring API read quota ($0.01/1k calls, 1M/month free).
      #
      # project_id is REQUIRED per receiver: upstream contrib v0.144 has no
      # ADC-credentials fallback — every API call is built as
      # "projects/" + ProjectID, and an empty value passes config validation
      # only to die FATAL at the Start()-time descriptor prefetch
      # (InvalidArgument "got: projects/" → whole collector down,
      # 2026-10-27; masked on 2026-09-29 by the placeholder key dying
      # earlier, at token fetch).
      gcpMonitoringEnabled = cfg.enable && cfg.gcpMonitoring.enable && cfg.components.otelCollector;
      gcpReceivers =
        let
          metricEntry = name: { metric_name = name; };
          mkReceiver = projectId: interval: metrics: {
            project_id = projectId;
            collection_interval = interval;
            metrics_list = map metricEntry metrics;
          };
        in
        lib.foldl' lib.mergeAttrs { } (
          lib.mapAttrsToList (
            projectId: project:
            (
              let
                fastMetrics =
                  lib.optionals project.cloudRun gcpRunMetrics
                  ++ lib.optionals project.cloudFunctions gcpFunctionsMetrics
                  ++ project.extraMetrics;
              in
              lib.optionalAttrs (fastMetrics != [ ]) {
                "googlecloudmonitoring/${projectId}" =
                  mkReceiver projectId cfg.gcpMonitoring.collectionInterval
                    fastMetrics;
              }
              // lib.optionalAttrs project.storage {
                "googlecloudmonitoring/${projectId}-storage" =
                  mkReceiver projectId cfg.gcpMonitoring.storageCollectionInterval
                    gcpStorageMetrics;
              }
            )
          ) cfg.gcpMonitoring.projects
        );

      # ClickHouse internal self-logs (system db) shipped WITHOUT TTLs on this
      # install — 52 GiB / 9.13B rows (90% of the data dir) measured 2026-08-17.
      # The two self-sampling logs collect at 1 Hz: metric_log via
      # <collect_interval_milliseconds> (default 1000) and asynchronous_metric_log
      # via <asynchronous_metrics_update_period_s> (default 1) — 56M rows/day in
      # async alone. NOTE: flush_interval_milliseconds is the WRONG knob — it
      # only batches rows into parts on disk; row volume scales with the
      # collect/update interval (verified live: flush 2000ms left the rate at
      # 1 Hz). Bound every log family to a 14-day TTL (matches btrbk root
      # snapshot retention) and halve both sampling intervals. Event-driven
      # logs (query_log, part_log, ...) keep one row per event regardless.
      # keeper_changelogs is deliberately absent: no event_date column,
      # managed by the embedded keeper itself.
      clickhouseInternalLogTtlDays = 14;
      clickhouseInternalLogs = {
        query_log = { };
        query_views_log = { };
        query_metric_log = { };
        trace_log = { };
        part_log = { };
        text_log = { };
        # metric_log is WIDE (one column per server metric, ~274 KB of column
        # metadata): MODIFY TTL would rewrite metadata past max_query_size
        # (256 KB) and ClickHouse refuses (QUERY_IS_TOO_LARGE). No config TTL
        # either — a restart-time TTL application would hit the same guard.
        # Retention for this family is partition-drop (monthly granularity) in
        # the converge script; the sampling halving comes from config.
        metric_log = {
          collectIntervalMs = 2000;
          skipTtl = true;
        };
        asynchronous_metric_log = { };
        asynchronous_insert_log = { };
        processors_profile_log = { };
        error_log = { };
        crash_log = { };
        histogram_metric_log = { };
        background_schedule_pool_log = { };
        zookeeper_connection_log = { };
        aggregated_zookeeper_log = { };
      };
      clickhouseInternalLogXml = lib.concatStrings (
        lib.mapAttrsToList (
          name: log:
          # Indentation is stripped to zero by the indented-string parser; XML
          # does not care. The flush override is appended inline on the ttl line.
          ''
            <${name}>${
              lib.optionalString (
                !(log ? skipTtl)
              ) "<ttl>event_date + INTERVAL ${toString clickhouseInternalLogTtlDays} DAY DELETE</ttl>"
            }${
              lib.optionalString (
                log ? collectIntervalMs
              ) "<collect_interval_milliseconds>${toString log.collectIntervalMs}</collect_interval_milliseconds>"
            }
            </${name}>
          '') clickhouseInternalLogs
      );

      # Ownership heal for the XFS data partition (2026-08-22 incident): the
      # migrate-clickhouse-xfs.sh runbook copies with rsync -aHAX but has NO
      # chown step — an interrupted first run left parts of the tree (e.g.
      # data/system) non-clickhouse-owned, and the server dies at metadata
      # load with `posix_stat: Permission denied` (statx needs search on every
      # parent; the owner process being denied = mis-owned PARENT dir). The
      # heal only walks; chown -R runs exclusively when a mis-owned inode
      # exists, so healthy starts pay one find pass and no mutations.
      clickhouseOwnershipHeal = pkgs.writeShellApplication {
        name = "clickhouse-xfs-ownership-heal";
        runtimeInputs = [
          pkgs.findutils
          pkgs.coreutils
        ];
        text = ''
          if offender=$(find /var/lib/clickhouse ! -user clickhouse -print -quit) && [ -n "$offender" ]; then
            echo "heal: mis-owned inode found ($offender) — chown -R clickhouse:clickhouse /var/lib/clickhouse"
            chown -R clickhouse:clickhouse /var/lib/clickhouse
          fi
        '';
      };

      # Converge EXISTING tables to the TTL above. The config XML only sets
      # the TTL at table creation (or on lucky restart semantics); tables that
      # predate it — plus zombie `<name>_N` copies left behind by unclean
      # restarts (stale, no longer written, e.g. trace_log_0..17) — never
      # expire until ALTERed. Fully-expired parts are dropped whole by TTL
      # merges (no rewrite IO), so zombie decay is cheap.
      clickhouseLogTtlScript = pkgs.writeShellApplication {
        name = "signoz-clickhouse-log-ttl";
        runtimeInputs = [ pkgs.clickhouse ];
        text = ''
          DAYS=${toString clickhouseInternalLogTtlDays}
          FAMILIES=(${lib.concatStringsSep " " (map (n: "'${n}'") (lib.attrNames clickhouseInternalLogs))})

          # clickhouse.service being "active" only means the listener exists;
          # metadata may still be loading — poll briefly before failing loud.
          ready=false
          for _attempt in $(seq 1 30); do
            if clickhouse-client --query "SELECT 1" >/dev/null 2>&1; then
              ready=true
              break
            fi
            sleep 2
          done
          if [ "$ready" != true ]; then
            echo "FAIL: clickhouse-server did not answer SELECT 1 within 60s" >&2
            exit 1
          fi

          tables_in_family() {
            clickhouse-client --query "SELECT name FROM system.tables WHERE database = 'system' AND name LIKE '$1%' ORDER BY name"
          }

          engine_of() {
            clickhouse-client --query "SELECT engine_full FROM system.tables WHERE database = 'system' AND name = '$1'"
          }

          has_target_ttl() {
            [[ "$(engine_of "$1")" =~ toIntervalDay\($DAYS\) ]]
          }

          # Permanently read-only tables are crash-recovery leftovers (the
          # flag cannot be cleared via SQL; TTL merges and ALTERs refuse).
          # Detected from the ALTER error itself — system.tables has no
          # readonly column in 26.7 — and reported for a human DROP decision
          # instead of failing the run.
          readonly_tables=""
          is_known_readonly() {
            [[ "$readonly_tables" =~ system\.$1( |$) ]]
          }

          partition_tables=""
          is_partition_managed() {
            [[ "$partition_tables" =~ system\.$1( |$) ]]
          }

          changed=0
          unchanged=0
          partition_managed=""
          readonly_skipped=""
          for family in "''${FAMILIES[@]}"; do
            while IFS= read -r table; do
              [ -z "$table" ] && continue
              if has_target_ttl "$table"; then
                unchanged=$((unchanged + 1))
                continue
              fi
              # max_execution_time=0: the default profile may cap sessions;
              # MODIFY TTL can queue behind TTL merges triggered by earlier
              # ALTERs in this same pass (exclusive table lock) — cancel-type
              # errors are transient, so retry a few times before failing.
              error=""
              attempt=0
              while [ "$attempt" -lt 3 ]; do
                attempt=$((attempt + 1))
                error=$(clickhouse-client --max_execution_time 0 --query "ALTER TABLE system.$table MODIFY TTL event_date + INTERVAL $DAYS DAY DELETE" 2>&1) && error=""
                if [ -z "$error" ]; then
                  break
                fi
                if [[ "$error" =~ QUERY_WAS_CANCELLED ]] && [ "$attempt" -lt 3 ]; then
                  echo "system.$table: ALTER cancelled (lock contention with fresh TTL merges), retry $attempt/3"
                  sleep 10
                else
                  break
                fi
              done
              if [ -z "$error" ]; then
                echo "system.$table: applying $DAYS-day TTL"
                changed=$((changed + 1))
                continue
              fi
              if [[ "$error" =~ QUERY_IS_TOO_LARGE ]]; then
                # Wide table (column per metric): metadata rewrite is refused.
                # Fall back to monthly partition drops — whole partitions older
                # than the retention window are unlinked without any metadata
                # change and without rewriting surviving parts.
                echo "system.$table: metadata too large for MODIFY TTL — using monthly partition drops"
                cutoff=$(date -d "-$DAYS days" +%Y%m)
                dropped=0
                while IFS= read -r partition; do
                  [ -z "$partition" ] && continue
                  if [ "$partition" -lt "$cutoff" ]; then
                    clickhouse-client --query "ALTER TABLE system.$table DROP PARTITION '$partition'"
                    echo "system.$table: dropped partition $partition"
                    dropped=$((dropped + 1))
                  fi
                done < <(clickhouse-client --query "SELECT DISTINCT partition FROM system.parts WHERE database = 'system' AND table = '$table' AND active ORDER BY partition")
                partition_managed="$partition_managed system.$table($dropped)"
                partition_tables="$partition_tables system.$table"
                continue
              fi
              if [[ "$error" =~ TABLE_IS_PERMANENTLY_READ_ONLY ]]; then
                readonly_tables="$readonly_tables system.$table"
                readonly_skipped="$readonly_skipped system.$table"
                continue
              fi
              echo "FAIL: ALTER TABLE system.$table MODIFY TTL: $error" >&2
              exit 1
            done < <(tables_in_family "$family")
          done

          # Convergence assertion (fail-closed): after the ALTER pass, no
          # table in any family may lack the target TTL. Wide partition-managed
          # tables are re-tried (and re-fall-back) on every run — that is their
          # recurring retention mechanism — so they must NOT appear here.
          missing=""
          for family in "''${FAMILIES[@]}"; do
            while IFS= read -r table; do
              [ -z "$table" ] && continue
              if is_known_readonly "$table"; then
                continue
              fi
              if is_partition_managed "$table"; then
                continue
              fi
              if ! has_target_ttl "$table"; then
                missing="$missing system.$table"
              fi
            done < <(tables_in_family "$family")
          done
          if [ -n "$missing" ]; then
            echo "FAIL: tables without $DAYS-day TTL:$missing" >&2
            exit 1
          fi

          echo "clickhouse internal log TTLs converged: $changed altered, $unchanged already at $DAYS days, partition-managed:$partition_managed"
          if [ -n "$readonly_skipped" ]; then
            echo "WARNING: permanently read-only tables skipped (crash-recovery leftovers; consider DROP):$readonly_skipped"
          fi
        '';
      };

      # Converges metrics/traces/logs retention to cfg.retentionDays through
      # SigNoz's settings API (repo file: fixture-tested by
      # checks.signoz-retention-selftest, no deploy is its first run).
      retentionScript = pkgs.writeShellApplication {
        name = "signoz-retention";
        runtimeInputs = [
          pkgs.curl
          pkgs.jq
          pkgs.clickhouse
        ];
        text = builtins.readFile ../../../scripts/signoz-retention.sh;
      };
      retentionDaysOption =
        signal:
        lib.mkOption {
          type = lib.types.ints.positive;
          default = 90;
          description = "Days of ${signal} to keep in ClickHouse";
        };
    in
    {
      options.services.signoz = {
        enable = lib.mkEnableOption "SigNoz observability platform";

        settings = lib.mkOption {
          type = lib.types.submodule {
            options = {
              clickhouse = {
                url = lib.mkOption {
                  type = lib.types.str;
                  default = "tcp://127.0.0.1:${toString ports.signoz-clickhouse}";
                  description = "ClickHouse connection URL";
                };
                database = lib.mkOption {
                  type = lib.types.str;
                  default = "signoz_metrics";
                  description = "ClickHouse database for metrics";
                };
                tracesDatabase = lib.mkOption {
                  type = lib.types.str;
                  default = "signoz_traces";
                  description = "ClickHouse database for traces";
                };
                logsDatabase = lib.mkOption {
                  type = lib.types.str;
                  default = "signoz_logs";
                  description = "ClickHouse database for logs";
                };
              };
              queryService = {
                port = serviceTypes.servicePort ports.signoz "Port for the SigNoz query service web UI and API";
                host = lib.mkOption {
                  type = lib.types.str;
                  default = "127.0.0.1";
                  description = "Bind address for the query service";
                };
                dataDir = lib.mkOption {
                  type = lib.types.str;
                  default = "/var/lib/signoz";
                  description = "Data directory for the query service (runtime path, not copied to store)";
                };
              };
              collector = {
                port = serviceTypes.servicePort ports.signoz-otlp-grpc "OTLP gRPC receiver port";
                httpPort = serviceTypes.servicePort ports.signoz-otlp-http "OTLP HTTP receiver port";
                host = lib.mkOption {
                  type = lib.types.str;
                  default = "127.0.0.1";
                  description = "Bind address for the OTLP receivers";
                };
              };
            };
          };
          default = { };
          description = "SigNoz service settings (ClickHouse, query service, collector)";
        };

        components = lib.mkOption {
          type = lib.types.submodule {
            options = {
              queryService = lib.mkEnableOption "query service" // {
                default = true;
              };
              otelCollector = lib.mkEnableOption "OTel collector" // {
                default = true;
              };
              clickhouse = lib.mkEnableOption "managed ClickHouse" // {
                default = true;
              };
              nodeExporter = lib.mkEnableOption "Prometheus node exporter" // {
                default = true;
              };
              journaldLogs = lib.mkEnableOption "journald log collection via OTel receiver" // {
                default = true;
              };
            };
          };
          default = { };
          description = "Toggle individual SigNoz stack components";
        };

        gcpMonitoring = lib.mkOption {
          type = lib.types.submodule {
            options = {
              enable = lib.mkEnableOption ''
                GCP Cloud Monitoring scraping via googlecloudmonitoring
                receivers on the existing SigNoz collector (self-hosted
                variant of SigNoz's documented GCP integration; see
                docs/services/signoz-gcp-monitoring.md for the service
                account + key runbook)'';

              collectionInterval = lib.mkOption {
                type = lib.types.strMatching "[0-9]+(s|m|h)";
                default = "300s";
                description = "Scrape interval for Cloud Run / Cloud Functions metrics (Monitoring API minimum is 60s; GCP samples most metrics at 60s)";
              };

              storageCollectionInterval = lib.mkOption {
                type = lib.types.strMatching "[0-9]+(s|m|h)";
                default = "1800s";
                description = "Separate, slower interval for Cloud Storage metrics (bucket bytes/objects are measured once per day by GCP)";
              };

              projects = lib.mkOption {
                type =
                  with lib.types;
                  attrsOf (submodule {
                    options = {
                      cloudRun = lib.mkEnableOption "Cloud Run service metrics (request_count, latencies, billable instance time, network)";
                      cloudFunctions = lib.mkEnableOption "Cloud Functions metrics (execution_count, execution_times, active_instances)";
                      storage = lib.mkEnableOption "Cloud Storage metrics on the slow receiver interval (bucket bytes, object count, API traffic, upload bytes)";
                      extraMetrics = lib.mkOption {
                        type = listOf str;
                        default = [ ];
                        description = "Additional Cloud Monitoring metric names for this project's fast receiver (full catalog: cloud.google.com/monitoring/api/metrics_gcp). DELTA/GAUGE kinds only — see the CUMULATIVE warning in the module source";
                      };
                    };
                  });
                default = { };
                description = "GCP projects to scrape, keyed by project id, with per-service metric presets (source of truth for what exists: the Google-Cloud-Inventory reports)";
              };
            };
          };
          default = { };
          description = "GCP Cloud Monitoring integration for the SigNoz collector";
        };

        retentionDays = lib.mkOption {
          type = lib.types.submodule {
            options = {
              logs = retentionDaysOption "logs";
              traces = retentionDaysOption "traces";
              metrics = retentionDaysOption "metrics";
            };
          };
          default = { };
          description = "Retention per signal, in days. Applied by signoz-retention.service through SigNoz's settings API and verified against the ClickHouse table TTLs; existing data ramps to the new value instead of being rewritten";
        };
      };

      config = lib.mkMerge [
        (lib.mkIf cfg.enable (
          lib.mkMerge [
            {
              users.users.signoz = {
                isSystemUser = true;
                group = "signoz";
                home = cfg.settings.queryService.dataDir;
                createHome = true;
              };
              users.groups.signoz = { };
              # mount-gating-audit exception (2026-11-03): clickhouse-server
              # carries `-${chBackupDir}` because ClickHouse must start on a
              # pool-less host, and a `-` entry is the ONLY way systemd can
              # express a conditionally-present write hole. That choice has a
              # known residual: `-` tolerates ENOENT but NOT ENODEV, so a
              # FAILED /mnt/pool mount (not merely an absent one) would abort
              # the server's namespace setup with 226/NAMESPACE. Accepted
              # deliberately — the alternative (a hard ReadWritePaths entry)
              # makes a detached DAS block the whole observability stack.
              services.mount-gating-audit.allowUnits = [ "clickhouse" ];
              systemd.targets.signoz = {
                description = "SigNoz observability stack";
                wantedBy = [ "multi-user.target" ];
              };
              systemd.tmpfiles.rules = [
                (mkStateDir cfg.settings.queryService.dataDir "0755" "signoz" "signoz")
              ];

              environment.etc."signoz/signoz.yaml".text = lib.generators.toYAML { } {
                gateway = {
                  url = "http://${cfg.settings.queryService.host}:${toString cfg.settings.queryService.port}";
                };
                telemetrystore = {
                  provider = "clickhouse";
                  clickhouse = {
                    dsn = cfg.settings.clickhouse.url;
                    cluster = "default";
                  };
                };
                sqlstore = {
                  provider = "sqlite";
                  sqlite = {
                    path = "${cfg.settings.queryService.dataDir}/signoz.db";
                    mode = "wal";
                    busy_timeout = "10s";
                  };
                };
                web = {
                  # Static frontend (flake input -> pnpm/rolldown-vite build ->
                  # $out/share/signoz/web, symlinked to /etc/signoz/web below).
                  # The Go binary templates [[.BaseHref]]/[[.Settings]] into
                  # index.html at startup and serves SPA fallbacks itself.
                  enabled = true;
                };
                alertmanager = {
                  signoz = {
                    # Base URL baked into fired alerts (ruleSource label → the
                    # links Discord messages show). SigNoz defaults to
                    # http://localhost:8080, which is useless from Discord.
                    external_url = "https://signoz.${config.networking.domain}";
                  };
                };
                instrumentation = {
                  logs.level = "info";
                  metrics.enabled = false;
                };
              };
            }

            (lib.mkIf cfg.components.clickhouse {
              services.clickhouse.enable = true;
              services.clickhouse.extraServerConfig = ''
                <clickhouse>
                  <background_schedule_pool_size>8</background_schedule_pool_size>
                  <background_buffer_flush_schedule_pool_size>4</background_buffer_flush_schedule_pool_size>
                  <background_move_pool_size>2</background_move_pool_size>
                  <background_fetches_pool_size>1</background_fetches_pool_size>
                  # Halves the asynchronous metrics sampling rate (1 Hz -> 0.5 Hz):
                  # this is what drives asynchronous_metric_log row volume (one row
                  # per metric per update tick, ~750 metrics = 56M rows/day at 1s).
                  # Also makes the /metrics prometheus endpoint up to 2s stale —
                  # invisible at 15s+ scrape intervals.
                  <asynchronous_metrics_update_period_s>2</asynchronous_metrics_update_period_s>
                  # Native BACKUP/RESTORE (clickhouse-db-backup.timer, 03:00):
                  # the 'File' backup destination is refused unless its path is
                  # listed here (backups.allowed_path, default = NOTHING
                  # allowed, BAD_ARGUMENTS — live-probed 2026-09-23). This is
                  # the single legal destination, owned by the backup units
                  # below; the existing restartTriggers cover this file.
                  <backups>
                    <allowed_path>${chBackupDir}</allowed_path>
                  </backups>
                ${clickhouseInternalLogXml}
                  <prometheus>
                    <endpoint>/metrics</endpoint>
                    <port>${toString ports.signoz-clickhouse-metrics}</port>
                    <metrics>true</metrics>
                    <events>true</events>
                    <asynchronous_metrics>true</asynchronous_metrics>
                  </prometheus>
                  <keeper_server>
                    <tcp_port>${toString ports.signoz-clickhouse-keeper}</tcp_port>
                    <server_id>1</server_id>
                    <log_storage_path>/var/lib/clickhouse/coordination/log</log_storage_path>
                    <snapshot_storage_path>/var/lib/clickhouse/coordination/snapshots</snapshot_storage_path>
                    <raft_configuration>
                      <server>
                        <id>1</id>
                        <hostname>localhost</hostname>
                        <port>${toString ports.signoz-clickhouse-raft}</port>
                      </server>
                    </raft_configuration>
                  </keeper_server>
                  <zookeeper>
                    <node>
                      <host>localhost</host>
                      <port>${toString ports.signoz-clickhouse-keeper}</port>
                    </node>
                  </zookeeper>
                </clickhouse>
              '';
              services.clickhouse.extraUsersConfig = ''
                <clickhouse>
                  <profiles>
                    <default>
                      <max_threads>2</max_threads>
                    </default>
                  </profiles>
                </clickhouse>
              '';
              systemd.tmpfiles.rules = [
                (mkStateDir "/var/log/clickhouse-server" "0755" "clickhouse" "clickhouse")
              ];
              systemd.services.clickhouse = {
                # P0: Discord page alongside the desktop toast — the SigNoz
                # backend's death must not depend on the desktop session.
                onFailure = onFailureP0;
                startLimitBurst = 5;
                startLimitIntervalSec = 300;
                # extraServerConfig lands as an etc file; the nixpkgs module has
                # no restartTriggers for it, so config edits (e.g. the prometheus
                # metrics endpoint) deploys silently inert until a manual restart.
                restartTriggers = [
                  config.environment.etc."clickhouse-server/config.d/200-nixos-module-extra-config.xml".source
                ];
                # Only when the host declares the dedicated data mount (see
                # hasClickhouseDataMount above). RequiresMountsFor adds
                # Requires=+After= on var-lib-clickhouse.mount; the Condition
                # is evaluated after those dependencies are up, so the path is
                # a mountpoint exactly when the mount succeeded. Belt AND
                # suspenders: either one alone has a hole (Requires without
                # the Condition tolerates a leftover plain dir if the mount
                # unit were masked; the Condition alone doesn't order).
                unitConfig = lib.optionalAttrs hasClickhouseDataMount {
                  RequiresMountsFor = "/var/lib/clickhouse";
                  ConditionPathIsMountPoint = "/var/lib/clickhouse";
                };
                serviceConfig = lib.mkMerge [
                  (harden {
                    MemoryMax = "6G";
                    ReadWritePaths = [
                      "/var/lib/clickhouse"
                      "/var/log/clickhouse-server"
                      # Native BACKUP writes from INSIDE this server process,
                      # so the pool leaf must be writable here. "-" = systemd
                      # ignores the entry when the path is absent (pool
                      # detached) instead of aborting the unit 226/NAMESPACE
                      # — ClickHouse must start pool-less; a detached DAS
                      # fails only the backup unit (its own RequiresMountsFor),
                      # never the server. The mount-gating audit's /mnt/
                      # prefix deliberately does not match "-"-prefixed
                      # optional entries.
                      "-${chBackupDir}"
                    ];
                  })
                  (serviceDefaults { })
                  ioTier.heavyDB
                  # Root-escape (`+`) ExecStartPre: the ownership heal runs as
                  # PID-1 privileges (harden{}'s empty CapabilityBoundingSet
                  # would EPERM chown inside the sandbox). Gated on the XFS
                  # mount host — the plain-state-dir hosts need no heal.
                  (lib.optionalAttrs hasClickhouseDataMount {
                    ExecStartPre = [ "+${lib.getExe clickhouseOwnershipHeal}" ];
                  })
                ];
              };

              systemd.services.signoz-clickhouse-log-ttl = {
                description = "ClickHouse internal log TTL convergence (14d retention, incl. zombie _N tables)";
                after = [ "clickhouse.service" ];
                wants = [ "clickhouse.service" ];
                # Re-converge whenever clickhouse restarts (incl. config-triggered
                # restarts via its restartTriggers).
                partOf = [ "clickhouse.service" ];
                inherit onFailure;
                wantedBy = [ "multi-user.target" ];
                startLimitBurst = 5;
                startLimitIntervalSec = 300;
                # NO restartTriggers here: on a oneshot+RemainAfterExit unit
                # switch-to-configuration IGNORES them (deploy-restart-audit
                # class) — convergence rides on partOf=clickhouse.service +
                # the daily 04:20 timer below.
                serviceConfig = lib.mkMerge [
                  (harden { MemoryMax = "256M"; })
                  {
                    Type = "oneshot";
                    RemainAfterExit = true;
                  }
                ];
                script = lib.getExe clickhouseLogTtlScript;
              };

              # Recurring retention: TTL families self-manage via background
              # TTL merges, but the wide partition-managed tables (metric_log)
              # only drop old months when this runs — hence a daily timer,
              # staggered clear of the 01:00-04:00 backup window.
              systemd.timers.signoz-clickhouse-log-ttl = {
                description = "Daily ClickHouse internal log retention pass";
                wantedBy = [ "timers.target" ];
                timerConfig = {
                  OnCalendar = "04:20";
                  Persistent = true;
                  Unit = "signoz-clickhouse-log-ttl.service";
                };
              };

              # ── Nightly ClickHouse backup onto the HDD pool ───────────────────
              # Native server-side BACKUP (consistent, restorable via RESTORE)
              # of everything EXCEPT the system db. EXCEPT DATABASES — not an
              # explicit database list — so a FUTURE SigNoz database (signoz_meter
              # appeared 2026) is captured automatically. Live-measured
              # 2026-09-23: signoz dbs ≈ 3.7 GiB on disk vs system ≈ 25 GiB of
              # TTL-rotated internal logs (rebuildable, never worth backing up)
              # and INFORMATION_SCHEMA (virtual). Directory-mode File()
              # destination: no archive extension → ClickHouse writes a plain
              # backup directory; a failed run cleans its partial dir
              # server-side (backups.remove_backup_files_after_failure).
              # Pool leaf via the cv/miniflux dir-oneshot shape; the
              # .last_success sentinel feeds backup-coordination (a dir-style
              # backup has no single dump file to stat).
              systemd.services.clickhouse-db-backup-dir = mkPoolDirUnit {
                description = "Create ClickHouse backup directory on the HDD pool";
                directory = chBackupDir;
                owner = "clickhouse";
              };

              systemd.services.clickhouse-db-backup = {
                description = "ClickHouse backup (native BACKUP ALL except system db)";
                after = [
                  "clickhouse.service"
                  "clickhouse-db-backup-dir.service"
                ];
                wants = [
                  "clickhouse.service"
                  "clickhouse-db-backup-dir.service"
                ];
                # Detached DAS fails the run as a clean dependency error,
                # never 226/NAMESPACE (btrbk doctrine).
                unitConfig.RequiresMountsFor = [ chBackupDir ];
                inherit onFailure;
                startLimitBurst = 5;
                startLimitIntervalSec = 300;
                serviceConfig = lib.mkMerge [
                  {
                    Type = "oneshot";
                    User = "clickhouse";
                    Group = "clickhouse";
                    # ~4 GiB of part files onto the HDD pool plus the
                    # metadata-consistency loop: the global 3min
                    # DefaultTimeoutStartSec is too tight.
                    TimeoutStartSec = "30min";
                    ExecStart = pkgs.writeShellScript "clickhouse-db-backup" ''
                      set -euo pipefail
                      # Type=exec clickhouse is "active" before its listener
                      # binds; a boot catch-up (Persistent timer) can race the
                      # first server start — wait for it to answer.
                      ready=0
                      for _ in $(seq 1 30); do
                        if ${config.services.clickhouse.package}/bin/clickhouse-client --query "SELECT 1" >/dev/null 2>&1; then
                          ready=1
                          break
                        fi
                        sleep 2
                      done
                      if [ "$ready" -ne 1 ]; then
                        echo "clickhouse-db-backup: server did not answer SELECT 1 within 60s" >&2
                        exit 1
                      fi
                      ts="$(date -u +%Y%m%dT%H%M%SZ)"
                      dst="${chBackupDir}/clickhouse-$ts"
                      # A run dir is a backup only once the server finished
                      # writing it, so the BACKUP lands under a name that
                      # no restore or retention pass mistakes for one.
                      tmp="$dst.incomplete"
                      rm -rf -- "${chBackupDir}"/clickhouse-*.incomplete
                      trap 'rm -rf -- "$tmp"' EXIT
                      trap 'exit 143' INT TERM
                      # The BACKUP executes INSIDE the server process; this
                      # unit only triggers it and owns the exit code. A good
                      # run takes 101-257 s, so the client's 300 s receive
                      # timeout gave up on every storm night (exit 159 on 3
                      # of 8 nights); 1500 s stays under the unit's 30 min.
                      ${config.services.clickhouse.package}/bin/clickhouse-client --receive_timeout=1500 --query "BACKUP ALL EXCEPT DATABASES system, INFORMATION_SCHEMA, information_schema TO File('$tmp')"
                      mv -- "$tmp" "$dst"
                      touch ${chBackupDir}/.last_success
                      # Retention: keep the 3 newest run dirs (UTC-timestamp
                      # names sort lexicographically; tail reads all input —
                      # no head-SIGPIPE under pipefail).
                      find ${chBackupDir} -maxdepth 1 -type d -name 'clickhouse-*' ! -name '*.incomplete' | sort -r | tail -n +4 | xargs -r rm -rf --
                      echo "clickhouse-db-backup: wrote $dst"
                    '';
                    ReadWritePaths = [ chBackupDir ];
                  }
                  (serviceOneshotDefaults { })
                  ioTier.background
                ];
              };

              systemd.timers.clickhouse-db-backup = {
                description = "Nightly ClickHouse backup";
                wantedBy = [ "timers.target" ];
                after = [ "mnt-pool.mount" ];
                timerConfig = {
                  # 03:00 — inside the 01:00-04:00 dump-backup window, clear of
                  # paperless-db (02:00), browser-history (02:15), miniflux
                  # (02:45), cv (03:17), forgejo (03:30).
                  OnCalendar = "*-*-* 03:00:00";
                  RandomizedDelaySec = "10min";
                  Persistent = true;
                };
              };

              # ── Dedicated XFS data mount monitoring (buildcache pattern) ──────
              # The XFS filesystem at /var/lib/clickhouse is invisible to
              # btrfs-health metrics by design; these gauges close that hole.
              # Fail-closed: the .prom file is written on EVERY run (a dead/
              # absent mount flips clickhouse_xfs_mounted to 0 → Gatus alerts),
              # and "mounted" gates on REAL I/O, not mount-table presence —
              # a zombie VFS entry (stale major:minor after device churn)
              # satisfies findmnt while every read EIOs.
              systemd.services.clickhouse-xfs-metrics = lib.mkIf hasClickhouseDataMount (
                let
                  textfileDir = "/var/lib/prometheus-node-exporter/textfile_collectors";
                  mnt = "/var/lib/clickhouse";
                  usageThresholdPercent = 85;
                in
                {
                  description = "ClickHouse XFS data mount Prometheus metrics (mount, usage)";
                  startLimitBurst = 3;
                  startLimitIntervalSec = 300;
                  inherit onFailure;
                  path = [
                    pkgs.util-linux
                    pkgs.coreutils
                    pkgs.gnugrep
                  ];
                  serviceConfig = lib.mkMerge [
                    {
                      Type = "oneshot";
                      User = "root";
                    }
                    (harden {
                      ReadWritePaths = [ textfileDir ];
                      # Sticky-dir rename over a foreign-owned prom (mail-relay
                      # 2026-09-02..06 class).
                      CapabilityBoundingSet = "CAP_FOWNER";
                      MemoryMax = "128M";
                    })
                    (serviceOneshotDefaults { })
                  ];
                  script = ''
                    set -eu
                    OUT="${textfileDir}/clickhouse-xfs.prom"
                    # Unique tmp per run (mktemp): a fixed .tmp name collides with
                    # stale foreign-owned leftovers in the sticky 1777 textfile
                    # dir (mail-relay 2026-09-02..06 outage class).
                    mkdir -p "${textfileDir}"
                    TMP="$(mktemp "${textfileDir}/clickhouse-xfs.prom.XXXXXX")"
                    chmod 644 "$TMP"
                    trap 'rm -f "$TMP"' EXIT
                    mnt="${mnt}"
                    threshold=${toString usageThresholdPercent}

                    mounted=0
                    fstype=""
                    if
                      findmnt -n -o TARGET "$mnt" 2>/dev/null | grep -qx "$mnt" \
                        && timeout 15 ls -A "$mnt" >/dev/null 2>&1
                    then
                      mounted=1
                      fstype="$(findmnt -no FSTYPE "$mnt" 2>/dev/null || echo unknown)"
                    fi

                    usage=0
                    over=0
                    free_bytes=0
                    total_bytes=0
                    if [ "$mounted" = 1 ]; then
                      usage="$(df --output=pcent "$mnt" | tail -n1 | tr -dc '0-9')"
                      free_bytes="$(df -B1 --output=avail "$mnt" | tail -n1 | tr -dc '0-9')"
                      total_bytes="$(df -B1 --output=size "$mnt" | tail -n1 | tr -dc '0-9')"
                      if [ "''${usage:-0}" -ge "$threshold" ] 2>/dev/null; then
                        over=1
                      fi
                    fi

                    # xfs_mounted doubles as the "is actually XFS" signal: the
                    # check is written as a separate gauge so a misconfigured
                    # mount (wrong fs on the partition) is distinguishable from
                    # a dead one.
                    is_xfs=0
                    if [ "$fstype" = "xfs" ]; then
                      is_xfs=1
                    fi

                    mkdir -p "${textfileDir}"
                    cat > "$TMP" <<METRICS
                    # HELP clickhouse_xfs_mounted 1 if the ClickHouse data mount is mounted and answering I/O, 0 otherwise
                    # TYPE clickhouse_xfs_mounted gauge
                    clickhouse_xfs_mounted ''${mounted}
                    # HELP clickhouse_xfs_is_xfs 1 if the mounted filesystem type is xfs (0 = wrong fs or unmounted)
                    # TYPE clickhouse_xfs_is_xfs gauge
                    clickhouse_xfs_is_xfs ''${is_xfs}
                    # HELP clickhouse_xfs_usage_percent ClickHouse data filesystem usage percentage (0-100)
                    # TYPE clickhouse_xfs_usage_percent gauge
                    clickhouse_xfs_usage_percent ''${usage}
                    # HELP clickhouse_xfs_usage_over_threshold 1 if usage >= ${toString usageThresholdPercent}%
                    # TYPE clickhouse_xfs_usage_over_threshold gauge
                    clickhouse_xfs_usage_over_threshold ''${over}
                    # HELP clickhouse_xfs_free_bytes Free bytes on the ClickHouse data filesystem
                    # TYPE clickhouse_xfs_free_bytes gauge
                    clickhouse_xfs_free_bytes ''${free_bytes}
                    # HELP clickhouse_xfs_total_bytes Total bytes on the ClickHouse data filesystem
                    # TYPE clickhouse_xfs_total_bytes gauge
                    clickhouse_xfs_total_bytes ''${total_bytes}
                    METRICS
                    mv "$TMP" "$OUT"
                  '';
                }
              );

              systemd.timers.clickhouse-xfs-metrics = lib.mkIf hasClickhouseDataMount {
                description = "Collect ClickHouse XFS data mount metrics every 5 minutes";
                wantedBy = [ "timers.target" ];
                timerConfig = {
                  OnBootSec = "2min";
                  OnUnitActiveSec = "5min";
                  Persistent = true;
                };
              };
            })

            (lib.mkIf cfg.components.queryService {
              systemd.services.signoz = {
                description = "SigNoz Observability Platform";
                after = lib.optional cfg.components.clickhouse "clickhouse.service";
                requires = lib.optional cfg.components.clickhouse "clickhouse.service";
                # P0: Discord page alongside the desktop toast (the rules
                # engine cannot page for its own death — direct webhook).
                onFailure = onFailureP0;
                wantedBy = [ "signoz.target" ];
                startLimitBurst = 5;
                startLimitIntervalSec = 300;
                # The rules engine bakes external_url into every rule object at
                # construction (startup); without this trigger signoz.yaml
                # changes never apply — the 2026-08-16 ruleSource=localhost bug
                # was exactly this: config deployed, process never restarted.
                # The web dist is also read/indexed at startup only.
                restartTriggers = [
                  config.environment.etc."signoz/signoz.yaml".source
                  config.environment.etc."signoz/web".source
                ];
                serviceConfig = lib.mkMerge [
                  {
                    Type = "simple";
                    User = "signoz";
                    Group = "signoz";
                    WorkingDirectory = cfg.settings.queryService.dataDir;
                    ExecStart =
                      let
                        wrapper = pkgs.writeShellApplication {
                          name = "signoz-wrapper";
                          runtimeInputs = [ pkgs.openssl ];
                          text = ''
                            # Impersonation mode: all requests treated as root admin.
                            # Auth is enforced by Caddy protectedVHost (Layer 2):
                            # LAN bypass + external oauth2-proxy forward-auth.
                            export SIGNOZ_IDENTN_IMPERSONATION_ENABLED=true
                            export SIGNOZ_IDENTN_TOKENIZER_ENABLED=false
                            export SIGNOZ_IDENTN_APIKEY_ENABLED=false
                            export SIGNOZ_USER_ROOT_ENABLED=true
                            export SIGNOZ_USER_ROOT_EMAIL="admin@${config.networking.domain}"
                            export SIGNOZ_USER_ROOT_ORG_NAME="default"
                            ROOT_PW_FILE="${cfg.settings.queryService.dataDir}/root-password"
                            if [ ! -f "$ROOT_PW_FILE" ]; then
                              openssl rand -base64 48 > "$ROOT_PW_FILE"
                              chmod 400 "$ROOT_PW_FILE"
                            fi
                            SIGNOZ_USER_ROOT_PASSWORD="$(cat "$ROOT_PW_FILE")"
                            export SIGNOZ_USER_ROOT_PASSWORD
                            exec ${lib.getExe packages.signoz} server --config /etc/signoz/signoz.yaml
                          '';
                        };
                      in
                      "${lib.getExe wrapper}";
                    ExecStartPost = "${lib.getExe pkgs.curl} -sf --max-time 3 --retry 30 --retry-delay 1 --retry-all-errors http://${cfg.settings.queryService.host}:${toString cfg.settings.queryService.port}/api/v1/version";
                    TimeoutStartSec = "3min";
                    ExecStartPre =
                      let
                        clearMigrationLock = pkgs.writeShellApplication {
                          name = "signoz-clear-migration-lock";
                          runtimeInputs = [ pkgs.sqlite ];
                          text = ''
                            sqlite3 '${cfg.settings.queryService.dataDir}/signoz.db' 'DELETE FROM migration_lock;' 2>/dev/null || true
                          '';
                        };
                      in
                      "${lib.getExe clearMigrationLock}";
                  }
                  (harden {
                    MemoryMax = lib.mkForce "1536M";
                    ReadWritePaths = [ cfg.settings.queryService.dataDir ];
                  })
                  (serviceDefaults { RestartSec = "10"; })
                  ioTier.background
                  {
                    Environment = [ "GOMEMLIMIT=1152MiB" ];
                  }
                ];
              };

              systemd.services.signoz-provision = {
                description = "SigNoz Provisioning — deploy alert rules, channels, and dashboards";
                after = [ "signoz.service" ];
                wants = [ "signoz.service" ];
                inherit onFailure;
                wantedBy = [ "signoz.service" ];
                path = [
                  pkgs.curl
                  pkgs.jq
                  pkgs.coreutils
                ];
                restartTriggers = [
                  (lib.getExe provisionScript)
                ]
                ++ lib.catAttrs "source" (lib.attrValues alerts.rules)
                ++ lib.catAttrs "source" (lib.attrValues alerts.dashboards);
                serviceConfig = lib.mkMerge [
                  (harden {
                    MemoryMax = "512M";
                    ReadWritePaths = [ cfg.settings.queryService.dataDir ];
                  })
                  {
                    Type = "oneshot";
                    RemainAfterExit = true;
                  }
                ];
                preStart = lib.getExe waitReadyScript;
                script = lib.getExe provisionScript;
              };

              # Retention converger: metrics/traces/logs TTL -> cfg.retentionDays
              # through SigNoz's settings API plus the tables that API does not
              # know. Runs with signoz (wantedBy) and daily (drift from a
              # SigNoz upgrade re-seeding a migrator default).
              systemd.services.signoz-retention = {
                description = "SigNoz retention convergence (metrics/traces/logs to services.signoz.retentionDays)";
                after = [
                  "signoz.service"
                  "signoz-collector.service"
                ];
                wants = [ "signoz.service" ];
                partOf = [ "signoz.service" ];
                inherit onFailure;
                wantedBy = [ "signoz.service" ];
                restartTriggers = [ (lib.getExe retentionScript) ];
                # NO RemainAfterExit: an active (exited) oneshot ignores its
                # timer, so the daily pass below would never run.
                serviceConfig = lib.mkMerge [
                  (harden { MemoryMax = "256M"; })
                  {
                    Type = "oneshot";
                    Environment = [
                      "SIGNOZ_URL=http://${cfg.settings.queryService.host}:${toString cfg.settings.queryService.port}"
                      "DB_METRICS=${cfg.settings.clickhouse.database}"
                      "DB_TRACES=${cfg.settings.clickhouse.tracesDatabase}"
                      "DB_LOGS=${cfg.settings.clickhouse.logsDatabase}"
                      "RETENTION_DAYS_METRICS=${toString cfg.retentionDays.metrics}"
                      "RETENTION_DAYS_TRACES=${toString cfg.retentionDays.traces}"
                      "RETENTION_DAYS_LOGS=${toString cfg.retentionDays.logs}"
                    ];
                  }
                  (serviceOneshotDefaults { })
                  ioTier.background
                ];
                preStart = lib.getExe waitReadyScript;
                script = lib.getExe retentionScript;
              };

              systemd.timers.signoz-retention = {
                description = "Daily SigNoz retention convergence pass";
                wantedBy = [ "timers.target" ];
                timerConfig = {
                  OnCalendar = "04:35";
                  Persistent = true;
                  Unit = "signoz-retention.service";
                };
              };

              environment.etc =
                alerts.rules
                // alerts.dashboards
                // {
                  "signoz/web".source = "${packages.frontend}/share/signoz/web";
                };
            })

            signozMetrics

            (lib.mkIf cfg.components.otelCollector {
              users.groups.systemd-journal-member = lib.mkIf cfg.components.nodeExporter { };
              systemd.services.signoz-collector = {
                description = "SigNoz OTel Collector";
                inherit onFailure;
                after = [ "signoz.service" ] ++ lib.optional cfg.components.clickhouse "clickhouse.service";
                wants = [ "signoz.service" ] ++ lib.optional cfg.components.clickhouse "clickhouse.service";
                wantedBy = [ "signoz.target" ];
                startLimitBurst = 5;
                startLimitIntervalSec = 300;
                # The collector reads its config at startup only — without this
                # trigger a new collector.yaml deploys silently inert (same trap
                # class as the signoz.yaml ruleSource=localhost bug).
                restartTriggers = [
                  config.environment.etc."signoz/collector.yaml".source
                ];
                preStart = ''
                  ${packages.otelCollector}/bin/signoz-otel-collector migrate bootstrap \
                    --clickhouse-dsn "${cfg.settings.clickhouse.url}" \
                    --clickhouse-cluster "default" \
                    --clickhouse-replication=false || true
                  ${packages.otelCollector}/bin/signoz-otel-collector migrate sync up \
                    --clickhouse-dsn "${cfg.settings.clickhouse.url}" \
                    --clickhouse-cluster "default" \
                    --clickhouse-replication=false || true
                '';
                serviceConfig = lib.mkMerge [
                  {
                    Type = "simple";
                    User = "signoz";
                    Group = "signoz";
                    SupplementaryGroups = lib.optional cfg.components.nodeExporter "systemd-journal";
                    WorkingDirectory = cfg.settings.queryService.dataDir;
                    ExecStart = "${lib.getExe packages.otelCollector} --config /etc/signoz/collector.yaml";
                    # Backing store for the collector's file_storage extension
                    # (journald cursor persistence) — created + owned by
                    # systemd, writable under harden{} ProtectSystem.
                    StateDirectory = "signoz-collector";
                    ReadWritePaths = [ "/var/lib/signoz-collector" ];
                  }
                  (harden {
                    MemoryMax = lib.mkForce "1536M";
                  })
                  (serviceDefaults { RestartSec = "10"; })
                  ioTier.background
                  {
                    # 75% of MemoryMax (1536M) — matches the query service pattern.
                    # Was 384MiB (37.5%, cargo-culted from a 512M service) since
                    # the ZRAM tuning commit; normalized 2026-08-14.
                    Environment = [ "GOMEMLIMIT=1152MiB" ];
                  }
                ];
              };
              environment.etc."signoz/collector.yaml".text = lib.generators.toYAML { } {
                # Persistent storage for receivers that checkpoint state (the
                # journald receiver's log cursor). On restart the receiver
                # resumes from the stored cursor instead of "start_at" — logs
                # written while the collector was down are backfilled instead
                # of lost.
                extensions = {
                  file_storage = {
                    directory = "/var/lib/signoz-collector/storage";
                    # The extension refuses a missing directory at startup
                    # (live-caught by the pinned binary's config validation
                    # 2026-10-27) — StateDirectory gives the signoz user
                    # ownership of the parent, so the collector creates the
                    # leaf itself on first start.
                    create_directory = true;
                  };
                };
                receivers = {
                  otlp = {
                    protocols = {
                      grpc = {
                        endpoint = "${cfg.settings.collector.host}:${toString cfg.settings.collector.port}";
                      };
                      http = {
                        endpoint = "${cfg.settings.collector.host}:${toString cfg.settings.collector.httpPort}";
                      };
                    };
                  };
                  # VM host telemetry for SigNoz's Infrastructure → Hosts page.
                  # That page lists hosts ONLY from hostmetrics metric names
                  # (system.cpu.time/load, system.memory.usage, …) keyed by the
                  # `host.name` resource attribute stamped by the
                  # resourcedetection processor below — scraped node_exporter
                  # metrics never populate it (they carry service.name=<job>
                  # instead). Diagnosed 2026-10-12: the page had been empty
                  # forever (zero system.* series in ClickHouse).
                  hostmetrics = {
                    collection_interval = "30s";
                    scrapers = {
                      cpu = { };
                      load = { };
                      memory = { };
                      disk = { };
                      filesystem = {
                        exclude_fs_types = {
                          # 2026-10-12: otelcol v0.144 rejects an empty match_type
                          # ("unrecognized match_type: ''" — crash-looped
                          # signoz-collector to start-limit-hit on deploy).
                          match_type = "strict";
                          fs_types = [
                            "proc"
                            "sysfs"
                            "devtmpfs"
                            "tmpfs"
                            "ramfs"
                            "squashfs"
                            "overlay"
                            "cgroup"
                            "cgroup2"
                            "bpf"
                            "tracefs"
                            "debugfs"
                            "securityfs"
                            "pstore"
                            "efivarfs"
                            "configfs"
                            "fusectl"
                            "hugetlbfs"
                            "mqueue"
                            "nsfs"
                            "autofs"
                          ];
                        };
                      };
                      network = { };
                      paging = { };
                    };
                  };
                }
                // lib.optionalAttrs cfg.components.nodeExporter {
                  prometheus = {
                    config = {
                      global = {
                        scrape_interval = "30s";
                        # 2026-09-28: the default 10s timeout resets mid-transfer
                        # under load — node_exporter logged ~10.9k "error
                        # encoding and sending metric family ... connection reset
                        # by peer" lines per 30min (the journal's #1 noise
                        # source). The textfile surface (storage-collector growth
                        # history + guard + nvme) can outlast 10s on a busy box.
                        scrape_timeout = "25s";
                      };
                      scrape_configs = [
                        {
                          job_name = "node-exporter";
                          static_configs = [
                            { targets = [ "127.0.0.1:${toString config.services.prometheus.exporters.node.port}" ]; }
                          ];
                        }
                        {
                          job_name = "caddy";
                          static_configs = [ { targets = [ "127.0.0.1:${toString ports.caddy-metrics}" ]; } ];
                        }
                        {
                          job_name = "pocket-id";
                          static_configs = [
                            { targets = [ "127.0.0.1:${toString config.services.pocket-id-config.metricsPort}" ]; }
                          ];
                          metrics_path = "/metrics";
                        }
                        {
                          job_name = "dnsblockd";
                          static_configs = [
                            { targets = [ "127.0.0.1:${toString config.services.dns-blocker.statsPort}" ]; }
                          ];
                          metrics_path = "/metrics";
                        }
                        {
                          job_name = "emeet-pixyd";
                          static_configs = [ { targets = [ "127.0.0.1:${toString ports.emeet-pixyd}" ]; } ];
                          metrics_path = "/metrics";
                        }
                        {
                          # DiscordSync's own /metrics (2026-10-15): the API is
                          # auth-exempt on localhost, so the collector can pull
                          # the full discordsync_* gauge/counter surface. Until
                          # this job existed, every discordsync_* SigNoz rule
                          # (e.g. the Immich lookup-failure spike rule) queried
                          # a series that never reached ClickHouse — shipped as
                          # live coverage but structurally unable to fire.
                          job_name = "discordsync";
                          static_configs = [
                            { targets = [ "127.0.0.1:${toString ports.discordsync-api}" ]; }
                          ];
                          metrics_path = "/metrics";
                        }
                        {
                          # browser-history's own /metrics (2026-10-15): the
                          # endpoint is auth-exempt on localhost (the Gatus
                          # users-count check already pulls it). Carries the
                          # http_request_duration_seconds histogram — the
                          # render-duration p99 rule (the slow-render-burst
                          # watch row) and browser_history_users reach
                          # ClickHouse only through this job; before it, any
                          # rule on the server's own metrics was phantom.
                          job_name = "browser-history";
                          static_configs = [
                            { targets = [ "127.0.0.1:${toString ports.browser-history}" ]; }
                          ];
                          metrics_path = "/metrics";
                        }
                        {
                          # The collector's own self-metrics (bound to :8888 by
                          # the OTel runtime): receiver accepted/sent rates,
                          # export failures, processor drops, process health.
                          # Feeds the overview dashboard telemetry panels and the
                          # Telemetry Collector Down / Export Failures alerts.
                          job_name = "signoz-collector";
                          static_configs = [ { targets = [ "127.0.0.1:${toString ports.signoz-collector-metrics}" ]; } ];
                        }
                        {
                          # ClickHouse's own prometheus endpoint (enabled in
                          # extraServerConfig below): uptime, parts, merges,
                          # memory, disks — the telemetry store observing itself.
                          job_name = "clickhouse";
                          static_configs = [ { targets = [ "127.0.0.1:${toString ports.signoz-clickhouse-metrics}" ]; } ];
                          metrics_path = "/metrics";
                        }
                        {
                          # CrowdSec engine metrics (2026-10-16, T14): node-level
                          # parse counters (cs_node_hits_*), LAPI request
                          # surfaces, machine heartbeats. The s00-raw
                          # parse-pipeline rule consumes this job; without it
                          # every cs_* rule is phantom (series never reach
                          # ClickHouse — the scrape-coverage doctrine).
                          job_name = "crowdsec";
                          static_configs = [ { targets = [ "127.0.0.1:${toString ports.crowdsec-metrics}" ]; } ];
                          metrics_path = "/metrics";
                        }
                      ]
                      ++ lib.optionals (config.services.ai-meter.enable or false) [
                        {
                          # ai-meter metering surface (2026-10-16): per-client
                          # token/cost/latency attribution for every routed AI
                          # call. Without this job the ai_meter_* families
                          # never reach ClickHouse (scrape-coverage doctrine).
                          job_name = "ai-meter";
                          static_configs = [ { targets = [ "127.0.0.1:${toString ports.ai-meter-metrics}" ]; } ];
                          metrics_path = "/metrics";
                        }
                        {
                          # NetBird client local Prometheus endpoint (netbird
                          # >=0.67, enabled by modules/nixos/services/
                          # netbird.nix): netbird_management_connected /
                          # netbird_signal_connected / netbird_peers_connected
                          # {connection_type} — the daemon-alive-but-disconnected
                          # blind-spot signal (2026-10-17 8h outage class).
                          # Loopback 9465 (NOT the netbird default 9191 — ocis
                          # binds the whole 9100-9304 loopback band).
                          job_name = "netbird";
                          static_configs = [ { targets = [ "127.0.0.1:${toString ports.netbird-metrics}" ]; } ];
                          metrics_path = "/metrics";
                        }
                      ];
                    };
                  };
                }
                // lib.optionalAttrs gcpMonitoringEnabled gcpReceivers
                // lib.optionalAttrs (piNodeExporterTarget != [ ]) {
                  # The Pi's node_exporter, pulled over the LAN (see
                  # piNodeExporterTarget above). Named receiver on purpose: it
                  # rides its own pipeline so the shared one's resourcedetection
                  # cannot stamp evo-x2's host identity onto these series.
                  "prometheus/rpi3" = {
                    config = {
                      global = {
                        scrape_interval = "30s";
                        # The Pi is a 100 Mbit/s link behind the same switch; a
                        # slow scrape is real (SD-card reads under load), but it
                        # must not inherit evo-x2's 25s ceiling — 20s bounds it
                        # while leaving the 30s interval intact.
                        scrape_timeout = "20s";
                      };
                      scrape_configs = [
                        {
                          job_name = "node-exporter-rpi3";
                          static_configs = [ { targets = piNodeExporterTarget; } ];
                        }
                      ];
                    };
                  };
                }
                // lib.optionalAttrs cfg.components.journaldLogs {
                  journald = {
                    directory = "/var/log/journal";
                    # Whole-journal collection at info+ (PRIORITY 0-5). The old
                    # 10-unit warning-only config produced ~100 rows/day of raw
                    # JSON dumps with no severity/service metadata. Total journal
                    # volume is ~5 MB/h (~6 entries/s) — measured 2026-08-16,
                    # 500x below the 2026-08 CPU-burn era (monitor365-server at
                    # 900 entries/s). journald's own per-unit rate limiting
                    # (10k/30s) bounds a recurrence; the collector self-scrape
                    # + export-failure alert watch the pipeline.
                    all = true;
                    priority = "info";
                    # First-run fallback ONLY: with the file_storage extension
                    # below, restarts resume from the persisted cursor, so a
                    # collector outage backfills its window instead of losing
                    # it (start_at=end alone would skip everything logged
                    # while the collector was down). NEVER "beginning" — a
                    # first run with no stored state must not re-ingest the
                    # entire journal.
                    start_at = "end";
                    storage = "file_storage";
                  };
                };
                processors = {
                  # journald entries arrive as body=Map(every journal field),
                  # no severity, no service.name. Extract the useful shape:
                  # body=MESSAGE, severity from PRIORITY (string "0".."7"),
                  # record-attribute service.name from the unit (containers
                  # win) — groupbyattrs below moves it onto the resource.
                  # OTLP logs from instrumented services pass through untouched
                  # (guarded on IsMap(body) + PRIORITY, which only journald has).
                  "transform/journald" =
                    let
                      journaldGuard = ''IsMap(body) and body["PRIORITY"] != nil'';
                      # One OTTL statement per list element — the receiver does
                      # not split embedded newlines.
                      severity = prio: num: text: [
                        ''set(severity_number, ${num}) where ${journaldGuard} and body["PRIORITY"] == "${prio}"''
                        ''set(severity_text, "${text}") where ${journaldGuard} and body["PRIORITY"] == "${prio}"''
                      ];
                    in
                    {
                      log_statements = [
                        {
                          context = "log";
                          statements = [
                            ''set(attributes["systemd_unit"], body["_SYSTEMD_UNIT"]) where ${journaldGuard} and body["_SYSTEMD_UNIT"] != nil''
                            ''set(attributes["syslog_identifier"], body["SYSLOG_IDENTIFIER"]) where ${journaldGuard} and body["SYSLOG_IDENTIFIER"] != nil''
                            ''set(attributes["pid"], body["_PID"]) where ${journaldGuard} and body["_PID"] != nil''
                            ''set(attributes["container_name"], body["CONTAINER_NAME"]) where ${journaldGuard} and body["CONTAINER_NAME"] != nil''
                            ''set(attributes["code_file"], body["CODE_FILE"]) where ${journaldGuard} and body["CODE_FILE"] != nil''
                            ''set(attributes["code_func"], body["CODE_FUNC"]) where ${journaldGuard} and body["CODE_FUNC"] != nil''
                            # service.name precedence: kernel identifier < unit < container.
                            # It is a RECORD attribute here on purpose: the log context runs
                            # once per record against a resource that every record of the
                            # receiver batch shares, so a resource-level set from this context
                            # stamps the last record's unit onto the whole batch (79% of the
                            # journal mislabelled, measured 2026-11-28). groupbyattrs moves
                            # this attribute onto a per-value resource after this transform.
                            # A trailing ".service" is dropped so a unit's logs sit under the
                            # same service.name its traces use (bank-sync, not bank-sync.service).
                            ''set(attributes["service.name"], body["SYSLOG_IDENTIFIER"]) where ${journaldGuard} and body["SYSLOG_IDENTIFIER"] != nil''
                            ''set(attributes["service.name"], body["_SYSTEMD_UNIT"]) where ${journaldGuard} and body["_SYSTEMD_UNIT"] != nil''
                            ''replace_pattern(attributes["service.name"], "[.]service$", "") where ${journaldGuard} and body["_SYSTEMD_UNIT"] != nil''
                            ''set(attributes["service.name"], body["CONTAINER_NAME"]) where ${journaldGuard} and body["CONTAINER_NAME"] != nil''
                          ]
                          ++ severity "0" "SEVERITY_NUMBER_FATAL" "FATAL"
                          ++ severity "1" "SEVERITY_NUMBER_FATAL" "FATAL"
                          ++ severity "2" "SEVERITY_NUMBER_FATAL" "FATAL"
                          ++ severity "3" "SEVERITY_NUMBER_ERROR" "ERROR"
                          ++ severity "4" "SEVERITY_NUMBER_WARN" "WARN"
                          ++ severity "5" "SEVERITY_NUMBER_INFO" "INFO"
                          ++ severity "6" "SEVERITY_NUMBER_DEBUG" "DEBUG"
                          ++ severity "7" "SEVERITY_NUMBER_TRACE" "TRACE"
                          ++ [
                            # MUST be last: replaces the map body, after which
                            # the field accesses above would return nil.
                            ''set(body, body["MESSAGE"]) where ${journaldGuard} and body["MESSAGE"] != nil''
                          ];
                        }
                      ];
                    };
                  # Moves the per-record service.name set by transform/journald onto the
                  # resource, one ResourceLogs per value. OTLP logs carry no such record
                  # attribute and pass through untouched.
                  groupbyattrs = {
                    keys = [ "service.name" ];
                  };
                  memory_limiter = {
                    check_interval = "1s";
                    limit_mib = 1152;
                    spike_limit_mib = 288;
                  };
                  # Stamps host.name/host.id/os.type onto metrics so SigNoz's
                  # Hosts page can key inventory by host (see the hostmetrics
                  # receiver above). override=false keeps host.name already set
                  # by OTLP senders (the http.server.* family) untouched.
                  resourcedetection = {
                    detectors = [ "system" ];
                    timeout = "2s";
                    override = false;
                  };
                  # rpi3-dns remote-scrape chain (2026-12-07, own pipeline only —
                  # see piNodeExporterTarget). metrics_transform, NOT the
                  # `metricstransform` alias: the pinned binary warns the alias is
                  # deprecated. `$$` is the collector's escape for a literal `$`, so
                  # the capture group survives config expansion. Both processors were
                  # proven against a stand-in remote target before landing: series
                  # arrive as rpi3_node_* with host.name=rpi3-dns.home.lan.
                  "metrics_transform/rpi3" = {
                    transforms = [
                      {
                        include = "^node_(.+)$";
                        match_type = "regexp";
                        action = "update";
                        new_name = "rpi3_node_$${1}";
                      }
                    ];
                  };
                  # host.id is deliberately NOT set: it would be evo-x2's machine-id
                  # (the only one this process can read) and a false identity is
                  # worse than a missing one.
                  "resource/rpi3" = {
                    attributes = [
                      {
                        key = "host.name";
                        value = "rpi3-dns.home.lan";
                        action = "upsert";
                      }
                      {
                        key = "host.arch";
                        value = "arm64";
                        action = "upsert";
                      }
                      {
                        key = "os.type";
                        value = "linux";
                        action = "upsert";
                      }
                    ];
                  };
                  # RED metrics derived from spans — SigNoz's NATIVE processor
                  # (not the contrib spanmetrics connector), mirroring upstream's
                  # own default collector config byte-for-byte in the parts that
                  # matter: same exporter, delta temporality, explicit latency
                  # buckets, the full upstream dimension set. Emits
                  # signoz_calls_total / signoz_latency / signoz_db_latency_* /
                  # signoz_external_call_latency_* into signoz_metrics — these
                  # series are what the Services page RED metrics read. Added
                  # 2026-09-29 (gap-analysis item 2).
                  "signozspanmetrics/delta" = {
                    metrics_exporter = "signozclickhousemetrics";
                    metrics_flush_interval = "60s";
                    latency_histogram_buckets = [
                      "100us"
                      "1ms"
                      "2ms"
                      "6ms"
                      "10ms"
                      "50ms"
                      "100ms"
                      "250ms"
                      "500ms"
                      "1000ms"
                      "1400ms"
                      "2000ms"
                      "5s"
                      "10s"
                      "20s"
                      "40s"
                      "60s"
                    ];
                    dimensions_cache_size = 100000;
                    aggregation_temporality = "AGGREGATION_TEMPORALITY_DELTA";
                    enable_exp_histogram = true;
                    dimensions = [
                      {
                        name = "service.namespace";
                        default = "default";
                      }
                      {
                        name = "deployment.environment";
                        default = "default";
                      }
                      # Uniqueness dimensions (upstream): identical series from
                      # multiple collector replicas must not collide.
                      { name = "signoz.collector.id"; }
                      { name = "service.version"; }
                      { name = "browser.platform"; }
                      { name = "browser.mobile"; }
                      { name = "k8s.cluster.name"; }
                      { name = "k8s.node.name"; }
                      { name = "k8s.namespace.name"; }
                      { name = "host.name"; }
                      { name = "host.type"; }
                      { name = "container.name"; }
                    ];
                  };
                  batch = {
                    timeout = "5s";
                    send_batch_size = 8192;
                  };
                };
                exporters = {
                  clickhousetraces = {
                    datasource = "${cfg.settings.clickhouse.url}/${cfg.settings.clickhouse.tracesDatabase}";
                    retry_on_failure = {
                      enabled = true;
                      initial_interval = "5s";
                      max_interval = "30s";
                      max_elapsed_time = "300s";
                    };
                  };
                  signozclickhousemetrics = {
                    dsn = "${cfg.settings.clickhouse.url}/${cfg.settings.clickhouse.database}";
                  };
                  clickhouselogsexporter = {
                    dsn = "${cfg.settings.clickhouse.url}/${cfg.settings.clickhouse.logsDatabase}";
                    timeout = "10s";
                    use_new_schema = true;
                  };
                };
                connectors = {
                  # Service dependency graph from client+server span pairs
                  # (discordsync→discord.com, cv→portals, bank-sync→wise, the
                  # browser-history agent→server leg). Emits
                  # traces_service_graph_* metrics into signoz_metrics via the
                  # metrics pipeline. This SigNoz version has NO server-side
                  # service map (verified: no dependency-graph reader in the
                  # pinned query-service), so the contrib connector is the only
                  # source — it is compiled into our collector build
                  # (components/components.go:427). Added 2026-09-29.
                  # servicegraph v0.144.0 config surface (live-fire validated
                  # 2026-09-29: the classic `wait`/`max_connection_age` keys
                  # were REMOVED upstream — store.ttl replaces
                  # max_connection_age semantics).
                  servicegraph = {
                    store = {
                      max_items = 50000;
                      ttl = "30m";
                    };
                  };
                };
                service = {
                  # Loaded extensions (the storage backends receivers
                  # reference by name — unused extensions fail startup).
                  extensions = [ "file_storage" ];
                  telemetry = {
                    metrics = {
                      level = "basic";
                    };
                  };
                  pipelines = {
                    traces = {
                      receivers = [ "otlp" ];
                      # memory_limiter MUST be first; batch last.
                      # signozspanmetrics BEFORE batch (upstream order) so it
                      # sees unbatched spans; servicegraph rides as exporter.
                      processors = [
                        "memory_limiter"
                        "signozspanmetrics/delta"
                        "batch"
                      ];
                      exporters = [
                        "clickhousetraces"
                        "servicegraph"
                      ];
                    };
                    metrics = {
                      receivers = [
                        "otlp"
                        "servicegraph"
                        "hostmetrics"
                      ]
                      ++ lib.optional cfg.components.nodeExporter "prometheus"
                      ++ lib.optionals gcpMonitoringEnabled (builtins.attrNames gcpReceivers);
                      processors = [
                        "memory_limiter"
                        "resourcedetection"
                        "batch"
                      ];
                      exporters = [ "signozclickhousemetrics" ];
                    };
                    logs = {
                      receivers = [
                        "otlp"
                      ]
                      ++ lib.optional cfg.components.journaldLogs "journald";
                      processors = [
                        "memory_limiter"
                        "transform/journald"
                        "groupbyattrs"
                        "batch"
                      ];
                      exporters = [ "clickhouselogsexporter" ];
                    };
                  }
                  # rpi3-dns gets its own metrics pipeline: no resourcedetection
                  # (it would stamp evo-x2's host identity), the rename first,
                  # then the explicit host resource. Same exporter, so the Pi's
                  # series land in the same store while staying separable.
                  // lib.optionalAttrs (piNodeExporterTarget != [ ]) {
                    "metrics/rpi3" = {
                      receivers = [ "prometheus/rpi3" ];
                      processors = [
                        "memory_limiter"
                        "metrics_transform/rpi3"
                        "resource/rpi3"
                        "batch"
                      ];
                      exporters = [ "signozclickhousemetrics" ];
                    };
                  };
                };
              };
            })

            # GCP Cloud Monitoring receivers: ADC credential wiring for the
            # collector + the sops-rendered service-account key (REAL key
            # since 2026-09-29 go-live; the placeholder era is over). Every
            # receiver Start() failure is FATAL for the whole collector —
            # falsified twice live: 09-29 unparseable key (400 invalid_grant
            # at token fetch), 10-27 missing project_id (InvalidArgument
            # "got: projects/" at descriptor prefetch). Runbook:
            # docs/services/signoz-gcp-monitoring.md.
            (lib.mkIf gcpMonitoringEnabled (
              lib.optionalAttrs (options ? sops) {
                sops.secrets."signoz-gcp-credentials" = {
                  sopsFile = ../../../platforms/nixos/secrets/signoz-gcp-monitoring.yaml;
                  key = "signoz_gcp_credentials_json";
                  # Rendered raw as the credential file itself (the value IS
                  # the service-account JSON), read via
                  # GOOGLE_APPLICATION_CREDENTIALS by the collector process.
                  owner = "signoz";
                  group = "signoz";
                  mode = "0400";
                  restartUnits = [ "signoz-collector.service" ];
                };
                systemd.services.signoz-collector.serviceConfig.Environment = [
                  "GOOGLE_APPLICATION_CREDENTIALS=${config.sops.secrets."signoz-gcp-credentials".path}"
                ];
              }
            ))

            { }

            {
              assertions =
                lib.optionals gcpMonitoringEnabled [
                  {
                    assertion = options ? sops;
                    message = "signoz.gcpMonitoring requires the sops-nix module (config.sops) for the service-account credential — import sops-nix on this host or disable gcpMonitoring";
                  }
                  {
                    assertion = builtins.pathExists ../../../platforms/nixos/secrets/signoz-gcp-monitoring.yaml;
                    message = "signoz.gcpMonitoring: platforms/nixos/secrets/signoz-gcp-monitoring.yaml is missing (git-tracked sops file carrying signoz_gcp_credentials_json)";
                  }
                  {
                    assertion = cfg.gcpMonitoring.projects != { };
                    message = "signoz.gcpMonitoring is enabled with no projects — enable at least one project preset (services.signoz.gcpMonitoring.projects.<id>.cloudRun/.cloudFunctions/.storage)";
                  }
                ]
                ++ lib.optionals cfg.enable [
                  {
                    assertion =
                      !(lib.hasInfix "<background_pool_size>2</background_pool_size>" (
                        config.services.clickhouse.extraServerConfig or ""
                      ));
                    message = "signoz: background_pool_size=2 triggers ClickHouse merge_tree sanity check failures. Use the default (16).";
                  }
                ];
            }

          ]
        ))

        # Service-integration registry entries: the two ClickHouse XFS
        # data-mount checks, the SigNoz vHost (Layer 2 — impersonation
        # mode has no internal auth; LAN bypass keeps oauth2-proxy
        # failures off the LAN path), the SigNoz tiles, and
        # system-health monitoring of the signoz target unit. Replaces
        # rows in gatus-config.nix / homepage.nix.
        (lib.optionalAttrs (options ? services.integration) {
          services.integration = {
            signoz = {
              inherit (cfg) enable;
              subdomain = "signoz";
              port = cfg.settings.queryService.port;
              vHost.layer = "protected";
              # ai-meter.<domain> embeds this dashboard UI in an iframe (the
              # ai-meter viewer page) — allow that sibling origin to frame us
              # (caddy drops X-Frame-Options SAMEORIGIN + emits CSP
              # frame-ancestors for this site only).
              vHost.frameAncestors = [ "https://ai-meter.${config.networking.domain}" ];
              monitored = true;
              # Native BACKUP freshness (clickhouse-db-backup.timer, 03:00) —
              # gated so pool-less hosts register no phantom backup row
              # (browser-history dbBackup precedent).
              backup = lib.mkIf cfg.components.clickhouse {
                directory = chBackupDir;
                filePattern = ".last_success";
                maxAgeHours = 25;
              };
              checks = [
                {
                  name = "ClickHouse Data Mount";
                  group = "Filesystem";
                  url = "http://localhost:${toString config.services.prometheus.exporters.node.port}/metrics";
                  interval = "5m";
                  conditions = [
                    "[STATUS] == 200"
                    # pat() is a GLOB (HELP comments contain "clickhouse_xfs_mounted 1"):
                    # assert absence of the 0-value line plus presence (buildcache pattern)
                    "[BODY] != pat(*clickhouse_xfs_mounted 0\n*)"
                    "[BODY] == pat(*\nclickhouse_xfs_mounted *)"
                    "[BODY] != pat(*clickhouse_xfs_is_xfs 0\n*)"
                    "[BODY] == pat(*\nclickhouse_xfs_is_xfs *)"
                  ];
                  alert = "ClickHouse XFS data mount (/var/lib/clickhouse) is unmounted, EIO-dead, or not XFS — clickhouse.service refuses to start by design (ConditionPathIsMountPoint, no telemetry written to the root fs). Observability ingestion is DOWN. Check: findmnt /var/lib/clickhouse, systemctl status var-lib-clickhouse.mount, dmesg | grep -i xfs. If the partition/fs is missing: scripts/migrate-clickhouse-xfs.sh (prepare phase), then redeploy.";
                }
                {
                  name = "ClickHouse Data Usage";
                  group = "Filesystem";
                  url = "http://localhost:${toString config.services.prometheus.exporters.node.port}/metrics";
                  interval = "30m";
                  conditions = [
                    "[STATUS] == 200"
                    "[BODY] == pat(*clickhouse_xfs_usage_over_threshold 0*)"
                  ];
                  alert = "ClickHouse XFS data filesystem exceeds 85% — XFS cannot shrink and the 90-day retention is filling it (services.signoz.retentionDays, ~37 GiB at steady state). Check per-table sizes (clickhouse-client 'SELECT database, formatReadableSize(sum(bytes_on_disk)) FROM system.parts GROUP BY database') and lower services.signoz.retentionDays in signoz.nix, or grow the partition; if a table sits far above its share, read the signoz-retention.service journal.";
                }
              ]
              ++ lib.optionals gcpMonitoringEnabled [
                {
                  # Receiver-liveness: the receiver label only appears in
                  # the collector's own otelcol_* sample lines once the
                  # googlecloudmonitoring scraper actually ran (success OR
                  # error — the placeholder-key state intentionally reads
                  # green here while DATA freshness is owned by the
                  # absence of GCP metrics on the dashboard). HELP/TYPE
                  # comments never contain label strings, so the pat is
                  # phantom-green-safe. Collector self-metrics bind
                  # 127.0.0.1:${ports.signoz-collector-metrics}.
                  name = "GCP Metrics Receiver";
                  group = "Telemetry";
                  url = "http://127.0.0.1:${toString ports.signoz-collector-metrics}/metrics";
                  interval = "2m";
                  conditions = [
                    "[STATUS] == 200"
                    "[BODY] == pat(*receiver=\"googlecloudmonitoring/*)"
                  ];
                  alert = "GCP Metrics Receiver: the SigNoz collector lost its googlecloudmonitoring receivers — GCP Cloud Monitoring ingestion is dark (config regression or collector running a stale generation). Check: systemctl status signoz-collector, journalctl -u signoz-collector | grep googlecloudmonitoring";
                }
              ];
              homepage = {
                name = "SigNoz";
                group = "Monitoring";
                description = "Observability Platform (Traces, Metrics, Logs)";
                icon = "signoz.png";
              };
            };
          };
        })
      ];
    };
}
