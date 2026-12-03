#!/usr/bin/env bash
# crash-triage.sh — step 0 of EVERY crash diagnosis (stability plan
# M10/F38-F39): reset reasons, un-evidenced-crashed-boot sweep, vacuum
# clock, and the per-boot guard/thermal census that feeds the
# freeze-family discriminator fork (docs/agents/stability.md — pick
# branch A/B/C BEFORE deep-diving drivers).
#
# Since freeze #68 (2026-12-02): a boot carrying elfcorehdr= on its
# KERNEL command line is the kdump capture kernel's boot - it follows a
# panic-class cut of the previous boot and is printed as end-kind
# [capture-boot], never as a second crash.  Abrupt boots gain a dump=
# field: what the capture boot left in /var/crash (saved(<dir>) /
# no-dump(deadman) / no-dump(emergency) / no-dump), and the kdump=
# token carries a +2 suffix when only the boot AFTER the capture boot
# holds the archived pstore dump.
#
# A journal-less capture boot (the path since 2026-12-03: kdump-save
# saves and reboots before /var/log/journal is mounted, so that boot is
# invisible to the journal) is read by census over the crashed boot's
# own window [end - 60 s, end + NOJOURNAL_WINDOW_S]: dump=saved(<dir>)
# or no-dump(deadman) when /var/crash holds them, else
# -(no-capture-boot); kdump=archived-in-capture-boot names the pstore
# archive directory the capture boot wrote itself (kdump-save runs
# after systemd-pstore), else -(no-capture-boot) / -(window-unreadable).
#
# Seams (selftest): JOURNALCTL (stub), DOCS_ROOT (fixture evidence
# dir), JOURNAL_CAP_BYTES (vacuum math), CRASH_DIR (fixture dump dir),
# PSTORE_ARCHIVE_ROOT (fixture pstore archive).
set -euo pipefail

# 6 boots (2026-11-27): the census of docs/agents/stability.md ("Freeze
# census", regenerated with --boots 6) is the documented reading; the default
# and the doc disagreed since 2026-10-28.
BOOTS=6
JOURNALCTL="${JOURNALCTL:-journalctl}"
DOCS_ROOT="${DOCS_ROOT:-$(cd "$(dirname "$0")/.." && pwd)}"
JOURNAL_CAP_BYTES="${JOURNAL_CAP_BYTES:-8589934592}"
# Crash-dir census: what a kexec left for a crash lives under /var/crash
# (the capture boot's dump dir, or a deadman note when it could not save).
CRASH_DIR="${CRASH_DIR:-/var/crash}"
# Association window around the capture boot: kdump-save writes the dump
# dir seconds into the capture boot, a deadman note lands before its
# reboot; +-60 s covers both plus clock skew between journal and stamps.
CRASH_WINDOW_S=60
# How long after an abrupt end a journal-less capture boot may still land
# its dump (kexec at once, or minutes later behind a watchdog reset).
NOJOURNAL_WINDOW_S=900

while [ $# -gt 0 ]; do
  case "$1" in
  --boots)
    BOOTS="$2"
    shift 2
    ;;
  -h | --help)
    sed -n '2,28p' "$0" >&2
    exit 0
    ;;
  *)
    echo "crash-triage: unknown flag: $1" >&2
    exit 2
    ;;
  esac
done

