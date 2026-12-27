# SigNoz node_exporter + textfile collectors (AMD GPU, NVMe SMART, PSI)
# Extracted from signoz.nix to keep the module focused on service configuration.
{
  cfg,
  pkgs,
  lib,
  config,
  harden,
  onFailure,
  ports,
  mkStateDir,
}:
lib.mkIf cfg.components.nodeExporter {
  services.prometheus.exporters.node = {
    enable = true;
    port = ports.signoz-node-exporter;
    listenAddress = "127.0.0.1";
    enabledCollectors = [
      "cpu"
      "diskstats"
      "filesystem"
      "loadavg"
      "meminfo"
      "netdev"
      "stat"
      "systemd"
      "time"
      "vmstat"
      "hwmon"
      "pressure"
    ];
    extraFlags = [
      "--collector.filesystem.mount-points-exclude=^/(dev|proc|sys|run/k3s/.+).+$"
      "--collector.netdev.device-exclude=^(veth.*|br-.*|docker.*).+$"
      "--collector.textfile.directory=/var/lib/prometheus-node-exporter/textfile_collectors"
    ];
  };

  systemd = lib.mkMerge [
    {
      tmpfiles.rules = [
        (mkStateDir "/var/lib/prometheus-node-exporter/textfile_collectors" "1777" "nobody" "nogroup")
        # Janitor for the sticky textfile dir (2026-11-14 census: ~60
        # mktemp leftovers — vm-top ×16, crowdsec-counts ×12, psi ×7,
        # memory-emergency-guard ×8, niri ×5, buildcache ×4,
        # forgejo-mirror-health ×3…): a writer that dies mid-write (the
        # I/O-storm class) leaks its temp forever. EVERY collector's
        # temp is `<name>.prom.XXXXXX` (or `.prom.tmp.*`), and real
        # textfiles end at `.prom` — so the glob structurally cannot
        # touch a live file, and the 1d age leg (v262 semantics: oldest
        # of mtime/atime/ctime must ALL be older; node_exporter only
        # reads `*.prom`, so nothing touches a leaked temp) makes even a
        # pattern false-positive harmless. R+glob+age needs systemd
        # >=262 — live here (v262). Cleanup rides the daily
        # systemd-tmpfiles-clean pass (--clean is what the age leg
        # needs), so a deploy carrying this rule IS the purge.
        "R /var/lib/prometheus-node-exporter/textfile_collectors/*.prom.* - - - 1d"
      ];
    }
    {
      # A scrape that the collector abandons at its 25 s timeout makes the
      # exporter log one ERROR per metric family ("error encoding and sending
      # metric family ... write: broken pipe", about 700 lines per abandoned
      # scrape): 11,515 identical lines in twelve minutes under the IO storm of
      # 2026-12-27, 6.8 GB of journal against an 8 GB cap, and the §18 journal
      # leg of the deploy smoke read 1116 lines/min. The exporter cannot do
      # anything about a client that left, and the abandoned scrape is already
      # a `scrape_duration_seconds`/`up` fact of the collector, so one line
      # per interval says all there is to say. 100 lines per 30 s keeps the
      # unit under the 300 lines/min budget.
      services.prometheus-node-exporter.serviceConfig = {
        LogRateLimitIntervalSec = 30;
        LogRateLimitBurst = 100;
      };
    }
    {
      services.amdgpu-metrics = {
        description = "AMD GPU metrics collector for node_exporter textfile";
        inherit onFailure;
        serviceConfig = {
          Type = "oneshot";
          ExecStart =
            let
              amdgpuMetrics = pkgs.writeShellApplication {
                name = "amdgpu-metrics";
                runtimeInputs = [
                  pkgs.coreutils
                  pkgs.gawk
                ];
                text = ''
                  OUT="/var/lib/prometheus-node-exporter/textfile_collectors/amdgpu.prom"
                  # Unique tmp per run (mktemp): a fixed .tmp name collides with
                  # stale foreign-owned leftovers in the sticky 1777 textfile
                  # dir, and rename-over-foreign needs CAP_FOWNER (the
                  # 2026-09-02..06 mail-relay outage class).
                  mkdir -p "/var/lib/prometheus-node-exporter/textfile_collectors"
                  TMP="$(mktemp "/var/lib/prometheus-node-exporter/textfile_collectors/amdgpu.prom.XXXXXX")"
                  chmod 644 "$TMP"
                  trap 'rm -f "$TMP"' EXIT

                  {
                    for card in /sys/class/drm/card*/device/gpu_busy_percent; do
                      if [ -f "$card" ]; then
                        pct=$(cat "$card" | tr -d '%\n')
                        card_name="''${card#/sys/class/drm/}"; card_name="''${card_name%%/*}"
                        echo "node_amdgpu_gpu_busy_percent{card=\"''${card_name}\"} ''${pct}"
                      fi
                    done

                    for mem in /sys/class/drm/card*/device/mem_busy_percent; do
                      if [ -f "$mem" ]; then
                        pct=$(cat "$mem" | tr -d '%\n')
                        card_name="''${mem#/sys/class/drm/}"; card_name="''${card_name%%/*}"
                        echo "node_amdgpu_mem_busy_percent{card=\"''${card_name}\"} ''${pct}"
                      fi
                    done

                    for temp in /sys/class/drm/card*/device/gpu_temp; do
                      if [ -f "$temp" ]; then
                        millideg=$(cat "$temp" | tr -d '\n')
                        card_name="''${temp#/sys/class/drm/}"; card_name="''${card_name%%/*}"
                        echo "node_amdgpu_gpu_temp_celsius{card=\"''${card_name}\"} $(awk "BEGIN{printf \"%.1f\", ''${millideg}/1000}")"
                      fi
                    done

                    for vram in /sys/class/drm/card*/device/mem_info_vram_total /sys/class/drm/card*/device/mem_info_vram_used /sys/class/drm/card*/device/mem_info_gtt_total /sys/class/drm/card*/device/mem_info_gtt_used; do
                      if [ -f "$vram" ]; then
                        bytes=$(cat "$vram" | tr -d '\n')
                        card_name="''${vram#/sys/class/drm/}"; card_name="''${card_name%%/*}"
                        metric=$(echo "$vram" | awk -F/ '{print $NF}')
                        echo "node_amdgpu_''${metric}_bytes{card=\"''${card_name}\"} ''${bytes}"
                      fi
                    done
                  } > "$TMP"

                  mv "$TMP" "$OUT"
                '';
              };
            in
            lib.getExe amdgpuMetrics;
        };
      };

      timers.amdgpu-metrics = {
        description = "Collect AMD GPU metrics every 30s";
        wantedBy = [ "timers.target" ];
        timerConfig = {
          OnBootSec = "10s";
          OnUnitActiveSec = "30s";
        };
      };
    }
    {
      services.nvme-metrics = {
        description = "NVMe SMART metrics collector for node_exporter textfile";
        inherit onFailure;
        serviceConfig = lib.mkMerge [
          {
            Type = "oneshot";
            ExecStart =
              let
                nvmeMetrics = pkgs.writeShellApplication {
                  name = "nvme-metrics";
                  runtimeInputs = [
                    pkgs.nvme-cli
                    pkgs.coreutils
                    pkgs.jq
                  ];
                  text = ''
                    OUT="/var/lib/prometheus-node-exporter/textfile_collectors/nvme.prom"
                    # Unique tmp per run (mktemp): see amdgpu-metrics — fixed
                    # .tmp names collide with foreign-owned leftovers in the
                    # sticky textfile dir (mail-relay 2026-09-02..06 class).
                    mkdir -p "/var/lib/prometheus-node-exporter/textfile_collectors"
                    TMP="$(mktemp "/var/lib/prometheus-node-exporter/textfile_collectors/nvme.prom.XXXXXX")"
                    chmod 644 "$TMP"
                    trap 'rm -f "$TMP"' EXIT
                    DEVICE="/dev/disk/by-id/nvme-Lexar_SSD_NQ790_2TB_QBC838R010854P220C"

                    if ! command -v nvme &>/dev/null; then
                      echo "nvme-cli not found, skipping" >&2
                      exit 0
                    fi

                    SMART=$(nvme smart-log -o json "$DEVICE" 2>/dev/null) || {
                      echo "Failed to read SMART log from $DEVICE" >&2
                      exit 1
                    }

                    DEV_NAME=$(basename "$DEVICE")
                    MISSING_KEYS=0

                    # extract <key>: print the numeric value, or return 1 when
                    # the key is missing/non-numeric. NEVER default to 0 — a
                    # phantom zero fed the "NVMe Spare Blocks Low" false alert
                    # for weeks (nvme-cli 2.16 JSON keys are avail_spare /
                    # percent_used; the old `// 0` fallback masked the rename).
                    extract() {
                      echo "$SMART" | jq -er --arg key "$1" '.[$key] | numbers' 2>/dev/null || {
                        echo "nvme-metrics: smart-log key '$1' not found — available keys: $(echo "$SMART" | jq -r 'keys | join(",")')" >&2
                        MISSING_KEYS=1
                        return 1
                      }
                    }

                    TEMP_KELVIN=$(extract temperature) || true
                    CRITICAL_WARNING=$(extract critical_warning) || true
                    AVAIL_SPARE=$(extract avail_spare) || true
                    SPARE_THRESH=$(extract spare_thresh) || true
                    PCT_USED=$(extract percent_used) || true
                    DATA_UNITS_READ=$(extract data_units_read) || true
                    DATA_UNITS_WRITTEN=$(extract data_units_written) || true
                    POWER_CYCLES=$(extract power_cycles) || true
                    POWER_ON_HOURS=$(extract power_on_hours) || true
                    UNSAFE_SHUTDOWNS=$(extract unsafe_shutdowns) || true
                    MEDIA_ERRORS=$(extract media_errors) || true
                    ERR_LOG_ENTRIES=$(extract num_err_log_entries) || true

                    # emit <metric> <type> <value> <help> — skips metrics whose
                    # key was missing (absent sample > lying zero).
                    emit() {
                      local metric="$1" mtype="$2" value="$3" help="$4"
                      [ -n "$value" ] || return 0
                      echo "# HELP $metric $help"
                      echo "# TYPE $metric $mtype"
                      echo "$metric{device=\"''${DEV_NAME}\"} $value"
                    }

                    TEMP_CELSIUS=""
                    if [ -n "$TEMP_KELVIN" ]; then
                      TEMP_CELSIUS=$((TEMP_KELVIN - 273))
                    fi

                    # Endurance warning: 1 when percentage_used >= 50%
                    ENDURANCE_WARNING=0
                    if [ -n "$PCT_USED" ] && [ "''${PCT_USED}" -ge 50 ] 2>/dev/null; then
                      ENDURANCE_WARNING=1
                    fi

                    {
                      emit node_nvme_temperature_celsius gauge "$TEMP_CELSIUS" "NVMe SSD temperature in Celsius"

                      emit node_nvme_critical_warning gauge "$CRITICAL_WARNING" "NVMe critical warning flags (0 = none)"

                      emit node_nvme_available_spare_percent gauge "$AVAIL_SPARE" "NVMe available spare as percentage (smart-log key: avail_spare)"

                      emit node_nvme_spare_threshold_percent gauge "$SPARE_THRESH" "NVMe available spare threshold as percentage (smart-log key: spare_thresh)"

                      emit node_nvme_percentage_used gauge "$PCT_USED" "NVMe endurance used percentage (0-100, 100 = worn out; smart-log key: percent_used)"

                      echo "# HELP node_nvme_endurance_warning NVMe endurance boolean: 1 when percentage_used >= 50%"
                      echo "# TYPE node_nvme_endurance_warning gauge"
                      echo "node_nvme_endurance_warning{device=\"''${DEV_NAME}\"} ''${ENDURANCE_WARNING}"

                      emit node_nvme_data_units_read_total counter "$DATA_UNITS_READ" "NVMe data units read (1 unit = 512 bytes)"

                      emit node_nvme_data_units_written_total counter "$DATA_UNITS_WRITTEN" "NVMe data units written (1 unit = 512 bytes)"

                      emit node_nvme_power_cycles_total counter "$POWER_CYCLES" "NVMe power cycle count"

                      emit node_nvme_power_on_hours_total counter "$POWER_ON_HOURS" "NVMe power-on hours"

                      emit node_nvme_unsafe_shutdowns_total counter "$UNSAFE_SHUTDOWNS" "NVMe unsafe shutdown count"

                      emit node_nvme_media_errors_total counter "$MEDIA_ERRORS" "NVMe media and data integrity errors"

                      emit node_nvme_error_log_entries_total counter "$ERR_LOG_ENTRIES" "NVMe error log entry count"

                      echo "# HELP node_nvme_collector_keys_missing 1 if smart-log JSON keys were missing (renamed upstream?) — check journalctl -u nvme-metrics"
                      echo "# TYPE node_nvme_collector_keys_missing gauge"
                      echo "node_nvme_collector_keys_missing{device=\"''${DEV_NAME}\"} ''${MISSING_KEYS}"
                    } > "$TMP"

                    mv "$TMP" "$OUT"

                    # Exit 0 on missing keys: the partial .prom keeps the other
                    # metrics flowing and Gatus alerts on the keys_missing flag
                    # (failing the unit every minute would spam instead).
                    if [ "$MISSING_KEYS" -ne 0 ]; then
                      echo "nvme-metrics: wrote partial .prom — missing keys flagged via node_nvme_collector_keys_missing" >&2
                    fi
                  '';
                };
              in
              "${nvmeMetrics}/bin/nvme-metrics";
          }
          (harden {
            # CAP_SYS_ADMIN for the nvme smart-log ioctl; CAP_FOWNER for the
            # sticky-dir rename over a foreign-owned prom (mail-relay class).
            CapabilityBoundingSet = "CAP_SYS_ADMIN CAP_FOWNER";
          })
        ];
      };

      timers.nvme-metrics = {
        description = "Collect NVMe SMART metrics every 60s";
        wantedBy = [ "timers.target" ];
        timerConfig = {
          OnBootSec = "30s";
          OnUnitActiveSec = "60s";
        };
      };
    }
    {
      services.psi-metrics = {
        description = "Memory + I/O pressure (PSI) metrics for node_exporter textfile";
        inherit onFailure;
        serviceConfig = lib.mkMerge [
          {
            Type = "oneshot";
            ExecStart =
              let
                psiMetrics = pkgs.writeShellApplication {
                  name = "psi-metrics";
                  runtimeInputs = [
                    pkgs.gawk
                    pkgs.coreutils
                  ];
                  text = ''
                    OUT="/var/lib/prometheus-node-exporter/textfile_collectors/psi.prom"
                    # Unique tmp per run (mktemp): see amdgpu-metrics — fixed
                    # .tmp names collide with foreign-owned leftovers in the
                    # sticky textfile dir (mail-relay 2026-09-02..06 class).
                    mkdir -p "/var/lib/prometheus-node-exporter/textfile_collectors"
                    TMP="$(mktemp "/var/lib/prometheus-node-exporter/textfile_collectors/psi.prom.XXXXXX")"
                    chmod 644 "$TMP"
                    trap 'rm -f "$TMP"' EXIT

                    PSI="/proc/pressure/memory"
                    # Fail-visible (2026-11-13): a missing PSI file used to
                    # exit 0 SILENTLY, so a missing-PSI host read phantom-calm
                    # on every derived gauge forever (node_exporter would
                    # serve nothing at all — the absence is invisible to the
                    # value-0 pats). Now it writes a scrape_errors=1 prom.
                    scrape_errors=0
                    some_avg10=0
                    full_avg10=0
                    some_avg60=0
                    if [ -f "$PSI" ]; then
                      some_avg10=$(awk '/^some/ {split($2, a, "="); print a[2]}' "$PSI")
                      full_avg10=$(awk '/^full/ {split($2, a, "="); print a[2]}' "$PSI")
                      some_avg60=$(awk '/^some/ {split($3, a, "="); print a[2]}' "$PSI")
                      some_avg60="''${some_avg60:-0}"
                    else
                      scrape_errors=1
                    fi

                    # Derived alert: 1 when >50% of tasks stalled on memory (10s avg),
                    # or >10% fully stalled — early warning before OOM cascade.
                    # /proc/pressure/* reports PERCENT (0-100), not a 0-1
                    # fraction: thresholds are in percent (T4, 2026-10-10 —
                    # the 0.50/0.10 fraction form made the alert fire at
                    # 0.5% pressure, a standing red on calm memory).
                    alert=0
                    awk "BEGIN{exit !($some_avg10 > 50)}" && alert=1
                    awk "BEGIN{exit !($full_avg10 > 10)}" && alert=1

                    # Warning tier (2026-08-22): the CRITICAL alert fired 17s
                    # before the 05:49 freeze and 43min before the 00:27 one —
                    # nobody was watching Discord. The WARNING tier catches the
                    # storm FORMING (sustained 1-min stall >= 20%) while there is
                    # still time to act. Alert-only by user decision: NO automated
                    # action, no overlay — Discord + the SEV1 escalation bridge's
                    # notification path handle the human loop; the memory
                    # emergency guard remains the only automated actor.
                    warning=0
                    awk "BEGIN{exit !($some_avg60 >= 20)}" && warning=1

                    # ── I/O pressure ────────────────────────────────────────────
                    # avg300 = percent of last 300s (5 min) where tasks stalled
                    # on I/O. Equivalent to rate(node_pressure_io_stalled_seconds_total[5m]).
                    # Two tiers (2026-11-08 permanently-red retune: the old
                    # single >10% page tier sat red for WEEKS on this box's
                    # chronic 10-50% band, burying real storms under a
                    # permanently-failing check — the mr-sync-15-days-red
                    # blindness class):
                    #   warning (>10%)  storm forming — observability only,
                    #                   nothing pages; the raw avg300 series
                    #                   carries the trend.
                    #   alert   (>40% AND disk %util corroborates) — the
                    #                   page tier, bar matched to the
                    #                   calm-gate's storm definition (it
                    #                   refuses heavy maintenance at avg10
                    #                   >= 40%) and the measured deploy-block
                    #                   storms (40-80%); calm runs <20%.
                    # Percent semantics (see the memory thresholds note above).
                    io_some_avg300=0
                    io_full_avg300=0
                    io_warning=0
                    io_storm=0
                    # Initialized OUTSIDE the IO_PSI branch: when the io file
                    # is absent these still reach the emission block (an unset
                    # var renders an EMPTY value — invalid prom line — and
                    # node_exporter rejects the whole file).
                    io_disk_corroborated=0
                    io_corroborated=0
                    io_phantom=0
                    disk_busy_max=0
                    IO_PSI="/proc/pressure/io"
                    if [ -f "$IO_PSI" ]; then
                      io_some_avg300=$(awk '/^some/ {split($4, a, "="); print a[2]}' "$IO_PSI")
                      io_full_avg300=$(awk '/^full/ {split($4, a, "="); print a[2]}' "$IO_PSI")
                      io_some_avg300="''${io_some_avg300:-0}"
                      io_full_avg300="''${io_full_avg300:-0}"
                      awk "BEGIN{exit !($io_some_avg300 > 10)}" && io_warning=1
                      awk "BEGIN{exit !($io_some_avg300 > 40)}" && io_storm=1

                    # ── Disk %util corroboration (crash3 phantom-saturation) ───
                    # D-state tasks parked on dead automounts saturate I/O PSI
                    # while disks sit idle. Sample io_ticks over 1s, take the
                    # BUSIEST disk; io_alert only stands when a real disk
                    # corroborates the stall, phantom waits stay observable.
                    disk_busy_max=0
                    io_corroborated=0
                    io_disk_corroborated=0
                    io_phantom=0
                    sample_io_ticks() {
                      local d
                      for d in /sys/block/sd* /sys/block/nvme*n* /sys/block/vd*; do
                        [ -e "$d/stat" ] && awk '{printf "%s ", $10}' "$d/stat"
                      done
                      return 0
                    }
                    io_ticks_a="$(sample_io_ticks)"
                    sleep 1
                    io_ticks_b="$(sample_io_ticks)"
                    disk_busy_max="$(paste <(tr ' ' '\n' <<<"''${io_ticks_a}") <(tr ' ' '\n' <<<"''${io_ticks_b}") \
                      | awk 'NF == 2 {d = $2 - $1; if (d > m) m = d} END {printf "%.1f", m / 10.0}')"
                    if [ "$io_warning" = "1" ]; then
                      # ONE corroboration sample for both tiers (the old
                      # phantom semantics, preserved: >10% PSI with idle
                      # disks = corpse pile, owned by the Stuck D-State
                      # check); the PAGE tier additionally requires the
                      # >40% band.
                      if awk "BEGIN{exit !($disk_busy_max >= 10.0)}"; then
                        io_disk_corroborated=1
                      else
                        io_phantom=1
                      fi
                      if [ "$io_storm" = "1" ] && [ "$io_disk_corroborated" = "1" ]; then
                        io_corroborated=1
                      fi
                    fi
                    else
                      scrape_errors=1
                    fi

                    {
                      echo "# HELP node_psi_scrape_errors 1 when a /proc/pressure file was ABSENT (fail-visible: a missing-PSI host reads phantom-calm on every derived gauge without this leg)"
                      echo "# TYPE node_psi_scrape_errors gauge"
                      echo "node_psi_scrape_errors ''${scrape_errors}"
                      echo "# HELP node_psi_memory_some_avg10 Proportion of last 10s where some tasks stalled on memory"
                      echo "# TYPE node_psi_memory_some_avg10 gauge"
                      echo "node_psi_memory_some_avg10 ''${some_avg10}"
                      echo "# HELP node_psi_memory_full_avg10 Proportion of last 10s where all tasks stalled on memory"
                      echo "# TYPE node_psi_memory_full_avg10 gauge"
                      echo "node_psi_memory_full_avg10 ''${full_avg10}"
                      echo "# HELP node_psi_memory_some_avg60 Proportion of last 60s where some tasks stalled on memory (the storm-forming window)"
                      echo "# TYPE node_psi_memory_some_avg60 gauge"
                      echo "node_psi_memory_some_avg60 ''${some_avg60}"
                      echo "# HELP node_psi_memory_warning Derived boolean: 1 when sustained memory stall (some avg60) >= 20 percent — storm forming, act now; alert-only, no automated action (user decision 2026-08-22)"
                      echo "# TYPE node_psi_memory_warning gauge"
                      echo "node_psi_memory_warning ''${warning}"
                      echo "# HELP node_psi_memory_alert Derived boolean: 1 when memory pressure exceeds early-warning threshold (some avg10 > 50 percent or full avg10 > 10 percent)"
                      echo "# TYPE node_psi_memory_alert gauge"
                      echo "node_psi_memory_alert ''${alert}"
                      echo "# HELP node_psi_io_some_avg300 Proportion of last 5min where some tasks stalled on I/O"
                      echo "# TYPE node_psi_io_some_avg300 gauge"
                      echo "node_psi_io_some_avg300 ''${io_some_avg300}"
                      echo "# HELP node_psi_io_full_avg300 Proportion of last 5min where all tasks stalled on I/O"
                      echo "# TYPE node_psi_io_full_avg300 gauge"
                      echo "node_psi_io_full_avg300 ''${io_full_avg300}"
                      echo "# HELP node_psi_io_warning Storm-forming tier: 1 when some avg300 >10 percent (raw PSI, no corroboration) — observability only, nothing pages; the page tier is node_psi_io_alert"
                      echo "# TYPE node_psi_io_warning gauge"
                      echo "node_psi_io_warning ''${io_warning}"
                      echo "# HELP node_psi_io_alert PAGE tier (2026-11-08 two-tier retune): 1 when some avg300 >40 percent (the calm-gate storm bar; measured deploy-block storms sat 40-80 percent, calm <20) AND disk %util corroborates (phantom-filtered, crash3). The old single >10% tier sat permanently red on this box's chronic 10-50% band"
                      echo "# TYPE node_psi_io_alert gauge"
                      echo "node_psi_io_alert ''${io_corroborated}"
                      echo "# HELP node_psi_io_phantom Derived boolean: 1 when I/O PSI exceeds threshold but disks are idle — D-state tasks on a dead automount (corpse-pile signature; the Stuck D-State check owns paging this)"
                      echo "# TYPE node_psi_io_phantom gauge"
                      echo "node_psi_io_phantom ''${io_phantom}"
                      echo "# HELP node_disk_busy_percent_max Busiest single-disk %util over the last 1s window"
                      echo "# TYPE node_disk_busy_percent_max gauge"
                      echo "node_disk_busy_percent_max ''${disk_busy_max}"
                    } > "$TMP"

                    mv "$TMP" "$OUT"
                  '';
                };
              in
              "${psiMetrics}/bin/psi-metrics";
          }
          (harden {
            ReadWritePaths = [ "/var/lib/prometheus-node-exporter/textfile_collectors" ];
            # Sticky-dir rename over a foreign-owned prom (mail-relay class).
            CapabilityBoundingSet = "CAP_FOWNER";
          })
        ];
      };

      timers.psi-metrics = {
        description = "Collect memory and I/O pressure metrics every 15s";
        wantedBy = [ "timers.target" ];
        timerConfig = {
          OnBootSec = "5s";
          OnUnitActiveSec = "15s";
        };
      };
    }
    {
      # Git push-lag tripwire (T11 2026-10-10): the auto-commit daemon
      # commits continuously but never pushes — 38 commits sat unpushed
      # ~15h unnoticed (2026-10-08) because nothing observed the gap.
      # `git push` updates the remote-tracking ref, so ahead_by grows
      # exactly when pushes STOP (no fetch needed). Runs as lars: the
      # repo is user-owned (root git would hit dubious-ownership).
      services.git-lag-metrics = {
        description = "SystemNix git push-lag metrics for node_exporter textfile";
        # ~/projects READER (2026-10-28 projects-subvol plan D6): reads git
        # state from /home/lars/projects/SystemNix — fail loud when the
        # Samsung subvol mount is absent so the metric can never silently
        # go phantom (ahead_by=-1 on a dead repo read). Conditional on the
        # mount being declared (VM/test hosts unaffected).
        unitConfig.RequiresMountsFor =
          lib.optionals (builtins.hasAttr "/home/lars/projects" config.fileSystems)
            [ "/home/lars/projects" ];
        serviceConfig = lib.mkMerge [
          {
            Type = "oneshot";
            User = "lars";
            Group = "users";
            ExecStart =
              let
                gitLagMetrics = pkgs.writeShellApplication {
                  name = "git-lag-metrics";
                  runtimeInputs = [
                    pkgs.git
                    pkgs.coreutils
                  ];
                  text = ''
                    OUT="/var/lib/prometheus-node-exporter/textfile_collectors/git-lag.prom"
                    mkdir -p "/var/lib/prometheus-node-exporter/textfile_collectors"
                    TMP="$(mktemp "/var/lib/prometheus-node-exporter/textfile_collectors/git-lag.prom.XXXXXX")"
                    chmod 644 "$TMP"
                    trap 'rm -f "$TMP"' EXIT

                    # deliberate: evo-x2 single-user — this collector reads THE
                    # SystemNix checkout; host-pinned by design.
                    REPO="/home/lars/projects/SystemNix"
                    # Fail-closed: an unreadable repo must emit scrape_error 1,
                    # never stale zeros (the unreadable-surface doctrine).
                    if ! git -C "$REPO" rev-parse --is-inside-work-tree >/dev/null 2>&1; then
                      {
                        echo "# HELP systemnix_git_scrape_error 1 when the repo probe failed"
                        echo "# TYPE systemnix_git_scrape_error gauge"
                        echo "systemnix_git_scrape_error 1"
                      } > "$TMP"
                      mv "$TMP" "$OUT"
                      exit 0
                    fi

                    AHEAD="$(git -C "$REPO" rev-list --count origin/master..master 2>/dev/null || echo -1)"
                    HEAD_TS="$(git -C "$REPO" log -1 --format=%ct 2>/dev/null || echo 0)"
                    NOW="$(date +%s)"
                    AGE="$(( NOW - HEAD_TS ))"
                    [ "$AHEAD" -ge 0 ] 2>/dev/null || AHEAD=0

                    {
                      echo "# HELP systemnix_git_scrape_error 1 when the repo probe failed"
                      echo "# TYPE systemnix_git_scrape_error gauge"
                      echo "systemnix_git_scrape_error 0"
                      echo "# HELP systemnix_git_ahead_by Commits on master not yet on origin (push lag; git push updates the remote-tracking ref)"
                      echo "# TYPE systemnix_git_ahead_by gauge"
                      echo "systemnix_git_ahead_by ''${AHEAD}"
                      echo "# HELP systemnix_git_head_age_seconds Seconds since the last commit on master (daemon-death detector)"
                      echo "# TYPE systemnix_git_head_age_seconds gauge"
                      echo "systemnix_git_head_age_seconds ''${AGE}"
                    } > "$TMP"

                    mv "$TMP" "$OUT"
                  '';
                };
              in
              "${gitLagMetrics}/bin/git-lag-metrics";
          }
          (harden {
            # Repo + ssh config readable, home otherwise inaccessible.
            ProtectHome = "read-only";
            ReadWritePaths = [ "/var/lib/prometheus-node-exporter/textfile_collectors" ];
          })
        ];
      };

      timers.git-lag-metrics = {
        description = "Collect SystemNix git push-lag every 5m";
        wantedBy = [ "timers.target" ];
        timerConfig = {
          OnBootSec = "2m";
          OnUnitActiveSec = "5m";
        };
      };
    }
  ];
}
