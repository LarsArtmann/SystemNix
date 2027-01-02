#!/usr/bin/env bash
set -euo pipefail

# Persist the FULL deploy + smoke output (2026-08-31: an unexplained transient
# smoke FAIL could not be root-caused afterwards because the middle of every
# run was lost to scrollback). tee keeps stdout on the terminal AND in the log;
# 30d retention. Command substitutions (nh_output capture below) are unaffected
# by the redirect — they read their own pipes.
DEPLOY_LOG_DIR=/var/log/systemnix-deploys
sudo mkdir -p "$DEPLOY_LOG_DIR"
DEPLOY_LOG_FILE="$DEPLOY_LOG_DIR/$(date +%Y-%m-%d_%H-%M-%S).log"
exec > >(sudo tee -a "$DEPLOY_LOG_FILE") 2>&1
sudo find "$DEPLOY_LOG_DIR" -type f -mtime +30 -delete 2>/dev/null || true

# Exit-path recording (2026-09-02, deploy round 7 died silently and was never
# root-caused): the tee above persists OUTPUT but not the OUTCOME — a log
# ending mid-line is indistinguishable from a successful one. On EVERY exit
# path append a structured final line to the log AND the systemd journal
# (query: journalctl -t systemnix-deploy), plus a 30-line context tail so a
# post-mortem never depends on the terminal that died. Best-effort: the trap
# itself must never mask the original exit code.
#
# "code=0" is not a verdict (2026-12-12, two runs): when the `sudo tee` above
# stops reading, the next write raises SIGPIPE, bash dies on it and hands its
# EXIT trap a status of 0 — the log then reads "deploy exited code=0" for a
# run that stopped mid-battery with no summary and no switch (2026-12-11
# 22:58 and 2026-12-12 21:23, both inside §11; reproduced on a scratch script:
# a dead reader leaves an EXIT trap reporting 0 while the outer status is 141).
# Two defences: a PIPE trap so the shell survives the write and the death is
# recorded, and an end marker so a 0 without it is reported as UNFINISHED.
DEPLOY_LOG_BROKEN=0
DEPLOY_REACHED_END=0
trap 'DEPLOY_LOG_BROKEN=1' PIPE
deploy_exit_record() {
  local code=$?
  # SC2155: declare and assign separately — a single `local x="$(cmd)"`
  # masks the command's exit status with `local`'s.
  local summary
  if [ "$code" -eq 0 ] && [ "$DEPLOY_REACHED_END" -eq 0 ]; then
    # No verdict was reached, so 0 is not a success: either the log writer
    # died (SIGPIPE) or the shell was signalled mid-run. Report it as what it
    # is and exit non-zero, so no caller reads a truncated run as a deploy.
    code=70
    summary="deploy UNFINISHED code=$code at $(date '+%F %T') after ${SECONDS}s (no end-of-script marker: the log writer stopped reading or the shell was signalled mid-run — a SIGPIPE death reports 0 through this trap; log: $DEPLOY_LOG_FILE)"
  elif [ "$DEPLOY_LOG_BROKEN" -eq 1 ]; then
    summary="deploy exited code=$code at $(date '+%F %T') after ${SECONDS}s (the log writer died during the run, so this log's middle may be incomplete; log: $DEPLOY_LOG_FILE)"
  else
    summary="deploy exited code=$code at $(date '+%F %T') after ${SECONDS}s (log: $DEPLOY_LOG_FILE)"
  fi
  echo "$summary" | sudo tee -a "$DEPLOY_LOG_FILE" >/dev/null 2>&1 || true
  printf '%s\n' "$summary" | timeout 10 sudo systemd-cat -t systemnix-deploy 2>/dev/null || true
  tail -n 30 "$DEPLOY_LOG_FILE" 2>/dev/null | timeout 10 sudo systemd-cat -t systemnix-deploy-tail 2>/dev/null || true
  exit "$code"
}
trap deploy_exit_record EXIT

# Bounded provisioner restart (2026-10-17: netbird-evox2-login's ExecStart
# polls `netbird status` with no retry limit — a management-plane outage
# (pbx-side 502) blocked a deploy's `sudo systemctl restart` for 27 min).
# timeout SIGTERMs sudo only; the start job keeps running in systemd, so a
# slow unit still converges in the background — only the deploy stops
# waiting. rc 124 (timeout) warns with the journal pointer; every other
# failure stays silent (the old `|| true` semantics: provisioner re-runs
# converge, units self-report via their own monitoring). Several units in one
# call restart in ONE systemctl transaction, so a service that Requires= two
# of them is bounced once, not twice; a trailing numeric argument is the budget.
deploy_restart() {
  (($#)) || return 0
  local rc=0 unit
  local units=("$@") args=()
  local budget="${units[-1]}"
  if [[ "$budget" =~ ^[0-9]+$ ]]; then unset 'units[-1]'; else budget=120; fi
  for unit in "${units[@]}"; do args+=("$unit.service"); done
  timeout "$budget" sudo systemctl restart "${args[@]}" 2>/dev/null || rc=$?
  if [ "$rc" -eq 124 ]; then
    echo "⚠ ${args[*]} not active after ${budget}s — still converging in the background; check: journalctl -u ${args[0]} -n 30"
  fi
  return 0
}

# MediaAtlas provisioner batch (2026-11-25). media-atlas.service Requires=
# both key provisioners, so systemd restarts the hub as a dependent of EVERY
# separate `systemctl restart` of either one. The loop restarted them ~5s
# apart: the second stop landed during the first start's multi-minute
# journal replay, where the hub does not observe SIGTERM, systemd burned
# its 90s stop timeout, SIGKILLed the hub and the replay began again from
# zero (2026-11-24 21:43:31-21:54:03 — 10.5 min down, gatus "MediaAtlas map
# plate" paged; same kill shape 11-20 23:13 and 11-23 05:07). One
# transaction bounces the hub once (systemd 262 probe: two transactions
# restarted a unit that Requires= both TWICE, one transaction restarted it
# once). Same per-unit is-enabled gate as the loop. The inbound hub-key
# provisioner left the batch on 2026-12-04 (retired with the hub API key;
# the hub logs in by session now).
restart_media_atlas_provisioners() {
  local provisioner units=()
  for provisioner in immich-api-key-provision media-atlas-pg-ro; do
    if timeout 10 systemctl is-enabled --quiet "$provisioner.service" 2>/dev/null; then
      units+=("$provisioner")
    fi
  done
  if [ "${#units[@]}" -gt 0 ]; then
    echo "Restarting provisioners (one transaction): ${units[*]}"
    deploy_restart "${units[@]}"
  fi
}

# Polkit agent heal (2026-12-16; verdict rewritten 2026-12-17). A desktop
# session needs a registered authentication agent, and the one this tree
# declares is polkit-gnome.service (home-manager; the unit named in
# /etc/systemnix/polkit-agent-unit). polkit-gnome exits when polkitd refuses
# its registration, and polkitd keeps refusing "an authentication agent
# already exists for the given subject" while a registration of a process
# that is gone stays behind; a polkitd restart is what drops it. So: with a
# graphical session active and the declared agent unit not active
# (scripts/lib/polkit-agent.sh, the verdict the collector and the battery
# share), restart polkitd and the agent unit. Idempotent, and a no-op without
# a graphical session. The first version of this heal read a session-bus
# name that no libpolkit-agent agent owns, so it fired at every deploy with a
# desktop and restarted a healthy polkitd (2026-12-16 22:30). The post-deploy
# battery's polkit leg reads the result.
polkit_agent_heal() {
  # shellcheck source=scripts/lib/polkit-agent.sh disable=SC1091
  source "$PWD/scripts/lib/polkit-agent.sh"
  local runtime uid state unit detail
  local found=0
  for runtime in /run/user/[0-9]*; do
    [ -S "$runtime/bus" ] || continue
    uid="$(basename "$runtime")"
    polkit_agent_state "$runtime"
    state="$POLKIT_AGENT_STATE"
    unit="$POLKIT_AGENT_UNIT"
    detail="$POLKIT_AGENT_DETAIL"
    case "$state" in
    no-session | error) continue ;;
    owned)
      found=1
      echo "✓ Polkit agent registered (uid $uid: $unit active)"
      ;;
    undeclared)
      found=1
      echo "⚠ Polkit agent: uid $uid has a graphical session and /etc/systemnix/polkit-agent-unit names no unit — nothing to heal; GUI auth prompts depend on an agent nobody declared"
      ;;
    unowned)
      found=1
      echo "⚠ Polkit agent not running on uid $uid ($detail) — restarting polkit.service to drop a dead registration, then the agent unit"
      sudo systemctl restart polkit.service 2>/dev/null || true
      sleep 2
      XDG_RUNTIME_DIR="$runtime" systemctl --user restart "$unit" 2>/dev/null ||
        echo "  (no $unit in this user manager)"
      sleep 2
      polkit_agent_state "$runtime"
      if [ "$POLKIT_AGENT_STATE" = owned ]; then
        echo "✓ Polkit agent healed (uid $uid: $unit active)"
      else
        echo "⚠ Polkit agent still not running after the heal (uid $uid: $POLKIT_AGENT_DETAIL) — GUI auth prompts have no agent until a re-login"
      fi
      ;;
    esac
  done
  if [ "$found" -eq 0 ]; then
    echo "- Polkit agent: no graphical session, nothing to heal"
  fi
  return 0
}

# Phase timing (2026-10-17): "why does the deploy take so long" was
# unanswerable from scrollback — the build itself was 11s while the pipeline
# around it ate minutes. Every major boundary now prints elapsed-phase /
# total wall seconds so the next optimization targets measurements, not
# vibes. Phase boundaries only (sub-steps keep their own === headers).
PHASE_LAST=$SECONDS
phase() {
  echo "=== $1 (+$((SECONDS - PHASE_LAST))s phase / ${SECONDS}s total) ==="
  PHASE_LAST=$SECONDS
}

