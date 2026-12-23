# shellcheck shell=bash
# wanted-timers-probe — post-deploy §31: every timer the running generation
# wants is running (2026-12-22).
#
# A timer stopped by hand outlives its reason. The watch of the television's
# boot hook failed at every run from 2026-12-21 10:49 (its unit could not
# read the owner's key); a session stopped its timer by hand at 07:21 the
# next morning to hold the noise, and nothing started it again: the fix
# reached the tree at 08:09, the deploys of that day were refused or failed,
# and the timer stayed off past noon. The laptop's runner watch lost ten
# hours the same way on 2026-12-19.
#
# This section lists the timers the RUNNING generation wants (a wants
# symlink under its systemd tree, a wanting unit that is itself active) and
# reads each one's state. Active is the only passing state. One that is
# inactive or failed is a WARN that names it, since when, and the command
# that stopped it where the sudo journal holds it. A WARN and never a FAIL:
# a stop by hand can be a containment (the four scrub timers of 2026-11-29
# were stopped on purpose until their fix was deployed), so this section
# starts nothing and fails no deploy; it says at every deploy what is still
# off. A timer that stops itself once its work is done is named in
# WANTED_TIMERS_INACTIVE_OK with its reason. A state that could not be read
# is not inactive: it is read once more, and a timer that stays unread is
# its own WARN (a probe that got no answer is no evidence).
#
# The verdict table is pure (wanted_timers_verdicts); the collector runs
# against fake systemctl and journalctl binaries in
# scripts/test-post-deploy-wanted-timers.sh (flake check
# post-deploy-wanted-timers-selftest). Every surface the section reads is
# env-overridable, so the section-only runner and the fixtures need no
# systemd.
#
# Sourced by post-deploy-check.sh; needs its report_* helpers.

WANTED_TIMERS_ROOT="${WANTED_TIMERS_ROOT:-/run/current-system/etc/systemd/system}"
# Timers that are inactive by design once they have run: each a name, a
# colon and its reason.
WANTED_TIMERS_INACTIVE_OK="${WANTED_TIMERS_INACTIVE_OK:-boot-metrics-emit.timer:its service stops it once the boot transaction has closed (modules/nixos/services/boot-metrics.nix)}"

# wanted_timer_stopper <timer> <inactive since, as systemd prints it>
# Prints the command that stopped the timer when the sudo journal holds one
# in the seconds around the given time, else nothing. Never fails.
wanted_timer_stopper() {
  local timer="$1" since="$2" when from until
  when="$(printf '%s\n' "$since" | awk 'NF >= 3 { print $2, $3 }')"
  [ -n "$when" ] || return 0
  from="$(date -d "$when 2 seconds ago" '+%Y-%m-%d %H:%M:%S' 2> /dev/null || true)"
  until="$(date -d "$when 5 seconds" '+%Y-%m-%d %H:%M:%S' 2> /dev/null || true)"
  if [ -z "$from" ] || [ -z "$until" ]; then
    return 0
  fi
  journalctl _COMM=sudo --since "$from" --until "$until" --no-pager -o short-iso \
    --grep "COMMAND=.*systemctl .*${timer}\$" -n 1 2> /dev/null \
    | sed -n 's/.*COMMAND=//p' | head -n 1 || true
}

