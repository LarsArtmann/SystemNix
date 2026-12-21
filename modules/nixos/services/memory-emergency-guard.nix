# Runbook: docs/services/memory-emergency-guard.md
# Memory emergency guard.
#
# Converts the memory-thrash kernel-freeze death spiral into a controlled
# degradation by proactively sacrificing the socket-activated LLM backend
# (FastFlowLM, ~25 GB unevictable shmem once its mmap'd model is fully
# resident) when the system enters the pre-freeze zone.
#
# 2026-08-22 incident #1 (the class this guards): the machine froze solid at
# 00:27 after a chain that started at 22:25 with zram swap at 100%
# (Free swap = 0 kB of 29.5 GB), flm's model locked in as ~25 GB UNEVICTABLE
# shmem (shmem eviction requires swap space — with zram full there is none),
# ~56 GB anon, page cache evicted to ~0.6 GB. The kernel OOM killer cascaded
# (flm killed 4x, ollama 2x) and after midnight the combination of nightly
# btrbk sends + nix-gc deletes + zram refault CPU burn (ClickHouse reported
# "100% busy for 600s" — zram page-fault decompression storm) froze the
# kernel completely: journal stops 00:27:09, no panic, no shutdown, WDT
# would have fired at 10 min; the user power-cycled at 00:31. Gatus had
# ALREADY alerted "Memory pressure CRITICAL" to Discord at 23:44 — the
# warning existed, the automated action did not.
#
# 2026-08-22 incident #2 (05:49, the SAME NIGHT, post-guard): the guard
# tripped 7x (03:32-04:53, MemAvail 5.4-9.7%, zram stuck at 98.6%) but the
# machine STILL froze at 05:49:56 — journal cut mid-write, no OOM dump, no
# shutdown. Three compounding design gaps, all fixed here:
#
#   1. THE FEEDBACK LOOP: stopping only fastflowlm.service leaves the
#      ACTIVATION SOCKET up by design ("self-heals on next connection").
#      Under the resulting alert storm every trip CAUSED gatus alerts →
#      PapDashboard ingest → the LLM insight enricher → a flm connection →
#      a fresh 21.6 GB cold load into a zram-full machine → re-trip ~10 min
#      later (flm's restart backoff cadence). The guard's own alerts woke
#      its sacrifice victim. Fix: trip ALSO stops fastflowlm.socket —
#      connections then fail FAST (ECONNREFUSED, enricher degrades
#      gracefully) instead of cold-loading the model; the guard restores
#      the socket once memory has recovered past a margin.
#
#   2. THE PSI BLIND SPOT: the final freeze was a refault-thrash death —
#      PSI some avg10 >50% (gatus "Memory pressure CRITICAL" fired at
#      05:49:39) while MemAvailable stayed ≥10% (51 GiB of page cache gave
#      the reclaim code headroom), so NEITHER trip zone fired at the 05:48:58
#      guard run. The kernel died of zram decompression CPU burn 17 s later.
#      Fix: Zone 3 trips on PSI some avg10 ≥40% AND zram ≥80% regardless of
#      MemAvailable.
#
#   3. CADENCE: the 60 s timer tick landed 2 s AFTER the kernel died.
#      Default interval is now 30 s (a 64M oneshot — cheap).
#
# 2026-08-31 16:34 freeze (incident #3, the Zone 4 motivation): the box
# froze with zram EMPTY (~0%), MemAvailable healthy and NO oomd kills —
# every existing zone was blinded. The driver was pure sustained memory-PSI
# stall (gatus "Memory pressure CRITICAL" flapped for ~2 h straight) caused
# by FOUR stacked full-disk readers on the single QLC NVMe: the btrbk-data
# 9-day-outage full re-send, weekly autoScrub on / AND /data (Persistent
# catch-up fired at boot), and flm cold-loading 21.6 GB four times (the
# v1.0.2 heap bug core-dumped every attempt; each restart re-paid the read,
# stretched from 2-5 min to 27-43 min under contention). By 16:33 even the
# guard itself and the PSI collector stopped completing their 30 s cycles;
# journal cut at 16:34:42 mid-entry; hard reset at 16:36. Zone 3's
# zram>=80% gate is what blinded it — this freeze class never touches zram.
# Fix: Zone 4 trips on SUSTAINED memory-PSI alone (some avg60 >= threshold).
# avg60 (a full-minute average of ALL tasks stalled on memory) resists the
# legitimate avg10 bursts a big nix build produces.
#
# 2026-08-24 crash #3 (the Zone 6 motivation): a manual btrfs balance at 0%
# chunk-unalloc, stacked on zram 85% + ClickHouse merge churn, drove I/O PSI
# to ~99% and the kernel froze in 2.5 min — a scheduler livelock with
# HEALTHY-looking memory gauges (docs/status/2026-08-24_08-00_crash3-*). The
# memory zones cannot see this class: the stall axis is I/O, not memory.
# Zone 6 trips on SUSTAINED io-pressure some avg60 — but ONLY when real disk
# activity corroborates it (per-disk io_ticks delta vs the previous guard
# run): D-state tasks parked on dead automounts produce phantom 80-99% I/O
# PSI with IDLE disks (the 2026-08-24 ln lesson), and tripping the guard on
# that phantom would needlessly sacrifice flm. On trip the guard stops the
# resumable churn sources (btrbk sends, btrfs balance + scrub) IN ADDITION
# to the flm sacrifice — btrbk resumes incrementally from its next timer
# fire, balance/scrub timers re-fire on schedule; nothing is lost.
#
# 2026-10-25 restore-gate asymmetry (the budget-burn class): the socket
# restore gate checked ONLY the memory axis — but the dominant trip zone on
# this machine is Zone 6 (4188 of 4331 trips), whose storms leave the
# memory gauges HEALTHY (live: MemAvailable 50.6%, mem PSI 0.07 avg60, io
# PSI 83% avg60). Every restore firing in a storm's cooldown gaps passed
# the memory gate, cold-loaded 21.6 GB into the active storm, and
# re-tripped within ticks: the daily budget (3) burned before noon, the
# socket stayed DOWN (restore_capped 1) until a manual restart, and every
# LLM consumer (browser-history chat/summaries, PMA, paperless enricher)
# 503'd all day. Fix: the restore gate now ALSO requires io PSI some avg60
# below a strict bar (restoreIoSomeAvg60ThresholdPercent, 20 — half the
# Zone 6 trip bar), extending to the socket the io-drain doctrine the
# churn re-arm already had (the re-arm path has waited for io calm since
# 2026-09-17 — the socket, whose cold load is the heaviest burst of all,
# was the only unit allowed to re-enter the storm).
#
# The guard closes that gap: stop the flm backend BEFORE the cliff. flm is
# the designated sacrifice (stateless, socket-activated, self-heals on the
# next connection with a 1-3 min cold load — OOMScoreAdjust=300 already
# encodes this philosophy for the kernel OOM killer; this guard acts
# earlier, deterministically, without waiting for global exhaustion).
#
# Metric freshness: the .prom file is rewritten on EVERY run (atomic
# mktemp+mv). If the guard itself dies, the file FREEZES at its last
# content — node_exporter keeps serving stale text, so a Gatus presence
# pat alone can NEVER see a dead guard (the 2026-09-15 gap). Two layers
# close it: this script stamps memory_emergency_guard_last_run_timestamp
# _seconds on every run, and system-health derives the
# system_memory_guard_metrics_fresh composite from the textfile mtime
# (a frozen file flips it to 0 and the Gatus check fires).
_: {
  flake.nixosModules.memory-emergency-guard =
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

      cfg = config.services.memory-emergency-guard;
      textfileDir = "/var/lib/prometheus-node-exporter/textfile_collectors";
      stateDir = "/var/lib/memory-emergency-guard";

      guardScript = pkgs.writeShellApplication {
        name = "memory-emergency-guard-check";
        runtimeInputs = [
          pkgs.coreutils
          pkgs.gawk
          pkgs.findutils
          pkgs.systemd
        ];
        text = ''
          set -euo pipefail

          OUT="${textfileDir}/memory-emergency-guard.prom"
          # mktemp + trap per the repo textfile doctrine: the 1777 sticky dir
          # eventually collects foreign-owned leftovers, and a fixed $OUT.tmp
          # wedges the rename even for root without CAP_FOWNER (the caps
          # below defeat the sticky-bit rule, but the unique-tmp form needs
          # no caps and keeps the audit exception list empty).
          TMP=$(mktemp "''${OUT}.XXXXXX")
          chmod 644 "$TMP"
          trap 'rm -f "$TMP"' EXIT
          COUNT_FILE="${stateDir}/tripped.count"
          LAST_TRIP_FILE="${stateDir}/last-trip"
          RESTORED_COUNT_FILE="${stateDir}/restored.count"
          CHURN_STOPPED_FILE="${stateDir}/churn-stopped"
          CHURN_REARM_FILE="${stateDir}/churn-rearm.count"
          BACKUP_STOPPED_EPOCH_FILE="${stateDir}/backup-stopped.epoch"
          BACKUP_CATCHUP_EPOCH_FILE="${stateDir}/backup-catchup.epoch"
          BACKUP_CATCHUP_COUNT_FILE="${stateDir}/backup-catchup.count"
          COOLDOWN_LOG_EPOCH_FILE="${stateDir}/cooldown-log.epoch"
          CAPPED_LOG_EPOCH_FILE="${stateDir}/capped-log.epoch"
          DRIFT_LOG_EPOCH_FILE="${stateDir}/drift-log.epoch"
          CGROUP_IO_SNAPSHOT="${stateDir}/cgroup-io.last"
          MEMORY_KILLS_COUNT_FILE="${stateDir}/memory-kills.count"
          LAST_MEMORY_KILL_FILE="${stateDir}/last-memory-kill"
          LAST_MEMORY_KILL_ATTEMPT_FILE="${stateDir}/last-memory-kill-attempt"
          MEMORY_REBOOT_SINCE_FILE="${stateDir}/memory-reboot-since"
          SOCKET_UNITS="${lib.concatStringsSep " " cfg.socketUnits}"
          # The sacrifice list lives in a variable like SOCKET_UNITS (2026-11-26):
          # evo-x2 configures it EMPTY (observe-only), and a helper called with
          # a literal empty expansion is a shellcheck SC2119/SC2120 finding,
          # which fails the host build of this script inside
          # writeShellApplication. The VM node never sees that shape (its
          # lists are non-empty), so build BOTH variants after a guard edit.
          SACRIFICE_UNITS="${lib.concatStringsSep " " cfg.sacrificeUnits}"
          # Memory kill + last-resort reboot (2026-12-20 incident): the
          # socket/sacrifice lists were empty on evo-x2 and a single bash in
          # an SSH session scope reached 130 GB while the box sat in reclaim
          # livelock for 40 minutes. On a memory-zone trip the guard now also
          # SIGKILLs the largest leaf unit cgroup (memory.current + swap) and,
          # if the below-floor + swap-exhausted state persists, forces a
          # reboot as the last resort.
          MEMORY_KILL_ENABLE="${lib.boolToString cfg.memoryKill.enable}"
          MEMORY_KILL_PROTECT_UNITS="${lib.concatStringsSep " " cfg.memoryKill.protectUnits}"
          MEMORY_KILL_MIN_BYTES=${toString (cfg.memoryKill.minTargetGiB * 1024 * 1024 * 1024)}
          MEMORY_KILL_MIN_INTERVAL_SECONDS=${toString cfg.memoryKill.minIntervalSeconds}
          MEMORY_REBOOT_ENABLE="${lib.boolToString cfg.memoryKill.reboot.enable}"
          MEMORY_REBOOT_AFTER_SECONDS=${toString cfg.memoryKill.reboot.afterSeconds}
          MEMORY_REBOOT_SWAP_FREE_PERCENT=${toString cfg.memoryKill.reboot.swapFreePercent}
          MAX_RESTORES_PER_DAY=${toString cfg.maxRestoresPerDay}
          IO_ACTION_COOLDOWN_SECONDS=${toString cfg.ioActionCooldownSeconds}
          # VM-test seams (like the kernel sources below): an env override
          # wins over the baked config value so scenario 9d can exercise the
          # ioPause branch without flipping it on for every earlier zone-6
          # scenario (their assertions cover the socket-stop path).
          IO_PAUSE_ENABLE="''${IO_PAUSE_ENABLE:-${lib.boolToString cfg.ioPause.enable}}"
          IO_PAUSE_PATTERNS="''${IO_PAUSE_PATTERNS:-${lib.concatStringsSep " " cfg.ioPause.cgroupPatterns}}"
          IO_PAUSE_MAX_GROUPS=${toString cfg.ioPause.maxPauseGroups}
          IO_PAUSE_MIN_RATE_MB=${toString cfg.ioPause.minDriverRateMB}
          IO_PAUSE_MIN_SHARE_PCT=${toString cfg.ioPause.minDriverTopSharePercent}
          CGROUP_SAMPLE_SECONDS="''${CGROUP_SAMPLE_SECONDS:-${toString cfg.ioPause.sampleSeconds}}"
          CGROUP_WALK_TIMEOUT="''${CGROUP_WALK_TIMEOUT:-5}"
          # the two seams above carry VM-test overrides only; a malformed value
          # would make sleep/timeout exit non-zero and abort the trip action
          # under set -e, so anything but an unsigned integer falls back
          [ -n "$CGROUP_SAMPLE_SECONDS" ] || CGROUP_SAMPLE_SECONDS=${toString cfg.ioPause.sampleSeconds}
          case "$CGROUP_SAMPLE_SECONDS" in
            *[!0-9]*) CGROUP_SAMPLE_SECONDS=${toString cfg.ioPause.sampleSeconds} ;;
          esac
          [ -n "$CGROUP_WALK_TIMEOUT" ] || CGROUP_WALK_TIMEOUT=5
          case "$CGROUP_WALK_TIMEOUT" in
            *[!0-9]*) CGROUP_WALK_TIMEOUT=5 ;;
          esac
          IO_PAUSE_CALM_SECONDS=${toString cfg.ioPause.calmSeconds}
          IO_PAUSE_MAX_SECONDS=${toString cfg.ioPause.maxPausedSeconds}
          PAUSE_FILE="${stateDir}/io-paused"
          IO_PAUSE_NOMATCH_FILE="${stateDir}/io-pause-nomatch.count"
          IO_PAUSE_DISARMED_FILE="${stateDir}/io-pause-nomatch.fired"
          PAUSE_CALM_EPOCH_FILE="${stateDir}/io-pause-calm.epoch"
          STORM_LATCH_EPOCH_FILE="${stateDir}/storm-latch.epoch"

          # Kernel data sources, env-overridable for the VM regression test
          # (tests/test-memory-emergency-guard.nix fakes them to exercise the
          # trip zones + restore state machine). Production always reads the
          # real files — the systemd unit never sets these.
          MEMINFO_SRC="''${MEMINFO_SRC:-/proc/meminfo}"
          ZRAM_MM_STAT_SRC="''${ZRAM_MM_STAT_SRC:-/sys/block/zram0/mm_stat}"
          ZRAM_DISKSIZE_SRC="''${ZRAM_DISKSIZE_SRC:-/sys/block/zram0/disksize}"
          PSI_SRC="''${PSI_SRC:-/proc/pressure/memory}"
          IO_PSI_SRC="''${IO_PSI_SRC:-/proc/pressure/io}"
          DISKSTATS_SRC="''${DISKSTATS_SRC:-/proc/diskstats}"
          CGROUP_IO_SRC="''${CGROUP_IO_SRC:-/sys/fs/cgroup}"
          CGROUP_IO_SRC="''${CGROUP_IO_SRC%/}"
          CGROUP_MEM_SRC="''${CGROUP_MEM_SRC:-/sys/fs/cgroup}"
          CGROUP_MEM_SRC="''${CGROUP_MEM_SRC%/}"
          # Dry-run seams for the VM regression test: a file path turns the
          # kill / reboot into an append-only record instead of acting on the
          # VM's own units (production never sets either variable).
          MEMORY_KILL_DRY_RUN_FILE="''${MEMORY_KILL_DRY_RUN_FILE:-}"
          MEMORY_REBOOT_DRY_RUN_FILE="''${MEMORY_REBOOT_DRY_RUN_FILE:-}"
          # Absolute path from runtimeInputs (pkgs.systemd), so the last-resort
          # reboot never depends on a unit manager's PATH.
          SYSTEMCTL_BIN="$(command -v systemctl || true)"
          SYSTEMCTL_BIN="''${SYSTEMCTL_BIN:-systemctl}"
          PROC_ROOT="''${PROC_ROOT:-/proc}"

          # One cgroup I/O sample (2026-11-26): ONE find + ONE awk over every
          # io.stat below $CGROUP_IO_SRC, any depth (session scopes and
          # app.slice/run-*.scope sit 3-6 levels down), the root cgroup
          # excluded. Prints "<rbytes+wbytes bytes> <cgroup path>" with the
          # /io.stat suffix STRIPPED, so "<path>/cgroup.procs" resolves.
          # Until 2026-11-26 the walk kept that suffix and the pause loop
          # looked for cgroup.procs inside a file named io.stat: 13,311
          # zone-6 trips, 0 pauses. It also forked one awk per cgroup inside
          # a 10 s timeout (11.36 s wall under a storm; the truncated result
          # read as "no match").
          #
          # READER SHAPE (2026-11-26, measured): find prints the PATHS and
          # one awk opens each with getline. The earlier `find -exec awk {} +`
          # handed awk the files as ARGUMENTS, and gawk treats an unopenable
          # argument as FATAL ("cannot open file ... No such file or
          # directory"): one cgroup or process vanishing between the glob
          # and the read aborted the whole batch and silently dropped every
          # entry after it (find exits 0 for that). On this box that is the
          # normal case, not the exception: with a short-lived process
          # dying during the scan the old /proc form returned 919 of 1,686
          # lines in one of four passes and missed a fresh process in 34 of
          # 40 passes. A truncated process map pauses nobody (fail closed)
          # but also cannot prove the never-PTY invariant for the missing
          # tail, and a truncated cgroup walk names the wrong top mover.
          # getline returns -1 on a failed open and the walk goes on.
          cgroup_io_walk() {
            # shellcheck disable=SC2016 # awk program text, never a shell expansion
            timeout "$CGROUP_WALK_TIMEOUT" find "$CGROUP_IO_SRC" -name io.stat -readable -print0 2>/dev/null |
              awk -v root="$CGROUP_IO_SRC" '
                BEGIN { RS = "\0" }
                {
                  path = $0
                  if (index(path, root "/") == 1) path = substr(path, length(root) + 2)
                  sub(/\/io\.stat$/, "", path)
                  cg = path
                  while ((getline line < $0) > 0) {
                    n = split(line, kv, " ")
                    for (i = 2; i <= n; i++) {
                      split(kv[i], p, "=")
                      if (p[1] == "rbytes" || p[1] == "wbytes") t[cg] += p[2]
                    }
                  }
                  close($0)
                }
                END { for (c in t) if (c != "" && c != "io.stat") print t[c], c }
              ' 2>/dev/null
          }

          # One /proc pass (2026-11-26): "<pid> <pgid> <tty_nr>" for every
          # live process. Fields are counted from the RIGHT of the line: a
          # comm may contain spaces and parentheses ("(mt76-tx",
          # "([celeryd:"), which breaks every left-anchored split.
          proc_pgid_tty_scan() {
            # shellcheck disable=SC2016 # awk program text, never a shell expansion
            timeout "$CGROUP_WALK_TIMEOUT" find "$PROC_ROOT"/[0-9]*/stat -maxdepth 0 -readable -print0 2>/dev/null |
              awk 'BEGIN { RS = "\0" } {
                f = $0
                if ((getline line < f) > 0) { n = split(line, fld, " "); print fld[1], fld[n - 47], fld[n - 45] }
                close(f)
              }' 2>/dev/null
          }

          # One thread-state pass (2026-11-26): "<pid> <D threads>" for every
          # process with at least one thread in uninterruptible (D) sleep.
          # The cgroup sample says WHICH CGROUP moves data; a login-session or
          # app scope also holds bystanders that never touch the disk (the
          # sshd-session monitor of a login, an agent waiting on its build).
          # On the first live day of the two-sample selection the guard froze
          # the sshd-session monitor of seven logins for an hour each while
          # the TTY-holding build tree beside it was, rightly, skipped.
          # Thread level on purpose: a worker in D under an S-state leader.
          proc_dstate_pass() {
            # shellcheck disable=SC2016 # awk program text, never a shell expansion
            timeout "$CGROUP_WALK_TIMEOUT" find "$PROC_ROOT"/[0-9]*/task/*/stat -maxdepth 0 -readable -print0 2>/dev/null |
              awk 'BEGIN { RS = "\0" }
                {
                  f = $0
                  path = f
                  sub(/\/task\/[0-9]+\/stat$/, "", path)
                  m = split(path, seg, "/")
                  if ((getline line < f) > 0) {
                    n = split(line, fld, " ")
                    if (fld[n - 49] == "D") d[seg[m]]++
                  }
                  close(f)
                }
                END { for (p in d) print p, d[p] }' 2>/dev/null
          }

          # Unit calls go ONE CALL PER UNIT (2026-11-26, systemd 262 verified
          # live): a single `systemctl stop A B C` that names ONE not-loaded
          # unit stops NOTHING and exits 5 (order-independent, --no-block
          # too), and the old `|| true` hid it. In the VM fixture (3 of 13
          # churn units exist) every churn stop was a silent no-op; in
          # production one retired unit name would have disarmed the whole
          # list. A dead name must cost only itself.
          stop_units() { # <unit>..., best effort, never fails
            local u
            for u in "$@"; do
              systemctl stop "$u" 2>/dev/null || true
            done
          }

          start_units() { # <unit>..., blocking start, best effort, never fails
            local u
            for u in "$@"; do
              systemctl start "$u" 2>/dev/null || true
            done
          }

          reset_failed_units() { # <unit>..., best effort, never fails
            local u
            for u in "$@"; do
              systemctl reset-failed "$u" 2>/dev/null || true
            done
          }

          # Start oneshot units WITHOUT waiting (2026-11-26): a blocking
          # `systemctl start` on a unit whose start job is still running
          # merges into that job and returns only when the oneshot finishes
          # (measured: 300 s in the VM fixture; a btrbk send runs for hours),
          # parking this script and its IO-PAUSE / calm-resume code until
          # TimeoutStartSec kills it.
          start_units_no_block() { # <unit>..., best effort, never fails
            local u
            for u in "$@"; do
              systemctl start --no-block "$u" 2>/dev/null || true
            done
          }

          # Largest-cgroup memory scan (2026-12-20 incident): print one line
          # per LEAF unit cgroup, "<total_bytes> <mem_bytes> <swap_bytes> <unit> <cgroup_path>",
          # where total = memory.current + memory.swap.current. Only leaf
          # units (basename *.service / *.scope) are candidates: slices and
          # the user manager (user@*.service) hold their children's charge
          # and must never be the target. Protected unit names (config) are
          # skipped. One find + one awk that opens each file by getline (the
          # reader shape rule of 2026-11-26: a failed open must not abort the
          # walk).
          cgroup_mem_scan() {
            [ -d "$CGROUP_MEM_SRC" ] || return 0
            # shellcheck disable=SC2016 # awk program text, never a shell expansion
            timeout "$CGROUP_WALK_TIMEOUT" find "$CGROUP_MEM_SRC" -name memory.current -readable -print0 2>/dev/null |
              awk -v root="$CGROUP_MEM_SRC" -v protected="$MEMORY_KILL_PROTECT_UNITS" '
                BEGIN {
                  RS = "\0"
                  n = split(protected, p, " ")
                  for (i = 1; i <= n; i++) if (p[i] != "") prot[p[i]] = 1
                }
                {
                  f = $0
                  path = f
                  if (index(path, root "/") == 1) path = substr(path, length(root) + 2)
                  sub(/\/memory\.current$/, "", path)
                  cg = path
                  m = split(cg, seg, "/")
                  unit = seg[m]
                  if (unit !~ /\.(service|scope)$/) { close(f); next }
                  if (unit in prot) { close(f); next }
                  if (unit ~ /^user@.*\.service$/) { close(f); next }
                  mem = 0
                  if ((getline line < f) > 0) mem = line + 0
                  close(f)
                  swap = 0
                  sf = f
                  sub(/\/memory\.current$/, "/memory.swap.current", sf)
                  if ((getline sline < sf) > 0) swap = sline + 0
                  close(sf)
                  if (mem + swap > 0) printf "%.0f %.0f %.0f %s %s\n", mem + swap, mem, swap, unit, cg
                }' 2>/dev/null || true
          }

          # Memory kill (2026-12-20 incident): SIGKILL the largest leaf unit
          # cgroup when a memory-zone trip fires, independent of the socket/
          # sacrifice lists (empty on evo-x2 since FastFlowLM left) and of
          # the 600 s socket cooldown. Its own minIntervalSeconds bounds the
          # cadence. A dry-run file seam records instead of signalling (VM
          # test); production calls systemctl kill against the unit. The unit
          # name, cgroup and byte counts are logged; argv is deliberately
          # never read (the journal must not become a secret sink).
          memory_kill_largest() {
            local scan top total mem swap unit cg last_kill last_attempt last_age_ref last_age gib
            scan=$(cgroup_mem_scan || true)
            [ -n "$scan" ] || return 0
            top=$(printf '%s\n' "$scan" | awk 'NR == 1 || $1 + 0 > best { best = $1 + 0; line = $0 } END { print line }')
            total=$(printf '%s\n' "$top" | awk '{print $1}')
            mem=$(printf '%s\n' "$top" | awk '{print $2}')
            swap=$(printf '%s\n' "$top" | awk '{print $3}')
            unit=$(printf '%s\n' "$top" | awk '{print $4}')
            cg=$(printf '%s\n' "$top" | awk '{print $5}')
            [ -n "$unit" ] || return 0
            [ "$total" -ge "$MEMORY_KILL_MIN_BYTES" ] 2>/dev/null || return 0
            last_kill=0
            if [ -f "$LAST_MEMORY_KILL_FILE" ]; then
              last_kill=$(awk 'NR == 1 { print $1 }' "$LAST_MEMORY_KILL_FILE" 2>/dev/null) || last_kill=0
            fi
            last_kill="''${last_kill:-0}"
            last_attempt=0
            if [ -f "$LAST_MEMORY_KILL_ATTEMPT_FILE" ]; then
              last_attempt=$(awk 'NR == 1 { print $1 }' "$LAST_MEMORY_KILL_ATTEMPT_FILE" 2>/dev/null) || last_attempt=0
            fi
            last_attempt="''${last_attempt:-0}"
            last_age_ref=$last_kill
            if [ "$last_attempt" -gt "$last_age_ref" ] 2>/dev/null; then
              last_age_ref=$last_attempt
            fi
            if [ "$last_age_ref" -gt 0 ] 2>/dev/null; then
              last_age=$((now - last_age_ref))
              if [ "$last_age" -lt "$MEMORY_KILL_MIN_INTERVAL_SECONDS" ]; then
                return 0
              fi
            fi
            gib=$(awk -v b="$total" 'BEGIN { printf "%.1f", b / 1073741824 }')
            if [ -n "$MEMORY_KILL_DRY_RUN_FILE" ]; then
              echo "$now $unit $total $cg" >> "$MEMORY_KILL_DRY_RUN_FILE"
              echo "MEMORY EMERGENCY memory kill DRY-RUN: would SIGKILL largest cgroup ''${unit} (''${gib} GiB memory+swap, mem=''${mem} B, swap=''${swap} B, cgroup ''${cg})" >&2
            else
              if systemctl kill --kill-who=all --signal=SIGKILL "$unit" 2>/dev/null; then
                echo "MEMORY EMERGENCY memory kill: SIGKILLed largest cgroup ''${unit} (''${gib} GiB memory+swap, mem=''${mem} B, swap=''${swap} B, cgroup ''${cg})" >&2
              else
                echo "MEMORY EMERGENCY memory kill FAILED: systemctl kill --kill-who=all --signal=SIGKILL ''${unit} (cgroup ''${cg}, ''${gib} GiB) returned non-zero" >&2
                echo "$now $unit" > "$LAST_MEMORY_KILL_ATTEMPT_FILE"
                return 0
              fi
            fi
            echo "$now $unit $total" > "$LAST_MEMORY_KILL_FILE.tmp" && mv "$LAST_MEMORY_KILL_FILE.tmp" "$LAST_MEMORY_KILL_FILE"
            memory_kills_total=$((memory_kills_total + 1))
            echo "$memory_kills_total" > "$MEMORY_KILLS_COUNT_FILE"
          }

          now=$(date +%s)
          CHURN_UNITS="${lib.concatStringsSep " " cfg.ioChurnUnits}"
          BACKUP_UNITS="${lib.concatStringsSep " " cfg.backupUnits}"
          BACKUP_STARVATION_SECONDS=${toString cfg.backupStarvationSeconds}
          BACKUP_CATCHUP_PROTECT_SECONDS=${toString cfg.backupCatchupProtectSeconds}
          VERBOSE_LOG_INTERVAL_SECONDS=${toString cfg.verboseLogIntervalSeconds}

          mem_available_kb=$(awk '/^MemAvailable:/ {print $2}' "$MEMINFO_SRC")
          mem_total_kb=$(awk '/^MemTotal:/ {print $2}' "$MEMINFO_SRC")
          mem_available_kb="''${mem_available_kb:-0}"
          mem_total_kb="''${mem_total_kb:-1}"

          avail_pct=$(awk -v a="$mem_available_kb" -v t="$mem_total_kb" 'BEGIN { printf "%.1f", a * 100.0 / t }')

          # Swap free percent from /proc/meminfo (last-resort reboot signal,
          # 2026-12-20 incident: SwapFree hit 0 while MemAvailable sat under
          # 5%). -1 when unknown or no swap is configured.
          swap_total_kb=$(awk '/^SwapTotal:/ {print $2}' "$MEMINFO_SRC" 2>/dev/null) || swap_total_kb=0
          swap_free_kb=$(awk '/^SwapFree:/ {print $2}' "$MEMINFO_SRC" 2>/dev/null) || swap_free_kb=0
          swap_total_kb="''${swap_total_kb:-0}"
          swap_free_kb="''${swap_free_kb:-0}"
          swap_free_pct=-1
          if [ "$swap_total_kb" -gt 0 ] 2>/dev/null; then
            swap_free_pct=$(awk -v f="$swap_free_kb" -v t="$swap_total_kb" 'BEGIN { printf "%.1f", f * 100.0 / t }')
          fi

          # zram fill: orig_data_size / disksize. -1 when zram is absent or
          # unreadable (treated as "not full" — the absolute threshold below
          # still catches zram-less emergencies).
          zram_pct=-1
          if [ -r "$ZRAM_MM_STAT_SRC" ] && [ -r "$ZRAM_DISKSIZE_SRC" ]; then
            zram_orig=$(awk '{print $1}' "$ZRAM_MM_STAT_SRC" 2>/dev/null) || zram_orig=0
            zram_disksize=$(cat "$ZRAM_DISKSIZE_SRC" 2>/dev/null) || zram_disksize=0
            zram_orig="''${zram_orig:-0}"
            zram_disksize="''${zram_disksize:-0}"
            if [ "$zram_disksize" -gt 0 ] 2>/dev/null; then
              zram_pct=$(awk -v o="$zram_orig" -v d="$zram_disksize" 'BEGIN { printf "%.1f", o * 100.0 / d }')
            fi
          fi

          # PSI memory stall (some avg10): the refault-thrash signal. During
          # the 05:49 freeze this was >50% while MemAvailable stayed >=10% —
          # the kernel was CPU-starved decompressing zram pages, not out of
          # pages. -1 when /proc/pressure/memory is unreadable.
          psi_some_avg10=-1
          if [ -r "$PSI_SRC" ]; then
            psi_some_avg10=$(awk '/^some avg10=/ { sub("avg10=","",$2); print $2; exit }' "$PSI_SRC" 2>/dev/null) || psi_some_avg10=-1
            psi_some_avg10="''${psi_some_avg10:--1}"
          fi

          # SUSTAINED memory stall (some avg60): the Zone 4 signal. avg10
          # flaps on legitimate bursts; a full minute with >=50% of tasks
          # stalled on memory is never healthy, whatever zram/MemAvailable
          # claim (2026-08-31: both looked healthy while the kernel died of
          # refault/writeback stalls against a saturated QLC NVMe).
          psi_some_avg60=-1
          if [ -r "$PSI_SRC" ]; then
            psi_some_avg60=$(awk '/^some/ { for (i = 1; i <= NF; i++) if ($i ~ /^avg60=/) { sub(/^avg60=/, "", $i); print $i; exit } }' "$PSI_SRC" 2>/dev/null) || psi_some_avg60=-1
            psi_some_avg60="''${psi_some_avg60:--1}"
          fi

          # SUSTAINED I/O stall (some avg60): the Zone 6 signal. Same logic
          # as Zone 4 but on the io axis — memory gauges stay healthy while
          # stacked full-disk readers livelock the scheduler (crash #3).
          io_psi_some_avg60=-1
          if [ -r "$IO_PSI_SRC" ]; then
            io_psi_some_avg60=$(awk '/^some/ { for (i = 1; i <= NF; i++) if ($i ~ /^avg60=/) { sub(/^avg60=/, "", $i); print $i; exit } }' "$IO_PSI_SRC" 2>/dev/null) || io_psi_some_avg60=-1
            io_psi_some_avg60="''${io_psi_some_avg60:--1}"
          fi

          tripped_total=0
          if [ -f "$COUNT_FILE" ]; then
            tripped_total=$(cat "$COUNT_FILE" 2>/dev/null) || tripped_total=0
          fi
          tripped_total="''${tripped_total:-0}"

          memory_kills_total=0
          if [ -f "$MEMORY_KILLS_COUNT_FILE" ]; then
            memory_kills_total=$(cat "$MEMORY_KILLS_COUNT_FILE" 2>/dev/null) || memory_kills_total=0
          fi
          memory_kills_total="''${memory_kills_total:-0}"

          # Per-zone trip counters + trip history. trips_last_hour is the
          # CHURN signal: trip -> restore -> an alert-driven consumer re-wakes
          # flm (21.6 GB cold load) -> re-trip is a different failure class
          # from a single bounded trip (live 2026-09-02: the re-wake loop
          # re-filled memory within ~40 min per cycle).
          ZONE_FILE="${stateDir}/zone-counts"
          HISTORY_FILE="${stateDir}/trip-history"
          zone1=0
          zone2=0
          zone3=0
          zone4=0
          zone5=0
          zone6=0
          if [ -f "$ZONE_FILE" ]; then
            read -r zone1 zone2 zone3 zone4 zone5 zone6 < "$ZONE_FILE" 2>/dev/null || true
          fi
          zone1="''${zone1:-0}"
          zone2="''${zone2:-0}"
          zone3="''${zone3:-0}"
          zone4="''${zone4:-0}"
          zone5="''${zone5:-0}"
          zone6="''${zone6:-0}"

          # Episodic-stall leaky bucket (Zone 5): CALIBRATED AGAINST THE REAL
          # 2026-08-31 boot -1 telemetry — node_psi_memory_some_avg60 never
          # exceeded 3.93% in the whole crashed boot (SigNoz, 5-min samples;
          # last readable sample 0.49% at 16:30, four minutes before the
          # freeze). The pressure was EPISODIC avg10 spiking (>50% episodes
          # with recovery gaps — gatus CRITICAL flapped for ~2 h), and the
          # terminal collapse was minutes-fast with collectors already dead.
          # A 60s-average trip can NEVER see this class. Instead: count
          # episode runs (avg10 >= psiSomeThresholdPercent) with decay on
          # clean runs — the leading indicator that WAS present from 14:56.
          EPISODES_FILE="${stateDir}/psi-episodes"
          psi_episodes=0
          if [ -f "$EPISODES_FILE" ]; then
            psi_episodes=$(cat "$EPISODES_FILE" 2>/dev/null) || psi_episodes=0
          fi
          psi_episodes="''${psi_episodes:-0}"
          if awk -v p="$psi_some_avg10" 'BEGIN { exit !(p >= ${toString cfg.psiSomeThresholdPercent}) }'; then
            psi_episodes=$((psi_episodes + 1))
          elif [ "$psi_episodes" -gt 0 ]; then
            psi_episodes=$((psi_episodes - 1))
          fi
          echo "$psi_episodes" > "$EPISODES_FILE"

          # Disk-busy corroboration for Zone 6 (the phantom-PSI filter):
          # per-disk io_ticks (ms, /proc/diskstats field 13) delta vs the
          # PREVIOUS guard run, as percent busy, MAX across real disks
          # (whole sd*/nvme devices only — no partitions/loop/zram).
          # D-state tasks on dead automounts saturate io PSI with IDLE disks
          # (2026-08-24 ln class) — without this gate the guard would
          # sacrifice flm on a phantom. -1 when unknown (first run, elapsed
          # 0, or diskstats unreadable): treated as CORROBORATED (fail-safe
          # toward protecting the kernel; the phantom state is persistent,
          # so every run after the first has a known value).
          TICKS_STATE="${stateDir}/io-ticks"
          TICKS_EPOCH="${stateDir}/io-ticks.epoch"
          TICKS_CUR="${stateDir}/io-ticks.cur"
          disk_busy_max=-1
          cur_ticks=""
          if [ -r "$DISKSTATS_SRC" ]; then
            cur_ticks=$(awk '$3 ~ /^(sd[a-z]+|nvme[0-9]+n[0-9]+)$/ { print $3, $13 }' "$DISKSTATS_SRC" 2>/dev/null) || cur_ticks=""
          fi
          if [ -n "$cur_ticks" ]; then
            printf '%s\n' "$cur_ticks" > "$TICKS_CUR"
            prev_epoch=0
            if [ -f "$TICKS_EPOCH" ]; then
              prev_epoch=$(cat "$TICKS_EPOCH" 2>/dev/null) || prev_epoch=0
            fi
            prev_epoch="''${prev_epoch:-0}"
            elapsed=$((now - prev_epoch))
            if [ "$prev_epoch" -gt 0 ] && [ "$elapsed" -gt 0 ] && [ -f "$TICKS_STATE" ]; then
              disk_busy_max=$(awk -v e="$elapsed" '
                BEGIN { m = -1 }
                NR == FNR { ticks[$1] = $2; next }
                ($1 in ticks) {
                  pct = ($2 - ticks[$1]) / (e * 10.0)
                  if (pct > 100) pct = 100
                  if (pct > m) m = pct
                }
                END { print (m == -1 ? -1 : sprintf("%.1f", m)) }
              ' "$TICKS_STATE" "$TICKS_CUR" 2>/dev/null) || disk_busy_max=-1
              disk_busy_max="''${disk_busy_max:--1}"
            fi
            {
              cat "$TICKS_CUR"
            } > "$TICKS_STATE.tmp" 2>/dev/null && mv "$TICKS_STATE.tmp" "$TICKS_STATE" || true
            echo "$now" > "$TICKS_EPOCH"
          fi

          # --- Trip decision ---
          # Zone 1 (absolute): MemAvailable below the hard floor — freeze is
          #   imminent regardless of zram state (2026-08-22 22:25: ~4-5%).
          # Zone 2 (combined): low MemAvailable AND zram nearly full — the
          #   shmem-unevictable trap forming (flm model pages cannot evict
          #   once swap is exhausted).
          # Zone 3 (thrash): PSI some avg10 high AND zram mostly full — the
          #   05:49 refault-freeze mode: MemAvailable can look healthy while
          #   the kernel dies of zram decompression CPU burn.
          # Zone 4 (sustained stall): PSI some avg60 high ALONE — the
          #   slow-burn variant. CALIBRATION WARNING (2026-08-31 data): the
          #   actual 16:34 freeze NEVER lifted avg60 above ~4% — Zone 4
          #   covers a hypothetical slow burn, NOT the observed fast-collapse
          #   class; Zone 5 below is the one calibrated against the incident.
          # Zone 5 (episodic stall): the leaky bucket of avg10 episodes
          #   overflowed — the REAL 2026-08-31 16:34 signature (episodes
          #   every few minutes for 2 h, avg60 damped to single digits,
          #   terminal collapse in minutes).
          # Zone 6 (sustained I/O stall): io-pressure some avg60 high AND
          #   real disk activity corroborates (per-disk io_ticks delta — the
          #   phantom-PSI filter). The crash #3 class: memory zones blind,
          #   scheduler livelock from stacked full-disk readers.
          trip=0
          zone=0
          reason=""
          if awk -v p="$avail_pct" 'BEGIN { exit !(p < ${toString cfg.absoluteMemAvailableThresholdPercent}) }'; then
            trip=1
            zone=1
            reason="MemAvailable=''${avail_pct}% below absolute floor"
          elif
            awk -v p="$avail_pct" 'BEGIN { exit !(p < ${toString cfg.memAvailableThresholdPercent}) }' &&
              awk -v z="$zram_pct" 'BEGIN { exit !(z >= ${toString cfg.zramFillThresholdPercent}) }'
          then
            trip=1
            zone=2
            reason="MemAvailable=''${avail_pct}% AND zram=''${zram_pct}% (shmem-unevictable trap: model pages cannot evict with full zram)"
          elif
            awk -v p="$psi_some_avg10" 'BEGIN { exit !(p >= ${toString cfg.psiSomeThresholdPercent}) }' &&
              awk -v z="$zram_pct" 'BEGIN { exit !(z >= ${toString cfg.zramPsiFillThresholdPercent}) }'
          then
            trip=1
            zone=3
            reason="PSI some avg10=''${psi_some_avg10}% AND zram=''${zram_pct}% (refault-thrash freeze mode — MemAvailable stays high while the kernel starves on zram decompression)"
          elif
            awk -v p="$psi_some_avg60" 'BEGIN { exit !(p >= ${toString cfg.psiSomeAvg60ThresholdPercent}) }'
          then
            trip=1
            zone=4
            reason="PSI some avg60=''${psi_some_avg60}% sustained stall with zram=''${zram_pct}% and MemAvailable=''${avail_pct}% (slow-burn refault/writeback stall — the zram-gated zones never fire)"
          elif [ "$psi_episodes" -ge ${toString cfg.psiEpisodeTripCount} ]; then
            trip=1
            zone=5
            reason="PSI episodic stall: ''${psi_episodes} leaky-bucket episodes of avg10 >= ${toString cfg.psiSomeThresholdPercent}% (avg10=''${psi_some_avg10}%, avg60=''${psi_some_avg60}% stayed LOW — the calibrated 2026-08-31 16:34 signature: episodic spikes for ~2 h, then minutes-fast collapse the averages never saw)"
          elif
            awk -v p="$io_psi_some_avg60" 'BEGIN { exit !(p >= ${toString cfg.ioPsiSomeAvg60ThresholdPercent}) }' &&
              {
                [ "$disk_busy_max" = "-1" ] ||
                  awk -v b="$disk_busy_max" 'BEGIN { exit !(b >= ${toString cfg.ioDiskBusyThresholdPercent}) }'
              }
          then
            trip=1
            zone=6
            reason="I/O PSI some avg60=''${io_psi_some_avg60}% sustained (max disk busy ''${disk_busy_max}%, MemAvailable=''${avail_pct}% — the crash #3 class: stacked full-disk readers livelocking the scheduler while memory looks healthy)"
          fi

          # Last-trip age, computed for BOTH branches (trip gating + socket
          # restore gating below).
          last_trip=0
          if [ -f "$LAST_TRIP_FILE" ]; then
            last_trip=$(cat "$LAST_TRIP_FILE" 2>/dev/null) || last_trip=0
          fi
          last_trip="''${last_trip:-0}"
          if [ "$last_trip" -gt 0 ]; then
            last_trip_age=$((now - last_trip))
          else
            last_trip_age=-1
          fi

          # Are any sacrifice sockets currently active? (restore candidate).
          # An empty socketUnits list means NOTHING is managed, hence nothing
          # is sacrificed — report restored (=1), never "emergency active".
          sacrifice_socket_active=0
          if [ -z "$SOCKET_UNITS" ]; then
            sacrifice_socket_active=1
          else
            for unit in $SOCKET_UNITS; do
              if systemctl is-active --quiet "$unit" 2>/dev/null; then
                sacrifice_socket_active=1
              fi
            done
          fi

          # Daily restore budget (default 3): every restore re-arms the flm
          # cold load, and 2026-09-02 measured the re-wake loop (trip ->
          # restore -> enricher/PMA reconnect -> 21.6 GB cold load -> re-trip
          # within ~40 min). Past the cap the socket STAYS DOWN and the
          # restore_capped metric tells the bridge to hand the restart to a
          # human. 0 disables the cap (unlimited self-healing).
          restored_total=0
          if [ -f "$RESTORED_COUNT_FILE" ]; then
            restored_total=$(cat "$RESTORED_COUNT_FILE" 2>/dev/null) || restored_total=0
          fi
          restored_total="''${restored_total:-0}"
          today=$(date +%Y%m%d)
          RESTORE_TODAY_FILE="${stateDir}/restores-''${today}"
          restores_today=0
          if [ -f "$RESTORE_TODAY_FILE" ]; then
            restores_today=$(cat "$RESTORE_TODAY_FILE" 2>/dev/null) || restores_today=0
          fi
          restores_today="''${restores_today:-0}"
          restores_today_plus=$((restores_today + 1))
          restore_capped=0
          if
            [ "$sacrifice_socket_active" = "0" ] &&
              [ -n "$SOCKET_UNITS" ] &&
              [ "$MAX_RESTORES_PER_DAY" -gt 0 ] &&
              [ "$restores_today" -ge "$MAX_RESTORES_PER_DAY" ]
          then
            restore_capped=1
          fi

          # Backup catch-up slot state (2026-09-28): a starved backup set may
          # be granted a bounded, protected run window — see the grant block
          # in the metrics section. Computed here so the trip branch below
          # can keep protected backup units running through its stops.
          is_backup_unit() {
            case " $BACKUP_UNITS " in
              *" $1 "*) return 0 ;;
            esac
            return 1
          }
          backup_catchup_epoch=0
          if [ -f "$BACKUP_CATCHUP_EPOCH_FILE" ]; then
            backup_catchup_epoch=$(cat "$BACKUP_CATCHUP_EPOCH_FILE" 2>/dev/null) || backup_catchup_epoch=0
          fi
          backup_catchup_epoch="''${backup_catchup_epoch:-0}"
          backup_catchup_age=-1
          backup_catchup_active=0
          if [ "$backup_catchup_epoch" -gt 0 ]; then
            backup_catchup_age=$((now - backup_catchup_epoch))
            if [ "$backup_catchup_age" -lt "$BACKUP_CATCHUP_PROTECT_SECONDS" ]; then
              backup_catchup_active=1
            fi
          fi
          backup_catchup_total=0
          if [ -f "$BACKUP_CATCHUP_COUNT_FILE" ]; then
            backup_catchup_total=$(cat "$BACKUP_CATCHUP_COUNT_FILE" 2>/dev/null) || backup_catchup_total=0
          fi
          backup_catchup_total="''${backup_catchup_total:-0}"

          # Verbose-branch log gate (2026-09-28): the cooldown-active and
          # restore-capped branches logged on EVERY 30 s run — live
          # 2026-09-27 22:58-23:00 the restore-capped line fired every 30 s
          # for hours. State transitions deserve a line; steady state gets a
          # heartbeat at most once per verboseLogIntervalSeconds.
          should_log_verbose() {
            vl_epoch=0
            if [ -f "$1" ]; then
              vl_epoch=$(cat "$1" 2>/dev/null) || vl_epoch=0
            fi
            vl_epoch="''${vl_epoch:-0}"
            if [ "$vl_epoch" -gt 0 ] && [ $((now - vl_epoch)) -lt "$VERBOSE_LOG_INTERVAL_SECONDS" ]; then
              return 1
            fi
            echo "$now" > "$1" 2>/dev/null || true
            return 0
          }

          # Churn-list drift check (2026-10-01, plan P2 #10): ioChurnUnits
          # is baked at BUILD time — a renamed/stray unit turns every guard
          # churn-stop into a silent no-op (the 2026-08-31..09-29
          # btrfs-scrub-- phantom-stop class: 432 trips, the scrubs never
          # stopped, 5.9 TB read). Probed EVERY run (a failed `systemctl
          # cat` is the existence test — template instances resolve through
          # their template); the WARN line is heartbeat-throttled so a
          # standing drift does not flood the journal. Sits BELOW
          # should_log_verbose's definition — bash needs functions defined
          # before their call sites.
          churn_drift=""
          if [ -n "$CHURN_UNITS" ]; then
            # deliberate word splitting over the baked unit list
            # shellcheck disable=SC2086
            for cu in $CHURN_UNITS; do
              systemctl cat "$cu" >/dev/null 2>&1 || churn_drift="$churn_drift $cu"
            done
          fi
          if [ -n "$churn_drift" ] && should_log_verbose "$DRIFT_LOG_EPOCH_FILE"; then
            echo "GUARD CHURN-LIST DRIFT: ioChurnUnits entries that do not exist on the running system, their own stop is skipped (one call per unit since 2026-11-26; before that a single missing name made the combined stop a silent NO-OP for the WHOLE list):''${churn_drift}. The baked list has drifted from the system (rename, rename-away, or a stray attrname): fix the ioChurnUnits declaration or the unit names. (Distinct prefix on purpose: emergency-action greps must not match a standing drift warning.)" >&2
          fi

          # DESIGN — Zone-6 action split (plan 2026-10-28 SUPERB §M2/F6,
          # PENDING §7.1 owner ratification — NOT ACTIVE, this is design
          # prose only): IO-class trips (zone 6) must NOT reach the socket
          # stop below. Memory gauges are healthy in the crash-#3 class
          # (tonight: MemAvailable 34-57% across six Z6 trips) and the
          # socket+sacrifice stop is the wrong tool, 4× proven (#24, #25,
          # 2026-10-27 ×2 — it killed the LLM stack while headless build
          # batteries kept writing 19-52 GB per cooldown window).
          # Ratified shape: zones 1-5 keep this exact path unchanged;
          # zone 6 instead SIGSTOPs headless driver trees (config-owned
          # cgroup scope + HARD never-PTY invariant: a process group is
          # only pausable when NO member holds a controlling TTY — the
          # 2026-10-07 SIGSTOP-license revocation honored by construction,
          # not prose), writes a pause-state file (epoch + pgids), and
          # calm-resumes via SIGCONT in the 30 s loop at io PSI avg60 <
          # restoreIoSomeAvg60ThresholdPercent sustained ~10 min, with a
          # maxPausedSeconds safety auto-resume so no tree stays frozen
          # forever. Own cooldown knob (ioActionCooldownSeconds, default
          # 150 s vs the memory 600 s) because IO storms re-trip at
          # cooldown pace. The per-trip forensics + io.stat attribution
          # machinery already fires and feeds tree selection. Full design
          # + VM-test contract: plan file §10, execution log.
          # Zone class for the action split (2026-10-28 §7.1a): zone 6 is
          # IO-class — with ioPause enabled it NEVER touches sockets or
          # sacrifice units (memory is healthy in the crash-#3 class);
          # zones 1-5 keep the legacy memory action byte-identical.
          zone_is_io=0
          [ "$zone" = "6" ] && zone_is_io=1
          io_split_active=0
          [ "$zone_is_io" = "1" ] && [ "$IO_PAUSE_ENABLE" = "true" ] && io_split_active=1
          cooldown_bar=${toString cfg.actionCooldownSeconds}
          [ "$zone_is_io" = "1" ] && cooldown_bar=$IO_ACTION_COOLDOWN_SECONDS
          if [ "$trip" = "1" ]; then
            # Kill the ACTIVATION PATH FIRST, outside the cooldown: stopping
            # only the backend left the socket accepting, and every trip's
            # own gatus alerts re-woke flm via the PapDashboard insight
            # enricher — a 21.6 GB cold load into a zram-full machine
            # (2026-08-22 05:49 feedback loop). Socket stop is idempotent.
            # IO-class trips (action split) are EXEMPT: their drivers are
            # headless build trees, not the LLM — the socket stop here was
            # the 4x-proven wrong tool (freezes #24, #25, 2026-10-27 x2).
            if [ "$io_split_active" = "0" ] && [ -n "$SOCKET_UNITS" ]; then
              # shellcheck disable=SC2086 # deliberate field split: unit list
              stop_units $SOCKET_UNITS
            fi

            # Memory kill (2026-12-20 incident): a memory-class trip must
            # act on the hog itself, not only on the socket/sacrifice lists
            # (both empty on evo-x2 since FastFlowLM left). Runs outside the
            # socket cooldown: the 600 s bar guards cold-load restores, not
            # freeing a floor-breaching cgroup; its own minIntervalSeconds
            # bounds the kill cadence instead. Zone-6 IO trips never reach it
            # (io_split_active=1 there).
            if [ "$io_split_active" = "0" ] && [ "$MEMORY_KILL_ENABLE" = "true" ]; then
              memory_kill_largest
            fi

            if [ "$last_trip" -gt 0 ] && [ "$last_trip_age" -lt "$cooldown_bar" ]; then
              if should_log_verbose "$COOLDOWN_LOG_EPOCH_FILE"; then
                # Guard-vs-operator attribution (2026-10-01, plan P2 #10):
                # disclose WHICH zone tripped and how much cooldown remains,
                # so a journal reader can tell the guard's persistent-pressure
                # heartbeat from a fresh operator-visible action.
                last_zone=$(awk 'END { print (NF >= 2 ? $2 : "unknown") }' "$HISTORY_FILE" 2>/dev/null)
                echo "MEMORY EMERGENCY still active (''${reason}) but action cooldown active (''${last_trip_age}s < ''${cooldown_bar}s, $(( cooldown_bar - last_trip_age ))s remaining; last trip zone=''${last_zone:-unknown}) — persistent pressure, NOT a new action: the trip already acted, this line is the guard's heartbeat"
              fi
            else
              run_memory_action=1
              run_churn_stop=1
              # Truthful action wording (2026-11-26): evo-x2 configures NO
              # socket and NO sacrifice unit, yet every memory trip there
              # logged "sockets + sacrifice units stopped" and "the socket
              # stays down". The journal must say what the trip really did.
              # The "MEMORY EMERGENCY action taken" prefix is a contract
              # (deploy.sh trip-recency gate, crash-triage census): unchanged.
              memory_action_desc="sockets + sacrifice units stopped"
              manages_sacrifice=1
              [ -n "$SACRIFICE_UNITS$SOCKET_UNITS" ] || manages_sacrifice=0
              if [ "$manages_sacrifice" = "0" ]; then
                if [ "$MEMORY_KILL_ENABLE" = "true" ]; then
                  memory_action_desc="I/O churn units + largest-cgroup memory kill (no socket or sacrifice unit is configured)"
                else
                  memory_action_desc="I/O churn units only (no socket or sacrifice unit is configured: observe-only mode)"
                fi
              fi
              if [ "$io_split_active" = "1" ]; then
                run_memory_action=0
                run_churn_stop=0
                # IO escalation ladder: driver trees already paused but the
                # storm persists (>=3 zone-6 history entries since the pause
                # epoch) => the writer is OUTSIDE the pausable set; escalate
                # to the churn-unit stop (unit stops — STILL never the socket).
                pause_epoch_now=0
                [ -f "$PAUSE_FILE" ] && pause_epoch_now=$(awk 'NR == 1 { print $1 }' "$PAUSE_FILE" 2>/dev/null)
                if [ "$pause_epoch_now" -gt 0 ] 2>/dev/null; then
                  io_trips_in_pause=$(awk -v c="$pause_epoch_now" '$1 >= c && $2 == 6' "$HISTORY_FILE" 2>/dev/null | wc -l)
                  if [ "$io_trips_in_pause" -ge 3 ]; then
                    run_churn_stop=1
                    echo "MEMORY EMERGENCY io escalation: ''${io_trips_in_pause} zone-6 trips with driver trees already paused — the writer is outside the pausable set, stopping churn units (sockets stay SERVING)" >&2
                  fi
                fi
              fi
              if [ "$run_memory_action" = "1" ]; then
                if [ "$manages_sacrifice" = "1" ]; then
                  echo "MEMORY EMERGENCY: ''${reason} — stopping sockets + ''${SACRIFICE_UNITS} to prevent kernel freeze (2026-08-22 incident class). The socket stays down until memory recovers; flm cold-loads once on restore." >&2
                elif [ "$MEMORY_KILL_ENABLE" = "true" ]; then
                  echo "MEMORY EMERGENCY: ''${reason} — stopping the I/O churn units and attempting the largest-cgroup memory kill to relieve pressure (no socket or sacrifice unit is configured; 2026-12-20 incident class)." >&2
                else
                  echo "MEMORY EMERGENCY: ''${reason} — stopping the I/O churn units to relieve pressure (no socket or sacrifice unit is configured: observe-only mode; 2026-08-22 incident class)." >&2
                fi
                # shellcheck disable=SC2086 # deliberate field split: unit list
                stop_units $SACRIFICE_UNITS
              fi
              # Zone 6's real mitigation: stop the resumable churn sources
              # (btrbk sends, balance, scrub). The post-storm drain path
              # below RE-ARMS them once sustained io PSI falls back under
              # the trip threshold — without that re-arm a mid-receive stop
              # cost the nightly pool send a full +24h (the timers had
              # already fired; the freshness threshold is 3 days, so a
              # second storm in the window would FAIL the backup check).
              # Stopping an inactive unit is a no-op. Memory actions always
              # run this block; IO-class actions only on escalation.
              if [ "$run_churn_stop" = "1" ] && [ -n "$CHURN_UNITS" ]; then
                # Record WHICH units were actually ACTIVE before the stop
                # (post-trip forensics must be a prom read, not a journal
                # dig — 2026-09-15) so the churn-stopped state file lists
                # only real stops, never no-ops. The file's first line is
                # the trip epoch; the drain-clear below removes it once
                # sustained io PSI falls back under the trip threshold.
                # Backup-class units inside an ACTIVE catch-up slot are
                # KEPT RUNNING through the stop (2026-09-28): a starved
                # backup set that finally got its protected window must
                # not lose it to the very next trip action. Every REAL
                # backup stop (re)starts the starvation clock — the
                # dedicated epoch survives churn-file rewrites that would
                # otherwise drop inactive units from the list.
                churn_stopped_now=""
                churn_stop_list=""
                for cu in $CHURN_UNITS; do
                  if [ "$backup_catchup_active" = "1" ] && is_backup_unit "$cu"; then
                    echo "MEMORY EMERGENCY backup catch-up slot active (''${backup_catchup_age}s < ''${BACKUP_CATCHUP_PROTECT_SECONDS}s) — keeping ''${cu} running through this trip action" >&2
                    continue
                  fi
                  churn_stop_list="$churn_stop_list $cu"
                  # is-active --quiet exits NON-ZERO for a Type=oneshot unit
                  # whose ExecStart is still running (state "activating") —
                  # btrbk sends are exactly that, so a mid-send kill recorded
                  # NOTHING: no churn-stopped file, no re-arm, no starvation
                  # clock, no catch-up slots, counter 0 forever (2026-10-11
                  # trip #2663 killed the forgejo seed mid-receive and the
                  # guard's backup machinery never noticed). Ask for the
                  # state and treat every running-ish state as live.
                  cu_state="$(systemctl show -p ActiveState --value "$cu" 2>/dev/null || true)"
                  case "$cu_state" in
                    active | activating | reloading)
                      churn_stopped_now="$churn_stopped_now $cu"
                      if is_backup_unit "$cu"; then
                        echo "$now" > "$BACKUP_STOPPED_EPOCH_FILE"
                      fi
                      ;;
                  esac
                done
                if [ -n "$churn_stopped_now" ]; then
                  {
                    echo "$now"
                    # deliberate word splitting over the captured units
                    # shellcheck disable=SC2086
                    for cu in $churn_stopped_now; do
                      echo "$cu"
                    done
                  } > "$CHURN_STOPPED_FILE.tmp"
                  mv "$CHURN_STOPPED_FILE.tmp" "$CHURN_STOPPED_FILE"
                fi
                # deliberate word splitting over the unit list
                # shellcheck disable=SC2086
                if [ -n "$churn_stop_list" ]; then
                  # shellcheck disable=SC2086
                  stop_units $churn_stop_list
                fi
              fi
              # Attribution capture at trap time (2026-09-14): the trip says
              # "I/O stalled", not WHO stalled it. The forensics bundle
              # (cgroup io.stat + top offenders + D-state stacks) is the
              # evidence gate for every "X is the driver" claim. Transient
              # unit so the capture survives this oneshot's exit; best-effort
              # — a failed capture must never fail the trip itself.
              systemd-run --collect "${lib.getExe ioPsiForensics}" "zone''${zone}-trip" 2>/dev/null || true
              echo "$now" > "$LAST_TRIP_FILE"
              tripped_total=$((tripped_total + 1))
              echo "$tripped_total" > "$COUNT_FILE"
              # Persist-before-log (freeze-13 finding 11, 2026-10-14): the
              # writes above are page-cache only — the freeze-13 power cut
              # 12 s after a trip landed BEFORE the kernel flushed, and
              # boot-0's first trip REUSED the dead trip's number (#1812
              # twice). fsync the trip identity BEFORE the "action taken"
              # journal line: the line then implies the counter survived
              # the cut. Zone/history state is fsynced after its writes
              # below.
              # fsync ONLY these files (2026-11-26, measured): until then
              # this was `sync -f` (syncfs, strace-verified), a flush of the
              # WHOLE root filesystem issued from the guard's own cgroup,
              # four to five times per trip. The guard writes a few KB of
              # state per trip; 9 days of journal show every accounted run
              # was a trip run and wrote a median 29.7 MB (p90 53 MB, max
              # 543 MB, 86.7 GB in all), with wall p50 1.2 s, p90 8.1 s,
              # max 268 s against 0.64 s CPU. An IO storm is the worst
              # moment to force a filesystem flush, and the pause selection
              # below waited behind it. `sync FILE` is fsync(fd), 5 ms on
              # the live box; a file written in place needs nothing else to
              # be durable.
              sync "$LAST_TRIP_FILE" "$COUNT_FILE" 2>/dev/null || true
              case "$zone" in
                1) zone1=$((zone1 + 1)) ;;
                2) zone2=$((zone2 + 1)) ;;
                3) zone3=$((zone3 + 1)) ;;
                4) zone4=$((zone4 + 1)) ;;
                5) zone5=$((zone5 + 1)) ;;
                6) zone6=$((zone6 + 1)) ;;
              esac
              echo "$zone1 $zone2 $zone3 $zone4 $zone5 $zone6" > "$ZONE_FILE"
              # Zone rides with the timestamp (2026-10-01): per-zone
              # trips_last_hour attribution. Lines written before this
              # change carry only $1 — they count in the aggregate, never
              # per-zone (the per-zone awk requires a valid $2).
              echo "$now $zone" >> "$HISTORY_FILE"
              sync "$ZONE_FILE" "$HISTORY_FILE" 2>/dev/null || true
              # Trip-time I/O attribution (2026-09-28; rewritten 2026-11-26):
              # TWO cgroup samples $CGROUP_SAMPLE_SECONDS apart, taken at the
              # trip action only (zero steady-state cost). Their delta is what
              # is moving data RIGHT NOW: the only basis for a pause, and the
              # IO-TOP line that names the movers whether or not any of them
              # is pausable. The delta against the PREVIOUS action's snapshot
              # (kept for the legacy "top io since last trip" wording) can be
              # hours old on the first trip of a storm, so it ranks nobody.
              # What the 2026-09-28 walk got wrong (13,311 zone-6 trips, 0
              # pauses, every one logged "NO eligible headless tree"): it kept
              # the /io.stat suffix on each path, ranked by lifetime bytes,
              # and forked one awk per cgroup.
              attribution=""
              io_movers=""
              io_top=""
              io_sample_status="unavailable"
              # find exits 1 when a cgroup vanishes mid-walk (transient units
              # and sessions end constantly on this box): the walk still
              # completed. Same acceptance rule as the process scan below:
              # rc <= 1 is a completed walk, only a timeout or a usage error
              # leaves the evidence missing (the emptiness check follows).
              if [ -d "$CGROUP_IO_SRC" ]; then
                cg_a=$(cgroup_io_walk) && cg_a_rc=0 || cg_a_rc=$?
                # The sample window is filled with stall sampling (it used to
                # be a plain sleep, so the window is never shorter than
                # before): one thread-state pass about every 0.2 s. A process
                # counts as I/O-stalled when a thread was in D state in at
                # least a quarter of the passes.
                declare -A d_hits=()
                d_passes=0
                d_deadline=$(( $(date +%s%N) / 1000000 + CGROUP_SAMPLE_SECONDS * 1000 ))
                while :; do
                  while read -r d_pid d_hits_n; do
                    [ -n "''${d_pid:-}" ] || continue
                    d_hits["$d_pid"]=$(( ''${d_hits[$d_pid]:-0} + d_hits_n ))
                  done <<< "$(proc_dstate_pass)"
                  d_passes=$((d_passes + 1))
                  [ "$(( $(date +%s%N) / 1000000 ))" -lt "$d_deadline" ] || break
                  sleep 0.2
                done
                d_bar=$(( (d_passes + 3) / 4 ))
                cg_b=$(cgroup_io_walk) && cg_b_rc=0 || cg_b_rc=$?
                [ "$cg_a_rc" -le 1 ] || cg_a_rc=2
                [ "$cg_b_rc" -le 1 ] || cg_b_rc=2
                if [ "$cg_a_rc" -eq 0 ] && [ "$cg_b_rc" -eq 0 ] && [ -n "$cg_b" ] &&
                  printf '%s\n' "$cg_a" > "''${CGROUP_IO_SNAPSHOT}.a" 2>/dev/null &&
                  printf '%s\n' "$cg_b" > "''${CGROUP_IO_SNAPSHOT}.b" 2>/dev/null; then
                  io_sample_status="ok"
                  io_movers=$(
                    awk '
                      FILENAME == ARGV[1] { a[$2] = $1; next }
                      ($2 in a) { d = $1 - a[$2]; if (d > 0) print d, $2 }
                    ' "''${CGROUP_IO_SNAPSHOT}.a" "''${CGROUP_IO_SNAPSHOT}.b" 2>/dev/null | sort -rn || true
                  )
                fi
                if [ -s "$CGROUP_IO_SNAPSHOT" ] && [ -f "''${CGROUP_IO_SNAPSHOT}.b" ]; then
                  attribution=$(
                    awk '
                      FILENAME == ARGV[1] { sub(/\/io\.stat$/, "", $2); prev[$2] = $1; next }
                      ($2 in prev) { d = $1 - prev[$2]; if (d > 0) print d, $2 }
                    ' "$CGROUP_IO_SNAPSHOT" "''${CGROUP_IO_SNAPSHOT}.b" 2>/dev/null |
                      sort -rn | head -3 |
                      awk '{ mb = int($1 / 1048576); if (mb < 1) mb = 1; printf "%s%s +%dMB", (NR > 1 ? ", " : ""), $2, mb }' || true
                  )
                fi
                # and its 1 is accepted above; later code keys on 0 (ok).
                if [ "$cg_b_rc" -eq 0 ]; then
                  printf '%s\n' "$cg_b" > "''${CGROUP_IO_SNAPSHOT}.tmp" 2>/dev/null &&
                    mv "''${CGROUP_IO_SNAPSHOT}.tmp" "$CGROUP_IO_SNAPSHOT" || true
                fi
              fi
              # Zone-6 pause action (2026-10-28 §7.1a; selection rewritten
              # 2026-11-26): SIGSTOP the headless driver trees the trip sample
              # just named, NEVER the sockets/sacrifice. A cgroup is a driver
              # when, in the trip sample, it moved at least minDriverRateMB AND
              # at least minDriverTopSharePercent of the largest mover, its
              # path contains a cgroupPatterns entry, and it is not a *.slice
              # (a slice aggregates its children; the leaf names the culprit).
              # HARD never-PTY invariant (the 2026-10-07 SIGSTOP-license
              # revocation, honored by construction): a process group is
              # pausable only when NO member holds a controlling terminal:
              # one /proc pass builds the tty-owning pgid set and any overlap
              # is skipped with a log line. That pass returning nothing means
              # the invariant cannot be proven: NOBODY is paused (fail closed;
              # the 2026-10-28 loop failed open on an empty scan).
              pause_count=0
              new_paused=""
              new_paused_lines=""
              new_paused_desc=""
              tty_skipped=0
              cand_list=""
              proc_scan_status="unavailable"
              declare -A pgid_of=() tty_pgid=()
              if [ "$io_split_active" = "1" ]; then
                if [ "$io_sample_status" != "ok" ]; then
                  io_top="walk unavailable"
                  echo "MEMORY EMERGENCY IO-TOP (trip #''${tripped_total}, zone 6): cgroup walk unavailable (empty result or ''${CGROUP_WALK_TIMEOUT}s timeout): nobody is paused on missing evidence" >&2
                elif [ -z "$io_movers" ]; then
                  io_top="none: no cgroup moved data in the ''${CGROUP_SAMPLE_SECONDS}s sample"
                  echo "MEMORY EMERGENCY IO-TOP (trip #''${tripped_total}, zone 6): ''${io_top}. Pressure without a writer is device-level wedging (btrfs metadata, fsync storm), which no pause sheds" >&2
                else
                  io_top=$(
                    printf '%s\n' "$io_movers" | head -6 |
                      awk -v pats="$IO_PAUSE_PATTERNS" -v s="$CGROUP_SAMPLE_SECONDS" '
                        BEGIN {
                          n = split(pats, P, " ")
                          if (s < 1) s = 1
                        }
                        {
                          tag = "no pattern"
                          for (i = 1; i <= n; i++) if (index($2, P[i]) > 0) tag = "pattern"
                          if ($2 ~ /\.slice$/) tag = "slice"
                          printf "%s%s @%.0fMB/s [%s]", (NR > 1 ? ", " : ""), $2, ($1 / 1048576) / s, tag
                        }' || true
                  )
                  echo "MEMORY EMERGENCY IO-TOP (trip #''${tripped_total}, zone 6, ''${CGROUP_SAMPLE_SECONDS}s sample): ''${io_top}" >&2
                fi
                if [ "$io_sample_status" = "ok" ] && [ -n "$io_movers" ]; then
                  top_delta=$(printf '%s\n' "$io_movers" | head -1 | cut -d' ' -f1 || true)
                  cand_list=$(
                    printf '%s\n' "$io_movers" |
                      awk -v pats="$IO_PAUSE_PATTERNS" -v floor_bytes="$((IO_PAUSE_MIN_RATE_MB * 1048576 * CGROUP_SAMPLE_SECONDS))" -v top="$top_delta" -v share="$IO_PAUSE_MIN_SHARE_PCT" '
                        BEGIN {
                          n = split(pats, P, " ")
                          bar = floor_bytes
                          rel = top * share / 100
                          if (rel > bar) bar = rel
                        }
                        $1 < bar { next }
                        $2 ~ /\.slice$/ { next }
                        {
                          for (i = 1; i <= n; i++)
                            if (index($2, P[i]) > 0) { print; next }
                        }' || true
                  )
                fi
                proc_map=$(proc_pgid_tty_scan) && proc_scan_rc=0 || proc_scan_rc=$?
                # find exits 1 when a pid listed by the glob vanishes before
                # its stat file is read (constant on a box with 1,400 pids):
                # the scan still completed. Only a timeout, a usage error or
                # an empty map (pid 1 missing) leaves the invariant unproven.
                if [ "$proc_scan_rc" -le 1 ] && [ -n "$proc_map" ]; then
                  proc_scan_status="ok"
                  while read -r p_pid p_pgrp p_tty; do
                    [ -n "''${p_pgrp:-}" ] || continue
                    pgid_of["$p_pid"]="$p_pgrp"
                    [ "$p_tty" = "0" ] || tty_pgid["$p_pgrp"]=1
                  done <<< "$proc_map"
                fi
                my_pgid="''${pgid_of[$$]:-}"
                seen_pgids=" "
                # Selection bookkeeping for the no-match line: WHY nothing
                # was signalled must be readable without a re-run (2026-11-26:
                # a fixture race wrote an empty cgroup.procs and the line
                # could only say "no live headless process").
                cand_pids_seen=0
                cand_pids_unresolved=0
                cand_pgids=0
                cand_cgs_unreadable=0
              # Per-group stall evidence (2026-11-26): the cgroup sample
              # says WHICH CGROUP moves data. Whether that is evidence
              # against ONE process group depends on what the cgroup is. A
              # service holding ONE group is one tree (a model loading):
              # the cgroup's I/O is its evidence. A cgroup holding SEVERAL
              # groups is a bag of trees (a service such as nix-daemon: one
              # listener, one worker per connection and every build), and
              # so is every *.scope (a login session or app scope is a
              # container by construction, whatever it holds right now): a
              # group in it is pausable only when ITSELF was I/O-stalled in
              # the trip window. On the first live day of
              # the two-sample selection the guard froze the sshd-session
              # monitor of seven logins and twice the nix-daemon listener
              # (every nix build on the box hung for an hour) on the I/O of
              # the tree beside them.
              declare -A pg_dhits=()
              unstalled_skipped=0
              cap_reached=0
                if [ "$proc_scan_status" = "ok" ]; then
                  while IFS= read -r cand; do
                    [ -n "$cand" ] || continue
                    [ "$pause_count" -lt "$IO_PAUSE_MAX_GROUPS" ] || break
                    cand_cg="''${cand#* }"
                    procs_f="$CGROUP_IO_SRC/$cand_cg/cgroup.procs"
                    if [ ! -r "$procs_f" ]; then
                      cand_cgs_unreadable=$((cand_cgs_unreadable + 1))
                      continue
                    fi
                    stalled_pgs=" "
                    cand_groups=" "
                    cand_group_count=0
                    while IFS= read -r spid; do
                      case "$spid" in
                        *[!0-9]*) continue ;;
                      esac
                      spg="''${pgid_of[$spid]:-}"
                      [ -n "$spg" ] || continue
                      case " $cand_groups " in
                        *" $spg "*) ;;
                        *)
                          cand_groups="$cand_groups$spg "
                          cand_group_count=$((cand_group_count + 1))
                          ;;
                      esac
                      [ "''${d_hits[$spid]:-0}" -le "''${pg_dhits[$spg]:-0}" ] || pg_dhits["$spg"]="''${d_hits[$spid]}"
                      if [ "''${d_hits[$spid]:-0}" -ge "$d_bar" ]; then
                        case " $stalled_pgs " in
                          *" $spg "*) ;;
                          *) stalled_pgs="$stalled_pgs$spg " ;;
                        esac
                      fi
                    done < "$procs_f"
                    # One group in a service: the cgroup's I/O is its
                    # evidence. Several groups, or any *.scope: each group
                    # needs its own stall evidence.
                    needs_stall=0
                    case "$cand_cg" in *.scope) needs_stall=1 ;; esac
                    [ "$cand_group_count" -le 1 ] || needs_stall=1
                    while IFS= read -r cpid; do
                      case "$cpid" in
                        *[!0-9]*) continue ;;
                      esac
                      cand_pids_seen=$((cand_pids_seen + 1))
                      # The cap counts process GROUPS (2026-11-26): it was
                      # checked once per cgroup, and one trip SIGSTOPped 10
                      # groups, 9 of them in nix-daemon.service.
                      if [ "$pause_count" -ge "$IO_PAUSE_MAX_GROUPS" ]; then
                        cap_reached=1
                        break
                      fi
                      cpgid="''${pgid_of[$cpid]:-}"
                      if [ -z "$cpgid" ]; then
                        cand_pids_unresolved=$((cand_pids_unresolved + 1))
                        continue
                      fi
                      case " $seen_pgids " in
                        *" $cpgid "*) continue ;;
                        *) seen_pgids="$seen_pgids$cpgid " ;;
                      esac
                      cand_pgids=$((cand_pgids + 1))
                      if [ "$cpgid" -le 1 ] || [ "$cpgid" = "$my_pgid" ]; then
                        continue
                      fi
                      if [ -n "''${tty_pgid[$cpgid]:-}" ]; then
                        tty_skipped=$((tty_skipped + 1))
                        echo "IO-PAUSE skip: pgid ''${cpgid} in ''${cand_cg} holds a controlling TTY — owner-interactive work is never pausable" >&2
                        continue
                      fi
                      if [ "$needs_stall" = "1" ]; then
                        case " $stalled_pgs " in
                          *" $cpgid "*) ;;
                          *)
                            unstalled_skipped=$((unstalled_skipped + 1))
                            echo "IO-PAUSE skip: pgid ''${cpgid} in ''${cand_cg} was not I/O-stalled in the trip sample (''${pg_dhits[$cpgid]:-0} of ''${d_passes} passes with a thread in D state): beside other process groups only a group that is itself I/O-stalled is pausable (''${cand_group_count} groups in this cgroup)" >&2
                            continue
                            ;;
                        esac
                      fi
                      if kill -STOP -"$cpgid" 2>/dev/null; then
                        pause_count=$((pause_count + 1))
                        new_paused="$new_paused $cpgid"
                        new_paused_lines="''${new_paused_lines}$cpgid $cand_cg"$'\n'
                        new_paused_desc="$new_paused_desc $cand_cg(pgid ''${cpgid}, D ''${pg_dhits[$cpgid]:-0}/''${d_passes})"
                      fi
                    done <"$procs_f"
                  done <<< "$cand_list"
                fi
                if [ "$io_sample_status" != "ok" ]; then
                  io_nomatch_reason=" (cgroup walk unavailable, nobody is paused on missing evidence)"
                elif [ -z "$io_movers" ]; then
                  io_nomatch_reason=" (no cgroup moved data in the trip sample: device-level wedging, not a process)"
                elif [ -z "$cand_list" ]; then
                  pattern_movers=$(printf '%s\n' "$io_movers" |
                    awk -v pats="$IO_PAUSE_PATTERNS" '
                      BEGIN { n = split(pats, P, " ") }
                      {
                        for (i = 1; i <= n; i++)
                          if (index($2, P[i]) > 0 && $2 !~ /\.slice$/) { c++; next }
                      }
                      END { print c + 0 }' || true)
                  if [ "''${pattern_movers:-0}" = "0" ]; then
                    io_nomatch_reason=" (no pattern covers any driver; movers: ''${io_top:-unknown})"
                  else
                    io_nomatch_reason=" (''${pattern_movers} pattern cgroup(s) move data but none is a driver (below ''${IO_PAUSE_MIN_RATE_MB}MB/s or ''${IO_PAUSE_MIN_SHARE_PCT}% of the top mover); movers: ''${io_top:-unknown})"
                  fi
                elif [ "$proc_scan_status" != "ok" ]; then
                  io_nomatch_reason=" (process scan unavailable, the never-PTY invariant cannot be proven, nobody is paused)"
                elif [ "$tty_skipped" -gt 0 ]; then
                  io_nomatch_reason=" (''${tty_skipped} matching process group(s) hold a controlling TTY, owner-interactive work is never pausable; movers: ''${io_top:-unknown})"
                elif [ "$unstalled_skipped" -gt 0 ]; then
                  io_nomatch_reason=" (''${unstalled_skipped} headless process group(s) beside other groups were not I/O-stalled in the trip sample (''${d_passes} passes, bar ''${d_bar}): bystanders are never pausable; movers: ''${io_top:-unknown})"
                else
                  io_nomatch_reason=" (matching cgroups held no live headless process to signal: ''${cand_pids_seen} pid(s) listed, ''${cand_pids_unresolved} not in the process map, ''${cand_pgids} distinct process group(s) passed the dedup, ''${cand_cgs_unreadable} cgroup.procs unreadable, 0 pausable; movers: ''${io_top:-unknown})"
                fi
                cap_note=""
                if [ "$cap_reached" = "1" ]; then
                  cap_note="; the pause cap (''${IO_PAUSE_MAX_GROUPS} groups) is reached, further drivers stay running until a later trip"
                fi
                if [ -n "$new_paused" ]; then
                  old_epoch=0
                  old_lines=""
                  # Both captures degrade (`|| x=""`), never abort: the
                  # `2>/dev/null` already says the file may be gone again
                  # before awk opens it (the -f test is not a lock), and
                  # under errexit a bare `x=$(awk …)` on that race exits the
                  # guard AFTER this trip's SIGSTOPs and BEFORE the file
                  # that lists them is written — the resume path SIGCONTs
                  # exactly the pgids it reads back from this file, so the
                  # frozen groups would never be released (dead-guard lint
                  # finding, 2026-12-07).
                  if [ -f "$PAUSE_FILE" ]; then
                    old_epoch=$(awk 'NR == 1 {print $1}' "$PAUSE_FILE" 2>/dev/null) || old_epoch=""
                    old_lines=$(awk 'NR > 1 {print}' "$PAUSE_FILE" 2>/dev/null) || old_lines=""
                  fi
                  [ "''${old_epoch:-0}" -gt 0 ] 2>/dev/null || old_epoch="$now"
                  {
                    echo "$old_epoch"
                    if [ -n "$old_lines" ]; then printf '%s\n' "$old_lines"; fi
                    if [ -n "$new_paused_lines" ]; then printf '%s' "$new_paused_lines"; fi
                  } > "$PAUSE_FILE.tmp"
                  mv "$PAUSE_FILE.tmp" "$PAUSE_FILE"
                  # File AND directory: the pause state is renamed into
                  # place above, so its name must be durable too.
                  sync "$PAUSE_FILE" "${stateDir}" 2>/dev/null || true
                  echo "MEMORY EMERGENCY IO-PAUSE (trip #''${tripped_total}, zone 6): SIGSTOPped ''${pause_count} headless driver process group(s)''${new_paused} [drivers:''${new_paused_desc} ] — sockets stay SERVING; attribution: ''${attribution:-none}; auto-resume at io PSI avg60 < ${toString cfg.restoreIoSomeAvg60ThresholdPercent}% sustained ${toString cfg.ioPause.calmSeconds}s, hard cap ${toString cfg.ioPause.maxPausedSeconds}s''${cap_note}" >&2
                  echo 0 > "$IO_PAUSE_NOMATCH_FILE" 2>/dev/null || true
                  rm -f "$IO_PAUSE_DISARMED_FILE" 2>/dev/null || true
                elif [ ! -f "$PAUSE_FILE" ]; then
                  nomatch_streak=0
                  [ -r "$IO_PAUSE_NOMATCH_FILE" ] && nomatch_streak=$(cat "$IO_PAUSE_NOMATCH_FILE" 2>/dev/null || echo 0)
                  nomatch_streak=$((nomatch_streak + 1))
                  echo "$nomatch_streak" > "$IO_PAUSE_NOMATCH_FILE" 2>/dev/null || true
                  echo "MEMORY EMERGENCY IO-PAUSE (trip #''${tripped_total}, zone 6): NO eligible headless tree matched the attribution (patterns: ''${IO_PAUSE_PATTERNS}) — pressure persists but nothing pausable''${io_nomatch_reason}" >&2
                  if [ "$nomatch_streak" -ge ${toString cfg.ioPause.disarmedEscalationThreshold} ] && [ ! -f "$IO_PAUSE_DISARMED_FILE" ]; then
                    # The distinct DISARMED condition (freeze #40 close-out):
                    # no-match trips are not silence, they are a structural
                    # verdict — the writer sits outside every pattern and the
                    # zone-6 action is disarmed. Fires ONCE per streak (the
                    # .fired epoch file gates re-emission; a matching pause
                    # resets the streak AND clears the gate) — a 587-trip
                    # storm must not re-spam the SEV1 line every trip. The
                    # metric below carries the persistent condition.
                    echo "MEMORY EMERGENCY SEV1 IO-PAUSE DISARMED (trip #''${tripped_total}, zone 6): ''${nomatch_streak} consecutive zone-6 trips matched NO pausable tree (patterns: ''${IO_PAUSE_PATTERNS}) — the IO-PAUSE action is structurally disarmed; extend ioPause.cgroupPatterns to the attributed writer" >&2
                    echo "$now" > "$IO_PAUSE_DISARMED_FILE" 2>/dev/null || true
                  fi
                elif [ -f "$PAUSE_FILE" ]; then
                  pause_epoch_note=$(awk 'NR == 1 {print $1}' "$PAUSE_FILE" 2>/dev/null)
                  echo "MEMORY EMERGENCY IO-PAUSE (trip #''${tripped_total}, zone 6): NO new tree matched (patterns: ''${IO_PAUSE_PATTERNS}) — existing pause kept (epoch ''${pause_epoch_note:-0}), no action this cycle — pressure persists under an already-paused tree''${io_nomatch_reason}" >&2
                fi
              fi
              if [ "$io_split_active" = "1" ]; then
                : # the IO-PAUSE line above IS the zone-6 action line
              elif [ -n "$attribution" ]; then
                echo "MEMORY EMERGENCY action taken: ''${memory_action_desc} (trip #''${tripped_total}, zone ''${zone}) — top io since last trip: ''${attribution}" >&2
              else
                echo "MEMORY EMERGENCY action taken: ''${memory_action_desc} (trip #''${tripped_total}, zone ''${zone})" >&2
              fi
            fi
          elif
            [ "$sacrifice_socket_active" = "0" ] &&
              [ -n "$SOCKET_UNITS" ] &&
              [ "$last_trip_age" -ge ${toString cfg.actionCooldownSeconds} ] &&
              awk -v p="$avail_pct" 'BEGIN { exit !(p >= ${toString cfg.restoreMemAvailableThresholdPercent}) }' &&
              awk -v p="$psi_some_avg10" 'BEGIN { exit !(p >= 0 && p < ${toString cfg.restorePsiSomeThresholdPercent}) }' &&
              awk -v p="$psi_some_avg60" 'BEGIN { exit !(p >= 0 && p < ${toString cfg.restorePsiSomeAvg60ThresholdPercent}) }' &&
              awk -v p="$io_psi_some_avg60" 'BEGIN { exit !(p >= 0 && p < ${toString cfg.restoreIoSomeAvg60ThresholdPercent}) }' &&
              [ "$psi_episodes" -lt ${toString (cfg.psiEpisodeTripCount / 2)} ]
          then
            # Self-heal: the emergency has drained (pressure margins + episode
            # bucket + cooldown elapsed). NO zram gate, deliberately
            # (2026-09-02 live lockout): stopping the sacrifice CANNOT drain
            # zram — its 28 GiB of swapped pages belong to OTHER processes
            # and only fault back lazily, so a zram-gated restore kept the
            # socket down for hours on a machine with 53% MemAvailable and
            # 0.26% PSI while the sev1 overlay re-armed on the stale trip.
            # Relapse protection is the trip zones themselves: every zram
            # zone COMBINES zram with pressure, so a cold load that
            # re-deteriorates memory re-trips within one 30 s tick.
            # Bring the socket back so flm
            # cold-loads on the next real client connection, and clear any
            # start-limit the repeated stops may have left behind —
            # UNLESS the daily restore budget is spent, in which case the
            # socket stays down and restore_capped hands the restart to a
            # human (a capped state with healthy memory must never look
            # like a silently working self-heal loop).
            # The io gate (2026-10-25) is the fourth axis for the same
            # reason the memory avg60 margin exists: a lingering sustained
            # stall re-trips on first tick. Zone 6 storms leave the memory
            # gauges healthy, so the memory-only gate restored the socket
            # INTO the storm; the 21.6 GB cold load re-tripped Zone 6 and
            # the daily budget burned on doomed restores before noon.
            if [ "$restore_capped" = "1" ]; then
              if should_log_verbose "$CAPPED_LOG_EPOCH_FILE"; then
                echo "MEMORY EMERGENCY restore capped (''${restores_today} restores today >= $MAX_RESTORES_PER_DAY) — FastFlowLM socket stays DOWN. Manual restart once memory AND I/O pressure are healthy: systemctl start $SOCKET_UNITS" >&2
              fi
            else
              # shellcheck disable=SC2086 # deliberate field split: unit list
              reset_failed_units $SACRIFICE_UNITS
              # shellcheck disable=SC2086 # deliberate field split: unit list
              start_units $SOCKET_UNITS
              restored_total=$((restored_total + 1))
              echo "$restored_total" > "$RESTORED_COUNT_FILE"
              echo "$((restores_today + 1))" > "$RESTORE_TODAY_FILE"
              echo "MEMORY EMERGENCY cleared (MemAvailable=''${avail_pct}%, zram=''${zram_pct}%, PSI some avg10=''${psi_some_avg10}%, PSI some avg60=''${psi_some_avg60}%, io PSI some avg60=''${io_psi_some_avg60}%, ''${last_trip_age}s since last trip, restore #''${restored_total} today: ''${restores_today_plus}) — sacrifice sockets restored" >&2
            fi
          fi

          # --- Last-resort auto-reboot (2026-12-20 incident) ---------------
          # The 90 s hardware WDT never fires while watchdogd keeps petting and
          # watchdogd 4.1's meminfo reboot is disabled on hosts with swap, so
          # a box in a reclaim livelock with the swap exhausted can sit for
          # hours until a human presses the button (2026-12-20: 40+ minutes).
          # When MemAvailable stays below the absolute floor AND swap stays
          # exhausted continuously for MEMORY_REBOOT_AFTER_SECONDS, count on
          # the kill action having failed and request a GRACEFUL reboot
          # (owner ruling 2026-12-20: graceful shutdown preferred if
          # possible). `systemctl reboot --no-block` lets systemd run its
          # orderly shutdown; its own reboot.target JobTimeoutSec=30min /
          # JobTimeoutAction=reboot-force is the built-in last resort if the
          # shutdown hangs. Only a failed graceful request falls back to
          # `systemctl reboot --force` immediately. A dry-run file seam keeps
          # the VM test from rebooting its host.
          if [ "$MEMORY_REBOOT_ENABLE" = "true" ]; then
            if
              awk -v p="$avail_pct" 'BEGIN { exit !(p < ${toString cfg.absoluteMemAvailableThresholdPercent}) }' &&
                [ "$swap_free_pct" != "-1" ] &&
                awk -v f="$swap_free_pct" -v bar="$MEMORY_REBOOT_SWAP_FREE_PERCENT" 'BEGIN { exit !(f <= bar) }'
            then
              if [ ! -f "$MEMORY_REBOOT_SINCE_FILE" ]; then
                echo "$now" > "$MEMORY_REBOOT_SINCE_FILE"
                echo "MEMORY EMERGENCY floor+swap-exhausted: reboot clock started (MemAvailable=''${avail_pct}%, swap free=''${swap_free_pct}%) — graceful reboot request in ''${MEMORY_REBOOT_AFTER_SECONDS}s unless pressure clears" >&2
              else
                reboot_since=$(cat "$MEMORY_REBOOT_SINCE_FILE" 2>/dev/null || echo "$now")
                reboot_since="''${reboot_since:-$now}"
                reboot_age=$((now - reboot_since))
                if [ "$reboot_age" -ge "$MEMORY_REBOOT_AFTER_SECONDS" ]; then
                  echo "MEMORY EMERGENCY REBOOT: MemAvailable=''${avail_pct}% below floor with swap free=''${swap_free_pct}% for ''${reboot_age}s despite kill actions — requesting graceful reboot (2026-12-20 incident class)" >&2
                  if [ -n "$MEMORY_REBOOT_DRY_RUN_FILE" ]; then
                    echo "$now MemAvailable=$avail_pct swap_free=$swap_free_pct age=$reboot_age mode=graceful" >> "$MEMORY_REBOOT_DRY_RUN_FILE"
                  else
                    if ! "$SYSTEMCTL_BIN" reboot --no-block >/dev/null 2>&1; then
                      echo "MEMORY EMERGENCY REBOOT: graceful reboot request failed — falling back to forced reboot" >&2
                      "$SYSTEMCTL_BIN" reboot --force >/dev/null 2>&1 || echo "MEMORY EMERGENCY REBOOT: forced reboot request failed" >&2
                    fi
                  fi
                fi
              fi
            elif [ -f "$MEMORY_REBOOT_SINCE_FILE" ]; then
              rm -f "$MEMORY_REBOOT_SINCE_FILE" 2>/dev/null || true
              echo "MEMORY EMERGENCY floor+swap-exhausted cleared — reboot clock cancelled (MemAvailable=''${avail_pct}%, swap free=''${swap_free_pct}%)" >&2
            fi
          fi

          # Zone-6 calm-resume (2026-10-28 §7.1a): SIGCONT the paused driver
          # trees once io PSI some avg60 has stayed below the restore bar for
          # calmSeconds (epoch-file tracked), or at the maxPausedSeconds hard
          # cap — a tree must never stay frozen unattended. Dead pgids fail
          # silently (kill -CONT on a vanished group is a no-op error).
          if [ "$IO_PAUSE_ENABLE" = "true" ] && [ -f "$PAUSE_FILE" ]; then
            pause_epoch=$(awk 'NR == 1 {print $1}' "$PAUSE_FILE" 2>/dev/null)
            pause_epoch="''${pause_epoch:-0}"
            io_resume_reason=""
            if [ "$pause_epoch" -gt 0 ] 2>/dev/null; then
              pause_age=$((now - pause_epoch))
              if [ "$pause_age" -ge "$IO_PAUSE_MAX_SECONDS" ]; then
                io_resume_reason="hard cap ''${IO_PAUSE_MAX_SECONDS}s reached (calm or not)"
              elif
                awk -v p="$io_psi_some_avg60" 'BEGIN { exit !(p >= 0 && p < ${toString cfg.restoreIoSomeAvg60ThresholdPercent}) }'
              then
                if [ ! -f "$PAUSE_CALM_EPOCH_FILE" ]; then
                  echo "$now" > "$PAUSE_CALM_EPOCH_FILE"
                fi
                calm_since=$(cat "$PAUSE_CALM_EPOCH_FILE" 2>/dev/null) || calm_since="$now"
                calm_since="''${calm_since:-$now}"
                if [ $((now - calm_since)) -ge "$IO_PAUSE_CALM_SECONDS" ]; then
                  io_resume_reason="io PSI some avg60=''${io_psi_some_avg60}% < ${toString cfg.restoreIoSomeAvg60ThresholdPercent}% sustained ''${IO_PAUSE_CALM_SECONDS}s"
                fi
              else
                # not calm: reset the calm clock (sustained = unbroken)
                rm -f "$PAUSE_CALM_EPOCH_FILE" 2>/dev/null || true
              fi
            fi
            if [ -n "$io_resume_reason" ]; then
              resumed=0
              # deliberate word splitting over pgid lines
              while IFS= read -r pg; do
                if kill -CONT -"$pg" 2>/dev/null; then
                  resumed=$((resumed + 1))
                fi
              done < <(awk 'NR > 1 {print $1}' "$PAUSE_FILE" 2>/dev/null)
              rm -f "$PAUSE_FILE" "$PAUSE_CALM_EPOCH_FILE" 2>/dev/null || true
              echo "MEMORY EMERGENCY IO-RESUME: SIGCONTinued ''${resumed} paused driver process group(s) — ''${io_resume_reason}" >&2
            fi
          fi

          # trips_last_hour: the churn gauge the bridge appends to its trip
          # page (>=2 = a consumer is re-waking flm after every restore).
          # Prune the history file to the window while we are here. Zone-
          # attributed counts (2026-10-01): which trip condition dominates
          # the current storm — forensics without journal digs. Legacy
          # lines (bare timestamp) count only in the aggregate.
          trips_last_hour=0
          zone1_lh=0
          zone2_lh=0
          zone3_lh=0
          zone4_lh=0
          zone5_lh=0
          zone6_lh=0
          if [ -f "$HISTORY_FILE" ]; then
            cutoff=$((now - 3600))
            trips_last_hour=$(awk -v c="$cutoff" 'BEGIN { n = 0 } $1 >= c { n++ } END { print n }' "$HISTORY_FILE")
            trips_last_hour="''${trips_last_hour:-0}"
            # shellcheck disable=SC2046 # deliberate word splitting into positional params
            set -- $(awk -v c="$cutoff" 'BEGIN { for (i = 1; i <= 6; i++) n[i] = 0 } $1 >= c && $2 >= 1 && $2 <= 6 { n[$2]++ } END { for (i = 1; i <= 6; i++) printf "%d%s", n[i], (i < 6 ? " " : "\n") }' "$HISTORY_FILE")
            zone1_lh="''${1:-0}"
            zone2_lh="''${2:-0}"
            zone3_lh="''${3:-0}"
            zone4_lh="''${4:-0}"
            zone5_lh="''${5:-0}"
            zone6_lh="''${6:-0}"
            awk -v c="$cutoff" '$1 >= c' "$HISTORY_FILE" > "''${HISTORY_FILE}.tmp" || true
            mv "''${HISTORY_FILE}.tmp" "$HISTORY_FILE" 2>/dev/null || true
          fi

          # last_trip_recent: 1 if a trip happened within the last 30 min —
          # the Gatus-visible "guard fired" signal (a raw counter would alert
          # forever after a single trip).
          last_trip_recent=0
          if [ "$last_trip" -gt 0 ] && [ "$last_trip_age" -lt 1800 ]; then
            last_trip_recent=1
          fi

          # churn_mode: the Discord alert-fatigue gate. >=${toString cfg.churnEscalationThreshold}
          # trips/hour = a full storm, not an event: the per-trip Gatus check
          # is suppressed (its condition requires churn_mode 0) and the
          # single 'Memory Guard Trip Churn' escalation alert speaks for the
          # storm until it drains (computed AFTER the trips_last_hour prune
          # above, so it reflects the current window).
          churn_mode=0
          if [ "''${trips_last_hour:-0}" -ge ${toString cfg.churnEscalationThreshold} ]; then
            churn_mode=1
          fi

          # trips_this_boot: the LOAD-BEARING signal (2026-10-25, task queue
          # §f.10). tripped_total is lifetime, churn_mode is per-hour —
          # neither answers "how many times has the guard rescued THIS
          # boot". A boot that racks up hundreds of trips is a structural
          # defect (freeze-#7: 432 trips/boot), not normal operation. The
          # count rides the lifetime counter minus a per-boot baseline:
          # when the boot differs from the stored one we are in a fresh
          # boot and the baseline re-snapshots, so no write on the trip
          # path is needed.
          #
          # Boot identity is the kernel's boot id (2026-11-26). It used to
          # be "now minus uptime" with BOTH sides truncated to whole
          # seconds, which flips between two adjacent values inside one
          # boot with the sub-second phase of the run: on the live box 22
          # of 40 samples 57 ms apart differed from the stored value, the
          # baseline re-snapshotted on most runs, and trips_this_boot read
          # 0 in a boot with about 300 trips (stored baseline = lifetime
          # counter). load_bearing and the per-boot leg of the storm latch
          # could not fire. An unreadable id re-snapshots every run: the
          # count reads 0, never a false alarm.
          BOOT_ID_SRC="''${BOOT_ID_SRC:-/proc/sys/kernel/random/boot_id}"
          BOOT_ID_FILE="${stateDir}/boot-id"
          BOOT_BASELINE_FILE="${stateDir}/boot-baseline.count"
          boot_id=$(cat "$BOOT_ID_SRC" 2>/dev/null || true)
          stored_boot_id=$(cat "$BOOT_ID_FILE" 2>/dev/null || true)
          if [ -z "$boot_id" ] || [ "$boot_id" != "$stored_boot_id" ]; then
            [ -z "$boot_id" ] || printf '%s\n' "$boot_id" > "$BOOT_ID_FILE"
            echo "$tripped_total" > "$BOOT_BASELINE_FILE"
          fi
          boot_baseline=$(cat "$BOOT_BASELINE_FILE" 2>/dev/null || echo "$tripped_total")
          boot_baseline="''${boot_baseline:-$tripped_total}"
          trips_this_boot=$((tripped_total - boot_baseline))
          if [ "$trips_this_boot" -lt 0 ]; then trips_this_boot=0; fi
          load_bearing=0
          if [ "$trips_this_boot" -ge ${toString cfg.loadBearingTripsPerBoot} ]; then
            load_bearing=1
          fi

          # Sustained-storm latch (2026-10-28 §7.1c RATIFIED, plan M20/F53):
          # >= stormSustainedTripsPerHour CONTINUOUSLY for
          # >= stormSustainedSeconds (latch epoch file: set on first
          # qualifying run, cleared the first run that drops under —
          # sustained means unbroken), OR >= stormBootTripFallback trips
          # this boot. The hour-scale churn alert (>=6/h) catches the acute
          # spike; load_bearing catches the per-boot total; THIS catches
          # the in-between: a 1.3-4/h slow-burn storm that outlasts 2 h
          # (every freeze #33-#37 boot — census table in stability.md).
          # Single bursts (2-3 trips, restore, calm) never latch: they
          # never hold the bar for 2 h.
          storm_latch_epoch=$(cat "$STORM_LATCH_EPOCH_FILE" 2>/dev/null) || storm_latch_epoch=0
          storm_latch_epoch="''${storm_latch_epoch:-0}"
          sustained_storm=0
          if [ "''${trips_last_hour:-0}" -ge ${toString cfg.stormSustainedTripsPerHour} ]; then
            if [ "$storm_latch_epoch" -eq 0 ] 2>/dev/null; then
              echo "$now" > "$STORM_LATCH_EPOCH_FILE"
              storm_latch_epoch="$now"
            fi
            if [ $((now - storm_latch_epoch)) -ge ${toString cfg.stormSustainedSeconds} ]; then
              sustained_storm=1
            fi
          else
            rm -f "$STORM_LATCH_EPOCH_FILE" 2>/dev/null || true
            storm_latch_epoch=0
          fi
          if [ "$trips_this_boot" -ge ${toString cfg.stormBootTripFallback} ]; then
            sustained_storm=1
          fi

          # Churn-stop forensics state (written at trip action, see above):
          # emitted on every run while the drain window lasts; once
          # sustained io PSI falls back under the trip threshold the
          # stopped units are RE-ARMED (systemctl start, best-effort — each
          # unit's own pre-start guards decide whether it is safe to run
          # again, and a relapse re-trips within one 30 s tick) and the
          # state file is removed. The clear runs BEFORE the read so the
          # metrics vanish on the very run that observes the drain (no
          # stale final emission).
          churn_block=""
          churn_ts_line=""
          churn_rearm_total=$(cat "$CHURN_REARM_FILE" 2>/dev/null || echo 0)
          churn_rearm_total="''${churn_rearm_total:-0}"
          # The stop HOLDS for one IO action cooldown (2026-11-26): the io
          # PSI value is read BEFORE this run's trip action, so a memory
          # trip on a box with calm io stopped the churn units and this
          # block re-armed them in the same run (an in-flight backup killed
          # and restarted for nothing), and a PSI hovering at the bar
          # re-armed on the first run under it. A missing or malformed
          # epoch line re-arms as before (epoch 0 is always old enough).
          churn_stopped_epoch=$(awk 'NR == 1 { print; exit }' "$CHURN_STOPPED_FILE" 2>/dev/null) || churn_stopped_epoch=0
          churn_stopped_epoch="''${churn_stopped_epoch:-0}"
          case "$churn_stopped_epoch" in
            *[!0-9]*) churn_stopped_epoch=0 ;;
          esac
          if [ -f "$CHURN_STOPPED_FILE" ] && [ "$io_psi_some_avg60" != "-1" ] && awk -v p="$io_psi_some_avg60" 'BEGIN { exit !(p < ${toString cfg.ioPsiSomeAvg60ThresholdPercent}) }'; then
            if [ $((now - churn_stopped_epoch)) -lt "$IO_ACTION_COOLDOWN_SECONDS" ]; then
              echo "GUARD CHURN-REARM HELD: io PSI some avg60=''${io_psi_some_avg60}% is under the ${toString cfg.ioPsiSomeAvg60ThresholdPercent}% bar but the churn units were stopped $((now - churn_stopped_epoch))s ago (minimum ''${IO_ACTION_COOLDOWN_SECONDS}s): the stop holds for one IO action cooldown" >&2
            else
              scrub_rearm_skipped=""
              while IFS= read -r cu; do
                [ -n "$cu" ] || continue
                case "$cu" in
                  btrfs-scrub@*.service)
                    # btrfs scrub has NO resume — a restart re-reads the
                    # filesystem from byte 0. Re-arming a guard-killed scrub
                    # under an oscillating PSI was the freeze-#7 restart loop
                    # (432 trips / 37 h / 5.9 TB read / zero completions).
                    # A stopped scrub stays dead until its own weekly timer
                    # window; the coverage gap is bounded and Gatus-visible
                    # via the btrfs-health scrub metrics (never-finished),
                    # exactly like the deferral-skip path.
                    scrub_rearm_skipped="$scrub_rearm_skipped $cu"
                    continue
                    ;;
                esac
                systemctl start --no-block "$cu" 2>/dev/null || true
              done < <(awk 'NR>1 && NF' "$CHURN_STOPPED_FILE" 2>/dev/null)
              churn_rearm_total=$((churn_rearm_total + 1))
              echo "$churn_rearm_total" > "$CHURN_REARM_FILE"
              echo "MEMORY EMERGENCY io drained (io PSI some avg60=''${io_psi_some_avg60}% < ${toString cfg.ioPsiSomeAvg60ThresholdPercent}%) — churn units re-armed (re-arm #''${churn_rearm_total})''${scrub_rearm_skipped:+; btrfs-scrub left stopped (no-resume, freeze-#7):''${scrub_rearm_skipped}}" >&2
              rm -f "$CHURN_STOPPED_FILE"
              # Backups are running again — the starvation clock stops with
              # them (2026-09-28).
              rm -f "$BACKUP_STOPPED_EPOCH_FILE"
            fi
          fi

          # Backup starvation + bounded catch-up slot (2026-09-28): multi-day
          # Zone-6 storms never drain under the re-arm threshold above, so
          # the nightly btrbk sends starved SILENTLY — 2026-09-26..28 the
          # pool receives stopped for three nights while every 23:00 start
          # was killed within seconds and zero re-arms ever fired (the
          # storm drivers were other workloads; btrbk was collateral). Once
          # the backup-stopped clock exceeds the starvation budget AND io
          # PSI is below the catch-up resume bar, the backup units are
          # started and protected from trip stops for a bounded slot — a
          # still-stormy box re-stops them at the next action after the
          # slot expires and the starvation clock restarts, so the slot
          # repeats at most once per starvation window.
          backup_starved=0
          backup_stopped_epoch=0
          if [ -f "$BACKUP_STOPPED_EPOCH_FILE" ]; then
            backup_stopped_epoch=$(cat "$BACKUP_STOPPED_EPOCH_FILE" 2>/dev/null) || backup_stopped_epoch=0
          fi
          backup_stopped_epoch="''${backup_stopped_epoch:-0}"
          if [ "$backup_stopped_epoch" -gt 0 ] && [ $((now - backup_stopped_epoch)) -gt "$BACKUP_STARVATION_SECONDS" ]; then
            backup_starved=1
          fi
          if
            [ "$backup_starved" = "1" ] &&
              [ "$io_psi_some_avg60" != "-1" ] &&
              awk -v p="$io_psi_some_avg60" 'BEGIN { exit !(p >= 0 && p < ${toString cfg.backupCatchupResumePercent}) }' &&
              [ "$backup_catchup_active" != "1" ]
          then
            # deliberate word splitting over the backup unit list
            # shellcheck disable=SC2086
            start_units_no_block $BACKUP_UNITS
            echo "$now" > "$BACKUP_CATCHUP_EPOCH_FILE"
            rm -f "$BACKUP_STOPPED_EPOCH_FILE"
            backup_catchup_total=$((backup_catchup_total + 1))
            echo "$backup_catchup_total" > "$BACKUP_CATCHUP_COUNT_FILE"
            backup_catchup_active=1
            backup_catchup_age=0
            echo "MEMORY EMERGENCY backup catch-up slot granted (#''${backup_catchup_total}): starved backup units started under io PSI some avg60=''${io_psi_some_avg60}% and protected from trip stops for ''${BACKUP_CATCHUP_PROTECT_SECONDS}s (2026-09-26..28: three missed pool-receive nights)" >&2
            if [ -f "$CHURN_STOPPED_FILE" ]; then
              catchup_epoch_line=$(awk 'NR == 1 { print; exit }' "$CHURN_STOPPED_FILE" 2>/dev/null) || catchup_epoch_line=""
              catchup_rest=$(awk -v list="$BACKUP_UNITS" 'BEGIN { n = split(list, a, " "); for (i = 1; i <= n; i++) if (a[i] != "") drop[a[i]] = 1 } NR > 1 && NF && !($0 in drop)' "$CHURN_STOPPED_FILE" 2>/dev/null) || catchup_rest=""
              if [ -n "$catchup_rest" ]; then
                {
                  echo "$catchup_epoch_line"
                  printf '%s\n' "$catchup_rest"
                } > "$CHURN_STOPPED_FILE.tmp"
                mv "$CHURN_STOPPED_FILE.tmp" "$CHURN_STOPPED_FILE"
              else
                rm -f "$CHURN_STOPPED_FILE"
              fi
            fi
          fi

          # Churn-window metrics are computed AFTER both possible mutations
          # above (re-arm clear, catch-up grant prune) — computing earlier
          # emitted units the grant had just started again (the VM test's
          # scenario 9 caught btrbk-root still listed after "catch-up slot
          # granted").
          if [ -f "$CHURN_STOPPED_FILE" ]; then
            churn_epoch=$(awk 'NR==1 { print; exit }' "$CHURN_STOPPED_FILE" 2>/dev/null) || churn_epoch=0
            churn_epoch="''${churn_epoch:-0}"
            if [ "$churn_epoch" -gt 0 ]; then
              churn_ts_line="memory_emergency_guard_churn_stopped_timestamp_seconds ''${churn_epoch}"
              churn_block=$(awk 'NR>1 && NF { print "memory_emergency_guard_churn_units_stopped{unit=\"" $0 "\"} 1" }' "$CHURN_STOPPED_FILE" 2>/dev/null) || churn_block=""
            fi
          fi

          # Zone-6 pause window (2026-10-28): the io-drain state as a prom
          # read — how many driver trees are SIGSTOPped and since when.
          io_paused_groups=0
          io_pause_ts_line=""
          if [ -f "$PAUSE_FILE" ]; then
            io_paused_groups=$(awk 'NR>1 && NF { n++ } END { print n + 0 }' "$PAUSE_FILE" 2>/dev/null)
            io_paused_groups="''${io_paused_groups:-0}"
            io_pause_epoch=$(awk 'NR==1 {print $1}' "$PAUSE_FILE" 2>/dev/null) || io_pause_epoch=0
            if [ "''${io_pause_epoch:-0}" -gt 0 ] 2>/dev/null; then
              io_pause_ts_line="memory_emergency_guard_io_pause_epoch_seconds ''${io_pause_epoch}"
            fi
          fi

          {
            echo "# HELP memory_emergency_guard_avail_percent MemAvailable as percent of MemTotal"
            echo "# TYPE memory_emergency_guard_avail_percent gauge"
            echo "memory_emergency_guard_avail_percent ''${avail_pct}"

            echo "# HELP memory_emergency_guard_zram_fill_percent zram swap fill percent (-1 when zram is absent)"
            echo "# TYPE memory_emergency_guard_zram_fill_percent gauge"
            echo "memory_emergency_guard_zram_fill_percent ''${zram_pct}"

            echo "# HELP memory_emergency_guard_swap_free_percent SwapFree as percent of SwapTotal (-1 when unknown or no swap)"
            echo "# TYPE memory_emergency_guard_swap_free_percent gauge"
            echo "memory_emergency_guard_swap_free_percent ''${swap_free_pct}"

            echo "# HELP memory_emergency_guard_memory_kills_total Total largest-cgroup SIGKILL actions taken on memory-zone trips (2026-12-20 incident class)"
            echo "# TYPE memory_emergency_guard_memory_kills_total counter"
            echo "memory_emergency_guard_memory_kills_total ''${memory_kills_total}"

            echo "# HELP memory_emergency_guard_last_memory_kill_timestamp_seconds Epoch of the most recent largest-cgroup kill action (0 when none)"
            echo "# TYPE memory_emergency_guard_last_memory_kill_timestamp_seconds gauge"
            last_memory_kill_epoch=0
            if [ -f "$LAST_MEMORY_KILL_FILE" ]; then
              last_memory_kill_epoch=$(awk 'NR == 1 { print $1 }' "$LAST_MEMORY_KILL_FILE" 2>/dev/null) || last_memory_kill_epoch=0
            fi
            last_memory_kill_epoch="''${last_memory_kill_epoch:-0}"
            echo "memory_emergency_guard_last_memory_kill_timestamp_seconds ''${last_memory_kill_epoch}"

            echo "# HELP memory_emergency_guard_psi_some_avg10_percent PSI memory some avg10 stall percent (-1 when PSI is unreadable)"
            echo "# TYPE memory_emergency_guard_psi_some_avg10_percent gauge"
            echo "memory_emergency_guard_psi_some_avg10_percent ''${psi_some_avg10}"

            echo "# HELP memory_emergency_guard_psi_some_avg60_percent PSI memory some avg60 stall percent — the sustained-stall (Zone 4) signal (-1 when PSI is unreadable)"
            echo "# TYPE memory_emergency_guard_psi_some_avg60_percent gauge"
            echo "memory_emergency_guard_psi_some_avg60_percent ''${psi_some_avg60}"

            echo "# HELP memory_emergency_guard_psi_episodes Leaky-bucket count of avg10 stall episodes (increment per episode run, decay per clean run) — the episodic-stall (Zone 5) signal calibrated against the 2026-08-31 freeze"
            echo "# TYPE memory_emergency_guard_psi_episodes gauge"
            echo "memory_emergency_guard_psi_episodes ''${psi_episodes}"

            # Gatus cannot numeric-compare (pat() is presence-only, the
            # system-health collector doctrine), so the raw bucket gets a
            # derived boolean: 1 at/above HALF the trip bucket — the same
            # half-band the self-heal drain gate uses. This is the
            # storm-forming early-warning flag the "Memory Guard PSI
            # Episodes" Gatus check pages on.
            psi_episodes_warn=0
            if [ "$psi_episodes" -ge ${toString (cfg.psiEpisodeTripCount / 2)} ]; then
              psi_episodes_warn=1
            fi
            echo "# HELP memory_emergency_guard_psi_episodes_warn 1 when the leaky-bucket episode count >= ${
              toString (cfg.psiEpisodeTripCount / 2)
            } (half the Zone-5 trip bucket) — storm-forming early warning; the trip fires at ${toString cfg.psiEpisodeTripCount}"
            echo "# TYPE memory_emergency_guard_psi_episodes_warn gauge"
            echo "memory_emergency_guard_psi_episodes_warn ''${psi_episodes_warn}"

            echo "# HELP memory_emergency_guard_io_psi_some_avg60_percent PSI io some avg60 stall percent — the sustained-I/O-stall (Zone 6) signal (-1 when io PSI is unreadable)"
            echo "# TYPE memory_emergency_guard_io_psi_some_avg60_percent gauge"
            echo "memory_emergency_guard_io_psi_some_avg60_percent ''${io_psi_some_avg60}"

            echo "# HELP memory_emergency_guard_io_disk_busy_percent_max Max per-disk busy percent over the previous guard interval (io_ticks delta) — the Zone 6 phantom-PSI filter (-1 when unknown)"
            echo "# TYPE memory_emergency_guard_io_disk_busy_percent_max gauge"
            echo "memory_emergency_guard_io_disk_busy_percent_max ''${disk_busy_max}"

            echo "# HELP memory_emergency_guard_sacrifice_socket_active 1 when any sacrifice socket is accepting, 0 when sacrificed"
            echo "# TYPE memory_emergency_guard_sacrifice_socket_active gauge"
            echo "memory_emergency_guard_sacrifice_socket_active ''${sacrifice_socket_active}"

            echo "# HELP memory_emergency_guard_tripped_total Total emergency stops performed since first deploy"
            echo "# TYPE memory_emergency_guard_tripped_total counter"
            echo "memory_emergency_guard_tripped_total ''${tripped_total}"

            echo "# HELP memory_emergency_guard_io_pause_nomatch_streak Consecutive zone-6 IO-PAUSE trips that matched NO pausable tree (reset by a matching pause) — the disarmed-action counter"
            echo "# TYPE memory_emergency_guard_io_pause_nomatch_streak gauge"
            io_pause_nomatch_streak=0
            [ -r "$IO_PAUSE_NOMATCH_FILE" ] && io_pause_nomatch_streak=$(cat "$IO_PAUSE_NOMATCH_FILE" 2>/dev/null || echo 0)
            io_pause_nomatch_streak="''${io_pause_nomatch_streak:-0}"
            echo "memory_emergency_guard_io_pause_nomatch_streak ''${io_pause_nomatch_streak}"

            echo "# HELP memory_emergency_guard_io_pause_disarmed 1 when the no-match streak >= ${toString cfg.ioPause.disarmedEscalationThreshold} — the zone-6 pause action is structurally disarmed (writer outside every pattern); the SEV1 'IO-PAUSE DISARMED' condition (freeze #40: 587 silent no-match trips at PSI ~97%)"
            echo "# TYPE memory_emergency_guard_io_pause_disarmed gauge"
            io_pause_disarmed=0
            if [ "$io_pause_nomatch_streak" -ge ${toString cfg.ioPause.disarmedEscalationThreshold} ]; then
              io_pause_disarmed=1
            fi
            echo "memory_emergency_guard_io_pause_disarmed ''${io_pause_disarmed}"

            echo "# HELP memory_emergency_guard_last_trip_recent 1 if an emergency stop happened within the last 30 min, 0 otherwise"
            echo "# TYPE memory_emergency_guard_last_trip_recent gauge"
            echo "memory_emergency_guard_last_trip_recent ''${last_trip_recent}"

            echo "# HELP memory_emergency_guard_restored_total Total sacrifice-socket restores performed since first deploy"
            echo "# TYPE memory_emergency_guard_restored_total counter"
            echo "memory_emergency_guard_restored_total ''${restored_total}"

            echo "# HELP memory_emergency_guard_trips_last_hour Emergency stops in the last hour — >=2 is the CHURN class (trip -> restore -> consumer re-wakes flm -> re-trip)"
            echo "# TYPE memory_emergency_guard_trips_last_hour gauge"
            echo "memory_emergency_guard_trips_last_hour ''${trips_last_hour}"

            echo "# HELP memory_emergency_guard_churn_mode 1 when trips_last_hour >= ${toString cfg.churnEscalationThreshold} — the Discord alert-fatigue gate: per-trip Gatus pings suppressed, the single 'Memory Guard Trip Churn' escalation alert carries the storm context instead"
            echo "# TYPE memory_emergency_guard_churn_mode gauge"
            echo "memory_emergency_guard_churn_mode ''${churn_mode}"

            echo "# HELP memory_emergency_guard_trips_this_boot Emergency stops since this boot started — the LOAD-BEARING signal (a high count means the guard is repeatedly rescuing the boot instead of one bounded event)"
            echo "# TYPE memory_emergency_guard_trips_this_boot gauge"
            echo "memory_emergency_guard_trips_this_boot ''${trips_this_boot}"

            echo "# HELP memory_emergency_guard_load_bearing 1 when trips_this_boot >= ${toString cfg.loadBearingTripsPerBoot} — the boot is in the structural-defect storm class (freeze-#7: 432 trips/boot); root-cause the driver, the guard is only containing it"
            echo "# TYPE memory_emergency_guard_load_bearing gauge"
            echo "memory_emergency_guard_load_bearing ''${load_bearing}"

            echo "# HELP memory_emergency_guard_sustained_storm 1 when trips_last_hour >= ${toString cfg.stormSustainedTripsPerHour} CONTINUOUSLY for >= ${toString cfg.stormSustainedSeconds}s, or trips_this_boot >= ${toString cfg.stormBootTripFallback} — the multi-hour slow-burn storm class (freeze #33-#37; distinct from the >=6/h churn spike and the per-boot load-bearing flip)"
            echo "# TYPE memory_emergency_guard_sustained_storm gauge"
            echo "memory_emergency_guard_sustained_storm ''${sustained_storm}"
            if [ "$storm_latch_epoch" -gt 0 ] 2>/dev/null; then
              echo "# HELP memory_emergency_guard_storm_latch_epoch_seconds When the current unbroken >= ${toString cfg.stormSustainedTripsPerHour}-trips/h stretch began (absent when not in a qualifying stretch)"
              echo "# TYPE memory_emergency_guard_storm_latch_epoch_seconds gauge"
              echo "memory_emergency_guard_storm_latch_epoch_seconds ''${storm_latch_epoch}"
            fi

            echo "# HELP memory_emergency_guard_zone_trips_last_hour Per-zone emergency stops in the last hour — which trip condition dominates the current storm (forensics without journal digs). Trips recorded before 2026-10-01 carry no zone and count only in the aggregate."
            echo "# TYPE memory_emergency_guard_zone_trips_last_hour gauge"
            echo "memory_emergency_guard_zone_trips_last_hour{zone=\"1\"} ''${zone1_lh}"
            echo "memory_emergency_guard_zone_trips_last_hour{zone=\"2\"} ''${zone2_lh}"
            echo "memory_emergency_guard_zone_trips_last_hour{zone=\"3\"} ''${zone3_lh}"
            echo "memory_emergency_guard_zone_trips_last_hour{zone=\"4\"} ''${zone4_lh}"
            echo "memory_emergency_guard_zone_trips_last_hour{zone=\"5\"} ''${zone5_lh}"
            echo "memory_emergency_guard_zone_trips_last_hour{zone=\"6\"} ''${zone6_lh}"

            echo "# HELP memory_emergency_guard_restore_capped 1 when the socket is down AND the daily restore budget is spent — restart requires manual action (systemctl start <socket>)"
            echo "# TYPE memory_emergency_guard_restore_capped gauge"
            echo "memory_emergency_guard_restore_capped ''${restore_capped}"

            echo "# HELP memory_emergency_guard_backup_starved 1 when backup-class churn units have been stopped longer than backupStarvationSeconds — the nightly pool receives are starving behind a sustained I/O storm (2026-09-26..28: three missed nights, zero re-arms)"
            echo "# TYPE memory_emergency_guard_backup_starved gauge"
            echo "memory_emergency_guard_backup_starved ''${backup_starved}"

            echo "# HELP memory_emergency_guard_backup_catchup_protected 1 while a starved-backup catch-up slot is active (backup units protected from trip stops)"
            echo "# TYPE memory_emergency_guard_backup_catchup_protected gauge"
            echo "memory_emergency_guard_backup_catchup_protected ''${backup_catchup_active}"

            echo "# HELP memory_emergency_guard_backup_catchup_slots_total Total starved-backup catch-up slots granted since first deploy"
            echo "# TYPE memory_emergency_guard_backup_catchup_slots_total counter"
            echo "memory_emergency_guard_backup_catchup_slots_total ''${backup_catchup_total}"

            echo "# HELP memory_emergency_guard_churn_rearms_total Total churn-unit re-arms performed after io-PSI drain since first deploy"
            echo "# TYPE memory_emergency_guard_churn_rearms_total counter"
            echo "memory_emergency_guard_churn_rearms_total ''${churn_rearm_total}"

            echo "# HELP memory_emergency_guard_zone1_trips_total Trips from Zone 1 (MemAvailable below absolute floor)"
            echo "# TYPE memory_emergency_guard_zone1_trips_total counter"
            echo "memory_emergency_guard_zone1_trips_total ''${zone1}"

            echo "# HELP memory_emergency_guard_zone2_trips_total Trips from Zone 2 (low MemAvailable AND full zram — the shmem-unevictable trap)"
            echo "# TYPE memory_emergency_guard_zone2_trips_total counter"
            echo "memory_emergency_guard_zone2_trips_total ''${zone2}"

            echo "# HELP memory_emergency_guard_zone3_trips_total Trips from Zone 3 (PSI thrash AND mostly-full zram)"
            echo "# TYPE memory_emergency_guard_zone3_trips_total counter"
            echo "memory_emergency_guard_zone3_trips_total ''${zone3}"

            echo "# HELP memory_emergency_guard_zone4_trips_total Trips from Zone 4 (sustained PSI avg60 stall)"
            echo "# TYPE memory_emergency_guard_zone4_trips_total counter"
            echo "memory_emergency_guard_zone4_trips_total ''${zone4}"

            echo "# HELP memory_emergency_guard_zone5_trips_total Trips from Zone 5 (episodic avg10 leaky bucket — the calibrated 2026-08-31 signature)"
            echo "# TYPE memory_emergency_guard_zone5_trips_total counter"
            echo "memory_emergency_guard_zone5_trips_total ''${zone5}"

            echo "# HELP memory_emergency_guard_zone6_trips_total Trips from Zone 6 (sustained I/O PSI stall with disk-busy corroboration — the crash #3 class)"
            echo "# TYPE memory_emergency_guard_zone6_trips_total counter"
            echo "memory_emergency_guard_zone6_trips_total ''${zone6}"

            echo "# HELP memory_emergency_guard_last_run_timestamp_seconds Epoch of this guard run — freshness signal; a frozen value means the guard is DEAD (node_exporter serves the stale textfile forever, so presence pats alone can never see guard death — the 2026-09-15 gap)"
            echo "# TYPE memory_emergency_guard_last_run_timestamp_seconds gauge"
            echo "memory_emergency_guard_last_run_timestamp_seconds ''${now}"

            if [ -n "$churn_ts_line" ]; then
              echo "# HELP memory_emergency_guard_churn_stopped_timestamp_seconds Epoch of the last trip action that stopped resumable I/O churn units (absent when no churn-stop window is active)"
              echo "# TYPE memory_emergency_guard_churn_stopped_timestamp_seconds gauge"
              echo "$churn_ts_line"
              echo "# HELP memory_emergency_guard_churn_units_stopped Churn units the guard actually stopped (were active pre-stop) at the last trip action, emitted while the io-drain window lasts — post-trip forensics as a prom read"
              echo "# TYPE memory_emergency_guard_churn_units_stopped gauge"
              # churn_block may be empty (epoch line only) — never fail the
              # emission on a no-op test
              # shellcheck disable=SC2015
              [ -n "$churn_block" ] && printf '%s\n' "$churn_block" || true
            fi

            echo "# HELP memory_emergency_guard_io_paused_groups Headless driver process groups currently SIGSTOPped by the Zone-6 action split (0 = no pause window active)"
            echo "# TYPE memory_emergency_guard_io_paused_groups gauge"
            echo "memory_emergency_guard_io_paused_groups ''${io_paused_groups}"
            if [ -n "$io_pause_ts_line" ]; then
              echo "# HELP memory_emergency_guard_io_pause_epoch_seconds Epoch of the first pause in the active Zone-6 pause window (absent when none)"
              echo "# TYPE memory_emergency_guard_io_pause_epoch_seconds gauge"
              echo "$io_pause_ts_line"
            fi
          } > "$TMP"
          mv "$TMP" "$OUT"
        '';
      };

      # Attribution capture at trap time: per-cgroup io.stat, top offenders,
      # D-state stacks. Spawned as a TRANSIENT unit on every trip action —
      # the guard's own cgroup reaps backgrounded children when this oneshot
      # exits, so the capture cannot simply be `&`-backgrounded here. Source
      # of truth: scripts/io-psi-forensics.sh (also a flake app for manual
      # runs, so the guard and the operator capture identically).
      ioPsiForensics = pkgs.writeShellApplication {
        name = "io-psi-forensics";
        runtimeInputs = [
          pkgs.coreutils
          pkgs.procps
          pkgs.gawk
          pkgs.gnugrep
          pkgs.findutils
          pkgs.systemd
        ];
        text = builtins.readFile ../../../scripts/io-psi-forensics.sh;
      };
    in
    {
      options.services.memory-emergency-guard = {
        enable = lib.mkEnableOption "Memory emergency guard: stops the socket-activated LLM backend when MemAvailable/zram enter the pre-freeze zone (2026-08-22 incident class)";

        checkInterval = lib.mkOption {
          type = lib.types.str;
          default = "30s";
          description = "Timer interval for the guard check. The 2026-08-22 05:49 freeze went from PSI-critical to kernel death in 17 s — the 60 s tick landed 2 s after the freeze; 30 s halves the blind window (a 64M oneshot is cheap to run twice as often)";
        };

        memAvailableThresholdPercent = lib.mkOption {
          type = lib.types.int;
          default = 10;
          description = "MemAvailable percentage below which the combined-threshold trip fires (requires zram fill above its threshold too)";
        };

        zramFillThresholdPercent = lib.mkOption {
          type = lib.types.int;
          default = 92;
          description = "zram fill percentage at or above which the combined-threshold trip fires (100% makes shmem unevictable — the flm model trap)";
        };

        absoluteMemAvailableThresholdPercent = lib.mkOption {
          type = lib.types.int;
          default = 5;
          description = "MemAvailable percentage below which the guard trips unconditionally (freeze imminent regardless of zram)";
        };

        psiSomeThresholdPercent = lib.mkOption {
          type = lib.types.int;
          default = 40;
          description = "PSI memory some avg10 stall percentage at or above which the Zone 3 thrash trip fires (requires zram fill above zramPsiFillThresholdPercent). 2026-08-22 05:49: gatus PSI-critical (some avg10 >50%) fired 17 s before the kernel froze while MemAvailable stayed >=10%";
        };

        zramPsiFillThresholdPercent = lib.mkOption {
          type = lib.types.int;
          default = 80;
          description = "zram fill percentage at or above which the Zone 3 thrash trip fires together with the PSI threshold (lower than the Zone 2 threshold: high PSI already proves the refault storm)";
        };

        psiSomeAvg60ThresholdPercent = lib.mkOption {
          type = lib.types.int;
          default = 50;
          description = "SUSTAINED PSI memory some avg60 stall percentage at or above which the Zone 4 trip fires ALONE (no zram/MemAvailable gate). CALIBRATION WARNING: the real 2026-08-31 16:34 freeze never lifted avg60 above ~4% (episodic avg10 collapse) — this zone covers slow-burn stalls only; the episodic class is Zone 5's psiEpisodeTripCount";
        };

        psiEpisodeTripCount = lib.mkOption {
          type = lib.types.int;
          default = 8;
          description = "Leaky-bucket episode count at which the Zone 5 episodic-stall trip fires: +1 per guard run with PSI some avg10 >= psiSomeThresholdPercent, -1 per clean run (floor 0), trip at this count. Default 8 = net 4 min of episode-runs within the decay horizon (~8 min at 30s cadence). CALIBRATED against 2026-08-31 boot -1: avg10 episodes recurred every few minutes for ~2 h while avg60 stayed <=4% — this, not any average, was the observable pre-freeze signal (first episode 14:56, freeze 16:34)";
        };

        ioPsiSomeAvg60ThresholdPercent = lib.mkOption {
          type = lib.types.int;
          default = 40;
          description = "SUSTAINED PSI io some avg60 stall percentage at or above which the Zone 6 trip fires (requires disk-busy corroboration unless unknown). The crash #3 class: a manual balance at 0% unalloc + zram 85% drove io PSI to ~99% and froze the kernel in 2.5 min while every memory gauge looked healthy";
        };

        churnEscalationThreshold = lib.mkOption {
          type = lib.types.int;
          default = 6;
          description = "Trips in the last hour at or above which memory_emergency_guard_churn_mode flips to 1: the DISCORD alert-fatigue gate (2026-09-14 Zone 6 storm — 14 trips paged ~every 10 min all day). In churn mode the per-trip 'Memory Emergency Guard' Gatus check goes quiet and a single 'Memory Guard Trip Churn' escalation alert carries the context instead (one Gatus episode = one message until the churn drains — a natural cooldown, not a timer). The sev1 desktop notify keeps its own >=2 threshold and is UNAFFECTED.";
        };

        loadBearingTripsPerBoot = lib.mkOption {
          type = lib.types.int;
          default = 10;
          description = "Trips since boot start at or above which memory_emergency_guard_load_bearing flips to 1: the 'guard is load-bearing, root-cause the storm' notify (2026-09-28 storm ran 432 trips/boot — a structural-defect alarm, not normal operation; steady-state boots see 0-3). Deliberately per-BOOT and well above churnEscalationThreshold: churn covers the hour-scale re-trip loop, this covers a whole boot of repeated containment.";
        };

        ioDiskBusyThresholdPercent = lib.mkOption {
          type = lib.types.int;
          default = 20;
          description = "Max per-disk busy percent (io_ticks delta vs the previous guard run) at or above which io PSI is treated as REAL for the Zone 6 trip. D-state tasks parked on dead automounts saturate io PSI with idle disks (the 2026-08-24 phantom-PSI class) — without this filter the guard would sacrifice flm on a phantom";
        };

        ioChurnUnits = lib.mkOption {
          type = lib.types.listOf lib.types.str;
          default = [
            "btrbk-root.service"
            "btrbk-data.service"
            "btrbk-pool.service"
            # Forgejo 8h subvol leg (staged-primary plan, 2026-09-18): same
            # stoppable-churn class — an interrupted receive self-heals on
            # the next 8h slot (own btrbk config, NOT btrbk-pool-clean's).
            "btrbk-forgejo.service"
            # Projects subvol leg (2026-11-14, band-80 day): same stoppable
            # class — with the admission band at 80 a send can legitimately
            # be mid-flight when a storm peaks; a guard stop wastes only the
            # partial send (next run self-heals, pool-clean heals the
            # receive side), while an unstoppably-running send feeds the
            # storm the stop list exists to cut.
            "btrbk-projects.service"
            "btrfs-balance-metadata.service"
            "btrfs-balance-data.service"
            # btrfs-scrub TEMPLATE INSTANCES (2026-09-29 scrub-stop phantom):
            # this list previously named the stray unit files the snapshots.nix
            # ExecStart override once landed on ("btrfs-scrub--",
            # "btrfs-scrub-data", "btrfs-scrub-mnt-pool") — files systemd
            # NEVER starts (the weekly timers pull the template instances
            # btrfs-scrub@-/@data/@mnt-pool), so every trip's scrub stop was a
            # silent no-op and the 2026-09-28 storm scrub read 5.9 TB AFTER
            # ~100 churn-stops. `systemctl stop` on the correctly-named
            # instance DOES stop the kernel-side scrub: the nixpkgs template
            # is Type=simple with ExecStop=btrfs-scrub-maybe-cancel (runs
            # `btrfs scrub cancel %f`) — killing the CLI waiter alone would
            # NOT stop it. A guard-side cancel is impossible here without
            # CAP_SYS_ADMIN (BTRFS_IOC_SCRUB_CANCEL), deliberately not added.
            # These instances are EXCLUDED from the re-arm (btrfs scrub has
            # NO resume — a restart re-reads from byte 0; that stop→re-arm
            # cycle was the freeze-#7 restart loop), so a guard-killed scrub
            # stays dead until its own weekly timer window.
            "btrfs-scrub@-.service"
            "btrfs-scrub@data.service"
            "btrfs-scrub@mnt-pool.service"
            # The /mnt/hot instance joined autoScrub on 2026-10-28 and was
            # never listed: on 2026-11-29 it was the scrub this list could
            # not name.
            "btrfs-scrub@mnt-hot.service"
            # Per-boot RECOVERY READERS (freeze-6 rule (b), 2026-09-18 —
            # landed 2026-10-13 after the freeze-28 report re-verified the
            # rule had sat unlanded for six weeks): both units re-fire into
            # EVERY post-crash boot (crush-hot-db-migrate's find walk over
            # ~/projects + the migrate; discordsync-db-heal's sqlite
            # integrity check) and re-fueled the recovery storm in 7
            # documented post-crash boots (freezes #6, #13, #14, #20, #22,
            # #25, #28) while sitting OUTSIDE the churn list — Zone 6
            # structurally blind to the exact readers it needed to stop.
            # Both are resumable/next-run-converges, so the re-arm path
            # finishes them once io PSI drains (NOT btrfs-scrub@-style
            # no-resume exclusions).
            "crush-hot-db-migrate.service"
            "discordsync-db-heal.service"
            # The InboxClean dashboard left this list on 2026-11-27 for
            # ioPause.cgroupPatterns: every entry here is stopped by EVERY
            # trip action whether or not it moves data (rationale there).
          ];
          description = "Resumable I/O churn units stopped on ANY trip (Zone 6's real mitigation: crash #3 was stacked full-disk readers). RE-ARMED (systemctl start, best-effort) by the guard once sustained io PSI drains under the trip threshold — without the re-arm a mid-receive stop pushed the nightly btrbk send a full +24h (the timer had already fired), and a second storm in the 3-day freshness window FAILED the backup check (2026-09-16 23:00 trip #299 class). btrfs-scrub@* instances are deliberately NOT re-armed: btrfs scrub has no resume, so restarting one re-reads the whole filesystem (the freeze-#7 restart loop) — they stay dead until their own weekly timer window. Each unit's own pre-start guards decide whether it is safe to run; an interrupted receive is healed by btrbk-pool-clean. Stopping an inactive unit is a no-op";
        };

        backupUnits = lib.mkOption {
          type = lib.types.listOf lib.types.str;
          default = [
            "btrbk-root.service"
            "btrbk-data.service"
            "btrbk-pool.service"
            "btrbk-forgejo.service"
            # Projects subvol leg (2026-11-14): the 6/6-night admission
            # refusal streak (Nov 8-13, 40-87% storm nights) starved this
            # leg with NO catch-up path — enrolled so the starvation slot
            # pairs with the raised admission band as the automatic
            # calm-window catch-up (io avg60 <50 slot + avg10 <80 gate).
            "btrbk-projects.service"
          ];
          description = "Backup-class churn units: stopped on trip like the other ioChurnUnits, but additionally tracked for starvation. When a sustained I/O storm keeps them stopped past backupStarvationSeconds (the 2026-09-26..28 class: multi-day Zone-6 trips, zero re-arms, three missed nightly pool receives), the guard grants a bounded catch-up slot — the units are started once io PSI drains under backupCatchupResumePercent and are protected from trip stops for backupCatchupProtectSeconds. An interrupted btrbk send self-heals incrementally on the next run";
        };

        backupStarvationSeconds = lib.mkOption {
          type = lib.types.int;
          default = 21600;
          description = "Seconds a backup-class churn unit may stay guard-stopped before backup_starved flips to 1 and a catch-up slot becomes grantable. 6h default: the nightly btrbk cadence means one starved day = one missed pool receive; three days = a failed freshness window";
        };

        backupCatchupResumePercent = lib.mkOption {
          type = lib.types.int;
          default = 50;
          description = "io PSI some avg60 below which a starved-backup catch-up slot may be granted. Deliberately HIGHER (more permissive) than the full re-arm threshold (ioPsiSomeAvg60ThresholdPercent, 40): backups are allowed to resume into a mild storm rather than starve — but never into the extreme band at or above this bar, where adding a full-disk reader risks the crash #3 livelock";
        };

        backupCatchupProtectSeconds = lib.mkOption {
          type = lib.types.int;
          default = 900;
          description = "Length of a starved-backup catch-up slot: while active, trip actions KEEP the backup units running (they are skipped in the churn stop). After expiry the normal rules resume — a still-storming box re-stops them at the next action and the starvation clock restarts, bounding the slot to once per starvation window";
        };

        verboseLogIntervalSeconds = lib.mkOption {
          type = lib.types.int;
          default = 600;
          description = "Minimum seconds between two log lines from the SAME verbose steady-state branch (cooldown-active, restore-capped). They used to log on every 30 s run — live 2026-09-27 22:58-23:00 the restore-capped line fired every 30 s straight. Action/transition lines (trips, restores, re-arms, catch-up grants) always log immediately";
        };

        actionCooldownSeconds = lib.mkOption {
          type = lib.types.int;
          default = 600;
          description = "Minimum seconds between two emergency stop actions (prevents flapping while pressure drains)";
        };

        maxRestoresPerDay = lib.mkOption {
          type = lib.types.int;
          default = 3;
          description = "Daily budget of sacrifice-socket restores. Every restore re-arms the 21.6 GB flm cold load, and the 2026-09-02 re-wake loop (trip -> restore -> enricher/PMA reconnect -> re-trip within ~40 min) turned unlimited self-healing into an I/O churn engine. Past the cap the socket STAYS DOWN (restore_capped metric = 1) and restart becomes a manual human action; 0 disables the cap";
        };

        sacrificeUnits = lib.mkOption {
          type = lib.types.listOf lib.types.str;
          default = [
            "fastflowlm@*.service"
            "fastflowlm.service"
          ];
          description = "Units stopped when the guard trips. Must be self-healing (socket-activated or auto-restarting) — stopping them must degrade, not break";
        };

        socketUnits = lib.mkOption {
          type = lib.types.listOf lib.types.str;
          default = [ "fastflowlm.socket" ];
          description = "Activation sockets stopped when the guard trips and restored once memory recovers. Without this the socket keeps accepting: every trip's own gatus alerts woke the PapDashboard LLM enricher, which re-connected to flm and cold-loaded 21.6 GB into a zram-full machine (the 2026-08-22 05:49 feedback loop)";
        };

        restoreMemAvailableThresholdPercent = lib.mkOption {
          type = lib.types.int;
          default = 15;
          description = "MemAvailable percentage at or above which (plus the PSI/episode restore margins and the elapsed cooldown) the sacrifice sockets are started again. zram fill is deliberately NOT a restore gate — stopping the sacrifice cannot drain zram (its pages belong to other processes), so a zram-gated restore locks the socket down long after the emergency has passed (2026-09-02 lockout)";
        };

        restorePsiSomeThresholdPercent = lib.mkOption {
          type = lib.types.int;
          default = 5;
          description = "PSI some avg10 percentage below which the sacrifice sockets may be restored";
        };

        restorePsiSomeAvg60ThresholdPercent = lib.mkOption {
          type = lib.types.int;
          default = 10;
          description = "PSI some avg60 percentage below which the sacrifice sockets may be restored (the sustained-stall axis must have fully drained — restoring into a lingering avg60 stall would immediately re-trip)";
        };

        restoreIoSomeAvg60ThresholdPercent = lib.mkOption {
          type = lib.types.int;
          default = 20;
          description = "PSI io some avg60 percentage below which the sacrifice sockets may be restored. 2026-10-25 budget-burn class: the restore gate was MEMORY-blind — during a sustained Zone 6 io storm (the dominant trip zone, 4188 of 4331 trips) the memory margins recover within minutes, so the socket restored straight INTO the storm, the 21.6 GB flm cold load re-tripped Zone 6, and the daily budget burned before noon (capped 3/3 by 12:34Z; every LLM consumer 503 until a manual restart). Deliberately HALF the Zone 6 trip bar (ioPsiSomeAvg60ThresholdPercent, 40): the cold load is the heaviest single io burst on the machine, so its re-activation needs real calm, not merely below-trip-bar — the same strict-restore-margin doctrine as the memory axis (restore 10 vs trip 50). The churn re-arm (40) stays deliberately more permissive: btrbk sends carry their own containment (MemoryHigh + OOMScoreAdjust), the flm cold load has none. Fail-closed on unreadable PSI (-1), like every other restore gate";
        };

        ioActionCooldownSeconds = lib.mkOption {
          type = lib.types.int;
          default = 150;
          description = "Zone-6-only cooldown between emergency actions. IO storms re-trip at cooldown pace and the 600 s memory cadence left 450 s of uncontained storm per cycle (2026-10-28: trips at exactly 600 s spacing while system.slice wrote 19-52 GB per window). The IO action is resumable (SIGSTOP), so a tighter re-arm is safe";
        };

        stormSustainedTripsPerHour = lib.mkOption {
          type = lib.types.int;
          default = 2;
          description = "Sustained-storm latch bar (2026-10-28 §7.1c): trips_last_hour at or above this CONTINUOUSLY for stormSustainedSeconds latches sustained_storm=1. Census floor of the documented storm band (freeze #33-#37 ran 1.3-11.7 trips/h); single bursts never hold 2 h";
        };

        stormSustainedSeconds = lib.mkOption {
          type = lib.types.int;
          default = 7200;
          description = "Hours-scale sustainment required before the storm latch flips (the churn alert covers hour-scale spikes; this covers the multi-hour slow burn)";
        };

        stormBootTripFallback = lib.mkOption {
          type = lib.types.int;
          default = 20;
          description = "Per-boot total that latches sustained_storm regardless of hourly rhythm — a 20-trip boot is structural even if the hourly buckets oscillate under the sustained bar";
        };

        memoryKill = {
          enable = lib.mkEnableOption "Memory-zone trips SIGKILL the largest leaf unit cgroup (memory.current + memory.swap.current) — the 2026-12-20 incident class: one bash in an SSH session scope reached 130 GB while every socket/sacrifice list was empty and the box sat in reclaim livelock for 40 minutes";
          minTargetGiB = lib.mkOption {
            type = lib.types.ints.unsigned;
            default = 8;
            description = "Minimum total memory+swap charge (GiB) of the largest leaf unit cgroup before the memory kill acts; a smaller biggest cgroup is not worth a SIGKILL at a floor breach";
          };
          minIntervalSeconds = lib.mkOption {
            type = lib.types.ints.unsigned;
            default = 60;
            description = "Minimum seconds between two largest-cgroup kills (independent of the 600 s socket/sacrifice action cooldown: freeing a floor-breaching cgroup must not wait 10 minutes, but a chain of kills inside one 30 s tick must not happen)";
          };
          protectUnits = lib.mkOption {
            type = lib.types.listOf lib.types.str;
            default = [
              "sshd.service"
              "systemd-journald.service"
              "systemd-logind.service"
              "dbus-broker.service"
              "systemd-udevd.service"
              "systemd-oomd.service"
              "watchdogd.service"
              "memory-emergency-guard.service"
              "sev1-escalation.service"
              "niri.service"
              "dms.service"
              "pipewire.service"
              "wireplumber.service"
              "pipewire-pulse.service"
              "polkit-gnome.service"
              "credentials-store.service"
            ];
            description = "Leaf unit names the largest-cgroup memory kill must never select (control plane + desktop shell). The user manager (user@*.service) and all slices are excluded structurally.";
          };
          reboot = {
            enable = lib.mkEnableOption "Last-resort reboot when MemAvailable stays below the absolute floor with swap exhausted for reboot.afterSeconds (2026-12-20 incident: the box sat 40 minutes in reclaim livelock because the hardware WDT was kept fed and watchdogd's meminfo reboot is disabled on hosts with swap). Requests a GRACEFUL reboot (`systemctl reboot --no-block`; owner ruling 2026-12-20: graceful preferred if possible); only a failed graceful request falls back to `systemctl reboot --force` immediately, and systemd's own reboot.target JobTimeoutSec/JobTimeoutAction=reboot-force is the built-in last resort if the orderly shutdown hangs";
            afterSeconds = lib.mkOption {
              type = lib.types.ints.between 1 86400;
              default = 120;
              description = "Seconds the below-floor + swap-exhausted condition must persist continuously before the graceful reboot request fires";
            };
            swapFreePercent = lib.mkOption {
              type = lib.types.ints.between 0 100;
              default = 2;
              description = "SwapFree percent at or below which swap counts as exhausted for the reboot escalation";
            };
          };
        };

        ioPause = {
          enable = lib.mkEnableOption "Zone-6 action split (2026-10-28 §7.1a): IO-class trips SIGSTOP headless driver trees instead of stopping the LLM sockets — the socket stop was the wrong tool 4x proven (freezes #24, #25, 2026-10-27 x2: memory healthy, sockets dead, storm untouched). Honors the 2026-10-07 SIGSTOP-license revocation by construction: a process group is only pausable when NO member holds a controlling TTY (tty_nr == 0 for every member), so owner interactive work is structurally unpausable";
          cgroupPatterns = lib.mkOption {
            type = lib.types.listOf lib.types.str;
            default = [
              "nix-daemon.service"
              "tq-agent-pool.service"
              "session-"
              "monitor365-server.service"
              "app.slice/run-"
              "llama-chat.service"
              "system-health-metrics.service"
              "crm-server.service"
              "inboxclean-web.service"
            ];
            description = "Substring patterns selecting the cgroups whose process groups are eligible for the Zone-6 pause. Selection (rewritten 2026-11-26): at each trip the guard samples every cgroup's io.stat twice (sampleSeconds apart); a cgroup is a driver when its delta is at least minDriverRateMB and at least minDriverTopSharePercent of the largest mover in that sample, its path contains one of these patterns, and it is not a *.slice; the headless process groups of the drivers are SIGSTOPped. Until 2026-11-26 the selection ranked by lifetime bytes and never resolved a cgroup.procs file, so no trip ever paused anything. headless agent session scopes + build daemons by default; the never-PTY invariant is the hard safety layer on top. monitor365-server + app.slice run-*.scope added 2026-10-31 from the freeze-#38 census: 373 whole-boot NO-eligible trips while the attribution named monitor365-server (+13.2 GB windows), and agent sessions live under app.slice/run-*.scope where the session- pattern never matched. llama-chat.service added 2026-11-03 from the freeze #39/#40/#43 chain: 5 consecutive storm boots printed NO eligible headless tree matched while llama-chat cold-loaded 23.4 GB off the QLC and held ~25 GB resident with a 41.7 GB VM — the exact driver the pause could not reach (llama-chat is config-disabled the same day; this pattern is the re-enable-day guard so a future enablement can never cold-load into a storm uncontested). llama-vlm-cap.service (dropped 2026-12-13 with the server) + system-health-metrics.service + crm-server.service added 2026-11-17 from the freeze-#56 census: the DISARMED condition stayed latched from Nov 7 21:22 through freezes #52-#56 (io-pause-nomatch.fired epoch; the 2307-streak was inherited 58 s into the Nov 15 boot because the count file survives reboots, and 2811 was live on the Nov 17 recovery boot) while the final-hour top readers — llama-vlm-cap 9 G x2, system-health-metrics 4.4-6.7 G per sweep x12, crm-server by-phone 2 rps — all sat outside every pattern (the third #38-class blind-list repeat). inboxclean-web.service added 2026-11-27, moved here from ioChurnUnits, where it had been enrolled on 2026-10-23 as the top unit reader of the 2026-10-20..23 storm (+13-26 GB per 10-min window: every page load rescanned a 1.5 GB SQLite on the HDD pool and the poller re-fired the moment the previous query was canceled). A churn unit is stopped by EVERY trip action whether or not it moves data, and each stop took the dashboard's :8099 listener with it (plain web service, no socket unit), so the InboxClean Gatus checks paged on guard stops: from 2026-11-26 06:38 to 2026-11-27 02:12 the zone-6 escalation stopped it 25 times (7.2 h down, 36 percent of the window) while none of the 135 IO-TOP samples of that window named it as a mover. As a pattern it is paused only when the trip sample measures it as a driver (one process group, never behind a TTY) and its listening socket stays open";
          };
          maxPauseGroups = lib.mkOption {
            type = lib.types.int;
            default = 8;
            description = "Hard cap on simultaneously paused process groups per storm";
          };
          sampleSeconds = lib.mkOption {
            type = lib.types.ints.unsigned;
            default = 3;
            description = "Width of the two-sample cgroup io.stat window taken at each trip action. The delta between the two samples is the only basis for a pause (what moves data NOW); the delta against the previous action's snapshot can be hours old on the first trip of a storm and would freeze an idle lifetime heavyweight";
          };
          minDriverRateMB = lib.mkOption {
            type = lib.types.ints.unsigned;
            default = 8;
            description = "Minimum read+write rate (MB/s across the trip sample) for a cgroup to count as a storm driver. Below it the pressure has no attributable writer (device-level wedging, fsync storms), which no pause sheds; the 2026-11-25 cuts wrote 12-37 MB/s of small synchronous writes";
          };
          minDriverTopSharePercent = lib.mkOption {
            type = lib.types.ints.between 1 100;
            default = 25;
            description = "A driver must also move at least this share of the largest mover in the trip sample, so a pattern cgroup doing incidental I/O beside a 4x larger writer is a bystander, not a driver, and stays running";
          };
          calmSeconds = lib.mkOption {
            type = lib.types.int;
            default = 600;
            description = "Seconds of sustained io PSI some avg60 below restoreIoSomeAvg60ThresholdPercent required before paused trees are SIGCONTinued";
          };
          maxPausedSeconds = lib.mkOption {
            type = lib.types.int;
            default = 3600;
            description = "Safety cap: paused trees are ALWAYS resumed (with a WARN) after this many seconds, calm or not — a tree must never stay frozen unattended";
          };
          disarmedEscalationThreshold = lib.mkOption {
            type = lib.types.int;
            default = 3;
            description = "Consecutive zone-6 IO-PAUSE trips that matched NO pausable tree at which the DISARMED condition fires (freeze #40 class: 587 guard lines #5328→#5791 ALL no-match while PSI ~97% and the promised 'escalation arms after 3 such trips' never existed — the action was structurally disarmed for the whole storm with zero escalation). At the threshold the guard raises its own distinct condition (journal SEV1 line + memory_emergency_guard_io_pause_disarmed metric feeding the sev1 bridge); a matching pause resets the streak.";
          };
        };
      };

      config = lib.mkIf cfg.enable {
        # scripts/deploy.sh's trip-recency gate reads this guard's last-trip
        # file as its first evidence (deploy_trip_recency_gate, 2026-11-29:
        # three deploys were refused by the 15 s journal read timing out on a
        # loaded box while the real answer sat in the file). Pin the literal
        # on both sides: a renamed state dir must fail eval here instead of
        # silently sending every deploy through the journal fallback.
        assertions = [
          {
            assertion = lib.hasInfix ''local last_trip_file="''${1:-${stateDir}/last-trip}"'' (
              builtins.readFile ../../../scripts/deploy.sh
            );
            message = "memory-emergency-guard.nix: scripts/deploy.sh's trip-recency gate must read ${stateDir}/last-trip (LAST_TRIP_FILE here); the literal drifted";
          }
        ];

        systemd = {
          tmpfiles.rules = [
            (mkStateDir textfileDir "1777" "nobody" "nogroup")
            # Root-side retention backstop (freeze-13 finding 9, 2026-10-14):
            # the capture-time KEEP-newest prune in the script only ever runs
            # as the guard's root transient, and the pre-fix pile (2,915
            # root-owned bundles since 09-14) is unremovable by user-space
            # captures. The daily systemd-tmpfiles-clean pass ages the
            # bundles out at the OS level regardless of who runs the next
            # capture.
            "R /var/tmp/io-psi-forensics-* - - - 30d"
          ];

          services.memory-emergency-guard = {
            description = "Memory emergency guard: sacrifice FastFlowLM before the thrash-freeze cliff (MemAvailable/zram thresholds)";
            inherit onFailure;
            serviceConfig = lib.mkMerge [
              (harden {
                MemoryMax = "64M";
                # The textfile dir is a sticky 1777 shared directory. A stale
                # .prom owned by another user (e.g. a manual test run as the
                # desktop user) makes the atomic rename-over fail with EPERM
                # under an empty CapabilityBoundingSet — which would kill the
                # guard exactly when it is most needed. CAP_FOWNER +
                # CAP_DAC_OVERRIDE let the guard reclaim the file (same
                # pattern as bank-sync/buildcache textfile writers).
                CapabilityBoundingSet = "CAP_FOWNER CAP_DAC_OVERRIDE";
              })
              (serviceOneshotDefaults { })
              {
                Type = "oneshot";
                StateDirectory = "memory-emergency-guard";
                ExecStart = lib.getExe guardScript;
                ReadWritePaths = [ textfileDir ];
                # systemctl stop talks to PID 1 via /run/systemd/private —
                # works under harden{} (system-health collector precedent).
              }
            ];
          };

          timers.memory-emergency-guard = {
            description = "Run the memory emergency guard check";
            wantedBy = [ "timers.target" ];
            timerConfig = {
              OnBootSec = "2min";
              OnUnitActiveSec = cfg.checkInterval;
            };
          };

        };
      };
    };
}