# --- Boot inventory ------------------------------------------------------
# Format: "offset fullid start end".  Oldest first from journalctl; we
# reverse to newest-first, keep N+1 (the boot AFTER a crash carries its
# reset reason).
mapfile -t bootlist < <("$JOURNALCTL" --list-boots --no-pager 2>/dev/null | tail -n $((BOOTS + 1)) | tac)
[ ${#bootlist[@]} -ge 2 ] || {
  echo "crash-triage: need >=2 boots from --list-boots" >&2
  exit 1
}

# Reset-reason line of the PREVIOUS boot, read from boot N's kernel log
# (the reason lives in the NEXT boot, never the dying one).  NOTE: no
# `| head -1` under pipefail — rg with multiple matches + head = SIGPIPE
# = silently "none" (live-caught 2026-10-28).
reset_reason_for() { # full-boot-id -> prints reason or "none"
  local reason
  reason=$("$JOURNALCTL" -b "$1" -k --no-pager 2>/dev/null | rg -m1 -o 'Previous system reset reason \[[^]]*\]: .*') || true
  echo "${reason:-none}"
}

# FULL-COUNT censuses (the F35 rule: head-truncated censuses lie).
census() { # full-id pattern -> count
  local n
  n=$("$JOURNALCTL" -b "$1" --no-pager 2>/dev/null | rg -c "$2") || n=0
  echo "${n:-0}"
}

# First line of a saved vmcore-dmesg.txt carrying a fixed needle - the
# panic text and the blocked-task line are what a dump is pulled for.
crash_dump_line() { # <file> <fixed needle> <fallback> -> first matching line, else fallback
  local m
  m=$(rg -m1 -F -- "$2" "$1" 2>/dev/null) || true
  printf '%s' "${m:-$3}"
}

# Kill-pass memcg gap (the Oct-28 cascade class): `Out of memory: Killed
# process` lines whose pid has NO `oom-kill:...task_memcg=` line — the
# kernel only prints task_memcg for its SELECTED victim per pass, so
# per-victim memcg gaps must be COUNTED here and JOINED downstream
# (boot-evidence-pull.sh bep_killpass_join), never inferred.
oom_memcg_gap() { # full-id -> "attested/killed"
  "$JOURNALCTL" -b "$1" --no-pager 2>/dev/null | awk '
    /oom-kill:.*task_memcg=/ && match($0, /pid=[0-9]+/) {
      seen[substr($0, RSTART + 4, RLENGTH - 4)] = 1
    }
    /Out of memory: Killed process/ && match($0, /Killed process [0-9]+/) {
      n++
      if (substr($0, RSTART + 15, RLENGTH - 15) in seen) a++
    }
    END { printf "%d/%d", a + 0, n + 0 }'
}

shutdown_ceremony() { # full-id -> 1 if PID-1 final-target markers exist
  # USER managers also log "Reached target Shutdown" when sessions close
  # mid-boot (the stability.md trap), and systemd[1] logs "Stopping X"
  # for ordinary unit stops — only the FINAL targets count as ceremony.
  local n
  n=$("$JOURNALCTL" -b "$1" --no-pager 2>/dev/null | rg -c 'systemd\[1\]: (Reached target (Shutdown|Power-Off|Reboot|Halt))') || n=0
  [ "${n:-0}" -gt 0 ] && echo 1 || echo 0
}

evidence_file_for() { # short-id -> path or empty
  ls "$DOCS_ROOT"/docs/status/tasks/*boot-"$1"*evidence*.md 2>/dev/null | head -1 || true
}

# The freeze-#68 shape (2026-12-02): the capture boot failed its mount
# chain, sat in EMERGENCY MODE for 10 minutes and kdump-save.service never
# ran, so /var/crash got no entry while the kdump= token still said the
# main kernel's panic was captured.  The journal of the capture boot is the
# evidence of that gap.
capture_emergency_unsaved() { # <capture boot id> -> rc 0 when EMERGENCY MODE and no kdump-save write
  local j
  j=$("$JOURNALCTL" -b "$1" --no-pager -o cat 2>/dev/null) || true
  case "$j" in
  *"Reached target Emergency Mode"*) ;;
  *) return 1 ;;
  esac
  case "$j" in
  *"kdump-save: wrote"*) return 1 ;;
  esac
  return 0
}

# --- EFI-pstore decoder ----------------------------------------------------
# Whose log a pstore dump is, and whether the capture kernel survived: the
# kdump= verdict of every boot that ended. The dump of a boot's death is
# archived by the NEXT boot (like the reset reason), so each line reads the
# boot processed just before it. Tokens: capture-kernel-OOM (the MAIN
# kernel's panic text is not in pstore), capture-kernel-panicked,
# main-kernel-panic-captured, none. A token alone never meant a dump
# EXISTS (see the dump= field). With a crash image loaded the capture
# kernel itself died of the inherited watermark four times (2026-11-23 and
# 2026-11-25), and /var/crash stayed empty: "a dump exists" never meant
# "the panic was captured".
pstore_lib="$(cd "$(dirname "$0")" && pwd)/lib/pstore-records.sh"
[ -r "$pstore_lib" ] || {
  echo "crash-triage: missing pstore decoder: $pstore_lib" >&2
  exit 1
}
# shellcheck source=lib/pstore-records.sh
. "$pstore_lib"

kdump_verdict() { # <next-boot id or ''> -> token, or the fetch state when the token is not established
  local facts token fetch
  facts=$(pstore_facts_for "$1")
  token=$(pstore_fact "$facts" token) || token=unknown
  fetch=$(pstore_fact "$facts" fetch) || fetch=unknown
  case "$fetch" in
  ok) printf '%s' "$token" ;;
  nonext) printf '%s' "no-next-boot" ;;
  *) printf '%s' "unknown(journal-unreadable)" ;;
  esac
}

echo "=== crash-triage: last $BOOTS boots (newest first) ==="
abrupt_boots=()
abrupt_branches=()
abrupt_evidence=()
clean_total=0
running_total=0
capture_total=0
i=0
newer_full=""
newer2_full=""
newer_is_capture=""
newer_start_epoch=""
newer_end_epoch=""
for line in "${bootlist[@]}"; do
  i=$((i + 1))
  [ "$i" -gt "$BOOTS" ] && break
  read -r offset full <<<"$(printf '%s\n' "$line" | awk '{print $1, $2}')"
  start=$(printf '%s\n' "$line" | awk '{print $4, $5, $6}')
  end=$(printf '%s\n' "$line" | awk '{print $8, $9, $10}')
  # Window epochs for the dump census below.  The zone NAME is dropped and
  # both stamps parse in the system's local zone, so stamp and window stay
  # in one frame even where a zone abbreviation does not resolve (the nix
  # sandbox has no tzdata).
  start_epoch=$(date -d "$(printf '%s\n' "$line" | awk '{print $4, $5}')" +%s 2>/dev/null) || true
  end_epoch=$(date -d "$(printf '%s\n' "$line" | awk '{print $8, $9}')" +%s 2>/dev/null) || true
  short="${full:0:8}"
  clean=$(shutdown_ceremony "$full")
  # trips metric counts EVERY action-line shape (fixed twice): the
  # socket-stop era ('action taken: sockets'), the ioPause era (live since
  # the Oct 28 18:06 mid-boot deploy, 'IO-PAUSE (trip' — both the
  # SIGSTOPped and the NO-eligible shapes are distinct trips), and since
  # 2026-11-26 the observe-only memory trips of a box with no socket and
  # no sacrifice unit ('action taken: I/O churn units only'). The
  # sockets-only grep undercounted freeze #38 by 10x (40 vs 412 real
  # trips, boot 0 0 vs 169); 'action taken: sockets' then missed every
  # observe-only trip the same way.
  trips=$(census "$full" 'action taken: |IO-PAUSE \(trip')
  throttle=$(census "$full" 'DEEP THROTTLE ENTER')
  # Guided-mode EPISODES, against the deep-cap APPLICATIONS above (the two
  # were conflated in the freeze ledger: 7 / 4 / 15 against 254 / 109 / 427).
  episodes=$(census "$full" 'THERMAL THROTTLE ENTER')
  oom=$(census "$full" 'invoked oom-killer')
  memcg_gap=$(oom_memcg_gap "$full")
  # S-0025 legs (2026-11-03): hung-task (D-state/writeback stall class —
  # `INFO: task X blocked for more than N seconds`), btrfs error/warning
  # census, kernel thermal events (zone trips print to kmsg; the guard's
  # own throttle lines are counted above).
  hung=$(census "$full" 'blocked for more than [0-9]+ seconds')
  btrfs_warn=$(census "$full" 'BTRFS (error|warning)')
  kthermal=$(census "$full" 'thermal.*temperatures?|critical temperature reached')
  # reset reason for the PREVIOUS boot, read from THIS boot's kernel log
  # (valid for every boot incl. the newest — boot 0 carries the last
  # crash's reason; "none" = previous boot ended cleanly or first boot)
  reason=$(reset_reason_for "$full")
  # kdump verdict of THIS boot's end, read from the next (newer) boot. The
  # running boot has none yet. An unreadable journal is a failed read, never
  # "none": the line says so and the boot is flagged below.
  is_capture=""
  if pstore_boot_is_capture "$full"; then
    is_capture=1
  fi
  if [ "$offset" = "0" ]; then
    kdump="pending(running)"
  elif [ -n "$is_capture" ]; then
    # The capture boot IS the kexec response to the previous boot's crash;
    # it carries no verdict of its own end.
    kdump="-(capture-boot)"
  else
    kdump=$(kdump_verdict "$newer_full")
    if [ -n "$newer_is_capture" ]; then
      # The next boot is the capture boot.  Since 2026-12-02 it reboots -f
      # within seconds and usually persists NO journal, so its pstore
      # import can land in the boot AFTER it instead: a zero-record
      # capture-boot answer is retried against that boot and marked +2
      # (a failed read there keeps the unreadable-journal semantics).
      case "$kdump" in
      none) kdump="$(kdump_verdict "$newer2_full")+2" ;;
      esac
    fi
  fi
  endkind="ABRUPT"
  [ "$clean" = "1" ] && endkind="clean"
  # A capture boot follows a panic-class cut of the PREVIOUS boot (its own
  # kernel command line carries elfcorehdr=): it is part of that crash's
  # evidence chain, not a second crash - never counted abrupt, never
  # flagged UNEVIDENCED, no discriminator proposal.
  [ -n "$is_capture" ] && endkind="capture-boot"
  # dump= — what the capture boot that followed this abrupt end left in
  # CRASH_DIR.  The kdump= pstore token alone never meant a dump exists
  # (freeze #68: kdump=main-kernel-panic-captured while kdump-save.service
  # never ran and /var/crash got no entry).
  dump=""
  saved=""
  if [ "$offset" = "0" ]; then
    dump="pending(running)"
  elif [ "$endkind" = "ABRUPT" ] && [ -n "$newer_is_capture" ]; then
    # Association window: the artifact's stamp (parsed from its NAME as
    # local time) must fall inside [capture boot start - 60 s, capture
    # boot end + 60 s] - /var/crash holds history from older crashes too.
    if [ -z "$newer_end_epoch" ]; then
      dump="pending(capture-boot-running)"
    else
      dump_lo=$((newer_start_epoch - CRASH_WINDOW_S))
      dump_hi=$((newer_end_epoch + CRASH_WINDOW_S))
      saved=$(pstore_crash_saved_dump "$CRASH_DIR" "$dump_lo" "$dump_hi")
      if [ -n "$saved" ]; then
        dump="saved($saved)"
      elif [ -n "$(pstore_crash_deadman "$CRASH_DIR" "$dump_lo" "$dump_hi")" ]; then
        dump="no-dump(deadman)"
      elif capture_emergency_unsaved "$newer_full"; then
        dump="no-dump(emergency)"
      else
        dump="no-dump"
      fi
    fi
  elif [ "$endkind" = "ABRUPT" ]; then
    # No capture boot is VISIBLE after this abrupt end. Since 2026-12-03
    # the capture boot saves and reboots -f before /var/log/journal is
    # mounted, so it leaves no journal at all and the boot list jumps
    # straight to the next main boot: census CRASH_DIR against this boot's
    # own window [end - 60 s, end + NOJOURNAL_WINDOW_S] (kexec is at once;
    # a watchdog reset adds minutes). An empty window is the honest
    # no-capture-boot answer (no kexec happened: watchdog or power-cut
    # class) - it cannot be told from a capture that wrote nothing.
    if [ -z "$end_epoch" ]; then
      dump="-(window-unreadable)"
    else
      dump_lo=$((end_epoch - CRASH_WINDOW_S))
      dump_hi=$((end_epoch + NOJOURNAL_WINDOW_S))
      saved=$(pstore_crash_saved_dump "$CRASH_DIR" "$dump_lo" "$dump_hi")
      if [ -n "$saved" ]; then
        dump="saved($saved)"
      elif [ -n "$(pstore_crash_deadman "$CRASH_DIR" "$dump_lo" "$dump_hi")" ]; then
        dump="no-dump(deadman)"
      else
        dump="-(no-capture-boot)"
      fi
      # The capture boot archives the EFI pstore records itself
      # (systemd-pstore runs before the save), so the next main boot's
      # journal holds none and kdump_verdict answers `none` although the
      # dump WAS captured. An archive dir named with the crash's own epoch
      # inside the window is that capture; nothing overrides a non-none
      # token or a failed read.
      if [ "$kdump" = none ] && [ -n "$(pstore_archive_dir_in_window "$PSTORE_ARCHIVE_ROOT" "$dump_lo" "$dump_hi")" ]; then
        kdump="archived-in-capture-boot"
      fi
    fi
  fi
  # discriminator branch proposal (docs/agents/stability.md fork)
  branch="?"
  if [ "$endkind" = "ABRUPT" ]; then
    if [ "$throttle" -ge 20 ] && [ "$trips" -ge 5 ]; then
      branch="C combined (storm+ceiling)"
    elif [ "$throttle" -ge 20 ]; then
      branch="A thermal"
    elif [ "$trips" -ge 5 ]; then
      branch="B livelock"
    else
      branch="A/B (census thin — pull evidence before branching)"
    fi
  fi
  ev="(evidence: "
  evfile=$(evidence_file_for "$short")
  [ -n "$evfile" ] && ev+="$(basename "$evfile")" || ev+="NONE"
  ev+=")"
  boot_line="- $short  $start -> $end  [$endkind] trips=$trips throttle_ENTER=$throttle throttle_episodes=$episodes oom=$oom oom-memcg-attested=$memcg_gap hung_task=$hung btrfs_warn=$btrfs_warn kthermal=$kthermal"
  [ -n "$dump" ] && boot_line+=" dump=$dump"
  echo "$boot_line kdump=$kdump → boot-evidence-pull kill-pass join"
  # The two lines a saved dump is pulled for, straight from vmcore-dmesg.txt.
  if [ -n "$saved" ]; then
    printf '    dump panic: %s\n' "$(crash_dump_line "$CRASH_DIR/$saved/vmcore-dmesg.txt" 'Kernel panic - not syncing' 'no panic line')"
    printf '    dump blocked-task: %s\n' "$(crash_dump_line "$CRASH_DIR/$saved/vmcore-dmesg.txt" 'blocked for more than' 'none')"
  fi
  if [[ $kdump == unknown* ]]; then
    echo "    !! KDUMP VERDICT UNREADABLE — the next boot's journal did not answer the pstore query; 'none' is NOT established"
  fi
  # Bookkeeping for the verdict block. offset 0 is the RUNNING boot:
  # "abrupt" there only means it has not shut down yet — counted as
  # running, NEVER paged on (same rule as the per-boot flag below).
  if [ "$offset" = "0" ]; then
    running_total=$((running_total + 1))
  elif [ -n "$is_capture" ]; then
    capture_total=$((capture_total + 1))
  elif [ "$endkind" = "ABRUPT" ]; then
    abrupt_boots+=("$short")
    abrupt_branches+=("$branch")
    abrupt_evidence+=("${evfile:+set}")
  else
    clean_total=$((clean_total + 1))
  fi
  echo "    reset-reason(in this boot, for previous): $reason"
  [ "$endkind" = "ABRUPT" ] && echo "    discriminator proposal: $branch  $ev"
  # offset 0 is the RUNNING boot — "abrupt" just means it has not shut
  # down yet; never page on it.
  if [ "$endkind" = "ABRUPT" ] && [ "$offset" != "0" ] && [ -z "$evfile" ]; then
    echo "    !! UNEVIDENCED CRASHED BOOT — pull evidence NOW: scripts/boot-evidence-pull.sh -b <offset> (journal vacuum eats oldest boots at the cap)"
  fi
  # The loop walks newest first: newer2_full is the boot AFTER the next
  # boot of the current one (the +2 pstore read), newer_* the next boot's
  # own facts (capture flag + window stamps).
  newer2_full="$newer_full"
  newer_full="$full"
  newer_is_capture="$is_capture"
  newer_start_epoch="$start_epoch"
  newer_end_epoch="$end_epoch"
done

# --- Verdict (S-0025): name the OPEN discriminators, never bury them ----
# A reviewer reads this line first: which boots died unexplained, which
# branch proposals are thin, what evidence is missing.
echo "=== verdict ==="
open_disc=""
idx=0
for s in "${abrupt_boots[@]-}"; do
  br=${abrupt_branches[$idx]:-?}
  ev=${abrupt_evidence[$idx]:-}
  [ -z "$ev" ] && open_disc+="${s}(NO-EVIDENCE) "
  case "$br" in
  "?" | "A/B"*) open_disc+="${s}(THIN-CENSUS) " ;;
  esac
  idx=$((idx + 1))
done
printf 'abrupt=%d clean=%d running=%d capture=%d' "${#abrupt_boots[@]}" "${clean_total:-0}" "$running_total" "$capture_total"
if [ -n "${open_disc//[[:space:]]/}" ]; then
  echo " — OPEN DISCRIMINATORS: ${open_disc}(pull evidence + deepen census before attributing drivers)"
elif [ "${#abrupt_boots[@]}" -gt 0 ]; then
  echo " — all abrupt boots have branch proposals + evidence; residual risk = branch-internal driver attribution only"
else
  echo " — no abrupt boots in window"
fi

# --- Vacuum clock --------------------------------------------------------
usage_line=$("$JOURNALCTL" --disk-usage --no-pager 2>/dev/null | head -1)
used=$(printf '%s\n' "$usage_line" | rg -o '[0-9]+\.?[0-9]*[Gg]' | head -1 | rg -o '[0-9]+\.?[0-9]*') || used=""
echo "=== vacuum clock ==="
echo "journal: ${usage_line:-unknown} | cap: $((JOURNAL_CAP_BYTES / 1073741824))G"
if [ -n "$used" ]; then
  awk -v u="$used" -v c=$((JOURNAL_CAP_BYTES / 1073741824)) 'BEGIN {
    head = c - u
    printf "headroom: %.1fG (%.0f%% of cap) — oldest boots are %s\n", head, head / c * 100, (head < 0.5 ? "AT THE VACUUM EDGE — pull evidence before anything journal-heavy" : "safe for now")
  }'
fi
