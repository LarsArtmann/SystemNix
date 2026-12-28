# System health textfile collector for node_exporter.
#
# Reports systemd service state (active/failed), restart counts, and
# start-limit-hit status for critical services. Also reports user-1000.slice
# memory usage with a threshold flag, and monitor365 DuckDB buffer pressure.
#
# Gatus 5.36.0 cannot do numeric comparison on Prometheus text metrics — it
# uses pat() which is presence-only. Therefore this collector pre-computes
# boolean threshold flags (0=ok, 1=alert) that Gatus checks via
# `[BODY] == pat(*metric 0*)`.
#
# See docs/agents/integration-registry.md step 9: every service MUST be monitored.
_: {
  flake.nixosModules.system-health =
    {
      config,
      options,
      pkgs,
      lib,
      ...
    }:
    let
      inherit (import ../../../lib/ports.nix) ports;
      inherit (import ../../../lib/default.nix lib)
        harden
        serviceOneshotDefaults
        onFailure
        mkStateDir
        ioTier
        ;

      cfg = config.services.system-health;
      nodePort = config.services.prometheus.exporters.node.port;
      # Built-in default list plus the registry fan-out seam
      # (services.integration.<name>.monitored) — services registering through
      # the integration registry append here instead of editing the default.
      # lib.unique is LOAD-BEARING: a service in BOTH lists (monitor365 +
      # monitor365-server since the 2026-10-18 re-enable — the default keeps
      # them for the disabled era, the registry re-adds them enabled) made
      # every emit loop write each system_service_* row TWICE into
      # system_health.prom, and node_exporter rejected the whole scrape
      # ("was collected before with the same name and label values",
      # 26 errors per scrape — host metrics blind 2026-10-18..25).
      allMonitoredServices = lib.unique (cfg.monitoredServices ++ cfg.extraMonitoredServices);
      textfileDir = "/var/lib/prometheus-node-exporter/textfile_collectors";

      # Census durability ring (2026-10-12): the 10-03 OOM cascade lost the
      # system_cgroup_mem_* census 07:18→17:00 — the .prom is published by a
      # single atomic mv at the END of the run, so a timeout-killed or
      # starved run loses the census with everything else, and the SigNoz
      # ingest path starves under the exact pressure the census exists to
      # explain. The collector appends each census sample to this local
      # rotate-last-N ring immediately after computing it (before the slow
      # journal sections). 720 blocks = 24h at the default 2-min cadence.
      censusRingKeepBlocks = 720;
      censusRing = pkgs.writeShellApplication {
        name = "system-health-census-ring";
        runtimeInputs = [
          pkgs.coreutils
          pkgs.gnugrep
          pkgs.gawk
        ];
        text = builtins.readFile ../../../scripts/system-health-census-ring.sh;
      };

      # user-1000.slice alert threshold DERIVED from the slice's own MemoryHigh
      # (declared in boot.nix). A flat 40G predated the 2026-08-04 limit raise
      # (56G/64G → 80G/90G) and false-fired on a normal desktop session (50G of
      # crush agents + browsers, 68G machine-available). Doctrine (same as
      # serviceMemoryThresholdFallback below): thresholds must derive from the
      # ceiling they guard — 90% of MemoryHigh fires just before kernel
      # reclaim-throttling begins; MemoryMax stays the kill line.
      userSliceMemoryHighRaw = config.systemd.slices."user-1000".sliceConfig.MemoryHigh or "80G";
      userSliceMemoryMaxRaw = config.systemd.slices."user-1000".sliceConfig.MemoryMax or "90G";

      # systemd size string ("80G"/"512M"/"1024K", binary units) → bytes;
      # null for "infinity" or anything unparsable.
      parseSystemdSize =
        v:
        let
          m = builtins.match "([0-9]+)([KMG])?" (toString v);
          mult = {
            K = 1024;
            M = 1048576;
            G = 1073741824;
          };
        in
        if m == null then
          null
        else
          builtins.fromJSON (builtins.elemAt m 0) * (mult.${builtins.elemAt m 1} or 1);

      userSliceAlertThreshold =
        let
          h = parseSystemdSize userSliceMemoryHighRaw;
        in
        if h == null then 72 * 1073741824 else h * 9 / 10;
      userSliceAlertGiB = userSliceAlertThreshold / 1073741824;

      # 60 GiB in kB — GPUActive threshold (AGENTS.md: GPUActive can consume 51+ GiB)
      gpuActiveThresholdKb = 60 * 1024 * 1024;

      # monitor365 DuckDB buffer pressure: keyed on the server cgroup's
      # REAL memory signals (memory.current vs memory.max, plus any OOM
      # kill this boot), NOT on the DB file size — a DuckDB does not map
      # its whole file, so a 25 GB file at 389 MB RSS tripped the old
      # 1.6 GB file-size flag forever (and the flag would stay 1 even
      # after the 2026-10-23 retention shrink). File size stays a gauge
      # (telemetry); pressure means memory pressure now.
      monitor365MemPressurePct = 90; # % of cgroup memory.max

      # CPU alert threshold: average CPU% over collection interval that triggers alert
      cpuAlertThreshold = 150;

      # Per-service memory alert threshold: 90% of the unit's OWN MemoryMax,
      # read at collection time via systemctl. Units without a MemoryMax
      # (infinity) fall back to this flat threshold. Thresholds must derive
      # from the ceiling they guard — a flat 5G against PMA's
      # MemoryHigh=12G/MemoryMax=16G (retuned 2026-08-14) made "PMA Memory
      # Pressure" flap on every legitimate repo-discovery scan.
      serviceMemoryThresholdFallback = 5 * 1024 * 1024 * 1024; # 5 GiB

      # /tmp tmpfs usage alert threshold (percentage). /tmp is capped at 48 GiB
      # (boot.nix static systemd mount). 80% ≈ 38 GiB — catches runaway builds
      # (go-build caches, dev temp files) before hitting the ceiling.
      tmpfsThreshold = 80;

      # memory.events max threshold: when a service's cgroup hits MemoryMax this
      # many times, flag it. The PMA page-cache death-loop hit max 27,312 times
      # in minutes. A healthy service should be 0. >100 indicates a thrash loop.
      memoryEventsMaxThreshold = 100;

      # fstrim duration alert threshold (seconds). Daily fstrim on QLC NAND
      # should take 10-15 min after the initial 446 GiB backlog is cleared.
      # >30 min indicates either a huge backlog (SLC cache churn) or the trim
      # is competing with heavy host I/O.
      fstrimDurationThreshold = 1800;

      # Disk usage alert threshold (percentage). Root filesystem fill (90-93%)
      # has been a chronic issue across multiple reports. 85% gives early
      # warning before the critical zone.
      diskUsageThreshold = 85;

      # zram swap fill alert threshold (percentage of the zram device capacity
      # consumed). With zram-only swap (no disk fallback), a full zram forces
      # the kernel into page-cache reclaim — the BTRFS I/O storm precursor.
      # Alert at 90% to leave headroom before the 100% cliff.
      zramFillThreshold = 90;

      # Crash-loop detection: restarts per collection interval (2min) that
      # indicate a crash loop. The browser-history 520-restart loop had ~26
      # restarts per 2min. 3 restarts in 2 minutes is definitely a crash loop.
      crashLoopRestartThreshold = 3;

      # Crush session pressure: concurrent crush TUI sessions above which a
      # sustained-pressure alert fires. 2026-08-22 freeze census ran ~12
      # sessions (52 crush + 50 bun procs) as a major memory consumer;
      # 6 is roughly double a normal heavy day (user decision: monitor-only).
      crushSessionAlertThreshold = 6;

      # Forgejo mirror staleness: freshest pull-mirror sync older than this
      # flags the sync pipeline as stalled. Mirrors run on an 8h interval
      # with a 30m update_mirrors cron — healthy freshest age is minutes;
      # 10h = one full interval + slack (2026-08-22 dead-queue outage was
      # discovered only via frozen mirror.updated_unix).
      forgejoMirrorStalenessSeconds = 10 * 3600;

      # Forgejo mirror journal-error threshold per 30 min window. The ENOENT
      # era logged ~100 errors/30min; a single transient git failure should
      # not page. >=3 = a systematic failure retrying every cron round.
      forgejoMirrorErrorThreshold = 3;

      # Per-mirror staleness bound for the sync-backlog count (wave-2 #7,
      # 2026-10-16): mirrors whose last sync ATTEMPT is older than 2× the 2h
      # pull interval. TouchMirror advances updated_unix on FAILED attempts
      # too, so this climbs ONLY when the queue is not running at all —
      # exactly the partial-wedge shape the freshest-age stall flag cannot
      # see (freshest advances while dozens lag). GitHub-outage failures
      # show in _erroring instead. Threshold paging is a SigNoz rule; Gatus
      # owns metric PRESENCE only (a boot catch-up legitimately reads high).

      # PMA commit-failure threshold per 1h window. The 2026-08-22..09-02
      # blackout logged hundreds of "commit failed" lines per hour (dead AI
      # provider, ~3,800 total) while liveness stayed green; a single
      # transient failure (dirty index race) must not page. >=3/h = the
      # sustained-failure class.
      pmaCommitFailureThreshold = 3;

      # PMA heuristic-fallback threshold per 24h window. Fallbacks keep work
      # landing while the AI provider chain is down (deliberate degraded
      # mode), so they are visible but non-fatal: a handful per day is normal
      # FastFlowLM cold-load timing, >=20/day means the LLM path is dead and
      # every commit message is degraded.
      pmaHeuristicFallbackThreshold = 20;

      # PMA fallback-RATIO floor + percent: the 24h COUNT threshold above is
      # volume-blind — a quiet week landing 2 heuristic commits of 2 total
      # (100% LLM-dead) trips nothing (2 < 20). Live 2026-09-19: the count
      # threshold works at high volume (1337 fallbacks/24h tripped), so the
      # ratio closes only the low-volume gap. Ratio computes once the 24h
      # commit sample reaches the floor (3) and trips at >=90% heuristic
      # share — near-always-degraded at a sample size where noise cannot
      # reach 90%.
      pmaCommitRatioMinCommits = 3;
      pmaCommitRatioPercentThreshold = 90;

      # journald staleness threshold in seconds (the 2026-08-18 freeze:
      # journald froze at 13:25:36 and every journal read went dark for
      # hours, with zero alerts; journald has no self-monitoring). The
      # newest journal entry older than this means nothing reaches the
      # journal any more. evo-x2 is never quiet: measured 2026-12-20 over
      # 24h, 2.2M entries and a longest silent gap of 20.5 s, so 900 s is
      # more than 40 times that gap and still far inside the hour-plus the
      # freeze lasted.
      journalStaleThresholdSeconds = 900;

      # Pocket ID SQLITE_BUSY event threshold per 24h window. Pocket ID is
      # the ONLY login path for paperless (SSO-only since 2026-09-02), forgejo,
      # gatus, immich and every oauth2-proxy vHost — a degraded (locked) DB is
      # a homelab-wide SPOF event. 2026-09-02 measured 30 events/24h under
      # memory pressure while the service still served; >=10/24h = sustained
      # lock contention worth an alert (single transient retries don't page).
      pocketIdBusyEventThreshold = 10;

      # Slow-churn detection: CUMULATIVE NRestarts since the last explicit
      # (deploy/manual) start. Catches restart chains that never trip the
      # per-interval threshold above — e.g. hermes' exit-75 drain-timeout
      # chain (RestartForceExitStatus=75) restarting once every few minutes
      # indefinitely while every liveness probe stays green. NRestarts resets
      # to 0 on every systemctl restart (deploys), so deploy churn itself
      # cannot accumulate here.
      restartChurnThreshold = 5;

      # Active-churn quiet window (2026-11-25, restart-churn false-positive
      # class): NRestarts alone latches forever after a churny episode. The
      # tq-agent-pool PSI entry gate refuses starts as DESIGNED unit
      # failures during IO storms (refire-until-calm, tq-agent-pool.nix);
      # the 2026-11-25 post-crash storm churned 26 restarts before the pool
      # recovered — and the flag then stayed 1 for hours while the pool was
      # healthy, because NRestarts resets only on reboot/explicit restart.
      # The churn flag therefore additionally requires a restart observed
      # within this window: it reports ACTIVE churn. 60min keeps every
      # documented detection class live (hermes exit-75: restart every few
      # minutes; the 2026-10-20..25 nsfw class: ~30-min cadence) while a
      # recovered service reads 0 within the hour.
      restartChurnQuietMinutes = 60;

      systemHealthMetrics = pkgs.writeShellApplication {
        name = "system-health-metrics";
        runtimeInputs = [
          pkgs.coreutils
          pkgs.gnugrep
          pkgs.gawk
          pkgs.getent
          pkgs.systemd
          pkgs.curl
          pkgs.jq
          pkgs.procps
          pkgs.sqlite
        ];
        text = ''
          OUT="${textfileDir}/system_health.prom"
          # Unique tmp per run (mktemp): a fixed .tmp name collides with
          # stale foreign-owned leftovers in the sticky 1777 textfile dir,
          # and rename-over-foreign needs CAP_FOWNER (mail-relay
          # 2026-09-02..06 outage class).
          mkdir -p "${textfileDir}"
          # Reap SIGKILL corpses (2026-09-19 audit): a run killed by the
          # unit timeout's final SIGKILL dies BEFORE the EXIT trap fires and
          # leaves a 0-byte mktemp leftover — 21 accumulated 2026-09-06..19,
          # one per storm-killed run. Older than 2h = no live run can own it
          # (run ceiling is 5min). Root has CAP_FOWNER; harmless as user.
          ${pkgs.findutils}/bin/find "${textfileDir}" -maxdepth 1 -type f -name 'system_health.prom.??????' -mmin +120 -delete 2>/dev/null || true
          ${pkgs.findutils}/bin/find "${textfileDir}" -maxdepth 1 -type f -name '.system_health_*_state.??????' -mmin +120 -delete 2>/dev/null || true
          # Census-ring tmp corpses share the SIGKILL class above; never
          # scraped (not *.prom).
          ${pkgs.findutils}/bin/find "${textfileDir}" -maxdepth 1 -type f -name 'census-memory-ring.log.??????' -mmin +120 -delete 2>/dev/null || true
          # State-file tmp handles (mktemp, niri doctrine): a fixed
          # "<state>.tmp" truncate-open in this sticky 1777 dir dies EACCES
          # on a foreign-owned leftover — harden{} strips CAP_DAC_OVERRIDE
          # and this unit carries only CAP_FOWNER + CAP_DAC_READ_SEARCH.
          # mktemp self-heals with zero caps; initialized empty so the EXIT
          # trap never expands an unset variable (set -u in the wrapper).
          CPU_STATE_TMP=""
          RESTART_STATE_TMP=""
          OOMD_STATE_TMP=""
          CHURN_STATE_TMP=""
          TMP="$(mktemp "${textfileDir}/system_health.prom.XXXXXX")"
          chmod 644 "$TMP"
          WALK_DIR="$(mktemp -d)"
          trap 'rm -f "$TMP"; rm -rf "$WALK_DIR"; for f in "$CPU_STATE_TMP" "$RESTART_STATE_TMP" "$OOMD_STATE_TMP" "$CHURN_STATE_TMP"; do if [ -n "$f" ]; then rm -f "$f"; fi; done' EXIT
          CPU_STATE="${textfileDir}/.system_health_cpu_state"
          RESTART_STATE="${textfileDir}/.system_health_restart_state"
          OOMD_STATE="${textfileDir}/.system_health_oomd_state"
          CHURN_STATE="${textfileDir}/.system_health_churn_state"
          NOW_EPOCH=$(date +%s)

          # === Enabled-but-inactive unit detection (2026-09-19) ===
          # The 2026-09-14 pool-dropout class: an enabled daemon nobody
          # started runs DARK the whole boot while every event-driven layer
          # stays green (the mount job's cancellation left the consumers
          # INACTIVE, not failed — nothing paged, no "Dependency failed"
          # lines, zero pending jobs). Exclusions keep the signal honest:
          #   - oneshots: legitimately inactive after a successful exit
          #   - socket-activated: legitimately inactive until first
          #     connection (fastflowlm class)
          #   - template units (@): never instantiated
          # Scans the SYSTEM manager plus every user manager in
          # monitoredUserManagers (machined bus proxy for user managers).
          # Fail-closed: a failed listing sets scrape_errors 1.
          INACTIVE_UNITS=""
          INACTIVE_COUNT=0
          INACTIVE_SCRAPE_ERRORS=0
          collect_inactive_enabled=${lib.boolToString cfg.collectEnabledInactive}
          # shellcheck disable=SC2086  # word split intentional: config-set unit identifiers
          INACTIVE_ALLOW="${lib.concatStringsSep " " cfg.enabledInactiveAllowlist}"
          # 2026-10-06 gkr-pam burst fix: each `systemctl
          # --machine=u@.host --user` call shells out to `systemd-run -M.host
          # -pUser=u -pPAMName=login systemd-stdio-bridge`, opening a full
          # `login` PAM session — and pam_gnome_keyring auto_start (the only
          # stack carrying it is /etc/pam.d/login) fails promptless
          # ("couldn't unlock the login keyring") on every one. The old
          # per-unit is-active/show/is-enabled probing here meant ~28
          # journal lines + throwaway logind sessions per 2-min scan. The
          # direct user bus cannot replace it from this unit: harden{}
          # caps (CAP_DAC_READ_SEARCH+CAP_FOWNER) bar connecting to the
          # 0660 user-bus socket and any setuid drop. So BATCH instead: one
          # `show` for all candidate services + one for their sockets
          # (2-3 machined bridges per scan instead of ~30).
          scan_inactive_units() { # $1 = label; remaining args = systemctl prefix ("--machine=u@.host --user" or none)
            local label="$1"
            shift
            local out="" unit="" u="" candidates="" line="" cur=""
            # shellcheck disable=SC2086  # empty prefix must expand to zero words
            out=$(timeout 45 systemctl "$@" list-unit-files --type=service --state=enabled --legend=no --no-legend --plain 2>/dev/null) || {
              INACTIVE_SCRAPE_ERRORS=1
              return 0
            }
            while read -r unit _rest; do
              [ -n "$unit" ] || continue
              case "$unit" in *@*) continue ;; esac
              # Allowlist: known-benign permanently-inactive units
              skip=0
              for allowed in $INACTIVE_ALLOW; do
                [ "$unit" = "$allowed" ] && { skip=1; break; }
              done
              [ "$skip" = 1 ] && continue
              candidates="$candidates $unit"
            done <<< "$out"
            [ -n "$candidates" ] || return 0
            # ONE batched show for all candidates: Id anchors each per-unit
            # property block (same active-state set is-active exits 0 for).
            local -A seen_active=() seen_type=()
            # shellcheck disable=SC2086  # candidate list holds validated unit names
            while IFS= read -r line; do
              case "$line" in
                Id=*) cur="''${line#Id=}" ;;
                ActiveState=*) [ -n "$cur" ] && seen_active["''${cur}"]="''${line#ActiveState=}" ;;
                Type=*) [ -n "$cur" ] && seen_type["''${cur}"]="''${line#Type=}" ;;
              esac
            done < <(timeout 45 systemctl "$@" show -p Id -p ActiveState -p Type $candidates 2>/dev/null)
            # Socket-activated: a matching ENABLED .socket owns startup.
            # ONE batched show for the sockets of surviving candidates
            # (normally zero — this pass only runs during real findings).
            local -A socket_state=()
            local sock_candidates=""
            for u in $candidates; do
              case "''${seen_active[$u]:-}" in active|reloading|activating) continue ;; esac
              [ "''${seen_type[$u]:-}" = "oneshot" ] && continue
              sock_candidates="$sock_candidates ''${u%.service}.socket"
            done
            if [ -n "$sock_candidates" ]; then
              # shellcheck disable=SC2086
              while IFS= read -r line; do
                case "$line" in
                  Id=*) cur="''${line#Id=}" ;;
                  UnitFileState=*) [ -n "$cur" ] && socket_state["''${cur}"]="''${line#UnitFileState=}" ;;
                esac
              done < <(timeout 45 systemctl "$@" show -p Id -p UnitFileState $sock_candidates 2>/dev/null)
            fi
            for u in $candidates; do
              case "''${seen_active[$u]:-}" in active|reloading|activating) continue ;; esac
              [ "''${seen_type[$u]:-}" = "oneshot" ] && continue
              case "''${socket_state["''${u%.service}.socket"]:-}" in enabled*) continue ;; esac
              INACTIVE_UNITS="$INACTIVE_UNITS $label:$u"
              INACTIVE_COUNT=$((INACTIVE_COUNT + 1))
            done
          }
          if [ "$collect_inactive_enabled" = "true" ]; then
            scan_inactive_units system
            # shellcheck disable=SC2043  # single-user hosts legitimately iterate once
            for u in ${lib.concatMapStringsSep " " (u: "${u}") cfg.monitoredUserManagers}; do
              scan_inactive_units "$u" --machine="$u"@.host --user
            done
          fi

          # systemctl show --value returns literal "[not set]" on stdout
          # (exit 0) for stopped/inactive services. This sanitizes it to 0
          # so node_exporter doesn't reject the entire textfile.
          systemctl_value() {
            local val
            val=$(systemctl show "$@" --value 2>/dev/null) || val=0
            if [ -z "$val" ] || [ "$val" = "[not set]" ]; then
              val=0
            fi
            printf '%s' "$val"
          }

          # ── Parallel journal walks (2026-09-19 worst-case fix) ─────────
          # The five timeout-bounded journal walks (forgejo, pma ×2,
          # pocket-id, oomd) used to run SERIALLY: 4×60s + 30s ≈ 270s of
          # budget on top of the per-service loops summed to ≈500s against
          # a 180s unit ceiling — EVERY run under an IO storm died at the
          # timeout (2026-09-03: 30+ min of straight 3min-timeouts, whole
          # textfile stale, sev1 paging every 30min). Each walk now runs in
          # a background job writing "<status> <count>" to its WALK_DIR
          # file while the rest of the collector proceeds; results are
          # consumed after `wait` (the oomd block, the LAST launcher).
          # Worst case = the longest single budget (90s, the pocket-id
          # walk), not the sum.
          walk_journal() {
            local outfile="$1" unit="$2" since="$3" pattern="$4" budget="$5"
            local count="" status=0
            count=$(timeout "$budget" journalctl -u "$unit" --since "$since" --grep "$pattern" --output cat --no-pager 2>/dev/null | wc -l) || status=$?
            printf '%s %s\n' "$status" "''${count:-0}" > "$outfile"
          }

          walk_cached() {
            # Stale-while-revalidate layer over walk_journal for the six
            # trailing-24h COUNT walks (io-perf plan A04, 2026-12-10):
            # the metric only needs "a 24h count, fresh to half an hour",
            # but the walk is a full 24h journal scan of a BUSY unit
            # (pma, forgejo, pocket-id log enough that a cold scan reads
            # hundreds of MiB) re-run every 2 minutes: the timer fleet's
            # single largest read class. The count is now computed at
            # most every 1800s (the TTL literal below) and replayed from
            # a state file in between; the -1h/-30min/raw walks and every
            # 2-minute detector stay uncached, and alert LATENCY for the
            # cached counts degrades by at most 30 minutes (accepted by
            # the plan: only the 24h windows are cached). Cache line =
            # <status> <count> <epoch> in textfileDir, written
            # mktemp+atomic-mv per the sticky-dir doctrine above (the
            # -mmin +120 reaper pattern covers the .?????? corpses).
            # Fail-open-to-recompute: a missing, corrupt, stale or FAILED
            # (>=2) line is never trusted; only successful (exit <=1)
            # counts are cached, so scrape_errors semantics are unchanged.
            local outfile="$1" key="$2" unit="$3" since="$4" pattern="$5" budget="$6"
            local cache="${textfileDir}/.system_health_walk_''${key}_state"
            local c_status=2 c_count="" c_epoch=""
            local cache_line=""
            if [ -f "$cache" ]; then
              cache_line=$(head -c 64 "$cache" 2>/dev/null) || cache_line=""
            fi
            if printf '%s\n' "$cache_line" | grep -qE '^[0-9]+ [0-9]+ [0-9]+$'; then
              read -r c_status c_count c_epoch <<< "''${cache_line}" || true
              local age=$((NOW_EPOCH - c_epoch))
              if [ "$c_status" -le 1 ] && [ "$age" -ge 0 ] && [ "$age" -lt 1800 ]; then
                printf '%s %s\n' "$c_status" "$c_count" > "$outfile"
                return 0
              fi
            fi
            local count="" status=0
            count=$(timeout "$budget" journalctl -u "$unit" --since "$since" --grep "$pattern" --output cat --no-pager 2>/dev/null | wc -l) || status=$?
            printf '%s %s\n' "$status" "''${count:-0}" > "$outfile"
            if [ "$status" -le 1 ]; then
              local tmp=""
              tmp=$(mktemp "''${cache}.XXXXXX") || return 0
              printf '%s %s %s\n' "$status" "''${count:-0}" "$NOW_EPOCH" > "$tmp"
              mv "$tmp" "$cache" 2>/dev/null || rm -f "$tmp"
            fi
          }

          memcg_oom_remember() { # $1 state file, $2 raw capture of a COMPLETED scan
            # Last-good capture behind memcg_oom_replay: the scan epoch on
            # line 1, the raw kernel lines after it. mktemp + atomic mv per
            # the sticky-dir doctrine at the top of this script (the
            # -mmin +120 reaper covers the .?????? corpses). Best effort: a
            # capture that cannot be persisted is still emitted this run.
            local tmp=""
            tmp=$(mktemp "''${1}.XXXXXX") || return 0
            { echo "$NOW_EPOCH"; cat "$2"; } > "$tmp" 2>/dev/null || { rm -f "$tmp"; return 0; }
            mv "$tmp" "$1" 2>/dev/null || rm -f "$tmp"
          }

          memcg_oom_replay() { # $1 walk status, $2 state file, $3 raw capture target
            # 2026-12-11: every journalctl call pays a fixed cold read (it
            # opens all ~100 journal files and probes an index in each), so
            # under the nightly IO storms this unit (background IO tier)
            # cannot finish even a quiet 24h kernel scan inside its 30s
            # budget: 229 of 4905 runs timed out in 7.4 days, all inside
            # storms, and every one failed the "Memcg OOM Collector"
            # check. The count is forensic with no value alert and the
            # journal keeps the lines, so a TIMED-OUT scan replays the last
            # completed capture while one is younger than
            # MEMCG_OOM_MAX_STALE and catches up at the next completed
            # scan. Everything else fails closed as before: any other walk
            # status, a missing / corrupt / future-stamped capture, and no
            # completed scan inside the budget. Reverses the fail-closed
            # state the caller already set; every non-replay path returns 0.
            local epoch="" age=0
            [ "$1" = 124 ] || return 0
            [ -f "$2" ] || return 0
            read -r epoch < "$2" 2>/dev/null || return 0
            [ -n "$epoch" ] || return 0
            case "$epoch" in *[!0-9]*) return 0 ;; esac
            age=$(( NOW_EPOCH - epoch ))
            [ "$age" -ge 0 ] && [ "$age" -lt "$MEMCG_OOM_MAX_STALE" ] || return 0
            tail -n +2 "$2" > "$3" 2>/dev/null || return 0
            MEMCG_OOM_TOTAL=$(grep -c . "$3" 2>/dev/null) || MEMCG_OOM_TOTAL=0
            MEMCG_OOM_SCRAPE_ERRORS=0
            echo "system-health: memcg oom journal scan timed out; replaying the last good capture (''${age}s old, budget ''${MEMCG_OOM_MAX_STALE}s)" >&2
          }

          journal_tail_probe() {
            # The newest journal entry's __REALTIME_TIMESTAMP (microseconds),
            # or nothing. Unfiltered on purpose: a filtered -n walks the
            # whole match set forward (the 2026-11-17 papdashboard lesson),
            # an unfiltered --reverse -n 1 reads the tail alone (14 ms
            # live, 2026-12-20).
            local ts=""
            ts=$(timeout 60 journalctl --reverse -n 1 --output export --no-pager 2>/dev/null | sed -n 's/^__REALTIME_TIMESTAMP=//p') || ts=""
            printf '%s\n' "$ts" > "$WALK_DIR/journal-tail"
          }

          journal_consume() {
            # Reads the tail probe's answer and sets JOURNAL_AGE_SECONDS,
            # JOURNAL_STALE and JOURNAL_PROBE_ERRORS. A COMPLETED read is
            # persisted as the last good reading (<probe epoch> <entry
            # epoch>, seconds). A FAILED one (timeout, no timestamp) replays
            # that reading while it is younger than journal_replay_max_age
            # and recomputes the verdict against the real clock: a frozen
            # journald is still caught through a storm of timed-out reads,
            # while the reads themselves page nobody (the memcg-oom lesson
            # of 2026-12-11). No reading that young fails closed: the two
            # value gauges stay empty and are not emitted. Returns 0 on
            # every path.
            local tail_us="" seen_s="" probe_epoch="" probe_age="" tmp=""
            if [ -n "''${JOURNAL_PROBE_PID:-}" ]; then
              wait "$JOURNAL_PROBE_PID" 2>/dev/null || true
            fi
            tail_us=$(cat "$WALK_DIR/journal-tail" 2>/dev/null) || tail_us=""
            case "$tail_us" in *[!0-9]* | "")
              seen_s=""
              if [ -f "$JOURNAL_STATE" ]; then
                read -r probe_epoch seen_s < "$JOURNAL_STATE" 2>/dev/null || { probe_epoch=""; seen_s=""; }
              fi
              probe_age=""
              case "$probe_epoch" in *[!0-9]* | "") probe_age="" ;; *) probe_age=$(( NOW_EPOCH - probe_epoch )) ;; esac
              case "$seen_s" in *[!0-9]*) seen_s="" ;; esac
              if [ -z "$probe_age" ] || [ "$probe_age" -lt 0 ] || [ "$probe_age" -ge "$journal_replay_max_age" ]; then
                seen_s=""
              fi
              if [ -n "$seen_s" ]; then
                echo "system-health: journald tail read failed; replaying the last good reading (''${probe_age}s old, budget ''${journal_replay_max_age}s)" >&2
              else
                echo "system-health: journald tail read failed and no reading younger than ''${journal_replay_max_age}s is on hand" >&2
              fi
              ;;
            *)
              seen_s=$(( tail_us / 1000000 ))
              tmp=$(mktemp "''${JOURNAL_STATE}.XXXXXX") || tmp=""
              if [ -n "$tmp" ]; then
                echo "$NOW_EPOCH $seen_s" > "$tmp"
                mv "$tmp" "$JOURNAL_STATE" 2>/dev/null || rm -f "$tmp"
              fi
              ;;
            esac
            if [ -n "$seen_s" ]; then
              JOURNAL_AGE_SECONDS=$(( NOW_EPOCH - seen_s ))
              [ "$JOURNAL_AGE_SECONDS" -lt 0 ] && JOURNAL_AGE_SECONDS=0
              JOURNAL_STALE=0
              [ "$JOURNAL_AGE_SECONDS" -ge "$journal_stale_after" ] && JOURNAL_STALE=1
              JOURNAL_PROBE_ERRORS=0
            fi
          }

          emit_service() {
            local svc="''${1?}"
            local active_val=0
            local failed_val=0
            local limit_hit=0

            # ONE systemctl read per service (was 4: is-active, is-failed,
            # NRestarts, Result — ~25 monitored services × 4 forks = ~100
            # execs per run, a real fork-storm contribution under IO
            # pressure). ActiveState "failed" ≡ is-failed; Result
            # "start-limit-hit" covers the limit. NRestarts comes from the
            # merged CPU+restart state single-read (written before this
            # block runs — one read per service per run, not two).
            local state="" result=""
            {
              read -r state
              read -r result
            } < <(systemctl show "$svc" -p ActiveState -p Result --value 2>/dev/null)
            state="''${state:-}"
            result="''${result:-}"
            [ "$state" = "active" ] && active_val=1
            [ "$state" = "failed" ] && failed_val=1
            [ "$result" = "start-limit-hit" ] && limit_hit=1
            local nrestarts
            nrestarts=$(grep "^$svc " "$RESTART_STATE" 2>/dev/null | awk '{print $2}') || nrestarts=0
            nrestarts="''${nrestarts:-0}"
            case "$nrestarts" in *[!0-9]*) nrestarts=0 ;; esac

            echo "system_service_active{service=\"''${svc}\"} ''${active_val}"
            echo "system_service_state_failed{service=\"''${svc}\"} ''${failed_val}"
            echo "system_service_nrestarts{service=\"''${svc}\"} ''${nrestarts}"
            echo "system_service_start_limit_hit{service=\"''${svc}\"} ''${limit_hit}"
          }

          # === CPU + restart tracking (single read per service) ===
          # CPU tracking: read previous CPUUsageNSec per service from state file,
          # compute delta / elapsed to get average CPU% since last collection.
          # The two per-service reads (CPUUsageNSec + NRestarts) used to live in
          # TWO separate loops, each with its own systemctl call — merged 2026
          # -09-19: ONE `systemctl show -p CPUUsageNSec -p NRestarts` per
          # service. SWAP BUG FIXED 2026-10-25: the merged read assumed
          # properties print in flag order and read them positionally — but
          # systemctl show prints them in its OWN order (live-probed: with
          # `-p CPUUsageNSec -p NRestarts` the output is NRestarts-FIRST), so
          # for six weeks cpu_nsec held NRestarts and cur_r held CPUUsageNSec:
          # system_service_nrestarts carried CPU-nanoseconds (nix-daemon
          # 8.4e13), system_service_cpu_percent read ~0 fleet-wide, and the
          # crash-loop delta (correct cur_r vs swapped prev_r) could never be
          # positive — the fast detector was structurally dead. Keyed parse
          # (no --value, match on the `Key=` prefix) is order-immune.
          declare -A prev_cpu_nsec prev_cpu_ts prev_restarts prev_churn_growth
          if [ -f "$CPU_STATE" ]; then
            while IFS=' ' read -r s n t; do
              [ -n "$s" ] && prev_cpu_nsec["$s"]="$n" && prev_cpu_ts["$s"]="$t"
            done < "$CPU_STATE"
          fi
          if [ -f "$RESTART_STATE" ]; then
            while IFS=' ' read -r s n; do
              [ -n "$s" ] && prev_restarts["$s"]="$n"
            done < "$RESTART_STATE"
          fi
          # Active-churn growth epochs (2026-11-25): per-service epoch of the
          # most recent NRestarts increment, in a sibling state file — NOT a
          # 3rd field of .system_health_restart_state, whose 2-field schema
          # is pinned by the restart-tracking probe's slice + assertions. 0
          # = never / pre-tracking / counter reset by an explicit restart.
          if [ -f "$CHURN_STATE" ]; then
            while IFS=' ' read -r s g; do
              [ -n "$s" ] && prev_churn_growth["$s"]="$g"
            done < "$CHURN_STATE"
          fi

          # Write new state for next run (mktemp per file — sticky-dir
          # doctrine note at the top of this script).
          CPU_STATE_TMP="$(mktemp "''${CPU_STATE}.XXXXXX")"
          RESTART_STATE_TMP="$(mktemp "''${RESTART_STATE}.XXXXXX")"
          CHURN_STATE_TMP="$(mktemp "''${CHURN_STATE}.XXXXXX")"
          for svc in ${lib.concatMapStringsSep " " (s: "'${s}'") allMonitoredServices}; do
            cpu_nsec=0
            cur_r=0
            while IFS='=' read -r prop val; do
              case "$prop" in
                CPUUsageNSec) cpu_nsec="$val" ;;
                NRestarts) cur_r="$val" ;;
              esac
            done < <(systemctl show "$svc" -p CPUUsageNSec -p NRestarts --no-pager 2>/dev/null)
            # systemctl prints "[not set]" for stopped units. An
            # unguarded write poisons the state file and node_exporter then rejects
            # the whole system_health.prom (2026-09-20 nrestarts="[not" incident)
            cpu_nsec="''${cpu_nsec:-0}"
            cur_r="''${cur_r:-0}"
            case "$cpu_nsec" in *[!0-9]*) cpu_nsec=0 ;; esac
            case "$cur_r" in *[!0-9]*) cur_r=0 ;; esac
            echo "$svc $cpu_nsec $NOW_EPOCH" >> "$CPU_STATE_TMP"
            echo "$svc $cur_r" >> "$RESTART_STATE_TMP"
          done
          mv "$CPU_STATE_TMP" "$CPU_STATE"
          mv "$RESTART_STATE_TMP" "$RESTART_STATE"

          # === User-1000.slice memory (desktop-only) ===
          collect_user_slice=${lib.boolToString cfg.collectUserSlice}
          SLICE_OVER=0
          SLICE_MEM=0
          if [ "$collect_user_slice" = "true" ]; then
            SLICE_MEM=$(systemctl_value user-1000.slice -p MemoryCurrent)
            SLICE_MEM="''${SLICE_MEM:-0}"
            [ "$SLICE_MEM" -gt ${toString userSliceAlertThreshold} ] 2>/dev/null && SLICE_OVER=1
          fi

          # === GPUActive threshold (Strix Halo only) ===
          collect_gpu_active=${lib.boolToString cfg.collectGpuActive}
          GPU_ACTIVE_KB=0
          GPU_OVER=0
          if [ "$collect_gpu_active" = "true" ]; then
            GPU_ACTIVE_KB=$(grep "^GPUActive:" /proc/meminfo 2>/dev/null | awk '{print $2}') || GPU_ACTIVE_KB=0
            GPU_ACTIVE_KB="''${GPU_ACTIVE_KB:-0}"
            [ "$GPU_ACTIVE_KB" -gt ${toString gpuActiveThresholdKb} ] 2>/dev/null && GPU_OVER=1
          fi

          # === monitor365 DuckDB buffer pressure ===
          collect_monitor365=${lib.boolToString cfg.collectMonitor365}
          DUCKDB_SIZE=0
          BUFFER_PRESSURE=0
          if [ "$collect_monitor365" = "true" ]; then
            DUCKDB_PATH="${cfg.monitor365.stateDir}/monitor365.duckdb"
            if [ -f "$DUCKDB_PATH" ]; then
              DUCKDB_SIZE=$(stat -c %s "$DUCKDB_PATH" 2>/dev/null) || DUCKDB_SIZE=0
              DUCKDB_SIZE="''${DUCKDB_SIZE:-0}"
            fi
            M365_CG=/sys/fs/cgroup/system.slice/monitor365-server.service
            if [ -d "$M365_CG" ]; then
              MEM_CUR=$(cat "$M365_CG/memory.current" 2>/dev/null) || MEM_CUR=0
              MEM_MAX=$(cat "$M365_CG/memory.max" 2>/dev/null) || MEM_MAX=0
              OOM_KILLS=$(awk '/^oom_kill/ {print $2}' "$M365_CG/memory.events" 2>/dev/null) || OOM_KILLS=0
              MEM_CUR="''${MEM_CUR:-0}"; MEM_MAX="''${MEM_MAX:-0}"; OOM_KILLS="''${OOM_KILLS:-0}"
              if [ "$MEM_MAX" -gt 0 ] && [ "$MEM_CUR" -gt 0 ]; then
                if [ $((MEM_CUR * 100 / MEM_MAX)) -ge ${toString monitor365MemPressurePct} ]; then
                  BUFFER_PRESSURE=1
                fi
              fi
              if [ "$OOM_KILLS" -gt 0 ] 2>/dev/null; then
                BUFFER_PRESSURE=1
              fi
            fi
          fi

          # === SigNoz alert rules count ===
          collect_signoz_rules=${lib.boolToString cfg.collectSignozRules}
          RULE_COUNT=0
          RULES_HEALTHY=0
          if [ "$collect_signoz_rules" = "true" ]; then
            RULE_COUNT=$(curl -sf --compressed --max-time 5 http://127.0.0.1:${toString cfg.signoz.port}/api/v1/rules 2>/dev/null | jq '.data.rules | length' 2>/dev/null) || RULE_COUNT=0
            RULE_COUNT="''${RULE_COUNT:-0}"
            if [ "$RULE_COUNT" -gt 15 ] 2>/dev/null; then
              RULES_HEALTHY=1
            fi
          fi

          # === /tmp tmpfs usage ===
          collect_tmpfs=${lib.boolToString cfg.collectTmpfs}
          TMPFS_USAGE=0
          TMPFS_OVER=0
          if [ "$collect_tmpfs" = "true" ] && df /tmp >/dev/null 2>&1; then
            TMPFS_USAGE=$(df --output=pcent /tmp 2>/dev/null | tail -1 | tr -dc '0-9') || TMPFS_USAGE=0
            TMPFS_USAGE="''${TMPFS_USAGE:-0}"
            [ "$TMPFS_USAGE" -ge ${toString tmpfsThreshold} ] 2>/dev/null && TMPFS_OVER=1
          fi

          # === fstrim last-run duration ===
          FSTRIM_DURATION=0
          FSTRIM_OVER=0
          FSTRIM_START=$(systemctl show fstrim -p ExecMainStartTimestamp --value 2>/dev/null || echo "")
          FSTRIM_EXIT=$(systemctl show fstrim -p ExecMainExitTimestamp --value 2>/dev/null || echo "")
          if [ -n "$FSTRIM_START" ] && [ -n "$FSTRIM_EXIT" ] && [ "$FSTRIM_START" != "n/a" ] && [ "$FSTRIM_EXIT" != "n/a" ]; then
            FSTRIM_START_EPOCH=$(date -d "$FSTRIM_START" +%s 2>/dev/null || echo 0)
            FSTRIM_EXIT_EPOCH=$(date -d "$FSTRIM_EXIT" +%s 2>/dev/null || echo 0)
            if [ "$FSTRIM_START_EPOCH" -gt 0 ] && [ "$FSTRIM_EXIT_EPOCH" -ge "$FSTRIM_START_EPOCH" ] 2>/dev/null; then
              FSTRIM_DURATION=$((FSTRIM_EXIT_EPOCH - FSTRIM_START_EPOCH))
              [ "$FSTRIM_DURATION" -gt ${toString fstrimDurationThreshold} ] 2>/dev/null && FSTRIM_OVER=1
            fi
          fi

          # === EMEET PIXY session-aware gate ===
          # emeet-pixyd is a graphical-session user service — it only runs
          # when someone is logged into the niri desktop. Only flag as
          # unexpected-down when niri IS running but the daemon is NOT.
          NIRI_RUNNING=$(pgrep -x niri >/dev/null 2>&1 && echo 1 || echo 0)
          EMEET_RUNNING=$(pgrep -x emeet-pixyd >/dev/null 2>&1 && echo 1 || echo 0)
          EMEET_EXPECTED_DOWN=0
          if [ "$NIRI_RUNNING" = "1" ] && [ "$EMEET_RUNNING" = "0" ]; then
            EMEET_EXPECTED_DOWN=1
          fi

          # === memory.events max counter (death-loop detection) ===
          # The PMA page-cache death-loop hit MemoryMax 27,312 times without a
          # single oom_kill (page cache is reclaimable). This counter catches
          # that pattern: high max events = thrashing against the memory ceiling.
          #
          # Sandbox note: this service runs as root with ProtectSystem=full.
          # "full" only mounts /usr, /boot, /efi, /etc read-only — /sys/fs/cgroup
          # is NOT affected, so memory.events is readable without additional grants.

          # === Gatus self-monitoring meta-check ===
          # Reads gatus's sqlite DB directly (readonly): the HTTP API sits
          # behind OIDC and 401s unauthenticated curl — the old curl-based
          # check always fell back to a phantom 0 (permanently green).
          # Gatus self-prunes result retention, so an endpoint with ZERO
          # successes in the whole table has been failing for the entire
          # retained window. Staleness = db/wal mtime: gatus writes results
          # at least every few minutes; >15 min without a write means gatus
          # itself is wedged or dead. Fail-closed: on any error the value
          # metrics are NOT emitted — gatus pat() presence checks go red.
          collect_gatus=${lib.boolToString cfg.collectGatusHealth}
          GATUS_META_ERRORS=1
          GATUS_ENDPOINTS_LONG_FAIL=""
          GATUS_RESULTS_STALE=""
          GATUS_CHRONIC_RED=""
          if [ "$collect_gatus" = "true" ] && [ -r "${cfg.gatus.dbPath}" ]; then
            GATUS_ENDPOINTS_LONG_FAIL=$(sqlite3 -readonly "${cfg.gatus.dbPath}" "SELECT COUNT(*) FROM endpoints e WHERE EXISTS (SELECT 1 FROM endpoint_results r WHERE r.endpoint_id = e.endpoint_id) AND NOT EXISTS (SELECT 1 FROM endpoint_results r WHERE r.endpoint_id = e.endpoint_id AND r.success = 1)" 2>/dev/null) || GATUS_ENDPOINTS_LONG_FAIL=""
            if [ -n "$GATUS_ENDPOINTS_LONG_FAIL" ]; then
              GATUS_META_ERRORS=0
              GATUS_FRESH_EPOCH=$(stat -c %Y "${cfg.gatus.dbPath}" 2>/dev/null) || GATUS_FRESH_EPOCH=0
              GATUS_WAL_EPOCH=$(stat -c %Y "${cfg.gatus.dbPath}-wal" 2>/dev/null) || GATUS_WAL_EPOCH=0
              if [ "$GATUS_WAL_EPOCH" -gt "$GATUS_FRESH_EPOCH" ] 2>/dev/null; then
                GATUS_FRESH_EPOCH=$GATUS_WAL_EPOCH
              fi
              GATUS_RESULTS_STALE=0
              if [ $((NOW_EPOCH - GATUS_FRESH_EPOCH)) -ge 900 ]; then
                GATUS_RESULTS_STALE=1
              fi
              # Chronic-red escalation (the 2026-10-01 mr-sync lesson: a check
              # sat RED 15 days with an active alert configured and NOTHING
              # acted — per-flap alerts are noise, a never-acted red is a
              # PATTERN). Chronic = the endpoint reported within the last
              # 30 min (gatus alive + check still running) AND has zero
              # successful results in the trailing 24h. Schema verified against
              # the deployed gatus binary's embedded CREATE TABLE (v5.38.0):
              # endpoints(endpoint_id, endpoint_name, endpoint_group),
              # endpoint_results(endpoint_id, success BOOLEAN, timestamp TIMESTAMP).
              # Exempt (2026-12-28): an endpoint whose name carries the
              # registry's known-red marker (" (KNOWN-RED: <reason>)", the
              # `knownRed` field of a services.integration check) is red on
              # purpose until a named decision ends it: it is acted on, so it
              # is not counted here. scripts/test-gatus-chronic-red-sql.sh
              # pins the exemption and its mutation.
              GATUS_CHRONIC_RED=$(sqlite3 -readonly "${cfg.gatus.dbPath}" "SELECT COUNT(*) FROM endpoints e WHERE EXISTS (SELECT 1 FROM endpoint_results r WHERE r.endpoint_id = e.endpoint_id AND r.timestamp > datetime('now', '-30 minutes')) AND NOT EXISTS (SELECT 1 FROM endpoint_results r WHERE r.endpoint_id = e.endpoint_id AND r.success = 1 AND r.timestamp > datetime('now', '-24 hours')) AND e.endpoint_name NOT LIKE '%(KNOWN-RED:%'" 2>/dev/null) || GATUS_CHRONIC_RED=""
              if [ -z "$GATUS_CHRONIC_RED" ]; then
                GATUS_META_ERRORS=1
              fi
            fi
          fi

          # === dnsblockd stats-API wedge probe ===
          # The :9090 stats API can wedge while DNS stays healthy (2026-08-27:
          # every HTTP handler stuck mid-request, CLOSE_WAIT pileup, process
          # idle). The SigNoz scrape-staleness rule catches it via
          # count(up{service_name="dnsblockd"}); this probe gives Gatus an
          # INDEPENDENT tripwire that does not depend on dnsblockd's
          # self-reported OTel labels. 1 = answered HTTP 200 within 5s,
          # 0 = wedged or unreachable. Emitted ONLY when the probe ran —
          # absence fails the Gatus anchored presence check fail-closed.
          collect_dnsblockd_stats=${lib.boolToString cfg.collectDnsblockdStats}
          DNSBLOCKD_STATS_FRESH=""
          if [ "$collect_dnsblockd_stats" = "true" ]; then
            DNSBLOCKD_HTTP_CODE=$(curl -s --compressed --max-time 5 -o /dev/null -w '%{http_code}' "http://127.0.0.1:${toString cfg.dnsblockdStatsPort}/metrics" 2>/dev/null) || DNSBLOCKD_HTTP_CODE="000"
            if [ "$DNSBLOCKD_HTTP_CODE" = "200" ]; then
              DNSBLOCKD_STATS_FRESH=1
            else
              DNSBLOCKD_STATS_FRESH=0
            fi

            # === local-zone via SYSTEM resolver probe ===
            # The :9090/:53 probes prove dnsblockd itself is alive; they stay
            # GREEN while /etc/resolv.conf drifts off 127.0.0.1 (2026-09-02:
            # a manual edit to 1.1.1.1 during a NIC-outage DNS incident
            # killed *.home.lan for every process on the box for ~10h while
            # gatus stayed green; the blocked deploy was the only symptom).
            # 1 = the system resolver (resolv.conf path) resolves a
            # local-zone name, 0 = drift. getent uses glibc NSS = the same
            # resolution path every other process on the box uses.
            if getent hosts auth.home.lan >/dev/null 2>&1; then
              LOCAL_DNS_RESOLVES=1
            else
              LOCAL_DNS_RESOLVES=0
            fi
          fi

          # === Forgejo pull-mirror sync health ===
          # Reads forgejo's sqlite DB directly (readonly, gatus pattern):
          # the API is auth-gated and the journal alone is blind to the
          # silent failure class. Mirror outages come in two shapes
          # (2026-08-18..22 incident), each needing its own signal:
          # 1. ACTIVE failures (forgejo 15.0.6 AddAuthCredentialHelper
          #    aborting every credentialed sync with ENOENT for 2.5 days;
          #    DNS-dead allowlist rechecks logging "not allowed") produce
          #    Error journal lines every cron round — caught by the error
          #    count. TouchMirror advances mirror.updated_unix on FAILURE
          #    too, so the DB age alone cannot see this class.
          # 2. The SILENT dead-queue class: after the 2026-08-22 hard
          #    freeze every restarted forgejo process had a wedged mirror
          #    queue — the update_mirrors cron (30m) pushes dedup-skip at
          #    Trace level and NOTHING is logged; only updated_unix stops
          #    advancing. Caught by the freshest-sync age. Fail-closed: on
          #    any read error only system_forgejo_mirror_scrape_errors=1 is
          #    emitted and the Gatus pat() presence checks go red.
          collect_forgejo_mirrors=${lib.boolToString cfg.collectForgejoMirrors}
          FORGEJO_MIRROR_SCRAPE_ERRORS=1
          FORGEJO_MIRROR_LAST_SYNC_AGE=""
          FORGEJO_MIRROR_STALLED=""
          FORGEJO_MIRROR_ERRORS_30M=""
          FORGEJO_MIRROR_ERRORING=""
          FORGEJO_MIRROR_STALE_COUNT=""
          FORGEJO_AUTH_FAILURES_24H=""
          if [ "$collect_forgejo_mirrors" = "true" ] && [ -r "${cfg.forgejo.dbPath}" ]; then
            # .timeout: forgejo's DB is hot (action_runner heartbeats every
            # ~2s) — without a busy-timeout the readonly query dies on the
            # first SQLITE_BUSY and the check fail-closes permanently.
            # stderr is captured so failures are diagnosable via
            # journalctl -u system-health-metrics.
            FORGEJO_LAST_SYNC=$(sqlite3 -readonly "${cfg.forgejo.dbPath}" ".timeout 5000" "SELECT MAX(updated_unix) FROM mirror" 2>&1) || FORGEJO_LAST_SYNC=""
            if ! echo "$FORGEJO_LAST_SYNC" | grep -qE '^[0-9]+$'; then
              echo "system-health: forgejo mirror query failed: $FORGEJO_LAST_SYNC" >&2
              FORGEJO_LAST_SYNC=""
            fi
            if [ -n "$FORGEJO_LAST_SYNC" ]; then
              FORGEJO_MIRROR_SCRAPE_ERRORS=0
              FORGEJO_MIRROR_LAST_SYNC_AGE=$((NOW_EPOCH - FORGEJO_LAST_SYNC))
              if [ "$FORGEJO_MIRROR_LAST_SYNC_AGE" -lt 0 ] 2>/dev/null; then
                FORGEJO_MIRROR_LAST_SYNC_AGE=0
              fi
              FORGEJO_MIRROR_STALLED=0
              if [ "$FORGEJO_MIRROR_LAST_SYNC_AGE" -ge ${toString forgejoMirrorStalenessSeconds} ] 2>/dev/null; then
                FORGEJO_MIRROR_STALLED=1
              fi
              # Backlog count: mirrors whose last ATTEMPT is older than 2×
              # the 2h pull interval. Same DB read, one extra aggregate —
              # see the constant's comment for why a COUNT beats the
              # freshest-age flag for partial wedges.
              FORGEJO_MIRROR_STALE_COUNT=$(sqlite3 -readonly "${cfg.forgejo.dbPath}" ".timeout 5000" \
                "SELECT COUNT(*) FROM mirror WHERE updated_unix < (strftime('%s','now') - ${toString (4 * 3600)})" 2>/dev/null) \
                || FORGEJO_MIRROR_STALE_COUNT=""
              echo "$FORGEJO_MIRROR_STALE_COUNT" | grep -qE '^[0-9]+$' || FORGEJO_MIRROR_STALE_COUNT=""
              # BOTH bounds are load-bearing (the 2026-08-31 oomd lesson):
              # `--since` bounds the journal walk, `timeout 60` bounds the
              # wall clock (raised from 30 on 2026-09-02: under a 40-80%
              # IO-PSI storm this 30-minute-window walk exceeded 30s
              # repeatedly, the scan fail-closed, the omitted
              # system_forgejo_mirror_erroring blocked every deploy at
              # pre-deploy §10 and paged on collector health instead of
              # mirror health — 60s matches the oomd-scan bound); journalctl
              # exit 1 (no matches) is a VALID empty count; exit >= 2 /
              # timeout 124 fails VISIBLE via scrape_errors — never a
              # phantom 0-error green. The walk itself now runs in PARALLEL
              # (walk_journal above); FORGEJO_MIRROR_ERRORING is consumed
              # after the `wait` in the oomd block (the last launcher).
              FORGEJO_WALK_LAUNCHED=1
              walk_journal "$WALK_DIR/forgejo" forgejo.service "-30 min" "AddAuthCredentialHelperForRemote Error|failed to update mirror repository|pull mirror failed to meet migration URL requirements|failed to get remote address" 60 &
            fi

          # Auth-failure audit walk (wave-2 #6, 2026-10-16): forgejo has no
          # audit-log subsystem on v15, but every rejected auth lands in the
          # journal as a router 401 line (git-http + API) or a
          # "Failed authentication" line. Local password auth is DISABLED
          # (SSO-only), so 401s are anonymous-git probes (~15/day baseline
          # from the runner's unauthenticated retry ladder) or a revoked
          # token looping — the 2026-10-12 sync-token-401 class logged
          # thousands/hour with zero pages. SigNoz owns the threshold rule;
          # this walk only makes the count exist. Runs UNCONDITIONALLY (not
          # gated on the mirror DB) — auth telemetry must not blink when a
          # sqlite read hiccups.
          walk_cached "$WALK_DIR/forgejo-auth" "forgejo-auth" forgejo.service "-24h" "401 Unauthorized|Failed authentication" 60 &
          FORGEJO_AUTH_WALK_LAUNCHED=1
          fi

          # === PMA auto-commit health ===
          # The 2026-08-22..09-02 blackout: every PMA commit failed against a
          # dead AI provider (minimax 429, exhausted Token Plan) for 11 days —
          # ~3,800 failed commits, invisible because nothing watched commit
          # OUTCOMES (service liveness was green the whole time). Two signals:
          #   1. "commit failed" lines in the last hour — sustained active
          #      failure = the blackout class, pages.
          #   2. "committed via heuristic fallback" lines in 24h — the daemon's
          #      degraded mode that still lands work; sustained fallbacks mean
          #      the LLM path is dead (visible, non-fatal threshold).
          # Same IO discipline as the forgejo scan: --since bounds the journal
          # walk, timeout 60 bounds the wall clock (raised from 30 on
          # 2026-09-02 — under the IO-PSI storm + memory emergency the first
          # live runs hit the 30s ceiling and fail-closed on their OWN scans,
          # the exact condition they monitor), journalctl exit<=1 is a valid
          # count (1 = no matches), >=2/timeout fails VISIBLE via
          # scrape_errors — never a phantom green.
          collect_pma_commits=${lib.boolToString cfg.collectPmaCommits}
          PMA_COMMIT_FAILURES_1H=""
          PMA_COMMIT_FAILURES_OVER=""
          PMA_HEURISTIC_FALLBACKS_24H=""
          PMA_HEURISTIC_FALLBACKS_OVER=""
          PMA_COMMITS_24H=""
          PMA_COMMIT_RATIO_OVER=""
          PMA_COMMIT_RATIO_PCT=""
          PMA_GENERATE_TIMEOUTS_24H=""
          FLM_COREDUMPS_24H=""
          FLM_CRASH_TRIGGER_PAIR=""
          # 2026-11-17: set when the flm walk itself fails — feeds the
          # system_health_collector_errors aggregate (empty-value class:
          # a timed-out walk left the composite UNSET while the count
          # read "0", emitting a value-less line that poisoned the file)
          FLM_SCAN_ERRORS=0
          PMA_COMMIT_SCRAPE_ERRORS=1
          # flm coredump walk is UNCONDITIONAL (2026-10-24 decoupling): the
          # coredump count is fastflowlm telemetry that stands alone —
          # launching it under collect_pma_commits silently killed the
          # metric, the composite, and the Gatus anchored check whenever PMA
          # is disabled. The pair still needs both walks' outputs; with PMA
          # off it degrades to a standing 0 (see the flm consume block).
          FLM_WALKS_LAUNCHED=1
          walk_cached "$WALK_DIR/flm-coredumps" "flm-coredumps" fastflowlm.service "-24h" "Main process exited, code=dumped" 60 &
          if [ "$collect_pma_commits" = "true" ]; then
            PMA_COMMIT_SCRAPE_ERRORS=0
            # Both walks run in PARALLEL (walk_journal); consumed after the
            # `wait` in the oomd block.
            PMA_WALKS_LAUNCHED=1
            walk_journal "$WALK_DIR/pma-fail" projects-management-automation.service "-1h" "commit failed" 60 &
            walk_cached "$WALK_DIR/pma-fb" "pma-fb" projects-management-automation.service "-24h" "committed via heuristic fallback" 60 &
            # flm crash-trigger composite (2026-10-23, monitoring.md row:
            # the 2026-10-07 SIGABRT class): a PMA generate request whose
            # client timeout expires (the 28-32s band pre-fix; with
            # OPENAI_TIMEOUT=10m wired, ANY deadline-exceeded generate
            # failure means a consumer still carries a wrong budget)
            # disconnecting into flm's cancel path crashed its heap. The
            # pair (timeouts × coredumps, same 24h window) is the
            # alertable signature; each component is rare post-fix, so the
            # same-window conjunction has no steady-state false-positive
            # path. code=dumped covers both observed statuses (6/ABRT and
            # 11/SEGV).
            walk_cached "$WALK_DIR/pma-timeouts" "pma-timeouts" projects-management-automation.service "-24h" "commit.generate.*context deadline exceeded" 60 &
            # Success line for the ratio denominator. The negative lookahead
            # keeps fallback lines out of the count EVEN IF the fallback
            # journal text also contains "committed changes" — the exact
            # line format is root-gated (unverifiable as a user), so the
            # pattern is written to be correct under BOTH line shapes.
            walk_cached "$WALK_DIR/pma-commits" "pma-commits" projects-management-automation.service "-24h" "^(?!.*heuristic).*committed changes" 60 &
          fi

          # === journald staleness (the 2026-08-18 freeze class) ===
          # The same incident as the PMA block: journald froze at 13:25:36
          # and every journal read went dark for hours with zero alerts,
          # because nothing watched the journal itself. The probe reads the
          # newest entry in the background, started here (right after the
          # PMA commit walks, not gated by them). Its budget overlaps the
          # sections up to the oomd block and adds to the sweep only while
          # the probe itself is still hanging at the barrier there (the
          # block's bare `wait`, or journal_consume's wait on its pid when
          # oomd tracking is off): at most the rest of its 60 s. The verdict
          # is recomputed from the real clock on every sweep, replayed or not.
          JOURNAL_AGE_SECONDS=""
          JOURNAL_STALE=""
          JOURNAL_PROBE_ERRORS=1
          JOURNAL_PROBE_PID=""
          JOURNAL_STATE="${textfileDir}/.system_health_journal_state"
          journal_stale_after=${toString journalStaleThresholdSeconds}
          journal_replay_max_age=1800
          journal_tail_probe &
          JOURNAL_PROBE_PID=$!

          # === Pocket ID SQLITE_BUSY (auth SPOF) ===
          # Pocket ID is the sole identity provider for the SSO-only surface
          # (paperless has NO second login since 2026-09-02). Under memory/
          # IO pressure its SQLite journals "database is locked" (2026-08-22:
          # a fatal locked chain crashed the health check and lost the
          # dnsblockd client row; 2026-09-02: 30 events/24h during the
          # zram-full evening while logins still worked — degraded, not dead).
          # Continuous cover where deploy-time smoke has none. Same journal
          # doctrine as oomd/forgejo/pma: --since window + timeout ceiling +
          # journalctl exit<=1 both valid + fail-closed scrape_errors.
          # Budget is 1.5x the standard 60s walk (2026-11-29): the former
          # 30s cap timed out (status 124) 9 to 33 times a day on a
          # CPU/IO-starved box, with no lock storm behind it, and chained
          # timeouts turned "Pocket ID SQLite Health" red fail-closed; the
          # walk itself needs about a quarter second of CPU on a quiet box.
          collect_pocket_id_busy=${lib.boolToString cfg.collectPocketIdBusy}
          POCKET_ID_BUSY_EVENTS_24H=""
          POCKET_ID_BUSY_OVER=""
          POCKET_ID_BUSY_SCRAPE_ERRORS=1
          if [ "$collect_pocket_id_busy" = "true" ]; then
            POCKET_ID_BUSY_SCRAPE_ERRORS=0
            # Parallel walk (walk_journal); consumed after the `wait` in the
            # oomd block.
            POCKET_ID_WALK_LAUNCHED=1
            walk_cached "$WALK_DIR/pocket-id" "pocket-id" pocket-id.service "-24h" "database is locked" 90 &
          fi

          # === PapDashboard ingest success-count (2026-08-18 sweep ask) ===
          # The only end-to-end proof that gatus's custom alerting provider
          # POSTs LAND: gatus's own access line per ingest
          # ("path=/api/ingest status=200"). 200s vs total ingest requests
          # in the trailing hour — auth failures (401, sops/gatus-env key
          # drift), schema drift (422), route loss (404, stale flake pin)
          # and method bugs (405) all show up as total > ok with the
          # non-200 class visible in the papdashboard journal directly.
          # Same walk doctrine as pocket-id above (window + timeout +
          # exit<=1 valid + fail-closed scrape_errors). Gated on papdashboard
          # being enabled — hosts without the dashboard emit nothing.
          collect_papdashboard_ingest=${lib.boolToString (config.services.papdashboard.enable or false)}
          PAPDASHBOARD_INGEST_OK_1H=""
          PAPDASHBOARD_INGEST_TOTAL_1H=""
          PAPDASHBOARD_INGEST_LAST_OK=""
          PAPDASHBOARD_INGEST_SCRAPE_ERRORS=1
          pap_last_ok() {
            # Timestamp (unix seconds) of the NEWEST status=200 ingest
            # line. BOUNDED + REVERSED (2026-11-17 IO-storm postmortem):
            # this walk used to be the collector's ONLY completely
            # unbounded journal read — `-n 1` iterates the match set
            # FORWARD and keeps the last hit, so it read papdashboard's
            # ENTIRE retained journal every sweep. papdashboard logs
            # ~282k entries/24h (10x every other walked unit combined,
            # measured live 2026-11-17), and the unit's 256M MemoryMax
            # charges the journal page cache to the cgroup — reclaim
            # evicts it between sweeps, so every sweep re-read those
            # scattered pages from disk: 4.4-6.7 GB read per 2-min sweep
            # through the death window (9.1 GB worst), the monitoring
            # collector as a top-3 disk reader while the box died.
            #   --reverse: stop at the FIRST match from the tail — when
            #     the pipeline is healthy the newest 200 is minutes old
            #     and the walk reads a handful of entries instead of the
            #     whole window.
            #   --since -72h: cap the no-200-anywhere worst case
            #     (error-ingest storms, the 2026-10-12 401 class) at 3
            #     days of ONE unit's entries instead of the whole
            #     journal. 72h keeps the "survives quiet periods"
            #     contract (a long-weekend of all-green gatus = zero
            #     alert ingests is legitimate); past it the metric
            #     freezes at 0 = "stale", which after 3 days without a
            #     single successful ingest IS the correct verdict.
            local outfile="$1" ts="" status=0
            ts=$(timeout 30 journalctl -u papdashboard.service --since "-72h" --reverse --grep 'path=/api/ingest status=200' --output export --no-pager -n 1 2>/dev/null | sed -n 's/^__REALTIME_TIMESTAMP=//p') || status=$?
            ts=$(( ''${ts:-0} / 1000000 ))
            printf '%s %s\n' "$status" "$ts" > "$outfile"
          }
          pap_reachable() {
            # Direct TCP connect to the ingest port — the whole point is that
            # journal counts are DEAD-INVISIBLE when papdashboard itself is
            # down (0 lines = quiet, not alive). 1 = refused/dark.
            local outfile="$1" status=1
            timeout 5 ${pkgs.bash}/bin/bash -c 'exec 3<>"/dev/tcp/127.0.0.1/${toString ports.papdashboard}"' 2>/dev/null && status=0
            printf '%s\n' "$status" > "$outfile"
          }
          if [ "$collect_papdashboard_ingest" = "true" ]; then
            PAPDASHBOARD_INGEST_SCRAPE_ERRORS=0
            PAPDASHBOARD_WALKS_LAUNCHED=1
            walk_journal "$WALK_DIR/pap-ok" papdashboard.service "-1h" "path=/api/ingest status=200" 30 &
            walk_journal "$WALK_DIR/pap-total" papdashboard.service "-1h" "path=/api/ingest status=[0-9]" 30 &
            pap_last_ok "$WALK_DIR/pap-last" &
            pap_reachable "$WALK_DIR/pap-reachable" &
          fi

          # === Kernel memcg OOM kills (freeze-#28 class) ===
          # KERNEL hard-limit kills (CONSTRAINT_MEMCG) — the userspace
          # systemd-oomd counter above sees "Marked for killing" only. The
          # kernel line format (preserved freeze-#28 evidence, 2026-10-12):
          #   oom-kill:constraint=CONSTRAINT_MEMCG,nodemask=(null),cpuset=/,
          #   mems_allowed=0,oom_memcg=/system.slice/tq-agent-pool.service,
          #   task_memcg=...,task=nix,pid=...,uid=...
          # walk_journal only counts; this section needs the RAW lines for
          # per-memcg grouping, so it captures to a file in the same parallel
          # window (journalctl exit 1 = no kills = valid empty; >=2/timeout
          # fails VISIBLE via scrape_errors).
          collect_memcg_oom=${lib.boolToString cfg.collectMemcgOom}
          MEMCG_OOM_TOTAL=""
          MEMCG_OOM_SCRAPE_ERRORS=1
          MEMCG_OOM_RAW="$WALK_DIR/memcg-oom.raw"
          MEMCG_OOM_STATUS_FILE="$WALK_DIR/memcg-oom.status"
          MEMCG_OOM_STATE="${textfileDir}/.system_health_memcg_oom_state"
          # Replay budget for a TIMED-OUT scan (the nightly-storm class,
          # memcg_oom_replay): 7200s = 60 missed 2-minute runs. The
          # longest observed timeout streak is 36 minutes (123 timeout
          # streaks in 7.4 days, 115 of them under 10 minutes).
          MEMCG_OOM_MAX_STALE=7200
          if [ "$collect_memcg_oom" = "true" ]; then
            MEMCG_OOM_SCRAPE_ERRORS=0
            MEMCG_OOM_WALK_LAUNCHED=1
            (
              # Real exit code, errexit-surviving: journalctl exits 1 on a
              # quiet window (valid empty per the contract above), and the
              # earlier "\$?" form wrote the LITERAL $? into the status file,
              # failing the -le 1 integer test every run (2026-11-15).
              memcg_walk_rc=0
              timeout 30 journalctl -k --since "-24h" --grep "oom-kill:constraint=CONSTRAINT_MEMCG" --output cat --no-pager > "$MEMCG_OOM_RAW" 2>/dev/null || memcg_walk_rc=$?
              echo "$memcg_walk_rc" > "$MEMCG_OOM_STATUS_FILE"
            ) &
          fi

          # === Root disk usage ===
          collect_disk_usage=${lib.boolToString cfg.collectDiskUsage}
          DISK_USAGE=0
          DISK_OVER=0
          if [ "$collect_disk_usage" = "true" ] && df / >/dev/null 2>&1; then
            DISK_USAGE=$(df --output=pcent / 2>/dev/null | tail -1 | tr -dc '0-9') || DISK_USAGE=0
            DISK_USAGE="''${DISK_USAGE:-0}"
            [ "$DISK_USAGE" -ge ${toString diskUsageThreshold} ] 2>/dev/null && DISK_OVER=1
          fi

          # === zram swap fill (zram-only swap hosts) ===
          # mm_stat fields: orig_data_size compr_data_size mem_used_total ...
          # "fill" = orig_data_size / disksize = how full the zram SWAP device
          # is. When it hits 100%, the kernel falls back to page-cache reclaim
          # (disk I/O) — the BTRFS I/O storm precursor on zram-only hosts.
          # Metrics are ONLY emitted when /sys is readable: an absent metric
          # makes the Gatus pat() condition fail (fail-closed), never a
          # phantom green from zero defaults.
          collect_zram=${lib.boolToString cfg.collectZram}
          ZRAM_FILL=""
          if [ "$collect_zram" = "true" ] && [ -r /sys/block/zram0/mm_stat ] && [ -r /sys/block/zram0/disksize ]; then
            ZRAM_ORIG=$(awk '{print $1}' /sys/block/zram0/mm_stat 2>/dev/null) || ZRAM_ORIG=0
            ZRAM_MEM_USED=$(awk '{print $3}' /sys/block/zram0/mm_stat 2>/dev/null) || ZRAM_MEM_USED=0
            ZRAM_DISKSIZE=$(cat /sys/block/zram0/disksize 2>/dev/null) || ZRAM_DISKSIZE=0
            ZRAM_ORIG="''${ZRAM_ORIG:-0}"
            ZRAM_MEM_USED="''${ZRAM_MEM_USED:-0}"
            ZRAM_DISKSIZE="''${ZRAM_DISKSIZE:-0}"
            if [ "$ZRAM_DISKSIZE" -gt 0 ] 2>/dev/null; then
              ZRAM_FILL=$(awk -v o="$ZRAM_ORIG" -v d="$ZRAM_DISKSIZE" 'BEGIN { printf "%.1f", o * 100.0 / d }')
              ZRAM_OVER=0
              if awk -v f="$ZRAM_FILL" 'BEGIN { exit !(f >= ${toString zramFillThreshold}) }'; then
                ZRAM_OVER=1
              fi
            fi
          fi

          # === Crush agent session census (admission-control monitor) ===
          # 2026-08-22 freeze census: ~12 concurrent crush sessions (52 crush
          # + 50 bun procs) were a major RAM consumer. User decision:
          # monitor-only (no enforcement) — alert when sustained session
          # pressure exceeds the threshold. Each session = one `crush`
          # process (TUI); MCP/bun children are excluded by -x.
          CRUSH_SESSIONS=$(pgrep -x crush 2>/dev/null | wc -l) || CRUSH_SESSIONS=0
          CRUSH_SESSIONS="''${CRUSH_SESSIONS:-0}"
          CRUSH_SESSIONS_OVER=0
          if [ "$CRUSH_SESSIONS" -gt ${toString crushSessionAlertThreshold} ] 2>/dev/null; then
            CRUSH_SESSIONS_OVER=1
          fi

          # === Unkillable D-state process census ===
          # 2026-09-04: a wedged amdxdna driver left 18 llama-server
          # processes in D-state INSIDE amdxdna_drm_open with a pending,
          # undeliverable SIGKILL — nothing userspace can kill them, and
          # every unit restart stranded another corpse. Any process stuck
          # in uninterruptible sleep for >1h is a driver/firmware wedge;
          # the only fix is a reboot. Fail-closed: the metric is emitted
          # ONLY when the /proc scan produced a value.
          # 2026-09-11: gawk treats a /proc/<pid>/stat that vanished between
          # glob expansion and open as a FATAL error ("cannot open file") —
          # END never runs, stdout is empty, and the metric silently
          # disappears for that cycle (the phantom-metric deploy block:
          # gate run saw absence, next collector run saw 0). cat absorbs the
          # vanished file (warning on stderr, suppressed) so awk always
          # reaches END and emission is deterministic.
          STUCK_DSTATE=$(
            cat /proc/[0-9]*/stat 2>/dev/null |
              awk -v now="$(awk '{print int($1)}' /proc/uptime)" '
                {
                  line = $0
                  sub(/^[^)]*\)[[:space:]]+/, "", line)
                  split(line, f, " ")
                  # f[1] = state (proc(5) field 3); f[20] = starttime
                  # (field 22, USER_HZ=100 ticks) after stripping "pid (comm) ".
                  if (f[1] == "D" && (now - f[20] / 100) >= 3600)
                    n++
                }
                END { print n + 0 }
              ' || true
          )
          STUCK_DSTATE="''${STUCK_DSTATE:-}"

          # === Top-N cgroup memory census ===
          # The 2026-08-22 freeze postmortem could not answer "who held the
          # ~30 GiB that kept zram pinned at 98.6% for 2h across 7 guard
          # trips" without kernel OOM-dump archaeology. This emits the top
          # cgroups by memory.current with anon/shmem/unevictable breakdown
          # (memory.stat) — the question becomes a dashboard glance.
          # All four values are read in ONE pass here (not re-read at
          # .prom-emit time) so the sample is internally consistent and can
          # land in the durability ring BEFORE the slow journal sections can
          # kill the run (10-03 class: a killed/starved run lost every census
          # sample because the .prom only publishes at the very end).
          CENSUS_ENTRIES=$(
            ${pkgs.findutils}/bin/find /sys/fs/cgroup -xdev -maxdepth 4 -name memory.current 2>/dev/null |
            while read -r f; do
              cg=$(dirname "$f")
              name="''${cg#/sys/fs/cgroup}"
              name="''${name#/}"
              [ -n "$name" ] || name=root
              cur=$(cat "$f" 2>/dev/null) || continue
              echo "$cur $name"
            done | sort -rn | head -8 || true
          )
          # Each census line MUST append its newline OUTSIDE the
          # $(printf …): command substitution strips ALL trailing newlines,
          # so a \n inside the format string never survives the +=. The
          # 2026-10-12 live failure (system_health.prom line 686:
          # "44361195520system_cgroup_mem_anon_bytes{…}" — value glued to
          # the next label) was exactly this: the whole census rendered as
          # ONE invalid line and node_exporter rejected the ENTIRE file,
          # blinding every system_* metric mid-freeze-28.
          CENSUS_SAMPLE=""
          while read -r cur name; do
            [ -n "$name" ] || continue
            label=$(echo "$name" | tr '/' '_')
            # Prometheus label-value escaping — \ " and newline are the only
            # escapable chars, and an UNESCAPED backslash makes the parser
            # reject the WHOLE file. systemd cgroup names carry raw \xNN
            # byte escapes (gitea-runner-evo\x2dx2.service), so every census
            # run with such a unit in the top-8 blinded every system_*
            # metric at node_exporter (2026-10-20 09:27 line-763 class,
            # 4th incident — incl. the brand-new system_local_dns_resolves).
            # Backslash FIRST so the pairs inserted below are not doubled.
            label=''${label//\\/\\\\}
            label=''${label//\"/\\\"}
            label=''${label//$'\n'/\\n}
            cgdir="/sys/fs/cgroup/$name"
            anon=$(awk '$1 == "anon" {print $2}' "$cgdir/memory.stat" 2>/dev/null) || anon=0
            shmem=$(awk '$1 == "shmem" {print $2}' "$cgdir/memory.stat" 2>/dev/null) || shmem=0
            unevict=$(awk '$1 == "unevictable" {print $2}' "$cgdir/memory.stat" 2>/dev/null) || unevict=0
            CENSUS_SAMPLE+="$(printf 'system_cgroup_mem_bytes{cgroup="%s"} %s' "$label" "''${cur:-0}")"$'\n'
            CENSUS_SAMPLE+="$(printf 'system_cgroup_mem_anon_bytes{cgroup="%s"} %s' "$label" "''${anon:-0}")"$'\n'
            CENSUS_SAMPLE+="$(printf 'system_cgroup_mem_shmem_bytes{cgroup="%s"} %s' "$label" "''${shmem:-0}")"$'\n'
            CENSUS_SAMPLE+="$(printf 'system_cgroup_mem_unevictable_bytes{cgroup="%s"} %s' "$label" "''${unevict:-0}")"$'\n'
          done <<<"$CENSUS_ENTRIES"
          # === Top-N process memory census (2026-11-14, freeze #54) ===
          # The cgroup census named session-115.scope (77.9G) but NOT the
          # process inside it — the leader died with the boot and the
          # journal keeps no session-leader line. Per-task RSS+swap (comm
          # ONLY: argv carries secrets, the 2026-10-22 monitor365
          # --jwt-secret class) rides the same CENSUS_SAMPLE so it lands in
          # the .prom AND the durability ring — the next freeze names the
          # hog from the dashboard. /proc/*/status values are kB; the
          # >1 MiB threshold keeps the list bounded to real hogs.
          PROC_CENSUS_ENTRIES=$(
            for s in /proc/[0-9]*/status; do
              awk '/^Name:/ {n=$2} /^Pid:/ {p=$2} /^VmRSS:/ {r=$2} /^VmSwap:/ {w=$2} END { if (r+w > 1024) printf "%d %d %s\n", (r+w)*1024, p, n }' "$s" 2>/dev/null
            # || true: head closes the pipe once 12 lines are found and
            # sort's flush fails exit-2 under pipefail+errexit (storm class).
            done | sort -rn | head -12 || true
          )
          # Herestring (NOT a pipe): the loop must mutate CENSUS_SAMPLE in
          # THIS shell — a pipe would run it in a subshell and lose it.
          while read -r pbytes ppid pcomm; do
            [ -n "$pcomm" ] || continue
            pcomm=''${pcomm//\\/\\\\}
            pcomm=''${pcomm//\"/\\\"}
            CENSUS_SAMPLE+="$(printf 'system_process_mem_bytes{pid="%s",comm="%s"} %s' "$ppid" "$pcomm" "$pbytes")"$'\n'
          done <<<"$PROC_CENSUS_ENTRIES"
          # Durability ring: local rotate-last-N fallback so per-cgroup
          # memory at OOM time survives a SigNoz-ingest outage AND a
          # timeout-killed run. Non-fatal on failure — the ring is forensic
          # extra, not an alerting surface; the .prom contract is unaffected.
          if [ -n "$CENSUS_SAMPLE" ]; then
            # CENSUS_SAMPLE already ends with \n (appended outside the
            # command substitutions above) — print WITHOUT adding one.
            printf '%s' "$CENSUS_SAMPLE" |
              "${censusRing}/bin/system-health-census-ring" "${textfileDir}/census-memory-ring.log" ${toString censusRingKeepBlocks} ||
              echo "system-health: WARN census durability ring write failed (non-fatal)" >&2
          fi

          # === CPU thermal (k10temp by NAME — hwmon indices are unstable) ===
          # Freezes #8/#9/#11/#12 rode sustained 98-99°C Tctl ceilings with
          # ZERO thermal alerting (monitoring.md 2026-10-02/03 rows):
          # node_exporter exposes the raw hwmon series, but nothing computes
          # the 0/1 ALERT verdict a Gatus body-pat can match (the
          # node_psi_*_alert house pattern). thermal-pstate-guard owns
          # MITIGATION; this is the observability leg.
          THERMAL_MS=""
          for h in /sys/class/hwmon/hwmon*; do
            if [ "$(cat "$h/name" 2>/dev/null)" = "k10temp" ]; then
              THERMAL_MS=$(cat "$h/temp1_input" 2>/dev/null) || THERMAL_MS=""
              if [ -n "$THERMAL_MS" ]; then break; fi
            fi
          done
          case "$THERMAL_MS" in
            "" | *[!0-9]*) THERMAL_MS="" ;;
          esac
          THERMAL_ALERT=0
          if [ -n "$THERMAL_MS" ] && [ "$THERMAL_MS" -ge ${toString cfg.thermalAlertMilliCelsius} ]; then
            THERMAL_ALERT=1
          fi

          # === LAN NIC presence (bus-level disappearance) ===
          # 2026-08-22: after a hard crash the RTL8125 NIC was absent from
          # PCI enumeration entirely; r8125 had nothing to probe and the
          # static-IP stack (networking.interfaces.eno1) never ran — no IP,
          # SSH dead. Emitted only when lanInterface is set (empty string =
          # disabled); the matching Gatus check is gated on the SAME
          # condition — otherwise a NIC-less host would emit a permanent 1
          # (phantom green).
          LAN_IF="${cfg.lanInterface}"
          LAN_NIC_PRESENT=1
          if [ -n "$LAN_IF" ] && [ ! -e "/sys/class/net/$LAN_IF" ]; then
            LAN_NIC_PRESENT=0
          fi

          # === DAS USB link presence (single-link topology root cause) ===
          # ALL four external disks (2x pool Toshiba, 2x SanDisk incl.
          # buildcache) share ONE USB link. When it drops without a
          # reconnect (2026-08-22 00:59), buildcache + pool + SSDs vanish
          # simultaneously and only consequence alerts fire. This metric
          # alerts on the CAUSE. Emitted only when dasUsbPath is set (empty
          # string = disabled); the matching Gatus check is gated identically.
          DAS_USB_PATH="${cfg.dasUsbPath}"
          DAS_LINK_PRESENT=1
          if [ -n "$DAS_USB_PATH" ] && [ ! -e "/sys/bus/usb/devices/$DAS_USB_PATH" ]; then
            DAS_LINK_PRESENT=0
          fi

          # === running-system profile anchor (manual-activation detector) ===
          # Activations outside `nix run .#deploy` (switch-to-configuration
          # by hand — the banned pattern from the 2026-08-18 google-sync
          # incident; recurred 2026-08-22 when the ClickHouse XFS migration
          # was activated with no numbered profile) leave /run/current-system
          # pointing at a store path no system-N-link references: the next
          # reboot silently reverts to the last REAL generation and nothing
          # warns. 1 = anchored to a profile, 0 = revert-on-reboot risk.
          # Emitted unconditionally (fail-closed).
          SYSTEM_PROFILED=0
          RUN_SYS=$(readlink -f /run/current-system 2>/dev/null) || RUN_SYS=""
          if [ -n "$RUN_SYS" ] && readlink -f /nix/var/nix/profiles/system-*-link 2>/dev/null | grep -qxF "$RUN_SYS"; then
            SYSTEM_PROFILED=1
          fi

          # === booted system vs the generation the boot should have picked ===
          # The crash3 stale-boot class (a rollback generation ran for days)
          # and the 2026-09-07 stuck-boot class: the machine BOOTED a
          # generation older than the newest numbered profile that already
          # existed at boot time (stale bootloader default, rollback boot).
          # The reference is deliberately NOT the newest profile overall:
          # every `nix run .#deploy` installs a newer generation live, so the
          # old "booted == newest overall" form went red ~15 min after EVERY
          # deploy and stayed red until the next reboot (2026-11-24 21:53:
          # booted gen-1027, gen-1028 deployed 21:42): a page on normal
          # operation. A generation switched to after the boot is the running
          # system, not a stale boot. 1 = the booted toplevel IS the newest
          # generation that predates the boot; 0 = it is older, or nothing is
          # resolvable (fail-closed). Emitted unconditionally.
          newest_profile_at_boot() {
            # Prints the store path of the newest numbered profile generation
            # whose link predates the boot epoch. Falls back to the newest
            # generation overall when the boot epoch is unknown or no
            # generation predates the boot (legacy, fail-closed reading).
            # $1 = nix profile dir, $2 = boot epoch (seconds; may be empty)
            local profile_dir="$1" boot_epoch="$2"
            local newest pre_boot
            newest=$(readlink -f "$profile_dir/system" 2>/dev/null) || newest=""
            if [ -z "$newest" ] || [ -z "$boot_epoch" ]; then
              printf '%s\n' "$newest"
              return 0
            fi
            pre_boot=$(stat -c '%Y %n' "$profile_dir"/system-*-link 2>/dev/null | awk -v boot="$boot_epoch" '
              {
                link = substr($0, index($0, " ") + 1)
                if (link !~ /system-[0-9]+-link$/) next
                if ($1 + 0 > boot + 0) next
                number = link
                sub(/^.*system-/, "", number)
                sub(/-link$/, "", number)
                if (number + 0 > best) { best = number + 0; winner = link }
              }
              END { if (best > 0) print winner }
            ') || pre_boot=""
            if [ -z "$pre_boot" ]; then
              printf '%s\n' "$newest"
            else
              readlink -f "$pre_boot" 2>/dev/null || true
            fi
          }

          booted_is_expected_generation() {
            # Prints 1 when the booted toplevel is the generation
            # newest_profile_at_boot selects, else 0.
            # $1 = booted-system symlink, $2 = nix profile dir, $3 = /proc/stat
            local booted_sys boot_epoch expected_sys
            booted_sys=$(readlink -f "$1" 2>/dev/null) || booted_sys=""
            boot_epoch=$(awk '/^btime /{print $2; exit}' "$3" 2>/dev/null) || boot_epoch=""
            expected_sys=$(newest_profile_at_boot "$2" "$boot_epoch") || expected_sys=""
            if [ -n "$booted_sys" ] && [ -n "$expected_sys" ] && [ "$booted_sys" = "$expected_sys" ]; then
              echo 1
            else
              echo 0
            fi
          }

          BOOTED_NEWEST=$(booted_is_expected_generation /run/booted-system /nix/var/nix/profiles /proc/stat) || BOOTED_NEWEST=0

          # === memory-emergency-guard collector freshness (2026-09-15) ===
          # node_exporter serves a textfile's LAST content forever, so the
          # guard's own presence metrics stay green after guard death — the
          # exact phantom-green class this module exists to prevent. Derive
          # the freshness composite from the guard .prom's MTIME: the guard
          # rewrites it every 30 s tick, so a frozen mtime = dead guard.
          # Threshold must match sev1-escalation.staleGuardSeconds (300).
          GUARD_FRESH=0
          GUARD_PROM="${textfileDir}/memory-emergency-guard.prom"
          if [ -f "$GUARD_PROM" ]; then
            guard_age=$(( $(date +%s) - $(stat -c %Y "$GUARD_PROM" 2>/dev/null || echo 0) ))
            if [ "$guard_age" -ge 0 ] && [ "$guard_age" -le 300 ]; then
              GUARD_FRESH=1
            fi
          fi

          # === niri-health-metrics collector freshness (2026-08-24 SDDM
          # hard-down false-negative fix) === Same phantom-green class as the
          # guard above: node_exporter serves niri.prom's LAST content
          # forever, so every "Niri *" Gatus pat stays green after the
          # collector dies and the compositor goes unobserved (the incident's
          # "niri liveness GREEN while hard-down" endpoint class). Same mtime
          # composite: the collector rewrites niri.prom every 30 s tick;
          # 300 s = the same 10-missed-ticks budget as the guard.
          NIRI_FRESH=0
          NIRI_PROM="${textfileDir}/niri.prom"
          if [ -f "$NIRI_PROM" ]; then
            niri_age=$(( $(date +%s) - $(stat -c %Y "$NIRI_PROM" 2>/dev/null || echo 0) ))
            if [ "$niri_age" -ge 0 ] && [ "$niri_age" -le 300 ]; then
              NIRI_FRESH=1
            fi
          fi

          # === thermal-pstate-guard collector freshness (2026-10-19, freeze
          # #29 census gap) === Same phantom-green class as the two above:
          # the guard's .prom freezes on guard death and node_exporter serves
          # the last content forever, so the deep-throttle presence pats stay
          # green while the guard is DEAD — freeze #29's terminal storm
          # starved the guard SILENT for 3h20m (zero ticks 22:57:23 → cut)
          # and the death-window thermal census is empty BECAUSE of it, while
          # the memory guard's equivalent freeze DID alarm (307s sev1 at
          # 23:14). Same mtime composite: the guard rewrites its .prom every
          # 30 s tick; 300 s = the same 10-missed-ticks budget.
          THERMAL_GUARD_FRESH=0
          THERMAL_GUARD_PROM="${textfileDir}/thermal-pstate-guard.prom"
          if [ -f "$THERMAL_GUARD_PROM" ]; then
            thermal_guard_age=$(( $(date +%s) - $(stat -c %Y "$THERMAL_GUARD_PROM" 2>/dev/null || echo 0) ))
            if [ "$thermal_guard_age" -ge 0 ] && [ "$thermal_guard_age" -le 300 ]; then
              THERMAL_GUARD_FRESH=1
            fi
          fi

          # === psi-metrics collector freshness (2026-11-13, the missing-PSI
          # phantom-calm class) === psi.prom rewrites every 15s tick; a dead
          # timer/collector freezes it and node_exporter serves the last
          # values forever — the derived gauges (alert/warning/phantom) read
          # calm while NOTHING is measuring pressure. Same mtime composite
          # budget as the three collectors above (300s = 20 missed ticks).
          PSI_FRESH=0
          PSI_PROM="${textfileDir}/psi.prom"
          if [ -f "$PSI_PROM" ]; then
            psi_age=$(( $(date +%s) - $(stat -c %Y "$PSI_PROM" 2>/dev/null || echo 0) ))
            if [ "$psi_age" -ge 0 ] && [ "$psi_age" -le 300 ]; then
              PSI_FRESH=1
            fi
          fi

          # === sev1-escalation bridge freshness (2026-12-08, the
          # phantom-green bridge class) === Same phantom-green class as the
          # four composites above: sev1-bridge.service rewrites
          # sev1-bridge.prom on every run (one run every 10 s) and
          # node_exporter serves a textfile's LAST content forever, so the
          # "SEV1 Escalation Bridge" check's presence condition (the
          # sev1_bridge_runs_total line) cannot see a dead bridge: from
          # 2026-11-07 to 2026-12-07 the deployed script crashed on
          # every run whenever the guard prom file was absent (it never
          # fired on this host), and a VM run found it, not an alert.
          # Budget 180 s = 18 missed 10 s runs (3 min).
          SEV1_BRIDGE_FRESH=0
          SEV1_BRIDGE_PROM="${textfileDir}/sev1-bridge.prom"
          if [ -f "$SEV1_BRIDGE_PROM" ]; then
            sev1_bridge_age=$(( $(date +%s) - $(stat -c %Y "$SEV1_BRIDGE_PROM" 2>/dev/null || echo 0) ))
            if [ "$sev1_bridge_age" -ge 0 ] && [ "$sev1_bridge_age" -le 180 ]; then
              SEV1_BRIDGE_FRESH=1
            fi
          fi

          # === systemd-oomd kills tracking ===
          # systemd-oomd kills (nix-daemon, Twenty worker) went completely
          # undetected. This counts kill events from the journal in the
          # trailing 24h and tracks the delta since last collection to catch
          # new kills.
          #
          # BOTH bounds are load-bearing (2026-08-31 live incident): the
          # original unbounded scan (no --since) walked the ENTIRE 7.2G
          # journal under this unit's 128M MemoryMax — page cache charged to
          # the cgroup thrashed in reclaim and a single run took 11-28 MIN
          # against a 2min timer interval. The textfile was stale most of
          # the time and sev1 paged "system_health metrics missing/stale"
          # on the desktop all afternoon. A 24h window measures ~10s;
          # `timeout 60` is the hard ceiling so a degraded journal walk can
          # never wedge the collector again.
          #
          # Exit-code semantics matter: journalctl exits 1 when NO entries
          # match the filter (verified live) — that is a VALID empty count,
          # NOT a scrape failure; only >=2 (or timeout 124) fail CLOSED via
          # system_oomd_kills_scrape_errors=1 (Gatus asserts it 0) while
          # totals are held at last-known: no phantom delta, no phantom
          # reset.
          collect_oomd=${lib.boolToString cfg.collectOomdKills}
          OOMD_KILLS_TOTAL=0
          OOMD_KILLS_RECENT=0
          OOMD_ALERT=0
          OOMD_SCRAPE_ERRORS=0
          if [ "$collect_oomd" = "true" ]; then
            prev_oomd=0
            if [ -f "$OOMD_STATE" ]; then
              prev_oomd=$(cat "$OOMD_STATE" 2>/dev/null) || prev_oomd=0
            fi
            prev_oomd="''${prev_oomd:-0}"
            # numeric guard (2026-12-10): a corrupt state line must not
            # break the alert comparison below nor silently suppress the
            # alert; a non-numeric value reads as 0.
            echo "$prev_oomd" | grep -qE '^[0-9]+$' || prev_oomd=0
            OOMD_KILLS_TOTAL=$prev_oomd
            OOMD_WALK_LAUNCHED=1
            walk_journal "$WALK_DIR/oomd" systemd-oomd "-24h" "Marked.*for killing" 60 &
            # The LAST launcher: wait for ALL parallel walks here (forgejo,
            # pma ×2, pocket-id, oomd) — they ran concurrently with the
            # sections in between, so the wall-clock cost is the longest
            # single budget, not the sum (the 2026-09-03 ≈500s worst case
            # against the 180s ceiling is closed).
            wait || true

            # ── Consume the parallel walks ─────────────────────────────
            # Each file holds "<status> <count>". journalctl exit 1 = no
            # matches = VALID empty count; >=2 / 124 fails VISIBLE via
            # scrape_errors.
            if [ "''${OOMD_WALK_LAUNCHED:-0}" = 1 ]; then
              oomd_status=0
              oomd_out=0
              read -r oomd_status oomd_out < "$WALK_DIR/oomd" 2>/dev/null || { oomd_status=2; oomd_out=0; }
              if [ "''${oomd_status:-2}" -le 1 ]; then
                OOMD_KILLS_TOTAL="''${oomd_out:-0}"
                OOMD_STATE_TMP="$(mktemp "''${OOMD_STATE}.XXXXXX")"
                echo "$OOMD_KILLS_TOTAL" > "$OOMD_STATE_TMP"
                mv "$OOMD_STATE_TMP" "$OOMD_STATE"
              else
                OOMD_SCRAPE_ERRORS=1
              fi
              if [ "$OOMD_KILLS_TOTAL" -gt "$prev_oomd" ] 2>/dev/null; then
                OOMD_KILLS_RECENT=$((OOMD_KILLS_TOTAL - prev_oomd))
                OOMD_ALERT=1
              fi
            fi

            if [ "''${FORGEJO_WALK_LAUNCHED:-0}" = 1 ]; then
              forgejo_scan_status=2
              FORGEJO_MIRROR_ERRORS_30M=""
              read -r forgejo_scan_status FORGEJO_MIRROR_ERRORS_30M < "$WALK_DIR/forgejo" 2>/dev/null || { forgejo_scan_status=2; FORGEJO_MIRROR_ERRORS_30M=""; }
              if [ "''${forgejo_scan_status:-2}" -le 1 ]; then
                FORGEJO_MIRROR_ERRORS_30M="''${FORGEJO_MIRROR_ERRORS_30M:-0}"
                FORGEJO_MIRROR_ERRORING=0
                if [ "$FORGEJO_MIRROR_ERRORS_30M" -ge ${toString forgejoMirrorErrorThreshold} ] 2>/dev/null; then
                  FORGEJO_MIRROR_ERRORING=1
                fi
              else
                echo "system-health: forgejo mirror journal scan failed (status ''${forgejo_scan_status:-?})" >&2
                FORGEJO_MIRROR_ERRORS_30M=""
                FORGEJO_MIRROR_SCRAPE_ERRORS=1
              fi
            fi

            if [ "''${FORGEJO_AUTH_WALK_LAUNCHED:-0}" = 1 ]; then
              forgejo_auth_status=2
              read -r forgejo_auth_status FORGEJO_AUTH_FAILURES_24H < "$WALK_DIR/forgejo-auth" 2>/dev/null || { forgejo_auth_status=2; FORGEJO_AUTH_FAILURES_24H=""; }
              if [ "''${forgejo_auth_status:-2}" -le 1 ]; then
                FORGEJO_AUTH_FAILURES_24H="''${FORGEJO_AUTH_FAILURES_24H:-0}"
              else
                echo "system-health: forgejo auth journal scan failed (status ''${forgejo_auth_status:-?})" >&2
                FORGEJO_AUTH_FAILURES_24H=""
                FORGEJO_MIRROR_SCRAPE_ERRORS=1
              fi
            fi

            if [ "''${PMA_WALKS_LAUNCHED:-0}" = 1 ]; then
              pma_fail_status=2
              pma_fb_status=2
              pma_commits_status=2
              pma_to_status=2
              PMA_COMMIT_FAILURES_1H=""
              PMA_HEURISTIC_FALLBACKS_24H=""
              PMA_COMMITS_24H=""
              PMA_GENERATE_TIMEOUTS_24H=""
              read -r pma_fail_status PMA_COMMIT_FAILURES_1H < "$WALK_DIR/pma-fail" 2>/dev/null || { pma_fail_status=2; PMA_COMMIT_FAILURES_1H=""; }
              read -r pma_fb_status PMA_HEURISTIC_FALLBACKS_24H < "$WALK_DIR/pma-fb" 2>/dev/null || { pma_fb_status=2; PMA_HEURISTIC_FALLBACKS_24H=""; }
              read -r pma_commits_status PMA_COMMITS_24H < "$WALK_DIR/pma-commits" 2>/dev/null || { pma_commits_status=2; PMA_COMMITS_24H=""; }
              read -r pma_to_status PMA_GENERATE_TIMEOUTS_24H < "$WALK_DIR/pma-timeouts" 2>/dev/null || { pma_to_status=2; PMA_GENERATE_TIMEOUTS_24H=""; }
              if [ "''${pma_fail_status:-2}" -le 1 ] && [ "''${pma_fb_status:-2}" -le 1 ] && [ "''${pma_commits_status:-2}" -le 1 ] && [ "''${pma_to_status:-2}" -le 1 ]; then
                PMA_COMMIT_FAILURES_1H="''${PMA_COMMIT_FAILURES_1H:-0}"
                PMA_HEURISTIC_FALLBACKS_24H="''${PMA_HEURISTIC_FALLBACKS_24H:-0}"
                PMA_COMMITS_24H="''${PMA_COMMITS_24H:-0}"
                PMA_GENERATE_TIMEOUTS_24H="''${PMA_GENERATE_TIMEOUTS_24H:-0}"
                PMA_COMMIT_FAILURES_OVER=0
                [ "$PMA_COMMIT_FAILURES_1H" -ge ${toString pmaCommitFailureThreshold} ] 2>/dev/null && PMA_COMMIT_FAILURES_OVER=1
                PMA_HEURISTIC_FALLBACKS_OVER=0
                [ "$PMA_HEURISTIC_FALLBACKS_24H" -ge ${toString pmaHeuristicFallbackThreshold} ] 2>/dev/null && PMA_HEURISTIC_FALLBACKS_OVER=1
                # Volume-independent degraded-direction signal: once a small
                # sample exists, a >=90% heuristic share means the LLM path
                # is dead even on a quiet week (2/2 fallbacks = 100% dead but
                # 2 < 20 never trips the count threshold). Below the sample
                # floor the ratio stays 0 — too few commits to judge.
                PMA_COMMIT_RATIO_OVER=0
                PMA_COMMIT_RATIO_PCT=""
                if [ "$PMA_COMMITS_24H" -ge ${toString pmaCommitRatioMinCommits} ] 2>/dev/null; then
                  PMA_COMMIT_RATIO_PCT=$(( PMA_HEURISTIC_FALLBACKS_24H * 100 / PMA_COMMITS_24H ))
                  [ "$PMA_COMMIT_RATIO_PCT" -ge ${toString pmaCommitRatioPercentThreshold} ] 2>/dev/null && PMA_COMMIT_RATIO_OVER=1
                fi
              else
                echo "system-health: pma commit journal scan failed (fail=''${pma_fail_status:-?} fallback=''${pma_fb_status:-?} commits=''${pma_commits_status:-?} timeouts=''${pma_to_status:-?})" >&2
                PMA_COMMIT_FAILURES_1H=""
                PMA_HEURISTIC_FALLBACKS_24H=""
                PMA_COMMITS_24H=""
                PMA_GENERATE_TIMEOUTS_24H=""
                PMA_COMMIT_SCRAPE_ERRORS=1
              fi
            fi

            # flm composite consume (unconditional walk, 2026-10-24): the
            # pair needs BOTH sides valid; with PMA collection off or its
            # scan failed, PMA_GENERATE_TIMEOUTS_24H is empty/unset and the
            # pair degrades to a standing 0 — the flm coredump count itself
            # stays live telemetry either way. Walk failure keeps the metric
            # absent (fail-closed via the Gatus anchored patterns).
            if [ "''${FLM_WALKS_LAUNCHED:-0}" = 1 ]; then
              flm_core_status=2
              read -r flm_core_status FLM_COREDUMPS_24H < "$WALK_DIR/flm-coredumps" 2>/dev/null || { flm_core_status=2; FLM_COREDUMPS_24H=""; }
              if [ "''${flm_core_status:-2}" -le 1 ]; then
                FLM_COREDUMPS_24H="''${FLM_COREDUMPS_24H:-0}"
                FLM_CRASH_TRIGGER_PAIR=0
                if [ "''${PMA_GENERATE_TIMEOUTS_24H:-}" -gt 0 ] 2>/dev/null && [ "$FLM_COREDUMPS_24H" -gt 0 ] 2>/dev/null; then
                  FLM_CRASH_TRIGGER_PAIR=1
                fi
              else
                # 2026-11-17 empty-value class, live in the 15:10 death
                # window: on a timed-out walk (status 124) the read above
                # still yields count "0" — non-empty — while
                # FLM_CRASH_TRIGGER_PAIR stayed UNSET, so the emission
                # gate (-n COREDUMPS) emitted
                # `system_flm_crash_trigger_pair_24h ` with NO value and
                # node_exporter rejected the ENTIRE textfile. Clear BOTH
                # (and flag the aggregate): absence is the documented
                # fail-closed shape for the anchored gatus pats, and a
                # timed-out walk must not report a phantom `coredumps 0`
                # green either.
                echo "system-health: flm coredump journal scan failed (status ''${flm_core_status:-?})" >&2
                FLM_COREDUMPS_24H=""
                FLM_CRASH_TRIGGER_PAIR=""
                FLM_SCAN_ERRORS=1
              fi
            fi

            if [ "''${POCKET_ID_WALK_LAUNCHED:-0}" = 1 ]; then
              pocket_id_scan_status=2
              POCKET_ID_BUSY_EVENTS_24H=""
              read -r pocket_id_scan_status POCKET_ID_BUSY_EVENTS_24H < "$WALK_DIR/pocket-id" 2>/dev/null || { pocket_id_scan_status=2; POCKET_ID_BUSY_EVENTS_24H=""; }
              if [ "''${pocket_id_scan_status:-2}" -le 1 ]; then
                POCKET_ID_BUSY_EVENTS_24H="''${POCKET_ID_BUSY_EVENTS_24H:-0}"
                POCKET_ID_BUSY_OVER=0
                [ "$POCKET_ID_BUSY_EVENTS_24H" -ge ${toString pocketIdBusyEventThreshold} ] 2>/dev/null && POCKET_ID_BUSY_OVER=1
              else
                echo "system-health: pocket-id busy journal scan failed (status ''${pocket_id_scan_status:-?})" >&2
                POCKET_ID_BUSY_EVENTS_24H=""
                POCKET_ID_BUSY_SCRAPE_ERRORS=1
              fi
            fi

            if [ "''${PAPDASHBOARD_WALKS_LAUNCHED:-0}" = 1 ]; then
              pap_ok_status=2
              pap_total_status=2
              pap_last_status=2
              pap_reach_status=1
              read -r pap_ok_status PAPDASHBOARD_INGEST_OK_1H < "$WALK_DIR/pap-ok" 2>/dev/null || { pap_ok_status=2; PAPDASHBOARD_INGEST_OK_1H=""; }
              read -r pap_total_status PAPDASHBOARD_INGEST_TOTAL_1H < "$WALK_DIR/pap-total" 2>/dev/null || { pap_total_status=2; PAPDASHBOARD_INGEST_TOTAL_1H=""; }
              read -r pap_last_status PAPDASHBOARD_INGEST_LAST_OK < "$WALK_DIR/pap-last" 2>/dev/null || { pap_last_status=2; PAPDASHBOARD_INGEST_LAST_OK=""; }
              read -r pap_reach_status < "$WALK_DIR/pap-reachable" 2>/dev/null || pap_reach_status=1
              if [ "''${pap_ok_status:-2}" -le 1 ] && [ "''${pap_total_status:-2}" -le 1 ] && [ "''${pap_last_status:-2}" -le 1 ]; then
                PAPDASHBOARD_INGEST_OK_1H="''${PAPDASHBOARD_INGEST_OK_1H:-0}"
                PAPDASHBOARD_INGEST_TOTAL_1H="''${PAPDASHBOARD_INGEST_TOTAL_1H:-0}"
                PAPDASHBOARD_INGEST_LAST_OK="''${PAPDASHBOARD_INGEST_LAST_OK:-0}"
                PAPDASHBOARD_INGEST_REACHABLE=$(( 1 - ''${pap_reach_status:-1} ))
              else
                echo "system-health: papdashboard ingest journal scan failed (status ok=''${pap_ok_status:-?} total=''${pap_total_status:-?} last=''${pap_last_status:-?})" >&2
                PAPDASHBOARD_INGEST_OK_1H=""
                PAPDASHBOARD_INGEST_TOTAL_1H=""
                PAPDASHBOARD_INGEST_LAST_OK=""
                PAPDASHBOARD_INGEST_SCRAPE_ERRORS=1
                PAPDASHBOARD_INGEST_REACHABLE=""
              fi
            fi

            # memcg OOM consume (parallel raw capture from the launch block):
            # status <=1 (incl. exit-1-no-match) is a valid scan; >=2/timeout
            # fails visible. The per-memcg breakdown is emitted at emission
            # time straight from the raw file (label escaping must match the
            # census \xNN class — kernel cgroup paths carry systemd's byte
            # escapes, e.g. gitea-runner-evo\x2dx2.service).
            # A COMPLETED scan is persisted as the last good capture; a
            # TIMED-OUT one (124) replays it while it is younger than
            # MEMCG_OOM_MAX_STALE. Every other failure fails as before.
            if [ "''${MEMCG_OOM_WALK_LAUNCHED:-0}" = 1 ]; then
              memcg_oom_status=2
              read -r memcg_oom_status < "$MEMCG_OOM_STATUS_FILE" 2>/dev/null || memcg_oom_status=2
              if [ "''${memcg_oom_status:-2}" -le 1 ] && [ -f "$MEMCG_OOM_RAW" ]; then
                MEMCG_OOM_TOTAL=$(grep -c . "$MEMCG_OOM_RAW" 2>/dev/null) || MEMCG_OOM_TOTAL=0
                memcg_oom_remember "$MEMCG_OOM_STATE" "$MEMCG_OOM_RAW"
              else
                echo "system-health: memcg oom journal scan failed (status ''${memcg_oom_status:-?})" >&2
                MEMCG_OOM_TOTAL=""
                MEMCG_OOM_SCRAPE_ERRORS=1
                memcg_oom_replay "''${memcg_oom_status:-}" "$MEMCG_OOM_STATE" "$MEMCG_OOM_RAW"
              fi
            fi
          fi

          # Unconditional (the probe is not option-gated) and after the oomd
          # block on purpose: journal_consume waits for its own pid.
          journal_consume

          {
            echo "# HELP system_service_active 1 if systemd service is active, 0 otherwise"
            echo "# TYPE system_service_active gauge"

            echo "# HELP system_service_state_failed 1 if systemd unit is in failed state, 0 otherwise (inactive ≠ failed)"
            echo "# TYPE system_service_state_failed gauge"

            echo "# HELP system_service_nrestarts Number of times the service has restarted since boot"
            echo "# TYPE system_service_nrestarts gauge"

            echo "# HELP system_service_start_limit_hit 1 if service hit systemd start rate limit, 0 otherwise"
            echo "# TYPE system_service_start_limit_hit gauge"

            ${lib.concatMapStrings (svc: ''
              emit_service "${svc}"
            '') allMonitoredServices}

            echo "# HELP system_service_cpu_percent Average CPU percentage since last collection interval"
            echo "# TYPE system_service_cpu_percent gauge"

            echo "# HELP system_service_cpu_over_threshold 1 if service CPU exceeds ${toString cpuAlertThreshold}% average, 0 otherwise"
            echo "# TYPE system_service_cpu_over_threshold gauge"

            ANY_CPU_OVER=0
            ${lib.concatMapStrings (svc: ''
              svc="${svc}"
              cur_nsec="''${prev_cpu_nsec[$svc]:-0}"
              # Re-read current value from state we just wrote
              cur_nsec=$(grep "^$svc " "$CPU_STATE" 2>/dev/null | awk '{print $2}') || cur_nsec=0
              cur_nsec="''${cur_nsec:-0}"
              prev_nsec="''${prev_cpu_nsec[$svc]:-0}"
              prev_ts="''${prev_cpu_ts[$svc]:-0}"
              cpu_pct="0"
              cpu_over="0"
              if [ "$prev_ts" -gt 0 ] 2>/dev/null; then
                elapsed=$((NOW_EPOCH - prev_ts))
                if [ "$elapsed" -gt 0 ] && [ "$cur_nsec" -ge "$prev_nsec" ] 2>/dev/null; then
                  cpu_delta=$((cur_nsec - prev_nsec))
                  cpu_pct=$(awk "BEGIN { printf \"%.1f\", ($cpu_delta / ($elapsed * 1000000000.0)) * 100 }")
                  if awk "BEGIN { exit !($cpu_pct > ${toString cpuAlertThreshold}) }"; then
                    cpu_over="1"
                    ANY_CPU_OVER=1
                  fi
                fi
              fi
              echo "system_service_cpu_percent{service=\"$svc\"} ''${cpu_pct}"
              echo "system_service_cpu_over_threshold{service=\"$svc\"} ''${cpu_over}"
            '') allMonitoredServices}

            echo "# HELP system_any_service_cpu_over_threshold 1 if ANY monitored service exceeds ${toString cpuAlertThreshold}% CPU average, 0 otherwise"
            echo "# TYPE system_any_service_cpu_over_threshold gauge"
            echo "system_any_service_cpu_over_threshold ''${ANY_CPU_OVER}"

            echo "# HELP system_service_memory_bytes Cgroup memory.current for monitored services"
            echo "# TYPE system_service_memory_bytes gauge"

            echo "# HELP system_service_memory_threshold_bytes Per-service alert threshold: 90% of the unit's MemoryMax (fallback: ${toString serviceMemoryThresholdFallback} bytes when unlimited)"
            echo "# TYPE system_service_memory_threshold_bytes gauge"

            echo "# HELP system_service_memory_over_threshold 1 if service cgroup memory exceeds 90% of its MemoryMax, 0 otherwise"
            echo "# TYPE system_service_memory_over_threshold gauge"

            ${lib.concatMapStrings (svc: ''
              svc="${svc}"
              mem_bytes=$(systemctl_value "$svc" -p MemoryCurrent)
              mem_bytes="''${mem_bytes:-0}"
              mem_max=$(systemctl show "$svc" -p MemoryMax --value 2>/dev/null || echo "")
              mem_threshold=${toString serviceMemoryThresholdFallback}
              if [ -n "$mem_max" ] && [ "$mem_max" != "infinity" ] && [ "$mem_max" -gt 0 ] 2>/dev/null; then
                mem_threshold=$((mem_max * 90 / 100))
              fi
              echo "system_service_memory_bytes{service=\"$svc\"} ''${mem_bytes}"
              echo "system_service_memory_threshold_bytes{service=\"$svc\"} ''${mem_threshold}"
              mem_over=0
              if [ "$mem_bytes" -gt "$mem_threshold" ] 2>/dev/null; then
                mem_over=1
              fi
              echo "system_service_memory_over_threshold{service=\"$svc\"} ''${mem_over}"
            '') allMonitoredServices}

            echo "# HELP system_service_memory_events_max Cgroup memory.events max counter (times service hit MemoryMax)"
            echo "# TYPE system_service_memory_events_max gauge"

            echo "# HELP system_service_memory_events_high 1 if service memory.events max exceeds ${toString memoryEventsMaxThreshold}, 0 otherwise"
            echo "# TYPE system_service_memory_events_high gauge"

            echo "# HELP system_service_memory_events_throttle_high Cgroup memory.events high counter (kernel reclaim passes under MemoryHigh) — the chronic-throttler observability leg: §17 only sweeps at deploy time, so a between-deploy thrasher (mr-sync-dashboard 149k class, 2026-10-10) is invisible without this"
            echo "# TYPE system_service_memory_events_throttle_high gauge"

            echo "# HELP system_service_memory_throttle_designed 1 if the unit is throttle-only BY DESIGN (MemoryHigh set, no MemoryMax — e.g. btrbk class: the watermark firing IS the intended behavior), 0 otherwise. The SigNoz throttle rule excludes designed units via this flag"
            echo "# TYPE system_service_memory_throttle_designed gauge"

            any_events_high=0
            ${lib.concatMapStrings (svc: ''
              svc="${svc}"
              events_file="/sys/fs/cgroup/system.slice/''${svc}.service/memory.events"
              max_events=0
              high_events=0
              throttle_designed=0
              if [ -f "$events_file" ]; then
                max_events=$(awk '/^max / {print $2}' "$events_file" 2>/dev/null) || max_events=0
                high_events=$(awk '/^high / {print $2}' "$events_file" 2>/dev/null) || high_events=0
              fi
              max_events="''${max_events:-0}"
              high_events="''${high_events:-0}"
              echo "system_service_memory_events_max{service=\"$svc\"} ''${max_events}"
              events_high=0
              if [ "$max_events" -gt ${toString memoryEventsMaxThreshold} ] 2>/dev/null; then
                events_high=1
              fi
              echo "system_service_memory_events_high{service=\"$svc\"} ''${events_high}"
              if [ "$events_high" = "1" ]; then any_events_high=1; fi
              # cgroupfs reads (cheap, no systemctl forks): "max" = unset.
              # Designed throttle-only = MemoryHigh present, MemoryMax absent.
              cg_dir="/sys/fs/cgroup/system.slice/''${svc}.service"
              cg_max="$(cat "''${cg_dir}/memory.max" 2>/dev/null || echo max)"
              cg_high="$(cat "''${cg_dir}/memory.high" 2>/dev/null || echo max)"
              if [ "''${cg_max:-max}" = "max" ] && [ "''${cg_high:-max}" != "max" ]; then
                throttle_designed=1
              fi
              echo "system_service_memory_events_throttle_high{service=\"$svc\"} ''${high_events}"
              echo "system_service_memory_throttle_designed{service=\"$svc\"} ''${throttle_designed}"
            '') allMonitoredServices}

            echo "# HELP system_memory_events_any_high 1 if ANY monitored service exceeds the memory.events max threshold, 0 otherwise"
            echo "# TYPE system_memory_events_any_high gauge"
            echo "system_memory_events_any_high ''${any_events_high}"

            echo "# HELP system_user_slice_memory_bytes Memory usage of user-1000.slice in bytes"
            echo "# TYPE system_user_slice_memory_bytes gauge"
            echo "system_user_slice_memory_bytes ''${SLICE_MEM}"

            echo "# HELP system_user_slice_memory_over_threshold 1 if user-1000.slice exceeds ${toString userSliceAlertGiB}G (90% of slice MemoryHigh), 0 otherwise"
            echo "# TYPE system_user_slice_memory_over_threshold gauge"
            echo "system_user_slice_memory_over_threshold ''${SLICE_OVER}"

            echo "# HELP system_gpu_active_over_threshold 1 if GPUActive exceeds 60G, 0 otherwise"
            echo "# TYPE system_gpu_active_over_threshold gauge"
            echo "system_gpu_active_over_threshold ''${GPU_OVER}"

            echo "# HELP system_gpu_active_kb GPUActive memory from /proc/meminfo in kB"
            echo "# TYPE system_gpu_active_kb gauge"
            echo "system_gpu_active_kb ''${GPU_ACTIVE_KB}"

            echo "# HELP system_monitor365_duckdb_bytes Size of monitor365 DuckDB database in bytes"
            echo "# TYPE system_monitor365_duckdb_bytes gauge"
            echo "system_monitor365_duckdb_bytes ''${DUCKDB_SIZE}"

            echo "# HELP system_monitor365_buffer_pressure 1 if the server cgroup shows real memory pressure (>=90% of memory.max or any OOM kill this boot), 0 otherwise"
            echo "# TYPE system_monitor365_buffer_pressure gauge"
            echo "system_monitor365_buffer_pressure ''${BUFFER_PRESSURE}"

            echo "# HELP system_signoz_alert_rules_total Number of SigNoz alert rules provisioned"
            echo "# TYPE system_signoz_alert_rules_total gauge"
            echo "system_signoz_alert_rules_total ''${RULE_COUNT}"

            echo "# HELP system_signoz_alert_rules_healthy 1 if SigNoz has >15 alert rules, 0 otherwise"
            echo "# TYPE system_signoz_alert_rules_healthy gauge"
            echo "system_signoz_alert_rules_healthy ''${RULES_HEALTHY}"

            echo "# HELP system_tmpfs_tmp_usage_percent /tmp tmpfs usage percentage (0-100)"
            echo "# TYPE system_tmpfs_tmp_usage_percent gauge"
            echo "system_tmpfs_tmp_usage_percent ''${TMPFS_USAGE}"

            echo "# HELP system_tmpfs_tmp_over_threshold 1 if /tmp tmpfs exceeds ${toString tmpfsThreshold}% usage, 0 otherwise"
            echo "# TYPE system_tmpfs_tmp_over_threshold gauge"
            echo "system_tmpfs_tmp_over_threshold ''${TMPFS_OVER}"

            echo "# HELP system_fstrim_duration_seconds Duration of last fstrim run in seconds"
            echo "# TYPE system_fstrim_duration_seconds gauge"
            echo "system_fstrim_duration_seconds ''${FSTRIM_DURATION}"

            echo "# HELP system_fstrim_duration_over_threshold 1 if last fstrim took >${toString fstrimDurationThreshold}s, 0 otherwise"
            echo "# TYPE system_fstrim_duration_over_threshold gauge"
            echo "system_fstrim_duration_over_threshold ''${FSTRIM_OVER}"

            echo "# HELP system_emeet_pixyd_expected_down 1 if niri is running but emeet-pixyd is not (unexpected), 0 otherwise"
            echo "# TYPE system_emeet_pixyd_expected_down gauge"
            echo "system_emeet_pixyd_expected_down ''${EMEET_EXPECTED_DOWN}"

            if [ "$collect_dnsblockd_stats" = "true" ]; then
              echo "# HELP system_dnsblockd_metrics_fresh dnsblockd stats API answered HTTP 200 within the probe timeout (yes=1, wedged or unreachable=0)"
              echo "# TYPE system_dnsblockd_metrics_fresh gauge"
              echo "system_dnsblockd_metrics_fresh ''${DNSBLOCKD_STATS_FRESH}"

              echo "# HELP system_local_dns_resolves 1 if the SYSTEM resolver resolves the dnsblockd local zone (catches resolv.conf drift the direct :53/:9090 probes cannot)"
              echo "# TYPE system_local_dns_resolves gauge"
              echo "system_local_dns_resolves ''${LOCAL_DNS_RESOLVES}"
            fi

            if [ "$collect_gatus" = "true" ]; then
              echo "# HELP system_gatus_meta_scrape_errors 1 if the gatus sqlite meta-check failed (DB unreadable or query error), 0 otherwise"
              echo "# TYPE system_gatus_meta_scrape_errors gauge"
              echo "system_gatus_meta_scrape_errors ''${GATUS_META_ERRORS}"
            fi
            if [ -n "$GATUS_ENDPOINTS_LONG_FAIL" ]; then
              echo "# HELP system_gatus_endpoints_in_error_long Count of Gatus endpoints with sustained failures (zero successes in the entire retained result window)"
              echo "# TYPE system_gatus_endpoints_in_error_long gauge"
              echo "system_gatus_endpoints_in_error_long ''${GATUS_ENDPOINTS_LONG_FAIL}"

              echo "# HELP system_gatus_results_stale 1 if the gatus result DB has had no writes for >15 minutes, 0 otherwise"
              echo "# TYPE system_gatus_results_stale gauge"
              echo "system_gatus_results_stale ''${GATUS_RESULTS_STALE}"

              if [ -n "$GATUS_CHRONIC_RED" ]; then
                echo "# HELP system_gatus_chronic_red_checks Count of Gatus endpoints currently red with NO successful result in the trailing 24h (chronic-red escalation — the mr-sync 15-days-unacted class)"
                echo "# TYPE system_gatus_chronic_red_checks gauge"
                echo "system_gatus_chronic_red_checks ''${GATUS_CHRONIC_RED}"
              fi
            fi

            if [ "$collect_forgejo_mirrors" = "true" ]; then
              echo "# HELP system_forgejo_mirror_scrape_errors Scrape status of the forgejo mirror sqlite read: 0 = OK, 1 = DB unreadable or mirror table empty (fail-closed)"
              echo "# TYPE system_forgejo_mirror_scrape_errors gauge"
              echo "system_forgejo_mirror_scrape_errors ''${FORGEJO_MIRROR_SCRAPE_ERRORS}"
            fi
            if [ -n "$FORGEJO_MIRROR_LAST_SYNC_AGE" ]; then
              echo "# HELP system_forgejo_mirror_last_sync_age_seconds Age of the freshest pull-mirror sync (now - MAX(mirror.updated_unix)). TouchMirror advances updated_unix on failure too, so this goes stale ONLY when nothing runs at all (dead queue / dead scheduler)"
              echo "# TYPE system_forgejo_mirror_last_sync_age_seconds gauge"
              echo "system_forgejo_mirror_last_sync_age_seconds ''${FORGEJO_MIRROR_LAST_SYNC_AGE}"

              echo "# HELP system_forgejo_mirror_sync_stalled Stall flag for the freshest pull-mirror sync: 1 when older than ${toString forgejoMirrorStalenessSeconds}s (one 8h interval + slack), 0 otherwise"
              echo "# TYPE system_forgejo_mirror_sync_stalled gauge"
              echo "system_forgejo_mirror_sync_stalled ''${FORGEJO_MIRROR_STALLED}"
            fi
            # The journal-scan pair is gated on its OWN emptiness (not
            # LAST_SYNC_AGE): the scan-failure path (timeout 124 / exit >= 2
            # under IO pressure) empties ONLY these two while the sqlite read
            # succeeded — emitting "metric " with no value is INVALID
            # exposition syntax and node_exporter then rejects the ENTIRE
            # system_health.prom (all 38 system_* metrics dark, every deploy
            # blocked at pre-deploy §10 — live 2026-09-02, twice). Absent
            # lines + scrape_errors=1 is the documented fail-closed design.
            if [ -n "$FORGEJO_MIRROR_ERRORS_30M" ]; then
              echo "# HELP system_forgejo_mirror_errors_30m Forgejo mirror-sync Error journal lines in the last 30 minutes (credential-helper aborts, allowlist rejections, fetch failures)"
              echo "# TYPE system_forgejo_mirror_errors_30m gauge"
              echo "system_forgejo_mirror_errors_30m ''${FORGEJO_MIRROR_ERRORS_30M}"

              echo "# HELP system_forgejo_mirror_erroring Error flag: 1 when >=${toString forgejoMirrorErrorThreshold} mirror-sync Error lines hit the forgejo journal within 30 minutes, 0 otherwise"
              echo "# TYPE system_forgejo_mirror_erroring gauge"
              echo "system_forgejo_mirror_erroring ''${FORGEJO_MIRROR_ERRORING}"
            fi

            if [ -n "$FORGEJO_MIRROR_STALE_COUNT" ]; then
              echo "# HELP system_forgejo_mirror_sync_stale_count Pull mirrors whose last sync ATTEMPT is older than 4h (2x the 2h interval). TouchMirror advances updated_unix on failures too, so this climbs ONLY when the queue is not running (partial wedge / dead scheduler); an active GitHub outage shows in _erroring instead. Threshold paging is the SigNoz rule; a post-boot catch-up legitimately reads high"
              echo "# TYPE system_forgejo_mirror_sync_stale_count gauge"
              echo "system_forgejo_mirror_sync_stale_count ''${FORGEJO_MIRROR_STALE_COUNT}"
            fi

            if [ -n "$FORGEJO_AUTH_FAILURES_24H" ]; then
              echo "# HELP system_forgejo_auth_failures_24h forgejo journal auth-failure lines (HTTP 401 Unauthorized / Failed authentication) in the last 24h. SSO-only instance: baseline is ~15/day anonymous git probes; hundreds+ = a revoked or rotted token looping in a consumer (the 2026-10-12 sync-token class)"
              echo "# TYPE system_forgejo_auth_failures_24h gauge"
              echo "system_forgejo_auth_failures_24h ''${FORGEJO_AUTH_FAILURES_24H}"
            fi

            if [ "$collect_pma_commits" = "true" ]; then
              echo "# HELP system_pma_commit_scrape_errors Scrape status of the PMA commit journal scan: 0 = OK, 1 = journalctl failed (fail-closed)"
              echo "# TYPE system_pma_commit_scrape_errors gauge"
              echo "system_pma_commit_scrape_errors ''${PMA_COMMIT_SCRAPE_ERRORS}"
            fi
            if [ -n "$PMA_COMMIT_FAILURES_1H" ]; then
              echo "# HELP system_pma_commit_failures_1h PMA commit failures (journal \"commit failed\" lines) in the last hour"
              echo "# TYPE system_pma_commit_failures_1h gauge"
              echo "system_pma_commit_failures_1h ''${PMA_COMMIT_FAILURES_1H}"

              echo "# HELP system_pma_commit_failures_over_threshold 1 when the 1h failure count reaches the sustained-failure threshold (${toString pmaCommitFailureThreshold}), 0 otherwise"
              echo "# TYPE system_pma_commit_failures_over_threshold gauge"
              echo "system_pma_commit_failures_over_threshold ''${PMA_COMMIT_FAILURES_OVER}"

              echo "# HELP system_pma_commit_heuristic_fallbacks_24h PMA commits landed with a heuristic (non-AI) message in the last 24h — degraded mode that keeps work landing while the AI provider chain is down"
              echo "# TYPE system_pma_commit_heuristic_fallbacks_24h gauge"
              echo "system_pma_commit_heuristic_fallbacks_24h ''${PMA_HEURISTIC_FALLBACKS_24H}"

              echo "# HELP system_pma_commit_fallbacks_over_threshold 1 when the 24h heuristic-fallback count means the LLM path is dead (${toString pmaHeuristicFallbackThreshold}+), 0 otherwise"
              echo "# TYPE system_pma_commit_fallbacks_over_threshold gauge"
              echo "system_pma_commit_fallbacks_over_threshold ''${PMA_HEURISTIC_FALLBACKS_OVER}"

              # Emitted on EVERY successful scan (0 below the sample floor):
              # absence must mean scrape failure, never a quiet week.
              echo "# HELP system_pma_commit_fallback_ratio_over_threshold 1 when >=${toString pmaCommitRatioPercentThreshold}% of the last ${toString pmaCommitRatioMinCommits}+ commits rode heuristic fallbacks (LLM path dead at LOW commit volume — the count threshold cannot see quiet weeks), 0 otherwise"
              echo "# TYPE system_pma_commit_fallback_ratio_over_threshold gauge"
              echo "system_pma_commit_fallback_ratio_over_threshold ''${PMA_COMMIT_RATIO_OVER}"
              if [ -n "$PMA_COMMIT_RATIO_PCT" ]; then
                echo "# HELP system_pma_commit_fallback_ratio_percent heuristic-fallback share of the last 24h commits (emitted once the ${toString pmaCommitRatioMinCommits}-commit sample floor is met)"
                echo "# TYPE system_pma_commit_fallback_ratio_percent gauge"
                echo "system_pma_commit_fallback_ratio_percent ''${PMA_COMMIT_RATIO_PCT}"
              fi

              # flm crash-trigger composite (2026-10-23): the PMA-side
              # component, emitted on every successful scan so absence =
              # scrape failure, never a quiet day.
              echo "# HELP system_pma_generate_timeouts_24h PMA commit-generation requests whose client timeout expired (journal commit.generate deadline-exceeded lines) in the last 24h — with OPENAI_TIMEOUT=10m wired, any occurrence means a consumer still carries a wrong timeout budget"
              echo "# TYPE system_pma_generate_timeouts_24h gauge"
              echo "system_pma_generate_timeouts_24h ''${PMA_GENERATE_TIMEOUTS_24H}"
            fi

            # journald staleness emission (2026-12-20): a reading on hand
            # (this sweep's, or the replayed last good one) emits all three
            # lines; none emits ONLY probe_errors 1, so the Gatus anchored
            # patterns fail the other two closed.
            if [ -n "$JOURNAL_AGE_SECONDS" ]; then
              echo "# HELP system_journal_last_entry_age_seconds Age in seconds of the newest journal entry the last completed tail read returned, against this sweep's clock (0 when that entry is newer); while reads fail it is the last good reading, aged by the real clock"
              echo "# TYPE system_journal_last_entry_age_seconds gauge"
              echo "system_journal_last_entry_age_seconds ''${JOURNAL_AGE_SECONDS}"
              echo "# HELP system_journal_stale 1 when the newest journal entry is at least ${toString journalStaleThresholdSeconds}s old (journald frozen: nothing reaches the journal any more), 0 otherwise"
              echo "# TYPE system_journal_stale gauge"
              echo "system_journal_stale ''${JOURNAL_STALE}"
            fi
            echo "# HELP system_journal_probe_errors 1 when the journald tail read failed and no reading younger than the replay budget was on hand (fail-closed), 0 otherwise"
            echo "# TYPE system_journal_probe_errors gauge"
            echo "system_journal_probe_errors ''${JOURNAL_PROBE_ERRORS}"

            # flm composite emission (unconditional walk, 2026-10-24): own
            # gate — a valid flm scan emits both lines even when PMA
            # collection is off; a FAILED flm walk emits neither (absence =
            # fail-closed via the Gatus anchored patterns).
            if [ -n "$FLM_COREDUMPS_24H" ]; then
              echo "# HELP system_flm_coredumps_24h fastflowlm main-process core dumps in the last 24h (code=dumped — the cancel-path SIGABRT/SEGV heap-corruption class)"
              echo "# TYPE system_flm_coredumps_24h gauge"
              echo "system_flm_coredumps_24h ''${FLM_COREDUMPS_24H}"

              echo "# HELP system_flm_crash_trigger_pair_24h 1 when PMA generate-timeouts AND flm coredumps both occurred in the last 24h — the 2026-10-07 crash-trigger signature (a timed-out client disconnecting into flm cancel path), 0 otherwise; standing 0 when PMA collection is off"
              echo "# TYPE system_flm_crash_trigger_pair_24h gauge"
              echo "system_flm_crash_trigger_pair_24h ''${FLM_CRASH_TRIGGER_PAIR}"
            fi

            if [ "$collect_pocket_id_busy" = "true" ]; then
              echo "# HELP system_pocket_id_busy_scrape_errors Scrape status of the pocket-id SQLITE_BUSY journal scan: 0 = OK, 1 = journalctl failed/timeout (fail-closed)"
              echo "# TYPE system_pocket_id_busy_scrape_errors gauge"
              echo "system_pocket_id_busy_scrape_errors ''${POCKET_ID_BUSY_SCRAPE_ERRORS}"
            fi
            # Absent pair + scrape_errors=1 is the documented fail-closed
            # design (a value-less line would dark the whole textfile).
            if [ -n "$POCKET_ID_BUSY_EVENTS_24H" ]; then
              echo "# HELP system_pocket_id_busy_events_24h SQLITE_BUSY (\"database is locked\") journal lines from pocket-id in the last 24h — the auth-SPOF degradation signal"
              echo "# TYPE system_pocket_id_busy_events_24h gauge"
              echo "system_pocket_id_busy_events_24h ''${POCKET_ID_BUSY_EVENTS_24H}"

              echo "# HELP system_pocket_id_busy_over_threshold 1 when SQLITE_BUSY events reach the sustained-contention threshold (${toString pocketIdBusyEventThreshold}/24h), 0 otherwise"
              echo "# TYPE system_pocket_id_busy_over_threshold gauge"
              echo "system_pocket_id_busy_over_threshold ''${POCKET_ID_BUSY_OVER}"
            fi

            if [ "$collect_papdashboard_ingest" = "true" ]; then
              echo "# HELP system_papdashboard_ingest_scrape_errors Scrape status of the papdashboard ingest journal scan: 0 = OK, 1 = journalctl failed/timeout (fail-closed)"
              echo "# TYPE system_papdashboard_ingest_scrape_errors gauge"
              echo "system_papdashboard_ingest_scrape_errors ''${PAPDASHBOARD_INGEST_SCRAPE_ERRORS}"

              # 2026-11-17 empty-value class: these two used `:-` EMPTY
              # defaults, so a timed-out walk (status 124, twice in the
              # death window) emitted `..._reachable ` / `..._timestamp `
              # with NO value — one such line makes node_exporter reject
              # the ENTIRE textfile (every system_* metric dark, SigNoz
              # "SYSTEM MONITORING STALE" SEV1). NEVER emit a value-less
              # line: gate on non-empty; absence + scrape_errors=1 is the
              # documented fail-closed contract, and the gatus
              # "PapDashboard Ingest" presence legs fail red on exactly
              # that shape.
              if [ -n "$PAPDASHBOARD_INGEST_REACHABLE" ]; then
                echo "# HELP system_papdashboard_ingest_reachable 1 when a TCP connect to the ingest port succeeds right now — the dead-service signal journal counts cannot give (0 lines = quiet, not alive; the 11-07 REFUSED window was invisible to every count)"
                echo "# TYPE system_papdashboard_ingest_reachable gauge"
                echo "system_papdashboard_ingest_reachable ''${PAPDASHBOARD_INGEST_REACHABLE}"
              fi

              if [ -n "$PAPDASHBOARD_INGEST_LAST_OK" ]; then
                echo "# HELP system_papdashboard_ingest_last_ok_timestamp Unix seconds of the newest status=200 ingest line on record (0 = none in the 72h lookback) — freshness = now minus this; stale-with-reachable-1 means alerts land but nothing flows"
                echo "# TYPE system_papdashboard_ingest_last_ok_timestamp gauge"
                echo "system_papdashboard_ingest_last_ok_timestamp ''${PAPDASHBOARD_INGEST_LAST_OK}"
              fi
            fi
            # Absent pair + scrape_errors=1 is the documented fail-closed
            # design (same contract as pocket-id above).
            if [ -n "$PAPDASHBOARD_INGEST_OK_1H" ]; then
              echo "# HELP system_papdashboard_ingest_ok_1h Successful gatus->papdashboard alert ingests (journal path=/api/ingest status=200) in the last hour — the end-to-end custom-alerting-provider proof"
              echo "# TYPE system_papdashboard_ingest_ok_1h gauge"
              echo "system_papdashboard_ingest_ok_1h ''${PAPDASHBOARD_INGEST_OK_1H}"

              echo "# HELP system_papdashboard_ingest_errors_1h Rejected/failed gatus->papdashboard ingest requests (total ingest lines minus 200s) in the last hour — nonzero = auth-key drift, schema drift, route loss or method bug"
              echo "# TYPE system_papdashboard_ingest_errors_1h gauge"
              echo "system_papdashboard_ingest_errors_1h $((PAPDASHBOARD_INGEST_TOTAL_1H - PAPDASHBOARD_INGEST_OK_1H))"
            fi

            if [ "$collect_memcg_oom" = "true" ]; then
              echo "# HELP system_memcg_oom_scrape_errors Scrape status of the kernel memcg-OOM journal scan: 0 = OK (scan completed, or a timed-out scan replayed the last good capture, at most 7200s old), 1 = journalctl failed, or no completed scan within 7200s (fail-closed)"
              echo "# TYPE system_memcg_oom_scrape_errors gauge"
              echo "system_memcg_oom_scrape_errors ''${MEMCG_OOM_SCRAPE_ERRORS}"
            fi
            # Absent total + scrape_errors=1 is the same fail-closed contract
            # as pocket-id above. Per-memcg series emit only for memcgs that
            # actually killed (a 0-kill memcg has no series — absence of ALL
            # series with total 0 is the healthy shape).
            if [ -n "$MEMCG_OOM_TOTAL" ]; then
              echo "# HELP system_memcg_oom_kills_total_24h KERNEL oom-kill events (CONSTRAINT_MEMCG) in the last 24h across all memcgs — the hard-limit killer, complement to the userspace oomd counter"
              echo "# TYPE system_memcg_oom_kills_total_24h gauge"
              echo "system_memcg_oom_kills_total_24h ''${MEMCG_OOM_TOTAL}"

              # Per-memcg breakdown from the raw capture: oom_memcg=<path>,…
              # Label = cgroup path minus the leading slash; backslashes are
              # doubled for the prometheus text format (kernel paths carry
              # systemd's \xNN byte escapes — the census label class).
              # 2026-11-18: grep's exit 1 on NO matches (a healthy day:
              # zero kernel memcg OOM kills in 24h) is VALID EMPTY, but
              # errexit+pipefail killed the WHOLE sweep at this pipeline —
              # system_health.prom went dark while healthy (node_textfile_
              # scrape_error 1 live-verified 11-18 14:48, file stale since
              # 07:54, the last window with an OOM line). Brace-guard ONLY
              # the grep: sed/awk failures still fail the sweep.
              { grep -oE 'oom_memcg=[^,]*' "$MEMCG_OOM_RAW" 2>/dev/null || true; } \
                | sed 's|^oom_memcg=/||' \
                | sort | uniq -c \
                | awk '{
                    label = $2
                    gsub(/\\/, "\\\\", label)
                    printf "system_memcg_oom_kills_24h{memcg=\"%s\"} %d\n", label, $1
                  }'
            fi

            echo "# HELP system_disk_usage_percent Root filesystem usage percentage (0-100)"
            echo "# TYPE system_disk_usage_percent gauge"
            echo "system_disk_usage_percent ''${DISK_USAGE}"

            echo "# HELP system_disk_usage_over_threshold 1 if root filesystem exceeds ${toString diskUsageThreshold}% usage, 0 otherwise"
            echo "# TYPE system_disk_usage_over_threshold gauge"
            echo "system_disk_usage_over_threshold ''${DISK_OVER}"

            if [ -n "$ZRAM_FILL" ]; then
              echo "# HELP system_zram_swap_fill_percent zram swap fill: orig_data_size / disksize from mm_stat (percent)"
              echo "# TYPE system_zram_swap_fill_percent gauge"
              echo "system_zram_swap_fill_percent ''${ZRAM_FILL}"

              echo "# HELP system_zram_swap_orig_data_bytes Uncompressed bytes currently stored in zram (mm_stat orig_data_size)"
              echo "# TYPE system_zram_swap_orig_data_bytes gauge"
              echo "system_zram_swap_orig_data_bytes ''${ZRAM_ORIG}"

              echo "# HELP system_zram_swap_disksize_bytes zram device capacity (disksize)"
              echo "# TYPE system_zram_swap_disksize_bytes gauge"
              echo "system_zram_swap_disksize_bytes ''${ZRAM_DISKSIZE}"

              echo "# HELP system_zram_mem_used_bytes Physical RAM consumed by zram (mm_stat mem_used_total)"
              echo "# TYPE system_zram_mem_used_bytes gauge"
              echo "system_zram_mem_used_bytes ''${ZRAM_MEM_USED}"

              echo "# HELP system_zram_fill_over_threshold 1 if zram swap fill exceeds ${toString zramFillThreshold}%, 0 otherwise"
              echo "# TYPE system_zram_fill_over_threshold gauge"
              echo "system_zram_fill_over_threshold ''${ZRAM_OVER}"
            fi

            if [ -n "$LAN_IF" ]; then
              echo "# HELP system_lan_nic_present 1 if the primary LAN NIC (${cfg.lanInterface}) exists in /sys/class/net, 0 if it fell off the bus"
              echo "# TYPE system_lan_nic_present gauge"
              echo "system_lan_nic_present ''${LAN_NIC_PRESENT}"
            fi

            if [ -n "$DAS_USB_PATH" ]; then
              echo "# HELP system_das_link_present 1 if the DAS USB link (${cfg.dasUsbPath}) exists in /sys/bus/usb/devices, 0 if it dropped"
              echo "# TYPE system_das_link_present gauge"
              echo "system_das_link_present ''${DAS_LINK_PRESENT}"
            fi

            echo "# HELP system_crush_sessions Concurrent crush agent sessions (main TUI processes, MCP children excluded)"
            echo "# TYPE system_crush_sessions gauge"
            echo "system_crush_sessions ''${CRUSH_SESSIONS}"

            echo "# HELP system_crush_sessions_over_threshold 1 if crush sessions exceed ${toString crushSessionAlertThreshold} (sustained session pressure — 2026-08-22 freeze contributing load), 0 otherwise"
            echo "# TYPE system_crush_sessions_over_threshold gauge"
            echo "system_crush_sessions_over_threshold ''${CRUSH_SESSIONS_OVER}"

            if [ -n "$STUCK_DSTATE" ]; then
              echo "# HELP system_stuck_dstate_processes Processes in uninterruptible (D) state for >1h — unkillable even by SIGKILL (driver/firmware wedge, e.g. amdxdna 2026-09-04); reboot is the only fix"
              echo "# TYPE system_stuck_dstate_processes gauge"
              echo "system_stuck_dstate_processes ''${STUCK_DSTATE}"
            fi

            echo "# HELP system_cgroup_mem_bytes memory.current of the top cgroups by usage (who is holding RAM)"
            echo "# TYPE system_cgroup_mem_bytes gauge"
            echo "# HELP system_cgroup_mem_anon_bytes anonymous memory (memory.stat anon) of the same top cgroups"
            echo "# TYPE system_cgroup_mem_anon_bytes gauge"
            echo "# HELP system_cgroup_mem_shmem_bytes shared/tmpfs/shmem memory (memory.stat shmem — the unevictable-under-full-swap class) of the same top cgroups"
            echo "# TYPE system_cgroup_mem_shmem_bytes gauge"
            echo "# HELP system_cgroup_mem_unevictable_bytes mlocked/unevictable memory (memory.stat unevictable) of the same top cgroups"
            echo "# TYPE system_cgroup_mem_unevictable_bytes gauge"
            if [ -n "$CENSUS_SAMPLE" ]; then
              printf '%s' "$CENSUS_SAMPLE"
            fi

            # === CPU thermal (k10temp Tctl) ===
            # Plain Celsius gauge + the pre-computed ALERT verdict (Gatus
            # body-pat house pattern — numeric thresholds cannot be expressed
            # as a gatus [BODY] pat). Absent k10temp = nothing emitted.
            if [ -n "$THERMAL_MS" ]; then
              echo "# HELP system_cpu_temp_celsius k10temp Tctl (milli-Celsius / 1000)"
              echo "# TYPE system_cpu_temp_celsius gauge"
              echo "system_cpu_temp_celsius ''$(awk -v ms="$THERMAL_MS" 'BEGIN { printf "%.1f", ms / 1000 }')"
              echo "# HELP system_thermal_alert 1 if k10temp Tctl >= ${toString cfg.thermalAlertMilliCelsius} milli-Celsius (sustained-ceiling pre-crash signal, freezes #8/#9/#11/#12 lineage), 0 otherwise"
              echo "# TYPE system_thermal_alert gauge"
              echo "system_thermal_alert ''${THERMAL_ALERT}"
            fi

            # === Helium single-instance tripwire (2026-11-08) ===
            # Four concurrent main-profile instances ran 25h unnoticed
            # (LevelDB LOCK spam, broken extension storage, split history).
            # Counts MAIN-profile mains exactly like the helium-launch
            # guard: cmdline carries ozone-platform-hint and NOT
            # user-data-dir. Pre-computed duplicate verdict for Gatus
            # (pat() cannot numeric-compare).
            HELIUM_MAINS=0
            for pid in $(pgrep -f "helium --ozone-platform-hint" 2>/dev/null || true); do
              if grep -aq "user-data-dir" "/proc/$pid/cmdline" 2>/dev/null; then
                continue
              fi
              HELIUM_MAINS=$((HELIUM_MAINS+1))
            done
            HELIUM_DUP=0
            if [ "$HELIUM_MAINS" -gt 1 ]; then
              HELIUM_DUP=1
            fi
            echo "# HELP system_helium_instance_count Main-profile Helium browser instances alive (must be 1; >1 = LevelDB lock contention + split history)"
            echo "# TYPE system_helium_instance_count gauge"
            echo "system_helium_instance_count ''${HELIUM_MAINS}"
            echo "# HELP system_helium_duplicate_instance 1 if more than one main-profile Helium instance is alive (kill strays by explicit PID, keep the SingletonLock owner)"
            echo "# TYPE system_helium_duplicate_instance gauge"
            echo "system_helium_duplicate_instance ''${HELIUM_DUP}"

            # === Passkey chain (2026-12-07) ===
            # Helium offers KeePassXC passkeys only while the managed policy in
            # extra.json carries the wrapper-free shape (the 2026-10-05 to
            # 2026-12-06 inert-policy class: a "policy" key Chromium drops).
            # The policy line is the one Gatus alerts on; the two vault lines
            # feed the SigNoz rule "KeePassXC not running while a browser is
            # connected" (_signoz-alerts.nix): running 0 beside proxy 1 means
            # the keepassxc user unit is not running with a browser connected.
            PASSKEY_POLICY_OK=0
            if [ -r /etc/chromium/policies/managed/extra.json ] \
              && jq -e '.["3rdparty"].extensions.oboonakemofpalcgghocfoadofidjkkk.settings.passkeys == true
                        and ((.["3rdparty"].extensions.oboonakemofpalcgghocfoadofidjkkk | has("policy")) | not)' \
                     /etc/chromium/policies/managed/extra.json > /dev/null 2>&1; then
              PASSKEY_POLICY_OK=1
            fi
            echo "# HELP system_helium_passkey_policy_ok 1 if /etc/chromium/policies/managed/extra.json hands KeePassXC-Browser its passkey settings without a policy wrapper (0 = the managed policy is inert again and Helium falls back to its native passkey flow)"
            echo "# TYPE system_helium_passkey_policy_ok gauge"
            echo "system_helium_passkey_policy_ok ''${PASSKEY_POLICY_OK}"
            KEEPASSXC_RUNNING=0
            if pgrep -f '^/nix/store/[^ ]*/bin/keepassxc( |''$)' > /dev/null 2>&1; then
              KEEPASSXC_RUNNING=1
            fi
            echo "# HELP system_keepassxc_running 1 if a KeePassXC main process is alive (alerted by the SigNoz rule KeePassXC not running while a browser is connected when 0 beside system_keepassxc_proxy_alive 1: the keepassxc user unit is not running)"
            echo "# TYPE system_keepassxc_running gauge"
            echo "system_keepassxc_running ''${KEEPASSXC_RUNNING}"
            KEEPASSXC_PROXY=0
            if pgrep -f '^/nix/store/[^ ]*/bin/keepassxc-proxy( |''$)' > /dev/null 2>&1; then
              KEEPASSXC_PROXY=1
            fi
            echo "# HELP system_keepassxc_proxy_alive 1 if at least one keepassxc-proxy native-messaging helper is alive, i.e. a browser extension is connected to KeePassXC (informational, no alert)"
            echo "# TYPE system_keepassxc_proxy_alive gauge"
            echo "system_keepassxc_proxy_alive ''${KEEPASSXC_PROXY}"

            echo "# HELP system_current_system_profiled 1 if /run/current-system matches a numbered nix profile generation (deployed via nix run .#deploy), 0 if manually activated (reboot would revert to the last real generation)"
            echo "# TYPE system_current_system_profiled gauge"
            echo "system_current_system_profiled ''${SYSTEM_PROFILED}"

            echo "# HELP system_booted_is_newest_profile 1 if /run/booted-system IS the newest numbered nix profile generation that already existed at boot time, 0 if the machine booted a generation older than one that predates the boot (stale bootloader default / rollback boot: crash3 + 2026-09-07 stuck-boot class) or nothing is resolvable. Generations deployed after the boot do not count: they are the running system, not a stale boot"
            echo "# TYPE system_booted_is_newest_profile gauge"
            echo "system_booted_is_newest_profile ''${BOOTED_NEWEST}"

            if [ -f "$GUARD_PROM" ]; then
              echo "# HELP system_memory_guard_metrics_fresh 1 if the memory-emergency-guard textfile was rewritten within 300s (guard ALIVE), 0 if frozen/stale (guard DEAD — node_exporter serves the last content forever, so the guard's own presence pats cannot see its death; 2026-09-15 gap)"
              echo "# TYPE system_memory_guard_metrics_fresh gauge"
              echo "system_memory_guard_metrics_fresh ''${GUARD_FRESH}"
              echo "# HELP system_psi_metrics_fresh 1 if psi.prom was rewritten within 300s (collector ALIVE; 15s tick, 20-missed-tick budget), 0 if frozen/missing — node_exporter serves the last textfile forever, so the derived PSI gauges read phantom-calm on collector death (2026-11-13)"
              echo "# TYPE system_psi_metrics_fresh gauge"
              echo "system_psi_metrics_fresh ''${PSI_FRESH}"
            fi

            if [ -f "$NIRI_PROM" ]; then
              echo "# HELP system_niri_metrics_fresh 1 if the niri-health-metrics textfile was rewritten within 300s (collector ALIVE), 0 if frozen/stale (compositor observability DEAD — node_exporter serves the last content forever, so the niri presence pats cannot see collector death)"
              echo "# TYPE system_niri_metrics_fresh gauge"
              echo "system_niri_metrics_fresh ''${NIRI_FRESH}"
            fi

            if [ -f "$THERMAL_GUARD_PROM" ]; then
              echo "# HELP system_thermal_guard_metrics_fresh 1 if the thermal-pstate-guard textfile was rewritten within 300s (guard ALIVE), 0 if frozen/stale (thermal pre-crash protection DEAD — freeze #29's terminal storm starved it silent 3h20m and only the memory guard's equivalent freeze alarmed; the death-window thermal census is empty because of exactly this gap)"
              echo "# TYPE system_thermal_guard_metrics_fresh gauge"
              echo "system_thermal_guard_metrics_fresh ''${THERMAL_GUARD_FRESH}"
            fi

            if [ -f "$SEV1_BRIDGE_PROM" ]; then
              echo "# HELP system_sev1_bridge_metrics_fresh 1 if the sev1-bridge textfile was rewritten within 180s (bridge ALIVE, 10s tick, 18-missed-run budget), 0 if frozen/stale (the desktop escalation path is DEAD; node_exporter serves the last content forever, so the bridge's presence condition cannot see its death; 2026-12-08)"
              echo "# TYPE system_sev1_bridge_metrics_fresh gauge"
              echo "system_sev1_bridge_metrics_fresh ''${SEV1_BRIDGE_FRESH}"
            fi

            echo "# HELP system_service_crash_loop 1 if service restarted >=${toString crashLoopRestartThreshold} times since last collection, 0 otherwise"
            echo "# TYPE system_service_crash_loop gauge"

            ANY_CRASH_LOOP=0
            ANY_CHURN=0
            ${lib.concatMapStrings (svc: ''
              svc="${svc}"
              cur_r=$(systemctl_value "$svc" -p NRestarts)
              cur_r="''${cur_r:-0}"
              prev_r="''${prev_restarts[$svc]:-0}"
              r_delta=0
              if [ "$cur_r" -gt "$prev_r" ] 2>/dev/null; then
                r_delta=$((cur_r - prev_r))
              fi
              crash_loop=0
              if [ "$r_delta" -ge ${toString crashLoopRestartThreshold} ] 2>/dev/null; then
                crash_loop=1
                ANY_CRASH_LOOP=1
              fi
              echo "system_service_crash_loop{service=\"$svc\"} ''${crash_loop}"
              # Active-churn gate (2026-11-25): NRestarts alone latches
              # forever after a churny episode — the tq-agent-pool PSI entry
              # gate refuses starts as designed unit failures during IO
              # storms (refire-until-calm, tq-agent-pool.nix), and after the
              # 2026-11-25 post-crash storm the pool recovered with
              # NRestarts=26 stuck above the threshold: this check then
              # failed for hours while the pool was healthy (NRestarts
              # resets only on reboot/explicit restart). The flag now
              # additionally requires fresh growth — a restart observed
              # within restartChurnQuietMinutes (r_delta>0 counts as
              # just-now; cur_r is the live NRestarts read).
              last_g="''${prev_churn_growth[$svc]:-0}"
              case "$last_g" in *[!0-9]* | ''') last_g=0 ;; esac
              if [ "$r_delta" -gt 0 ]; then
                last_g="$NOW_EPOCH"
              fi
              upd_g="$last_g"
              if [ "$cur_r" -lt "$prev_r" ] 2>/dev/null; then
                upd_g=0
              fi
              churn=0
              if [ "$cur_r" -ge ${toString restartChurnThreshold} ] 2>/dev/null; then
                if [ "$last_g" -gt 0 ] && [ $((NOW_EPOCH - last_g)) -lt ${
                  toString (restartChurnQuietMinutes * 60)
                } ]; then
                  churn=1
                  ANY_CHURN=1
                fi
              fi
              echo "system_service_restart_churn{service=\"$svc\"} ''${churn}"
              echo "$svc $upd_g" >> "$CHURN_STATE_TMP"
            '') allMonitoredServices}
            mv "$CHURN_STATE_TMP" "$CHURN_STATE"

            echo "# HELP system_any_service_crash_loop 1 if ANY monitored service is crash-looping (>=${toString crashLoopRestartThreshold} restarts per interval), 0 otherwise"
            echo "# TYPE system_any_service_crash_loop gauge"
            echo "system_any_service_crash_loop ''${ANY_CRASH_LOOP}"

            echo "# HELP system_any_service_restart_churn 1 if ANY monitored service accumulated >=${toString restartChurnThreshold} automatic restarts since its last explicit start AND restarted within the last ${toString restartChurnQuietMinutes}min (ACTIVE slow churn under the crash-loop radar; a recovered service with a stale unreset NRestarts reads 0), 0 otherwise"
            echo "# TYPE system_any_service_restart_churn gauge"
            echo "system_any_service_restart_churn ''${ANY_CHURN}"

            echo "# HELP system_oomd_kills_total systemd-oomd kill events in the trailing 24h (bounded scan, see collector)"
            echo "# TYPE system_oomd_kills_total gauge"
            echo "system_oomd_kills_total ''${OOMD_KILLS_TOTAL}"

            echo "# HELP system_oomd_kills_recent systemd-oomd kill events since last collection"
            echo "# TYPE system_oomd_kills_recent gauge"
            echo "system_oomd_kills_recent ''${OOMD_KILLS_RECENT}"

            echo "# HELP system_oomd_kills_alert 1 if oomd killed a process since last collection, 0 otherwise"
            echo "# TYPE system_oomd_kills_alert gauge"
            echo "system_oomd_kills_alert ''${OOMD_ALERT}"

            echo "# HELP system_oomd_kills_scrape_errors 1 if the bounded oomd journal scan failed or timed out (totals held at last-known values), 0 otherwise"
            echo "# TYPE system_oomd_kills_scrape_errors gauge"
            echo "system_oomd_kills_scrape_errors ''${OOMD_SCRAPE_ERRORS}"

            # === User-manager unit failure monitoring (2026-08-31) ===
            # smart-audio (a USER unit) sat dead in start-limit-hit the whole
            # 16:38 boot while every system-level check stayed green: nothing
            # watched the user manager. Counts failed units per monitored user
            # via the machined bus proxy (--machine=<user>@.host --user). Every
            # call is bounded by timeout(1) — a wedged user manager must never
            # stall the collector. Distinguishes logout from wedge: /run/user/<uid>
            # absent = logged out (legitimate, no alert); present but query
            # failed = scrape_errors 1 (the dnsblockd-:9090 wedge class).
            echo "# HELP system_user_units_failed Failed units in the user's systemd --user manager (via machined; 0 = healthy or manager not running)"
            echo "# TYPE system_user_units_failed gauge"
            echo "# HELP system_user_manager_reachable 1 if the user manager answered via machined, 0 if not running (logged out) — informational, no alert"
            echo "# TYPE system_user_manager_reachable gauge"
            echo "# HELP system_user_units_scrape_errors 1 if the user manager should be reachable (/run/user/<uid> exists) but the query failed or timed out (wedge class), 0 otherwise"
            echo "# TYPE system_user_units_scrape_errors gauge"
            # Unquoted interpolation on purpose: usernames are config-set
            # [a-z0-9_-] identifiers (no glob/space chars possible), and a
            # quoted single-user list trips shellcheck SC2041.
            # shellcheck disable=SC2043  # single-user hosts legitimately iterate once; the list is config-generated
            for u in ${lib.concatMapStringsSep " " (u: "${u}") cfg.monitoredUserManagers}; do
              user_failed=0
              user_reachable=0
              user_scrape_err=0
              user_uid=$(id -u "$u" 2>/dev/null) || user_uid=""
              if user_units="$(timeout 10 systemctl --machine="$u"@.host --user --no-legend --plain list-units --state=failed 2>/dev/null)"; then
                user_reachable=1
                if [ -n "$user_units" ]; then
                  user_failed=$(printf '%s\n' "$user_units" | grep -c .) || user_failed=0
                fi
              elif [ -n "$user_uid" ] && [ -e "/run/user/$user_uid" ]; then
                user_scrape_err=1
              fi
              echo "system_user_units_failed{user=\"$u\"} ''${user_failed}"
              echo "system_user_manager_reachable{user=\"$u\"} ''${user_reachable}"
              echo "system_user_units_scrape_errors{user=\"$u\"} ''${user_scrape_err}"
            done

            echo "# HELP system_units_enabled_inactive Enabled long-running service units currently NOT active (the 2026-09-14 pool-dropout class: an enabled daemon nobody started), system + user managers"
            echo "# TYPE system_units_enabled_inactive gauge"
            echo "system_units_enabled_inactive ''${INACTIVE_COUNT}"
            echo "# HELP system_units_enabled_inactive_scrape_errors 1 if the enabled/inactive sweep failed (fail-closed), 0 otherwise"
            echo "# TYPE system_units_enabled_inactive_scrape_errors gauge"
            echo "system_units_enabled_inactive_scrape_errors ''${INACTIVE_SCRAPE_ERRORS}"
            # Per-unit detail: manager label + unit name (system | username).
            # Iterating the word list unquoted is deliberate (shellcheck
            # SC2086): entries are "label:unit" with no spaces.
            # shellcheck disable=SC2086
            for iu in ''${INACTIVE_UNITS:-}; do
              # Wants-symlink filenames are systemd-ESCAPED (a
              # gitea-runner@evo-x2 instance surfaces as
              # gitea-runner-evo\x2dx2.service): decode the common
              # \x2d/\x5f classes back to the real unit name and
              # prom-escape any surviving backslash — a raw \x is an
              # INVALID escape that makes node_exporter reject the WHOLE
              # file (2026-10-03 line-811 class: every system_* metric
              # went dark on one template instance).
              unit="$(printf '%s' "''${iu#*:}" | sed -e 's/\\x2d/-/g' -e 's/\\x5f/_/g' -e 's/\\/\\\\/g')"
              echo "system_unit_enabled_inactive{manager=\"''${iu%%:*}\",unit=\"$unit\"} 1"
            done
          } > "$TMP"
          # === Publish gate (2026-11-14, freeze #54: 4th whole-file rejection) ===
          # node_exporter rejects the ENTIRE textfile on one malformed line —
          # at 14:45:11, mid-death-window, `line 926: expected float as value,
          # got ""` blinded EVERY system_* metric (4th incident of the class:
          # 2026-09-20, 10-03, 10-12, 11-14). Gate AFTER write, BEFORE
          # publish: drop malformed lines (that ONE metric goes missing for a
          # cycle — visible, recoverable) instead of blinding the whole file,
          # count them in a gauge, log the offenders to the journal. Valid
          # line: comment, blank, or NAME[{labels}] VALUE with a bare float —
          # every known failure shape (empty value, value glued to label,
          # missing newline) fails the mandatory [[:space:]]+VALUE suffix.
          # NaN/Inf spellings are legal exposition values (Go ParseFloat
          # accepts them case-insensitively) and must not be dropped.
          PROM_VALID_LINE='^(#.*|[[:space:]]*|[a-zA-Z_:][a-zA-Z0-9_:]*(\{.*\})?[[:space:]]+([+-]?([0-9]+\.?[0-9]*|\.[0-9]+)([eE][+-]?[0-9]+)?|NaN|nan|[+-]?(Inf|inf)))$'
          PROM_DROPPED=$(grep -cvE "$PROM_VALID_LINE" "$TMP" || true)
          PROM_DROPPED="''${PROM_DROPPED:-0}"
          if [ "$PROM_DROPPED" -gt 0 ]; then
            echo "system-health: WARN publish gate dropping $PROM_DROPPED malformed line(s):" >&2
            grep -nvE "$PROM_VALID_LINE" "$TMP" | head -5 >&2 || true
            # KEEP the VALID lines (grep -E, no -v). The 2026-11-14 gate
            # shipped with an inverted -v: whenever any line was malformed
            # it published ONLY the malformed lines + the gauge below —
            # live 2026-11-17 the file was 6 lines with
            # `system_flm_crash_trigger_pair_24h ` (empty value) as LINE
            # 1, node_exporter rejected it 3,569 times in one morning
            # ("text format parsing error in line 1: expected float as
            # value"), and every system_* metric went dark while the
            # sweeps kept "successfully" reading gigabytes of journal.
            if grep -E "$PROM_VALID_LINE" "$TMP" > "$TMP.gate"; then
              mv "$TMP.gate" "$TMP"
            else
              rm -f "$TMP.gate"
              echo "system-health: WARN publish gate found NO valid lines — publishing unfiltered" >&2
            fi
          fi
          # 2026-11-17 IO-storm postmortem, the loudness leg: aggregate
          # every section-level failure flag into ONE gauge and FLIP THE
          # EXIT CODE. During the 15:10 death window the unit kept
          # reporting "Deactivated successfully" while journal walks
          # timed out (status 124) and the gate dropped lines — only the
          # SigNoz stale-SEV1 noticed. Gating below matches each
          # section's own metric-emission gate: a collector disabled for
          # a missing service keeps its standing init-1 flag and must
          # NOT fail the unit on hosts without that service.
          collector_errors=0
          [ "$PROM_DROPPED" -gt 0 ] && collector_errors=$((collector_errors + 1))
          [ "$INACTIVE_SCRAPE_ERRORS" = 1 ] && collector_errors=$((collector_errors + 1))
          [ "$OOMD_SCRAPE_ERRORS" = 1 ] && collector_errors=$((collector_errors + 1))
          [ "''${FLM_WALKS_LAUNCHED:-0}" = 1 ] && [ "$FLM_SCAN_ERRORS" = 1 ] && collector_errors=$((collector_errors + 1))
          [ "$collect_gatus" = "true" ] && [ "$GATUS_META_ERRORS" = 1 ] && collector_errors=$((collector_errors + 1))
          [ "$collect_forgejo_mirrors" = "true" ] && [ "$FORGEJO_MIRROR_SCRAPE_ERRORS" = 1 ] && collector_errors=$((collector_errors + 1))
          [ "$collect_pma_commits" = "true" ] && [ "$PMA_COMMIT_SCRAPE_ERRORS" = 1 ] && collector_errors=$((collector_errors + 1))
          [ "$collect_pocket_id_busy" = "true" ] && [ "$POCKET_ID_BUSY_SCRAPE_ERRORS" = 1 ] && collector_errors=$((collector_errors + 1))
          [ "$collect_papdashboard_ingest" = "true" ] && [ "$PAPDASHBOARD_INGEST_SCRAPE_ERRORS" = 1 ] && collector_errors=$((collector_errors + 1))
          [ "$collect_memcg_oom" = "true" ] && [ "$MEMCG_OOM_SCRAPE_ERRORS" = 1 ] && collector_errors=$((collector_errors + 1))
          [ "$JOURNAL_PROBE_ERRORS" = 1 ] && collector_errors=$((collector_errors + 1))
          {
            echo "# HELP system_health_prom_dropped_lines Lines dropped by the publish gate this run (nonzero = an emitter glitched; the named metric is missing for one cycle, NOT the whole file)"
            echo "# TYPE system_health_prom_dropped_lines gauge"
            echo "system_health_prom_dropped_lines ''${PROM_DROPPED:-0}"
            echo "# HELP system_health_collector_errors Failed collector sections this sweep (journal-walk timeouts, sqlite/journal scan failures, publish-gate line drops). 0 = complete sweep; nonzero ALSO exits the unit non-zero so systemctl shows Failed instead of Deactivated successfully (2026-11-17: a silently-degrading collector masked itself through a whole IO storm)"
            echo "# TYPE system_health_collector_errors gauge"
            echo "system_health_collector_errors ''${collector_errors}"
          } >> "$TMP"
          mv "$TMP" "$OUT"
          if [ "$collector_errors" -gt 0 ]; then
            # AFTER the mv on purpose: the partial file is published
            # (metrics keep flowing, the timer keeps its cadence —
            # OnUnitActiveSec re-fires failed oneshots) and the unit
            # state + onFailure hook make the degradation loud.
            echo "system-health: WARN incomplete sweep: $collector_errors failed section(s) — partial file published, exiting non-zero" >&2
            exit 1
          fi
        '';
      };
      lanNicWatchdog = pkgs.writeShellApplication {
        name = "lan-nic-watchdog-check";
        text = ''
          IF="${cfg.lanInterface}"
          if [ ! -e "/sys/class/net/$IF" ]; then
            echo "LAN NIC '$IF' ABSENT — the PCIe device fell off the bus (2026-08-22: after a hard crash the RTL8125 [10ec:8125] was missing from PCI enumeration entirely; the SDHCI reader shifted into its slot c1:00.0). A warm reboot does NOT reliably retrain it: POWER-CYCLE the machine (shut down, wait ~10s, power on). Until then there is NO wired networking — the static LAN IP is unreachable and SSH is dead." >&2
            exit 1
          fi
          echo "LAN NIC '$IF' present"
        '';
      };
    in
    {
      options.services.system-health = {
        enable = lib.mkEnableOption "System health textfile collector (service state, memory thresholds, buffer pressure)";

        interval = lib.mkOption {
          type = lib.types.str;
          default = "2min";
          description = "Interval at which the collector runs";
        };

        monitoredServices = lib.mkOption {
          type = lib.types.listOf lib.types.str;
          # Units removed from this default as their owning modules
          # self-register via services.integration.<name>.monitored
          # (2026-09-15, full P2 sweep): browser-history, browser-history-agent,
          # dnsblockd, discordsync, fastflowlm, forgejo, gatus, gotenberg,
          # hermes, homepage-dashboard, lan-nic-watchdog, llama-embeddings,
          # llama-reranker, nix-daemon, paperless-consumer, paperless-scheduler,
          # paperless-task-queue, paperless-web, postfix, pocket-id,
          # projects-management-automation, signoz, tika, tq-agent-pool,
          # tq-bootstrap, tq-serve.
          # monitor365/monitor365-server STAY: the registry fan-out is
          # enable-gated, but a DISABLED service's unit-state monitoring
          # must persist (missing-unit-tolerant; both disabled here since
          # 2026-08-12 — registry entries own their other surfaces).
          default = [
            "monitor365"
            "monitor365-server"
          ];
          description = "Systemd services to monitor for state, restart count, crash-loop detection, and start-limit-hit";
        };

        # Extension seam for services.integration registry fan-out — appending
        # to monitoredServices directly from other modules would REPLACE this
        # default list (listOf drops lower-priority definitions), so registry
        # entries land in this separate option instead.
        extraMonitoredServices = lib.mkOption {
          type = lib.types.listOf lib.types.str;
          default = [ ];
          description = "Registry-managed additions to monitoredServices (services.integration fan-out)";
        };

        collectUserSlice = lib.mkOption {
          type = lib.types.bool;
          default = true;
          description = "Collect user-1000.slice memory metrics (disable on non-desktop hosts)";
        };

        collectGpuActive = lib.mkOption {
          type = lib.types.bool;
          default = true;
          description = "Collect GPUActive metrics from /proc/meminfo (Strix Halo / amdgpu only)";
        };

        collectMonitor365 = lib.mkOption {
          type = lib.types.bool;
          default = true;
          description = "Collect monitor365 DuckDB buffer pressure metrics";
        };

        collectSignozRules = lib.mkOption {
          type = lib.types.bool;
          default = true;
          description = "Collect SigNoz alert rules count (disable on hosts without SigNoz)";
        };

        collectTmpfs = lib.mkOption {
          type = lib.types.bool;
          default = true;
          description = "Collect /tmp tmpfs usage metrics";
        };

        collectGatusHealth = lib.mkOption {
          type = lib.types.bool;
          default = true;
          description = "Collect Gatus endpoint failure meta-check (monitoring the monitor)";
        };

        collectForgejoMirrors = lib.mkOption {
          type = lib.types.bool;
          default = true;
          description = ''
            Collect forgejo pull-mirror sync health: freshest-sync age from
            the forgejo sqlite DB (catches the silent dead-queue class where
            the update_mirrors cron logs nothing) plus mirror-sync Error
            journal rate (catches active aborts — credential-helper ENOENT,
            allowlist rejections). Auto-disabled on hosts without forgejo.
          '';
        };

        collectPmaCommits = lib.mkOption {
          type = lib.types.bool;
          default = true;
          description = ''
            Collect PMA auto-commit outcome health: "commit failed" journal
            rate over 1h (the sustained-failure blackout class — 2026-08-22
            ..09-02 every commit failed on a dead AI provider for 11 days
            while liveness stayed green) and heuristic-fallback commits over
            24h (the degraded mode that keeps work landing without the LLM;
            sustained fallbacks mean the provider chain is down).
            Auto-disabled on hosts without PMA.
          '';
        };

        collectDnsblockdStats = lib.mkOption {
          type = lib.types.bool;
          default = true;
          description = ''
            Probe the dnsblockd stats API (/metrics) for wedge detection —
            catches the 2026-08-27 class where DNS stays healthy but every
            HTTP handler on the stats port hangs. Emits
            system_dnsblockd_metrics_fresh (1 = answered HTTP 200 within 5s,
            0 = wedged/unreachable). Auto-disabled on hosts without
            dns-blocker.
          '';
        };

        collectPocketIdBusy = lib.mkOption {
          type = lib.types.bool;
          default = true;
          description = ''
            Collect Pocket ID SQLITE_BUSY health: "database is locked"
            journal events over 24h. Pocket ID is the ONLY login path for
            the SSO-only surface (paperless since 2026-09-02, plus forgejo/
            gatus/immich/oauth2-proxy) — sustained lock contention is a
            homelab-wide auth degradation that deploy-time smoke cannot see.
            Auto-disabled on hosts without pocket-id.
          '';
        };

        dnsblockdStatsPort = lib.mkOption {
          type = lib.types.port;
          default = 9090;
          description = "Port of the dnsblockd stats API to probe (mirrors services.dns-blocker.statsPort)";
        };

        collectDiskUsage = lib.mkOption {
          type = lib.types.bool;
          default = true;
          description = "Collect root filesystem usage percentage with threshold flag";
        };

        collectOomdKills = lib.mkOption {
          type = lib.types.bool;
          default = true;
          description = "Collect systemd-oomd kill events from journal";
        };

        collectMemcgOom = lib.mkOption {
          type = lib.types.bool;
          default = true;
          description = ''
            Collect per-memcg KERNEL oom-kill counters (journal kernel lines
            `oom-kill:constraint=CONSTRAINT_MEMCG,...,oom_memcg=<cgroup>`)
            over 24h, labeled by the owning cgroup. Turns "which service's
            memcg ate its victims during a freeze" into one query instead of
            a boot-scoped journal dig (the freeze-#28 tq-agent-pool class,
            where nix/chromium died inside the pool's memcg while the guard
            stopped OTHER units). Complements collectOomdKills (userspace
            systemd-oomd) — this is the kernel-side hard-limit killer.
          '';
        };

        enabledInactiveAllowlist = lib.mkOption {
          type = lib.types.listOf lib.types.str;
          default = [
            # Known-benign permanently-inactive aux units (nixpkgs-standard):
            # mandb is a timer-driven helper that exits after each run (its
            # Type=simple defeats the oneshot exclusion), ModemManager and
            # NetworkManager-dispatcher are dbus-activated and legitimately
            # sit inactive until their bus event arrives. Host-specific aux
            # units belong in configuration.nix, not here.
            "mandb.service"
            "ModemManager.service"
            "NetworkManager-dispatcher.service"
          ];
          description = ''
            Units excluded from the enabled-but-inactive detection (known
            benign: dbus-activated, timer-driven helpers with Type=simple,
            etc.). Every exclusion here is alert-noise prevention — add a
            unit only with a reason in mind.
          '';
        };

        collectEnabledInactive = lib.mkOption {
          type = lib.types.bool;
          default = true;
          description = ''
            Detect enabled LONG-RUNNING service units that are INACTIVE — the
            2026-09-14 pool-dropout class (bank-sync/immich/paperless sat
            inactive the whole boot after their mount job was cancelled during
            coldplug churn; every event-driven layer stayed green for 3h).
            Oneshots (legitimately inactive after exit) and socket-activated
            services (legitimately inactive until first connection) are
            excluded; template units never match. Sweeps the system manager
            plus every user manager in monitoredUserManagers.
          '';
        };

        monitoredUserManagers = lib.mkOption {
          type = lib.types.listOf lib.types.str;
          default = lib.optional (config.users ? primaryUser) config.users.primaryUser;
          description = ''
            Users whose systemd --user manager is checked for failed units
            (system_user_units_failed via the machined bus proxy). Catches
            user-unit deaths invisible to system-level monitoring
            (2026-08-31: smart-audio sat in start-limit-hit the whole boot
            with nothing alerting). Empty list disables the section and its
            Gatus check.
          '';
        };

        collectZram = lib.mkOption {
          type = lib.types.bool;
          default = true;
          description = "Collect zram swap fill metrics from /sys/block/zram0/mm_stat (auto-disabled without zramSwap)";
        };

        thermalAlertMilliCelsius = lib.mkOption {
          type = lib.types.int;
          default = 95000;
          description = ''
            k10temp Tctl threshold (milli-Celsius) at which
            system_thermal_alert flips to 1. Freezes #8/#9/#11/#12 rode
            sustained 98-99°C ceilings; 95 gives warning before the
            thermal-pstate-guard's guided throttle saturates.
          '';
        };

        lanInterface = lib.mkOption {
          type = lib.types.str;
          default = "eno1";
          description = ''
            Primary LAN NIC to watch for bus-level disappearance. When the
            interface is absent from /sys/class/net, system_lan_nic_present
            emits 0 and the lan-nic-watchdog unit fails (2026-08-22: after a
            hard crash the RTL8125 fell off the PCIe bus entirely — PCI
            enumeration showed no 10ec:8125, the SDHCI reader shifted into
            its slot, and a WARM reboot did not retrain it; only the second
            reboot brought it back). Set to "" to disable.
          '';
        };

        dasUsbPath = lib.mkOption {
          type = lib.types.str;
          default = "8-1";
          description = ''
            USB bus path of the DAS link that carries all external disks
            (pool members + buildcache + spare SSDs). When absent from
            /sys/bus/usb/devices, system_das_link_present emits 0 and the
            Gatus "DAS USB Link" check alerts on the root cause instead of
            N consequence alerts (2026-08-22: link dropped without a single
            reconnect attempt for 22+ min while buildcache/pool checks were
            the only signals). Set to "" to disable.
          '';
        };

        signoz.port = lib.mkOption {
          type = lib.types.int;
          default = 8080;
          description = "SigNoz query service port for alert rules API";
        };

        gatus.port = lib.mkOption {
          type = lib.types.int;
          default = 9410;
          description = "Gatus web port for the API";
        };

        gatus.dbPath = lib.mkOption {
          type = lib.types.str;
          default = "/var/lib/private/gatus/gatus.db";
          description = "Host path to the gatus sqlite DB (DynamicUser hides /var/lib/gatus behind /var/lib/private on the host)";
        };

        forgejo.dbPath = lib.mkOption {
          type = lib.types.str;
          default = "/var/lib/forgejo/data/forgejo.db";
          description = "Host path to the forgejo sqlite DB (read readonly for mirror sync staleness)";
        };

        monitor365.stateDir = lib.mkOption {
          type = lib.types.str;
          default = "/var/lib/monitor365-server";
          description = "Directory containing monitor365.duckdb (used for buffer-pressure metrics)";
        };
      };

      config = lib.mkIf cfg.enable {
        # Auto-disable collectors that target resources not present on this host.
        # These use mkDefault so user configuration can override.
        services.system-health =
          (lib.optionalAttrs (options ? services.monitor365-server) {
            collectMonitor365 = lib.mkDefault (config.services.monitor365-server.enable or false);
            monitor365.stateDir = lib.mkDefault (
              config.services.monitor365-server.stateDir or "/var/lib/monitor365-server"
            );
          })
          // (lib.optionalAttrs (options ? services.signoz) {
            collectSignozRules = lib.mkDefault (config.services.signoz.enable or false);
            signoz.port = lib.mkDefault (config.services.signoz.settings.queryService.port or 8080);
          })
          // (lib.optionalAttrs (options ? services.gatus) {
            collectGatusHealth = lib.mkDefault (config.services.gatus.enable or false);
          })
          // (lib.optionalAttrs (options ? services.forgejo) {
            collectForgejoMirrors = lib.mkDefault (config.services.forgejo.enable or false);
            collectPmaCommits = lib.mkDefault (config.services.projects-management-automation.enable or false);
            forgejo.dbPath = lib.mkDefault (config.services.forgejo.stateDir + "/data/forgejo.db");
          })
          // (lib.optionalAttrs (options ? services.dns-blocker) {
            collectDnsblockdStats = lib.mkDefault (config.services.dns-blocker.enable or false);
            dnsblockdStatsPort = lib.mkDefault (config.services.dns-blocker.statsPort or 9090);
          })
          // (lib.optionalAttrs (options ? services.pocket-id) {
            collectPocketIdBusy = lib.mkDefault (config.services.pocket-id.enable or false);
          })
          // (lib.optionalAttrs (options ? services.zramSwap) {
            collectZram = lib.mkDefault (config.services.zramSwap.enable or false);
          });

        systemd = {
          tmpfiles.rules = [
            (mkStateDir textfileDir "1777" "nobody" "nogroup")
          ];

          services.system-health-metrics = {
            description = "System health metrics collector for node_exporter textfile";
            inherit onFailure;
            serviceConfig = lib.mkMerge [
              (harden {
                # 4G (2026-12-10, was 256M raised 2026-09-19 from 128M): the
                # collector's 13 journalctl scans charge their PAGE CACHE to
                # this cgroup; under a small budget the kernel reclaims
                # mid-scan and every run re-reads the journal cold from disk
                # (measured 2026-12-10: one 6h grep under 64M read 737 MiB
                # and timed out; at 4G the same query read 367 MiB cold and
                # 6 MiB warm — stability.md "Unit-budget thrash"). The heap
                # itself is small; the charge is reclaimable file cache, and
                # global pressure can still take it back.
                MemoryMax = "4G";
                # CAP_DAC_READ_SEARCH: the collector runs as root but harden{}
                # strips all caps — without this it cannot traverse forgejo's
                # 0700 stateDir to read the mirror-sync sqlite (the -r gate
                # silently fail-closes system_forgejo_mirror_scrape_errors=1,
                # 2026-08-22). Same pattern as atticd-storage-dir.
                # CAP_FOWNER: sticky-dir rename over a foreign-owned prom
                # (mail-relay 2026-09-02..06 class).
                CapabilityBoundingSet = "CAP_DAC_READ_SEARCH CAP_FOWNER";
              })
              (serviceOneshotDefaults { })
              {
                Type = "oneshot";
                ExecStart = lib.getExe systemHealthMetrics;
                ReadWritePaths = [ textfileDir ];
                # Explicit ceiling (2026-08-31): the unbounded oomd journal
                # scan once wedged this collector for 11-28 min. Raised to
                # 5min on 2026-09-19 as the interim of the worst-case
                # section-sum fix (docs/todo/monitoring.md): the five journal
                # walks are now parallel and the per-service loops are
                # single-read (worst case ≈ max(60s) + loops),
                # but a full fork+exec storm on the QLC root can still push a
                # legitimate run past the old 3min ceiling — a killed run
                # wrote NO textfile (stale metrics + sev1 paging) while a
                # finished-but-slow run is strictly better. The collector
                # reaps its own SIGKILL corpses since this change.
                TimeoutStartSec = "5min";
              }
              # Boot-window demotion (2026-10-06): the first fire lands at
              # boot+30s — right when the desktop session is settling — and
              # its journal/fork storm on the QLC amplified the boot
              # IO storm (48s first-run measured 2026-10-06). BE/6 keeps it
              # yielding to everything foreground; steady-state runs are
              # unaffected (BFQ only reorders under contention).
              ioTier.background
            ];
          };

          timers.system-health-metrics = {
            wantedBy = [ "timers.target" ];
            timerConfig = {
              OnBootSec = "30s";
              OnUnitActiveSec = cfg.interval;
            };
          };

          # Fails loudly (systemctl --failed + notify-failure) when the LAN
          # NIC is absent — either at boot (PCIe vanish after hard crash,
          # 2026-08-22) or at runtime (the DAS USB link dropped the same
          # night while running). The Gatus check on system_lan_nic_present
          # is the alerting path; this unit makes the failure visible on the
          # host itself.
          services.lan-nic-watchdog = lib.mkIf (cfg.lanInterface != "") {
            description = "LAN NIC presence watchdog (fails when ${cfg.lanInterface} falls off the bus — power-cycle required)";
            inherit onFailure;
            serviceConfig = lib.mkMerge [
              (harden {
                MemoryMax = "32M";
              })
              (serviceOneshotDefaults { })
              {
                Type = "oneshot";
                ExecStart = lib.getExe lanNicWatchdog;
              }
            ];
          };

          timers.lan-nic-watchdog = lib.mkIf (cfg.lanInterface != "") {
            description = "Check LAN NIC presence every 10 minutes (first check 90s after boot)";
            wantedBy = [ "timers.target" ];
            timerConfig = {
              OnBootSec = "90s";
              OnUnitActiveSec = "10min";
            };
          };
        };

        # Service-integration registry entry: this module's own check
        # suite (moved verbatim from gatus-config.nix — every check
        # probes the collector's textfile metrics and is fail-closed on
        # collector death). Sub-gates (lanInterface/dasUsbPath/
        # monitoredUserManagers) ride the module's own options.
        services.integration = lib.optionalAttrs (options ? services.integration) {
          system-health = {
            inherit (cfg) enable;
            vHost.layer = "none";
            checks = [
              {
                name = "Monitor365 Server Crash Loop";
                group = "Monitoring";
                url = "http://localhost:${toString nodePort}/metrics";
                interval = "1m";
                conditions = [
                  "[STATUS] == 200"
                  "[BODY] == pat(*system_service_start_limit_hit{service=\"monitor365-server\"} 0*)"
                ];
                alert = "Monitor365 server hit start-limit — crash loop detected (DuckDB WAL corruption or OOM). Run: sudo systemctl reset-failed monitor365-server && sudo systemctl start monitor365-server";
              }
              {
                name = "Nix Daemon";
                group = "Monitoring";
                url = "http://localhost:${toString nodePort}/metrics";
                interval = "1m";
                conditions = [
                  "[STATUS] == 200"
                  "[BODY] == pat(*system_service_active{service=\"nix-daemon\"} 1*)"
                  "[BODY] == pat(*system_service_start_limit_hit{service=\"nix-daemon\"} 0*)"
                ];
                alert = "Nix daemon down or in start-limit crash-loop — ALL nix operations fail with 'Connection refused'. Likely killed by systemd-oomd during a build. Fix: sudo systemctl reset-failed nix-daemon && sudo systemctl start nix-daemon";
              }
              {
                name = "PMA Service";
                group = "Monitoring";
                url = "http://localhost:${toString nodePort}/metrics";
                interval = "2m";
                conditions = [
                  "[STATUS] == 200"
                  "[BODY] == pat(*system_service_active{service=\"projects-management-automation\"} 1*)"
                ];
                alert = "Projects Management Automation daemon down — automated project tracking stopped. Check: journalctl -u projects-management-automation -n 50";
              }
              {
                name = "PMA CPU Death-Loop";
                group = "Monitoring";
                url = "http://localhost:${toString nodePort}/metrics";
                interval = "2m";
                conditions = [
                  "[STATUS] == 200"
                  "[BODY] == pat(*system_service_cpu_over_threshold{service=\"projects-management-automation\"} 0*)"
                ];
                alert = "PMA CPU exceeds 150% sustained — likely a commit death-loop. The service is technically 'active' but burning CPU. Check: journalctl -u projects-management-automation -n 50. Consider: sudo systemctl restart projects-management-automation";
              }
              {
                name = "PMA Memory Pressure";
                group = "Monitoring";
                url = "http://localhost:${toString nodePort}/metrics";
                interval = "2m";
                conditions = [
                  "[STATUS] == 200"
                  "[BODY] == pat(*system_service_memory_over_threshold{service=\"projects-management-automation\"} 0*)"
                ];
                alert = "PMA cgroup memory exceeds 90% of its MemoryMax (16G) — a legitimate repo-discovery scan rides MemoryHigh=12G, so this alert means the hard OOM-kill ceiling is in reach. Check: systemctl status projects-management-automation and system_service_memory_bytes in the textfile collector. Full narrative: docs/crash-analysis-2026-08-09.md";
              }
              {
                name = "Memcg OOM Collector";
                group = "Monitoring";
                url = "http://localhost:${toString nodePort}/metrics";
                interval = "5m";
                # Fail-closed presence contract for the kernel memcg-OOM
                # counter (freeze-#28 class): scrape failure or a missing
                # total fails the check; kill COUNTS are forensic — no
                # value alert here (a kill is per-incident evidence, and the
                # owning service's own memory checks page on the cause).
                # A storm timeout (walk status 124) replays the last good
                # capture for up to 7200s (2026-12-11): the check fails once
                # no scan completed inside that budget.
                conditions = [
                  "[STATUS] == 200"
                  "[BODY] == pat(*\nsystem_memcg_oom_scrape_errors 0\n*)"
                  "[BODY] == pat(*\nsystem_memcg_oom_kills_total_24h *\n*)"
                ];
                alert = "The kernel memcg-OOM collector is broken (scrape error or missing total) — per-memcg kill attribution during freezes goes dark. Check: journalctl -u system-health-metrics -n 30, journalctl -k --since -24h --grep CONSTRAINT_MEMCG for raw evidence.";
              }
              {
                name = "PMA Commit Health";
                group = "Monitoring";
                url = "http://localhost:${toString nodePort}/metrics";
                interval = "5m";
                # Anchored forms (real \n): value must sit at line start —
                # collector down or section disabled = metric absent = the
                # check fails fail-closed. Catches BOTH directions of the
                # 2026-08-22..09-02 blackout class: sustained commit
                # failures (dead provider, nothing landing) and sustained
                # heuristic fallbacks (work landing with degraded messages
                # because the whole AI provider chain is down).
                conditions = [
                  "[STATUS] == 200"
                  "[BODY] == pat(*\nsystem_pma_commit_scrape_errors 0\n*)"
                  "[BODY] == pat(*\nsystem_pma_commit_failures_over_threshold 0\n*)"
                  "[BODY] == pat(*\nsystem_pma_commit_fallbacks_over_threshold 0\n*)"
                  "[BODY] == pat(*\nsystem_pma_commit_fallback_ratio_over_threshold 0\n*)"
                  "[BODY] == pat(*\nsystem_flm_crash_trigger_pair_24h 0\n*)"
                ];
                alert = "PMA commits are failing or riding heuristic fallbacks — the auto-commit pipeline is degraded (2026-08-22..09-02: 11 days, ~3,800 failed commits on a dead AI provider, invisible to liveness). Failures: journalctl -u projects-management-automation --since -1h --grep 'commit failed'. Fallbacks: same with 'heuristic fallback'. The ratio flag fires at >=90% fallback share once 3+ commits/24h exist — the low-volume dead-LLM class the count thresholds miss. A nonzero system_flm_crash_trigger_pair_24h is the 2026-10-07 crash-trigger signature: a PMA generate request timed out (wrong consumer budget — OPENAI_TIMEOUT not effective) and flm coredumped in the same window (cancel-path heap crash). Correlate: journalctl -u fastflowlm --since -24h --grep 'code=dumped' against PMA deadline-exceeded lines, then check the deployed go-commit timeout wiring.";
              }
              {
                # journald staleness (2026-12-20; the 2026-08-18 freeze, the
                # same incident the PMA check above closed). Anchored value
                # legs: the tail read answered (or replayed a reading
                # younger than its budget) AND the newest entry is younger
                # than the threshold; an absent line fails closed. The
                # "SigNoz journald logs pipeline stale" check is the
                # indirect neighbour: it fires when INGESTION stops, this
                # one when the JOURNAL does.
                name = "Journald Stale";
                group = "Monitoring";
                url = "http://localhost:${toString nodePort}/metrics";
                interval = "5m";
                conditions = [
                  "[STATUS] == 200"
                  "[BODY] == pat(*\nsystem_journal_probe_errors 0\n*)"
                  "[BODY] == pat(*\nsystem_journal_stale 0\n*)"
                ];
                alert = "journald is frozen or its journal cannot be read: the newest journal entry is at least ${toString journalStaleThresholdSeconds}s old, or the tail read has failed for 30 minutes. Every journal-based check, the deploy evidence trail and the crash forensics are blind while it lasts (2026-08-18: frozen from 13:25:36 for hours, zero alerts). Check: journalctl -n 1 (does the newest entry move?), systemctl status systemd-journald, /proc/pressure/io. On this host the journal is never quiet for more than a minute (longest silent gap measured over 24h: 20.5 s), so a stale reading is never a quiet day. A frozen journald needs a restart from an owner shell: sudo systemctl restart systemd-journald.";
              }
              {
                name = "Enabled-but-Inactive Units";
                group = "Monitoring";
                url = "http://localhost:${toString nodePort}/metrics";
                interval = "5m";
                # The 2026-09-14 pool-dropout class: enabled daemons (bank-sync,
                # immich, paperless) sat INACTIVE the whole boot — INACTIVE is
                # not FAILED, so no existing check fired and the pool-dropout
                # ran 3h dark with every event-driven layer green. Anchored
                # forms: absence of the aggregate or a scrape error fails
                # closed; any nonzero count fires.
                conditions = [
                  "[STATUS] == 200"
                  "[BODY] == pat(*\nsystem_units_enabled_inactive *)"
                  "[BODY] != pat(*\nsystem_units_enabled_inactive [1-9]*)"
                  "[BODY] == pat(*\nsystem_units_enabled_inactive_scrape_errors 0\n*)"
                ];
                alert = "Enabled long-running unit(s) are INACTIVE — the pool-dropout class (an enabled daemon nobody started). Read system_unit_enabled_inactive{manager,unit} labels in :9400/metrics, then systemctl start <unit> (and find why the boot transaction skipped it — cancelled mount job, failed Requires, etc.)";
              }
              {
                name = "Unit Crash-Loop / Restart Churn";
                group = "Monitoring";
                url = "http://localhost:${toString nodePort}/metrics";
                interval = "5m";
                # The 2026-10-20..25 nsfw-classifier class: 239 restarts over
                # 5 days while EVERY alert layer stayed quiet — the aggregates
                # below existed in the textfile but nothing consumed them (and
                # the 2026-09-19 systemctl property-order swap had structurally
                # zeroed the fast flag since then). Anchored forms: absence of
                # either aggregate fails closed; any nonzero flag fires.
                # crash_loop = >=3 restarts within ONE 5-min collection
                # interval (fast loop); restart_churn = >=5 NRestarts since
                # the last explicit (deploy/manual) start — deploy restarts
                # reset NRestarts, so deploy churn cannot false-fire. Since
                # 2026-11-25 restart_churn ALSO requires a restart within
                # the trailing 60-min quiet window (active churn only): the
                # tq-agent-pool PSI entry gate refuses starts as designed
                # failures during IO storms, the 2026-11-25 post-crash storm
                # churned 26 restarts, and the cumulative-only flag then
                # failed this check for hours AFTER the pool recovered
                # (NRestarts resets only on reboot/explicit restart).
                conditions = [
                  "[STATUS] == 200"
                  "[BODY] == pat(*\nsystem_any_service_crash_loop 0\n*)"
                  "[BODY] == pat(*\nsystem_any_service_restart_churn 0\n*)"
                ];
                alert = "A monitored service is crash-looping — the 2026-10-20..25 nsfw class (239 restarts, 5 days, invisible to every layer). Attribution: grep 'system_service_crash_loop{.*} 1' and 'system_service_restart_churn{.*} 1' in :9400/metrics, then journalctl -u <service> -n 50. crash_loop = >=3 restarts in one 5-min interval; restart_churn = >=5 restarts since the last deploy/manual start with a new restart in the trailing 60 min (active churn; a storm-churned-but-recovered service — e.g. tq-agent-pool's PSI entry-gate refuse-refire — reads 0 once quiet).";
              }
              {
                name = "FastFlowLM NPU LLM";
                group = "Monitoring";
                # MUST NOT probe :52625 — every probe is a TCP connection =
                # permanent keepalive. Use the system-health metrics at
                # :9400 instead. Idle is healthy (model unloaded); only
                # failure + crash-loop alert.
                url = "http://localhost:${toString nodePort}/metrics";
                interval = "2m";
                conditions = [
                  "[STATUS] == 200"
                  "[BODY] == pat(*system_service_state_failed{service=\"fastflowlm\"} 0*)"
                  "[BODY] == pat(*system_service_start_limit_hit{service=\"fastflowlm\"} 0*)"
                ];
                alert = "FastFlowLM NPU LLM failed or in start-limit crash-loop — local commit-message generation unavailable. Check: journalctl -u fastflowlm -n 50, /dev/accel0 presence, /data/ai/models/fastflowlm contents";
              }
              {
                name = "FastFlowLM Memory Pressure";
                group = "Monitoring";
                url = "http://localhost:${toString nodePort}/metrics";
                interval = "2m";
                conditions = [
                  "[STATUS] == 200"
                  "[BODY] == pat(*system_service_memory_over_threshold{service=\"fastflowlm\"} 0*)"
                ];
                alert = "FastFlowLM cgroup memory exceeds 90% of its MemoryMax (40G) — the 21.6 GB model mmap'd from /data plus KV cache is reaching the OOM-kill ceiling. Check: flm-loaded models, /data/ai/models/fastflowlm size, pma discovery worker count";
              }
            ]
            ++
              lib.optionals
                (
                  (config.services.system-health.enable or false)
                  && (config.services.system-health.lanInterface or "") != ""
                )
                [
                  {
                    name = "LAN NIC Present";
                    group = "Monitoring";
                    # 2026-08-22: after a hard crash the RTL8125 fell off the
                    # PCIe bus — PCI enumeration showed no 10ec:8125 at all,
                    # r8125 had nothing to probe, eno1 never got its static IP
                    # and SSH was dead until a second reboot. The metric is
                    # emitted by system-health whenever lanInterface is set, and
                    # this check is gated on the SAME condition — a host that
                    # watches no LAN NIC gets neither metric nor check (no
                    # phantom 1). If this fires, a warm
                    # reboot is NOT reliable — power-cycle the machine.
                    url = "http://localhost:${toString nodePort}/metrics";
                    interval = "2m";
                    conditions = [
                      "[STATUS] == 200"
                      # pat() is a GLOB over the whole /metrics body and '!' is a LITERAL in
                      # filepath.Match (no negation syntax): the metric's HELP comment
                      # ("# HELP system_lan_nic_present 1 if ...") itself contains
                      # "system_lan_nic_present 1", so pat(*metric 1*) stays green when the
                      # value is 0. Assert the 0-value line is absent + the metric is present.
                      "[BODY] != pat(*system_lan_nic_present 0\n*)"
                      "[BODY] == pat(*\nsystem_lan_nic_present *)"
                    ];
                    alert = "LAN NIC (eno1 / RTL8125) is ABSENT from the bus — wired networking is DOWN (static IP + SSH unreachable). A warm reboot does NOT retrain it: POWER-CYCLE the machine (shut down, wait 10s, power on). Check: ls /sys/class/net/eno1, journalctl -k -b -1 | grep 10ec:8125, lspci | grep -i network";
                  }
                ]
            ++
              lib.optionals
                (
                  (config.services.system-health.enable or false)
                  && (config.services.system-health.dasUsbPath or "") != ""
                )
                [
                  {
                    name = "DAS USB Link";
                    group = "Monitoring";
                    # Root-cause alert for the single-USB-link DAS topology:
                    # all 4 external disks (2x pool Toshiba, buildcache SSD,
                    # spare btrfs SSD) sit behind /sys/bus/usb/devices/8-1.
                    # When the link drops, buildcache + pool + SSD checks all
                    # fire at once — this check names the CAUSE (2026-08-22:
                    # zero reconnect attempts for 22+ min). Anchored form is
                    # mandatory: the metric's HELP embeds "system_das_link_present 1".
                    url = "http://localhost:${toString nodePort}/metrics";
                    interval = "2m";
                    conditions = [
                      "[STATUS] == 200"
                      "[BODY] != pat(*system_das_link_present 0\n*)"
                      "[BODY] == pat(*\nsystem_das_link_present *)"
                    ];
                    alert = "DAS USB link (8-1) is DOWN — ALL external disks (pool members, buildcache, spare SSDs) vanished simultaneously. Software recovery is impossible without the link: physically reseat the DAS USB cable + enclosure power, then REBOOT (warm reboot may not re-enumerate). After boot: scripts/das-link-recovery-check.sh, verify findmnt /mnt/pool and /mnt/buildcache, e2fsck decision for buildcache. Runbook: AGENTS.md 'DAS USB link' section.";
                  }
                ]
            ++ lib.optionals (config.services.system-health.enable or false) [
              {
                name = "System Profile Anchor";
                group = "Monitoring";
                # Manual activations (switch-to-configuration outside
                # `nix run .#deploy` — banned; 2026-08-18 google-sync
                # crash-loop, 2026-08-22 hand-activated XFS migration) leave
                # /run/current-system anchored to NO numbered profile: a
                # reboot silently reverts to the last real generation and
                # nothing warns. 0 = revert-on-reboot risk. Emitted
                # unconditionally by system-health (fail-closed) and the
                # anchored form is mandatory: the HELP embeds
                # "system_current_system_profiled 1".
                url = "http://localhost:${toString nodePort}/metrics";
                interval = "2m";
                conditions = [
                  "[STATUS] == 200"
                  "[BODY] != pat(*system_current_system_profiled 0\n*)"
                  "[BODY] == pat(*\nsystem_current_system_profiled *)"
                ];
                alert = "The RUNNING system is not anchored to any numbered nix profile generation — it was activated manually (banned pattern; deploy.sh post-switch steps and the profile/boot-entry trail are missing). A REBOOT WILL REVERT the machine to the last real generation. Fix: run `nix run .#deploy` NOW to persist the current config. Check: readlink /run/current-system vs ls /nix/var/nix/profiles/";
              }
              {
                name = "Boot Generation Freshness";
                group = "Monitoring";
                # The crash3 stale-boot class (a rollback generation ran for
                # days) and the 2026-09-07 stuck-boot class: the machine
                # BOOTED a generation older than the newest numbered profile
                # that already existed at boot time (stale bootloader
                # default, rollback boot). The reference is the newest
                # PRE-boot generation, not the newest overall: every deploy
                # installs a newer generation live, and the newest-overall
                # form paged ~15 min after EVERY deploy until the next reboot
                # (2026-11-24 21:53). The exit-4 class (current-system outside
                # every numbered profile) is System Profile Anchor's, not this
                # check's. 0 = booted older than the newest pre-boot profile.
                url = "http://localhost:${toString nodePort}/metrics";
                interval = "5m";
                conditions = [
                  "[STATUS] == 200"
                  "[BODY] != pat(*system_booted_is_newest_profile 0\n*)"
                  "[BODY] == pat(*\nsystem_booted_is_newest_profile *)"
                ];
                alert = "The machine BOOTED a nix generation older than the newest profile generation that already existed at boot time: a stale bootloader default or rollback boot (the crash3 days-long stale-boot + 2026-09-07 stuck-boot class). Deploys since the boot do not count. Check: `readlink -f /run/booted-system` vs `ls -lt /nix/var/nix/profiles/system-*-link | head -3`, and `bootctl list` for the default entry; run `nix run .#pre-reboot-check` BEFORE any reboot.";
              }
              {
                name = "Memory Emergency Guard";
                group = "Monitoring";
                # The 2026-08-22 freezes: #1 (00:27) zram 100% full made
                # flm's 25 GB model unevictable; #2 (05:49) the guard tripped
                # 7x but flm's activation socket re-woke it via the
                # alert→enricher feedback loop, and the final refault-thrash
                # freeze (PSI some avg10 >50%, MemAvailable still >=10%) fell
                # between the guard's thresholds AND between its 60 s ticks.
                # The guard now ALSO stops fastflowlm.socket on trip (restores
                # it once memory recovers), trips on PSI>=40% AND zram>=80%,
                # and ticks every 30 s. This check alerts when the guard
                # FIRED (within the last 30 min) or died (absent metrics).
                url = "http://localhost:${toString nodePort}/metrics";
                interval = "2m";
                conditions = [
                  "[STATUS] == 200"
                  "[BODY] == pat(*memory_emergency_guard_avail_percent*)"
                  "[BODY] == pat(*memory_emergency_guard_last_trip_recent 0*)"
                  # Churn suppression (2026-09-14 Zone 6 storm: 14 trips paged
                  # Discord ~every 10 min all day — per-trip pings ARE the
                  # fatigue). During a storm (>=6 trips/hour) this check goes
                  # quiet and the 'Memory Guard Trip Churn' escalation speaks
                  # for the whole storm instead — one Gatus episode = one
                  # message until the churn drains.
                  "[BODY] != pat(*\nmemory_emergency_guard_churn_mode 1\n*)"
                  "[BODY] == pat(*\nmemory_emergency_guard_churn_mode *)"
                ];
                alert = "Memory emergency guard TRIPPED (or the guard died): the machine entered a pre-freeze zone (low MemAvailable, near-full zram, PSI refault thrash, episodic memory stall, or sustained I/O stall with disk-busy corroboration) and FastFlowLM + its activation socket + the resumable I/O churn units (btrbk/balance/scrub) were force-stopped. The socket auto-restores once memory recovers AND sustained io PSI drains below the restore bar (restoreIoSomeAvg60ThresholdPercent, 20); until then LLM clients get connection-refused by design. If memory_emergency_guard_churn_mode is 1 this alert is SUPPRESSED (see 'Memory Guard Trip Churn'). Check: journalctl -u memory-emergency-guard -n 30, memory_emergency_guard_{avail,zram_fill,psi_some_avg10,io_psi_some_avg60}_percent in the textfile collector, what is holding RAM (ps aux --sort=-%mem | head)";
              }
              {
                name = "Memory Guard Trip Churn";
                group = "Monitoring";
                # The escalation half of the Zone 6 alert-fatigue fix
                # (2026-09-14_13-54 §f.9/12): the per-trip check above is
                # suppressed while churn_mode 1, and THIS check is the single
                # storm-level signal. Gatus episodes give the cooldown for
                # free: one message when the storm starts, the next only on
                # resolve + re-enter (no per-trip repeats). This REPLACES the
                # raw trip pings as the "something keeps tripping" signal —
                # it carries the escalation context the individual trips
                # lacked.
                url = "http://localhost:${toString nodePort}/metrics";
                interval = "2m";
                conditions = [
                  "[STATUS] == 200"
                  "[BODY] != pat(*\nmemory_emergency_guard_churn_mode 1\n*)"
                  "[BODY] == pat(*\nmemory_emergency_guard_churn_mode *)"
                ];
                alert = "Memory guard TRIP CHURN (>=6 trips in the last hour — the 2026-09-14 Zone 6 storm class; per-trip Discord pings are suppressed while this is active, this is the ONLY storm alert): zone 6: rank by io.pressure, not by IO-TOP bytes. Zones 1-5: a repeating trip→restore→re-trip loop is burning the restore budget and the machine is in a sustained storm. This is one message for the whole storm, NOT one per trip. Check, in order: (0) rank cgroups by io.pressure some avg60 (docs/agents/stability.md, IO-PSI attribution step 0): a terminal scope high in that list with io_uring fds and no D-state thread is the completion-wait phantom, which io.stat never names because it moves no bytes; (1) memory_emergency_guard_zone_trips_last_hour — which zone dominates; (2) the guard's per-trip io.stat attribution lines: journalctl -u memory-emergency-guard --since -2h | grep -E 'IO-TOP [(]trip|top io since' (IO-TOP ranks cgroups by bytes, zram swap-out included: its top mover is not necessarily the stalled task); (3) whether the sev1 desktop notify-tier churn context actually fired: journalctl -u sev1-bridge --since -2h | grep -i churn (it gates at >=2 trips/hour — if absent, the bridge is dead and Discord is the only channel); (4) restore state: memory_emergency_guard_restore_capped / trips_last_hour. Do NOT chase individual trips — shed the load the io.pressure ranking names, or wait for the drain (churn_mode returns to 0 and this alert resolves).";
              }
              {
                name = "Memory Guard Load-Bearing";
                group = "Monitoring";
                # The per-boot escalation half (2026-10-25, task queue
                # §f.10): churn_mode covers the HOUR-scale re-trip loop;
                # this covers a whole BOOT of repeated containment
                # (freeze-#7 ran 432 trips/boot). One notify when the boot
                # crosses the threshold, one Gatus episode = one message
                # until the boot's trips fall back under it — the guard is
                # doing its job, but the DRIVER needs a root-cause.
                url = "http://localhost:${toString nodePort}/metrics";
                interval = "5m";
                conditions = [
                  "[STATUS] == 200"
                  "[BODY] == pat(*\nmemory_emergency_guard_load_bearing *)"
                  "[BODY] != pat(*\nmemory_emergency_guard_load_bearing 1\n*)"
                ];
                alert = "Memory guard is LOAD-BEARING this boot: memory_emergency_guard_trips_this_boot crossed the per-boot threshold — the guard has repeatedly rescued the boot instead of one bounded event (the 2026-09-28 storm ran 432 trips/boot). Containment is working; the STORM DRIVER is the defect. Check, in order: (1) memory_emergency_guard_trips_this_boot + zone_trips_last_hour — which zone dominates; (2) the guard's per-trip io.stat attribution: journalctl -u memory-emergency-guard --since -4h | grep -E 'IO-TOP [(]trip|top io since'; (3) current PSI/memory regime vs the trip thresholds. Do not restart the guard — find and shed the driver load it keeps stopping.";
              }
              {
                name = "Memory Guard Sustained Storm";
                group = "Monitoring";
                # The multi-hour middle tier (2026-10-28 §7.1c, plan M20):
                # churn covers the >=6/h SPIKE, load-bearing the per-boot
                # TOTAL — this covers the slow burn: >=2 trips/h held
                # CONTINUOUSLY for >=2h, or >=20 trips this boot (every
                # freeze #33-#37 boot sat in this band for 11-25 h).
                # One episode = one message until the stretch breaks.
                url = "http://localhost:${toString nodePort}/metrics";
                interval = "5m";
                conditions = [
                  "[STATUS] == 200"
                  "[BODY] == pat(*\nmemory_emergency_guard_sustained_storm *)"
                  "[BODY] != pat(*\nmemory_emergency_guard_sustained_storm 1\n*)"
                ];
                alert = "Memory guard SUSTAINED STORM: >=2 trips/hour held continuously for >=2h (or >=20 trips this boot) — this is the freeze #33-#37 slow-burn class, not a spike and not yet load-bearing totals. The box has been storming for hours; containment is cycling. Check: (1) scripts/io-writer-attribution.sh — name the CURRENT driver (storm drivers rotate: battery -> rm -> pool-rescan -> classifier all seen 2026-10-28); (2) scripts/crash-triage.sh --boots 3 for the boot census; (3) whether the Zone-6 action split (ioPause) is deployed yet — if not, every one of these trips is still killing the LLM sockets for nothing.";
              }
              {
                name = "Memory Pressure Warning";
                group = "Monitoring";
                # The WARNING tier (2026-08-22): the CRITICAL check fired
                # 17s before the 05:49 freeze and 43min before the 00:27
                # one. some avg60 >= 20% = the storm FORMING — time to
                # look, shed load, or cancel heavy jobs while the machine
                # still responds. Alert-only by user decision: NO
                # automated action beyond the existing guard.
                url = "http://localhost:${toString nodePort}/metrics";
                interval = "1m";
                conditions = [
                  "[STATUS] == 200"
                  "[BODY] != pat(*node_psi_memory_warning 1\n*)"
                  "[BODY] == pat(*\nnode_psi_memory_warning *)"
                ];
                alert = "Sustained memory pressure WARNING — PSI some avg60 >= 20% for a full minute. The storm is forming (2026-08-22 freeze precursor profile). No action taken yet (alert-only by design). Check: heavy nix builds / VM tests / crush sessions running? node_psi_memory_some_avg60, system_cgroup_mem_bytes{...} top consumers. Consider stopping heavy jobs while the machine still responds.";
              }
              {
                name = "Crush Session Pressure";
                group = "Monitoring";
                # Admission-control monitor (2026-08-22 census: ~12
                # concurrent sessions were a major freeze contributor;
                # user decision: monitor-only). Anchored form mandatory —
                # the HELP text embeds the threshold semantics.
                url = "http://localhost:${toString nodePort}/metrics";
                interval = "5m";
                conditions = [
                  "[STATUS] == 200"
                  "[BODY] != pat(*system_crush_sessions_over_threshold 1\n*)"
                  "[BODY] == pat(*\nsystem_crush_sessions_over_threshold *)"
                ];
                alert = "Crush agent session pressure: more than 6 concurrent crush sessions detected (2026-08-22 freeze census ran ~12 = 52 crush + 50 bun processes as a major memory consumer). Monitor-only by decision — consider closing idle sessions (`crush` TUIs left open), or wrap heavy work in heavy-job.";
              }
              {
                name = "SEV1 Escalation Bridge";
                group = "Monitoring";
                # The local escalation path (fullscreen overlay + DMS
                # notification) for guard-trip/guard-dead/infra-criticals.
                # This check guards the GUARD of the human loop: if the
                # bridge dies, criticals still reach Discord (gatus) but
                # the desktop overlay/notification path is dead. The
                # overlay self-expires after 2 min without bridge
                # refreshes, so a dead bridge cannot stick an overlay.
                # Tiered since 2026-08-31 (hardened 2026-09-02: NO memory
                # condition may overlay; page is RESERVED with no current
                # emitter): warn-tier conditions (infra hardware
                # criticals) show a static yellow banner ONCE and fire
                # this Discord alert; notify-tier (memory/meta) fire the
                # alert only. sev1_bridge_page_alerts_active distinguishes
                # tiers at the metrics level.
                url = "http://localhost:${toString nodePort}/metrics";
                interval = "2m";
                conditions = [
                  "[STATUS] == 200"
                  "[BODY] == pat(*\nsev1_bridge_runs_total *)"
                  "[BODY] != pat(*sev1_bridge_alerts_active [1-9]\n*)"
                ];
                alert = "SEV1 escalation bridge problem: either the bridge died (desktop escalation for criticals is DOWN — Discord still works) or SEV1 conditions are ACTIVE. Warn-tier (infra hardware criticals: DAS link, LAN NIC, btrfs critical) = a static yellow banner shows ONCE on the desktop + this Discord alert. Notify-tier (ALL memory conditions, SYSTEM MONITORING STALE, zram critical) = notification + this Discord alert only, NO overlay BY DESIGN (2026-09-02: high memory must never flash the screen). Check: journalctl -u sev1-bridge -n 30, cat /run/systemnix/sev1/alert (line 4 = severity).";
              }
              {
                name = "SEV1 Bridge Fresh";
                group = "Monitoring";
                # Phantom-green class (2026-12-08): sev1-bridge.service
                # rewrites sev1-bridge.prom on every 10 s run and
                # node_exporter serves the last content forever, so the
                # "SEV1 Escalation Bridge" presence check above cannot
                # see a dead bridge: from 2026-11-07 to 2026-12-07 the
                # deployed script crashed on every run whenever the guard
                # prom file was absent (it never fired on this host), and
                # a VM run found it, not an alert. This watches the
                # system-health mtime composite of that textfile: 0 = no
                # rewrite for 180 s (18 missed runs), i.e. a dead bridge.
                url = "http://localhost:${toString nodePort}/metrics";
                interval = "2m";
                conditions = [
                  "[STATUS] == 200"
                  "[BODY] != pat(*system_sev1_bridge_metrics_fresh 0\n*)"
                  "[BODY] == pat(*\nsystem_sev1_bridge_metrics_fresh *)"
                ];
                alert = "sev1-bridge metrics are FROZEN (no rewrite within 180s = 18 missed 10s runs): the local escalation path is DOWN (bridge crash-looped, wedged, or its timer died). The desktop overlay and the DMS notification for criticals no longer fire or refresh, while Discord alerts still work. The presence check above cannot see this because node_exporter serves the last textfile content forever. Check: systemctl status sev1-bridge.timer, journalctl -u sev1-bridge -n 30.";
              }
              {
                name = "Hermes Agent Gateway";
                group = "Monitoring";
                # No HTTP probe: the gateway's only listener is Discord/
                # platform webhooks, not a health endpoint. Unit-state
                # metrics from system-health are the liveness signal
                # (fail-closed: absent metrics fail the pat()s).
                url = "http://localhost:${toString nodePort}/metrics";
                interval = "2m";
                conditions = [
                  "[STATUS] == 200"
                  "[BODY] == pat(*system_service_state_failed{service=\"hermes\"} 0*)"
                  "[BODY] == pat(*system_service_start_limit_hit{service=\"hermes\"} 0*)"
                ];
                alert = "Hermes agent gateway failed or in start-limit crash-loop — Discord bot and AI gateway are DOWN. Check: journalctl -u hermes -n 50 (ExecStartPre perms/migration, upstream connectivity, config errors)";
              }
              {
                name = "Hermes Memory Pressure";
                group = "Monitoring";
                url = "http://localhost:${toString nodePort}/metrics";
                interval = "5m";
                conditions = [
                  "[STATUS] == 200"
                  "[BODY] == pat(*system_service_memory_over_threshold{service=\"hermes\"} 0*)"
                ];
                alert = "Hermes cgroup memory exceeds 90% of its MemoryMax (24G) — PyTorch/ROCm mappings plus active agent sessions are reaching the OOM-kill ceiling. Check: journalctl -u hermes -n 50, active sessions, /home/hermes growth";
              }
              {
                name = "Service Restart Metrics";
                group = "Monitoring";
                url = "http://localhost:${toString nodePort}/metrics";
                interval = "5m";
                conditions = [
                  "[STATUS] == 200"
                  "[BODY] == pat(*system_service_nrestarts*)"
                ];
                alert = "Service restart metrics not being collected — systemd health monitoring disabled";
              }
              {
                name = "GPUActive Memory Threshold";
                group = "Monitoring";
                url = "http://localhost:${toString nodePort}/metrics";
                interval = "1m";
                conditions = [
                  "[STATUS] == 200"
                  "[BODY] == pat(*system_gpu_active_over_threshold 0*)"
                ];
                alert = "GPUActive exceeds 60G — GTT buffer objects consuming excessive RAM. Check /proc/meminfo GPUActive. Risk of OOM cascade on Strix Halo (GTT-first: with the 1 GiB carveout ALL GPU memory is shared system RAM).";
              }
              {
                name = "User Slice Memory";
                group = "Monitoring";
                url = "http://localhost:${toString nodePort}/metrics";
                interval = "1m";
                conditions = [
                  "[STATUS] == 200"
                  "[BODY] == pat(*system_user_slice_memory_over_threshold 0*)"
                ];
                alert = "user-1000.slice memory exceeds ${toString userSliceAlertGiB}G (90% of its MemoryHigh=${userSliceMemoryHighRaw}). Throttling starts at ${userSliceMemoryHighRaw}, hard kill at ${userSliceMemoryMaxRaw}. Desktop + crush-agent sessions legitimately use 40-60G; act only if PSI/zram also degrade (memory-emergency-guard owns real pressure).";
              }
              {
                name = "Monitor365 Buffer Pressure";
                group = "Monitoring";
                url = "http://localhost:${toString nodePort}/metrics";
                interval = "5m";
                conditions = [
                  "[STATUS] == 200"
                  "[BODY] == pat(*system_monitor365_buffer_pressure 0*)"
                ];
                alert = "Monitor365 server cgroup memory pressure: usage >= ${toString monitor365MemPressurePct}% of memory.max or an OOM kill this boot. Budget since 2026-12-27: 2GB DuckDB limit, MemoryHigh 3G / MemoryMax 4G (16GB DB, 2.5M rows). Under sustained pressure, inspect memory.events max/oom_kill before raising MemoryMax.";
              }
              {
                name = "CPU Runaway (Any Service)";
                group = "Monitoring";
                url = "http://localhost:${toString nodePort}/metrics";
                interval = "5m";
                conditions = [
                  "[STATUS] == 200"
                  "[BODY] == pat(*system_any_service_cpu_over_threshold 0*)"
                ];
                alert = "A monitored service exceeds 150% average CPU — possible busy-loop or runaway. Check: curl localhost:9400/metrics | grep cpu_over_threshold | grep ' 1$'";
              }
              {
                name = "/tmp TmpFS Usage";
                group = "Monitoring";
                url = "http://localhost:${toString nodePort}/metrics";
                interval = "5m";
                conditions = [
                  "[STATUS] == 200"
                  "[BODY] == pat(*system_tmpfs_tmp_over_threshold 0*)"
                ];
                alert = "/tmp tmpfs exceeds 80% (~38 GiB of 48 GiB cap) — runaway build or temp file accumulation. Check: du -sh /tmp/* | sort -rh | head";
              }
              {
                name = "DNS Blocker Stats API Fresh";
                group = "Infrastructure";
                url = "http://localhost:${toString nodePort}/metrics";
                interval = "5m";
                # Anchored forms: the \n MUST reach gatus as a real newline
                # (single-backslash in this double-quoted nix string) —
                # presence-of-1 at line start + not-0 keep the check
                # fail-closed through probe absence (collector down =
                # metric absent = both conditions fail = alert fires).
                conditions = [
                  "[STATUS] == 200"
                  "[BODY] != pat(*system_dnsblockd_metrics_fresh 0\n*)"
                  "[BODY] == pat(*\nsystem_dnsblockd_metrics_fresh 1*)"
                ];
                alert = "dnsblockd :9090 stats API is wedged or unreachable while the DNS resolver may still be healthy (2026-08-27 class). Recovery runbook: sudo systemctl restart dnsblockd — for a goroutine dump FIRST, see scripts/dnsblockd-goroutine-dump.sh (root).";
              }
              {
                name = "Local DNS System Resolver";
                group = "Infrastructure";
                url = "http://localhost:${toString nodePort}/metrics";
                interval = "5m";
                # Anchored forms: the \n MUST reach gatus as a real newline
                # (single-backslash in this double-quoted nix string) —
                # presence-of-1 at line start + not-0 keep the check
                # fail-closed through probe absence (collector down =
                # metric absent = both conditions fail = alert fires).
                conditions = [
                  "[STATUS] == 200"
                  "[BODY] != pat(*system_local_dns_resolves 0\n*)"
                  "[BODY] == pat(*\nsystem_local_dns_resolves 1*)"
                ];
                alert = "System resolver cannot resolve *.home.lan — /etc/resolv.conf drifted off 127.0.0.1 (dnsblockd bypassed) while the direct :53 probe stays green (2026-09-02 class: manual resolv.conf edit to 1.1.1.1 during a NIC outage killed local DNS for ~10h and blocked deploys). Fix: restore 'nameserver 127.0.0.1' first in /etc/resolv.conf (a deploy rewrites it via environment.etc), then find what wrote the file.";
              }
              {
                name = "fstrim Duration";
                group = "Filesystem";
                url = "http://localhost:${toString nodePort}/metrics";
                interval = "30m";
                conditions = [
                  "[STATUS] == 200"
                  "[BODY] == pat(*system_fstrim_duration_over_threshold 0*)"
                ];
                alert = "fstrim took >30 min — possible SLC cache churn backlog or I/O contention. Check: journalctl -u fstrim -n 20, btrfs filesystem usage /";
              }
              {
                name = "Gatus Sustained Failures";
                group = "Monitoring";
                url = "http://localhost:${toString nodePort}/metrics";
                interval = "5m";
                conditions = [
                  "[STATUS] == 200"
                  "[BODY] == pat(*system_gatus_meta_scrape_errors 0*)"
                  "[BODY] == pat(*system_gatus_endpoints_in_error_long 0*)"
                  "[BODY] == pat(*system_gatus_results_stale 0*)"
                ];
                alert = "Gatus self-check failed: either endpoints have sustained failures (zero successes in retention), the result DB is stale (>15 min no writes = gatus wedged), or the meta-scrape itself errored (DB unreadable). Check: Gatus dashboard, journalctl -u gatus, /var/lib/private/gatus/gatus.db mtime.";
              }
              {
                name = "Gatus Chronic Red";
                group = "Monitoring";
                url = "http://localhost:${toString nodePort}/metrics";
                interval = "15m";
                # SEPARATE from Gatus Sustained Failures (which owns zero-
                # successes-in-retention + staleness): this is the ESCALATION
                # signal for a red nobody acted on — endpoint still reporting,
                # zero successes in 24h. Deliberately 15m interval + its own
                # alert episode so a chronic red pages as a PATTERN (mr-sync
                # Dashboard sat red 15 days, 2026-09-16..10-01) instead of
                # riding the per-flap 5m noise of the failing check itself.
                # POLARITY (house rule: conditions hold in the HEALTHY state):
                # healthy = count 0, so the value condition asserts 0 — and
                # because gatus pat() is a SUBSTRING match the count must be
                # anchored: a bare "checks 0" would also match a red 10
                # (…checks 10 contains no " 0" suffix… but …checks 0… inside
                # "100"? "checks 100" contains "checks 1" — no match — however
                # "\n" line-anchoring keeps a HELP-text lookalike or a future
                # sibling metric name from satisfying the value leg vacuously;
                # the mirror-image trap is the 2026-10-27 root-disk pat class).
                conditions = [
                  "[STATUS] == 200"
                  "[BODY] == pat(*system_gatus_chronic_red_checks 0\n*)"
                ];
                alert = "A Gatus check has been RED for over 24h without resolution (chronic-red escalation — the mr-sync Dashboard 15-days-unacted class). This is a pattern, not a flap: the underlying check has fired its own alerts repeatedly with nothing acted. Open the Gatus dashboard, find the culprit behind the non-zero count (each check's own alert carries the details), and either FIX it or make a deliberate mute decision — an unacted red for a day means the alert path or the triage loop is broken.";
              }
              {
                name = "Memory Events Thrash";
                group = "Monitoring";
                url = "http://localhost:${toString nodePort}/metrics";
                interval = "2m";
                conditions = [
                  "[STATUS] == 200"
                  "[BODY] == pat(*system_memory_events_any_high 0*)"
                ];
                alert = "A monitored service is thrashing against its MemoryMax ceiling (memory.events max > 100). Page-cache death-loop pattern (OOM-killer won't fire — page cache is reclaimable). Check: grep system_service_memory_events_high in /var/lib/prometheus-node-exporter/textfile_collectors/system_health.prom to identify which service.";
              }
              {
                name = "Root Disk Usage";
                group = "Filesystem";
                url = "http://localhost:${toString nodePort}/metrics";
                interval = "5m";
                conditions = [
                  "[STATUS] == 200"
                  "[BODY] == pat(*system_disk_usage_over_threshold 0*)"
                ];
                alert = "Root filesystem exceeds 85% usage — chronic disk fill issue. Check: du -sh /nix/store/* | sort -rh | head, nix-collect-garbage --delete-older-than 7d, btrfs filesystem usage /";
              }
              {
                name = "Service Crash Loop";
                group = "Monitoring";
                url = "http://localhost:${toString nodePort}/metrics";
                interval = "2m";
                conditions = [
                  "[STATUS] == 200"
                  "[BODY] == pat(*system_any_service_crash_loop 0*)"
                ];
                alert = "A monitored service is crash-looping (3+ restarts in 2 min). Check: curl localhost:9400/metrics | grep system_service_crash_loop | grep ' 1$'. Run: sudo systemctl reset-failed <svc> && sudo systemctl start <svc>";
              }
              {
                name = "Service Restart Churn";
                group = "Monitoring";
                url = "http://localhost:${toString nodePort}/metrics";
                interval = "5m";
                conditions = [
                  "[STATUS] == 200"
                  "[BODY] == pat(*system_any_service_restart_churn 0*)"
                ];
                alert = "A monitored service accumulated 5+ automatic restarts since its last explicit start — a slow crash-churn that never trips the 3-in-2min loop detector (e.g. hermes exit-75 drain chains). Check: curl localhost:9400/metrics | grep system_service_restart_churn | grep ' 1$', then journalctl -u <svc> -n 50";
              }
              {
                name = "OOMD Kills";
                group = "Monitoring";
                url = "http://localhost:${toString nodePort}/metrics";
                interval = "2m";
                conditions = [
                  "[STATUS] == 200"
                  "[BODY] == pat(*system_oomd_kills_alert 0*)"
                  "[BODY] == pat(*system_oomd_kills_scrape_errors 0*)"
                ];
                alert = "systemd-oomd killed a process since last check (memory pressure OOM; check: journalctl -u systemd-oomd --grep 'Killed' -n 20 — the killed service may be in start-limit-hit state), OR the bounded oomd journal scan timed out (system_oomd_kills_scrape_errors=1; check: systemctl status system-health-metrics)";
              }
            ]
            ++
              lib.optionals
                (
                  (config.services.system-health.enable or false)
                  && config.services.system-health.monitoredUserManagers != [ ]
                )
                [
                  {
                    name = "User Unit Failures";
                    group = "Monitoring";
                    url = "http://localhost:${toString nodePort}/metrics";
                    interval = "2m";
                    conditions = [
                      "[STATUS] == 200"
                      "[BODY] == pat(*\nsystem_user_units_failed{*)"
                      "[BODY] != pat(*\nsystem_user_units_failed{*} [1-9]*)"
                      "[BODY] != pat(*\nsystem_user_units_scrape_errors{*} 1*)"
                    ];
                    alert = "A systemd USER unit is in failed state (2026-08-31: smart-audio sat dead in start-limit-hit the whole boot with nothing alerting), OR the user-manager query is wedged (scrape_errors=1). Check: systemctl --machine=lars@.host --user --failed --no-legend, then journalctl --user -u <unit> -n 50";
                  }

                ]
            ++
              lib.optionals
                (
                  (config.services.system-health.enable or false)
                  && (config.services.memory-emergency-guard.enable or false)
                )
                [
                  {
                    name = "Memory Guard Collector Fresh";
                    group = "Monitoring";
                    # 2026-09-15 gap: the "Memory Emergency Guard" check's
                    # presence pats can NEVER see a dead guard — node_exporter
                    # serves a textfile's last content forever, so a frozen
                    # .prom passes every pat. This check watches the
                    # system-health freshness composite (guard .prom mtime,
                    # threshold = sev1 staleGuardSeconds): 0 = the automated
                    # pre-freeze protection is DOWN.
                    url = "http://localhost:${toString nodePort}/metrics";
                    interval = "2m";
                    conditions = [
                      "[STATUS] == 200"
                      "[BODY] != pat(*system_memory_guard_metrics_fresh 0\n*)"
                      "[BODY] == pat(*\nsystem_memory_guard_metrics_fresh *)"
                    ];
                    alert = "memory-emergency-guard metrics are FROZEN (no rewrite within 300s) — the automated pre-freeze protection is DOWN (crash-looped, wedged, or its timer died). The desktop channel already got the sev1 MEMORY GUARD DEAD notify. Check: systemctl status memory-emergency-guard memory-emergency-guard.timer, journalctl -u memory-emergency-guard -n 30.";
                  }
                ]
            ++
              lib.optionals
                (
                  (config.services.system-health.enable or false)
                  && (config.services.thermal-pstate-guard.enable or false)
                )
                [
                  {
                    name = "Thermal Guard Collector Fresh";
                    group = "Monitoring";
                    # Freeze #29 census gap (2026-10-19): the guard's .prom
                    # freezes on guard death and node_exporter serves the last
                    # content forever, so the deep-throttle presence pats stay
                    # green while the guard is DEAD — #29's terminal storm
                    # starved it silent for 3h20m with zero thermal telemetry
                    # in the death window while the memory guard's equivalent
                    # freeze DID alarm. Same mtime-composite shape as the
                    # memory-guard check above (300s = 10 missed 30s ticks).
                    url = "http://localhost:${toString nodePort}/metrics";
                    interval = "2m";
                    conditions = [
                      "[STATUS] == 200"
                      "[BODY] != pat(*system_thermal_guard_metrics_fresh 0\n*)"
                      "[BODY] == pat(*\nsystem_thermal_guard_metrics_fresh *)"
                    ];
                    alert = "thermal-pstate-guard metrics are FROZEN (no rewrite within 300s) — the thermal pre-crash protection is DOWN (crash-looped, wedged, or its timer died). Terminal IO/thermal storms are the historical killer (freeze #29: 3h20m silent before the cut). Check: systemctl status thermal-pstate-guard thermal-pstate-guard.timer, journalctl -u thermal-pstate-guard -n 30.";
                  }
                ];
          };

          # Self-registration: the LAN NIC watchdog monitors its own unit
          # (unit declared above, gated on cfg.lanInterface != "" — the
          # registry enable mirrors that gate so a host without the
          # watchdog does not monitor a phantom unit).
          lan-nic-watchdog = {
            enable = cfg.lanInterface != "";
            vHost.layer = "none";
            monitored = true;
          };
        };
      };
    };
}
