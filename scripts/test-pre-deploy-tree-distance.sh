#!/usr/bin/env bash
# Fixture selftest for scripts/lib/tree-distance-gate.sh, the
# tree-distance line of the pre-deploy battery (step 1c of
# scripts/pre-deploy-check.sh).
#
# WHY (2026-12-24): generation 1080 was switched from a worktree frozen ten
# hours earlier, and ten hours of other sessions' commits were not in it.
# Step 1c printed the rev of the tree and said nothing about master. The
# gate now names how far a detached deploy tree is behind master and how
# old its commit is, and warns when a tree that is behind is also stale.
#
# The legs answer git from a fixture (a detached worktree, a branch, a copy,
# a repository without master, a commit that cannot be dated, one dated in
# the future) and read the gate's line and its WARN. Every leg runs the
# gate under `set -Eeuo pipefail` with a `warn` like the battery's; the last
# legs pin the battery's wiring and prove that the legs fail on three
# planted defects. Exits non-zero on the first violated expectation.
# Wired as checks.<system>.pre-deploy-tree-distance-selftest.
set -uo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
LIB="${LIB:-$here/lib/tree-distance-gate.sh}"
BATTERY="${BATTERY:-$here/pre-deploy-check.sh}"

abort() {
  echo "SELFTEST FAIL: $*" >&2
  exit 1
}
PASS=()
ok() {
  PASS+=("$*")
  echo "PASS $*"
}
expect() {
  # expect <label> <got> <want-substring>
  if [[ "$2" != *"$3"* ]]; then
    abort "$1 (got: $2)"
  fi
}
reject() {
  # reject <label> <got> <unwanted-substring>
  if [[ "$2" == *"$3"* ]]; then
    abort "$1 (got: $2)"
  fi
}

scratch="$(mktemp -d "${TMPDIR:-/tmp}/tree-distance-selftest.XXXXXX")"
trap 'rm -rf "$scratch"' EXIT
mkdir -p "$scratch/bin"

# A fixed clock, and commits at whole hours before it (one minute past the
# hour, so that a whole number of hours is never a rounding accident).
NOW=2000000000
hours_ago() { printf '%s' "$((NOW - $1 * 3600 - 60))"; }

# A stub git: the answers come from GIT_FIXTURE_MODE (detached, attached,
# copy, nomaster, nodate), GIT_FIXTURE_BEHIND and GIT_FIXTURE_STAMP. The
# shebang names the running bash: a build sandbox has no /usr/bin/env.
{
  printf '#!%s\n' "${BASH}"
  cat <<'STUB'
mode="${GIT_FIXTURE_MODE:-detached}"
case "${1:-}" in
rev-parse)
  case "${2:-}" in
  --is-inside-work-tree)
    [ "$mode" = copy ] && exit 128
    echo true
    ;;
  *) echo deadbeefdeadbeefdeadbeefdeadbeefdeadbeef ;;
  esac
  ;;
symbolic-ref)
  [ "$mode" = attached ] || exit 1
  if [ "${2:-}" = --short ]; then echo master; else echo refs/heads/master; fi
  ;;
rev-list)
  [ "$mode" = nomaster ] && exit 128
  printf '%s\n' "${GIT_FIXTURE_BEHIND:-0}"
  ;;
log)
  [ "$mode" = nodate ] && exit 128
  printf '%s\n' "${GIT_FIXTURE_STAMP:-0}"
  ;;
*) exit 1 ;;
esac
STUB
} >"$scratch/bin/git"
chmod +x "$scratch/bin/git"

GATE_RC=0

# run_gate <lib> <mode> <behind> <stamp> <warn hours> -> the gate's output
# (its line, then `WARN: …` when it warned) under the wrapper's discipline
# and with a `warn` like the battery's; the exit status in GATE_RC.
run_gate() {
  local out rc=0
  out="$(
    TREE_DISTANCE_GIT="$scratch/bin/git" TREE_DISTANCE_NOW="$NOW" TREE_DISTANCE_WARN_HOURS="$5" \
      GIT_FIXTURE_MODE="$2" GIT_FIXTURE_BEHIND="$3" GIT_FIXTURE_STAMP="$4" \
      bash -c 'set -Eeuo pipefail; source "$1"; warn() { printf "WARN: %s\n" "$1"; }; tree_distance_report' _ "$1" 2>&1
  )" || rc=$?
  GATE_RC=$rc
  printf '%s\n' "$out"
}

