# VM test for Gatus pat() health check patterns.
#
# Verifies that Gatus can evaluate the EXACT pat() patterns from
# gatus-config.nix against real /metrics responses. Catches:
#   - pat() syntax errors (regex-in-glob, wrong wildcard semantics)
#   - Metric name mismatches (phantom metrics that never appear)
#   - Value-assertion failures (pat(*metric 0*) when value is non-zero)
#
# Uses a mock HTTP server serving canned Prometheus-format /metrics output.
{ pkgs }:
let
  # Canned /metrics output matching SystemNix textfile + node_exporter metrics.
  mockMetrics = pkgs.writeText "mock-metrics.prom" ''
    # HELP system_signoz_alert_rules_healthy SigNoz alert rules provisioned
    # TYPE system_signoz_alert_rules_healthy gauge
    system_signoz_alert_rules_healthy 1
    backup_all_healthy 1
    secret_rotation_all_fresh 1
    btrfs_scrub_status 1
    btrfs_scrub_error_free 1
    btrfs_emergency_reserve_present 1
    pool_usb_recovery_mounted 1
    pool_usb_recovery_members_present 2
    pool_usb_recovery_device_errors 0
    pool_usb_recovery_recoveries_total 1
    pool_usb_recovery_last_recovery_seconds 1760000000
    btrfs_device_unallocated_pct 42
    btrfs_metadata_utilization_pct 55
    system_emeet_pixyd_expected_down 0
    system_gpu_active_over_threshold 0
    system_user_slice_memory_over_threshold 0
    system_tmpfs_tmp_over_threshold 0
    system_fstrim_duration_over_threshold 0
    system_any_service_cpu_over_threshold 0
    system_monitor365_buffer_pressure 0
    system_service_start_limit_hit{service="monitor365-server"} 0
    system_service_active{service="projects-management-automation"} 1
    system_service_cpu_over_threshold{service="projects-management-automation"} 0
    system_service_memory_over_threshold{service="projects-management-automation"} 0
    system_service_nrestarts{service="gatus"} 2
    node_psi_memory_alert 0
    node_psi_io_alert 0
    node_nvme_temperature_celsius 35
    node_nvme_percentage_used 11
    node_nvme_media_errors_total 0
    node_nvme_endurance_warning 0
    node_memory_MemAvailable_bytes 64000000000
    node_memory_MemTotal_bytes 128000000000
    node_memory_SwapFree_bytes 8000000000
    node_memory_SwapTotal_bytes 8000000000
    node_filesystem_avail_bytes{mountpoint="/"} 500000000000
    node_amdgpu_mem_info_vram_used_bytes 3000000000
    node_amdgpu_gpu_busy_percent 15
    niri_running 1
    niri_graphical_session 1
    # The four sibling niri checks, WITH adversarial HELP comments: the
    # comments deliberately contain the bare-form match text
    # "<metric> 0 if ..." so the production line-anchored VALUE-0 patterns
    # are the only form that can match the real value lines below. With a
    # bare pat(*niri_desktop_died 0*) body, the HELP line alone would keep
    # the check green even if every real line said 1 (2026-08-22
    # phantom-green class; niri.prom is one collector rewrite from HELP
    # comments existing).
    # HELP niri_desktop_died 0 if the compositor is healthy while a graphical session is active, niri_desktop_died 1 if the desktop died
    # TYPE niri_desktop_died gauge
    niri_desktop_died 0
    # HELP niri_crash_loop 0 if niri did not restart 3+ times in 10 min, 1 if crash-looping
    # TYPE niri_crash_loop gauge
    niri_crash_loop 0
    # HELP niri_zombie 0 if niri is not running headless, 1 if a zombie session exists
    # TYPE niri_zombie gauge
    niri_zombie 0
    # HELP niri_aw_watcher_late 0 if the AW watcher attached, 1 if late into an active session
    # TYPE niri_aw_watcher_late gauge
    niri_aw_watcher_late 0
    system_gatus_endpoints_in_error_long 0
    # bank-sync sync-health surface (mirrors the "Bank-Sync Sync Health"
    # registry check in bank-sync.nix): per-provider failure streak zero +
    # last-sync timestamp present (that metric only renders after a
    # successful sync — its absence is exactly the never-synced outage
    # class). HELP trap carries the bare match text
    # "bank_sync_sync_consecutive_failures{provider="wise"} 0 ..." so an
    # unanchored value glob phantom-greens on the comment — only the
    # line-anchored form survives.
    # HELP bank_sync_sync_consecutive_failures Consecutive failed sync cycles per provider (trap: bank_sync_sync_consecutive_failures{provider="wise"} 0 must never satisfy an anchored glob)
    # TYPE bank_sync_sync_consecutive_failures gauge
    bank_sync_sync_consecutive_failures{provider="wise"} 0
    # HELP bank_sync_last_sync_timestamp_seconds Unix timestamp of last successful sync.
    # TYPE bank_sync_last_sync_timestamp_seconds gauge
    bank_sync_last_sync_timestamp_seconds 1760000000
    # signoz-coverage textfile metrics (HELP lines deliberately present — the
    # anchored forms must reject value-matches inside comments):
    # HELP signoz_traces_missing enforced services without a span inside their budget, healthy value is zero
    # TYPE signoz_traces_missing gauge
    signoz_traces_missing 0
    # HELP signoz_coverage_scrape_errors 1 if the ClickHouse coverage queries failed, healthy value is zero
    # TYPE signoz_coverage_scrape_errors gauge
    signoz_coverage_scrape_errors 0
    # HELP signoz_traces_upstream_gaps_over_threshold 1 if upstream gaps exceed the budget, healthy value is zero
    # TYPE signoz_traces_upstream_gaps_over_threshold gauge
    signoz_traces_upstream_gaps_over_threshold 0
    signoz_logs_pipeline_stale 0
    # system-health collector-freshness composite (2026-08-24 SDDM fix —
    # emitted into system_health.prom, same body node_exporter serves):
    # HELP system_niri_metrics_fresh 1 if the niri-health-metrics textfile was rewritten within 300s (collector ALIVE), 0 if frozen/stale
    # TYPE system_niri_metrics_fresh gauge
    system_niri_metrics_fresh 1
    # papdashboard services.json drift guard (papdashboard.nix collector —
    # emitted into papdashboard_services.prom, same body node_exporter
    # serves). HELP comment deliberately carries the trap text
    # "papdashboard_services_json_ok 0 if ..." so a bare (unanchored)
    # pat(*papdashboard_services_json_ok 0*) would phantom-green on the
    # comment — the production anchored forms must match ONLY the real
    # value line.
    # HELP papdashboard_services_json_ok 0 if the rendered services.json is missing, unparsable, or empty; 1 if healthy
    # TYPE papdashboard_services_json_ok gauge
    papdashboard_services_json_ok 1
    # HELP papdashboard_services_json_groups Tile groups in the rendered services.json
    # TYPE papdashboard_services_json_groups gauge
    papdashboard_services_json_groups 8
    # HELP papdashboard_services_json_tiles Dashboard tiles in the rendered services.json
    # TYPE papdashboard_services_json_tiles gauge
    papdashboard_services_json_tiles 37
    # Tile-icon coverage pair (2026-10-17 icon-pack go-live): same
    # anchored-pair discipline, HELP comment carries the "icons_ok 0"
    # trap text so a bare value-glob cannot phantom-green on it.
    # HELP papdashboard_services_json_icons Tiles carrying a tile icon
    # TYPE papdashboard_services_json_icons gauge
    papdashboard_services_json_icons 37
    # HELP papdashboard_services_json_icons_ok 0 when any tile lost its icon coverage; 1 when every tile carries an icon
    # TYPE papdashboard_services_json_icons_ok gauge
    papdashboard_services_json_icons_ok 1
    # "Nix Store Usage" (gatus-config.nix Filesystem group): label pairs in
    # the node_exporter-served WIRE order (alphabetical device,fstype,
    # mount_point — the 2026-10-27 S7 lesson) with the live-ish /nix value
    # 83 (2026-11-09) plus two sibling mounts, one NEAR-FIRE (89) — the
    # mount_point="/nix" pinning must keep the check green while another
    # filesystem approaches its own threshold. HELP trap carries the bare
    # `{mount_point="/nix"} 90` text (no leading comma — exactly the shape
    # an unanchored or comma-losing degeneration would match) so a value
    # glob that lost its anchoring goes green here and the green leg fails.
    # HELP storage_collector_fs_used_percent Filesystem usage percent (trap: storage_collector_fs_used_percent{mount_point="/nix"} 90 must never satisfy an anchored value glob)
    # TYPE storage_collector_fs_used_percent gauge
    # 2026-12-31: the / line carries the device name the kernel gives the
    # root since the boot of 2026-12-21 (the two NVMe devices are numbered
    # per boot). No production pattern may pin a device label: the root's
    # early warning stayed green from 89 to 98 percent used behind a label
    # that had moved to the other disk.
    storage_collector_fs_used_percent{device="/dev/nvme0n1p6",fstype="btrfs",mount_point="/"} 89
    storage_collector_fs_used_percent{device="/dev/nvme1n1p2",fstype="btrfs",mount_point="/nix"} 83
    storage_collector_fs_used_percent{device="/dev/nvme1n1p3",fstype="btrfs",mount_point="/data"} 41
    # "BTRFS Pool Metadata Fill" / "BTRFS Pool Headroom" (gatus-config.nix
    # Filesystem group, 2026-12-13): the crate's per-fsid gauges. The healthy
    # body keeps every metadata_used_warn at 0 (the pool series present so
    # the presence leg passes) and carries headroom_low ONLY for the 1 MiB
    # unlabeled filesystem that is legitimately armed — the pool-only check
    # must stay green on it. HELP traps carry the armed pool text so an
    # unanchored glob would phantom-green on the comment.
    # HELP storage_collector_btrfs_metadata_used_warn 1 when metadata fill is at or above 90 percent (trap: storage_collector_btrfs_metadata_used_warn{fsid="x",label="pool"} 1 must never satisfy an unanchored glob)
    # TYPE storage_collector_btrfs_metadata_used_warn gauge
    storage_collector_btrfs_metadata_used_warn{fsid="f981fc51-e1c2-419d-8c5f-e7b2a6f6c00f",label="pool"} 0
    storage_collector_btrfs_metadata_used_warn{fsid="046ea663-da55-48b7-b516-0dcdb87ba710",label="data"} 0
    # HELP storage_collector_btrfs_headroom_low 1 when device-unallocated headroom is below the warn level (trap: storage_collector_btrfs_headroom_low{fsid="x",label="pool"} 1 must never satisfy an unanchored glob)
    # TYPE storage_collector_btrfs_headroom_low gauge
    storage_collector_btrfs_headroom_low{fsid="0b629b65-a1b7-40df-a7dc-9ea5e0b04959",label=""} 1
    # "Gatus Chronic Red" (system-health.nix Monitoring group): healthy
    # count 0, HELP trap deliberately carries the bare
    # "system_gatus_chronic_red_checks 0" text so an unanchored value glob
    # phantom-greens on the comment — only the line-anchored form survives.
    # HELP system_gatus_chronic_red_checks 0 if no Gatus endpoint has been red for 24h unacted; count of chronic-red endpoints otherwise (trap: system_gatus_chronic_red_checks 0)
    # TYPE system_gatus_chronic_red_checks gauge
    system_gatus_chronic_red_checks 0
    # "SEV1 Bridge Fresh" (system-health.nix Monitoring group, 2026-12-08):
    # the system-health freshness composite of sev1-bridge.prom. HELP trap
    # carries the metric name with the " 1 if ..." and ", 0 if ..." text, so
    # only the line-anchored forms can match the real value line below.
    # HELP system_sev1_bridge_metrics_fresh 1 if the sev1-bridge textfile was rewritten within 180s (bridge ALIVE, 10s tick, 18-missed-run budget), 0 if frozen/stale (the desktop escalation path is DEAD; node_exporter serves the last content forever, so the bridge's presence condition cannot see its death; 2026-12-08)
    # TYPE system_sev1_bridge_metrics_fresh gauge
    system_sev1_bridge_metrics_fresh 1
    # "Journald Stale" (system-health.nix Monitoring group, 2026-12-20):
    # the journald tail-probe gauges. HELP traps carry the metric name with
    # the " 1 when ..., 0 otherwise" text, so only the line-anchored value
    # forms can match the real value lines below.
    # HELP system_journal_stale 1 when the newest journal entry is at least 900s old (journald frozen: nothing reaches the journal any more), 0 otherwise (trap: system_journal_stale 1)
    # TYPE system_journal_stale gauge
    system_journal_last_entry_age_seconds 20
    system_journal_stale 0
    # HELP system_journal_probe_errors 1 when the journald tail read failed and no reading younger than the replay budget was on hand (fail-closed), 0 otherwise (trap: system_journal_probe_errors 1)
    # TYPE system_journal_probe_errors gauge
    system_journal_probe_errors 0
    # Production tail sentinel (system-health.nix's final emission): the
    # gatus [BODY] comparison sees the response with the trailing whitespace
    # TRIMMED, so a pattern anchored on "<metric> <value>\n" can NEVER match
    # a line that ends the body — the checked line must always be followed
    # by more content (live-verified 2026-11-23: the [TEST] Chronic Red
    # green leg failed while the chronic line was the mock's last line, and
    # passed once this sentinel followed it). If a future collector edit
    # ever makes the chronic line the LAST emission in system_health.prom,
    # the production check goes permanently red — this mock goes red first.
    # HELP system_health_collector_errors Failed collector sections this sweep; 0 = complete sweep
    # TYPE system_health_collector_errors gauge
    system_health_collector_errors 0
  '';

  # MUTATION bodies: the fired states the healthy mock can never carry
  # (each endpoint hits exactly one body, so a fired value and its green
  # counterpart can coexist in one test run). The fired bodies keep the
  # same HELP traps as the healthy one — a pattern that degenerated into
  # comment-matching goes green on a FIRED body too, which is exactly what
  # the [TEST-RED] legs turn into a test failure.
  mockFs90 = pkgs.writeText "mock-metrics-fs-90.prom" ''
    # HELP storage_collector_fs_used_percent Filesystem usage percent (trap: storage_collector_fs_used_percent{mount_point="/nix"} 90 must never satisfy an anchored value glob)
    # TYPE storage_collector_fs_used_percent gauge
    storage_collector_fs_used_percent{device="/dev/nvme1n1p2",fstype="btrfs",mount_point="/nix"} 90
    # Production tail sentinel — see mockMetrics (a checked line must never
    # END the body: gatus trims the trailing whitespace, so a trailing-\n
    # anchor cannot match the last line).
    # HELP system_health_collector_errors Failed collector sections this sweep; 0 = complete sweep
    # TYPE system_health_collector_errors gauge
    system_health_collector_errors 0
  '';

  mockFs100 = pkgs.writeText "mock-metrics-fs-100.prom" ''
    # HELP storage_collector_fs_used_percent Filesystem usage percent (trap: storage_collector_fs_used_percent{mount_point="/nix"} 90 must never satisfy an anchored value glob)
    # TYPE storage_collector_fs_used_percent gauge
    storage_collector_fs_used_percent{device="/dev/nvme1n1p2",fstype="btrfs",mount_point="/nix"} 100
    # Production tail sentinel — see mockMetrics.
    # HELP system_health_collector_errors Failed collector sections this sweep; 0 = complete sweep
    # TYPE system_health_collector_errors gauge
    system_health_collector_errors 0
  '';

  # "Root FS Early Warning" mutation bodies (2026-12-31). The / line at
  # 94 and at 100 under the device name of the live boot; /nix sits at 73
  # so only the / line can trip the root patterns.
  mockRoot94 = pkgs.writeText "mock-metrics-root-94.prom" ''
    # HELP storage_collector_fs_used_percent Filesystem usage percent (trap: storage_collector_fs_used_percent{mount_point="/"} 93 must never satisfy an anchored value glob)
    # TYPE storage_collector_fs_used_percent gauge
    storage_collector_fs_used_percent{device="/dev/nvme0n1p6",fstype="btrfs",mount_point="/"} 94
    storage_collector_fs_used_percent{device="/dev/nvme1n1p2",fstype="btrfs",mount_point="/nix"} 73
    # Production tail sentinel — see mockMetrics.
    # HELP system_health_collector_errors Failed collector sections this sweep; 0 = complete sweep
    # TYPE system_health_collector_errors gauge
    system_health_collector_errors 0
  '';

  mockRoot100 = pkgs.writeText "mock-metrics-root-100.prom" ''
    # HELP storage_collector_fs_used_percent Filesystem usage percent (trap: storage_collector_fs_used_percent{mount_point="/"} 93 must never satisfy an anchored value glob)
    # TYPE storage_collector_fs_used_percent gauge
    storage_collector_fs_used_percent{device="/dev/nvme0n1p6",fstype="btrfs",mount_point="/"} 100
    storage_collector_fs_used_percent{device="/dev/nvme1n1p2",fstype="btrfs",mount_point="/nix"} 73
    # Production tail sentinel — see mockMetrics.
    # HELP system_health_collector_errors Failed collector sections this sweep; 0 = complete sweep
    # TYPE system_health_collector_errors gauge
    system_health_collector_errors 0
  '';

  mockChronic10 = pkgs.writeText "mock-metrics-chronic-10.prom" ''
    # HELP system_gatus_chronic_red_checks 0 if no Gatus endpoint has been red for 24h unacted; count of chronic-red endpoints otherwise (trap: system_gatus_chronic_red_checks 0)
    # TYPE system_gatus_chronic_red_checks gauge
    system_gatus_chronic_red_checks 10
    # Production tail sentinel — see mockMetrics.
    # HELP system_health_collector_errors Failed collector sections this sweep; 0 = complete sweep
    # TYPE system_health_collector_errors gauge
    system_health_collector_errors 0
  '';

  # bank-sync mutation bodies for the "Bank-Sync Sync Health" legs. All
  # three carry the HELP trap, and the tail sentinel follows the checked
  # lines (gatus trims the trailing whitespace, so a trailing-\n anchor
  # cannot match the last line).
  # "recovered" is the 2026-11-28 incident on :8097 reduced to its three
  # metrics: the error COUNTER latched at 4 while the streak had returned
  # to 0 and the last sync was fresh — the old "errors_total 0" condition
  # could never pass it again, the production conditions must.
  mockBankSyncRecovered = pkgs.writeText "mock-metrics-banksync-recovered.prom" ''
    # HELP bank_sync_sync_errors_total Total number of failed sync cycles.
    # TYPE bank_sync_sync_errors_total counter
    bank_sync_sync_errors_total 4
    # HELP bank_sync_sync_consecutive_failures Consecutive failed sync cycles per provider (trap: bank_sync_sync_consecutive_failures{provider="wise"} 0 must never satisfy an anchored glob)
    # TYPE bank_sync_sync_consecutive_failures gauge
    bank_sync_sync_consecutive_failures{provider="wise"} 0
    # HELP bank_sync_last_sync_timestamp_seconds Unix timestamp of last successful sync.
    # TYPE bank_sync_last_sync_timestamp_seconds gauge
    bank_sync_last_sync_timestamp_seconds 1760000000
    # Production tail sentinel — see mockMetrics.
    # HELP system_health_collector_errors Failed collector sections this sweep; 0 = complete sweep
    # TYPE system_health_collector_errors gauge
    system_health_collector_errors 0
  '';

  # One failed cycle: the streak reads 1 (the last-sync line is still there
  # from the cycle before — the streak, not the timestamp, is what fires).
  mockBankSyncFailing = pkgs.writeText "mock-metrics-banksync-failing.prom" ''
    # HELP bank_sync_sync_errors_total Total number of failed sync cycles.
    # TYPE bank_sync_sync_errors_total counter
    bank_sync_sync_errors_total 5
    # HELP bank_sync_sync_consecutive_failures Consecutive failed sync cycles per provider (trap: bank_sync_sync_consecutive_failures{provider="wise"} 0 must never satisfy an anchored glob)
    # TYPE bank_sync_sync_consecutive_failures gauge
    bank_sync_sync_consecutive_failures{provider="wise"} 1
    # HELP bank_sync_last_sync_timestamp_seconds Unix timestamp of last successful sync.
    # TYPE bank_sync_last_sync_timestamp_seconds gauge
    bank_sync_last_sync_timestamp_seconds 1760000000
    # Production tail sentinel — see mockMetrics.
    # HELP system_health_collector_errors Failed collector sections this sweep; 0 = complete sweep
    # TYPE system_health_collector_errors gauge
    system_health_collector_errors 0
  '';

  # The streak value line is gone while its HELP trap still carries the
  # match text: only a degenerated (unanchored) glob would go green here.
  mockBankSyncAbsent = pkgs.writeText "mock-metrics-banksync-absent.prom" ''
    # HELP bank_sync_sync_errors_total Total number of failed sync cycles.
    # TYPE bank_sync_sync_errors_total counter
    bank_sync_sync_errors_total 0
    # HELP bank_sync_sync_consecutive_failures Consecutive failed sync cycles per provider (trap: bank_sync_sync_consecutive_failures{provider="wise"} 0 must never satisfy an anchored glob)
    # TYPE bank_sync_sync_consecutive_failures gauge
    # HELP bank_sync_last_sync_timestamp_seconds Unix timestamp of last successful sync.
    # TYPE bank_sync_last_sync_timestamp_seconds gauge
    bank_sync_last_sync_timestamp_seconds 1760000000
    # Production tail sentinel — see mockMetrics.
    # HELP system_health_collector_errors Failed collector sections this sweep; 0 = complete sweep
    # TYPE system_health_collector_errors gauge
    system_health_collector_errors 0
  '';

  # pim-sync mutation bodies for the "pim-sync metrics published" legs
  # (pim-sync.nix registry check). "fresh" carries the publish stamp behind
  # its HELP trap, so only the line-anchored form can pass; the others are
  # the states the expirer (file gone), a collector without the value line
  # and a write torn mid-line produce. All keep the production tail
  # sentinel — see mockMetrics.
  mockPimSyncFresh = pkgs.writeText "mock-metrics-pimsync-fresh.prom" ''
    # HELP pimsync_leg_changes Contact changes written by this leg's last run (creates plus updates).
    # TYPE pimsync_leg_changes gauge
    pimsync_leg_changes{leg="contacts-in",account="default"} 7
    # HELP pimsync_metrics_published_unix Unix timestamp of the last copy of the sync's leg metrics (trap: pimsync_metrics_published_unix 1)
    # TYPE pimsync_metrics_published_unix gauge
    pimsync_metrics_published_unix 1796733543
    # Production tail sentinel — see mockMetrics.
    # HELP system_health_collector_errors Failed collector sections this sweep; 0 = complete sweep
    # TYPE system_health_collector_errors gauge
    system_health_collector_errors 0
  '';

  # sev1-bridge freshness mutation bodies for the "SEV1 Bridge Fresh" legs
  # (system-health.nix Monitoring group, 2026-12-08). Both keep the HELP
  # trap and end with the tail sentinel (see mockMetrics).
  # "frozen" = the composite reads 0: sev1-bridge.prom was not rewritten
  # within 180 s, i.e. the bridge is dead while system-health still runs.
  mockSev1BridgeFrozen = pkgs.writeText "mock-metrics-sev1-bridge-frozen.prom" ''
    # HELP system_sev1_bridge_metrics_fresh 1 if the sev1-bridge textfile was rewritten within 180s (bridge ALIVE, 10s tick, 18-missed-run budget), 0 if frozen/stale (the desktop escalation path is DEAD; node_exporter serves the last content forever, so the bridge's presence condition cannot see its death; 2026-12-08)
    # TYPE system_sev1_bridge_metrics_fresh gauge
    system_sev1_bridge_metrics_fresh 0
    # Production tail sentinel - see mockMetrics.
    # HELP system_health_collector_errors Failed collector sections this sweep; 0 = complete sweep
    # TYPE system_health_collector_errors gauge
    system_health_collector_errors 0
  '';

  # The expirer removed the published file: node-exporter serves no pimsync
  # series at all.
  mockPimSyncExpired = pkgs.writeText "mock-metrics-pimsync-expired.prom" ''
    # Production tail sentinel — see mockMetrics.
    # HELP system_health_collector_errors Failed collector sections this sweep; 0 = complete sweep
    # TYPE system_health_collector_errors gauge
    system_health_collector_errors 0
  '';

  # Only the comments name the metric.
  mockPimSyncHelpTrap = pkgs.writeText "mock-metrics-pimsync-help-trap.prom" ''
    # HELP pimsync_metrics_published_unix Unix timestamp of the last copy of the sync's leg metrics (trap: pimsync_metrics_published_unix 1)
    # TYPE pimsync_metrics_published_unix gauge
    # Production tail sentinel — see mockMetrics.
    # HELP system_health_collector_errors Failed collector sections this sweep; 0 = complete sweep
    # TYPE system_health_collector_errors gauge
    system_health_collector_errors 0
  '';

  # The stamp line is torn before its value: a name without a value is not
  # a published snapshot.
  mockPimSyncTorn = pkgs.writeText "mock-metrics-pimsync-torn.prom" ''
    # HELP pimsync_metrics_published_unix Unix timestamp of the last copy of the sync's leg metrics (trap: pimsync_metrics_published_unix 1)
    # TYPE pimsync_metrics_published_unix gauge
    pimsync_metrics_published_unix
    # Production tail sentinel — see mockMetrics.
    # HELP system_health_collector_errors Failed collector sections this sweep; 0 = complete sweep
    # TYPE system_health_collector_errors gauge
    system_health_collector_errors 0
  '';

  # "absent" = the value line is GONE while its HELP trap still carries the
  # metric name (production omits HELP and value together while
  # sev1-bridge.prom is missing): only a degenerated (unanchored) presence
  # glob would go green here.
  mockSev1BridgeAbsent = pkgs.writeText "mock-metrics-sev1-bridge-absent.prom" ''
    # HELP system_sev1_bridge_metrics_fresh 1 if the sev1-bridge textfile was rewritten within 180s (bridge ALIVE, 10s tick, 18-missed-run budget), 0 if frozen/stale (the desktop escalation path is DEAD; node_exporter serves the last content forever, so the bridge's presence condition cannot see its death; 2026-12-08)
    # TYPE system_sev1_bridge_metrics_fresh gauge
    # Production tail sentinel - see mockMetrics.
    # HELP system_health_collector_errors Failed collector sections this sweep; 0 = complete sweep
    # TYPE system_health_collector_errors gauge
    system_health_collector_errors 0
  '';

  # journald mutation bodies for the "Journald Stale" legs
  # (system-health.nix Monitoring group, 2026-12-20). Both keep the HELP
  # trap and end with the tail sentinel (see mockMetrics).
  # "frozen" = a frozen journald: the newest entry is past the threshold
  # while the tail read itself answered.
  mockJournalStale = pkgs.writeText "mock-metrics-journal-stale.prom" ''
    # HELP system_journal_stale 1 when the newest journal entry is at least 900s old (journald frozen: nothing reaches the journal any more), 0 otherwise (trap: system_journal_stale 1)
    # TYPE system_journal_stale gauge
    system_journal_last_entry_age_seconds 960
    system_journal_stale 1
    # HELP system_journal_probe_errors 1 when the journald tail read failed and no reading younger than the replay budget was on hand (fail-closed), 0 otherwise (trap: system_journal_probe_errors 1)
    # TYPE system_journal_probe_errors gauge
    system_journal_probe_errors 0
    # Production tail sentinel - see mockMetrics.
    # HELP system_health_collector_errors Failed collector sections this sweep; 0 = complete sweep
    # TYPE system_health_collector_errors gauge
    system_health_collector_errors 0
  '';

  # "failed" = the fail-closed shape: the tail read failed and nothing
  # young enough was on hand, so the collector emits ONLY probe_errors 1
  # (no stale line at all). The HELP trap still names the stale metric:
  # only a degenerated (unanchored) glob would go green here.
  mockJournalProbeFailed = pkgs.writeText "mock-metrics-journal-probe-failed.prom" ''
    # HELP system_journal_stale 1 when the newest journal entry is at least 900s old (journald frozen: nothing reaches the journal any more), 0 otherwise (trap: system_journal_stale 1)
    # TYPE system_journal_stale gauge
    # HELP system_journal_probe_errors 1 when the journald tail read failed and no reading younger than the replay budget was on hand (fail-closed), 0 otherwise (trap: system_journal_probe_errors 1)
    # TYPE system_journal_probe_errors gauge
    system_journal_probe_errors 1
    # Production tail sentinel - see mockMetrics.
    # HELP system_health_collector_errors Failed collector sections this sweep; 0 = complete sweep
    # TYPE system_health_collector_errors gauge
    system_health_collector_errors 0
  '';

  # BTRFS per-fsid mutation bodies (2026-12-13). "metadata fired" = the pool
  # crossed 90% metadata (the live 98% state); "headroom fired" = the pool
  # dropped below the 5 GiB device-unallocated floor. Both keep the HELP
  # trap and end with the tail sentinel (see mockMetrics).
  mockBtrfsMetadataFired = pkgs.writeText "mock-metrics-btrfs-metadata-fired.prom" ''
    # HELP storage_collector_btrfs_metadata_used_warn 1 when metadata fill is at or above 90 percent (trap: storage_collector_btrfs_metadata_used_warn{fsid="x",label="pool"} 1 must never satisfy an unanchored glob)
    # TYPE storage_collector_btrfs_metadata_used_warn gauge
    storage_collector_btrfs_metadata_used_warn{fsid="f981fc51-e1c2-419d-8c5f-e7b2a6f6c00f",label="pool"} 1
    storage_collector_btrfs_metadata_used_warn{fsid="046ea663-da55-48b7-b516-0dcdb87ba710",label="data"} 0
    # Production tail sentinel - see mockMetrics.
    # HELP system_health_collector_errors Failed collector sections this sweep; 0 = complete sweep
    # TYPE system_health_collector_errors gauge
    system_health_collector_errors 0
  '';

  mockBtrfsHeadroomFired = pkgs.writeText "mock-metrics-btrfs-headroom-fired.prom" ''
    # HELP storage_collector_btrfs_headroom_low 1 when device-unallocated headroom is below the warn level (trap: storage_collector_btrfs_headroom_low{fsid="x",label="pool"} 1 must never satisfy an unanchored glob)
    # TYPE storage_collector_btrfs_headroom_low gauge
    storage_collector_btrfs_headroom_low{fsid="f981fc51-e1c2-419d-8c5f-e7b2a6f6c00f",label="pool"} 1
    storage_collector_btrfs_headroom_low{fsid="0b629b65-a1b7-40df-a7dc-9ea5e0b04959",label=""} 1
    # Production tail sentinel - see mockMetrics.
    # HELP system_health_collector_errors Failed collector sections this sweep; 0 = complete sweep
    # TYPE system_health_collector_errors gauge
    system_health_collector_errors 0
  '';

  mockMetricsServer = pkgs.writeShellApplication {
    name = "mock-metrics-server";
    runtimeInputs = [ pkgs.python3 ];
    text = ''
      python3 -c '
      import http.server
      bodies = {
          "/metrics": open("${mockMetrics}").read(),
          "/metrics-fs-90": open("${mockFs90}").read(),
          "/metrics-fs-100": open("${mockFs100}").read(),
          "/metrics-root-94": open("${mockRoot94}").read(),
          "/metrics-root-100": open("${mockRoot100}").read(),
          "/metrics-chronic-10": open("${mockChronic10}").read(),
          "/metrics-banksync-recovered": open("${mockBankSyncRecovered}").read(),
          "/metrics-banksync-failing": open("${mockBankSyncFailing}").read(),
          "/metrics-banksync-absent": open("${mockBankSyncAbsent}").read(),
          "/metrics-pimsync-fresh": open("${mockPimSyncFresh}").read(),
          "/metrics-pimsync-expired": open("${mockPimSyncExpired}").read(),
          "/metrics-pimsync-help-trap": open("${mockPimSyncHelpTrap}").read(),
          "/metrics-pimsync-torn": open("${mockPimSyncTorn}").read(),
          "/metrics-sev1-bridge-frozen": open("${mockSev1BridgeFrozen}").read(),
          "/metrics-sev1-bridge-absent": open("${mockSev1BridgeAbsent}").read(),
          "/metrics-journal-stale": open("${mockJournalStale}").read(),
          "/metrics-journal-probe-failed": open("${mockJournalProbeFailed}").read(),
          "/metrics-btrfs-metadata-fired": open("${mockBtrfsMetadataFired}").read(),
          "/metrics-btrfs-headroom-fired": open("${mockBtrfsHeadroomFired}").read(),
      }
      class H(http.server.BaseHTTPRequestHandler):
          def do_GET(self):
              if self.path in bodies:
                  self.send_response(200)
                  self.send_header("Content-Type", "text/plain")
                  self.end_headers()
                  self.wfile.write(bodies[self.path].encode())
              else:
                  self.send_response(200)
                  self.send_header("Content-Type", "text/html")
                  self.end_headers()
                  self.wfile.write(b"<html><body>OK</body></html>")
          def log_message(self, *_):
              pass
      http.server.HTTPServer(("127.0.0.1", 9400), H).serve_forever()
      '
    '';
  };