# wanted_timers_states
# Prints one line per timer the generation wants: timer, state, the time it
# went inactive, the command that stopped it, separated by tabs. The state
# is what systemd answers, or "unread" when it answers nothing twice. Never
# fails: a tree without wants symlinks prints nothing.
wanted_timers_states() {
  local root="$WANTED_TIMERS_ROOT" links link timer wanter
  local state since stopper
  declare -A wanted=() seen=()
  [ -d "$root" ] || return 0
  links="$(find "$root/" -maxdepth 2 -path '*.wants/*.timer' 2> /dev/null || true)"
  [ -n "$links" ] || return 0
  while IFS= read -r link; do
    [ -n "$link" ] || continue
    timer="$(basename "$link")"
    wanter="$(basename "$(dirname "$link")" .wants)"
    case "${seen[$timer]:-}" in
      *"|$wanter|"*) continue ;;
    esac
    seen["$timer"]="${seen[$timer]:-}|$wanter|"
    if [ "$(systemctl is-active "$wanter" 2> /dev/null || true)" = active ]; then
      wanted["$timer"]=1
    fi
  done <<< "$links"
  [ "${#wanted[@]}" -gt 0 ] || return 0
  while IFS= read -r timer; do
    state="$(systemctl is-active "$timer" 2> /dev/null || true)"
    if [ -z "$state" ]; then
      state="$(systemctl is-active "$timer" 2> /dev/null || true)"
      [ -n "$state" ] || state=unread
    fi
    since=""
    stopper=""
    if [ "$state" != active ]; then
      since="$(systemctl show "$timer" -p InactiveEnterTimestamp --value 2> /dev/null | head -n 1 || true)"
      stopper="$(wanted_timer_stopper "$timer" "$since")"
    fi
    printf '%s\t%s\t%s\t%s\n' "$timer" "$state" "$since" "$stopper"
  done < <(printf '%s\n' "${!wanted[@]}" | LC_ALL=C sort)
  unset wanted seen
}

# wanted_timers_verdicts <file of states>
# Prints one line per verdict: VERDICT, a tab, the text; VERDICT in PASS,
# WARN, SKIP. Pure: the file is all it reads.
wanted_timers_verdicts() {
  awk -F '\t' -v ok="$WANTED_TIMERS_INACTIVE_OK" '
    BEGIN {
      count = split(ok, pairs, " ")
      for (i = 1; i <= count; i++) {
        d = index(pairs[i], ":")
        if (d > 1) {
          bydesign[substr(pairs[i], 1, d - 1)] = 1
        }
      }
    }
    NF < 2 { next }
    {
      total++
      if ($2 == "active") next
      if ($2 == "unread") {
        unread++
        printf "WARN\ttimer %s - its state could not be read twice (systemctl is-active answers nothing): counted neither as running nor as stopped\n", $1
        next
      }
      if ($1 in bydesign) {
        designed++
        next
      }
      stale++
      since = ($3 == "" ? "a time systemd did not name" : $3)
      how = ($4 == "" ? "no stop command in the sudo journal around then: a switch, a failed start or a dependency" : "stopped by hand: " $4)
      printf "WARN\ttimer %s - %s since %s (%s); a boot starts it again, and so can a switch (one did on 2026-12-22 although the unit text had not changed): start it when this generation carries what the stop contained (systemctl start %s)\n", $1, $2, since, how, $1
    }
    END {
      if (total == 0) {
        print "SKIP\twanted timers - the running generation wants no timer of an active unit under its systemd tree (enumeration broken, or no systemd here)"
        exit
      }
      if (stale == 0 && unread == 0) {
        note = (designed > 0 ? sprintf(" (%d inactive by design)", designed) : "")
        printf "PASS\twanted timers - %d timer(s) the generation wants are active%s\n", total, note
      }
    }
  ' "$1"
}

# wanted_timers_section — §31 of the battery.
wanted_timers_section() {
  local states verdict text
  if ! command -v systemctl > /dev/null 2>&1; then
    report_skip "wanted timers - no systemctl to ask here"
    return 0
  fi
  states="$(mktemp -t systemnix-wanted-timers.XXXXXX)"
  wanted_timers_states > "$states"
  while IFS="$(printf '\t')" read -r verdict text; do
    case "$verdict" in
      PASS) report_pass "$text" ;;
      WARN) report_warn "$text" ;;
      *) report_skip "$text" ;;
    esac
  done < <(wanted_timers_verdicts "$states")
  rm -f -- "$states"
}