legs() {
  local out

  # 1. A detached worktree twelve commits behind master, three hours old:
  #    the line names both, and a fresh tree draws no WARN.
  out="$(run_gate "$LIB" detached 12 "$(hours_ago 3)" 8)"
  expect "fresh worktree: the line" "$out" "tree distance: this tree is 12 commit(s) behind master, and its commit is 3 h old"
  reject "fresh worktree: no WARN" "$out" "WARN:"
  [ "$GATE_RC" = 0 ] || abort "fresh worktree: the gate exited $GATE_RC"
  ok "a fresh worktree behind master: both numbers, no WARN"

  # 2. Behind and exactly at the threshold: a WARN (the threshold is
  #    inclusive; the motivating tree was ten hours old).
  out="$(run_gate "$LIB" detached 12 "$(hours_ago 8)" 8)"
  expect "at the threshold: the age" "$out" "its commit is 8 h old"
  expect "at the threshold: WARN" "$out" "WARN: a tree 12 commit(s) behind master deploys"
  [ "$GATE_RC" = 0 ] || abort "threshold: the gate exited $GATE_RC"
  ok "behind and eight hours old: WARN, and the gate still ends well"

  # 3. One commit behind and ten days old.
  out="$(run_gate "$LIB" detached 1 "$(hours_ago 240)" 8)"
  expect "stale worktree: WARN" "$out" "WARN: a tree 1 commit(s) behind master deploys"
  ok "one commit behind and ten days old: WARN"

  # 4. Master itself (nothing behind), thirty hours old: the line, no WARN
  #    (nothing is missing from this system).
  out="$(run_gate "$LIB" detached 0 "$(hours_ago 30)" 8)"
  expect "master itself: the line" "$out" "this tree is 0 commit(s) behind master, and its commit is 30 h old"
  reject "master itself: no WARN" "$out" "WARN:"
  ok "not behind, however old: the line and no WARN"

  # 5. On a branch: nothing to compare.
  out="$(run_gate "$LIB" attached 12 "$(hours_ago 30)" 8)"
  expect "a branch: the line" "$out" "tree distance: on the branch master — nothing to compare"
  reject "a branch: no WARN" "$out" "WARN:"
  ok "on a branch: named, no WARN"

  # 6. A copy of the tree (no work tree).
  out="$(run_gate "$LIB" copy 12 "$(hours_ago 30)" 8)"
  expect "a copy: the line" "$out" "tree distance: not a git work tree (deploying from a copy) — nothing to compare"
  reject "a copy: no WARN" "$out" "WARN:"
  [ "$GATE_RC" = 0 ] || abort "a copy: the gate exited $GATE_RC"
  ok "outside a work tree: named, no WARN"

  # 7. A repository without a master ref.
  out="$(run_gate "$LIB" nomaster 12 "$(hours_ago 30)" 8)"
  expect "no master: the line" "$out" "tree distance: no master ref in this repository — nothing to compare"
  reject "no master: no WARN" "$out" "WARN:"
  [ "$GATE_RC" = 0 ] || abort "no master: the gate exited $GATE_RC"
  ok "no master ref: named, no WARN"

  # 8. Behind, and the commit cannot be dated: the line without an age,
  #    and a WARN (a tree that is behind and of unknown age is not fresh).
  out="$(run_gate "$LIB" nodate 12 0 8)"
  expect "undatable: the line" "$out" "tree distance: this tree is 12 commit(s) behind master"
  reject "undatable: no age in the line" "$out" "h old"
  expect "undatable: WARN" "$out" "WARN: a tree 12 commit(s) behind master deploys"
  [ "$GATE_RC" = 0 ] || abort "undatable: the gate exited $GATE_RC"
  ok "behind and undatable: the line without an age, and a WARN"

  # 9. A commit dated after the clock: zero hours, never a negative age.
  out="$(run_gate "$LIB" detached 2 "$((NOW + 7200))" 8)"
  expect "a future commit: the age" "$out" "its commit is 0 h old"
  ok "a commit dated in the future: zero hours old"

  # 10. Without the battery's `warn` the WARN goes to stderr, and the gate
  #     still ends well.
  out="$(
    TREE_DISTANCE_GIT="$scratch/bin/git" TREE_DISTANCE_NOW="$NOW" TREE_DISTANCE_WARN_HOURS=8 \
      GIT_FIXTURE_MODE=detached GIT_FIXTURE_BEHIND=12 GIT_FIXTURE_STAMP="$(hours_ago 30)" \
      bash -c 'set -Eeuo pipefail; source "$1"; tree_distance_report' _ "$LIB" 2>&1
  )" || abort "without a warn function: the gate exited $?"
  expect "without warn: the text on stderr" "$out" "⚠ a tree 12 commit(s) behind master deploys"
  ok "without the battery's warn: the WARN is written, the gate ends well"

  # 11. The default threshold is eight hours.
  out="$(
    TREE_DISTANCE_GIT="$scratch/bin/git" TREE_DISTANCE_NOW="$NOW" \
      GIT_FIXTURE_MODE=detached GIT_FIXTURE_BEHIND=3 GIT_FIXTURE_STAMP="$(hours_ago 8)" \
      bash -c 'source "$1"; tree_distance_report' _ "$LIB" 2>&1
  )" || abort "default threshold: the gate exited $?"
  expect "default threshold: a WARN at eight hours" "$out" "a tree 3 commit(s) behind master deploys"
  ok "the default threshold is eight hours"

  # 12. The battery wires the gate in: the lib is sourced and the report
  #     is asked for inside step 1c.
  [ -r "$BATTERY" ] || abort "the battery is not readable: $BATTERY"
  grep -q 'source "$(dirname "${BASH_SOURCE\[0\]}")/lib/tree-distance-gate.sh"' "$BATTERY" ||
    abort "the battery does not source lib/tree-distance-gate.sh"
  step1c="$(awk '/^  # 1c\. Recent-commit ownership/ { on = 1 } on && /^  # 2\. Eval the system/ { exit } on' "$BATTERY")"
  expect "the report is asked for in step 1c" "$step1c" "tree_distance_report"
  expect "the report follows the line that names the rev" "$step1c" "deploying HEAD"
  ok "the battery sources the lib and asks for the report in step 1c"
}

