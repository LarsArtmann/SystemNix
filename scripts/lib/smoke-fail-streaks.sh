#!/usr/bin/env bash
# Standing failures of the post-deploy battery (2026-12-27).
#
# The battery keeps ONE baseline of FAIL names and overwrites it at every
# run, so a failure is loud exactly once (exit 3, as NEW) and reads "matches
# the previous run's baseline" from the second battery on. llama-embeddings
# failed eleven batteries in a row from 2026-12-22 to 2026-12-27, and every
# one after the first was advisory: the regression signal of a standing
# outage ages out after one deploy.
#
# This library keeps a second file with the number of CONSECUTIVE batteries
# each FAIL name has failed, and reports the names that are at least
# SMOKE_STANDING_MIN (default 3) batteries old. Print-only by design: the
# verdict and the exit code stay with the baseline block of
# post-deploy-check.sh (whether a standing failure should fail the deploy is
# an owner decision).
#
# State: <state dir>/smoke-fail-streaks.txt, one "<name><TAB><count>" line
# per failing name, rewritten by every FULL battery (a run without a FAIL
# empties it; the section-only runners end before they reach it). Names are
# the baseline's names: report_fail strips the " - detail" suffix. The
# baseline's own file is the seed on the first run after a streak file was
# lost or never written: a name that the previous battery already failed
# starts at 2, not at 1.
#
# Consumers: post-deploy-check.sh (the summary), tests:
# scripts/test-post-deploy-standing-fails.sh.

# smoke_fail_streaks_state_dir -> the battery's state directory
smoke_fail_streaks_state_dir() {
  printf '%s\n' "${XDG_STATE_HOME:-$HOME/.local/state}/systemnix"
}

# smoke_fail_streaks_update <fail-names-file> [<state-dir> [<previous-baseline-file>]]
# -> rewrites the streak file and prints the number of standing names
smoke_fail_streaks_update() {
  local fail_names_file="$1"
  local state_dir="${2:-$(smoke_fail_streaks_state_dir)}"
  local previous_baseline="${3:-}"
  local streak_file="$state_dir/smoke-fail-streaks.txt"
  local min="${SMOKE_STANDING_MIN:-3}"
  local -A old=()
  local had_file=0 name count standing=0
  mkdir -p "$state_dir"
  if [ -f "$streak_file" ]; then
    had_file=1
    while IFS=$'\t' read -r name count; do
      case "${name:-}" in '' | '#'*) continue ;; esac
      case "${count:-}" in '' | *[!0-9]*) continue ;; esac
      old["$name"]="$count"
    done < "$streak_file"
  fi
  : > "$streak_file.tmp"
  if [ -s "$fail_names_file" ]; then
    while IFS= read -r name || [ -n "$name" ]; do
      [ -n "$name" ] || continue
      count=$(( ${old["$name"]:-0} + 1 ))
      if [ "$had_file" -eq 0 ] && [ -n "$previous_baseline" ] && [ -f "$previous_baseline" ] &&
        grep -qxF -- "$name" "$previous_baseline"; then
        count=2
      fi
      printf '%s\t%s\n' "$name" "$count" >> "$streak_file.tmp"
      [ "$count" -ge "$min" ] && standing=$((standing + 1))
    done < <(LC_ALL=C sort -u "$fail_names_file")
  fi
  mv "$streak_file.tmp" "$streak_file"
  printf '%s\n' "$standing"
}

# smoke_fail_streaks_report [<state-dir> [<min>]] -> the standing block, or nothing
smoke_fail_streaks_report() {
  local state_dir="${1:-$(smoke_fail_streaks_state_dir)}"
  local min="${2:-${SMOKE_STANDING_MIN:-3}}"
  local streak_file="$state_dir/smoke-fail-streaks.txt"
  local name count lines=""
  [ -f "$streak_file" ] || return 0
  while IFS=$'\t' read -r name count; do
    case "${name:-}" in '' | '#'*) continue ;; esac
    case "${count:-}" in '' | *[!0-9]*) continue ;; esac
    [ "$count" -ge "$min" ] || continue
    # a command substitution strips the newline: it goes on outside
    lines+="$(printf '  %3d batteries   %s' "$count" "$name")"$'\n'
  done < <(sort -t $'\t' -k2,2nr "$streak_file")
  [ -n "$lines" ] || return 0
  echo ""
  echo "STANDING FAILURES (each failing for at least $min batteries in a row: not new, and not gone; advisory, the exit code is the baseline's):"
  printf '%s' "$lines"
}

# smoke_fail_streaks_clear [<state-dir>] -> empties the streak file
smoke_fail_streaks_clear() {
  local state_dir="${1:-$(smoke_fail_streaks_state_dir)}"
  local streak_file="$state_dir/smoke-fail-streaks.txt"
  [ -f "$streak_file" ] || return 0
  : > "$streak_file"
}