# Concurrent-deploy guard (T13, 2026-09-04): flock BEFORE any build or check
# runs. Two overlapping deploys double the build I/O and the loser dies at the
# switch step (exit 11, "Could not acquire lock") after minutes of wasted
# work — this turns that race into a clean, immediate abort. The lock file
# lives on /tmp (tmpfs): it vanishes on reboot (no stale-lock class), and
# flock itself is released by the kernel the moment the holder exits — even
# on crash or SIGKILL — so a dead deploy can never wedge the next one. The
# holder PID is recorded for diagnostics, and the abort path below verifies
# that record live (liveness + name + command + elapsed) and asks the kernel
# for the real fd holder, since the record can be stale (append-open lines)
# or beaten by fd inheritance (children like nh/nix/sudo keep the lock alive
# after the recorded process is gone).
deploy_lock=/tmp/.systemnix-deploy.lock
# Stale-lock self-heal (2026-11-14, funnel-closeout §f16): fs.protected_regular=1
# makes root's `exec 9>>` FAIL with EACCES when the lock file is owned by a
# non-root user in sticky /tmp (a non-sudo probe once created it, and two
# deploys died before any check ran). Heal ONLY when the file provably has no
# live holder: no /proc fd table points at it, every recorded holder PID is
# dead, and the file is older than the acquire grace window — otherwise the
# unlink could split the flock onto a fresh inode and admit a concurrent
# deploy beside a live one.
if [ -e "$deploy_lock" ] && [ "$(id -u)" = "0" ] && [ ! -O "$deploy_lock" ]; then
  foreign_lock_live=""
  for proc_dir in /proc/[0-9]*; do
    foreign_pid=${proc_dir##*/}
    if [ "$foreign_pid" = "$$" ]; then continue; fi
    for fd_link in "$proc_dir"/fd/*; do
      if [ "$(readlink "$fd_link" 2>/dev/null)" = "$deploy_lock" ]; then
        foreign_lock_live="$foreign_lock_live $foreign_pid"
        break
      fi
    done
  done
  for recorded_pid in $(cat "$deploy_lock" 2>/dev/null || true); do
    case "$recorded_pid" in *[!0-9]*) continue ;; esac
    if ps -o pid= -p "$recorded_pid" >/dev/null 2>&1; then
      foreign_lock_live="$foreign_lock_live $recorded_pid"
    fi
  done
  foreign_age=$(($(date +%s) - $(stat -c %Y "$deploy_lock")))
  if [ -z "$foreign_lock_live" ] && [ "$foreign_age" -gt 300 ]; then
    echo "self-heal: stale foreign-owned lock (age ${foreign_age}s, no live holder, fs.protected_regular) — unlinking"
    rm -f -- "$deploy_lock"
  fi
  if [ -e "$deploy_lock" ]; then
    echo "❌ Lock $deploy_lock is foreign-owned and live-or-young (fs.protected_regular blocks root's reopen)."
    echo "   Holders:[$foreign_lock_live] age:${foreign_age}s. Wait it out; if you have verified no holder:"
    echo "   sudo rm -- '$deploy_lock'"
    exit 14
  fi
fi
# Open in APPEND mode: `>` (O_TRUNC) would wipe the holder's recorded PID
# before flock even runs, so the abort message always showed an empty PID.
# A non-root runner facing an unwritable lock (root-owned since the root-run
# deploy of 2026-12-16 23:30) would die here with a bare Permission denied;
# say exactly what it is and who can fix it first (the mirror case of the
# self-heal above, which only helps a root runner).
if [ -e "$deploy_lock" ] && [ ! -w "$deploy_lock" ]; then
  nonroot_live=""
  for proc_dir in /proc/[0-9]*; do
    holder_pid=${proc_dir##*/}
    if [ "$holder_pid" = "$$" ]; then continue; fi
    for fd_link in "$proc_dir"/fd/*; do
      if [ "$(readlink "$fd_link" 2>/dev/null)" = "$deploy_lock" ]; then
        nonroot_live="$nonroot_live $holder_pid"
        break
      fi
    done
  done
  if [ -z "$nonroot_live" ]; then
    echo "❌ Lock $deploy_lock is unwritable for uid $(id -u) (owner: $(stat -c %U "$deploy_lock")) and NO process holds it — a stale lock from a higher-privilege run."
    echo "   Fix (needs root, one command): sudo rm -- '$deploy_lock'"
    exit 14
  fi
fi
exec 9>>"$deploy_lock"
if ! flock -n 9; then
  echo "❌ Another deploy is already running (lock: $deploy_lock)."
  # Ground truth first: walk /proc fd tables for whatever process still has
  # the lock file open (the flock holder itself or a child that inherited
  # fd 9). Same-user processes only: another user's fd table is unreadable
  # and simply yields no match.
  real_holders=""
  for proc_dir in /proc/[0-9]*; do
    holder_pid=${proc_dir##*/}
    if [ "$holder_pid" = "$$" ]; then continue; fi
    for fd_link in "$proc_dir"/fd/*; do
      if [ "$(readlink "$fd_link" 2>/dev/null)" = "$deploy_lock" ]; then
        real_holders="$real_holders $holder_pid"
        break
      fi
    done
  done
  if [ -n "$real_holders" ]; then
    echo "   Lock held by (per /proc fd scan):"
    for holder_pid in $real_holders; do
      holder_detail=$(ps -o ppid=,comm=,etime=,args= -p "$holder_pid" 2>/dev/null | tr -s ' ')
      echo "     PID $holder_pid: ${holder_detail:-gone since scan}"
    done
  else
    echo "   No readable /proc fd table points at the lock (holder may run as another user, or it exited in the last instant)."
  fi
  # Then the recorded holder PID(s) as corroboration: the append-opened file
  # can carry stale lines, a dead PID cannot hold flock, and the kernel may
  # have reused the PID for an unrelated process, so this layer is context,
  # never the verdict (the fd scan above rules).
  lock_record=$(cat "$deploy_lock" 2>/dev/null || true)
  have_record=""
  for recorded in $lock_record; do
    case "$recorded" in
    *[!0-9]*) continue ;;
    esac
    have_record=1
    if ps -o pid= -p "$recorded" >/dev/null 2>&1; then
      recorded_detail=$(ps -o ppid=,comm=,etime=,args= -p "$recorded" 2>/dev/null | tr -s ' ')
      echo "   Recorded holder PID $recorded is ALIVE: $recorded_detail"
    else
      echo "   Recorded holder PID $recorded is DEAD (its flock was released with it)."
    fi
  done
  if [ -z "$have_record" ]; then
    echo "   Lock file carries no readable holder PID (holder aborted before writing it)."
  fi
  echo "   Wait for it to finish and re-run — flock releases automatically if that deploy dies."
  exit 13
fi
echo $$ >"$deploy_lock"

echo ""
# ── Deploy entry gates (freeze #22, 2026-10-07) ────────────────────────────
# Freeze #22 died 2m55s into deploy #2's SECTION-1 flake evals with both
# gates still unexecuted behind the 13-section pre-deploy validation
# battery: a deploy launched into a tripped box ran its heaviest ungated IO
# before any veto could fire. Both gates are therefore functions, called
# ONCE HERE AT ENTRY (before the validation battery) and AGAIN pre-switch
# (the activation itself is the most dangerous phase; the validation takes
# minutes and storms build under it). Same exit code + escape hatch as the
# pre-switch positions (exit 12, DEPLOY_FORCE_PRESSURE=1).
#
# DEPLOY_FORCE_PRESSURE ladder (freeze #49, 2026-11-05; trip-recency =2
# escalation 2026-11-07): 0/empty = the gates rule; 1 = override moderate
# pressure (the historical escape hatch); 2 = ALSO override the tier-2
# extreme real-storm band AND the zone-6 trip-recency gate (freeze #40:
# =1 forced a switch into io PSI avg60 98.9% minutes after the trip gate
# refused the same deploy — trip-recent windows now demand the second
# explicit token). Both WDT deaths of the forced-deploy class (#40
# 2026-11-02, #49 2026-11-05) were =1 fires into PSI >= 90 with disk
# >= 100; =2 exists so that act stays deliberate, not a stale env var.
force_level() {
  case "${DEPLOY_FORCE_PRESSURE:-0}" in
  2) echo 2 ;;
  1) echo 1 ;;
  *) echo 0 ;;
  esac
}

deploy_pressure_gate() {
  echo "=== Memory pressure gate (2026-08-22 stability plan) ==="
  # A deploy is itself a multi-GB build + an activation storm; both freezes
  # had heavy builds as contributing load. Deploying INTO pressure adds fuel
  # — but deploying the FIX from pressure is sometimes exactly what is
  # needed, hence DEPLOY_FORCE_PRESSURE=1 as the escape hatch. Reads the
  # kernel directly (no curl, no metrics dependency).
  psi_avg10=$(awk '/^some/ {split($2, a, "="); print a[2]}' /proc/pressure/memory 2>/dev/null || echo 0)
  # I/O PSI + disk %util correlation (crash3 phantom-saturation class,
  # 2026-08-31 deploy at 78-80% IO PSI): D-state tasks parked on dead
  # automounts saturate PSI while disks sit IDLE. Read io_ticks twice 1s
  # apart, max %util across disks; a 1000ms window means delta_ms/10 = %.
  io_psi_avg10=$(awk '/^some/ {split($2, a, "="); print a[2]}' /proc/pressure/io 2>/dev/null || echo 0)
  # Per-disk %util, MAX across disks (a sum would exceed 100% on multi-disk
  # boxes; the phantom/real discriminator wants the busiest single disk).
  # io_ticks is field 10 of each /sys/block/<dev>/stat line; a 1000ms window
  # means delta_ms/10 = %util. Glob-guarded: an unmatched pattern must not
  # fail the sample under set -euo pipefail.
  sample_io_ticks() {
    local d
    for d in /sys/block/sd* /sys/block/nvme*n* /sys/block/vd*; do
      [ -e "$d/stat" ] && awk '{printf "%s ", $10}' "$d/stat"
    done
    return 0
  }
  disk_busy=""
  io_ticks_a=$(sample_io_ticks)
  sleep 1
  io_ticks_b=$(sample_io_ticks)
  disk_busy=$(paste <(tr ' ' '\n' <<<"$io_ticks_a") <(tr ' ' '\n' <<<"$io_ticks_b") |
    awk 'NF == 2 {d = $2 - $1; if (d > m) m = d} END {printf "%.1f", m / 10.0}')
  zram_fill=""
  if [ -r /sys/block/zram0/mm_stat ] && [ -r /sys/block/zram0/disksize ]; then
    zram_orig=$(awk '{print $1}' /sys/block/zram0/mm_stat 2>/dev/null || echo 0)
    zram_size=$(cat /sys/block/zram0/disksize 2>/dev/null || echo 0)
    if [ "${zram_size:-0}" -gt 0 ] 2>/dev/null; then
      zram_fill=$(awk -v o="$zram_orig" -v d="$zram_size" 'BEGIN { printf "%.1f", o * 100.0 / d }')
    fi
  fi
  avail_pct=$(awk '/^MemAvailable:/ {a=$2} /^MemTotal:/ {t=$2} END { if (t > 0) printf "%.1f", a * 100.0 / t }' /proc/meminfo 2>/dev/null || echo 100)
  pressure_blocked=0
  if awk "BEGIN{exit !(${psi_avg10:-0} >= 20)}"; then
    pressure_blocked=1
    echo "✗ PSI memory some avg10 = ${psi_avg10}% (>= 20% — storm forming)"
  fi
  if awk "BEGIN{exit !(${avail_pct:-100} < 10)}"; then
    pressure_blocked=1
    echo "✗ MemAvailable = ${avail_pct}% (< 10% floor)"
  fi
  # zram near-full ALONE is NOT an emergency on this box: cold memory sits
  # compressed in zram by design (steady state sits at
  # 90-99% with PSI 0.00 — measured 2026-08-22 evening, avail 25%, at
  # swappiness=150; 100 since 2026-11-27, not yet re-measured). The
  # freeze precursor is zram full AND degraded margins (nothing left to
  # swap new pages while already stalling) — mirror the emergency guard's
  # combined-zone semantics.
  if [ -n "$zram_fill" ] && awk "BEGIN{exit !(${zram_fill:-0} >= 95)}" && awk "BEGIN{exit !(${psi_avg10:-0} >= 5)}"; then
    pressure_blocked=1
    echo "✗ zram swap fill = ${zram_fill}% (>= 95%) WITH PSI some avg10 = ${psi_avg10}% (>= 5%) — combined pre-freeze zone"
  fi
  if awk "BEGIN{exit !(${io_psi_avg10:-0} >= 20)}"; then
    pressure_blocked=1
    if awk "BEGIN{exit !(${disk_busy:-0} >= 20)}"; then
      echo "✗ I/O PSI some avg10 = ${io_psi_avg10}% (>= 20%) WITH disk busy = ${disk_busy}% (>= 20%) — REAL I/O storm (crash #3 precursor class)"
    else
      echo "✗ I/O PSI some avg10 = ${io_psi_avg10}% (>= 20%) with IDLE disks (busy = ${disk_busy}%) — D-state phantom on a dead automount (corpse-pile signature, crash3):"
      echo "  top D-state processes:"
      ps -eo pid,stat,wchan:30,comm | awk '$2 ~ /D/' | head -8 | sed 's/^/    /' || true
      # Phantom-class discriminator (2026-11-09): D-state ≈ 0 with idle disks
      # is NOT the automount corpse pile — it is the io_uring CQ-waiter class
      # (2026-10-14 ghostty root cause: waiters sleep TASK_INTERRUPTIBLE with
      # in_iowait=1, so no D state, no io.stat, PSI ~100% anyway). Name it so
      # the operator kills idle terminals instead of hunting dead mounts.
      d_state_count=$(ps -eo stat --no-headers 2>/dev/null | awk '$1 ~ /^D/' | wc -l)
      if [ "${d_state_count:-0}" -le 1 ]; then
        echo "  ≤1 D-state task with idle disks — io_uring CQ-waiter signature (interactive terminal holding never-completing ring requests; zero io.stat): close/kill idle terminal sessions (ghostty) before forcing"
      fi
      echo "  PSI still means tasks are stalled — activation restarts units INTO it and strands more corpses. Verify the missing device / corpse pile before forcing."
    fi
    # Device-truth crosscheck beside the PSI line (2026-10-13 class): that
    # refusal read PSI some avg10 53-65% sustained while iostat showed every
    # device <=0.4% util, and the gate's own max-busy figure misread the
    # entry sample as a REAL storm (29.8%). Root cause found 2026-10-14:
    # ghostty's io_uring CQ-waiters sleep TASK_INTERRUPTIBLE with
    # in_iowait=1 while holding never-completing ring requests, so the
    # kernel books their cgroups at ~100% io PSI with zero io.stat and zero
    # D-state. Print per-device %util + top-3 stalled cgroups so the
    # wait-vs-force call has evidence, not PSI alone (best-effort).
    echo "  device-truth crosscheck:"
    if [ -x "$PWD/scripts/io-psi-crosscheck.sh" ]; then
      timeout 30 "$PWD/scripts/io-psi-crosscheck.sh" 2>/dev/null | sed 's/^/    /' || true
    else
      echo "    (scripts/io-psi-crosscheck.sh missing — evidence skipped)"
    fi
  fi
  if [ "$pressure_blocked" = "1" ]; then
    echo ""
    echo "  Deploying under this pressure risks contributing to a kernel freeze"
    echo "  (both 2026-08-22 freezes had builds as contributing load)."
    echo "  Options: wait for pressure to drain, shed heavy jobs — or override:"
    echo "    DEPLOY_FORCE_PRESSURE=1 nix run .#deploy"
    if [ "$(force_level)" = "0" ]; then
      exit 12
    fi
    echo "  DEPLOY_FORCE_PRESSURE=$(force_level) set — proceeding anyway"
    # Tier-2 extreme-band veto (freeze #40 + freeze #49, 2026-11-05): both
    # WDT deaths of the forced-deploy class were =1 fires into a REAL
    # device-saturating storm. #40: 2026-11-02 14:19 forced switch into io
    # PSI avg60 ~99, WDT 23 min later. #49: 2026-11-05 20:02 forced at io
    # PSI avg10 92.9 / disk 101.8, activation hung from 20:12, WDT 20:36:40,
    # switch never anchored. =1 stays sufficient for every other refusal
    # class (phantom PSI, moderate pressure, trip recency); only the measured
    # extreme band demands the explicit =2.
    if awk "BEGIN{exit !(${io_psi_avg10:-0} >= 80)}" && awk "BEGIN{exit !(${disk_busy:-0} >= 80)}"; then
      echo "  ✗ EXTREME real-storm band: io PSI some avg10 = ${io_psi_avg10}% WITH disk busy = ${disk_busy}%"
      echo "    A forced build+switch here has twice ended in a WDT freeze (#40 2026-11-02,"
      echo "    #49 2026-11-05: forced at PSI 92.9 / disk 101.8, activation hung, WDT 24 min later)."
      echo "    If you accept that risk explicitly:"
      echo "      DEPLOY_FORCE_PRESSURE=2 nix run .#deploy"
      if [ "$(force_level)" != "2" ]; then
        exit 12
      fi
      echo "  DEPLOY_FORCE_PRESSURE=2 set — proceeding into the extreme band against the twice-fatal evidence"
    fi
  else
    echo "  OK (PSI mem some avg10 = ${psi_avg10}%, PSI io some avg10 = ${io_psi_avg10:-0}%, disk busy = ${disk_busy:-n/a}%, zram = ${zram_fill:-n/a}%, MemAvailable = ${avail_pct}%)"
  fi
}

# refuse_trip_recent <evidence>: a guard trip inside the last 60 min means
# the current calm reading is not evidence (freeze #5), so the deploy needs
# the SECOND explicit token — =1 forced a switch into io PSI avg60 98.9%
# minutes after this gate had refused the same deploy (freeze #40, WDT
# death 9 min later). Both evidence paths of deploy_trip_recency_gate end
# here.
refuse_trip_recent() {
  echo "✗ memory-emergency-guard tripped inside the last 60 min ($1) — episodic IO-storm window (freeze #5 class)"
  echo "  Current PSI may be a dip between trips; deploying now races the storm."
  echo "  Wait for ≥60 min without a trip, or override:"
  echo "  A trip-recent window demands the SECOND explicit token (freeze #40:"
  echo "  =1 forced a switch into io PSI avg60 98.9%, WDT death 9 min later —"
  echo "  the same deploy this gate had refused 4 min prior):"
  echo "    DEPLOY_FORCE_PRESSURE=2 nix run .#deploy"
  if [ "$(force_level)" != "2" ]; then
    exit 12
  fi
  echo "  DEPLOY_FORCE_PRESSURE=2 set — proceeding into a trip-recent window against the freeze-#40 evidence"
}

# deploy_trip_recency_gate [last-trip-file]: the optional argument is a
# fixture path for scripts/test-deploy-pipeline.sh; a deploy passes nothing
# and reads the guard's own state file.
deploy_trip_recency_gate() {
  echo "=== Guard trip-recency gate (freeze #5 doctrine, 2026-09-20) ==="
  # The pressure gate above samples PSI at deploy ENTRY only. Freeze #5
  # taught that episodic storms oscillate: a deploy entering during a PSI dip
  # still died 9s into activation (2026-09-20 14:08: Zone-6 trips #650-653
  # bracketed a deploy that passed the point-in-time gate). Guard trips in
  # the last hour mean the current reading is NOT evidence of calm.
  #
  # Evidence path 1, the last-trip file (2026-11-29). The guard writes the
  # epoch of its latest trip to this file and fsyncs it BEFORE its journal
  # line, for every zone (memory-emergency-guard.nix, LAST_TRIP_FILE — the
  # eval-time pin in that module ties this literal to the guard's stateDir),
  # so "now minus that epoch" answers the 60 min question without touching
  # the journal. A readable, all-digit file read with a working clock is
  # trusted; a trip dated in the future (the clock moved back) counts as
  # recent — the gate fails closed.
  # Why: the journal read below is a scan of the whole 60 min window across a
  # 7 GB journal, and on a loaded box (load 110-140, io PSI 5-17%) it took
  # longer than its 15 s bound three times on 2026-11-29 (04:41, 05:54,
  # 06:00, two sessions) — each deploy had spent 27-60 min in the battery
  # and was then refused as "UNVERIFIABLE" while the real answer (last trip
  # 03:05) sat in this file.
  #
  # Evidence path 2, the journal: only when the file is missing, unreadable
  # or not a number (no trip since provisioning, a wiped state dir, a torn
  # write), or when the clock itself cannot be read. A
  # timed-out journal read FAILS CLOSED (freeze #22); other journal-read
  # failures degrade to the pressure gate (unchanged legacy behavior).
  # grep -c prints 0 and exits 1 on no matches — `|| true` keeps that a pass;
  # journal discipline: bounded window + timeout 15.
  # Bounded read with an EXPLICIT status: pipefail + `|| true` used to swallow
  # a 124 (timeout) into grep's partial-output count — a timed-out mid-storm
  # read counted as ZERO trips, fail-open under the exact condition this gate
  # exists for (freeze #22). A timeout now refuses (fail-closed).
  local last_trip_file="${1:-/var/lib/memory-emergency-guard/last-trip}"
  local file_trip_epoch="" file_trip_age="" now_epoch=""
  if [ -r "$last_trip_file" ]; then
    # MAX numeric epoch, never a whitespace-stripped concatenation: a torn
    # write or a second writer can leave several lines (live 2026-12-07 the
    # file held "1796620147\n1796620217"); stripping glued them into one
    # 20-digit future epoch whose negative age read as "trip <3600s ago" and
    # refused every deploy forever. The newest epoch is the conservative one.
    local tok best=0
    # deliberate word splitting over the whitespace-separated epochs
    # shellcheck disable=SC2086
    for tok in $(tr -s '[:space:]' ' ' <"$last_trip_file" 2>/dev/null || true); do
      case "$tok" in
      *[!0-9]*) continue ;;
      esac
      if [ "$tok" -gt "$best" ]; then best="$tok"; fi
    done
    if [ "$best" -gt 0 ]; then file_trip_epoch="$best"; fi
  fi
  if [ -n "$file_trip_epoch" ]; then
    now_epoch=$(date +%s 2>/dev/null) || now_epoch=""
    case "$now_epoch" in
    '' | *[!0-9]*) now_epoch="" ;;
    esac
  fi
  if [ -n "$now_epoch" ]; then
    file_trip_age=$((now_epoch - file_trip_epoch))
    if [ "$file_trip_age" -lt 3600 ]; then
      refuse_trip_recent "${file_trip_age}s ago, read from $last_trip_file"
    else
      echo "  OK (no guard trips in the last 60 min: the last one was ${file_trip_age}s ago, read from $last_trip_file)"
    fi
    return 0
  fi
  journal_out=""
  journal_rc=0
  journal_out=$(timeout 15 journalctl -u memory-emergency-guard --since "-60 min" --no-pager 2>/dev/null) && journal_rc=0 || journal_rc=$?
  if [ "$journal_rc" -eq 124 ]; then
    echo "✗ the 15s journalctl read TIMED OUT — guard-trip recency UNVERIFIABLE (a mid-storm read timing out is itself storm evidence)"
    echo "  Current PSI may be a dip between trips; deploying now races the storm."
    echo "  Wait for the box to quiet down, or override:"
    echo "    DEPLOY_FORCE_PRESSURE=1 nix run .#deploy"
    if [ "$(force_level)" = "0" ]; then
      exit 12
    fi
    echo "  DEPLOY_FORCE_PRESSURE=$(force_level) set — proceeding anyway"
    return 0
  fi
  # Both action-line shapes (2026-11-26): with ioPause on (evo-x2 since the
  # 2026-10-28 split) a zone-6 trip logs "IO-PAUSE (trip #N, zone 6)" and NO
  # "action taken" line, so the sockets-only count saw memory-zone trips
  # alone and read "no guard trips" through every IO storm: 0 "action taken"
  # lines against 2,679 IO-PAUSE trip lines in 9 days of guard journal.
  # One trip is one line: the pause, no-eligible and existing-pause shapes
  # all carry "IO-PAUSE (trip"; the IO-TOP line and the cooldown heartbeat
  # do not match.
  zone6_recent=$(grep -cE 'MEMORY EMERGENCY (action taken|IO-PAUSE \(trip)' <<<"$journal_out" || true)
  if [ "${zone6_recent:-0}" -ge 1 ]; then
    refuse_trip_recent "${zone6_recent} trips in the last 60 min of journal"
  else
    echo "  OK (no guard trips in the last 60 min)"
  fi
}

phase "ENTRY gates: pressure + guard-trip recency (freeze #22 — BEFORE the validation battery) ==="
deploy_pressure_gate
deploy_trip_recency_gate
# A tree older than the running generation is a rollback, and nothing named
# it before 2026-12-23 (the rollback gate; selftest scripts/test-rollback-gate.sh).
# shellcheck source=scripts/lib/rollback-gate.sh disable=SC1091
source "$PWD/scripts/lib/rollback-gate.sh"
rollback_gate

# Race-detector unit manifest (2026-10-17 eval-dedup): when HEAD is fresh
# (<15 min — see the race-detector block below) the detector needs the
# unit-name list; pre-deploy-check folds that harvest into its check-#2
# toplevel eval when this env var names a path, saving the detector's own
# ~25s deep `nix eval` in exactly the window where it always runs (the
# auto-commit daemon keeps HEAD <15 min old most of the day).
race_head_ts_manifest=$(git log -1 --format=%ct 2>/dev/null || echo 0)
DEPLOY_UNIT_MANIFEST="/tmp/systemnix-deploy-units-$$.json"
if [ $(($(date +%s) - race_head_ts_manifest)) -lt 900 ]; then
  export DEPLOY_UNIT_MANIFEST
fi

phase "Pre-Deploy Validation ==="
if nix run .#pre-deploy-check; then
  echo ""
  # Wedged switch-to-configuration detection (2026-08-18 incident):
  # nixpkgs' Rust switch-to-configuration can complete all activation work,
  # print its final report, and then HANG forever (missed dbus JobRemoved
  # signal) while holding /run/nixos/switch-to-configuration.lock. Every
  # subsequent deploy then dies with exit 11 "Could not acquire lock" until
  # the zombie is killed or the machine reboots. Default: detect + print the
  # recovery command (killing root processes on an age heuristic must stay a
  # human decision — a legitimately long activation, e.g. restarting a unit
  # with a 6h TimeoutStartSec, would match a naive age-only check). Opt in to
  # automatic cleanup with DEPLOY_KILL_WEDGED_STC=1 (kills stc processes
  # older than 30 min).
  stc_lock=/run/nixos/switch-to-configuration.lock
  # A candidate only counts if it actually HOLDS the lock: pgrep -f matches
  # the string ANYWHERE, which flagged a parallel session's
  # `ssh root@pbx... switch-to-configuration` REMOTE deploy (2026-09-16: two
  # evo-x2 deploys aborted on it, and the printed kill advice would have
  # killed the remote deploy mid-flight). /proc/<pid>/fd is readable as root
  # (we run under sudo); an unreadable fd table means not-verified -> not
  # flagged, so a real wedge then surfaces later as the classic exit-11
  # "Could not acquire lock", which is recoverable.
  holds_stc_lock() {
    local fd
    for fd in /proc/"$1"/fd/*; do
      if [ "$(readlink "$fd" 2>/dev/null || true)" = "$stc_lock" ]; then
        return 0
      fi
    done
    return 1
  }
  if [ -e "$stc_lock" ]; then
    stc_pids=$(pgrep -f 'switch-to-configuration' || true)
    wedged=""
    for pid in $stc_pids; do
      # T13 (2026-09-04): a PID can vanish between pgrep and ps. Under
      # `set -euo pipefail` the failed pipeline used to kill the whole script
      # SILENTLY (deploy round 7, 2026-09-02, died here mid-line). `|| true`
      # covers the whole pipeline (pipefail included), a vanished PID yields
      # an empty etimes, and the -n guard below skips it.
      etimes=$(ps -o etimes= -p "$pid" 2>/dev/null | tr -d ' ' || true)
      if [ -n "$etimes" ] && [ "$etimes" -gt 1800 ] && holds_stc_lock "$pid"; then
        wedged="$wedged $pid"
      fi
    done
    if [ -n "$wedged" ]; then
      if [ "${DEPLOY_KILL_WEDGED_STC:-0}" = "1" ]; then
        echo "⚠ Killing wedged switch-to-configuration (PIDs:$wedged, >30 min old):"
        for pid in $wedged; do
          sudo kill "$pid" || true
        done
        sleep 2
      else
        echo "❌ switch-to-configuration appears WEDGED (PIDs:$wedged, >30 min old)."
        echo "   It holds $stc_lock; this deploy will fail with 'Could not acquire lock'."
        echo "   Verify no deploy is legitimately activating, then either run:"
        echo "     sudo kill $wedged"
        echo "   or re-run with:  DEPLOY_KILL_WEDGED_STC=1 nix run .#deploy"
        exit 11
      fi
    fi
  fi

  # Concurrent-activation detection (2026-08-21, generalizes the 2026-08-20
  # session's deploy #1 collision): a YOUNG (<30 min) live switch-to-configuration
  # means another deploy/activation is running RIGHT NOW. Aborting HERE avoids
  # burning the full build only to die with exit 11 at the switch step. A young
  # stc alone is not evidence of a wedge — it is evidence of CONCURRENCY, so
  # unlike the wedged case there is nothing to kill: just wait it out.
  if [ -e "$stc_lock" ]; then
    young_stc=""
    for pid in $(pgrep -f 'switch-to-configuration' || true); do
      etimes=$(ps -o etimes= -p "$pid" 2>/dev/null | tr -d ' ' || true)
      if [ -n "$etimes" ] && [ "$etimes" -le 1800 ] && holds_stc_lock "$pid"; then
        young_stc="$young_stc $pid"
      fi
    done
    if [ -n "$young_stc" ]; then
      echo "❌ A concurrent activation is running (switch-to-configuration PIDs:$young_stc, <30 min old)."
      echo "   Two deployments cannot hold ${stc_lock} — this one would abort at the switch step."
      echo "   Wait for the other deploy to finish (or DEPLOY_FORCE_CONCURRENT=1 to try anyway):"
      if [ "${DEPLOY_FORCE_CONCURRENT:-0}" != "1" ]; then
        exit 11
      fi
    fi
  fi

  echo ""
  echo "=== Backing up DMS settings (if user-modified) ==="
  # DMS may replace the HM-managed settings.json symlink with a real file
  # containing runtime state + user UI customizations. nh os switch overwrites
  # it with the symlink, losing those changes. Back up first if it's a real file.
  dms_config_dir="$HOME/.config/DankMaterialShell"
  for f in settings.json plugin_settings.json; do
    target="$dms_config_dir/$f"
    if [ -e "$target" ] && [ ! -L "$target" ]; then
      backup="$dms_config_dir/${f}.pre-deploy.$(date +%Y%m%d%H%M%S).bak"
      cp "$target" "$backup"
      echo "  Backed up $f (was real file, not symlink) → $(basename "$backup")"
    fi
  done

  echo ""
  echo "=== Reaping displaced buildcache cache dirs ==="
  # While the buildcache mount is dead, env-less tools recreate ~/.cache/<name>
  # as REAL dirs where home.file expects out-of-store symlinks. Those both move
  # build churn back onto the NVMe and abort the NEXT home-manager activation
  # (checkLinkTargets "Existing file ... in the way") — so they must be reaped
  # BEFORE nh os switch. Cache data only, exact names, symlink occupants kept;
  # rm (not trash) because trashing gigabytes of rebuildable cache writes them
  # onto the NVMe this whole setup exists to protect. Names come from the
  # single source scripts/lib/buildcache-reap-names.sh (shared with
  # buildcache-usb-recovery step 2.5 and the home.nix activation reap —
  # never keep a private copy here). 2026-09-17: gobuild/gocache/gomod added
  # — BuildFlow's cross-repo fallback names the original list evaded forever.
  reap_names_lib="$PWD/scripts/lib/buildcache-reap-names.sh"
  if [ ! -f "$reap_names_lib" ]; then
    echo "❌ $reap_names_lib missing — run the deploy from the SystemNix repo root (nh os switch . needs the same)." >&2
    exit 1
  fi
  # shellcheck source=scripts/lib/buildcache-reap-names.sh
  # shellcheck disable=SC1091
  source "$reap_names_lib"
  read -r -a reap_cache_dirs <<<"$BUILDCACHE_REAP_CACHE_DIRS"
  read -r -a reap_home_dirs <<<"$BUILDCACHE_REAP_HOME_DIRS"
  for d in "${reap_cache_dirs[@]}"; do
    if [ -e "$HOME/.cache/$d" ] && [ ! -L "$HOME/.cache/$d" ]; then
      # 2026-11-07: a systemd mount (hot-user-caches go-build class) is NOT a
      # real-dir fallback — rm -rf would wipe the mounted cache contents and
      # then EBUSY-abort on the mountpoint root (the "reap incomplete" WARN
      # masked a full cache wipe at the 04:06 deploy). Skip mounts entirely.
      if /run/current-system/sw/bin/mountpoint -q -- "$HOME/.cache/$d"; then
        echo "  Skip ~/.cache/$d (systemd mount owns it — not a fallback dir)"
      elif sudo rm -rf -- "$HOME/.cache/$d"; then
        echo "  Reaped ~/.cache/$d (real dir had displaced the HM symlink)"
      else
        echo "  ⚠ WARN: ~/.cache/$d reap incomplete (concurrent writer race) — HM symlink takeover may abort loudly later; next deploy retries" >&2
      fi
    fi
  done
  # 2026-09-22: pnpm state + cargo registry — the other HM-managed buildcache
  # fallback paths (home.nix mkOutOfStoreSymlinks). Same unconditional-of-mount-
  # state discipline: reaped BEFORE nh os switch even when the SSD is absent
  # (the in-config activation reap is mount-gated and would skip, and HM's
  # checkLinkTargets would then abort on "Existing file ... in the way").
  for d in "${reap_home_dirs[@]}"; do
    if [ -e "$HOME/$d" ] && [ ! -L "$HOME/$d" ]; then
      if /run/current-system/sw/bin/mountpoint -q -- "$HOME/$d"; then
        echo "  Skip ~/$d (systemd mount owns it — not a fallback dir)"
      elif sudo rm -rf -- "$HOME/$d"; then
        echo "  Reaped ~/$d (real dir had displaced the HM symlink)"
      else
        echo "  ⚠ WARN: ~/$d reap incomplete (concurrent writer race) — next deploy retries" >&2
      fi
    fi
  done
  # 2026-08-16 incident debris: root-owned cache trees created by an env-less
  # root shell (GOTOOLCHAIN=auto pulled a go1.26.6 toolchain into
  # ~/.cache/go-mod-fallback) while the buildcache mount was dead. Cache data
  # only; safe to remove with sudo since the owner session is long gone.
  for d in go-build-fallback go-build-override go-mod-fallback golangci-lint-override; do
    if [ -e "$HOME/.cache/$d" ]; then
      if /run/current-system/sw/bin/mountpoint -q -- "$HOME/.cache/$d"; then
        echo "  Skip ~/.cache/$d (systemd mount owns it — not debris)"
      elif sudo rm -rf -- "$HOME/.cache/$d"; then
        echo "  Reaped incident debris ~/.cache/$d"
      else
        echo "  ⚠ WARN: incident debris ~/.cache/$d reap incomplete (concurrent writer race) — next deploy retries" >&2
      fi
    fi
  done

  echo ""
  echo "=== Hermes active-session check ==="
  # A deploy restarts hermes, draining any in-flight agent sessions (the
  # 2026-08-20 session interrupted live agent turns 3 times). Non-blocking
  # WARN: the deploy proceeds — but the operator should know what they are
  # about to interrupt. Covers interactive turns (tool_executor activity)
  # and cron/scheduler work in the last 10 minutes.
  if systemctl is-active --quiet hermes.service 2>/dev/null; then
    activity=$(timeout 15 journalctl -u hermes --since "-10min" --no-pager 2>/dev/null | grep -cE "agent\.tool_executor|scheduler|Executing cron" || true)
    if [ "${activity:-0}" -gt 0 ]; then
      echo "⚠ hermes shows agent activity ($activity lines in last 10 min) — the deploy will restart it and drain in-flight sessions"
    else
      echo "  hermes idle (no agent activity in last 10 min)"
    fi
  fi

  echo ""
  echo "=== Manual tq pool check (double-pool guard) ==="
  # A leftover manual round-9 pool (/tmp/tq) racing the systemd tq-agent-pool
  # double-harvests TODO_LISTs and runs concurrent agents inside the same
  # repos against the same journal. Non-blocking WARN; the cutover runbook is
  # docs/services/tq.md §"Cutover from the manual round-9 pool" (kill -INT).
  manual_tq=$(pgrep -af '/tmp/tq' || true)
  if [ -n "$manual_tq" ]; then
    echo "⚠ manual tq processes detected — the systemd pool would double-run:"
    while IFS= read -r tq_line; do
      echo "    $tq_line"
    done <<<"$manual_tq"
    echo "  → cutover per docs/services/tq.md before relying on the systemd pool"
  else
    echo "  no manual /tmp/tq processes — systemd pool is sole owner"
  fi

  echo ""
  deploy_pressure_gate

  echo ""
  deploy_trip_recency_gate

  echo ""
  phase "Resetting failed units ==="
  # Clear start-limit-hit state so switch-to-configuration can restart changed units.
  # Without this, units that crash-looped at boot block activation with exit code 4.
  # Placed AFTER the last pre-switch gate (moved 2026-11-29): it used to run
  # right behind the validation battery, so a deploy that a later gate refused
  # had already cleared every failed state for nothing — two refusals on
  # 2026-11-29 (27 and 60 min in) each turned chronic units into "first
  # failure" again and hid eight nightly units whose non-zero exit codes were
  # still standing. The checker's episode ledger survives a reset since the
  # same day; this keeps the two layers independent.
  sudo systemctl reset-failed 2>/dev/null || true
  systemctl --user reset-failed 2>/dev/null || true

  echo ""
  echo "=== Quiescence advisory (deploy-vs-executor, 2026-10-25 gen-949; 2026-11-15) ==="
  # WARN-only single-shot probe: firing into a live parallel executor voids
  # §11 mid-battery and burns the whole battery (2026-11-14 deploy #3 into
  # the 12:30-12:52 lock wave — the documented hand-rolled check was skipped
  # under pressure). This advisory makes skipping it LOUD. The blocking /
  # patient path is scripts/deploy-when-quiescent.sh (>=4x60s polls +
  # green-eval, --fire); skippable like every advisory:
  #   DEPLOY_SKIP_QUIESCENCE_ADVISORY=1 nix run .#deploy
  if [ "${DEPLOY_SKIP_QUIESCENCE_ADVISORY:-0}" = "1" ]; then
    echo "  skipped (DEPLOY_SKIP_QUIESCENCE_ADVISORY=1)"
  elif [ -x "scripts/deploy-when-quiescent.sh" ]; then
    probe_out=$(timeout 60 bash scripts/deploy-when-quiescent.sh --probe --stale-secs 300 2>&1) && probe_rc=0 || probe_rc=$?
    if [ "$probe_rc" -eq 0 ]; then
      echo "  ${probe_out}"
    elif [ "$probe_rc" -eq 1 ]; then
      while IFS= read -r probe_line; do
        [ -n "$probe_line" ] && echo "⚠ ${probe_line}"
      done <<<"$probe_out"
      echo "⚠ tree NOT quiescent — a parallel executor may be mid-flight; ANY eval-relevant mid-battery change voids §11 and wastes this battery."
      echo "⚠ Patient path: bash scripts/deploy-when-quiescent.sh --fire   (skip this advisory: DEPLOY_SKIP_QUIESCENCE_ADVISORY=1)"
    else
      echo "  (quiescence probe failed rc=${probe_rc} — advisory degraded, continuing)"
    fi
  else
    echo "  (scripts/deploy-when-quiescent.sh not executable — advisory skipped)"
  fi

  echo ""
  echo "=== FastFlowLM wedged-backend guard (EADDRINUSE corpse class, 2026-09-09) ==="
  # A dead flm thread group (Z+X pair) pins the backend port :52626 until the
  # next REBOOT; every backend start then dies "bind: Address already in use"
  # in <1s. Socket activation turns each :52625 client connection into a start
  # request ("restart immediately on client request"), so a doomed start can
  # land INSIDE the switch transaction, exit-4 the activation and skip the
  # profile bump — the 2026-09-09 16:20 un-anchoring. Until the corpse is
  # rebooted away, stop socket+backend pre-switch so nothing can wake the
  # backend mid-transaction. Consumers fail fast (ECONNREFUSED, PMA falls
  # back to heuristic commits); the socket returns on the post-reboot boot.
  if timeout 15 journalctl -u fastflowlm.service -n 30 --no-pager 2>/dev/null | grep -q 'bind: Address already in use'; then
    flm_state=$(systemctl show fastflowlm.service -p ActiveState --value 2>/dev/null || echo inactive)
    flm_socket_state=$(systemctl show fastflowlm.socket -p ActiveState --value 2>/dev/null || echo inactive)
    if [ "$flm_state" != "inactive" ] || [ "$flm_socket_state" != "inactive" ]; then
      echo "⚠ wedged flm backend (EADDRINUSE corpse) still active/failed — stopping socket+service pre-switch"
      sudo systemctl stop fastflowlm.socket fastflowlm.service 2>/dev/null || true
      sudo systemctl reset-failed fastflowlm.service 2>/dev/null || true
    else
      echo "  wedged flm backend already stopped (only a reboot clears the corpse)"
    fi
  else
    echo "  no recent flm bind errors — backend not in the corpse class"
  fi

  echo ""
  echo "=== Deploy race detector (plan P2 #11) ==="
  # The 05:50 cert-mint deploy-vs-fix race took down all vhosts: a deploy
  # built from a tree whose HEAD had JUST moved (a parallel session was
  # mid-flight) first-activated a new unit whose fix had not landed. WARN —
  # never block — when BOTH hold:
  #   (a) HEAD was committed <15 min ago: the auto-commit daemon and
  #       parallel agent sessions operate at ~10 min cadence, so the tree
  #       can churn again DURING this build — the activation may not match
  #       the tree you think you are deploying.
  #   (b) this config introduces units ABSENT from the running generation
  #       (first activations are where an unlanded fix bites hardest).
  # The unit-name eval runs ONLY when (a) holds — a stable tree pays zero
  # extra eval latency. WARN-grade on purpose: deploys of fixes routinely
  # land seconds after their own commit.
  race_head_ts=$(git log -1 --format=%ct 2>/dev/null || echo 0)
  race_head_age=$(($(date +%s) - race_head_ts))
  if [ "$race_head_age" -lt 900 ]; then
    echo "⚠ HEAD is ${race_head_age}s old (<15 min) — parallel-session window open; checking first-activation units"
    race_new_units=""
    if [ -s "${DEPLOY_UNIT_MANIFEST:-}" ]; then
      # Single-line JSON emitted by pre-deploy-check's check-#2 manifest
      # eval; parsed without jq (not guaranteed in the app PATH). Systemd
      # unit attr names cannot contain quotes, brackets, or commas, so the
      # sed split is exact.
      race_new_units=$(sed -e 's/^.*"units":\[//' -e 's/\]}\?$//' -e 's/","/\n/g' -e 's/"//g' -e '/^$/d' "$DEPLOY_UNIT_MANIFEST" 2>/dev/null | sort -u || true)
    fi
    if [ -z "$race_new_units" ]; then
      race_new_units=$(nix eval --raw .#nixosConfigurations.evo-x2.config.systemd.services --apply 'attrs: builtins.concatStringsSep "\n" (builtins.attrNames attrs)' 2>/dev/null | sort -u || true)
    fi
    race_running_units=""
    for rf in /run/current-system/etc/systemd/system/*.service; do
      [ -e "$rf" ] || continue
      race_running_units="$race_running_units ${rf##*/}"
    done
    race_running_units=$(printf '%s\n' "$race_running_units" | tr ' ' '\n' | sed 's/\.service$//' | grep -v '^$' | sort -u || true)
    race_first=$(comm -13 <(printf '%s\n' "$race_running_units") <(printf '%s\n' "$race_new_units") | grep -v '@$' | head -10 || true)
    if [ -n "$race_first" ]; then
      echo "⚠ RACE RISK: HEAD moved ${race_head_age}s ago AND this deploy first-activates units the running generation does not have:"
      while IFS= read -r race_u; do
        [ -n "$race_u" ] && echo "⚠   $race_u"
      done <<<"$race_first"
      echo "⚠ A parallel session's in-flight fix may NOT be in this build — if this deploy races a known fix, abort and re-run after the tree settles. (Approximate: eval attrset names minus running unit files; template roots and disabled attrs can appear.)"
    else
      echo "  no first-activation units detected — race exposure limited to unit-file changes"
    fi
  else
    echo "  HEAD is ${race_head_age}s old (>=15 min) — no parallel-session race window"
  fi

  echo ""
  phase "Deploying NixOS config to evo-x2 ==="
  latest_system_generation() {
    local link num
    for link in /nix/var/nix/profiles/system-*-link; do
      [ -L "$link" ] || continue
      num=${link##*/system-}
      num=${num%-link}
      case $num in '' | *[!0-9]*) continue ;; esac
      printf '%s\n' "$num"
    done | sort -n | tail -1
  }
  # Boot-entry anchor (2026-11-25, the gen-1030 revert): the profile anchor
  # proves only `system-N-link == /run/current-system`. It cannot see a
  # generation that is live AND profile-anchored but has NO bootloader
  # entry, which is exactly what an exit-4 activation leaves behind (nh:
  # "Activation failed; the new generation will not be added to the
  # bootloader"). gen-1030 ran that way for 3.5 h; the 08:57 WDT reset
  # booted gen-1029 and the deploy had silently reverted.
  # Prints one of:
  #   ok                     the loader's preferred entry boots $1
  #   unanchored: <reason>   a reboot boots something else
  #   unknown: <reason>     ESP unreadable, or a loader shape this check does
  #                          not know (never reported as a pass)
  # Seams for the fixture tests: BOOT_LOADER_CONF / BOOT_ENTRIES_DIR.
  boot_entry_anchor_status() {
    local cur="$1"
    local loader_conf="${BOOT_LOADER_CONF:-/boot/loader/loader.conf}"
    local entries_dir="${BOOT_ENTRIES_DIR:-/boot/loader/entries}"
    local entry_name
    # `preferred <entry>` (NixOS >= 26.11, content-addressed names) wins;
    # a concrete `default <entry>` is the older form. A glob default
    # (`nixos-*`) and `@saved` name no entry this check can read.
    entry_name=$(sudo -n sed -n -e 's/^preferred[[:space:]]//p' -e 's/^default[[:space:]]//p' "$loader_conf" 2>/dev/null | grep -v -e '^@' -e '[][*?]' | head -n 1 || true)
    if [ -z "$entry_name" ]; then
      printf 'unknown: %s names no concrete preferred/default entry (ESP unreadable, or a non-systemd-boot loader)' "$loader_conf"
      return 0
    fi
    # systemd-boot boot counting renames an entry that has not completed a
    # boot to `<name>+<tries>[-<attempts>].conf` while `preferred` keeps the
    # plain name (the 19:33 gen-1031 install landed as `...+3.conf`, and the
    # first version of this check read that as unanchored), so match both
    # shapes. The entries dir is root-only: the glob must expand inside the
    # elevated shell, never in the caller.
    if sudo -n sh -c 'grep -l -- "$1" "$2".conf "$2"+[0-9]*.conf 2>/dev/null | head -n 1 | grep -q .' _ "init=$cur/init" "$entries_dir/${entry_name%.conf}"; then
      printf 'ok'
    else
      printf 'unanchored: %s prefers %s, which does not boot %s' "$loader_conf" "$entry_name" "$cur"
    fi
  }
  prev_gen=$(latest_system_generation)
  set +e
  nh_output="$(nh os switch . 2>&1 | tee /dev/stderr)"
  switch_exit=$?
  set -e

  if [ "$switch_exit" -ne 0 ]; then
    # nh wraps switch-to-configuration's exit 4 (activation completed, but some
    # units failed) as its OWN exit 1 — the exit code alone cannot distinguish
    # "activated with failed units" (recoverable) from "activation aborted".
    # set -o pipefail (top of script) preserves nh's status through the tee
    # capture; match the wrapped ExitStatus(4) in nh's output to keep the
    # post-switch recovery path reachable. Herestring, NOT echo|grep —
    # grep -q closes early and a >64KB nh output would SIGPIPE echo under
    # pipefail, misdiagnosing an exit-4 activation as a hard abort (the
    # exact trap documented in post-deploy-check.sh).
    # Captured by the exit-4 branch below; the dedicated failed-gated legs
    # later in the script gate on this too (an empty default = healthy
    # switch, nothing was reset).
    _failed_before_reset=""
    if [ "$switch_exit" -eq 4 ] || grep -q "Exited(4)" <<<"$nh_output"; then
      echo ""
      echo "⚠ nh os switch: activation completed with failed units (exit code 4)"
      echo "  (some services failed during activation, but config IS activated)"
      # Dump the failed set BEFORE reset-failed clears it — the 2026-09-20
      # un-anchoring chain cost an hour because the failing-unit list had to
      # be re-derived from the journal after the fact. The capture is also
      # load-bearing below: the global reset erases every is-failed state,
      # so the dedicated failed-gated legs gate on THIS list too (2026-11-03:
      # the discordsync-immich-verify daily 403 sat invisible through 4
      # same-day deploys because its is-failed gate could never fire after
      # the reset).
      _failed_before_reset=$(systemctl --failed --no-legend --no-pager 2>/dev/null || true)
      echo "  Failed units (before reset):"
      echo "$_failed_before_reset"
      echo "  Resetting start-limit-hit and retrying failed units..."
      sudo systemctl reset-failed 2>/dev/null || true
      systemctl --user reset-failed 2>/dev/null || true
    else
      echo ""
      echo "❌ nh os switch FAILED (exit $switch_exit) — config NOT activated. Aborting."
      exit "$switch_exit"
    fi
  fi

  # Tmpfiles heal: re-run the CREATE pass after every switch. A boot can
  # silently LOSE systemd-tmpfiles-setup.service — an ordering-cycle break
  # deletes its start job ("Job systemd-tmpfiles-setup.service/start deleted
  # to break ordering cycle", live 2026-09-24 22:35 via the hot-user-caches
  # automount triangle) — leaving /run/binfmt (nix sandbox
  # extra-sandbox-paths), /run/systemnix/sev1, /run/lock/* nonexistent for
  # the whole boot: every sandboxed nix build dies "getting attributes of
  # path /run/binfmt". Idempotent + cheap; NO --boot flag (boot-only rules
  # like `D! /tmp` must stay boot-only or every deploy would wipe /tmp).
  echo "Healing /run tmpfiles entries (systemd-tmpfiles --create)..."
  sudo systemd-tmpfiles --create --remove --exclude-prefix=/dev 2>/dev/null || true

  # Generation trail (2026-08-24 crash3 lesson: a stale rollback boot ran
  # for days unnoticed): print the generation this deploy produced and
  # verify the RUNNING system is anchored to it — an unanchored
  # /run/current-system means a manual activation (banned) and a reboot
  # would silently revert to the last real generation.
  new_gen=$(latest_system_generation)
  if [ -n "$new_gen" ] && [ "$new_gen" != "$prev_gen" ]; then
    echo "✓ New profile generation: system-${new_gen} (was system-${prev_gen:-none})"
  elif [ -n "$new_gen" ]; then
    echo "ℹ No new profile generation (system-${new_gen} unchanged — config already active)"
  fi
  # Anchor SELF-REPAIR (2026-10-17 root-cause mitigation): nh's profile-write
  # leg (`sudo nix build --no-link --profile /nix/var/nix/profiles/system …`,
  # visible in _COMM=sudo for the 19:36 deploy) silently vanished from later
  # deploys — 19:57/20:10/20:20/20:38 all switched /run/current-system with
  # NO new generation, leaving exit-14 reboot-revertible states that needed
  # the owner's manual sudo dance (nh/nixos-rebuild-ng root cause still open,
  # docs/todo/pipeline.md). Deploy.sh already elevates: repair INLINE — write
  # the profile to the SWITCHED toplevel (never the reverse: the running
  # system is the activated truth) and re-arm the boot entries. The final
  # exit-14 assertion stays as the backstop if this repair itself fails.
  if [ -n "$new_gen" ] && [ "$(readlink /run/current-system 2>/dev/null)" != "$(readlink "/nix/var/nix/profiles/system-${new_gen}-link" 2>/dev/null)" ]; then
    cur_system="$(readlink /run/current-system 2>/dev/null)"
    echo "⚠ anchor mismatch (profile system-${new_gen} != running system) — self-repairing profile to ${cur_system}"
    if sudo nix build --no-link --profile /nix/var/nix/profiles/system "$cur_system"; then
      sudo "$cur_system/bin/switch-to-configuration" boot
      echo "✓ anchor repaired: system profile now points at the running system"
    else
      echo "❌ anchor self-repair FAILED — the final exit-14 assertion will block; manual repair per AGENTS.md deploy-anchor discipline"
    fi
  fi

  # Boot-entry anchor, the third leg of the anchor discipline (2026-11-25
  # gen-1030 revert; see boot_entry_anchor_status above). Runs on EVERY
  # switch, because the exit-4 branch above is the shape that produces the
  # gap and it looks successful (rc=0, new profile generation). Re-arming
  # the boot entries is `nixos-rebuild boot` semantics only, no activation:
  # the running system is the activated truth and a reboot must come back
  # on it. It runs BEFORE the provisioner loop that restarts
  # boot-mirror-sync, so the 2nd-boot ESP mirrors the repaired entry.
  cur_system="$(readlink /run/current-system 2>/dev/null)"
  boot_entry_status=$(boot_entry_anchor_status "$cur_system")
  case "$boot_entry_status" in
  ok) echo "✓ Boot-entry anchored: the loader's preferred entry boots the running system" ;;
  unanchored:*)
    echo "⚠ $boot_entry_status — self-repairing: re-arming the boot entries for the running system"
    if sudo "$cur_system/bin/switch-to-configuration" boot; then
      boot_entry_status=$(boot_entry_anchor_status "$cur_system")
      case "$boot_entry_status" in
      ok) echo "✓ Boot-entry anchor repaired (the activation had not added this generation to the bootloader)" ;;
      *) echo "❌ Boot-entry self-repair did not take ($boot_entry_status) — the final exit-14 assertion will block; manual repair per AGENTS.md deploy-anchor discipline" ;;
      esac
    else
      echo "❌ Boot-entry self-repair FAILED (switch-to-configuration boot) — the final exit-14 assertion will block; manual repair per AGENTS.md deploy-anchor discipline"
    fi
    ;;
  unknown:*)
    echo "⚠ Boot-entry anchor NOT verified ($boot_entry_status) — before any planned reboot run: nix run .#pre-reboot-check"
    ;;
  esac

  # Start critical services that deploy may have left in inactive/dead state.
  # reset-failed only clears the failure counter — it does NOT start the service.
  # The monitor365 agent in particular dies on start-limit-hit and never recovers
  # without an explicit start (the agent-watchdog timer covers this too, but
  # starting here avoids waiting up to 5 minutes).
  if systemctl is-enabled --quiet monitor365.service 2>/dev/null && ! systemctl is-active --quiet monitor365.service 2>/dev/null; then
    echo "Starting monitor365.service (was enabled but inactive)..."
    sudo systemctl start monitor365.service 2>/dev/null || true
  fi

  # Re-stop a wedged FastFlowLM (EADDRINUSE corpse) AFTER the switch: the
  # switch transaction's target cascade re-arms a stopped-but-enabled socket
  # (observed 2026-09-09 17:19:33 — "Listening on" seconds into activation),
  # after which every :52625 client connection re-triggers a doomed backend
  # start that churns toward start-limit-hit — and one such start landing
  # inside a FUTURE switch transaction is the exit-4 profile-skip class
  # (2026-09-09 16:20). Only a reboot clears the corpse; until then keep both
  # units down post-deploy so consumers fail fast instead of churning.
  if timeout 15 journalctl -u fastflowlm.service -n 30 --no-pager 2>/dev/null | grep -q 'bind: Address already in use'; then
    flm_post_state=$(systemctl show fastflowlm.service -p ActiveState --value 2>/dev/null || echo inactive)
    flm_post_socket_state=$(systemctl show fastflowlm.socket -p ActiveState --value 2>/dev/null || echo inactive)
    if [ "$flm_post_state" != "inactive" ] || [ "$flm_post_socket_state" != "inactive" ]; then
      echo "⚠ re-stopping wedged flm socket+service (the switch re-armed them; only a reboot clears the corpse)"
      sudo systemctl stop fastflowlm.socket fastflowlm.service 2>/dev/null || true
      sudo systemctl reset-failed fastflowlm.service 2>/dev/null || true
    fi
  fi

  # Caddy is deliberately NOT restarted here: the module pins
  # services.caddy.enableReload = false, so the nixpkgs module wires
  # restartTriggers = configFile and switch-to-configuration itself
  # restarts caddy on config changes (restart-over-reload doctrine, F68
  # 2026-10-25). The old band-aid restart ("reload broken by PrivateTmp")
  # was a misattribution — the 2026-08-08 exit-4 was ExecReload pointing
  # at a config path nixpkgs no longer renders — and after the 26.11
  # bump re-armed reload it double-bounced the LAN edge after the stc
  # restart had already applied the generation. Removed 2026-11-24.

  # Restart provisioner oneshots that switch-to-configuration skips.
  # Type=oneshot + RemainAfterExit=true services stay in "active (exited)" state
  # after their first run. switch-to-configuration does NOT restart them even
  # when restartTriggers change. This means provisioning fixes deployed to the
  # Nix store never re-run without an explicit restart.
  # forgejo-hermes-token: RemainAfterExit oneshot — re-runs re-install the
  # staged token as /run/hermes-forgejo-token after deploys that change the
  # hermes user/group or the token scripts.
  # ai-meter-keys: idempotent client-key mint — a deploy adding a NEW
  # consumer to services.ai-meter.clients must mint its /run/ai-meter-keys
  # entry before the restarted daemon references it (stc never re-runs
  # oneshots; existing keys are never regenerated, so re-runs converge).
  # crowdsec-setup: the nixpkgs crowdsec module's hub install/upgrade +
  # machine-register oneshot (PR #446307) — deploy-time re-run converges
  # hub collection changes (directly multi-user-enabled, so the is-enabled
  # gate admits it; re-runs are idempotent hub no-ops).
  # media-atlas-pg-ro: idempotent read-only grant converger (media_atlas
  # role on the immich DB; the immich-api-key-provision pattern) —
  # re-runs converge grants + default privileges + the smart_search
  # fingerprint echo. The inbound hub-key provisioner was retired with the
  # hub API key on 2026-12-04 (the hub logs in by session now).
  #   media-atlas-pg-ro and immich-api-key-provision left this loop on
  #   2026-11-25: one transaction in restart_media_atlas_provisioners
  #   (separate restarts bounce the hub twice).
  # media-atlas-backup-dir: mount-gated pool leaf creator for the nightly
  # journal dump dir (cv-backup-dir pattern; C10.3).
  # rust-cache-projects-links: idempotent ~/projects/<p>/target symlink
  # converger, mount-gated on the Samsung projects subvol (2026-10-28
  # plan; the cv-backup-dir mount-gated pattern — a detached Samsung makes
  # the restart fail loud, never shadow-write).
  # crush-daily-backup-dir: mount-gated pool leaf creator for the nightly
  # event-store backup dir (cv-backup-dir pattern; the crush-daily backup
  # leg was enabled 2026-11-02 and its target lives on /mnt/pool).
  # signoz-retention: converges metrics/traces/logs TTLs to
  # services.signoz.retentionDays through SigNoz's settings API (a fresh
  # SigNoz rev re-seeds migrator defaults; re-run converges).
  # immich-api-key-provision: idempotent API-key converger for every
  # services.immich.apiKeys.<name> (direct api_key INSERT via peer-auth
  # postgres + 0400 key-file render, lib/immich-api-key-provision.nix) —
  # re-runs converge after DB restores; a FRESH mint try-restarts the
  # declared consumer units.
  phase "Provisioner convergence (restart oneshots) ==="
  # hydra-secrets: idempotent host-secret bootstrap (existing files never rewritten).
  # (hydra-forgejo-token is restarted by its own is-active block below:
  # it is only indirectly enabled, forgejo-hermes-token pattern.)
  # hydra-provision: idempotent converger for the Hydra project, jobsets,
  # Forgejo webhooks and the owner admin role.
  # hydra-backup-dir: mount-gated pool leaf creator for the nightly dump.
  for provisioner in signoz-provision signoz-retention pocket-id-provision browser-history-oidc-setup browser-history-agent-token-provision forgejo-generate-token hydra-secrets hydra-provision hydra-backup-dir forgejo-oidc-setup forgejo-ssh-keys forgejo-hermes-token twenty-fix-collation dnsblockd-attach-ip crowdsec-setup bank-sync-storage-dir google-sync-dirs audible-sync-dirs audiblesync-backup-dir cv-backup-dir crm-backup-dir inboxclean-backup-dir miniflux-backup-dir paperless-db-backup-dir browser-history-backup-dir crush-daily-backup-dir discordsync-db-backup-dir clickhouse-db-backup-dir miniflux-oidc-setup miniflux-feeds-setup llama-rag-model-fetch hermes-github-verify tq-storage-dir tq-bootstrap boot-mirror-sync hot-user-caches-nix-bootstrap restic-app-dumps-setup discordsync-attachments-dir borg-offsite-dir geometrikks-db-provision geometrikks-backup-dir restic-storage-history-setup ai-meter-keys opencloud-storage-dir monitor365-helper-storage-dir media-atlas-archive-perms media-atlas-backup-dir rust-cache-projects-links dnsblockd-allowlist-backup-dir timesheets-backup-dir invoices-dashboard-backup-dir summit-planner-backup-dir reports-system-backup-dir home-assistant-backup-dir touchbase-backup-dir grimmory-backup-dir gmbhg-backup-dir; do
    # borg-offsite-dir: idempotent /mnt/hot/borg cache-dir bootstrap (offsite
    # Borg leg; gated on services.offsite-borg.enable — re-run converges).
    # restic-app-dumps-setup: idempotent repo-password bootstrap (creates
    # /var/lib/restic-app-dumps/password once; re-run converges).
    # restic-storage-history-setup: same pattern for the storage-collector
    # history repo (/var/lib/restic-storage-history/password once).
    # miniflux-oidc-setup: converges miniflux users.openid_connect_id to the
    # Pocket ID user id — re-links after a Pocket ID DB recreation (its subs
    # change; stale sub = every SSO login 400s) and links fresh hosts.
    # miniflux-feeds-setup: converges services.miniflux.feeds (add + re-apply
    # title/category, never delete) and lifts the 3-failed-fetch cap that
    # silently stops a feed's refresh.
    # boot-mirror-sync: refreshes the Samsung 2nd-boot ESP after every
    # switch — the sd-boot builder only writes /boot (nixpkgs
    # mirroredBoots is grub-only), and the mirror must never boot a
    # generation older than the QLC menu.
    # hot-user-caches-nix-bootstrap: idempotent subvolume creator pulled
    # in at boot by its automount unit (oneshot + RemainAfterExit=true, so
    # stc never re-runs it on script changes — the deploy-restart-audit
    # trap). Deploy-time re-run converges creation/chown/chmod policy
    # changes; cost when already converged is one `btrfs subvolume show`.
    # (The go-build sibling was removed with its cache entry 2026-09-20 —
    # the HM-symlink canonicalization trap; see hot-user-caches.nix.)
    # discordsync-attachments-dir: mount-gated pool leaf creator for the
    # attachment archive — must exist before discordsync's namespace setup
    # reads its ReadWritePaths.
    # audible-sync-dirs: same pattern — pool leaf dirs for the weekly
    # Audible library archive (docs/services/audible-sync.md).
    # audiblesync-backup-dir: same pattern — pool leaf dir for the
    # audiblesync WebUI's nightly SQLite DB backup
    # (docs/services/audiblesync.md).
    # browser-history-backup-dir: mount-gated pool leaf creator for the
    # nightly DB dump dir (cv-backup-dir pattern).
    # dnsblockd-allowlist-backup-dir: mount-gated pool leaf creator for
    # the allowlist pool copy (cv-backup-dir pattern).
    # crm-backup-dir: mount-gated pool leaf creator for the nightly
    # Kith journal snapshot dir (cv-backup-dir pattern).
    # timesheets-backup-dir + invoices-dashboard-backup-dir: same pattern —
    # pool leaf dirs for the two new 2026-11-10 services' nightly backups.
    # reports-system-backup-dir: same pattern — pool leaf dir for the
    # reports-system nightly backup (docs/services/reports-system.md).
    # touchbase-backup-dir: same pattern, a pool leaf dir for the nightly
    # copy of the touchbase event store (docs/services/touchbase.md).
    # grimmory-backup-dir: same pattern — pool leaf dir for the nightly
    # Grimmory MariaDB dump.
    # gmbhg-backup-dir: same pattern — pool leaf dir for the nightly copy
    # of the HGB engine's store (docs/services/gmbhg.md).
    # (netbird-evox2-login lives in the explicit block below — indirect
    # pull + is-enabled flake mid-switch.)
    # timeout 10 (2026-10-17, M13): during a wedged boot transaction
    # (netbird-evox2-login infinite-boot class) a systemctl query against
    # the Manager can HANG indefinitely — one hung is-enabled stalled the
    # whole convergence phase. A timeout here reads as "not enabled" (skip):
    # correct under the gate's semantics, self-heals on the next deploy.
    if timeout 10 systemctl is-enabled --quiet "$provisioner.service" 2>/dev/null; then
      echo "Restarting provisioner: $provisioner.service"
      # Heavy convergence units get a bigger budget (model fetches and DB
      # schema migrations legitimately run minutes; the job continues
      # server-side either way — the budget only bounds the deploy's wait).
      case "$provisioner" in
      llama-rag-model-fetch) deploy_restart "$provisioner" 600 ;;
      *) deploy_restart "$provisioner" ;;
      esac
    fi
  done

  restart_media_atlas_provisioners

  # crush-hot-db-migrate: daily-timer oneshot converging per-project
  # crush DBs onto /mnt/hot (Samsung TLC). Deploy-time convergence
  # matters because new sessions create fresh QLC-root .crush dirs; the
  # unit self-skips while crush sessions are live. It left the provisioner
  # loop above (2026-10-06): the unit is now timer-pulled static (OnBootSec
  # boot convergence, no multi-user gating), so `is-enabled` returns rc=1
  # and the loop would silently skip it — the restart is unconditional
  # here instead (RemainAfterExit=true: restart = re-run, converges; the
  # name staying in this file keeps the deploy-restart-audit green).
  echo "Restarting provisioner: crush-hot-db-migrate.service (explicit, timer-static)"
  deploy_restart crush-hot-db-migrate 300

  # grimmory-provision: timer-triggered at boot (timer-static, so the
  # is-enabled-gated loop above skips it). Run it explicitly after deploy so
  # the local admin bootstrap, library creation and Pocket ID OIDC settings
  # converge immediately instead of waiting for the boot timer.
  if timeout 10 systemctl cat grimmory-provision.service >/dev/null 2>&1; then
    echo "Starting provisioner: grimmory-provision.service (explicit, timer-static)"
    deploy_restart grimmory-provision 600
  fi

  # netbird-evox2-login: enrollment oneshot — systemd 261 never queues
  # it from netbird-evox2.service.wants (see modules/nixos/services/
  # netbird.nix), and stc never restarts oneshots; the deploy-time
  # restart both starts it after the first flipped deploy and re-runs
  # enrollment when the sops setup key rotates (NeedsLogin-guarded, a
  # no-op while Connected). UNCONDITIONAL (crush-hot-db-migrate pattern):
  # during the switch window `is-enabled` intermittently returns rc=1 for
  # this indirectly-pulled unit — the gated loop above silently skipped it
  # on the 2026-10-10 13:14 deploy (journal-proven) while the same query
  # returns "enabled" once the box settles.
  echo "Restarting provisioner: netbird-evox2-login.service (explicit, indirect-pull)"
  deploy_restart netbird-evox2-login 180

  # Leave a live polkit authentication agent behind (see polkit_agent_heal).
  polkit_agent_heal

  # discordsync-db-heal: RemainAfterExit oneshot pulled INDIRECTLY by
  # discordsync (is-enabled returns rc=1, so the loop above skips it). A
  # boot that times it out under IO pressure (2026-09-14: the 10-min budget
  # died inside the boot storm) stays failed until the next reboot — the
  # idempotent integrity check then never runs all boot. Failed-gated +
  # --no-block: a healthy check must not delay the deploy by re-running the
  # minutes-long scan, and a slow re-run must not stall the deploy either.
  # is-failed alone is DEAD on failed-unit deploys: the exit-4 branch above
  # ran the GLOBAL reset-failed, erasing every failed state before these
  # legs run. Hence the membership gate against the pre-reset capture —
  # without it the restart could never fire (2026-11-03: the
  # discordsync-immich-verify daily 403 sat invisible through 4 deploys).
  if systemctl is-failed --quiet discordsync-db-heal.service 2>/dev/null ||
    grep -q '^discordsync-db-heal\.service' <<<"${_failed_before_reset:-}"; then
    echo "Restarting failed oneshot: discordsync-db-heal.service (no-block)"
    sudo systemctl reset-failed discordsync-db-heal.service 2>/dev/null || true
    sudo systemctl start --no-block discordsync-db-heal.service 2>/dev/null || true
  fi

  # discordsync-immich-verify: timer-driven oneshot with no [Install] (the
  # daily timer owns scheduling; the sops secret's restartUnits own rotation),
  # so the provisioner loop skips it. If a rejected API key failed it, a fix
  # converges here instead of waiting for the next daily tick — gated on the
  # pre-reset captured set too (see the db-heal leg above for why is-failed
  # alone is dead on failed-unit deploys, 2026-11-03).
  if systemctl is-failed --quiet discordsync-immich-verify.service 2>/dev/null ||
    grep -q '^discordsync-immich-verify\.service' <<<"${_failed_before_reset:-}"; then
    echo "Restarting failed oneshot: discordsync-immich-verify.service (no-block)"
    sudo systemctl reset-failed discordsync-immich-verify.service 2>/dev/null || true
    sudo systemctl start --no-block discordsync-immich-verify.service 2>/dev/null || true
  fi

  # Restart dnsblockd AFTER dnsblockd-oidc-secret so a rotated Pocket ID client
  # secret takes effect. The bridge oneshot is RemainAfterExit=true and only
  # wantedBy=dnsblockd.service (is-enabled returns rc=1 for indirect units —
  # the provisioner loop above skips it), and dnsblockd reads the env file via
  # EnvironmentFile at process start only. Without this, a provisioner-rotated
  # secret never reaches the running daemon (2026-08-22: dnsblockd SSO broken
  # after a crash-recovery secret regeneration because neither unit restarted).
  if systemctl is-active --quiet dnsblockd-oidc-secret.service 2>/dev/null; then
    echo "Restarting dnsblockd-oidc-secret.service + dnsblockd.service (reload OIDC client secret)"
    sudo systemctl restart dnsblockd-oidc-secret.service 2>/dev/null || true
    sudo systemctl restart dnsblockd.service 2>/dev/null || true
  fi

  # CV's Pocket ID bridge, same desync class as dnsblockd above (found by the
  # deploy-restart-audit eval guard 2026-09-14): cv-oidc-env is only
  # wantedBy=cv-server.service (indirect — the provisioner loop's is-enabled
  # gate skips it) and cv-server reads the CV_OIDC_CLIENT_SECRET env file at
  # process start only. A provisioner-rotated secret would otherwise never
  # reach the running server.
  # cv-server restarts ONLY when the re-rendered env actually CHANGED: every
  # cv-server start replays the full CRM event history and the syncer's
  # idempotency is in-memory only (companies dedupe via find-before-create,
  # opportunities DO NOT) — the unconditional restart duplicated 10,489
  # opportunities on 2026-10-03 16:17. Drop this gate only after the CV
  # syncer grows a durable replay checkpoint.
  if systemctl is-active --quiet cv-oidc-env.service 2>/dev/null; then
    cv_env="/var/lib/cv-oidc/client-secret.env"
    cv_before="$(sha256sum "$cv_env" 2>/dev/null || echo absent)"
    sudo systemctl restart cv-oidc-env.service 2>/dev/null || true
    cv_after="$(sha256sum "$cv_env" 2>/dev/null || echo absent)"
    # Decision lives in the lib (contract-tested by
    # scripts/check-cv-oidc-gate.sh — the echo strings are the deploy-output
    # smoke contract, byte-stable).
    # shellcheck source=scripts/lib/cv-oidc-gate.sh
    # shellcheck disable=SC1091
    source "$PWD/scripts/lib/cv-oidc-gate.sh"
    if cv_oidc_gate_decide "$cv_before" "$cv_after"; then
      sudo systemctl restart cv-server.service 2>/dev/null || true
    fi
  fi

  # Hydra's Forgejo tokens, same indirect-unit class as cv-oidc-env above
  # (deploy-restart-audit, 2026-12-15): hydra-forgejo-token is only
  # wantedBy=forgejo.service, so the provisioner loop's is-enabled gate
  # skips it. Re-runs revalidate both tokens and re-install the evaluator's
  # credential and the commit-status authorization; hydra-notify reads that
  # authorization at start only, so it restarts with the token unit.
  if systemctl is-active --quiet hydra-forgejo-token.service 2>/dev/null; then
    sudo systemctl restart hydra-forgejo-token.service 2>/dev/null || true
    sudo systemctl restart hydra-notify.service 2>/dev/null || true
  fi

  # CI View's Forgejo token, same indirect-unit class as hydra-forgejo-token
  # above (found by the deploy-restart-audit eval guard 2026-12-26):
  # forgejo-ciview-token is only wantedBy=forgejo.service, so the
  # provisioner loop's is-enabled gate skips it. A re-run revalidates the
  # read-only token and re-installs it for the viewer; the viewer reads the
  # token at its start only, so it restarts when the re-run changed it.
  if systemctl is-active --quiet forgejo-ciview-token.service 2>/dev/null; then
    ciview_token_before=$(sudo cat /run/ciview-forgejo-token 2>/dev/null | sha256sum | cut -d' ' -f1 || true)
    sudo systemctl restart forgejo-ciview-token.service 2>/dev/null || true
    ciview_token_after=$(sudo cat /run/ciview-forgejo-token 2>/dev/null | sha256sum | cut -d' ' -f1 || true)
    if [ -n "$ciview_token_before" ] && [ "$ciview_token_before" != "$ciview_token_after" ]; then
      echo "Restarting ciview.service (its Forgejo token changed)"
      deploy_restart ciview
    fi
  fi

  # The CI runner's checkout token, same indirect-unit class as
  # forgejo-ciview-token above (added with the 2026-12-29 host-mode
  # checkout-credentials fix): forgejo-ci-checkout-token is only
  # wantedBy=forgejo.service. A re-run revalidates the token and
  # re-installs it at /run/forge-ci-checkout-token; the runner's git
  # credential helper reads that file at every checkout, so no consumer
  # restart is needed when the token changes.
  if systemctl is-active --quiet forgejo-ci-checkout-token.service 2>/dev/null; then
    sudo systemctl restart forgejo-ci-checkout-token.service 2>/dev/null || true
  fi

  # Kith CRM's Pocket ID bridge, same indirect-unit class as cv-oidc-env
  # (found by the deploy-restart-audit eval guard 2026-10-10): crm-oidc-env
  # is only wantedBy=crm-server.service (the provisioner loop's is-enabled
  # gate skips it) and crm-server reads CRM_OIDC_CLIENT_SECRET from the env
  # file at process start only. Gated on the DAEMON (geometrikks pattern):
  # before the first provision run the bridge exits 0 without writing the
  # env file, so gating on the bridge itself would skip that first converge.
  # The unconditional crm-server restart is safe: the event-sourced journal
  # replays idempotently on every boot (durable projections).
  if systemctl is-active --quiet crm-server.service 2>/dev/null; then
    echo "Restarting crm-oidc-env.service + crm-server.service (converge OIDC env)"
    sudo systemctl restart crm-oidc-env.service 2>/dev/null || true
    sudo systemctl restart crm-server.service 2>/dev/null || true
  fi

  # GeoMetrikks' Pocket ID bridge, same indirect-unit class as cv-oidc-env —
  # but GATED ON THE DAEMON (paperless-oidc-setup pattern): the bridge is
  # ConditionPathExists-gated on the Pocket ID client secret and sits
  # INACTIVE (condition-skip) until pocket-id-provision has created the
  # client; gating on the bridge would skip the very first converge.
  if systemctl is-active --quiet geometrikks.service 2>/dev/null; then
    echo "Restarting geometrikks-oidc-env.service + geometrikks.service (converge OIDC env)"
    sudo systemctl restart geometrikks-oidc-env.service 2>/dev/null || true
    sudo systemctl restart geometrikks.service 2>/dev/null || true
  fi

  # Forgejo's dedicated-subvol bootstrap (G1, forgejo.nix): indirect oneshot
  # (wantedBy=var-lib-forgejo.mount — fstab-pulled, so the provisioner loop's
  # is-enabled gate skips it), RemainAfterExit=true. Idempotent subvol-create;
  # restarting on deploy converges bootstrap-script fixes (perms/ownership)
  # without waiting for the next mount activation at boot. MUST precede any
  # forgejo restart in this list so the subvol exists before the family gates
  # evaluate.
  if systemctl is-active --quiet forgejo-subvol-bootstrap.service 2>/dev/null; then
    echo "Restarting forgejo-subvol-bootstrap.service (converge forgejo subvol)"
    sudo systemctl restart forgejo-subvol-bootstrap.service 2>/dev/null || true
  fi

  # Restart browser-history AFTER browser-history-oidc-setup (fresh OAuth2 env
  # file) AND AFTER dnsblockd above: its mkOidcGate only proves DNS was up when
  # the gate ran — restarting dnsblockd after browser-history leaves a window
  # where the gate passed, dnsblockd stops mid-deploy, and the Go resolver falls
  # through to 9.9.9.9 → exit 69 (live 2026-09-06 18:00, self-healed 2min later).
  # dnsblockd-first lets the gate's 300s curl-poll wait out the blocklist reload.
  if systemctl is-enabled --quiet browser-history.service 2>/dev/null; then
    echo "Restarting browser-history.service (reload OAuth2 env file)"
    sudo systemctl restart browser-history.service 2>/dev/null || true
  fi

  # Restart miniflux AFTER pocket-id-provision so a rotated Pocket ID client
  # secret re-binds via LoadCredential: the credential file is bind-mounted at
  # PROCESS START, so a running miniflux keeps answering OIDC logins with the
  # stale secret otherwise (same class as the paperless-web restart below —
  # miniflux just skips the env-file bridge because it reads the secret
  # directly via OAUTH2_CLIENT_SECRET_FILE=%d/...). is-active gate: a stopped
  # unit is converged by the next start, no restart needed.
  if systemctl is-active --quiet miniflux.service 2>/dev/null; then
    echo "Restarting miniflux.service (re-bind OIDC LoadCredential)"
    sudo systemctl restart miniflux.service 2>/dev/null || true
  fi

  # Restart paperless-web AFTER paperless-oidc-setup so it reloads the Pocket
  # ID SSO env file (same secret-bridge class as dnsblockd above: paperless
  # reads EnvironmentFile at process start only). Gated on paperless-WEB, not
  # the bridge: the bridge is ConditionPathExists-gated on the Pocket ID
  # secret and sits INACTIVE (condition-skipped) until pocket-id-provision
  # has created the client — gating on it would skip the very first converge
  # (chicken-and-egg, live 2026-09-02). A bridge restart without the secret
  # is a clean condition-skip no-op.
  if systemctl is-active --quiet paperless-web.service 2>/dev/null; then
    echo "Restarting paperless-oidc-setup.service + paperless-web.service (reload OIDC env file)"
    sudo systemctl restart paperless-oidc-setup.service 2>/dev/null || true
    sudo systemctl restart paperless-web.service 2>/dev/null || true
  fi

  # Paperless dashboards: re-run the saved-view provisioner so spec changes
  # converge at deploy time. The unit is only wantedBy=paperless-web — an
  # INDIRECT unit the provisioner loop's is-enabled gate skips (dnsblockd
  # 2026-08-22 lesson) — and stc never re-runs oneshot+RemainAfterExit on
  # restartTriggers. Ordered after the OIDC block above so it converges
  # against the freshly restarted web (its preStart health-gate polls the
  # login page until Django binds).
  if systemctl is-active --quiet paperless-web.service 2>/dev/null; then
    echo "Restarting paperless-dashboard-provision.service (converge declarative saved views)"
    sudo systemctl restart paperless-dashboard-provision.service 2>/dev/null || true
  fi

  # paperless-gpt: re-mint the API token (idempotent drf_create_token) then
  # restart the daemon so a revoked/stale token converges at deploy time.
  # The daemon's Requires= alone would see the token oneshot active(exited)
  # and skip the re-mint (bank-sync-paperless-token semantics).
  if systemctl is-enabled --quiet paperless-gpt.service 2>/dev/null; then
    echo "Restarting paperless-gpt-token.service + paperless-gpt.service (converge minted token)"
    sudo systemctl restart paperless-gpt-token.service 2>/dev/null || true
    sudo systemctl restart paperless-gpt.service 2>/dev/null || true
  fi

  # Heal garbled btrbk receive targets + prune retention-expired snapshots at
  # deploy time (before the next nightly window) — see snapshots.nix
  # btrbk-pool-clean for why this must not race a live send. --no-block: the
  # unit's After= ordering makes it WAIT behind any still-running 24h btrbk
  # seed; a blocking restart would hang the deploy.
  echo "Enqueueing btrbk-pool-clean.service (garbled-receive GC + retention prune)"
  sudo systemctl start --no-block btrbk-pool-clean.service 2>/dev/null || true

  # Trigger the systemd-timer-monitor audit so the report is fresh after deploy.
  # The timer-driven oneshot (OnBootSec=2min) may not fire immediately after
  # activation. Using `start` (not `restart`) — it's a plain oneshot without
  # RemainAfterExit, so `start` runs it once and the timer picks up from there.
  if systemctl is-enabled --quiet systemd-timer-monitor-audit.service 2>/dev/null; then
    echo "Starting systemd-timer-monitor-audit.service (fresh report after deploy)"
    sudo systemctl start systemd-timer-monitor-audit.service 2>/dev/null || true
  fi

  # Trigger the GitHub→Forgejo mirror sync (mirror-github + reconcile +
  # re-interval) so post-deploy state converges immediately instead of at the
  # next hourly tick —
  # the reconcile-outcome gatus check stays red until the first COMPLETED run
  # publishes forgejo_mirror_reconcile.prom. Timer-driven oneshot: the service
  # unit itself is not enabled (only the timer is), so gate on the timer.
  # --no-block: a first-run mass migration (~200 repos, 2h budget) must never
  # block the deploy; converged runs take a few minutes.
  if systemctl is-enabled --quiet forgejo-github-sync.timer 2>/dev/null; then
    echo "Starting forgejo-github-sync.service (mirror + reconcile + re-interval, no-block)"
    sudo systemctl start --no-block forgejo-github-sync.service 2>/dev/null || true
  fi

  # Refresh SigNoz coverage metrics right after switch: the collector is
  # timer-only (up to 5-min lag otherwise), and the post-deploy smoke asserts
  # signoz_traces_missing 0 — without this the smoke races the timer (the
  # unexplained transient-FAIL-then-green class, 2026-08-31). `restart` (not
  # `start`) so it re-runs even if the unit sits active(exited).
  if systemctl cat signoz-coverage-metrics.service >/dev/null 2>&1; then
    echo "Restarting signoz-coverage-metrics.service (fresh coverage data for smoke)"
    sudo systemctl restart signoz-coverage-metrics.service 2>/dev/null || true
  fi

  # Reap zombie buildcache mounts + re-verify real I/O after switch. The unit is
  # ConditionPathExists-gated on the by-id device node: no-ops safely when the
  # USB SSD is unplugged, heals the mount when it is present.
  if systemctl cat buildcache-usb-recovery.service >/dev/null 2>&1; then
    echo "Running buildcache-usb-recovery.service (zombie reaper + remount)"
    sudo systemctl start buildcache-usb-recovery.service 2>/dev/null || true
  fi

  # Same for the dedicated Rust cache SSD (own mount + automount + udev rule).
  if systemctl cat rust-cache-usb-recovery.service >/dev/null 2>&1; then
    echo "Running rust-cache-usb-recovery.service (zombie reaper + remount)"
    sudo systemctl start rust-cache-usb-recovery.service 2>/dev/null || true
  fi

  # Same convergence for the pool: verifies the mount devt matches a live
  # member, remounts if stale, and restarts failed pool consumers. Exits
  # cleanly when the whole DAS is absent (DAS-link Gatus check owns that).
  if systemctl cat pool-usb-recovery.service >/dev/null 2>&1; then
    echo "Running pool-usb-recovery.service (pool zombie reaper + remount)"
    sudo systemctl start pool-usb-recovery.service 2>/dev/null || true
  fi

  # Fresh pool SMART metrics every deploy (stc never restarts inactive
  # oneshots): the "Pool Drives *" Gatus checks and pre-deploy §10 metric
  # presence validation both read these — without this the first deploy
  # after a boot races the 5-min timer and phantom-fails the next gate.
  if systemctl cat pool-smart-metrics.service >/dev/null 2>&1; then
    echo "Running pool-smart-metrics.service (fresh drive SMART metrics)"
    sudo systemctl restart pool-smart-metrics.service 2>/dev/null || true
  fi

  # Fresh agent-ingest metrics every deploy: "Browser History Agent Data"
  # pats browser_history_agents_active — without this the first deploy after
  # a boot races the 5-min timer and the textfile is absent.
  if systemctl cat browser-history-agent-metrics.service >/dev/null 2>&1; then
    echo "Running browser-history-agent-metrics.service (fresh agent ingest metrics)"
    sudo systemctl restart browser-history-agent-metrics.service 2>/dev/null || true
  fi

  # Run the buildcache GC after recovery so every deploy verifies the prune
  # path end-to-end (a silent pnpm failure hid here for a week) and reclaims
  # incident debris without waiting for the weekly Sun 05:00 timer.
  if systemctl cat buildcache-gc.service >/dev/null 2>&1; then
    echo "Running buildcache-gc.service (prune verification + reclaim)"
    sudo systemctl start buildcache-gc.service 2>/dev/null || true
  fi

  # Same per-deploy verification for the Rust cache GC (stale target dirs).
  if systemctl cat rust-cache-gc.service >/dev/null 2>&1; then
    echo "Running rust-cache-gc.service (stale target prune verification)"
    sudo systemctl start rust-cache-gc.service 2>/dev/null || true
  fi

  # Same per-deploy verification for sandbox cleanup: stc never restarts
  # inactive oneshots, so a unit change (e.g. hardening caps) would sit
  # unverified until the 4h timer — and this unit has silently failed across
  # multiple incidents (2026-07-18, 2026-08-16, 2026-09-06 EACCES on
  # nixbld-owned Go modcache trees). `start` re-runs a failed/inactive oneshot.
  if systemctl cat nix-build-cleanup.service >/dev/null 2>&1; then
    echo "Running nix-build-cleanup.service (sandbox cleanup verification)"
    sudo systemctl start nix-build-cleanup.service 2>/dev/null || true
  fi

  # One-time /data → pool migration (atticd, monitor365, monitor365-archive).
  # --no-block: the copy can take ~10-45 min; the deploy must not wait on it.
  # ConditionPathExists-gated: starts instantly as a no-op once migrated.
  # Failures surface via the unit's onFailure Discord alert + failed-unit list.
  if systemctl cat data-to-pool-migration.service >/dev/null 2>&1; then
    echo "Starting data-to-pool-migration.service (no-block, copy + verify + source cleanup)"
    sudo systemctl start --no-block data-to-pool-migration.service 2>/dev/null || true
  fi

  # One-time ActivityWatch data → pool migration with symlink cutover.
  # Same model as above: --no-block, ConditionPathIsDirectory-gated (skips
  # once the source is a symlink), onFailure Discord alert on failure.
  if systemctl cat activitywatch-data-to-pool.service >/dev/null 2>&1; then
    echo "Starting activitywatch-data-to-pool.service (no-block, copy + verify + symlink cutover)"
    sudo systemctl start --no-block activitywatch-data-to-pool.service 2>/dev/null || true
  fi

  # One-time DiscordSync attachments → pool migration (static unit, so the
  # provisioner loop's is-enabled gate would skip it). --no-block: the ~40 GB
  # copy + verify must not stall the switch flow on the shared USB HDD link;
  # the unit stops/restarts discordsync.service itself around the move.
  # ConditionPathIsDirectory-gated: skips instantly once the source is gone.
  if systemctl cat discordsync-attachments-migrate.service >/dev/null 2>&1; then
    echo "Starting discordsync-attachments-migrate.service (no-block, stop service + copy + verify + source cleanup)"
    sudo systemctl start --no-block discordsync-attachments-migrate.service 2>/dev/null || true
  fi

  echo ""
  phase "Waiting 10s for services to settle ==="
  sleep 10

  echo ""
  echo "=== Failed units ==="
  systemctl --failed --no-pager 2>/dev/null || true

  echo ""
  phase "Post-Deploy Smoke Test ==="
  smoke_rc=0
  if smoke_receipt=$(mktemp); then
    SYSTEMNIX_SMOKE_RECEIPT="$smoke_receipt" nix run .#post-deploy-check || smoke_rc=$?
    smoke_verdict=$(<"$smoke_receipt") || smoke_verdict=
    unlink "$smoke_receipt" || true
    case "$smoke_rc:$smoke_verdict" in
      0:passed) echo "✅ Post-deploy smoke test passed" ;;
      1:advisory) echo "⚠ Post-deploy smoke test completed with baseline failures — review above" ;;
      3:regression) echo "❌ NEW smoke failures vs the previous run's baseline — deploy exits 3 (regression signal)" ;;
      *)
        echo "❌ Post-deploy verification did not complete (check exit $smoke_rc). The system already switched; review the log and retry: nix run .#post-deploy-check"
        smoke_rc=70
        ;;
    esac
  else
    echo "❌ Could not create the post-deploy verification receipt. The system already switched; retry: nix run .#post-deploy-check"
    smoke_rc=70
  fi

  # Anchor assertion LAST (2026-09-20): an unanchored generation is more
  # dangerous than any smoke regression — a reboot REVERTS the system. The
  # 2026-09-20 12:15 incident showed rc=3 shadowing the anchor warning
  # (readers stopped at the smoke verdict and missed it), so this is a
  # distinct exit code checked after every recovery step has run:
  # 3 = smoke regression (anchored), 14 = reboot-revertible state.
  anchor_gen=$(latest_system_generation)
  if [ -n "$anchor_gen" ] && [ "$(readlink /run/current-system 2>/dev/null)" != "$(readlink "/nix/var/nix/profiles/system-${anchor_gen}-link" 2>/dev/null)" ]; then
    echo "❌ UNANCHORED: /run/current-system != system-${anchor_gen} profile — a REBOOT WILL REVERT. Re-run: nix run .#deploy"
    exit 14
  fi

  # Third leg of the same class (2026-11-25 gen-1030 revert): live and
  # profile-anchored but with NO boot entry also reverts on reboot (an
  # exit-4 activation leaves exactly that shape). Checked here, before the
  # smoke exit, for the same reason as the profile anchor: no smoke verdict
  # may shadow it. An unreadable ESP is a WARN, never a pass.
  cur_system="$(readlink /run/current-system 2>/dev/null)"
  boot_entry_status=$(boot_entry_anchor_status "$cur_system")
  case "$boot_entry_status" in
  ok) ;;
  unanchored:*)
    echo "❌ UNANCHORED (boot entry): $boot_entry_status — a REBOOT WILL REVERT. Repair: sudo $cur_system/bin/switch-to-configuration boot && sudo systemctl restart boot-mirror-sync, then re-verify: nix run .#pre-reboot-check"
    exit 14
    ;;
  *) echo "⚠ Boot-entry anchor not verified ($boot_entry_status) — before any planned reboot run: nix run .#pre-reboot-check" ;;
  esac

  case "$smoke_rc" in
  3)
    exit 3
    ;;
  70)
    exit 70
    ;;
  esac
else
  echo ""
  echo "❌ Deploy aborted — fix pre-deploy failures first"
  exit 1
fi

# Reached only when the run finished its own work. The EXIT trap treats a 0
# WITHOUT this marker as an unfinished run, because a SIGPIPE death reaches
# it as 0 (see the note above deploy_exit_record).
DEPLOY_REACHED_END=1