legs

# ── Mutation legs: the same legs against a planted defect ───────────────
# planted <name> <sed expression> <the failing leg's label>
planted() {
  local copy="$scratch/mutant-$1.sh" log="$scratch/mutant-$1.log"
  sed -e "$2" "$LIB" >"$copy"
  if cmp -s "$copy" "$LIB"; then
    abort "mutation $1 changed nothing (the anchored text moved)"
  fi
  if (LIB="$copy" BATTERY="$BATTERY" legs) >"$log" 2>&1; then
    abort "mutation $1: every leg still passed"
  fi
  if ! grep -q -- "SELFTEST FAIL: $3" "$log"; then
    abort "mutation $1 failed for another reason than [$3]: $(head -n 2 "$log")"
  fi
  ok "planted defect $1 fails its leg"
}

# The threshold exclusive instead of inclusive: a tree exactly eight hours
# old is no longer warned about.
planted threshold-exclusive 's/-ge "\${TREE_DISTANCE_WARN_HOURS:-8}"/-gt "\${TREE_DISTANCE_WARN_HOURS:-8}"/' "at the threshold: WARN"
# The guard on the count removed: a tree that is behind nothing warns.
planted no-count-guard 's/if \[ "\$behind" -gt 0 \] && { /if { /' "master itself: no WARN"
# A tree that is behind and cannot be dated read as fresh.
# The half of the condition that warns for an undatable tree dropped: a
# datable tree warns as before, and a tree that is behind and cannot be
# dated never does.
planted undatable-is-fresh 's/{ \[ -z "\$age" \] || /{ /' "undatable: WARN"

echo "pre-deploy-tree-distance selftest: ${#PASS[@]} checks passed"
