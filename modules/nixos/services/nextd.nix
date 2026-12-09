# Runbook: docs/services/nextd.md
# nextd — the continuous dispatch queue (github:LarsArtmann/nextd).
#
# INTEGRATION-ONLY module: the nextd.service / nextd-refresh.{service,timer}
# USER units are still hand-placed (docs/hand-placed-units.md); retiring that
# imperative install is its own queued row (TODO_LIST "Declare nextd as a
# SystemNix-managed user service"). This module owns the SYSTEM-level
# surfaces only:
#   - a 2-min textfile collector (nextd.prom via node_exporter) probing the
#     daemon unix socket /health, the UI /healthz and the file-direct status
#     document — queue size, staleness, refresh health;
#   - the integration registry entry (subdomain nextd, Layer 2 protected
#     vHost over the UI port, Gatus checks, dashboard tile);
#   - the catalog entry.
# The browser UI (default 127.0.0.1:7673, spawned by `nextd serve` beside the
# unix socket, landed upstream 2026-12-09) is served by the hand-installed
# binary; the registered port below pins the daemon's default — if the
# daemon's --ui-addr ever moves, update lib/ports.nix nextd-ui AND the
# hand-placed unit together.
_: {
  flake.nixosModules.nextd =
    {
      config,
      options,
      pkgs,
      lib,
      ...
    }:
    let
      cfg = config.services.nextd-monitor;
      inherit (import ../../../lib/default.nix lib)
        harden
        serviceOneshotDefaults
        ports
        ;
      domain = config.networking.domain;
      textfileDir = "/var/lib/prometheus-node-exporter/textfile_collectors";

      nextdMetrics = pkgs.writeShellApplication {
        name = "nextd-metrics";
        runtimeInputs = [
          pkgs.coreutils
          pkgs.curl
          pkgs.jq
        ];
        text = ''
          TEXTFILE_DIR="${textfileDir}"
          SOCKET="${cfg.socketPath}"
          NEXTD_BIN="${cfg.nextdBin}"
          UI_PORT="${toString ports.nextd-ui}"
          STALE_SECONDS="${toString cfg.queueStaleSeconds}"
          OUT="$TEXTFILE_DIR/nextd.prom"

          mkdir -p "$TEXTFILE_DIR"
          TMP="$(mktemp "$TEXTFILE_DIR/nextd.prom.XXXXXX")"
          chmod 644 "$TMP"
          trap 'rm -f "$TMP"' EXIT

          write_fail() {
            printf 'nextd_scrape_errors 1\nnextd_collector_success 0\n' > "$TMP"
            mv -f "$TMP" "$OUT"
          }

          is_int() {
            case "$1" in
              "" | *[!0-9]*) return 1 ;;
              *) return 0 ;;
            esac
          }

          # The status document is file-direct (never touches the socket): queue
          # facts stay readable while the daemon is down — daemon_up 0 with
          # scrape_errors 0 is the honest verdict (collector worked, daemon dead).
          status="$("$NEXTD_BIN" status --format json 2>/dev/null)" || { write_fail; exit 0; }

          jget() {
            printf '%s' "$status" | jq -r "$1 // empty" 2>/dev/null || true
          }

          gen="$(jget .generated_at)"
          items="$(jget .items)"
          suppressed="$(jget .suppressed)"
          evicted="$(jget .evicted)"
          closed="$(jget .closed_in_window)"
          ledger="$(jget .ledger_records)"
          scans_failing="$(printf '%s' "$status" | jq '[.scans[]? | select(.ok != true)] | length' 2>/dev/null || true)"

          for v in "$items" "$suppressed" "$evicted" "$closed" "$ledger" "$scans_failing"; do
            is_int "$v" || { write_fail; exit 0; }
          done
          [ -n "$gen" ] || { write_fail; exit 0; }

          gen_epoch="$(date -d "$gen" +%s 2>/dev/null)" || { write_fail; exit 0; }
          is_int "$gen_epoch" || { write_fail; exit 0; }
          now="$(date +%s)"
          age=$((now - gen_epoch))
          if [ "$age" -lt 0 ]; then age=0; fi
          stale=0
          if [ "$age" -gt "$STALE_SECONDS" ]; then stale=1; fi

          # The daemon's own liveness probe uses a 2s budget — a listener that
          # answers slowly still counts as up (the 500ms probe answered "no
          # daemon" beside a live, busy daemon; fixed upstream 2026-11-29).
          dcode="$(curl --unix-socket "$SOCKET" --max-time 2 -s -o /dev/null -w '%{http_code}' http://localhost/health 2>/dev/null)" || dcode=000
          case "$dcode" in 200) dup=1 ;; *) dup=0 ;; esac

          ucode="$(curl --max-time 2 -s -o /dev/null -w '%{http_code}' "http://127.0.0.1:''${UI_PORT}/healthz" 2>/dev/null)" || ucode=000
          case "$ucode" in 200) uup=1 ;; *) uup=0 ;; esac

          # Emission order contract: every Gatus-checked line is followed by at
          # least one more line — gatus TrimSpaces [BODY], so a checked line
          # that ENDS the body can never match its `\n`-anchored pattern
          # (docs/agents/monitoring.md). nextd_collector_success is the
          # deliberate unchecked sentinel last line.
          {
            echo "nextd_scrape_errors 0"
            echo "nextd_queue_items $items"
            echo "nextd_queue_suppressed $suppressed"
            echo "nextd_queue_evicted $evicted"
            echo "nextd_queue_closed_in_window $closed"
            echo "nextd_ledger_records $ledger"
            echo "nextd_scans_failing $scans_failing"
            echo "nextd_queue_age_seconds $age"
            echo "nextd_daemon_up $dup"
            echo "nextd_ui_up $uup"
            echo "nextd_queue_stale $stale"
            echo "nextd_collector_success 1"
          } > "$TMP"
          mv -f "$TMP" "$OUT"
          exit 0
        '';
      };
    in
    {
      options.services.nextd-monitor = {
        enable = lib.mkEnableOption "nextd dispatch-queue integration (metrics collector, Gatus checks, dashboard tile, vHost)";

        nextdBin = lib.mkOption {
          type = lib.types.path;
          default = "/home/lars/.local/bin/nextd";
          description = ''
            nextd CLI the collector shells out to for the file-direct status
            document. Hand-placed until the service-takeover row moves it into
            the store — a missing binary lands in nextd_scrape_errors 1 (fail
            closed), which is exactly the 2026-11-20 vanished-binary class.
          '';
        };

        socketPath = lib.mkOption {
          type = lib.types.path;
          default = "/home/lars/.local/state/nextd/nextd.sock";
          description = "Daemon unix socket the collector probes with GET /health.";
        };

        queueStaleSeconds = lib.mkOption {
          type = lib.types.int;
          default = 2700;
          description = ''
            Queue age (now minus the status document's generated_at) beyond
            which nextd_queue_stale flips to 1 and pages. The refresh timer
            fires every 15 minutes, so 45 minutes = three missed ticks.
          '';
        };
      };

      config = lib.mkMerge [
        (lib.mkIf cfg.enable {
          systemd.services.nextd-metrics = {
            description = "nextd dispatch queue textfile collector (nextd.prom)";
            serviceConfig = lib.mkMerge [
              (serviceOneshotDefaults { })
              (harden {
                # The socket and the CLI live under /home/lars (hand-placed era):
                # read-only home is enough — socket connect and file reads need no
                # write there (ProtectHome=true would hide both entirely).
                ProtectHome = "read-only";
                ReadWritePaths = [ textfileDir ];
              })
              {
                ExecStart = lib.getExe nextdMetrics;
              }
            ];
          };

          systemd.timers.nextd-metrics = {
            wantedBy = [ "timers.target" ];
            timerConfig = {
              OnBootSec = "90s";
              OnUnitActiveSec = "2min";
            };
          };
        })

        # optionalAttrs sits OUTSIDE the key (bank-sync shape): the guard must
        # keep the PATH ITSELF out of the module tree on hosts without the
        # option — an options?-guard INSIDE a mkIf-wrapped assignment still
        # defines the undeclared path (the mkIf-wrapped-empty trap,
        # flake-check-proven 2026-09-15; VM tests co-import catalog.nix AND
        # integration.nix for that reason).
        (lib.optionalAttrs (options ? services.catalog) {
          # Platform-truth catalog entry (miniflux doctrine): unconditional
          # wherever the option exists — evo-x2 + rpi3-dns.
          services.catalog.nextd = {
            subdomain = "nextd";
            port = ports.nextd-ui;
            description = "nextd dispatch queue — ranked GitHub work, external-humans-first";
            healthPath = "/healthz";
          };
        })

        # Registry entry: ONE declaration fans out to the Caddy vHost (Layer 2
        # protected — the UI has no native auth; mutations are CSRF-guarded but
        # unauthenticated, so external access rides oauth2-proxy, LAN bypasses),
        # Gatus checks, and the dashboard tile (tile coverage is eval-enforced).
        (lib.optionalAttrs (options ? services.integration) (
          let
            nodeExporterPort = config.services.prometheus.exporters.node.port;
          in
          {
            services.integration.nextd = lib.mkIf cfg.enable {
              unit = "nextd.service";
              subdomain = "nextd";
              port = ports.nextd-ui;
              vHost.layer = "protected";
              checks = [
                {
                  name = "nextd UI";
                  group = "Development";
                  path = "/healthz";
                  interval = "1m";
                  conditions = [
                    "[STATUS] == 200"
                    "[BODY] == pat(*\"ok\":true*)"
                  ];
                  alert = "nextd UI down — https://nextd.${domain} unreachable; the dispatch queue daemon serves the UI on loopback. Check: journalctl --user -u nextd";
                }
                {
                  name = "nextd Service Health";
                  group = "Development";
                  url = "http://localhost:${toString nodeExporterPort}/metrics";
                  interval = "2m";
                  conditions = [
                    "[STATUS] == 200"
                    "[BODY] == pat(*\nnextd_daemon_up 1*)"
                    "[BODY] != pat(*nextd_daemon_up 0\n*)"
                    "[BODY] == pat(*\nnextd_ui_up 1*)"
                    "[BODY] != pat(*nextd_ui_up 0\n*)"
                    "[BODY] == pat(*\nnextd_scrape_errors 0*)"
                    "[BODY] != pat(*nextd_scrape_errors [1-9]*)"
                  ];
                  alert = "nextd daemon down — the lease surface (claim/done/defer over the unix socket) is unanswerable and agent sessions fall back to file mode. Check: journalctl --user -u nextd";
                }
                {
                  name = "nextd Queue Freshness";
                  group = "Development";
                  url = "http://localhost:${toString nodeExporterPort}/metrics";
                  interval = "2m";
                  conditions = [
                    "[STATUS] == 200"
                    "[BODY] == pat(*\nnextd_queue_stale 0*)"
                    "[BODY] != pat(*nextd_queue_stale 1\n*)"
                    "[BODY] == pat(*\nnextd_scrape_errors 0*)"
                    "[BODY] != pat(*nextd_scrape_errors [1-9]*)"
                  ];
                  alert = "nextd queue stale — no successful refresh for 45 minutes (three missed nextd-refresh ticks); the dispatch queue is aging silently. Check: journalctl --user -u nextd-refresh, then run nextd trigger";
                }
              ];
              homepage = {
                name = "nextd";
                group = "Development";
                description = "Dispatch queue — ranked GitHub work, external-humans-first";
                icon = "git.png";
              };
            };
          }
        ))
      ];
    };
}