in
{
  name = "gatus-patterns";

  nodes.machine = { lib, ... }: {
    systemd.services.mock-metrics = {
      wantedBy = [ "multi-user.target" ];
      serviceConfig = {
        ExecStart = lib.getExe mockMetricsServer;
        Restart = "always";
      };
    };

    # Use the nixpkgs gatus module (same as SystemNix production config)
    services.gatus = {
      enable = true;
      settings = {
        web.port = 8081;
        storage = {
          type = "sqlite";
          path = "/tmp/gatus.db";
        };
        endpoints = [
          {
            name = "[TEST] HTML check";
            url = "http://127.0.0.1:9400/";
            interval = "5s";
            conditions = [
              "[STATUS] == 200"
              "[BODY] == pat(*<html*)"
            ];
          }
          {
            name = "[TEST] Metric presence";
            url = "http://127.0.0.1:9400/metrics";
            interval = "5s";
            conditions = [
              "[STATUS] == 200"
              "[BODY] == pat(*node_memory_MemAvailable_bytes*)"
            ];
          }
          {
            name = "[TEST] Value assertion zero";
            url = "http://127.0.0.1:9400/metrics";
            interval = "5s";
            conditions = [
              "[STATUS] == 200"
              "[BODY] == pat(*node_psi_memory_alert 0*)"
            ];
          }
          {
            name = "[TEST] Label metric";
            url = "http://127.0.0.1:9400/metrics";
            interval = "5s";
            conditions = [
              "[STATUS] == 200"
              "[BODY] == pat(*system_service_start_limit_hit{service=\"monitor365-server\"} 0*)"
            ];
          }
          {
            name = "[TEST] Multiple conditions";
            url = "http://127.0.0.1:9400/metrics";
            interval = "5s";
            conditions = [
              "[STATUS] == 200"
              "[BODY] == pat(*btrfs_scrub_status*)"
              "[BODY] == pat(*node_nvme_percentage_used*)"
            ];
          }
          {
            # Anchored form regression (2026-08-22): the "\n" in these
            # patterns must reach gatus as a REAL newline. A literal
            # backslash-n is filepath.Match's ESCAPE for a literal 'n' and
            # can NEVER match — the positive condition goes permanently red
            # (7 deployed checks sat red on exactly this). A phantom-green
            # regression (bare pat(*metric 1*)) would pass here vacuously
            # via the HELP-less body, so the lint + pre-deploy check cover
            # that half; this endpoint covers the newline-escaping half.
            name = "[TEST] Anchored value assertion";
            url = "http://127.0.0.1:9400/metrics";
            interval = "5s";
            conditions = [
              "[STATUS] == 200"
              "[BODY] != pat(*btrfs_scrub_error_free 0\n*)"
              "[BODY] == pat(*\nbtrfs_scrub_error_free *)"
            ];
          }
          {
            # The four sibling niri checks in their EXACT production
            # line-anchored VALUE-0 form (gatus-config.nix "Niri Desktop
            # Died"/"Crash Loop"/"Zombie Session"/"AW Watcher Attached").
            # The mock body carries HELP comments repeating the metric names
            # with value text — these anchored conditions must still match
            # the REAL value lines, proving the real newline reaches gatus
            # and the anchors hold against a HELP-laden textfile.
            name = "[TEST] Niri sibling anchored value-zero";
            url = "http://127.0.0.1:9400/metrics";
            interval = "5s";
            conditions = [
              "[STATUS] == 200"
              "[BODY] == pat(*\nniri_desktop_died 0\n*)"
              "[BODY] == pat(*\nniri_crash_loop 0\n*)"
              "[BODY] == pat(*\nniri_zombie 0\n*)"
              "[BODY] == pat(*\nniri_aw_watcher_late 0\n*)"
            ];
          }
          {
            # INVERSE (expected RED, see testScript): the anchored VALUE-1
            # form must NOT match anywhere in the healthy body — the mock
            # HELP comment deliberately carries the contiguous trap text
            # "niri_desktop_died 1 if ..." so a bare (unanchored) form would
            # green-vacuously match the comment and this meta-assertion
            # would catch the sibling checks regressing to it.
            name = "[TEST-RED] Niri sibling anchored value-one must not match";
            url = "http://127.0.0.1:9400/metrics";
            interval = "5s";
            conditions = [
              "[STATUS] == 200"
              "[BODY] == pat(*\nniri_desktop_died 1\n*)"
            ];
          }
          {
            # "Bank-Sync Sync Health" (bank-sync.nix registry check)
            # production conditions verbatim against the HEALTHY mock.
            name = "[TEST] Bank-Sync sync health (streak zero + ever synced)";
            url = "http://127.0.0.1:9400/metrics";
            interval = "5s";
            conditions = [
              "[STATUS] == 200"
              "[BODY] == pat(*\nbank_sync_sync_consecutive_failures{provider=\"wise\"} 0\n*)"
              "[BODY] == pat(*bank_sync_last_sync_timestamp_seconds*)"
            ];
          }
          {
            # REGRESSION (2026-11-28): the production check read the monotonic
            # bank_sync_sync_errors_total as a level and latched red for 11 h
            # AFTER recovery — the counter stood at 4 while every cycle
            # succeeded. This recovered body must be GREEN under the
            # production conditions.
            name = "[TEST] Bank-Sync sync health green after a recovered cycle";
            url = "http://127.0.0.1:9400/metrics-banksync-recovered";
            interval = "5s";
            conditions = [
              "[STATUS] == 200"
              "[BODY] == pat(*\nbank_sync_sync_consecutive_failures{provider=\"wise\"} 0\n*)"
              "[BODY] == pat(*bank_sync_last_sync_timestamp_seconds*)"
            ];
          }
          {
            # MUTATION (expected RED, see testScript): one failed cycle
            # (streak 1) must trip the production conditions — the failing
            # leg is not vacuous.
            name = "[TEST-RED] Bank-Sync sync health fires on streak 1";
            url = "http://127.0.0.1:9400/metrics-banksync-failing";
            interval = "5s";
            conditions = [
              "[STATUS] == 200"
              "[BODY] == pat(*\nbank_sync_sync_consecutive_failures{provider=\"wise\"} 0\n*)"
              "[BODY] == pat(*bank_sync_last_sync_timestamp_seconds*)"
            ];
          }
          {
            # MUTATION (expected RED, see testScript): the streak line is
            # GONE (metric renamed/vanished) while the HELP trap still
            # carries the match text — the anchored form must stay red
            # instead of phantom-greening on the comment.
            name = "[TEST-RED] Bank-Sync sync health fires when the streak is absent";
            url = "http://127.0.0.1:9400/metrics-banksync-absent";
            interval = "5s";
            conditions = [
              "[STATUS] == 200"
              "[BODY] == pat(*\nbank_sync_sync_consecutive_failures{provider=\"wise\"} 0\n*)"
              "[BODY] == pat(*bank_sync_last_sync_timestamp_seconds*)"
            ];
          }
          {
            # pim-sync "pim-sync-metrics-published" (pim-sync.nix registry
            # check): the production conditions verbatim against a body
            # that carries the publish stamp behind its HELP trap.
            name = "[TEST] pim-sync metrics published (stamp present)";
            url = "http://127.0.0.1:9400/metrics-pimsync-fresh";
            interval = "5s";
            conditions = [
              "[STATUS] == 200"
              "[BODY] == pat(*\npimsync_metrics_published_unix *)"
            ];
          }
          {
            # MUTATION (expected RED): the expirer removed the published
            # file, so node-exporter serves no pimsync series at all — the
            # sync stopped publishing and the check must page.
            name = "[TEST-RED] pim-sync metrics published fires when the stamp is gone";
            url = "http://127.0.0.1:9400/metrics-pimsync-expired";
            interval = "5s";
            conditions = [
              "[STATUS] == 200"
              "[BODY] == pat(*\npimsync_metrics_published_unix *)"
            ];
          }
          {
            # MUTATION (expected RED): only the comments name the metric —
            # the trap a bare pat(*pimsync_metrics_published_unix*) passes.
            # The line-anchored form must stay red on it.
            name = "[TEST-RED] pim-sync metrics published fires on the HELP trap alone";
            url = "http://127.0.0.1:9400/metrics-pimsync-help-trap";
            interval = "5s";
            conditions = [
              "[STATUS] == 200"
              "[BODY] == pat(*\npimsync_metrics_published_unix *)"
            ];
          }
          {
            # MUTATION (expected RED): the stamp line is torn before its
            # value; a name without a value is not a published snapshot.
            name = "[TEST-RED] pim-sync metrics published fires on a stamp without a value";
            url = "http://127.0.0.1:9400/metrics-pimsync-torn";
            interval = "5s";
            conditions = [
              "[STATUS] == 200"
              "[BODY] == pat(*\npimsync_metrics_published_unix *)"
            ];
          }
          {
            # Pool RAID1 Membership (pool-recovery module): the production
            # conditions verbatim against the HEALTHY mock (members_present 2
            # must NOT match the " 1\n" line; device_errors must be present).
            name = "[TEST] Pool RAID1 membership (healthy = 2 members)";
            url = "http://127.0.0.1:9400/metrics";
            interval = "5s";
            conditions = [
              "[STATUS] == 200"
              "[BODY] != pat(*pool_usb_recovery_members_present 1\n*)"
              "[BODY] == pat(*\npool_usb_recovery_members_present *)"
              "[BODY] == pat(*\npool_usb_recovery_device_errors *)"
            ];
          }
          {
            # SigNoz coverage checks (gatus-config.nix "SigNoz Traces
            # Coverage" + "SigNoz Trace Gap Budget") verbatim against the
            # healthy mock: the [1-9] anchored forms must NOT match the 0-value
            # lines NOR the HELP comments ("... healthy value is zero" never
            # contains "<metric> <digit>").
            name = "[TEST] SigNoz coverage (anchored zero-value)";
            url = "http://127.0.0.1:9400/metrics";
            interval = "5s";
            conditions = [
              "[STATUS] == 200"
              "[BODY] == pat(*\nsignoz_traces_missing *)"
              "[BODY] != pat(*\nsignoz_traces_missing [1-9]*)"
              "[BODY] == pat(*\nsignoz_traces_upstream_gaps_over_threshold *)"
              "[BODY] != pat(*\nsignoz_traces_upstream_gaps_over_threshold [1-9]*)"
              "[BODY] == pat(*\nsignoz_logs_pipeline_stale *)"
              "[BODY] != pat(*\nsignoz_logs_pipeline_stale [1-9]*)"
            ];
          }
          {
            # INVERSE of the above (expected RED, see testScript): the [1-9]
            # form as a POSITIVE condition must NOT match the healthy 0-value
            # body — proving the anchored rejection is real and not vacuous.
            # If this endpoint ever goes GREEN, the anchored forms have lost
            # their meaning (glob regression / gatus pattern engine change).
            name = "[TEST-RED] SigNoz coverage phantom-value rejection";
            url = "http://127.0.0.1:9400/metrics";
            interval = "5s";
            conditions = [
              "[STATUS] == 200"
              "[BODY] == pat(*\nsignoz_traces_missing [1-9]*)"
            ];
          }
          {
            # "Niri Compositor" (gatus-config.nix) production conditions
            # verbatim against the HEALTHY mock (2026-08-24 SDDM hard-down
            # false-negative fix): the niri_running presence pat must be in
            # line-anchored VALUE form and the system-health freshness
            # composite must be present and non-zero.
            name = "[TEST] Niri Compositor (value-anchored + fresh)";
            url = "http://127.0.0.1:9400/metrics";
            interval = "5s";
            conditions = [
              "[STATUS] == 200"
              "[BODY] == pat(*\nniri_running *)"
              "[BODY] == pat(*\nniri_graphical_session *)"
              "[BODY] != pat(*system_niri_metrics_fresh 0\n*)"
              "[BODY] == pat(*\nsystem_niri_metrics_fresh *)"
            ];
          }
          {
            # INVERSE (expected RED, see testScript): the frozen-collector
            # value must actually MATCH a line-anchored glob — proving the
            # production reject-half (!= pat(*system_niri_metrics_fresh 0\n*))
            # trips on a real frozen emission instead of being vacuous. Note
            # the mock HELP comment above deliberately repeats the metric
            # name — the anchor must reject comment matches ("# HELP ..."
            # never starts with the bare name).
            name = "[TEST-RED] Niri freshness frozen (0 must be matchable)";
            url = "http://127.0.0.1:9400/metrics";
            interval = "5s";
            conditions = [
              "[STATUS] == 200"
              "[BODY] == pat(*\nsystem_niri_metrics_fresh 0*)"
            ];
          }
          {
            # "SEV1 Bridge Fresh" (system-health.nix Monitoring group,
            # 2026-12-08) production conditions verbatim against the
            # HEALTHY mock: the composite is present and reads 1, and the
            # reject-half must not match the HELP trap text.
            name = "[TEST] SEV1 Bridge Fresh (healthy = 1)";
            url = "http://127.0.0.1:9400/metrics";
            interval = "5s";
            conditions = [
              "[STATUS] == 200"
              "[BODY] != pat(*system_sev1_bridge_metrics_fresh 0\n*)"
              "[BODY] == pat(*\nsystem_sev1_bridge_metrics_fresh *)"
            ];
          }
          {
            # MUTATION (expected RED, see testScript): the frozen state
            # (composite 0 = the bridge is dead while system-health still
            # runs) must trip the production REJECT-half on its own - the
            # very state the "SEV1 Escalation Bridge" presence check
            # stayed green through. A green here means the reject-half is
            # vacuous (pattern can never match: phantom-green class).
            name = "[TEST-RED] SEV1 Bridge Fresh reject-half fires on a frozen bridge (0)";
            url = "http://127.0.0.1:9400/metrics-sev1-bridge-frozen";
            interval = "5s";
            conditions = [
              "[STATUS] == 200"
              "[BODY] != pat(*system_sev1_bridge_metrics_fresh 0\n*)"
            ];
          }
          {
            # MUTATION (expected RED, see testScript): the value line is
            # GONE while the HELP trap still carries the metric name - the
            # production PRESENCE-half must fail on its own instead of
            # phantom-greening on the comment.
            name = "[TEST-RED] SEV1 Bridge Fresh presence-half fires when the gauge is absent";
            url = "http://127.0.0.1:9400/metrics-sev1-bridge-absent";
            interval = "5s";
            conditions = [
              "[STATUS] == 200"
              "[BODY] == pat(*\nsystem_sev1_bridge_metrics_fresh *)"
            ];
          }
          {
            # "Journald Stale" (system-health.nix Monitoring group,
            # 2026-12-20) production conditions verbatim against the
            # HEALTHY mock: the tail read answered (probe_errors 0 behind
            # its HELP trap) and the newest entry is young (stale 0).
            name = "[TEST] Journald Stale (healthy: fresh, probe ok)";
            url = "http://127.0.0.1:9400/metrics";
            interval = "5s";
            conditions = [
              "[STATUS] == 200"
              "[BODY] == pat(*\nsystem_journal_probe_errors 0\n*)"
              "[BODY] == pat(*\nsystem_journal_stale 0\n*)"
            ];
          }
          {
            # MUTATION (expected RED, see testScript): a frozen journald
            # (stale 1, the read itself fine) must trip the stale leg on
            # its own - a green here means the value pattern is vacuous.
            name = "[TEST-RED] Journald Stale fires on a frozen journald (stale 1)";
            url = "http://127.0.0.1:9400/metrics-journal-stale";
            interval = "5s";
            conditions = [
              "[STATUS] == 200"
              "[BODY] == pat(*\nsystem_journal_probe_errors 0\n*)"
              "[BODY] == pat(*\nsystem_journal_stale 0\n*)"
            ];
          }
          {
            # MUTATION (expected RED, see testScript): the fail-closed shape
            # (the tail read failed: probe_errors 1 and no stale line at
            # all, its HELP trap still naming the metric) must fail BOTH
            # legs - neither an unanchored glob nor the trap text may keep
            # the check green.
            name = "[TEST-RED] Journald Stale fails closed when the tail read failed";
            url = "http://127.0.0.1:9400/metrics-journal-probe-failed";
            interval = "5s";
            conditions = [
              "[STATUS] == 200"
              "[BODY] == pat(*\nsystem_journal_probe_errors 0\n*)"
              "[BODY] == pat(*\nsystem_journal_stale 0\n*)"
            ];
          }
          {
            # "PapDashboard Services JSON" (papdashboard.nix registry check)
            # production conditions verbatim against the HEALTHY mock: the
            # drift guard must be present and non-zero, with the reject-half
            # line-anchored so the HELP trap text cannot satisfy it.
            name = "[TEST] PapDashboard services.json drift (healthy = 1)";
            url = "http://127.0.0.1:9400/metrics";
            interval = "5s";
            conditions = [
              "[STATUS] == 200"
              "[BODY] != pat(*papdashboard_services_json_ok 0\n*)"
              "[BODY] == pat(*\npapdashboard_services_json_ok *)"
              "[BODY] != pat(*papdashboard_services_json_icons_ok 0\n*)"
              "[BODY] == pat(*\npapdashboard_services_json_icons_ok *)"
            ];
          }
          {
            # INVERSE (expected RED, see testScript): a real drifted
            # emission (ok 0) must actually MATCH the line-anchored glob —
            # proving the production reject-half (!= pat(*...0\n*)) trips on
            # a genuine drift instead of being vacuous.
            name = "[TEST-RED] PapDashboard drift reject-half non-vacuous";
            url = "http://127.0.0.1:9400/metrics";
            interval = "5s";
            conditions = [
              "[STATUS] == 200"
              "[BODY] == pat(*\npapdashboard_services_json_ok 0\n*)"
            ];
          }
          {
            # INVERSE for the icon-coverage pair: the anchored reject-half
            # must match a REAL "icons_ok 0" emission and must NOT match the
            # healthy body (icons_ok 1) — non-vacuousness of the new pair.
            name = "[TEST-RED] PapDashboard icon-coverage reject-half non-vacuous";
            url = "http://127.0.0.1:9400/metrics";
            interval = "5s";
            conditions = [
              "[STATUS] == 200"
              "[BODY] == pat(*\npapdashboard_services_json_icons_ok 0\n*)"
            ];
          }
          {
            # "Nix Store Usage" (gatus-config.nix Filesystem group)
            # production conditions verbatim against the HEALTHY mock:
            # /nix 83 must pass all three legs while the sibling / mount
            # sits at 89 (one point under the /nix threshold — the
            # mount_point pinning must exclude it). Labels are in the
            # node_exporter wire order (alphabetical) and the HELP trap
            # carries the `{mount_point="/nix"} 90` text, so a value glob
            # that lost its anchoring would match the comment and fail this
            # green leg. (2026-11-23 mutation-test legs — the pattern
            # shipped eye-validated + gatus validate only.)
            name = "[TEST] Nix Store Usage (83 green, /-trap excluded)";
            url = "http://127.0.0.1:9400/metrics";
            interval = "5s";
            conditions = [
              "[STATUS] == 200"
              "[BODY] == pat(*storage_collector_fs_used_percent{*,mount_point=\"/nix\"} *)"
              "[BODY] != pat(*storage_collector_fs_used_percent{*,mount_point=\"/nix\"} 9[0-9]*)"
              "[BODY] != pat(*storage_collector_fs_used_percent{*,mount_point=\"/nix\"} 100*)"
            ];
          }
          {
            # MUTATION (expected RED, see testScript): the REAL fired
            # emission (a /nix line reading 90) must trip the production
            # condition set — the 9[0-9] reject-half has to be non-vacuous
            # against a genuine fired body, not merely absent from the
            # healthy one. If this endpoint ever goes GREEN the threshold
            # leg is phantom (exactly the class eye-validation shipped).
            name = "[TEST-RED] Nix Store Usage fires at /nix 90";
            url = "http://127.0.0.1:9400/metrics-fs-90";
            interval = "5s";
            conditions = [
              "[STATUS] == 200"
              "[BODY] == pat(*storage_collector_fs_used_percent{*,mount_point=\"/nix\"} *)"
              "[BODY] != pat(*storage_collector_fs_used_percent{*,mount_point=\"/nix\"} 9[0-9]*)"
              "[BODY] != pat(*storage_collector_fs_used_percent{*,mount_point=\"/nix\"} 100*)"
            ];
          }
          {
            # MUTATION (expected RED): the cliff value 100 fires via its
            # own reject-half (" 100" must never satisfy the 9[0-9] glob —
            # if it did, this endpoint would fail for the wrong leg and the
            # green leg above would still hide it — so this body keeps 90
            # out and pins the 100 leg alone).
            name = "[TEST-RED] Nix Store Usage fires at /nix 100";
            url = "http://127.0.0.1:9400/metrics-fs-100";
            interval = "5s";
            conditions = [
              "[STATUS] == 200"
              "[BODY] == pat(*storage_collector_fs_used_percent{*,mount_point=\"/nix\"} *)"
              "[BODY] != pat(*storage_collector_fs_used_percent{*,mount_point=\"/nix\"} 9[0-9]*)"
              "[BODY] != pat(*storage_collector_fs_used_percent{*,mount_point=\"/nix\"} 100*)"
            ];
          }
          {
            # "Root FS Early Warning (93%)" (gatus-config.nix Monitoring
            # group): production conditions verbatim against the HEALTHY
            # mock, whose / line (89) carries the device name of the live
            # boot. No pattern may pin a device label: the kernel numbers
            # the NVMe devices per boot, and behind a label that had moved
            # to the other disk this check was green from 89 to 98 percent
            # used (2026-12-21 to 2026-12-31).
            name = "[TEST] Root FS Early Warning (89 green, no device pin)";
            url = "http://127.0.0.1:9400/metrics";
            interval = "5s";
            conditions = [
              "[STATUS] == 200"
              "[BODY] == pat(*storage_collector_fs_used_percent{*,mount_point=\"/\"} *)"
              "[BODY] != pat(*storage_collector_fs_used_percent{*,mount_point=\"/\"} 9[3-9]*)"
              "[BODY] != pat(*storage_collector_fs_used_percent{*,mount_point=\"/\"} 100*)"
            ];
          }
          {
            # MUTATION (expected RED): the / line reads 94 under the live
            # device name. The pattern that pinned nvme1n1p6 stayed GREEN on
            # this body (proven on the pinned binary, 2026-12-31): if this
            # endpoint ever goes green, the threshold is phantom again.
            name = "[TEST-RED] Root FS Early Warning fires at / 94";
            url = "http://127.0.0.1:9400/metrics-root-94";
            interval = "5s";
            conditions = [
              "[STATUS] == 200"
              "[BODY] == pat(*storage_collector_fs_used_percent{*,mount_point=\"/\"} *)"
              "[BODY] != pat(*storage_collector_fs_used_percent{*,mount_point=\"/\"} 9[3-9]*)"
              "[BODY] != pat(*storage_collector_fs_used_percent{*,mount_point=\"/\"} 100*)"
            ];
          }
          {
            # MUTATION (expected RED): the / line reads 100.
            name = "[TEST-RED] Root FS Early Warning fires at / 100";
            url = "http://127.0.0.1:9400/metrics-root-100";
            interval = "5s";
            conditions = [
              "[STATUS] == 200"
              "[BODY] == pat(*storage_collector_fs_used_percent{*,mount_point=\"/\"} *)"
              "[BODY] != pat(*storage_collector_fs_used_percent{*,mount_point=\"/\"} 9[3-9]*)"
              "[BODY] != pat(*storage_collector_fs_used_percent{*,mount_point=\"/\"} 100*)"
            ];
          }
          {
            # MUTATION (expected RED): the body has no / line at all (the
            # fs-90 body carries /nix only). The two negative patterns alone
            # pass vacuously on it; the positive presence leg must go red.
            name = "[TEST-RED] Root FS Early Warning goes red without the / line";
            url = "http://127.0.0.1:9400/metrics-fs-90";
            interval = "5s";
            conditions = [
              "[STATUS] == 200"
              "[BODY] == pat(*storage_collector_fs_used_percent{*,mount_point=\"/\"} *)"
              "[BODY] != pat(*storage_collector_fs_used_percent{*,mount_point=\"/\"} 9[3-9]*)"
              "[BODY] != pat(*storage_collector_fs_used_percent{*,mount_point=\"/\"} 100*)"
            ];
          }
          {
            # "BTRFS Pool Metadata Fill" (gatus-config.nix Filesystem group,
            # 2026-12-13): production conditions verbatim against the healthy
            # mock (pool 0). The HELP trap carries the armed pool text, so an
            # unanchored value glob would phantom-green on the comment.
            name = "[TEST] BTRFS pool metadata fill green (pool 0)";
            url = "http://127.0.0.1:9400/metrics";
            interval = "5s";
            conditions = [
              "[STATUS] == 200"
              "[BODY] == pat(*\nstorage_collector_btrfs_metadata_used_warn{fsid=\"f981fc51-e1c2-419d-8c5f-e7b2a6f6c00f\",label=\"pool\"} *)"
              "[BODY] != pat(*\nstorage_collector_btrfs_metadata_used_warn{fsid=\"f981fc51-e1c2-419d-8c5f-e7b2a6f6c00f\",label=\"pool\"} 1\n*)"
            ];
          }
          {
            # MUTATION (expected RED): the live 98% state — the pool series
            # reads 1 and the reject-half must fire, not stay vacuous.
            name = "[TEST-RED] BTRFS pool metadata fill fires on pool 1";
            url = "http://127.0.0.1:9400/metrics-btrfs-metadata-fired";
            interval = "5s";
            conditions = [
              "[STATUS] == 200"
              "[BODY] == pat(*\nstorage_collector_btrfs_metadata_used_warn{fsid=\"f981fc51-e1c2-419d-8c5f-e7b2a6f6c00f\",label=\"pool\"} *)"
              "[BODY] != pat(*\nstorage_collector_btrfs_metadata_used_warn{fsid=\"f981fc51-e1c2-419d-8c5f-e7b2a6f6c00f\",label=\"pool\"} 1\n*)"
            ];
          }
          {
            # "BTRFS Pool Headroom": the healthy mock deliberately carries an
            # ARMED headroom_low for the 1 MiB unlabeled filesystem. The
            # pool-pinned reject-half must ignore it (an any-fsid pattern
            # would keep this green leg red forever) and pass with the pool
            # series absent (armed-only emission: absent = healthy).
            name = "[TEST] BTRFS pool headroom green (unlabeled armed series excluded)";
            url = "http://127.0.0.1:9400/metrics";
            interval = "5s";
            conditions = [
              "[STATUS] == 200"
              "[BODY] != pat(*\nstorage_collector_btrfs_headroom_low{fsid=\"f981fc51-e1c2-419d-8c5f-e7b2a6f6c00f\",label=\"pool\"} 1\n*)"
            ];
          }
          {
            # MUTATION (expected RED): the pool itself drops below the
            # headroom floor; the pinned reject-half must fire.
            name = "[TEST-RED] BTRFS pool headroom fires on pool 1";
            url = "http://127.0.0.1:9400/metrics-btrfs-headroom-fired";
            interval = "5s";
            conditions = [
              "[STATUS] == 200"
              "[BODY] != pat(*\nstorage_collector_btrfs_headroom_low{fsid=\"f981fc51-e1c2-419d-8c5f-e7b2a6f6c00f\",label=\"pool\"} 1\n*)"
            ];
          }
          {
            # "Gatus Chronic Red" (system-health.nix Monitoring group)
            # production condition verbatim against the HEALTHY mock
            # (count 0 + the HELP trap carrying the bare "checks 0" text):
            # only the line-anchored form can satisfy the value leg.
            name = "[TEST] Gatus Chronic Red (count 0 green)";
            url = "http://127.0.0.1:9400/metrics";
            interval = "5s";
            conditions = [
              "[STATUS] == 200"
              "[BODY] == pat(*system_gatus_chronic_red_checks 0\n*)"
            ];
          }
          {
            # MUTATION + disambiguation (expected RED): a red count of 10
            # must NOT satisfy `checks 0\n` — "checks 10" carries no
            # "checks 0" suffix, and the fired body's HELP trap means a
            # degenerate UNANCHORED value glob would match the comment and
            # go green here — so this leg pins the anchoring AND the
            # 0-vs-10 discrimination in one shot (the asked mutation pair).
            name = "[TEST-RED] Gatus Chronic Red count 10 must not match";
            url = "http://127.0.0.1:9400/metrics-chronic-10";
            interval = "5s";
            conditions = [
              "[STATUS] == 200"
              "[BODY] == pat(*system_gatus_chronic_red_checks 0\n*)"
            ];
          }
        ];
      };
    };
  };

  testScript = ''
    machine.start()
    machine.wait_for_unit("multi-user.target")
    machine.wait_for_unit("mock-metrics.service")
    machine.wait_for_open_port(9400)
    machine.wait_for_unit("gatus.service")
    machine.wait_for_open_port(8081)

    # Give Gatus time to run at least 2 evaluation cycles (interval=5s)
    import time
    time.sleep(15)

    # Query Gatus API for endpoint statuses
    result = machine.succeed("curl -sf http://127.0.0.1:8081/api/v1/endpoints/statuses")

    # All endpoints should be GREEN — EXCEPT those named [TEST-RED], which
    # assert that a condition that MUST NOT match really does not (the
    # phantom-green protection half: a green [TEST-RED] endpoint means the
    # pattern lost its meaning). NOTE: gatus's per-result `status` is the
    # HTTP status code ONLY — a failed BODY condition keeps status=200, so
    # asserting on status alone (the original form) never caught condition
    # failures. Assert `errors`/`success` for conditions, status for HTTP.
    import json
    statuses = json.loads(result)

    failures = []
    for endpoint in statuses:
        name = endpoint.get("name", "unknown")
        results = endpoint.get("results", [])
        if results:
            last = results[-1]
            http_status = last.get("status", 0)
            errors = last.get("errors") or []
            conditions_ok = last.get("success", len(errors) == 0)
            condition_detail = [
                (c.get("condition"), c.get("success"))
                for c in (last.get("conditionResults") or [])
            ]
            if name.startswith("[TEST-RED]"):
                if conditions_ok:
                    failures.append(f"{name}: expected condition FAILURE but none (pattern vacuous or conditions not enforced)")
            else:
                if http_status != 200:
                    failures.append(f"{name}: http status={http_status}")
                if not conditions_ok:
                    failures.append(f"{name}: conditions failed: {condition_detail}")

    if failures:
        # raise, never machine.fail: machine.fail treats its argument as a
        # SHELL COMMAND, so a failure message containing parens dies as a
        # bash syntax error — a nonzero exit that machine.fail "expects" —
        # and the script then CONTINUES, ending green (live 2026-11-23: a
        # real condition failure passed the whole suite exactly this way).
        machine.log(json.dumps(statuses, indent=1))
        raise Exception(f"Gatus pattern test FAILURES: {'; '.join(failures)}")
    else:
        machine.log(f"All {len(statuses)} Gatus endpoints are GREEN")
  '';
}
