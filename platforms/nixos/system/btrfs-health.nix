# BTRFS chunk allocation health monitoring + GC guard + proactive maintenance.
#
# Prevents the 2026-06-26 crash mode: nightly nix-gc timer fires metadata
# transactions on a filesystem with zero device-unallocated space → metadata
# ENOSPC → I/O deadlock → hardware watchdog reset.
#
# Five components:
#   1. btrfs-health.service — collects Prometheus metrics every 5 min
#   2. ExecStartPre guard on nix-gc + nix-build-cleanup + both balance
#      services — TWO admission legs. SPACE: aborts reclamation when
#      device-unallocated is below an absolute GiB floor (metadata churn
#      headroom) or metadata utilization is >90% (the real ENOSPC
#      precursor). NEVER gate on a % of the device: 10% of a 723 GiB device
#      is 72 GiB — a level GC itself cannot restore (deleting files frees
#      extents WITHIN allocated chunks; only balance returns chunks), so a
#      %-gate deadlocks exactly when reclamation is most needed (live
#      2026-08-17..21: GC blocked 5 nights at 3% unalloc = 21 GiB idle).
#      IO (freeze #21): delegates to maintenance-entry-gate — refuses when
#      IO PSI some avg10 >= 20% or the memory-emergency-guard tripped
#      within the last 60 min; the midnight GC passed the space checks at
#      4% unallocated while the box sat in zone-6-trip IO PSI and died 59 s
#      into the deletion burst. A skipped night is free; the timer refires.
#   3. btrfs-balance-metadata.timer — weekly metadata chunk consolidation
#   4. btrfs-balance-data.timer — weekly bounded data chunk consolidation
#   5. btrfs-emergency-reserve.service — 10 GiB fallocated recovery reserve
#      in /var/tmp (a nested subvolume, so spending it frees at once)
#
# See docs/crash-analysis-2026-06-26.md for full forensic analysis.
{
  pkgs,
  lib,
  config,
  ...
}:
let
  inherit (import ../../../lib/default.nix lib)
    harden
    ioTier
    serviceOneshotDefaults
    onFailure
    mkStateDir
    ;

  textfileDir = "/var/lib/prometheus-node-exporter/textfile_collectors";
  stateDir = "/var/lib/btrfs-health";

  # GC needs a few GiB of device-unallocated for its metadata (extent-tree)
  # churn — the same 5 GiB floor the balance jobs in this module use.
  gcMinUnallocBytes = 5 * 1024 * 1024 * 1024;

  # Metadata utilization above this is the actual 2026-06-26 crash precursor:
  # block GC before metadata-pool ENOSPC, independent of unallocated bytes.
  gcMetaBlockPct = 90;

  # The filesystem the store jobs churn: nix-gc and nix-build-cleanup
  # spend metadata on the filesystem that holds the nix store, the two
  # balance jobs on the one they balance. From the guard's birth
  # (2026-06-26) to 2026-09-07 the store was on the root and the guard
  # read "/" alone; after the store moved to the Samsung it refused nix-gc
  # over the ROOT's chunk state (0 to 1 MiB unallocated, 2026-12-22 to
  # 2026-12-31, one abort per night) while the question it was written
  # for is the store's own headroom. Longest mount point that is a prefix
  # of the store directory: the store's own when it is a filesystem, /nix
  # when that is, else the root.
  gcStoreFs =
    let
      prefixes = lib.filter (m: lib.hasPrefix m "/nix/store") (builtins.attrNames config.fileSystems);
    in
    if prefixes == [ ] then
      "/"
    else
      builtins.head (lib.sort (a: b: builtins.stringLength b < builtins.stringLength a) prefixes);

  # The emergency reserve's home: a nested subvolume that no snapshot of @
  # holds, on the filesystem the reserve is for. From its birth (2026-10-26)
  # to 2027-01-01 the file lay at /btrfs-emergency-reserve, inside @, and
  # every daily snapshot held its extents: truncated to 0 bytes at 06:39 on
  # 2027-01-01 with the root at 1.00 MiB unallocated, it returned nothing.
  # /var/tmp is a subvolume of its own (empty in every snapshot of @).
  # systemd-tmpfiles ages /var/tmp after 30 days: the x rule below keeps the
  # file, and the two units that touch it see the real /var/tmp.
  emergencyReservePath = "/var/tmp/btrfs-emergency-reserve";

  # ── Shared parser: btrfs filesystem usage → KEY=VALUE pairs on stdout ──────
  # Used by both the metrics collector and the GC guard.
  # Always exits 0 (fail-open on errors). Diagnostics go to stderr.
  # IO-admission as ExecCondition (2026-10-17): a PSI/trip-window refusal is
  # a deliberate SKIP ("a refused run is free, the timer refires") — but wired
  # via ExecStartPre it landed as unit-FAILED + an onFailure page on every
  # timer fire inside a storm window (nix-build-cleanup ambered the deploy
  # health section through the whole 2026-10-17 build battery while doing
  # exactly its job). ExecCondition exit 1 skips the unit cleanly (reason
  # still journalled); exit 255 fails it. Only the gate's refuse verdict maps
  # to skip — usage/parser errors (64) escalate to 255 so they can never be
  # masked as skips. Space/metadata aborts stay in the ExecStartPre guard:
  # those page deliberately (the 2026-06-26 GC-on-starved-fs crash intent).
  btrfsGcAdmission = pkgs.writeShellApplication {
    name = "btrfs-gc-admission";
    runtimeInputs = [ pkgs.maintenance-entry-gate ];
    text = ''
      set -uo pipefail
      rc=0
      maintenance-entry-gate "$@" || rc=$?
      case "$rc" in
        0) exit 0 ;;
        1) exit 1 ;;
        *) exit 255 ;;
      esac
    '';
  };

  btrfsChunkCheck = pkgs.writeShellApplication {
    name = "btrfs-chunk-check";
    runtimeInputs = [
      pkgs.btrfs-progs
      pkgs.gawk
      pkgs.coreutils
    ];
    text = ''
      set -uo pipefail
      MOUNT="''${1:-/}"

      # --raw gives integer bytes directly — no IEC string parsing needed.
      USAGE=$(btrfs filesystem usage --raw "$MOUNT" 2>/dev/null) || {
        echo "btrfs-chunk-check: btrfs filesystem usage failed (not BTRFS or error) — failing open" >&2
        echo "DEVICE_SIZE_BYTES=0"
        echo "UNALLOC_BYTES=0"
        echo "ALLOC_BYTES=0"
        echo "META_SIZE_BYTES=0"
        echo "META_USED_BYTES=0"
        echo "UNALLOC_PCT=100"
        echo "ALLOC_PCT=0"
        echo "META_PCT=0"
        exit 0
      }

      DEVICE_SIZE_BYTES=$(echo "$USAGE" | awk '/Device size:/ {print $3}')
      UNALLOC_BYTES=$(echo "$USAGE" | awk '/Device unallocated:/ {print $3}')
      ALLOC_BYTES=$(echo "$USAGE" | awk '/Device allocated:/ {print $3}')

      if [ "$DEVICE_SIZE_BYTES" -eq 0 ] 2>/dev/null; then
        echo "btrfs-chunk-check: device size is zero or unparseable — failing open" >&2
        echo "DEVICE_SIZE_BYTES=0"
        echo "UNALLOC_BYTES=0"
        echo "ALLOC_BYTES=0"
        echo "META_SIZE_BYTES=0"
        echo "META_USED_BYTES=0"
        echo "UNALLOC_PCT=100"
        echo "ALLOC_PCT=0"
        echo "META_PCT=0"
        exit 0
      fi

      UNALLOC_PCT=$(( UNALLOC_BYTES * 100 / DEVICE_SIZE_BYTES ))
      ALLOC_PCT=$(( ALLOC_BYTES * 100 / DEVICE_SIZE_BYTES ))

      # Parse Metadata utilization (handles Metadata,DUP and Metadata,single).
      # match() with capture group extracts the integer value precisely.
      META_LINE=$(echo "$USAGE" | awk '/^Metadata/')  # dead-guard-ok: awk cannot fail here — the [ -n ] tests OUTPUT emptiness, not capture failure  # dead-guard-ok: capture cannot fail — the guard tests OUTPUT emptiness, not failure
      META_SIZE_BYTES=0
      META_USED_BYTES=0
      META_PCT=0
      if [ -n "$META_LINE" ]; then
        META_SIZE_BYTES=$(echo "$META_LINE" | awk '{match($0, /Size:([0-9]+)/, a); print a[1]}')
        META_USED_BYTES=$(echo "$META_LINE" | awk '{match($0, /Used:([0-9]+)/, a); print a[1]}')
        if [ "$META_SIZE_BYTES" -gt 0 ] 2>/dev/null; then
          META_PCT=$(( META_USED_BYTES * 100 / META_SIZE_BYTES ))
        fi
      fi

      echo "DEVICE_SIZE_BYTES=$DEVICE_SIZE_BYTES"
      echo "UNALLOC_BYTES=$UNALLOC_BYTES"
      echo "ALLOC_BYTES=$ALLOC_BYTES"
      echo "META_SIZE_BYTES=$META_SIZE_BYTES"
      echo "META_USED_BYTES=$META_USED_BYTES"
      echo "UNALLOC_PCT=$UNALLOC_PCT"
      echo "ALLOC_PCT=$ALLOC_PCT"
      echo "META_PCT=$META_PCT"
    '';
  };

  # ── GC guard: exits 1 (block GC) if device-unallocated < threshold ──────────
  # Two admission legs (freeze #21, 2026-10-07): SPACE (below) and IO — the
  # midnight nix-gc passed the space checks at 4% unallocated while the box
  # sat in zone-6-trip IO PSI and the kernel died 59 s into the 9,463-path
  # deletion burst; the crash-interrupted GC also re-fired via the daily
  # timer into the tripping recovery boot. The IO leg delegates to the
  # shared maintenance-entry-gate (PSI some avg10 >= 20% band + guard-trip
  # recency via its fsynced last-trip state file) and covers nix-gc,
  # nix-build-cleanup, and both balance timers — a skipped night is free,
  # the timer refires.
  btrfsGcGuard = pkgs.writeShellApplication {
    name = "btrfs-gc-guard";
    runtimeInputs = [ btrfsChunkCheck ];
    text = ''
      set -uo pipefail
      # IO admission lives in the ExecCondition wrapper (btrfsGcAdmission)
      # since 2026-10-17: a PSI/trip-window refusal is a SKIP, not a failure.
      # This guard keeps the SPACE legs only — its aborts page deliberately.
      # timeout: same ioctl-wedge class as the metrics collector (2026-08-31);
      # on timeout the UNALLOC_BYTES default of 0 makes the guard ABORT GC —
      # fail-closed (no GC on unknown chunk headroom), never a hang on nix-gc.
      # The guarded filesystem is the first argument (default: the root).
      # nix-gc and nix-build-cleanup pass the filesystem of the nix store;
      # the balance jobs pass nothing and read the one they balance.
      MOUNT="''${1:-/}"
      eval "$(timeout 30 btrfs-chunk-check "$MOUNT" 2>/dev/null)"
      : "''${UNALLOC_BYTES:=0}"
      : "''${UNALLOC_PCT:=100}"
      : "''${META_PCT:=0}"

      if [ "$UNALLOC_BYTES" -lt ${toString gcMinUnallocBytes} ]; then
        echo "BTRFS GUARD: ABORT — device-unallocated at ''${UNALLOC_BYTES} bytes (''${UNALLOC_PCT}%) on ''${MOUNT}, below the ${toString gcMinUnallocBytes}-byte floor. GC metadata churn risks ENOSPC." >&2
        echo "Chunk-headroom recovery runbook for that filesystem (in order):" >&2
        echo "  1. Free extents on it: on the root truncate -s 0 ${emergencyReservePath} (instant 10 GiB: no snapshot of @ holds /var/tmp); on the store let old generations go; let old btrbk snapshots expire" >&2
        echo "  2. Wait for QUIET: zram <80% AND low IO pressure. Balance during pressure FROZE the machine (2026-08-24)" >&2
        echo "  3. One bounded balance at idle IO: sudo ionice -c 3 btrfs balance start -dusage=5 -dlimit=2 ''${MOUNT}" >&2
        echo "  4. Re-provision the reserve: sudo systemctl start btrfs-emergency-reserve" >&2
        echo "NEVER 'btrfs balance start' without step 1: with no freed extents there is no relocation write room and the IO livelock freezes the box (2026-08-24 crash #3: manual balance at 0% unalloc + zram 85%, dead in 2.5 min)." >&2
        exit 1
      fi

      if [ "$META_PCT" -gt ${toString gcMetaBlockPct} ]; then
        echo "BTRFS GUARD: ABORT — metadata utilization at ''${META_PCT}% (> ${toString gcMetaBlockPct}%) on ''${MOUNT}, the 2026-06-26 ENOSPC precursor. Run 'sudo systemctl start btrfs-balance-metadata.service' BEFORE reclaiming." >&2
        exit 1
      fi

      if [ "$META_PCT" -gt 85 ]; then
        echo "BTRFS GUARD: WARNING — metadata at ''${META_PCT}% — GC proceeding but may increase metadata pressure" >&2
      else
        echo "BTRFS GUARD: OK — on ''${MOUNT}: device-unallocated=''${UNALLOC_PCT}% (''${UNALLOC_BYTES} bytes) metadata=''${META_PCT}%"
      fi
    '';
  };

  # ── Metrics collector: writes Prometheus textfile + logs state transitions ──
  btrfsHealthMetrics = pkgs.writeShellApplication {
    name = "btrfs-health-metrics";
    runtimeInputs = [
      btrfsChunkCheck
      pkgs.btrfs-progs
      pkgs.gawk
      pkgs.coreutils # stat for emergency reserve check
      pkgs.gnugrep # snapshot-canary counts below (L297 grep rides the unit PATH; be explicit)
    ];
    text = ''
      set -uo pipefail
      METRICS_FILE="${textfileDir}/btrfs.prom"
      # mktemp + trap per the repo textfile doctrine: a fixed $METRICS.tmp
      # wedges on a foreign-owned leftover in the sticky 1777 dir (the
      # 2026-09-02..06 mail-relay class); unique tmp + CAP_FOWNER on the
      # unit cannot wedge.
      TMP_FILE=$(mktemp "''${METRICS_FILE}.XXXXXX") || exit 1
      chmod 644 "$TMP_FILE"
      trap 'rm -f "$TMP_FILE"' EXIT
      STATE_FILE="${stateDir}/state"

      mkdir -p "${textfileDir}" "${stateDir}"

      # timeout: `btrfs filesystem usage` is the same wedge-prone ioctl
      # family as scrub status (2026-08-31). Bounded here too — on timeout
      # the defaults below apply and the cycle degrades instead of hanging.
      eval "$(timeout 30 btrfs-chunk-check / 2>/dev/null)"
      : "''${DEVICE_SIZE_BYTES:=0}"
      : "''${UNALLOC_BYTES:=0}"
      : "''${ALLOC_BYTES:=0}"
      : "''${META_SIZE_BYTES:=0}"
      : "''${META_USED_BYTES:=0}"
      : "''${UNALLOC_PCT:=100}"
      : "''${ALLOC_PCT:=0}"
      : "''${META_PCT:=0}"

      # Health classification — single source of truth, used by BOTH the
      # metrics emit (btrfs_health_critical/warning booleans for Gatus, which
      # cannot compare numbers via pat()) and the state log below.
      # CRITICAL = metadata-ENOSPC precursor (2026-06-26 crash class):
      # device-unallocated <5% or metadata pool >90% used.
      classify_btrfs_health() {
        if [ "$UNALLOC_PCT" -lt 5 ] || [ "$META_PCT" -gt 90 ]; then
          echo CRITICAL
        elif [ "$UNALLOC_PCT" -lt 10 ] || [ "$META_PCT" -gt 85 ]; then
          echo WARNING
        else
          echo OK
        fi
      }

      {
        echo "# HELP btrfs_device_size_bytes Total BTRFS device size"
        echo "# TYPE btrfs_device_size_bytes gauge"
        echo "btrfs_device_size_bytes $DEVICE_SIZE_BYTES"
        echo "# HELP btrfs_device_unallocated_bytes Raw space not yet assigned to any chunk"
        echo "# TYPE btrfs_device_unallocated_bytes gauge"
        echo "btrfs_device_unallocated_bytes $UNALLOC_BYTES"
        echo "# HELP btrfs_device_unallocated_pct Percentage of device not allocated to chunks"
        echo "# TYPE btrfs_device_unallocated_pct gauge"
        echo "btrfs_device_unallocated_pct $UNALLOC_PCT"
        echo "# HELP btrfs_device_allocated_bytes Space already carved into chunks"
        echo "# TYPE btrfs_device_allocated_bytes gauge"
        echo "btrfs_device_allocated_bytes $ALLOC_BYTES"
        echo "# HELP btrfs_device_allocated_pct Percentage of device carved into chunks"
        echo "# TYPE btrfs_device_allocated_pct gauge"
        echo "btrfs_device_allocated_pct $ALLOC_PCT"
        echo "# HELP btrfs_metadata_size_bytes BTRFS metadata pool size"
        echo "# TYPE btrfs_metadata_size_bytes gauge"
        echo "btrfs_metadata_size_bytes $META_SIZE_BYTES"
        echo "# HELP btrfs_metadata_used_bytes BTRFS metadata pool used"
        echo "# TYPE btrfs_metadata_used_bytes gauge"
        echo "btrfs_metadata_used_bytes $META_USED_BYTES"
        echo "# HELP btrfs_metadata_utilization_pct BTRFS metadata pool utilization"
        echo "# TYPE btrfs_metadata_utilization_pct gauge"
        echo "btrfs_metadata_utilization_pct $META_PCT"

        # Composite health booleans for Gatus. Absence fails the pat()
        # conditions fail-closed (collector always writes the file).
        HEALTH_STATE=$(classify_btrfs_health)
        echo "# HELP btrfs_health_critical 1 = unalloc<5% or metadata>90% (metadata-ENOSPC precursor, 2026-06-26 crash class)"
        echo "# TYPE btrfs_health_critical gauge"
        if [ "$HEALTH_STATE" = "CRITICAL" ]; then
          echo "btrfs_health_critical 1"
        else
          echo "btrfs_health_critical 0"
        fi
        echo "# HELP btrfs_health_warning 1 = unalloc<10% or metadata>85%"
        echo "# TYPE btrfs_health_warning gauge"
        if [ "$HEALTH_STATE" = "OK" ]; then
          echo "btrfs_health_warning 0"
        else
          echo "btrfs_health_warning 1"
        fi

        # ── Scrub metrics ────────────────────────────────────────────────────
        # Status codes: 0=never 1=running 2=finished 3=interrupted/aborted
        echo "# HELP btrfs_scrub_status BTRFS scrub status (0=never 1=running 2=finished 3=interrupted)"
        echo "# TYPE btrfs_scrub_status gauge"
        echo "# HELP btrfs_scrub_errors_total Total errors found by last scrub"
        echo "# TYPE btrfs_scrub_errors_total gauge"
        echo "# HELP btrfs_scrub_duration_seconds Duration of last completed scrub in seconds"
        echo "# TYPE btrfs_scrub_duration_seconds gauge"
        echo "# HELP btrfs_scrub_error_free Composite: 1=all mounts finished+error-free 0=errors or not finished"
        echo "# TYPE btrfs_scrub_error_free gauge"
        echo "# HELP btrfs_scrub_last_completed_seconds Epoch of the start of the last FINISHED scrub (0 = never finished or unknown while a scrub runs). Labels are slash-sanitized (root=/, data=/data): gatus pat() globs cannot match a literal slash."
        echo "# TYPE btrfs_scrub_last_completed_seconds gauge"
        echo "# HELP btrfs_scrub_stale 1 = no scrub has FINISHED within the 10-day budget (weekly cadence + storm-era grace). With Persistent=false on the scrub timers a guard-deferred window does not catch up — a stale value is THE dark-coverage signal; a RUNNING scrub counts as fresh."
        echo "# TYPE btrfs_scrub_stale gauge"
        scrub_parse_errors=0
        scrub_total_errors=0
        scrub_all_finished=1
        # ── Recorded causes for an incomplete scrub (2026-11-30) ──────────
        # freeze #67 (2026-11-29 14:16:45) cut the stampede scrubs and
        # every mount reported "interrupted" afterwards, so
        # incomplete_unexplained paged "silently wedged" for a state the
        # system had on record. An incomplete scrub is EXPLAINED while the
        # newest record of what ended or deferred it is younger than one
        # coverage budget (the btrfs_scrub_stale budget: weekly cadence +
        # storm grace):
        #   (a) a boot after the scrub began — a crash or shutdown cut it;
        #   (b) a scrub-guard deferral of the same mount logged after the
        #       scrub began — the next weekly window answered by policy.
        # No record, or one older than the budget, is the wedge class.
        scrub_unexplained=0
        scrub_budget_seconds=864000
        scrub_now=$(date +%s)
        scrub_boot_epoch=$(awk '/^btime/ {print $2}' /proc/stat 2>/dev/null) || scrub_boot_epoch=0
        case "''${scrub_boot_epoch:-0}" in
          '''|*[!0-9]*) scrub_boot_epoch=0 ;;
        esac
        scrub_defer_log="${stateDir}/scrub-deferrals.log"
        # True when a record explains the incomplete LAST scrub of
        # $scrub_mnt (the two recorded causes above). Reads
        # $scrub_started_raw: this mount's "Scrub started/resumed:" line.
        scrub_interruption_has_record() {
          local mnt_start="" mnt_defer_last=0 last_record=0
          if [ -n "$scrub_started_raw" ]; then
            mnt_start=$(date -d "$scrub_started_raw" +%s 2>/dev/null) || mnt_start=""
            case "$mnt_start" in
              ""|*[!0-9]*) mnt_start="" ;;
            esac
          fi
          if [ -f "$scrub_defer_log" ]; then
            mnt_defer_last=$(awk -v m="$scrub_mnt" '$2 == m && $1 ~ /^[0-9]+$/ && $1 + 0 > best { best = $1 + 0 } END { print best + 0 }' "$scrub_defer_log" 2>/dev/null) || mnt_defer_last=0
            case "$mnt_defer_last" in
              ""|*[!0-9]*) mnt_defer_last=0 ;;
            esac
          fi
          if [ -n "$mnt_start" ] && [ "$scrub_boot_epoch" -gt 0 ] && [ "$mnt_start" -lt "$scrub_boot_epoch" ]; then
            last_record="$scrub_boot_epoch"
          fi
          if [ "$mnt_defer_last" -gt 0 ] && { [ -z "$mnt_start" ] || [ "$mnt_defer_last" -gt "$mnt_start" ]; }; then
            last_record="$mnt_defer_last"
          fi
          if [ "$last_record" -gt 0 ] && [ "$scrub_now" -ge "$last_record" ] && [ $(( scrub_now - last_record )) -le "$scrub_budget_seconds" ]; then
            return 0
          fi
          return 1
        }
        for scrub_mnt in / /data /mnt/hot; do
          scrub_out=$(timeout 30 btrfs scrub status "$scrub_mnt" 2>/dev/null) || continue
          # /mnt/hot adoption (2026-10-28, projects-subvol plan B11): per-mount
          # metrics from day one, but the composites (error_free /
          # incomplete_unexplained) only count the mount once its FIRST scrub
          # has completed — a never-started /mnt/hot would page
          # incomplete_unexplained on day one while the first weekly window
          # simply has not arrived yet. After first completion this branch
          # never fires again. stale=1 is honest (it IS unscrubbed); the gatus
          # Staleness check pages on it (mnt_hot leg, 2026-11-30).
          if [ "$scrub_mnt" = "/mnt/hot" ] && echo "$scrub_out" | grep -q 'no scrub.*started'; then
            echo "btrfs_scrub_status{mount=\"mnt_hot\"} 0"
            echo "btrfs_scrub_errors_total{mount=\"mnt_hot\"} 0"
            echo "btrfs_scrub_duration_seconds{mount=\"mnt_hot\"} 0"
            echo "btrfs_scrub_last_completed_seconds{mount=\"mnt_hot\"} 0"
            echo "btrfs_scrub_stale{mount=\"mnt_hot\"} 1"
            continue
          fi
          scrub_err=$(echo "$scrub_out" | awk '
            /no errors found/ {e=0}
            /with [0-9]+ error/ {match($0, /with ([0-9]+)/, a); e=a[1]}
            /found [0-9]+ error/ {match($0, /found ([0-9]+)/, a); e=a[1]}
            /Error summary/ {
              getline
              if (match($0, /Uncorrectable:[[:space:]]*([0-9]+)/, a)) e=a[1]
            }
            END {print e+0}
          ')
          : "''${scrub_err:=0}"
          scrub_total_errors=$(( scrub_total_errors + scrub_err ))
          echo "$scrub_out" | awk -v mnt="$scrub_mnt" -v err="$scrub_err" '
            BEGIN {status=3; duration=0; never=0}
            /no scrub.*started/ {never=1}
            /still running|Status:.*running/ {status=1}
            /finished|Status:.*finished/ {if(status!=1) status=2}
            /interrupted|Status:.*interrupted/ {if(status!=1 && status!=2) status=3}
            /finished after/ {
              if (match($0, /([0-9]+):([0-9]+):([0-9]+)/, t)) duration=t[1]*3600+t[2]*60+t[3]
            }
            /Duration:/ {
              h=0; mn=0; sc=0
              if (match($0, /([0-9]+)h/, a)) h=a[1]
              if (match($0, /([0-9]+)m/, b)) mn=b[1]
              if (match($0, /([0-9]+)s/, c)) sc=c[1]
              if (h+mn+sc > 0) duration=h*3600+mn*60+sc
              else if (match($0, /([0-9]+):([0-9]+):([0-9]+)/, t)) duration=t[1]*3600+t[2]*60+t[3]
            }
            END {
              if (never) status=0
              print "btrfs_scrub_status{mount=\"" mnt "\"} " status
              print "btrfs_scrub_errors_total{mount=\"" mnt "\"} " err
              print "btrfs_scrub_duration_seconds{mount=\"" mnt "\"} " duration
            }
          '
          # ── Last-COMPLETED staleness (2026-10-01, plan P2 #5) ──────────
          # A scrub that FINISHED weeks ago stays green on every existing
          # check while later windows are guard-deferred (scrub status keeps
          # reporting the last run) — only the completion AGE exposes the
          # dark-coverage class. Slash-sanitized labels keep gatus pat()
          # globs legal.
          scrub_label=$(echo "$scrub_mnt" | awk '{gsub(/^\//, ""); gsub(/\//, "_"); if ($0 == "") print "root"; else print}')
          # "Scrub resumed:" too: btrfs-progs 7.1 prints it for a resumed
          # scrub (binary-verified format strings — both start clean at
          # column 0, no leading tab). Matching only "started:" would
          # false-positive stale=1 on a resumed-and-finished fresh scrub.
          scrub_started_raw=$(echo "$scrub_out" | awk '/^[Ss]crub (started|resumed):/ {sub(/^[Ss]crub (started|resumed):[[:space:]]*/, ""); print; exit}') # dead-guard-ok: script downgrades to set -uo pipefail (no errexit) — the -n guard is reachable
          if echo "$scrub_out" | grep -qE 'Status:.*running|still running'; then
            # Coverage is happening RIGHT NOW — the running scrub's status
            # output carries no previous-completion date; stale stays 0.
            scrub_last_completed=0
            scrub_stale_v=0
          elif echo "$scrub_out" | grep -q 'Status:.*finished' && [ -n "$scrub_started_raw" ]; then
            scrub_last_completed=$(date -d "$scrub_started_raw" +%s 2>/dev/null) || scrub_last_completed=""
            if [ -n "$scrub_last_completed" ]; then
              scrub_age=$(( $(date +%s) - scrub_last_completed ))
              if [ "$scrub_age" -gt "$scrub_budget_seconds" ]; then scrub_stale_v=1; else scrub_stale_v=0; fi
            else
              # Unparseable date on a FINISHED scrub — surface loudly; the
              # gatus parse-errors leg fails rather than trusting 0.
              scrub_parse_errors=1
              scrub_last_completed=0
              scrub_stale_v=0
            fi
          else
            # Never started or interrupted: no completion within budget.
            scrub_last_completed=0
            scrub_stale_v=1
          fi
          echo "btrfs_scrub_last_completed_seconds{mount=\"$scrub_label\"} $scrub_last_completed"
          echo "btrfs_scrub_stale{mount=\"$scrub_label\"} $scrub_stale_v"
          # Only consider error-free if the scrub actually FINISHED (status=2)
          if [ "$scrub_err" -eq 0 ] && echo "$scrub_out" | grep -q 'Status:.*finished'; then
            : # this mount is finished and error-free
          else
            scrub_all_finished=0
          fi
          # Never-started (0) or interrupted (3) = an incomplete LAST scrub.
          # RUNNING (1) is deliberately NOT incomplete — the old composite
          # red the whole check during every scrub run. Incomplete WITH a
          # record of what ended or deferred it is expected; without one it
          # is the wedge class the composite pages on.
          scrub_mnt_incomplete=0
          if echo "$scrub_out" | grep -q 'no scrub.*started'; then
            scrub_mnt_incomplete=1
          fi
          if echo "$scrub_out" | grep -q 'Status:.*interrupted'; then
            scrub_mnt_incomplete=1
          fi
          if [ "$scrub_mnt_incomplete" -eq 1 ] && ! scrub_interruption_has_record; then
            scrub_unexplained=1
          fi
        done
        if [ "$scrub_all_finished" -eq 1 ] && [ "$scrub_total_errors" -eq 0 ]; then
          echo "btrfs_scrub_error_free 1"
        else
          echo "btrfs_scrub_error_free 0"
        fi

        # ── Guard-deferral discriminator (2026-09-15) ─────────────────────
        # The memory-emergency-guard stops the scrub units on ANY trip and
        # never restarts them (their weekly timer re-fires). While the
        # guard's churn-stop window is open (its churn-stopped state file
        # exists, is <24h old, and actually lists a scrub unit), an
        # incomplete scrub is EXPECTED — deferred, not wedged. Without
        # this discriminator the guard-stopped class and a silent wedge
        # were indistinguishable.
        SCRUB_DEFERRED=0
        guard_churn="/var/lib/memory-emergency-guard/churn-stopped"
        if [ -f "$guard_churn" ] && grep -q 'btrfs-scrub' "$guard_churn" 2>/dev/null; then
          churn_age=$(( $(date +%s) - $(stat -c %Y "$guard_churn" 2>/dev/null || echo 0) ))
          if [ "$churn_age" -ge 0 ] && [ "$churn_age" -le 86400 ]; then
            SCRUB_DEFERRED=1
          fi
        fi
        echo "# HELP btrfs_scrub_deferred_by_guard 1 = the memory-emergency-guard stopped scrub units in the last 24h and its churn window is still open — an incomplete scrub is EXPECTED (deferred), not a wedge"
        echo "# TYPE btrfs_scrub_deferred_by_guard gauge"
        echo "btrfs_scrub_deferred_by_guard ''${SCRUB_DEFERRED}"

        # ── Guard-defer COUNT ledger (2026-10-27) ─────────────────────────
        # The scrub guard appends "<epoch> <mount>" on EVERY defer (IO/zram
        # guard 0 OR streaming btrbk/balance guard 1). A perpetually
        # deferred scrub previously looked identical to a broken scrub
        # pipeline (never-finished red with no discriminator); the
        # deferral COUNT + last-defer age say "the guard is answering,
        # deliberately" — a static count with rising staleness is the
        # breakage class (the guard stopped deferring because the units
        # never even fire).
        DEFER_TOTAL=0
        DEFER_LAST=0
        if [ -f "${stateDir}/scrub-deferrals.log" ]; then
          DEFER_TOTAL=$(grep -c . "${stateDir}/scrub-deferrals.log" 2>/dev/null) || DEFER_TOTAL=0
          DEFER_LAST=$(sort -rn "${stateDir}/scrub-deferrals.log" 2>/dev/null | head -1 | cut -d' ' -f1) || DEFER_LAST=0
        fi
        case "''${DEFER_LAST:-0}" in
          '''|*[!0-9]*) DEFER_LAST=0 ;;
        esac
        case "''${DEFER_TOTAL:-0}" in
          '''|*[!0-9]*) DEFER_TOTAL=0 ;;
        esac
        echo "# HELP btrfs_scrub_deferred_total Times the scrub guard deferred a window (IO/zram pressure or a streaming btrbk/balance unit) — lifetime counter"
        echo "# TYPE btrfs_scrub_deferred_total counter"
        echo "btrfs_scrub_deferred_total ''${DEFER_TOTAL}"
        echo "# HELP btrfs_scrub_last_deferred_seconds Epoch of the most recent guard deferral (0 = never deferred)"
        echo "# TYPE btrfs_scrub_last_deferred_seconds gauge"
        echo "btrfs_scrub_last_deferred_seconds ''${DEFER_LAST}"

        echo "# HELP btrfs_scrub_staleness_parse_errors 1 = a FINISHED scrub's started-timestamp failed to parse — the staleness gauges above are unreliable"
        echo "# TYPE btrfs_scrub_staleness_parse_errors gauge"
        echo "btrfs_scrub_staleness_parse_errors ''${scrub_parse_errors:-1}"

        if [ "$scrub_total_errors" -gt 0 ]; then
          echo "btrfs_scrub_errors_present 1"
        else
          echo "btrfs_scrub_errors_present 0"
        fi

        if [ "$scrub_unexplained" -eq 1 ] && [ "$SCRUB_DEFERRED" -eq 0 ]; then
          echo "btrfs_scrub_incomplete_unexplained 1"
        else
          echo "btrfs_scrub_incomplete_unexplained 0"
        fi

        # ── Emergency reserve ──────────────────────────────────────────────────
        echo "# HELP btrfs_emergency_reserve_present Emergency BTRFS space reserve file exists"
        echo "# TYPE btrfs_emergency_reserve_present gauge"
        echo "# HELP btrfs_emergency_reserve_bytes Size of emergency reserve file"
        echo "# TYPE btrfs_emergency_reserve_bytes gauge"
        if [ -f ${emergencyReservePath} ]; then
          echo "btrfs_emergency_reserve_present 1"
          echo "btrfs_emergency_reserve_bytes $(stat -c %s ${emergencyReservePath} 2>/dev/null || echo 0)"
        else
          echo "btrfs_emergency_reserve_present 0"
          echo "btrfs_emergency_reserve_bytes 0"
        fi

        # ── Snapshot canary (2026-09-12 glob-delete incident) ──────────────
        # Local btrbk @ snapshots + the rescue tier count. ZERO root snapshots
        # = the incremental-send chain lost its anchor and the local rollback
        # window is gone — Gatus fires. ls on the automounted toplevel
        # triggers the automount (instant; harmless). Fail-closed: unreadable
        # dir counts as 0, which alerts.
        snap_count() {
          local dir=$1 count=0 entry
          if [ -d "$dir" ]; then
            for entry in "$dir"/@.*; do
              if [ -e "$entry" ]; then
                count=$(( count + 1 ))
              fi
            done
          fi
          echo "$count"
        }
        echo "# HELP btrfs_root_snapshots btrbk @ snapshots in /mnt/btrfs-root/.snapshots (0 = glob-delete or retention wedge)"
        echo "# TYPE btrfs_root_snapshots gauge"
        echo "# HELP btrfs_rescue_snapshots rescue snapshots in /mnt/btrfs-root/.rescue"
        echo "# TYPE btrfs_rescue_snapshots gauge"
        echo "# HELP btrfs_rescue_append_only 1 = .rescue verified chattr +a (subvolume delete blocked, self-tested per run)"
        echo "# TYPE btrfs_rescue_append_only gauge"
        echo "btrfs_root_snapshots $(snap_count /mnt/btrfs-root/.snapshots)"
        echo "btrfs_rescue_snapshots $(snap_count /mnt/btrfs-root/.rescue)"
        if [ "$(cat /var/lib/btrfs-rescue/protection 2>/dev/null || echo 0)" = "1" ]; then
          echo "btrfs_rescue_append_only 1"
        else
          echo "btrfs_rescue_append_only 0"
        fi
      } > "$TMP_FILE"
      mv "$TMP_FILE" "$METRICS_FILE"

      STATE=$(classify_btrfs_health)

      PREV_STATE=$(cat "$STATE_FILE" 2>/dev/null || echo "UNKNOWN")
      echo "$STATE" > "$STATE_FILE"

      if [ "$STATE" != "$PREV_STATE" ]; then
        echo "BTRFS health: $PREV_STATE -> $STATE (unalloc=''${UNALLOC_PCT}% meta=''${META_PCT}% alloc=''${ALLOC_PCT}%)"
      else
        echo "BTRFS health: $STATE (unalloc=''${UNALLOC_PCT}% meta=''${META_PCT}%)"
      fi
    '';
  };

  # ── Metadata balance: consolidates underused metadata chunks ──────────────
  # Runs weekly. Metadata chunks are small (256 MiB each), so this is fast
  # and safe. Reclaims allocated-but-underused metadata space back to the
  # unallocated pool, preventing the metadata ENOSPC crash (2026-06-26).
  btrfsBalanceMetadata = pkgs.writeShellApplication {
    name = "btrfs-balance-metadata";
    runtimeInputs = [
      btrfsChunkCheck
      pkgs.btrfs-progs
      pkgs.gawk
      pkgs.coreutils
      pkgs.gnugrep
    ];
    text = ''
      set -uo pipefail
      MOUNT="${""}/"

      # Guard 1: skip if a balance is already running
      STATUS=$(btrfs balance status "$MOUNT" 2>&1)
      if ! echo "$STATUS" | grep -qi "No balance found"; then
        echo "btrfs-balance-metadata: balance already in progress, skipping"
        echo "$STATUS"
        exit 0
      fi

      # Guard 0: never balance under IO or zram pressure
      # (2026-08-24: a manual balance at 99% IO PSI + zram 85% froze the machine solid)
      PSI_IO_SOME=$(awk '/^some/ {for (i = 2; i <= NF; i++) if ($i ~ /^avg10=/) {sub(/^avg10=/, "", $i); printf "%d", $i; exit}}' /proc/pressure/io)
      : "''${PSI_IO_SOME:=0}"
      ZRAM_ORIG=$(awk '{print $1}' /sys/block/zram0/mm_stat 2>/dev/null)
      : "''${ZRAM_ORIG:=0}"
      ZRAM_SIZE=$(cat /sys/block/zram0/disksize 2>/dev/null)
      : "''${ZRAM_SIZE:=1}"
      ZRAM_PCT=$(( ZRAM_ORIG * 100 / ZRAM_SIZE ))
      if [ "$PSI_IO_SOME" -ge 20 ] || [ "$ZRAM_PCT" -ge 80 ]; then
        echo "btrfs-balance-metadata: skipping — IO PSI some avg10=''${PSI_IO_SOME}% (>=20) or zram ''${ZRAM_PCT}% full (>=80); balance during pressure froze the machine (2026-08-24)"
        exit 0
      fi

      # Guard 2: need >= 5 GiB unallocated as bounce room
      eval "$(btrfs-chunk-check "$MOUNT" 2>/dev/null)"
      : "''${UNALLOC_BYTES:=0}"
      : "''${META_PCT:=0}"
      if [ "$UNALLOC_BYTES" -lt 5368709120 ]; then
        echo "btrfs-balance-metadata: insufficient unallocated ($((UNALLOC_BYTES / 1073741824)) GiB < 5 GiB), skipping"
        echo "If chunk headroom is needed: truncate -s 0 ${emergencyReservePath} first (frees its extents at once: no snapshot of @ holds /var/tmp), then on a QUIET system run 'sudo ionice -c 3 btrfs balance start -dusage=5 -dlimit=2 /'. NEVER balance while IO pressure is high or zram >=80% (2026-08-24 freeze)"
        exit 0
      fi

      echo "btrfs-balance-metadata: starting -musage=50 on $MOUNT (meta at ''${META_PCT}%)"
      btrfs balance start -musage=50 "$MOUNT"
      echo "btrfs-balance-metadata: completed"
      btrfs-chunk-check "$MOUNT" 2>/dev/null
    '';
  };

  # ── Data balance: consolidates underused data chunks (bounded) ─────────────
  # Runs weekly. -dlimit caps the number of chunks rewritten per run, preventing
  # runaway IO. Each data chunk is up to 1 GiB; -dlimit=10 means <= 10 GiB
  # relocated per run. Staggered AFTER metadata balance.
  btrfsBalanceData = pkgs.writeShellApplication {
    name = "btrfs-balance-data";
    runtimeInputs = [
      btrfsChunkCheck
      pkgs.btrfs-progs
      pkgs.gawk
      pkgs.coreutils
      pkgs.gnugrep
    ];
    text = ''
      set -uo pipefail
      MOUNT="${""}/"

      # Guard 1: skip if a balance is already running
      STATUS=$(btrfs balance status "$MOUNT" 2>&1)
      if ! echo "$STATUS" | grep -qi "No balance found"; then
        echo "btrfs-balance-data: balance already in progress, skipping"
        echo "$STATUS"
        exit 0
      fi

      # Guard 0: never balance under IO or zram pressure
      # (2026-08-24: a manual balance at 99% IO PSI + zram 85% froze the machine solid)
      PSI_IO_SOME=$(awk '/^some/ {for (i = 2; i <= NF; i++) if ($i ~ /^avg10=/) {sub(/^avg10=/, "", $i); printf "%d", $i; exit}}' /proc/pressure/io)
      : "''${PSI_IO_SOME:=0}"
      ZRAM_ORIG=$(awk '{print $1}' /sys/block/zram0/mm_stat 2>/dev/null)
      : "''${ZRAM_ORIG:=0}"
      ZRAM_SIZE=$(cat /sys/block/zram0/disksize 2>/dev/null)
      : "''${ZRAM_SIZE:=1}"
      ZRAM_PCT=$(( ZRAM_ORIG * 100 / ZRAM_SIZE ))
      if [ "$PSI_IO_SOME" -ge 20 ] || [ "$ZRAM_PCT" -ge 80 ]; then
        echo "btrfs-balance-data: skipping — IO PSI some avg10=''${PSI_IO_SOME}% (>=20) or zram ''${ZRAM_PCT}% full (>=80); balance during pressure froze the machine (2026-08-24)"
        exit 0
      fi

      # Guard 2: need >= 10 GiB unallocated as bounce room
      eval "$(btrfs-chunk-check "$MOUNT" 2>/dev/null)"
      : "''${UNALLOC_BYTES:=0}"
      if [ "$UNALLOC_BYTES" -lt 10737418240 ]; then
        echo "btrfs-balance-data: insufficient unallocated ($((UNALLOC_BYTES / 1073741824)) GiB < 10 GiB), skipping"
        echo "If chunk headroom is needed: truncate -s 0 ${emergencyReservePath} first (frees its extents at once: no snapshot of @ holds /var/tmp), then on a QUIET system run 'sudo ionice -c 3 btrfs balance start -dusage=5 -dlimit=2 /'. NEVER balance while IO pressure is high or zram >=80% (2026-08-24 freeze)"
        exit 0
      fi

      echo "btrfs-balance-data: starting -dusage=50 -dlimit=10 on $MOUNT"
      btrfs balance start -dusage=50 -dlimit=10 "$MOUNT"
      echo "btrfs-balance-data: completed"
      btrfs-chunk-check "$MOUNT" 2>/dev/null
    '';
  };

  # ── Emergency reserve: pre-allocated space for BTRFS recovery ──────────────
  # A fallocated file in /var/tmp (a nested subvolume: no snapshot of @ holds
  # it). Truncate it to 0 bytes for its space at once when you need to run
  # balance, repair, or survive metadata ENOSPC. The file is NOT made whole
  # automatically after that. Re-provision with:
  #   sudo systemctl start btrfs-emergency-reserve
  # (a start also makes a spent file, one smaller than the reserve, whole
  # again; scripts/test-btrfs-emergency-reserve.sh runs the four paths)
  btrfsEmergencyReserve = pkgs.writeShellApplication {
    name = "btrfs-emergency-reserve";
    runtimeInputs = [
      pkgs.util-linux # fallocate
      pkgs.coreutils # stat, df, chmod
      pkgs.gawk
    ];
    text = ''
      set -uo pipefail
      # The unit sets neither; the selftest sets both.
      RESERVE_FILE="''${RESERVE_FILE:-${emergencyReservePath}}"
      RESERVE_BYTES="''${RESERVE_BYTES:-$((10 * 1024 * 1024 * 1024))}"
      HEADROOM_BYTES=$((RESERVE_BYTES / 2))

      size_text() {
        if [ "$(($1 % 1073741824))" -eq 0 ]; then
          echo "$(($1 / 1073741824)) GiB"
        else
          echo "$(($1 / 1048576)) MiB"
        fi
      }

      if [ -f "$RESERVE_FILE" ]; then
        CURRENT_SIZE=$(stat -c %s "$RESERVE_FILE" 2>/dev/null || echo 0)
        if [ "$CURRENT_SIZE" -ge "$RESERVE_BYTES" ]; then
          echo "btrfs-emergency-reserve: already exists ($(size_text "$CURRENT_SIZE"))"
          exit 0
        fi
        # Truncated to 0 bytes when it was spent: made whole below.
        echo "btrfs-emergency-reserve: spent ($(size_text "$CURRENT_SIZE") left of $(size_text "$RESERVE_BYTES")), making it whole"
      fi

      # The filesystem that holds the file needs the reserve and its own
      # headroom beside it (half the reserve).
      FREE_BYTES=$(df -B1 "$(dirname "$RESERVE_FILE")" | awk 'NR==2 {print $4}')
      MIN_FREE=$((RESERVE_BYTES + HEADROOM_BYTES))
      if [ "$FREE_BYTES" -lt "$MIN_FREE" ]; then
        echo "btrfs-emergency-reserve: insufficient free space ($(size_text "$FREE_BYTES") available on $(dirname "$RESERVE_FILE"), need $(size_text "$MIN_FREE"))"
        exit 1
      fi

      echo "btrfs-emergency-reserve: creating a reserve of $(size_text "$RESERVE_BYTES")..."
      fallocate -l "$RESERVE_BYTES" "$RESERVE_FILE"
      chmod 644 "$RESERVE_FILE"
      echo "btrfs-emergency-reserve: created at $RESERVE_FILE"
      echo "  To free emergency space: truncate -s 0 $RESERVE_FILE"
      echo "  To re-provision after use: sudo systemctl start btrfs-emergency-reserve"
    '';
  };

  # ── Compsize metrics: compression ratio (runs every 6h — compsize is slow) ──
  btrfsCompsizeMetrics = pkgs.writeShellApplication {
    name = "btrfs-compsize-metrics";
    runtimeInputs = [
      pkgs.btrfs-progs
      pkgs.compsize
      pkgs.gawk
      pkgs.coreutils
    ];
    text = ''
      set -uo pipefail
      METRICS_FILE="${textfileDir}/btrfs-compression.prom"
      # mktemp + trap per the repo textfile doctrine: a fixed $METRICS.tmp
      # wedges on a foreign-owned leftover in the sticky 1777 dir (the
      # 2026-09-02..06 mail-relay class); unique tmp + CAP_FOWNER on the
      # unit cannot wedge.
      mkdir -p "${textfileDir}"
      TMP_FILE=$(mktemp "''${METRICS_FILE}.XXXXXX") || exit 1
      chmod 644 "$TMP_FILE"
      trap 'rm -f "$TMP_FILE"' EXIT

      {
        echo "# HELP btrfs_compression_ratio_pct BTRFS compression ratio percentage"
        echo "# TYPE btrfs_compression_ratio_pct gauge"

        for comp_mnt in / /data; do
          compsize_out=$(compsize "$comp_mnt" 2>/dev/null) || continue
          echo "$compsize_out" | awk -v mnt="$comp_mnt" '
            /^TOTAL/ {
              pct = $2; gsub(/%/, "", pct)
              print "btrfs_compression_ratio_pct{mount=\"" mnt "\"} " pct
            }
          '
        done
      } > "$TMP_FILE"
      mv "$TMP_FILE" "$METRICS_FILE"
    '';
  };
in
{
  systemd = {
    # ── State directories ────────────────────────────────────────────────────
    tmpfiles.rules = [
      (mkStateDir stateDir "0755" "root" "root")
      # /var/tmp is aged after 30 days (tmp.conf); the reserve stays.
      "x ${emergencyReservePath}"
    ];

    services = {
      # ── Metrics collector service ───────────────────────────────────────────
      btrfs-health = {
        description = "BTRFS chunk allocation health monitor";
        inherit onFailure;
        startLimitBurst = 5;
        startLimitIntervalSec = 300;
        serviceConfig = lib.mkMerge [
          (serviceOneshotDefaults { })
          (harden {
            MemoryMax = "128M";
            # CAP_SYS_ADMIN: scrub-progress ioctl. CAP_FOWNER +
            # CAP_DAC_OVERRIDE: mktemp+mv over a foreign-owned leftover in
            # the sticky textfile dir (repo textfile doctrine).
            CapabilityBoundingSet = "CAP_SYS_ADMIN CAP_FOWNER CAP_DAC_OVERRIDE";
            ReadWritePaths = [
              textfileDir
              stateDir
            ];
            # The reserve's size is read from /var/tmp (2027-01-01).
            PrivateTmp = false;
          })
          {
            Type = "oneshot";
            ExecStart = lib.getExe btrfsHealthMetrics;
            # 2026-08-31: `btrfs scrub status /` hung 1h+ with no unit-level
            # timeout (the global DefaultTimeoutStartSec was NOT live on the
            # deployed system — /etc/systemd/system.conf.d/ empty). Fail a
            # wedged collection into onFailure alerting instead of pinning
            # "activating" forever and staling btrfs.prom.
            TimeoutStartSec = "3min";
          }
        ];
      };

      # ── GC guard: ExecCondition (IO admission, skip-on-refuse) + ExecStartPre
      # (space legs) on nix-gc ────────────────────────────────────────────────
      # Gates (fixed 2026-08-21, was the 5-night deadlock): absolute
      # device-unallocated floor (< 5 GiB) + metadata >90% hard block. The
      # old "<10% of device" gate demanded 72 GiB of chunk-level unalloc that
      # GC itself can never restore (only balance returns chunks). On a SPACE
      # abort the guard exits 1 → systemd marks nix-gc as failed → OnFailure
      # triggers notify-failure (desktop notification). This PREVENTS the
      # 2026-06-26 crash: GC on a metadata-starved filesystem. IO-storm
      # refusals skip instead (ExecCondition, 2026-10-17).
      # 2026-12-31: the guard reads the STORE's filesystem (gcStoreFs).
      # It read the root alone until then, and so refused nix-gc every
      # night over the root's 1 MiB of unallocated space while the store
      # has lived on the Samsung since 2026-09-07.
      nix-gc = {
        inherit onFailure;
        serviceConfig = {
          ExecCondition = "${lib.getExe btrfsGcAdmission} --name nix-gc";
          ExecStartPre = "${lib.getExe btrfsGcGuard} ${gcStoreFs}";
        };
      };

      # ── Build cleanup guard ─────────────────────────────────────────────────
      # nix-build-cleanup does rm -rf on build sandboxes — also metadata-intensive.
      nix-build-cleanup = {
        serviceConfig = {
          ExecCondition = "${lib.getExe btrfsGcAdmission} --name nix-build-cleanup";
          ExecStartPre = "${lib.getExe btrfsGcGuard} ${gcStoreFs}";
        };
      };

      # ── Compsize metrics collector (every 6h — compsize walks the extent tree) ─
      btrfs-compsize = {
        description = "BTRFS compression ratio metrics collector";
        inherit onFailure;
        startLimitBurst = 5;
        startLimitIntervalSec = 300;
        serviceConfig = lib.mkMerge [
          (serviceOneshotDefaults { })
          (harden {
            MemoryMax = "2G";
            CapabilityBoundingSet = "CAP_SYS_ADMIN CAP_FOWNER CAP_DAC_OVERRIDE";
            ReadWritePaths = [ textfileDir ];
          })
          {
            Type = "oneshot";
            # IO-admission gate (2026-10-17 compsize battery): the 23:29
            # boot's OnBootSec=30min fire landed the full-dataset walk
            # INSIDE the boot storm (io PSI some avg10 ~87% at 23:57) — the
            # exact class the balance/gc fleet already refuses. Same
            # contract: a skipped collection is free, the 6h timer refires.
            # ExecCondition (2026-10-17): a refusal skips the unit instead
            # of failing it — same amber-noise class as nix-build-cleanup.
            ExecCondition = "${lib.getExe btrfsGcAdmission} --name btrfs-compsize";
            ExecStart = lib.getExe btrfsCompsizeMetrics;
            # 10min: 120s timed out at boot+5min (2026-10-12: 530ms CPU over
            # 2m08s wall — pure IO-wait under the boot storm). The walk is
            # latency-bound on the QLC root; the timeout must tolerate
            # contention, not race it.
            TimeoutStartSec = "10min";
          }
          # idle class (fstrim pattern, the row's prescription): the gate
          # above already refuses storms, so idle only yields to admitted
          # post-boot traffic; starvation self-heals at the next 6h fire.
          ioTier.maintenance
        ];
      };

      # ── Metadata balance: weekly chunk consolidation ────────────────────────
      # Consolidates underused metadata chunks back to the unallocated pool.
      # Fast and safe: metadata chunks are 256 MiB each. ExecStartPre = the
      # gc guard (freeze #21): balance is the heaviest metadata-churn job on
      # this fs and must refuse to start into an IO storm or a recent guard
      # trip (the 2026-08-24 crash was a manual balance; the timer must not
      # replay it unattended). The space leg also enforces the runbook's
      # "free extents BEFORE balancing" ordering on the timer path.
      btrfs-balance-metadata = {
        description = "BTRFS metadata balance (consolidate underused metadata chunks)";
        inherit onFailure;
        startLimitBurst = 1;
        startLimitIntervalSec = 86400;
        serviceConfig = lib.mkMerge [
          (serviceOneshotDefaults { })
          (harden {
            MemoryMax = "256M";
            CapabilityBoundingSet = "CAP_SYS_ADMIN";
            ProtectSystem = false;
          })
          {
            Type = "oneshot";
            ExecCondition = "${lib.getExe btrfsGcAdmission} --name btrfs-balance-metadata";
            ExecStartPre = lib.getExe btrfsGcGuard;
            ExecStart = lib.getExe btrfsBalanceMetadata;
            TimeoutStartSec = "1h";
          }
        ];
      };

      # ── Data balance: weekly bounded chunk consolidation ─────────────────────
      # -dlimit=10 caps relocation to <= 10 chunks per run. Staggered after
      # metadata balance (Mon 05:00, metadata runs at Mon 04:00). ExecStartPre
      # = the gc guard (same IO-admission + space contract as the metadata
      # balance above).
      btrfs-balance-data = {
        description = "BTRFS data balance (consolidate underused data chunks, bounded)";
        inherit onFailure;
        startLimitBurst = 1;
        startLimitIntervalSec = 86400;
        serviceConfig = lib.mkMerge [
          (serviceOneshotDefaults { })
          (harden {
            MemoryMax = "256M";
            CapabilityBoundingSet = "CAP_SYS_ADMIN";
            ProtectSystem = false;
          })
          {
            Type = "oneshot";
            ExecCondition = "${lib.getExe btrfsGcAdmission} --name btrfs-balance-data";
            ExecStartPre = lib.getExe btrfsGcGuard;
            ExecStart = lib.getExe btrfsBalanceData;
            TimeoutStartSec = "2h";
          }
        ];
      };

      # ── Emergency reserve: pre-allocated space for recovery ──────────────────
      # Creates a 10 GiB fallocated file in /var/tmp on boot (a nested
      # subvolume: no snapshot of @ holds it). Truncate it for instant free
      # space when you need to run balance, repair, or survive metadata
      # ENOSPC. Re-provision: systemctl start btrfs-emergency-reserve
      btrfs-emergency-reserve = {
        description = "BTRFS emergency space reserve (10 GiB fallocated file)";
        wantedBy = [ "multi-user.target" ];
        serviceConfig = lib.mkMerge [
          (serviceOneshotDefaults { })
          (harden {
            MemoryMax = "64M";
            # The file is written to the real /var/tmp (2027-01-01): a private
            # one would lose it when the unit ends, and the health unit reads it.
            PrivateTmp = false;
            ProtectSystem = "strict";
            ReadWritePaths = [ "/var/tmp" ];
          })
          {
            Type = "oneshot";
            ExecStart = lib.getExe btrfsEmergencyReserve;
            RemainAfterExit = true;
          }
        ];
      };
    };

    timers = {
      btrfs-health = {
        description = "BTRFS health check every 5 minutes";
        wantedBy = [ "timers.target" ];
        timerConfig = {
          OnBootSec = "1min";
          OnUnitActiveSec = "5min";
          AccuracySec = "30s";
        };
      };

      btrfs-compsize = {
        description = "BTRFS compression ratio check every 6 hours";
        wantedBy = [ "timers.target" ];
        timerConfig = {
          # 30min: 5min landed the walk inside the boot IO storm
          # (clickhouse/postgres recovery + model loads), guaranteeing the
          # old 120s timeout's failure. 6h recurrence from boot keeps
          # coverage; firing later keeps boot clean.
          OnBootSec = "30min";
          OnUnitActiveSec = "6h";
          AccuracySec = "5m";
        };
      };

      # ── Balance timers (weekly, staggered before nix-gc at 00:00) ───────────────
      # Metadata at Mon 04:00, Data at Mon 05:00. Both guarded by chunk-check.
      btrfs-balance-metadata = {
        description = "Weekly BTRFS metadata balance (consolidate chunks)";
        wantedBy = [ "timers.target" ];
        timerConfig = {
          OnCalendar = "Mon 04:00";
          AccuracySec = "30m";
          Persistent = true;
        };
      };

      btrfs-balance-data = {
        description = "Weekly BTRFS data balance (bounded chunk consolidation)";
        wantedBy = [ "timers.target" ];
        timerConfig = {
          OnCalendar = "Mon 05:00";
          AccuracySec = "30m";
          Persistent = true;
        };
      };
    };
  };

  assertions = [
    {
      assertion =
        config.systemd.services.btrfs-health.serviceConfig.PrivateTmp == false
        && config.systemd.services.btrfs-emergency-reserve.serviceConfig.PrivateTmp == false;
      message = "btrfs-health: the emergency reserve lives in ${emergencyReservePath}; the unit that creates it and the unit that reads its size must see the real /var/tmp (PrivateTmp = false on both)";
    }
    {
      assertion = builtins.any (rule: rule == "x ${emergencyReservePath}") config.systemd.tmpfiles.rules;
      message = ''btrfs-health: systemd-tmpfiles ages /var/tmp after 30 days; the rule "x ${emergencyReservePath}" keeps the reserve'';
    }
  ];
}
