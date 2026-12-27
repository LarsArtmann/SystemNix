{
  pkgs,
  lib,
  inputs,
  # Rendered ai-meter dashboard (services.ai-meter.dashboard): its
  # spend-rate and local-first queries are derived from the host's tables.
  # null when the ai-meter module is not imported; the project's own
  # renderer then still ships valid queries with no priced models.
  aiMeterDashboard ? null,
  # The five Hydra rules (services.hydra-ci) read gauges that only the
  # hydra-metrics collector writes, and each carries an or-absent branch,
  # so on a host without Hydra they would fire for good. The SigNoz module
  # passes whether that service is enabled there. The default is on: a
  # caller that says nothing ships them as before, and the query lint,
  # which reads this file as text, still sees them.
  hydraRules ? true,
  # The llama-reranker-down rule watches a unit that only exists when the
  # reranking leg is on (services.llama-rag.reranker.enable, on for hermes's
  # Mnemosyne memory since 2026-12-27). The SigNoz module passes the leg; the
  # default is on, so a caller that says nothing and the query lint, which
  # reads this file as text, still see the rule.
  rerankerRules ? true,
}:
let
  aiMeterDashboardSource =
    if aiMeterDashboard != null then
      toString aiMeterDashboard
    else
      inputs.ai-meter.lib.signoz.dashboard { costs = { }; };
  # SigNoz v5 alerting API payload.
  # op semantics (preserved from the legacy AND/AND_NOT operators):
  #   "above_or_equal" = alert when metric is at/above target (legacy "AND")
  #   "below"          = alert when metric drops strictly below target (legacy "AND_NOT")
  # v5 requires every rule to reference at least one notification channel.
  # Guard against mathematically vacuous conditions.
  #   target=0 + above_or_equal → fires when metric >= 0 → ALWAYS true for non-negative metrics
  #   target=0 + below          → fires when metric < 0  → NEVER true for non-negative metrics
  # Both are almost certainly bugs. See docs/agents/monitoring.md gotcha:
  # "SigNoz alert rule target=0 + above_or_equal = always firing".
  validateTarget =
    name: op: target:
    if target == 0 && op == "above_or_equal" then
      throw "mkRule: rule '${name}' has target=0 with op='above_or_equal' — always true for non-negative metrics. Use target=1 (at least one) or op='below' with target=1 (alert when value drops)."
    else if target == 0 && op == "below" then
      throw "mkRule: rule '${name}' has target=0 with op='below' — never true for non-negative metrics. Use target=1 with op='below' (alert when value drops below 1)."
    else
      true;

  mkRule =
    {
      name,
      description,
      query,
      step ? 300,
      op ? "above_or_equal",
      target,
      interval ? "5m",
      severity ? "critical",
    }:
    assert validateTarget name op target;
    pkgs.writeText "${lib.strings.sanitizeDerivationName name}-rule.json" (
      builtins.toJSON {
        alert = name;
        alertType = "METRIC_BASED_ALERT";
        ruleType = "promql_rule";
        version = "v5";
        inherit description;
        # Fired alerts carry annotations (not the top-level description, which
        # is UI-only). The Discord message template renders
        # .Annotations.description; $value is expanded at rule-eval time.
        # {{$value}} MUST have zero spaces inside the braces: SigNoz's
        # preprocessTemplate special-cases only the EXACT strings
        # {{$value}}/{{$threshold}}; "{{ $value }}" gets rewritten to
        # {{index .Labels "value"}} → renders empty.
        annotations = {
          description = "${description} (current: {{$value}})";
        };
        evalWindow = interval;
        frequency = interval;
        disabled = false;
        source = "RULE";
        condition = {
          compositeQuery = {
            queryType = "promql";
            panelType = "graph";
            queries = [
              {
                type = "promql";
                spec = {
                  name = "A";
                  inherit query step;
                };
              }
            ];
          };
          selectedQueryName = "A";
          inherit op target;
          matchType = "last";
        };
        labels = {
          inherit severity;
        };
        preferredChannels = [ "Discord Alerts" ];
      }
    );
in
{
  rules = {
    "signoz/rules/disk-full.json".source = mkRule {
      name = "Disk Space Critical (>90%)";
      description = "Disk usage above 90% on {{.Labels.fstype}} mounted at {{.Labels.mountpoint}}";
      query = ''(1 - (node_filesystem_avail_bytes{mountpoint="/"} / node_filesystem_size_bytes{mountpoint="/"})) * 100'';
      target = 90;
    };
    # /data usage tiers (2026-10-25, SUPERB T19/F67): the root-disk rule
    # above pins mountpoint="/" — the 1.1T QLC /data (ai models, Steam,
    # gcs-staging; the +76G/17h burst class) had NO alarm at any threshold.
    # WARN at 85 / CRITICAL at 90 (the storage.md watch row's action
    # threshold). Live 2026-10-25 at rule-landing: 66.7% used (345 GiB free
    # — ~190 GiB reclaimed since the 2026-10-11 watch baseline of 85.0%);
    # the rule arrives GREEN and fires only if the burst class returns.
    "signoz/rules/data-usage-warn.json".source = mkRule {
      name = "/data Usage Warning (>85%)";
      description = "/data usage above 85% — the +76G/17h ai-burst class returning past the 2026-10-11 baseline. Growth attribution: du -sb /data/ai /data/SteamLibrary /data/gcs-staging vs the storage.md watch-row baseline";
      query = ''(1 - (node_filesystem_avail_bytes{mountpoint="/data"} / node_filesystem_size_bytes{mountpoint="/data"})) * 100'';
      target = 85;
      severity = "warning";
    };
    "signoz/rules/data-usage-critical.json".source = mkRule {
      name = "/data Usage Critical (>90%)";
      description = "/data usage above 90% — the storage.md watch row's ACTION threshold (reclaim now: /data/docker residue ~15.5G owner-gated, ai-burst attribution, Steam compatdata). Disk-full here kills classifier model loads and flm cold loads mid-read";
      query = ''(1 - (node_filesystem_avail_bytes{mountpoint="/data"} / node_filesystem_size_bytes{mountpoint="/data"})) * 100'';
      target = 90;
    };
    # Per-host 5xx rate (2026-10-25 caddy edge plan M4; G3 answered by the
    # execute-everything directive — defaults documented, owner-tunable):
    # any vHost serving 5xx at >=0.1/s (6/min) over the 5m eval window fires.
    # The code label lives ONLY on the histogram families (source-verified
    # against modules/caddyhttp/metrics.go: requests_total carries
    # server/handler[/host], never code) — the request-duration histogram's
    # dotted .count is the per-host 5xx source. host!~"_other" excludes
    # per_host's cardinality-overflow bucket. Warning severity: a single
    # retrying client can sustain 0.1/s on a small vHost — tune before paging.
    "signoz/rules/caddy-per-host-5xx.json".source = mkRule {
      name = "Caddy Per-Host 5xx Rate High";
      description = "vHost {{.Labels.host}} is serving 5xx at >=0.1/s (6/min) over 5m — dead or failing backend behind the edge";
      # SigNoz's PromQL parser rejects unquoted dotted metric names — the
      # {__name__="..."} matcher form is the store-proven convention (same
      # shape the dashboard's latency panel has used since it shipped).
      query = ''sum by (host) (rate({__name__="caddy_http_request_duration_seconds.count",code=~"5..",host!~"_other"}[5m]))'';
      target = 0.1;
      severity = "warning";
    };
    # F3.1d crit leg (federation plan 2026-11-16 00-37): the primary's
    # forwarder failing repeatedly means replication is NOT progressing —
    # dead peer, key mismatch, or atomic gap rejections. Wire name carries
    # the exporter namespace double underscore (live-verified family style,
    # papdashboard__events_published_total). >5 failures per 5m: single
    # transient blips do not page, a dead peer (~30/min at the 2s poll)
    # fires within one window. The series itself only exists once the new
    # binary records its first error; it was expected-red only between the
    # evo-x2 primary deploy and the pbx-artmann replica deploy (landed
    # 2026-11-21), so a firing rule is a real replication outage.
    "signoz/rules/papdashboard-fed-errors.json".source = mkRule {
      name = "PapDashboard Federation Forward Failures";
      description = "papdashboard federation forwarder failing repeatedly (>5 in 5m) — the pbx replica is not accepting batches: peer down, key mismatch, or version-gap rejections. Check curl -s localhost:8088/api/health | jq .federation and journalctl -u papdashboard | grep -i fed; the pbx replica deploy landed 2026-11-21, so this is a real replication outage (docs/services/papdashboard.md, Federation incident triage)";
      query = "increase(papdashboard__fed_errors_total[5m])";
      target = 5;
      severity = "critical";
    };
    "signoz/rules/tmp-tmpfs-high.json".source = mkRule {
      name = "/tmp TmpFS Usage High (>80%)";
      description = "/tmp tmpfs usage above 80% (~38 GiB of 48 GiB cap) — runaway build or temp file accumulation risking exhaustion";
      query = "system_tmpfs_tmp_usage_percent";
      target = 80;
      severity = "warning";
    };
    "signoz/rules/cpu-sustained.json".source = mkRule {
      name = "CPU Sustained High (>90%)";
      description = "CPU usage above 90% for 15 minutes on {{.Labels.instance}}";
      query = ''100 - (avg by (instance) (rate(node_cpu_seconds_total{mode="idle"}[5m])) * 100)'';
      target = 90;
      severity = "warning";
    };
    "signoz/rules/memory-critical.json".source = mkRule {
      name = "Memory Critical (>90%)";
      description = "Memory usage above 90% on {{.Labels.instance}}";
      query = "(1 - (node_memory_MemAvailable_bytes / node_memory_MemTotal_bytes)) * 100";
      target = 90;
    };
    "signoz/rules/swap-critical.json".source = mkRule {
      name = "Swap Usage Critical (>80%)";
      description = "Swap usage above 80% on {{.Labels.instance}} — system under severe memory pressure, OOM cascade imminent";
      query = "(1 - (node_memory_SwapFree_bytes / node_memory_SwapTotal_bytes)) * 100";
      target = 80;
    };
    "signoz/rules/service-down.json".source = mkRule {
      name = "Systemd Service Failed";
      description = "Systemd unit {{.Labels.name}} is in failed state";
      # Per-unit series so the alert names the failing unit. The aggregate
      # node_systemd_units{state="failed"} has no name label — alerts from it
      # could not say WHICH unit failed.
      query = ''node_systemd_unit_state{state="failed"} == 1'';
      step = 60;
      target = 1;
      interval = "1m";
    };
    # Crush StopFailure recurrence (2026-10-29 crush-0990 plan T16): the
    # provider-error turn-ends that silently kill tq-agent-pool / crush-debug
    # runs are logged by the crush-config stop-failure-log hook and counted
    # by services.crush-events (crush_events_lines_total{file="provider-errors"}).
    # >=5 in 30m = a provider outage pattern, not a one-off retry. Warning
    # severity: attribution first (ai-meter metrics, provider status), page
    # only if it persists past investigation.
    "signoz/rules/crush-stop-failure.json".source = mkRule {
      name = "Crush Provider Errors Sustained";
      description = "{{.Labels.user}}: provider-error turn-ends (StopFailure) recurred in crush sessions — pool/headless runs are dying on provider errors. Attribution: ai-meter request metrics + the provider's status; tail ~/.local/state/crush/provider-errors.jsonl";
      query = ''sum by (user) (increase(crush_events_lines_total{file="provider-errors"}[30m]))'';
      step = 300;
      target = 5;
      severity = "warning";
    };
    "signoz/rules/gpu-thermal.json".source = mkRule {
      name = "GPU Thermal Throttling (>90°C)";
      description = "AMD GPU temperature above 90°C";
      # node_amdgpu_gpu_temp_celsius does not exist (0 series — node_exporter
      # exposes GPU temp only via hwmon). The hwmon chip label is
      # PCI-address-keyed and breaks silently when this box renumbers buses
      # after hard crashes — PROVEN AGAIN 2026-10-10: the chip moved
      # c5:00_0 -> c6:00_0 and the old ".*c5:00_0" selector returned 0 series
      # (only the ClickHouse fallback kept the rule alive that day). The regex
      # matches ANY discrete-GPU PCI chip shape (:cN:00_0) without matching
      # k10temp (00:18_x), nvme (nvme_nvmeN), or wifi (ieee80211_phy0) —
      # live-verified 2026-10-10: 1 series at 47°C while the old form
      # returned 0. The former ClickHouse OR-fallback
      # (Temperature_amdgpu_edge) is RETIRED 2026-10-12: verified 0 series
      # across a full 24h range (CH stopped emitting hwmon-derived async
      # metric names; it now emits bare Temperature series from thermal
      # zones), so the operand contributed nothing. Collector-death cover is
      # the node-exporter liveness rules' job, not this query's.
      query = ''max(node_hwmon_temp_celsius{chip=~".*:c[0-9a-f]+:00_0"})'';
      target = 90;
    };
    "signoz/rules/cpu-thermal-ceiling.json".source = mkRule {
      name = "CPU Thermal Ceiling (>=95°C sustained 30m)";
      description = "k10temp Tctl ceiling >=95°C sustained over 30 minutes — the freeze #8/#9/#11 pre-crash signature (95-99°C rode zero CPU-temp alerting; T12 2026-10-10). k10temp PCI address 00:18.x is CPU-internal and stable across the bus renumbering class that moves the GPU chip label.";
      # Sustained-ceiling semantics: max_over_time[30m] >= 95 means the
      # temperature HELD at/above the ceiling for the window (a momentary
      # spike alone cannot satisfy a 30m max unless it IS the max — a single
      # high spike sets the 30m max high, so this catches trajectories: the
      # hourly-max pattern the freeze forensics asked for).
      query = ''max_over_time(node_hwmon_temp_celsius{chip=~"pci0000:00_0000:00:18_.*"}[30m])'';
      target = 95;
      step = 60;
      interval = "5m";
    };
    "signoz/rules/thermal-guard-trip-rate.json".source = mkRule {
      name = "Thermal Guard Trip Rate (>1.5/h sustained 2h)";
      description = "thermal_pstate_guard trips above 1.5/hour sustained for 2h (increase[2h] > 3) — the guard is load-bearing, root-cause the storm behind it. Thresholds are incident-derived arithmetic, not tuning: freeze #12 ran 90 trips over 2d (1.875/h avg → 3.75 per 2h window), #11 carried 38 in 16h (2.375/h → 4.75/2h) — target 4 would have MISSED #12's sustained average; target 3 catches both and a 2h window with 3 guard trips is notable on its own.";
      query = "increase(thermal_pstate_guard_trips_total[2h])";
      target = 3;
      step = 300;
      interval = "10m";
      severity = "warning";
    };
    "signoz/rules/git-push-lag.json".source = mkRule {
      name = "Git Push Lag (>20 unpushed commits)";
      description = "SystemNix master is more than 20 commits ahead of origin, OR the git-lag collector is absent (the absent() branch fires when systemnix_git_ahead_by vanishes — collector death must never read as healthy; 2026-10-08: 38 commits sat unpushed ~15h unnoticed; T11 2026-10-10). git push updates the remote-tracking ref, so this grows exactly when pushes stop.";
      # or-absent pattern: >20 fires on value; absent() yields 1 when the
      # series vanishes — both satisfy >= 1, collector death cannot hide.
      query = "(systemnix_git_ahead_by > 20) or absent(systemnix_git_ahead_by)";
      target = 1;
      step = 300;
      interval = "10m";
      severity = "warning";
    };
    "signoz/rules/git-head-stale.json".source = mkRule {
      name = "Git Head Stale (>72h without a commit)";
      description = "SystemNix master HEAD is older than 72h — the auto-commit daemon is dead or the repo moved (daemon cadence is ~10min; 72h of silence is a dead-daemon signature, not a quiet period; T11 2026-10-10). The absent() branch fires if the collector itself vanishes.";
      query = "(systemnix_git_head_age_seconds > 259200) or absent(systemnix_git_head_age_seconds)";
      target = 1;
      step = 300;
      interval = "30m";
      severity = "warning";
    };
    # Freshness of a scheduled job (2026-12-24). A timer job that silently
    # stops running leaves no failure anywhere: a timer that is not running,
    # a unit stuck in its start, a hook watch whose comparison never comes.
    # The failed-units rule above reads a run that FAILED; this one reads
    # that no run came, from the age of the timer's last trigger, which
    # node_exporter's systemd collector exports already (no collector of our
    # own). Two legs: older than the limit, or absent once the limit has
    # passed since the boot (a timer keeps no trigger stamp across a boot, so
    # right after one absent is the normal state of every timer). The absent
    # leg matches on() : absent() yields the timer's name as its only label
    # and the boot time carries instance and job, so a plain `and` never
    # pairs them and that leg could not fire. A run that is skipped by a
    # condition every time is fresh by this rule: its timer still fires. The
    # same shape fits the next job: its timer, its unit, three of its
    # intervals.
    "signoz/rules/television-hook-watch-stale.json".source = mkRule {
      name = "Television Hook Watch Stale (>30min without a run)";
      description = "television-hook.timer (every 10min) has not fired for 30 minutes: the television is no longer compared with the deployed generation, so a changed hook stays off the set (docs/services/lg-tv.md, The hook watch). Read systemctl list-timers television-hook.timer and journalctl -u television-hook.service; a unit stuck in its start keeps its timer from firing again.";
      query = ''(time() - node_systemd_timer_last_trigger_seconds{name="television-hook.timer"} > 1800) or (absent(node_systemd_timer_last_trigger_seconds{name="television-hook.timer"}) and on() (time() - node_boot_time_seconds > 1800))'';
      target = 1;
      step = 300;
      interval = "10m";
      severity = "warning";
    };
    # nextd dispatch queue (2026-12-09): the queue is the fleet's shared
    # what-next surface — a dead daemon drops every agent session to file
    # mode and a stale queue keeps dispatching yesterday's ranking (the
    # 2026-11-20 vanished-binary incident aged the queue 3 days unnoticed).
    # Both rules read the nextd.prom textfile collector
    # (modules/nixos/services/nextd.nix) with the or-absent convention
    # (git-push-lag pattern): collector death must never read as healthy.
    "signoz/rules/nextd-service-down.json".source = mkRule {
      name = "nextd Service Down";
      description = "nextd daemon or its browser UI is down (nextd_daemon_up below 1), OR the nextd.prom collector is absent. The daemon's lease surface (claim/done/defer over the unix socket) is unanswerable and every agent session falls back to file mode. Check: journalctl --user -u nextd, then systemctl --user restart nextd.";
      query = "(nextd_daemon_up < 1) or absent(nextd_daemon_up)";
      target = 1;
      step = 300;
      interval = "10m";
      severity = "critical";
    };
    "signoz/rules/nextd-queue-stale.json".source = mkRule {
      name = "nextd Queue Stale (>45m without refresh)";
      description = "The nextd dispatch queue has not refreshed for over 45 minutes (nextd_queue_stale 1; the refresh timer fires every 15 minutes, so this is three missed ticks) — nextd-refresh is failing or the daemon is wedged. Check: journalctl --user -u nextd-refresh, then run nextd trigger.";
      query = "(nextd_queue_stale > 0) or absent(nextd_queue_stale)";
      target = 1;
      step = 300;
      interval = "10m";
      severity = "warning";
    };
    # Parca continuous profiling (2026-12-09): the parca-metrics textfile
    # collector (modules/nixos/services/parca.nix) rewrites
    # parca_profile_fresh every 5 minutes; it is 1 while the server holds
    # process labels for the last 10 minutes. A sampler that died leaves a
    # host that merely looks quiet, so this gauge is the one signal that
    # separates "idle" from "blind". Or-absent convention (git-push-lag
    # pattern): a dead collector must never read as healthy. The comparison
    # is inverted on purpose: `parca_profile_fresh < 1` is true as the value
    # 0, which no threshold of 1 reaches (read on the live engine
    # 2026-12-18: `hydra_builds_unfinished < 1` answered 13 points of 0), so
    # until then only the absent branch could fire.
    "signoz/rules/parca-profiles-stale.json".source = mkRule {
      name = "Parca Profiles Stale (no samples stored for 10m)";
      description = "parca_profile_fresh is 0: the Parca server holds no process labels for the last 10 minutes, so continuous profiling is blind while every other panel looks normal. parca-agent died, cannot reach the server, or the hot-tier mount /var/lib/parca is absent. Check: systemctl status parca parca-agent; journalctl -u parca-agent -u parca -n 50. Runbook: docs/services/parca.md";
      query = "(1 - parca_profile_fresh) or absent(parca_profile_fresh)";
      target = 1;
      step = 300;
      interval = "10m";
      severity = "warning";
    };
    # KeePassXC down while a browser is connected (2026-12-16). The vault
    # behind Helium's passkeys is started by the keepassxc user unit; that
    # unit shipped with three ExecStart= lines on 2026-12-15, systemd refused
    # it, and passkeys had no KeePassXC from 22:14 to 04:26 while the honest
    # gauge said so for six hours and nothing read it. Both gauges come from
    # the system-health textfile collector. The proxy gauge is 1 while a
    # keepassxc-proxy helper is alive, which needs a connected browser
    # extension, so a logged-out session (both 0) stays quiet. Without the
    # `and`, the rule would fire on every logout.
    "signoz/rules/keepassxc-down.json".source = mkRule {
      name = "KeePassXC not running while a browser is connected";
      description = "system_keepassxc_running is 0 while system_keepassxc_proxy_alive is 1: the passkey vault behind Helium has no KeePassXC. Check: systemctl --user show keepassxc.service -p LoadState -p ActiveState; journalctl --user -u keepassxc.service -n 30. Runbook: docs/agents/desktop.md (GUI user units start through the Wayland gate)";
      query = "(system_keepassxc_proxy_alive >= 1) and (system_keepassxc_running < 1)";
      target = 1;
    };
    # Chronic memory-throttle tripwire (2026-11-11): §17 only sweeps memory
    # throttle counters AT DEPLOY TIME, so a between-deploy thrasher (the
    # mr-sync-dashboard 149k class, 2026-10-10) was invisible again the
    # moment the deploy window closed. system-health's collector now emits
    # the kernel `high` counter per monitored service every 2min; this rule
    # fires when a unit accrues >1000 new reclaim passes in 1h (startup
    # blips are tens; mr-sync-dashboard peaked ~1.6k/min). The `unless
    # on(service)` join is the per-unit allowlist: designed throttle-only
    # units (MemoryHigh set, NO MemoryMax — the watermark firing IS their
    # intended behavior, e.g. btrbk) carry
    # system_service_memory_throttle_designed 1 and never page. The
    # absent() leg keeps collector death from reading as healthy
    # (or-absent convention, git-push-lag pattern).
    "signoz/rules/memory-throttle-chronic.json".source = mkRule {
      name = "Chronic Memory Throttle (>1000 MemoryHigh passes in 1h)";
      description = "Unit {{.Labels.service}} accrued >1000 new MemoryHigh reclaim passes in 1h — it is thrashing against its memory ceiling between deploys (llama-chat 2026-10-08 throttled 46k times while staying green). Budget fix or justify; designed throttle-only units are excluded by the designed flag.";
      query = "(increase(system_service_memory_events_throttle_high[1h]) unless on(service) (system_service_memory_throttle_designed == 1)) > 1000 or absent(system_service_memory_events_throttle_high)";
      target = 1;
      step = 300;
      interval = "10m";
      severity = "warning";
    };
    "signoz/rules/dnsblockd-down.json".source = mkRule {
      name = "DNS Blocker Down";
      description = "dnsblockd service unit is not active";
      # up{job="dnsblockd"} NEVER matched: the OTel prometheus receiver stores
      # the scrape job as the resource attribute service.name (dotted labels
      # are unmatchable in PromQL), so no series ever carried a `job` label —
      # the rule was permanently phantom-green while the stats API wedged
      # 2026-08-27. The systemd collector's unit-state gauge is the real
      # signal for process death (the unit-state-gauge fix class — the ollama
      # rule was its first instance; removed with the service 2026-10-12).
      query = ''node_systemd_unit_state{name="dnsblockd.service",state="active"}'';
      step = 60;
      op = "below";
      target = 1;
      interval = "1m";
    };
    "signoz/rules/dnsblockd-stats-wedged.json".source = mkRule {
      name = "DNS Blocker Stats API Wedged";
      description = "dnsblockd /metrics scrape failing — stats API wedged or unreachable (DNS may still resolve)";
      # Process can be active while its :9090 stats API is wedged (live
      # 2026-08-27: handlers stuck mid-request, CLOSE_WAIT pileup). When the
      # scrape SUCCEEDS, dnsblockd's OTel bridge self-reports the
      # service_name label on the up series; when it fails the receiver
      # emits a bare-label up=0 series, the labeled one goes stale, and
      # count(...) drops to 0 — `or vector(0)` turns that into a fireable
      # value. WARNING severity: DNS resolution itself is covered by the
      # Gatus DNS checks and usually survives the wedge.
      # Fragility note: depends on dnsblockd's self-reported service_name
      # label; if upstream drops its OTel bridge labels, this alert would
      # fire permanently false — keep an eye on it after dnsblockd bumps.
      query = ''count(up{service_name="dnsblockd"}) or vector(0)'';
      step = 60;
      op = "below";
      target = 1;
      interval = "1m";
      severity = "warning";
    };
    "signoz/rules/local-dns-resolution-dead.json".source = mkRule {
      name = "Local DNS Resolution Dead";
      description = "SYSTEM resolver cannot resolve the dnsblockd local zone (auth.home.lan) — sole-resolver death or resolv.conf drift; the resolution path every process on the box uses";
      # The surviving-watch rule for the 2026-10-12 13:06-13:14 hang: BOTH
      # existing layers were blind that window — gatus gates its own start on
      # OIDC (auth.home.lan) resolution, so the sole-resolver hang killed the
      # watcher with the watched (zero gatus checks ran, 13:06:08→13:14:26),
      # and the SigNoz rule evaluator itself was silent 13:03→13:17 on its
      # deploy restart. This metric is emitted by the system-health textfile
      # collector (getent through glibc NSS = the system resolver path, 2min
      # cadence) and ingested via the node-exporter scrape — it watches the
      # RESOLUTION PATH, not the process, so it also covers the 2026-09-02
      # resolv.conf-drift class where :53/:9090 stay green while nothing on
      # the box can resolve *.home.lan.
      query = "system_local_dns_resolves";
      step = 60;
      op = "below";
      target = 1;
      interval = "1m";
      severity = "critical";
    };
    "signoz/rules/gatus-down.json".source = mkRule {
      name = "Gatus Down";
      description = "gatus.service unit is not active — the watcher itself is dead: zero endpoint checks running and every Gatus-owned coverage blind";
      # Unit-state-gauge pattern (DNS Blocker Down / CrowdSec Agent Down):
      # process liveness from the systemd collector, never a job label (the
      # phantom-green up{job=...} class — no series carries a `job` label).
      # During the 2026-10-12 13:06-13:14 sole-resolver hang the OIDC start
      # gate (mkOidcGate) kept gatus in 300s ExecStartPre waits — the unit
      # sat in "activating", NOT "active", so this gauge read 0 for the
      # whole crash-loop and nothing else noticed the watcher was gone.
      # Mirror image of the SigNoz Evaluator Deadman gatus check (gatus
      # watching SigNoz); this is SigNoz watching gatus, and it can only
      # fire while the evaluator itself is alive — the dual-blind window
      # (both monitors dead together) stays an accepted residual pending
      # the owner decision on the OIDC-gate fail-open (docs/todo/monitoring.md).
      query = ''node_systemd_unit_state{name="gatus.service",state="active"}'';
      step = 60;
      op = "below";
      target = 1;
      interval = "1m";
    };
    "signoz/rules/crowdsec-down.json".source = mkRule {
      name = "CrowdSec Agent Down";
      description = "crowdsec.service unit is not active — detection engine dead: no log analysis, no LAPI, bouncer stream stale";
      # Unit-state-gauge pattern (DNS Blocker Down above): process liveness
      # from the systemd collector, never from a job label (the
      # phantom-green up{job=...} class).
      query = ''node_systemd_unit_state{name="crowdsec.service",state="active"}'';
      step = 60;
      op = "below";
      target = 1;
      interval = "1m";
    };
    "signoz/rules/crowdsec-parse-pipeline-errors.json".source = mkRule {
      name = "CrowdSec Parse Pipeline Errors (s00-raw)";
      description = "s00-raw syslog-stage ko flood — parse pipeline broken (hub update/parser corruption). Format-drift noise (new sshd verbose shapes since the 2026-11-05 openssh float) sits ~25/10m and stays under this threshold; a real break ko's ~100% of ~600 lines/h ≈ 100/10m.";
      # Calibrated live 2026-10-16: s00-raw parses 100% of delivered lines
      # OK (714/714) BY DESIGN — syslog-logs accepts every line, so ANY ko
      # there is a real pipeline break. The s01+ ko counters are ~97%
      # noise lines behaving correctly (the retracted 2026-10-16
      # false-alarm class, runbook §verification) and MUST NOT gate an
      # alert. Engine-down (stale series, no increases) is covered by
      # CrowdSec Agent Down.
      #
      # RECALIBRATED 2026-11-08: the 2026-11-05 nixpkgs float (openssh
      # bump) introduced steady s00-raw ko drift-noise (~150/h measured,
      # 441/3h, started exactly at the deploy; cscli-explain verified
      # security lines — Failed password/Invalid user — still parse; the
      # ko shapes are the new auth-success verbose lines). target=1 paged
      # on that benign stream for 3 days. Threshold 100/10m splits the
      # classes 4x in both directions: drift ≈ 25/10m, real break =
      # ~every delivered line ≈ 100+/10m under any ssh activity. Line
      # attribution + parser pin: docs/todo/monitoring.md crowdsec row.
      query = ''sum(increase(cs_node_hits_ko_total{stage="s00-raw"}[10m]))'';
      step = 300;
      op = "above_or_equal";
      target = 100;
      interval = "5m";
    };
    "signoz/rules/crowdsec-bouncer-not-registered.json".source = mkRule {
      name = "CrowdSec Bouncer Not Registered";
      description = "geometrikks bouncer missing or revoked in the CrowdSec LAPI — the geo decisions stream is dead (register unit did not converge)";
      # T15.1 (oneshot-result liveness): the register unit is a oneshot —
      # gatus cannot probe its result, so the counts collector (crowdsec.nix)
      # emits the LAPI-observed registration state every 5 min and this rule
      # is the alert leg. 0 = missing/revoked; 1 = live.
      query = "crowdsec_bouncer_geometrikks_registered";
      step = 300;
      op = "below";
      target = 1;
      interval = "5m";
      severity = "warning";
    };
    "signoz/rules/dnsblockd-crashes.json".source = mkRule {
      name = "DNS Blocker Listener Crashes";
      description = "dnsblockd DNS listener crashed and may not have recovered";
      query = "increase(dnsblockd_dns_crashes_total[5m])";
      step = 60;
      target = 1;
      interval = "1m";
      severity = "warning";
    };
    # Operator WAL drops (journal enabled 2026-10-07, dns-blocker.nix): the
    # bounded drop-and-count channels overflow or appends fail — the replay
    # surface silently loses history while audit_entries stays the evidence.
    # Mirrors upstream prometheus/alerts.yml DnsblockdJournalDropping
    # (increase >10 in 15m for 15m). Absence-safe: the counter series only
    # exists after the first drop is recorded, so a never-dropping WAL never
    # fires.
    "signoz/rules/dnsblockd-journal-dropping.json".source = mkRule {
      name = "DNS Blocker Journal Dropping";
      description = "dnsblockd operator WAL is dropping observations (buffer overflow or append failures) — the replay surface is losing history; check journal_dsn disk health and engine errors";
      query = "increase(dnsblockd_journal_drops_total[15m])";
      step = 60;
      op = "above";
      target = 10;
      interval = "1m";
      severity = "warning";
    };
    "signoz/rules/emeet-pixyd-down.json".source = mkRule {
      name = "EMEET PIXY Daemon Down";
      description = "emeet-pixyd is not running while a graphical session is active — webcam auto-management broken";
      # Session-aware gate (mirrors the Gatus design): emeet-pixyd is a
      # graphical-session user service, legitimately absent when nobody is
      # logged in — a raw up{job=}/running check false-fires on every
      # SSH-only period. The textfile collector already computes the gated
      # boolean (niri running AND daemon missing = 1). Also fixes the
      # phantom-green: up{job="emeet-pixyd"} never matched any series.
      query = "system_emeet_pixyd_expected_down";
      step = 60;
      target = 1;
      interval = "1m";
      severity = "warning";
    };
    # GTT-first (2026-09-02): with a 512 MiB BIOS carveout, the vram_used/vram_total
    # ratio pins near 100% from desktop compositing alone — a VRAM-% rule would
    # false-fire CRITICAL permanently. GTT is the real GPU memory (≈ system RAM on
    # this unified-memory APU); >85% of it = GPU pinning >100 GiB of the box.
    "signoz/rules/gpu-gtt-high.json".source = mkRule {
      name = "GPU GTT Critical (>85%)";
      description = "GPU GTT usage above 85% on {{.Labels.card}} — GTT is shared system RAM on this APU (512 MiB carveout); risk of OOM cascade (niri SIGABRT, desktop freeze)";
      query = "(node_amdgpu_mem_info_gtt_used_bytes / node_amdgpu_mem_info_gtt_total_bytes) * 100";
      target = 85;
    };
    # DiscordSync (github mirror of monitoring/alerts.yml DiscordSyncImmichLookupFailureSpike,
    # ADR-062 cross-archive comparison): the /lookup/immich proxy failing >5x/min for 5m.
    # Source alert is strictly >5/min; mkRule's ops are above_or_equal|below, so this
    # fires at >=5/min (one-call-wider, same operator response). outcome label dropped —
    # the description carries the triage (upstream_error vs auth_error vs client_error).
    "signoz/rules/discordsync-immich-lookup-failure-spike.json".source = mkRule {
      name = "DiscordSync Immich Lookup Failure Spike (>=5/min for 5m)";
      description = "POST /lookup/immich is failing frequently — upstream_error: IMMICH_URL unreachable/5xx; auth_error: IMMICH_API_KEY rejected (check asset.read+asset.upload scoping); client_error: malformed hash input. The /lookup page degrades to an 'Immich unavailable' badge; Discord lookups keep working";
      query = ''sum(rate(discordsync_immich_lookup_total{outcome=~"upstream_error|auth_error|client_error"}[5m])) * 60'';
      target = 5;
      severity = "warning";
    };
    # browser-history render-duration p99 (2026-10-15, slow-render-burst watch
    # row): the two historical slow-render bursts (2026-10-10 16:33, 2026-10-12
    # 03:51) were journal-corroborated IO-storm context (PSI some avg10 57%/34%,
    # gatus I/O Stall Rate TRIGGERED / 10.6 GiB nvme1 write burst) — explained,
    # closed. This rule pages on a REAL regression: sustained p99 >5s on the
    # authenticated dashboard render (path "GET /{$}"). Depends on the
    # browser-history scrape job in signoz.nix (histogram dotted-suffix form —
    # the metric_sum/bucket underscore class is rejected by signoz-query-lint).
    "signoz/rules/browser-history-render-slow.json".source = mkRule {
      name = "Browser History Render Slow (p99 >5s)";
      description = "browser-history dashboard render p99 above 5s for 5m — normal authenticated renders are 13-19ms (2026-10-14 measurement); sustained seconds mean a real query/IO regression, not monitor noise (IO-storm slowness is owned by the I/O Stall Rate check)";
      query = ''histogram_quantile(0.99, sum by (le) (rate({__name__="http_request_duration_seconds.bucket", path="GET /{$}"}[5m])))'';
      target = 5;
      severity = "warning";
    };
    "signoz/rules/niri-down.json".source = mkRule {
      name = "Niri Compositor Down";
      description = "Graphical session is active but niri is not running — desktop died mid-session";
      # Session-aware gate (same design as the Gatus niri checks): raw
      # `niri_running < 1` false-fires critical on every headless/SSH-only
      # period (it sat firing 2026-08-27 while the machine was healthy).
      # niri_desktop_died = 1 ONLY when a graphical session exists AND niri
      # is gone (60s grace built into the emitter).
      query = "niri_desktop_died";
      step = 60;
      target = 1;
      interval = "1m";
    };
    "signoz/rules/llama-embeddings-down.json".source = mkRule {
      name = "llama.cpp Embeddings Down";
      description = "llama.cpp embeddings server is not active — RAG indexing and semantic search unavailable";
      query = ''node_systemd_unit_state{name="llama-embeddings.service",state="active"}'';
      step = 60;
      op = "below";
      target = 1;
      interval = "1m";
      severity = "warning";
    };
    # "llama-reranker-down" was removed 2026-10-02 with the consumerless
    # :8849 leg and is restored at the end of this attrset, behind
    # `rerankerRules` (2026-12-27: the leg is on again, for hermes).
    "signoz/rules/cv-server-down.json".source = mkRule {
      name = "CV Server Down";
      description = "cv-server unit is not active — resume site and PDF export at cv.home.lan unreachable";
      # Unit-state gauge (same pattern as ollama/dnsblockd): no series carries
      # a `job` label in the OTel metrics store, so up{job="cv-server"} could
      # never fire. Gatus owns HTTP liveness for cv.home.lan — this adds the
      # unit-level death signal (crash-loops, boot-time failures) to the
      # SigNoz alert surface.
      query = ''node_systemd_unit_state{name="cv-server.service",state="active"}'';
      step = 60;
      op = "below";
      target = 1;
      interval = "1m";
    };
    # Credentials-loop visibility (SUPERB plan P4, 2026-11-09): metrics from
    # the cv-credentials textfile collector. Two drafts:
    #   - loop-unseeded: zero kind=password rows for the CONFIGURED relogin
    #     platforms (the `or vector(0)` keeps it firing when no series
    #     exists at all — an empty store emits no cv_stored_logins series,
    #     and absent-series is exactly the state to alert on). The relogin
    #     unit itself WARN-skips green (exit 10), so this rule is the ONLY
    #     thing that turns "the loop has nothing to do" into a signal.
    #   - scrape-broken: the collector could not read the store — real
    #     breakage (missing db / bad schema), fail-closed class.
    "signoz/rules/cv-relogin-loop-unseeded.json".source = mkRule {
      name = "CV Relogin Loop Unseeded";
      description = "No kind=password credential stored for any configured relogin platform for a week — the expiry-gated login loop has nothing to log in with (seed at cv.home.lan/admin/credentials/)";
      query = ''sum(cv_stored_logins{kind="password",platform=~"ateam|freelancermap|gun.io"}) or vector(0)'';
      step = 300;
      op = "below";
      target = 1;
      # Daily gate, weekly persistence: evaluated hourly; with the 5m step a
      # drop alerts within the hour. Tune the pending window in SigNoz to 7d
      # if the hourly cadence proves noisy (draft, 2026-11-09).
      interval = "1h";
      severity = "warning";
    };
    "signoz/rules/cv-credentials-scrape-broken.json".source = mkRule {
      name = "CV Credentials Scrape Broken";
      description = "The cv-credentials metrics collector cannot read the sealed store (missing db or unreadable schema) — credential-loop visibility is down";
      query = "cv_credentials_scrape_errors";
      step = 300;
      op = "above_or_equal";
      target = 1;
      interval = "30m";
    };
    "signoz/rules/service-failed-spike.json".source = mkRule {
      name = "Service Failure Spike";
      description = "Multiple systemd units in failed state simultaneously — possible systemic issue";
      # ntfy_systemd_unit_failed_total was never emitted by anything (phantom
      # metric — the rule could never fire). Sum the real per-unit failed state.
      query = ''sum(node_systemd_unit_state{state="failed"})'';
      step = 60;
      target = 3;
    };
    "signoz/rules/nvme-thermal.json".source = mkRule {
      name = "NVMe SSD Thermal Warning (>70°C)";
      description = "NVMe SSD temperature above 70°C on {{.Labels.device}} — approaching throttle limit";
      query = "node_nvme_temperature_celsius";
      target = 70;
      severity = "warning";
    };
    "signoz/rules/nvme-endurance.json".source = mkRule {
      name = "NVMe SSD Endurance Critical (>50%)";
      description = "NVMe SSD has consumed over 50% of rated endurance on {{.Labels.device}} — plan for replacement";
      query = "node_nvme_percentage_used";
      target = 50;
      severity = "warning";
    };
    "signoz/rules/nvme-media-errors.json".source = mkRule {
      name = "NVMe SSD Media Errors Detected";
      description = "NVMe SSD has media/data integrity errors on {{.Labels.device}} — possible flash cell degradation";
      query = "node_nvme_media_errors_total";
      target = 1;
    };
    "signoz/rules/nvme-spare-low.json".source = mkRule {
      name = "NVMe SSD Spare Blocks Low (<30%)";
      description = "NVMe SSD available spare below 30% on {{.Labels.device}} — drive aging";
      query = "node_nvme_available_spare_percent";
      step = 60;
      op = "below";
      target = 30;
      interval = "5m";
      severity = "warning";
    };
    "signoz/rules/nvme-critical-warning.json".source = mkRule {
      name = "NVMe SSD Critical Warning";
      description = "NVMe SSD critical warning flag is set on {{.Labels.device}} — check SMART immediately";
      query = "node_nvme_critical_warning";
      step = 60;
      target = 1;
      interval = "1m";
    };
    "signoz/rules/collector-down.json".source = mkRule {
      name = "Telemetry Collector Down";
      description = "SigNoz OTel collector unit is not active — ALL telemetry ingestion (logs/traces/metrics) is at risk";
      # up{job="signoz-collector"} was phantom-green (no `job` label exists
      # in the OTel metrics store — see dnsblockd-down).
      query = ''node_systemd_unit_state{name="signoz-collector.service",state="active"}'';
      step = 60;
      op = "below";
      target = 1;
      interval = "1m";
    };
    "signoz/rules/telemetry-export-failures.json".source = mkRule {
      name = "Telemetry Export Failures";
      description = "OTel collector failed to export log records/spans to ClickHouse in the last 10m — data loss in progress (schema drift, CH down, or disk full)";
      # Regex selector keeps the query valid when a signal has zero failures
      # (absent series → no match → no false fire).
      query = ''sum(increase({__name__=~"otelcol_exporter_send_failed_(log_records|spans|metric_points)"}[10m]))'';
      step = 60;
      target = 1;
      interval = "1m";
      severity = "critical";
    };
    "signoz/rules/clickhouse-down.json".source = mkRule {
      name = "ClickHouse Down";
      description = "ClickHouse service unit is not active — the telemetry store itself is down";
      # up{job="clickhouse"} was phantom-green (no `job` label exists — see
      # dnsblockd-down).
      query = ''node_systemd_unit_state{name="clickhouse.service",state="active"}'';
      step = 60;
      op = "below";
      target = 1;
      interval = "1m";
    };
    # Telemetry coverage audit (signoz-coverage.nix): SigNoz watching itself.
    # Gatus carries the fast path (5m); this rule survives a gatus outage.
    "signoz/rules/traces-coverage-missing.json".source = mkRule {
      name = "SigNoz Trace Coverage Missing";
      description = "A service registered in signoz-coverage stopped sending spans within its freshness budget — silent observability hole. Check signoz_traces_reporting by service in node-exporter /metrics";
      query = "signoz_traces_missing";
      step = 300;
      target = 1;
      interval = "5m";
    };
    "signoz/rules/coverage-collector-errors.json".source = mkRule {
      name = "SigNoz Coverage Collector Errors";
      description = "The signoz-coverage textfile collector failed its ClickHouse queries — coverage data is untrustworthy until it recovers";
      query = "signoz_coverage_scrape_errors";
      step = 300;
      target = 1;
      interval = "5m";
      severity = "warning";
    };
    "signoz/rules/logs-pipeline-stale.json".source = mkRule {
      name = "SigNoz Logs Pipeline Stale";
      description = "No log records ingested for >30 min — the journald logs pipeline is dark for ALL services";
      query = "signoz_logs_pipeline_stale";
      step = 300;
      target = 1;
      interval = "5m";
    };
    # T17 (sweep-storm plan): discordsync unit read-storm detection. The
    # integrity sweep is paced at INTEGRITY_SWEEP_MAX_MBPS (default 100 MB/s)
    # and backfill bursts are download-bound — a unit SUSTAINING more than
    # 150 MB/s of reads for 10 straight minutes means pacing failed or a
    # non-sweep read loop is running (the 2026-09-02 class that saturated
    # the SSD while every other signal stayed green). Metric source: the
    # discordsync-io-metrics textfile collector (systemd IOAccounting).
    "signoz/rules/discordsync-read-storm.json".source = mkRule {
      name = "DiscordSync Read Storm (>150MB/s for 10m)";
      description = "discordsync unit is reading above 150 MB/s sustained for 10 minutes — integrity-sweep pacing failed or a non-sweep read loop is running (2026-09-02 SSD-saturation class)";
      query = "rate(discordsync_unit_io_read_bytes[10m])";
      target = 157286400;
      interval = "10m";
      severity = "warning";
    };

    # Freeze-#27/#28 IO-saturation canary: the inboxclean-web health handler
    # timed out at its 8s budget through the whole 2026-10-12 freeze (the
    # only symptom visible pre-mortem without this rule was journal
    # archaeology). Metric source: the inboxclean-canary-metrics textfile
    # collector (journal `Handler timeout` count over a 10m window). After
    # the upstream cached-health deploy the burst should stay 0 — a post-
    # deploy fire is either a cache regression or an IO storm deep enough
    # to starve even background refreshes.
    "signoz/rules/inboxclean-handler-timeout.json".source = mkRule {
      name = "InboxClean Health Handler Timeout Burst (>=3 in 10m)";
      description = "inboxclean-web is answering /health with 8s Handler timeouts — its worker loop is IO-saturated (DB scans / IMAP resync storm); the freeze-#27/#28 pre-crash signature. Check: journalctl -u inboxclean-web --since '-30 min' | grep -c 'Handler timeout'; the reconnect-storm and dashboard-scan windows are in docs/status/tasks/2026-10-13_01-40_freeze-27-unit-io-attribution.md";
      query = "inboxclean_web_health_handler_timeout_burst";
      target = 1;
      interval = "5m";
      severity = "warning";
    };

    # DiscordSync capture-gap mirror (2026-10-15, the Oct 2-14 data-loss
    # incident's second proof). These mirror DiscordSync monitoring/alerts.yml
    # rules that NO engine evaluated: the host has no Prometheus/vmalert, so
    # alerts.yml (40+ rules incl. the whole 2026-10-12 data-flow dead-man
    # group) was documentation-only. Live layers until now: Gatus (process
    # liveness + pinned zero-states) and the two discordsync SigNoz rules
    # that predated this block (2026-11-02: the block has since grown to 7
    # discordsync rules — the 5-rule mirror set plus the turso-CB and
    # db-growth increments). Series source: the discordsync scrape job added
    # to the collector's prometheus receiver the same day (before it, every
    # discordsync_* rule here queried a series that never reached
    # ClickHouse).
    #
    # Product form instead of alerts.yml's `and on()` vector match: when the
    # gateway is disconnected the product is 0 (silent — Gatus owns process
    # down, this rule owns connected-but-capturing-nothing zombie sessions,
    # the exact pre-data-loss signature). Age gauge semantics verified in
    # DiscordSync internal/observability/metrics_runtime.go (gateway flag is
    # 0/1).
    "signoz/rules/discordsync-capture-gap.json".source = mkRule {
      name = "DiscordSync Capture Gap (connected but zero events 30+ min)";
      description = "Gateway reports connected but no event has been captured for 30+ minutes — zombie-session / intent-loss / capture-policy signature (the Oct 2-14 dark-window class). Every event lost in the gap is permanent; run a backfill once recovered. See docs/runbook/no-data-flow.md in DiscordSync";
      query = "discordsync_last_capture_age_seconds * discordsync_bot_gateway_connected";
      target = 1800;
      interval = "10m";
      severity = "critical";
    };

    # Emitted-but-never-projected events (global sum; the alerts.yml original
    # splits per event_type). Counter resets on deploy make the diff spurious
    # negative for one window — safe no-fire. This is the projection-poison
    # page: poison classes here previously surfaced only as retry_exhausted
    # lines in the journal.
    "signoz/rules/discordsync-event-loss-gap.json".source = mkRule {
      name = "DiscordSync Event Loss Gap (emitted but not projected)";
      description = "Events were captured and dispatched but never projected — silent data loss in the CQRS pipeline (crash, DLQ, or bus gap). Check /api/projection/status worker errors and DLQ depth; projection poison = fix the poison class, then reset+replay from the journal";
      query = "sum(increase(discordsync_events_emitted_total[10m])) - sum(increase(discordsync_events_projected_total[10m]))";
      target = 5;
      interval = "5m";
      severity = "critical";
    };

    # BackupHealth composite (0=healthy, 1=degraded, 2=critical; metric doc
    # says "alert on == 2"). Covers dump age/staleness — the Oct 2-14 hole
    # survived because the only freshness gates were the drill (endpoints
    # only) and manual watch. Degraded (=1) stays unmirrored: warning-grade,
    # owned by the repo alerts.yml text.
    "signoz/rules/discordsync-backup-health.json".source = mkRule {
      name = "DiscordSync Backup Health Critical";
      description = "BackupHealth composite is CRITICAL — the DB dump pipeline (freshness, integrity, or pool placement) is failing. A backup bot whose backups rot is not a backup. Check /api/health/backup components and the pool dumps dir; runbook: docs/runbook/ in DiscordSync";
      query = "discordsync_backup_health_status";
      target = 2;
      interval = "5m";
      severity = "critical";
    };

    # DiscordSync Turso sync circuit breaker (2026-11-02, owner decision
    # "full mirror": the two former "Prometheus-only by design" dark classes
    # get SigNoz homes). alerts.yml original is strictly >5; mkRule ops are
    # above_or_equal|below, so this fires at >=6 — the same semantics as the
    # Go breaker, which enters backoff on the 6th consecutive failure.
    # 2026-11-02 live probe: metric fresh, value 0 (breaker healthy — the
    # quota-frozen Turso PLAN is a separate owner-pending watch owned by the
    # deliberately-red Gatus check, not by this rule).
    # Series source: the collector's discordsync scrape job (verified live:
    # discordsync_turso_sync_consecutive_failures, 12s-fresh samples).
    "signoz/rules/discordsync-turso-sync-circuit-breaker.json".source = mkRule {
      name = "DiscordSync Turso Sync Circuit Breaker Tripped (>=6 consecutive failures)";
      description = "Turso cloud sync has failed 6+ consecutive times — the circuit breaker is in backoff and sync is paused. Check the Turso dashboard for quota exhaustion, network connectivity, or a Turso-side outage; with quota exhausted the service falls back to local-only mode (runbook: docs/runbook/stale-remote-rebaseline.md in DiscordSync)";
      query = "discordsync_turso_sync_consecutive_failures";
      target = 6;
      interval = "5m";
      severity = "warning";
    };

    # DiscordSync DB growth storm (2026-11-02, owner "full mirror" decision —
    # second dark class). Gauge increase over the trailing 24h catches the
    # retry/idempotency-storm signature (the Aug 9-10 class). Restart-safe:
    # the gauge re-reads the on-disk size per process, so restarts are not
    # counter resets and cannot manufacture a fake increase; the known
    # post-crash catch-up writers CAN legitimately breach it, which is the
    # designed tradeoff (damped by the 30m eval window requiring three
    # consecutive breaches before the first page).
    "signoz/rules/discordsync-db-file-growth.json".source = mkRule {
      name = "DiscordSync DB Growth Storm (>500 MB in 24h)";
      description = "The SQLite database (plus WAL) NET-grew >500 MB in 24h — the signature of a retry/idempotency storm or a runaway backfill/reconcile loop, far beyond normal ingestion growth. Compare discordsync_events_emitted_total / discordsync_command_dispatched_total rates and the command-audit pruner (discordsync_command_audit_pruned_total); a breach right after a crash is the catch-up writers converging";
      # 2026-11-08 phantom-fix: the gauge is db+WAL COMBINED (upstream
      # RegisterDBFileBytes) and the WAL checkpointer cycles it (grow ->
      # checkpoint-truncate -> regrow ~15 MB/h) — increase() accumulates
      # every regrowth: 19.2 GB "growth"/24h measured on a FLAT db
      # (751->781 MB over 2 days, true +40 MB/24h) while the alert fired
      # for 3 days. max-min range captures only NET growth: a real storm
      # (monotone +500 MB) still trips it, WAL cycling cannot. Upstream
      # split (db-only monotone gauge + separate wal gauge) queued in
      # docs/todo/monitoring.md.
      query = "max_over_time(discordsync_db_file_bytes[24h]) - min_over_time(discordsync_db_file_bytes[24h])";
      target = 500000000;
      interval = "30m";
      severity = "warning";
    };

    # Forgejo mirror sync backlog (2026-10-16): mirrors whose last sync
    # ATTEMPT is older than 4h (2x the 2h pull interval). TouchMirror
    # advances updated_unix on FAILED attempts too, so this climbs only
    # when the update queue is not running — the partial-wedge shape the
    # freshest-age stall flag cannot see. Gatus owns metric presence; the
    # threshold lives here because a post-boot catch-up legitimately reads
    # high for minutes. 20 of ~470 mirrors = a systemic queue problem, not
    # stragglers.
    "signoz/rules/forgejo-mirror-backlog.json".source = mkRule {
      name = "Forgejo Mirror Sync Backlog (>20 stale)";
      description = "20+ pull mirrors have no sync attempt for 4h+ — the mirror update queue is wedged (restart forgejo.service; the unique queue dedup-skips silently after a hard freeze) or a post-outage backlog is not draining";
      # STORE-TRUTH (2026-10-18 04:3x CH probe): the live series is the
      # UNDERSCORE form (type Gauge, 43 series, fresh) — the emitter
      # publishes a standalone gauge, not a histogram family, so the
      # receiver stores the name verbatim. The dotted form has ZERO
      # series; the 2026-10-17 dotted "fix" here was reverted same day.
      # Histogram families (caddy/dnsblockd) are the dotted class; see
      # docs/agents/monitoring.md "exporter names vs store names".
      query = "system_forgejo_mirror_sync_stale_count";
      target = 20;
      interval = "5m";
      severity = "warning";
    };

    # Forgejo auth-failure audit (2026-10-16): the SSO-only instance's
    # rejected-auth volume. Baseline is ~15/day anonymous git probes from
    # the runner's unauthenticated retry ladder; hundreds+ is a revoked or
    # rotted token looping in a consumer (the 2026-10-12 sync-token-401
    # incident logged thousands/hour with zero pages). This is the
    # instance's only auth-audit signal — v15 has no audit-log subsystem.
    "signoz/rules/forgejo-auth-failures.json".source = mkRule {
      name = "Forgejo Auth Failures (24h >500)";
      description = "forgejo rejected 500+ auth attempts in 24h — a consumer is looping with a revoked/rotted token (the 2026-10-12 sync-token 401 class). Find the caller: journalctl -u forgejo --grep '401 Unauthorized' --since -24h, source IPs + repo paths name the loop";
      query = "system_forgejo_auth_failures_24h";
      target = 500;
      interval = "5m";
      severity = "warning";
    };
    # ai-meter upstream failure audit (2026-10-17): routed-AI-call failure
    # ratio per provider. Would have caught the Z.ai 1113 outage that morning
    # (coding-plan key pointed at the general endpoint; ~85-93% of requests
    # failed for hours with no signal — billing rejections arrive as HTTP
    # 429, so this rule keys on status, not on error-class labels that don't
    # exist here).
    # 2026-11-26, admission control's first night: the plain status ratio
    # counted the 429 answers ai-meter makes ITSELF (a call that waited out
    # its budget, or a spent usage window) as failures and sat firing for
    # 85 % of the next 30 hours (289 of 338 five-minute points). Three
    # properties, each read off those 30 hours and each pinned by
    # checks.ai-meter-alert-promql:
    #   1. The proxy's own answers (admission outcomes timeout and circuit)
    #      leave numerator AND denominator: they are delays, the client sends
    #      the call again (docs/services/ai-meter.md, Dashboard).
    #   2. Per provider, so one dead provider names itself instead of
    #      painting every provider with the mixed ratio.
    #   3. A volume floor of 5 decided calls a minute: a provider with
    #      almost no traffic (the dark llama-embeddings at 0.2 calls a
    #      minute) must not read as "100 % failed" the moment z.ai is idle.
    # A plain 429 with no admission outcome (the provider refusing before
    # the gate existed, or with a code the gate does not retry) is still a
    # failure. A spent usage window is ai-quota-window-spent's to report.
    "signoz/rules/ai-upstream-failure-rate.json".source =
      let
        requests = "sum by (upstream) (rate(ai_meter_requests_total[10m]))";
        failures = ''sum by (upstream) (rate(ai_meter_requests_total{code=~"4..|5.."}[10m]))'';
        gateAnswers = ''sum by (upstream) (rate(ai_meter_admission_outcomes_total{outcome=~"timeout|circuit"}[10m]))'';
        # `x - empty` is empty in PromQL: a provider without gate answers
        # needs a zero that carries its own labels.
        ownAnswers = "(${gateAnswers} or (${requests} * 0))";
        # 5 calls a minute, as a per-second rate.
        floorCallsPerSecond = "0.0833333";
      in
      mkRule {
        name = "AI Upstream Failure Rate High (>30%)";
        description = "More than 30% of the calls a provider had to answer failed over 10m, at 5 or more calls a minute (the upstream label names the provider) — upstream billing rejection (Z.ai 1113 arrives as HTTP 429), rate limit, or outage. The 429s ai-meter answers itself while a call waits for provider room are not failures and are not counted. Check the AI Meter dashboard: Requests by Model x Code names the model and status.";
        query = "100 * ((${failures} - ${ownAnswers}) or (${requests} * 0)) / clamp_min((${requests} - ${ownAnswers}), ${floorCallsPerSecond})";
        target = 30;
        interval = "10m";
        severity = "critical";
      };
    # A spent usage window is not a failure of the proxy or the provider:
    # z.ai says so itself, ai-meter stops sending and answers every call 429
    # with Retry-After until the reset. It stops every session on the box
    # all the same (three on the night of 2026-11-25/26: 21:50-00:30,
    # 02:05-05:35, 08:00-11:00), so it pages once, as a warning: nothing to
    # repair, calls resume at the reset or go to another provider.
    "signoz/rules/ai-quota-window-spent.json".source = mkRule {
      name = "AI Quota Window Spent (ai-meter)";
      description = "z.ai reports a spent usage window and ai-meter is answering every routed z.ai call 429 until the reset time it named. Nothing to repair: calls resume at the reset, or route work to another provider until then. The AI Meter dashboard (Quota Exhausted) and any 429's Retry-After header name the time.";
      query = "max(ai_meter_quota_exhausted) or vector(0)";
      target = 1;
      interval = "5m";
      severity = "warning";
    };
    # llama-embeddings on 2026-11-26: the unit was active and its port
    # listening, and 387 of 424 calls failed in 24 hours (ledger). Each call
    # hung for minutes until its client gave up, and ai-meter answered 502.
    # llama-embeddings-down watches the unit and stayed quiet; the failure-rate
    # rule above keeps a provider this quiet below its floor on purpose. So the
    # calls themselves are the signal. The denominator is clamped at four calls
    # a half hour and the line is 49.5 %, which reads: at least two calls
    # failed, and at least half of the calls did. One failed call in a quiet
    # half hour does not page (paperless-gpt sends its embeddings in bursts of
    # four). 49.5 rather than 50 because increase() answers 1.9999997 for two
    # calls. Pinned by checks.ai-meter-alert-promql.
    "signoz/rules/ai-embeddings-failing.json".source =
      let
        calls = ''sum(increase(ai_meter_requests_total{upstream="llama-embeddings"}[30m]))'';
        # Until the first failure after a proxy start there is no failed series,
        # and `100 * empty` is empty in PromQL: the rule must read 0, not vanish.
        failed = ''(sum(increase(ai_meter_requests_total{upstream="llama-embeddings",code=~"4..|5.."}[30m])) or (${calls} * 0))'';
        floorCalls = "4";
      in
      mkRule {
        name = "AI Embeddings Calls Failing (ai-meter)";
        description = "At least half of the calls to llama-embeddings through ai-meter failed in the last 30 minutes, and at least two: the embeddings server is up but does not answer (a call hangs until its client gives up and gets a 502), or it refuses connections. RAG indexing and semantic search (paperless-gpt) fail. Check the AI Meter dashboard (Error Rate by Provider) and journalctl -u llama-embeddings -n 50.";
        query = "100 * ${failed} / clamp_min(${calls}, ${floorCalls})";
        target = 49.5;
        interval = "5m";
        severity = "warning";
      };

    # Unit crash-loop consumption (2026-10-25, monitoring.md row: the nsfw
    # 2026-10-20..25 class — 239 restarts over 5 days while every alert layer
    # stayed quiet because NOTHING consumed the restart flags). Two shapes:
    # fast loop (>=3 restarts in one 5-min collection interval) and slow
    # churn (>=5 NRestarts since the last explicit start — deploy restarts
    # reset the counter, so deploys cannot false-fire — AND, since
    # 2026-11-25, a restart within the trailing 60-min quiet window:
    # active churn only, so a storm-churned-but-recovered service such as
    # tq-agent-pool mid PSI entry-gate refuse-refire reads 0 once quiet).
    # Note: the underlying
    # system_service_nrestarts metric carried CPUUsageNSec from the
    # 2026-09-19 property-order swap until the 2026-10-25 keyed-parse fix;
    # these rules consume the derived flags, which are post-fix trustworthy.
    "signoz/rules/unit-crash-loop.json".source = mkRule {
      name = "Unit Crash-Loop (fast, >=3/5m)";
      description = "A monitored service restarted >=3 times within one 5-minute collection interval — fast crash-loop. Attribution: the system_service_crash_loop{service} labels name the unit; journalctl -u <service> -n 50";
      query = "system_any_service_crash_loop";
      target = 1;
      interval = "5m";
      severity = "warning";
    };
    "signoz/rules/unit-restart-churn.json".source = mkRule {
      name = "Unit Restart Churn (slow active loop, >=5 with fresh restarts)";
      description = "A monitored service accumulated >=5 automatic restarts since its last explicit (deploy/manual) start AND restarted within the trailing 60 min — active slow crash-loop (the 2026-10-20..25 nsfw class: 239 restarts over 5 days, invisible to every layer). Attribution: the system_service_restart_churn{service} labels name the unit; journalctl -u <service> -n 50. Deploys reset NRestarts, and a churned-in-a-past-storm-but-recovered service (tq-agent-pool's PSI entry-gate refuse-refire class) reads 0 once quiet.";
      query = "system_any_service_restart_churn";
      target = 1;
      interval = "5m";
      severity = "warning";
    };

    # Serve-path starvation of the local interactive AI tier (2026-10-27:
    # llama-chat /health answered 200 while a 13-token generation took 6m38s
    # under loadavg 324 — every health-shaped check was blind to the
    # slowdown). Mean TTFT over a rolling 5m window, derived from the
    # ai-meter rate pair; the underscore forms are the store-LIVE names
    # (standalone Sum/Count counters, lint-static allowlist). TTFT samples
    # exist for STREAMING calls only, so zero traffic keeps the rule silent
    # by design (no data, no fire) — this watches the interactive serve
    # path, not exporter liveness. Warn at 30s (direct local gen is low
    # single-digit seconds), critical at 120s (the 10-27 probe's own client
    # timeout — past this, callers fail).
    "signoz/rules/ai-llama-chat-ttft-warning.json".source = mkRule {
      name = "Local AI TTFT High (>30s, llama-chat)";
      description = "Mean time-to-first-token for local interactive inference (upstream=llama-chat via ai-meter) exceeded 30s for 5m — the llama-server serve path is starving (CPU/IO storm class, 2026-10-27: /health stayed 200 while a 13-token gen took 6m38s under loadavg 324). Check system load + fastflowlm/llama-server state.";
      query = ''sum(rate(ai_meter_ttft_seconds_sum{upstream="llama-chat"}[5m])) / clamp_min(sum(rate(ai_meter_ttft_seconds_count{upstream="llama-chat"}[5m])), 1e-9)'';
      target = 30;
      interval = "5m";
      severity = "warning";
    };
    "signoz/rules/ai-llama-chat-ttft-critical.json".source = mkRule {
      name = "Local AI TTFT Critical (>120s, llama-chat)";
      description = "Mean time-to-first-token for local interactive inference (upstream=llama-chat via ai-meter) exceeded 120s for 5m — clients time out at 120s, so calls are FAILING while /health stays 200 (2026-10-27 class). Check system load, the memory-emergency guard's sacrificed units, and llama-server core share.";
      query = ''sum(rate(ai_meter_ttft_seconds_sum{upstream="llama-chat"}[5m])) / clamp_min(sum(rate(ai_meter_ttft_seconds_count{upstream="llama-chat"}[5m])), 1e-9)'';
      target = 120;
      interval = "5m";
      severity = "critical";
    };
    # ai-meter span export (2026-11-25): the proxy hands one GenAI span per
    # routed call to the SigNoz collector, which is what fills SigNoz's native
    # AI observability (Overview + Explorer). Three failure shapes, each gated
    # on traffic so a quiet hour never fires: (1) the export itself fails,
    # (2) nothing is even attempted (a silent no-op exporter, the fastflowlm
    # class), (3) the collector accepted the spans but none reached
    # ClickHouse (read through signoz_traces_last_span_age_seconds, which the
    # signoz-coverage collector computes from ClickHouse every 5 min).
    "signoz/rules/ai-span-export-failing.json".source = mkRule {
      name = "AI Trace Export Failing (ai-meter)";
      description = "ai-meter could not hand the spans of routed AI calls to the SigNoz OTLP endpoint for 15m (rejected batches, timeouts, or a full export queue). The calls themselves, their metrics and the ledger are unaffected; only SigNoz's AI observability is losing them. Check: journalctl -u ai-meter -n 50 (the 'span export failed' line names the cause), then signoz-otel-collector.";
      query = ''sum(increase(ai_meter_spans_exported_total{outcome!="ok"}[15m]))'';
      target = 1;
      interval = "5m";
      severity = "warning";
    };
    "signoz/rules/ai-span-export-silent.json".source = mkRule {
      name = "AI Trace Export Silent (ai-meter)";
      description = "AI calls were routed in the last hour but ai-meter attempted to export no span at all (neither ok, failed nor dropped): the exporter is a silent no-op and SigNoz's AI observability shows none of these calls. Check: journalctl -u ai-meter -b for 'span export enabled' (its absence means otlp_endpoint is missing from the rendered config).";
      query = "sum(increase(ai_meter_requests_total[1h])) unless sum(increase(ai_meter_spans_exported_total[1h]))";
      target = 1;
      interval = "15m";
      severity = "warning";
    };
    "signoz/rules/ai-traces-not-landing.json".source = mkRule {
      name = "AI Traces Not Landing In SigNoz (ai-meter)";
      description = "ai-meter routed AI calls in the last 30 minutes, yet the newest ai-meter trace in SigNoz is over 30 minutes old: the collector is accepting spans that never reach ClickHouse, or the trace pipeline is down. Check: journalctl -u signoz-otel-collector -u clickhouse -n 50.";
      query = ''(signoz_traces_last_span_age_seconds{service="ai-meter"} > 1800) and on() (sum(increase(ai_meter_requests_total[30m])) > 0)'';
      target = 1;
      interval = "5m";
      severity = "warning";
    };
    # NetBird mesh health (2026-10-29 leverage pass): the client's local
    # metrics endpoint (scrape job "netbird", loopback 9465) exposes
    # netbird_management_connected — the ONLY signal that distinguishes
    # daemon-alive from control-plane-connected. The 2026-10-17 pbx outage
    # left the mesh control plane dead for 8h behind a green unit-state.
    # `or vector(0)` fires on scrape absence too (the count()+vector(0)
    # doctrine from monitoring.md — absence must never read as healthy).
    "signoz/rules/netbird-management-disconnected.json".source = mkRule {
      name = "NetBird Management Stream Down";
      description = "NetBird client lost its control-plane connection (netbird_management_connected < 1, or the local metrics endpoint stopped answering) — tunnels persist but no re-routes/enrollments/DNS updates flow. This state sat invisible for 8h on 2026-10-17. Check: journalctl -u netbird-evox2, netbird status, and the pbx-side netbird-management unit (pbx.artmann.tech)";
      query = "min(netbird_management_connected) or vector(0)";
      target = 1;
      op = "below";
      interval = "5m";
      severity = "critical";
    };

    # Outbound mail bouncing at the relay (2026-11-11 Resend outage class,
    # send-hardening residue plan R5): artmann.tech silently lost domain
    # verification and EVERY outbound application mail bounced (550) for
    # hours while the pipeline recorded success — the postfix client 250
    # is local truth only; the relay-hop journal line is the transport
    # verdict (3 recruiter pairs burned, app-9802/9839/9871). The
    # mail-relay-metrics textfile collector feeds this counter; ANY bounce
    # in 10m pages (target=1).
    "signoz/rules/mail-relay-bounced.json".source = mkRule {
      name = "Outbound Mail Bounced at Relay";
      description = "Relay rejected outbound mail (node_mail_relay_bounced_total increased) — the 2026-11-11 class: Resend silently un-verified artmann.tech and every application mail bounced while the pipeline read success. Check: resend.com → Domains → artmann.tech (re-verify, DNS records), journalctl -u postfix for the relay-hop 550 lines, cv misroute --reason non-delivery for burned ledger pairs";
      query = "increase(node_mail_relay_bounced_total[10m])";
      target = 1;
      interval = "5m";
      severity = "critical";
    };
    # Pocket ID's mail (2026-12-26): it sends straight to Resend on :465,
    # outside the relay, so the rule above never sees its failures
    # (2026-08-18 to 09-06: a broken SMTP path, zero alerts). The collector
    # counts the two error fragments every failed send carries.
    "signoz/rules/pocket-id-mail-failed.json".source = mkRule {
      name = "Pocket ID Mail Send Failed";
      description = "Pocket ID could not send mail (its journal logged failed to send email or failed to configure emailer): login codes by mail, API-key expiry notices and the test mail fail. The relay's bounce rule cannot see this path; triage: docs/services/pocket-id.md";
      query = "increase(node_pocket_id_mail_failed_total[10m])";
      target = 1;
      interval = "5m";
      severity = "critical";
    };
    # Monitor365 audio capture (2026-11-27): the agent's audio_stream
    # collector recorded nothing for its first five days (parecord has no
    # --duration; every capture exited at once without a log line) while
    # every liveness check stayed green, because collector_events_collected
    # also counts empty cycles. The agent watchdog exports the cumulative
    # average cycle time as monitor365_audio_stream_capture_ok: 1 when the
    # average is at least 1 s (a real capture is about 10 s, a failed one
    # about 5 ms). The second clause pages when that export is over 30 min
    # old, so a dead watchdog cannot leave a frozen "ok" behind.
    "signoz/rules/monitor365-audio-capture-dead.json".source = mkRule {
      name = "Monitor365 audio capture dead";
      description = "The monitor365 agent's audio_stream collector is not recording: its cycles average under 1 s (a real capture is about 10 s), or the agent watchdog's export of that average is over 30 min old. Check: journalctl -u monitor365.service for 'Audio stream' lines, docs/services/monitor365.md section Microphone monitoring. collector_events_collected is no evidence either way until the monitor365 2026-11-27 fix is deployed";
      query = "monitor365_audio_stream_capture_ok < 1 or time() - monitor365_audio_stream_watchdog_timestamp_seconds > 1800";
      target = 1;
      interval = "5m";
      severity = "critical";
    };

    # ── rpi3-dns (2026-12-07) ───────────────────────────────────────────────
    # The Pi's node_exporter is scraped ACROSS the LAN by the collector and its
    # series are renamed rpi3_node_* (modules/nixos/services/signoz.nix →
    # piNodeExporterTarget), so NONE of the rules above can see it — the prefix
    # is what keeps evo-x2's node_* rules single-host, because the door-to-door
    # alternative (one namespace, filtered by host.name) does not exist: PromQL
    # cannot match the dotted store labels (monitoring.md 2026-08-27), and the
    # store carries no `instance` label at all, so `avg by (instance)` groups
    # EVERYTHING. Thresholds are the Pi's own: 886 MiB RAM, a 30 G SD card, a
    # SoC that throttles at 80-85 °C, zram as the only swap device.
    "signoz/rules/rpi3-metrics-missing.json".source = mkRule {
      name = "RPi3 Metrics Missing";
      description = "No rpi3_node_* series in the last window — the Pi is down, off the LAN, or its node_exporter is dead. This is the only page that fires when the DNS failover peer disappears; the resolver itself is checked by the RPi3 DNS Resolver rule. Check: ping 192.168.1.151, ssh root@192.168.1.151 'systemctl status prometheus-node-exporter', then the Pi's own power history (it has reset at least four times with no known cause, PSU suspected)";
      query = "absent(rpi3_node_memory_MemTotal_bytes)";
      target = 1;
      interval = "5m";
      severity = "critical";
    };
    "signoz/rules/rpi3-disk-critical.json".source = mkRule {
      name = "RPi3 Disk Usage Critical (>90%)";
      description = "rpi3-dns root filesystem above 90% — a 30 G SD card with dnsblockd's blocklists, the Nix store and (since 2026-12-06) a desktop on it. Reclaim: nix-collect-garbage -d, journal vacuum, /var/lib/dnsblockd audits on the Pi";
      query = ''(1 - (rpi3_node_filesystem_avail_bytes{mountpoint="/"} / rpi3_node_filesystem_size_bytes{mountpoint="/"})) * 100'';
      target = 90;
    };
    "signoz/rules/rpi3-memory-critical.json".source = mkRule {
      name = "RPi3 Memory Critical (>90%)";
      description = "rpi3-dns memory usage above 90% of ~886 MiB — dnsblockd runs against a 768M cap with GOMEMLIMIT 576MiB, so anything here converges on an OOM kill of the resolver, i.e. on the failover peer disappearing mid-outage";
      query = "(1 - (rpi3_node_memory_MemAvailable_bytes / rpi3_node_memory_MemTotal_bytes)) * 100";
      target = 90;
    };
    "signoz/rules/rpi3-swap-critical.json".source = mkRule {
      name = "RPi3 ZRAM Swap Critical (>80%)";
      description = "rpi3-dns zram swap above 80% (442 MiB pool at 50 % of RAM, lz4) — memory pressure has already consumed the compressed overflow; the next step is an OOM kill on a host whose job is to answer DNS while evo-x2 is down";
      query = "(1 - (rpi3_node_memory_SwapFree_bytes / rpi3_node_memory_SwapTotal_bytes)) * 100";
      target = 80;
      severity = "warning";
    };
    "signoz/rules/rpi3-soc-hot.json".source = mkRule {
      name = "RPi3 SoC Temperature High (>80 °C)";
      description = "rpi3-dns SoC at or above 80 °C — the Pi 3 throttles from ~80 °C and soft-throttles from 85 °C, so this is the last warning before the resolver loses clock speed exactly when a failover needs it. Open question from the bring-up: the case has no airflow and the host resets without a known cause (PSU suspected); check vcgencmd measure_temp and get_throttled on the host";
      query = "max(rpi3_node_hwmon_temp_celsius)";
      target = 80;
      severity = "warning";
    };
    "signoz/rules/rpi3-dnsblockd-down.json".source = mkRule {
      name = "RPi3 DNS Resolver Inactive";
      description = "dnsblockd on rpi3-dns is not active — the VRRP failover peer can still hold the .53 virtual IP (keepalived only withdraws on a failing chk_dns probe) and clients would then get no answer at all. Check: ssh root@192.168.1.151 'systemctl status dnsblockd', journalctl -u dnsblockd -n 100";
      query = ''rpi3_node_systemd_unit_state{name="dnsblockd.service",state="active"}'';
      step = 60;
      op = "below";
      target = 1;
      interval = "1m";
    };
    "signoz/rules/rpi3-unit-failed.json".source = mkRule {
      name = "RPi3 Systemd Unit Failed";
      description = "Systemd unit {{.Labels.name}} on rpi3-dns is in failed state — this host has no journal forwarding and no collector, so a failed unit here is otherwise invisible from evo-x2 except through these scraped gauges";
      query = "rpi3_node_systemd_unit_state{state=\"failed\"} == 1";
      step = 60;
      target = 1;
      interval = "1m";
    };
  }
  // lib.optionalAttrs rerankerRules {
    # Restored 2026-12-27 with the reranking leg: the leg was off from
    # 2026-10-02 to 2026-12-26 and hermes's nightly job spawned its own
    # reranker meanwhile (modules/nixos/services/llama-rag.nix).
    "signoz/rules/llama-reranker-down.json".source = mkRule {
      name = "llama.cpp Reranker Down";
      description = "llama.cpp reranking server is not active — Mnemosyne (hermes memory) reranks nothing and its nightly reindex gate fails";
      query = ''node_systemd_unit_state{name="llama-reranker.service",state="active"}'';
      step = 60;
      op = "below";
      target = 1;
      interval = "1m";
      severity = "warning";
    };
  }
  // lib.optionalAttrs hydraRules {
    # Hydra CI (services.hydra-ci, 2026-12-18). The hydra-metrics collector
    # rewrites its gauges every 5 minutes from Hydra's database. The first
    # night of the service passed with a jobset whose evaluation failed on
    # every attempt, and nothing looked at it. Each query here is written so
    # the firing value is 1 or more: a comparison keeps the metric's own
    # value, so `x < 1` reads 0 where it is true and never reaches a target
    # of 1 (invert with `1 - x` instead). Each carries the or-absent branch
    # of this file's convention: a dead collector must never read as
    # healthy. Every query was run against the live query engine on
    # 2026-12-18 before it was written here. The five exist only where
    # `hydraRules` is on (services.hydra-ci.enable, passed by signoz.nix).
    "signoz/rules/hydra-metrics-stale.json".source = mkRule {
      name = "Hydra Metrics Stale (collector silent for 30m)";
      description = "hydra_metrics_published_unix is older than 30 minutes or absent: the hydra-metrics collector stopped publishing, so every Hydra gauge is a frozen reading. Read journalctl -u hydra-metrics.service (runbook docs/services/hydra.md)";
      query = "(time() - hydra_metrics_published_unix > 1800) or absent(hydra_metrics_published_unix)";
      target = 1;
      step = 300;
      interval = "10m";
      severity = "critical";
    };
    "signoz/rules/hydra-queue-runner-down.json".source = mkRule {
      name = "Hydra Queue Runner Down (10m)";
      description = "hydra_queue_runner_rest_up has been 0 for 10 minutes: Hydra's queue runner does not answer, so no build is scheduled or started while the web interface stays up. Read journalctl -u hydra-queue-runner.service (runbook docs/services/hydra.md)";
      query = "(1 - max_over_time(hydra_queue_runner_rest_up[10m])) or absent(hydra_queue_runner_rest_up)";
      target = 1;
      step = 300;
      interval = "10m";
      severity = "critical";
    };
    "signoz/rules/hydra-jobset-error.json".source = mkRule {
      name = "Hydra Jobset Error (an evaluation fails)";
      description = "hydra_jobsets_with_error is above 0: the last evaluation of a jobset failed (a repository that cannot be fetched, a flake that does not evaluate), so its builds and commit statuses stop without a red build. The jobset's page at hydra.home.lan shows the message (runbook docs/services/hydra.md)";
      query = "(hydra_jobsets_with_error > 0) or absent(hydra_jobsets_with_error)";
      target = 1;
      step = 300;
      interval = "10m";
      severity = "warning";
    };
    "signoz/rules/hydra-builds-stuck.json".source = mkRule {
      name = "Hydra Builds Stuck (>2h)";
      description = "hydra_builds_unfinished has stayed above 0 for two hours: a build is scheduled or running longer than the declared jobsets need. Two causes, in this order: the builder schedules nothing while hydra_builder_store_free_percent is under hydra_builder_store_free_floor_percent, and it says so nowhere (reclaim space on the store or lower services.hydra-ci.builder.storeFreePercentFloor); and it pauses above its IO pressure threshold. The queue at hydra.home.lan/queue shows what waits (runbook docs/services/hydra.md)";
      query = "min_over_time(hydra_builds_unfinished[2h]) or absent(hydra_builds_unfinished)";
      target = 1;
      step = 300;
      interval = "30m";
      severity = "warning";
    };
    "signoz/rules/hydra-build-failed.json".source = mkRule {
      name = "Hydra Build Failed";
      description = "hydra_builds_failed_last_24h rose in the last 15 minutes: a build did not succeed. The job's page at hydra.home.lan has the log and the commit status in Forgejo is red (runbook docs/services/hydra.md)";
      query = "(delta(hydra_builds_failed_last_24h[15m]) > 0) or absent(hydra_builds_failed_last_24h)";
      target = 1;
      step = 300;
      interval = "5m";
      severity = "warning";
    };
  };

  dashboards = {
    "signoz/dashboards/overview.json".source =
      "${inputs.self}/modules/nixos/services/dashboards/overview.json";
    "signoz/dashboards/gpu.json".source = "${inputs.self}/modules/nixos/services/dashboards/gpu.json";
    "signoz/dashboards/dns.json".source = "${inputs.self}/modules/nixos/services/dashboards/dns.json";
    "signoz/dashboards/caddy.json".source =
      "${inputs.self}/modules/nixos/services/dashboards/caddy.json";
    "signoz/dashboards/telemetry-coverage.json".source =
      "${inputs.self}/modules/nixos/services/dashboards/telemetry-coverage.json";
    "signoz/dashboards/pool-storage.json".source =
      "${inputs.self}/modules/nixos/services/dashboards/pool-storage.json";
    "signoz/dashboards/gcp.json".source = "${inputs.self}/modules/nixos/services/dashboards/gcp.json";
    "signoz/dashboards/traces.json".source =
      "${inputs.self}/modules/nixos/services/dashboards/traces.json";
    "signoz/dashboards/browser-history.json".source =
      "${inputs.self}/modules/nixos/services/dashboards/browser-history.json";
    "signoz/dashboards/ai-meter.json".source = aiMeterDashboardSource;
    # rpi3-dns (2026-12-07): its node_exporter is scraped over the LAN and
    # renamed rpi3_node_*, so the evo-x2 dashboards above cannot show it.
    "signoz/dashboards/rpi3-dns.json".source =
      "${inputs.self}/modules/nixos/services/dashboards/rpi3-dns.json";
  };
}
