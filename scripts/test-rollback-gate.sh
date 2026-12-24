#!/usr/bin/env bash
# Selftest of scripts/lib/rollback-gate.sh: the decision table on a real git
# repository, the running revision read from a stand-in of the system root,
# and the gate as deploy.sh runs it (the same strict shell options). The
# mutation legs at the end switch the two decisions of the lib off and must
# turn this selftest red. Exits non-zero on the first violated expectation.
#
# Wired as checks.<system>.rollback-gate-selftest.
set -uo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
LIB="${ROLLBACK_LIB:-$here/lib/rollback-gate.sh}"
[ -r "$LIB" ] || {
  echo "SELFTEST FAIL: lib not readable at $LIB" >&2
  exit 1
}
# shellcheck source=scripts/lib/rollback-gate.sh disable=SC1091
source "$LIB"

fail() {
  echo "SELFTEST FAIL: $*" >&2
  exit 1
}
tests=0
assert_eq() {
  if [ "$2" != "$3" ]; then
    fail "$1: got '$2', want '$3'"
  fi
  tests=$((tests + 1))
  echo "ok $tests: $1"
}
assert_has() {
  if ! grep -qF -- "$3" <<<"$2"; then
    fail "$1: output lacks '$3': $2"
  fi
  tests=$((tests + 1))
  echo "ok $tests: $1"
}

scratch="$(mktemp -d "${TMPDIR:-/tmp}/rollback-gate.XXXXXX")"
trap 'rm -rf "$scratch"' EXIT

# ── the fixture: a repository of three dated commits and a system root ──
repo="$scratch/repo"
mkdir -p "$repo"
git -C "$repo" init -q
git -C "$repo" config user.email selftest@example.invalid
git -C "$repo" config user.name selftest
git -C "$repo" config commit.gpgsign false
now=$(date +%s)
commit() {
  echo "$1" >"$repo/file"
  git -C "$repo" add file
  GIT_AUTHOR_DATE="@$((now - $2)) +0000" GIT_COMMITTER_DATE="@$((now - $2)) +0000" git -C "$repo" commit -qm "$1"
}
commit A 7200
A=$(git -C "$repo" rev-parse HEAD)
commit B 3600
B=$(git -C "$repo" rev-parse HEAD)
commit C 300
C=$(git -C "$repo" rev-parse HEAD)
git -C "$repo" branch -M master
# A commit with no parent: related to none of the three.
D=$(git -C "$repo" commit-tree "$C^{tree}" -m D)
zeros=0000000000000000000000000000000000000000

root="$scratch/system"
mkdir -p "$root/sw/bin"
revision_file="$scratch/revision"
# The stand-in names the bash of its own environment by path: the build
# sandbox of this host has no /usr/bin/env (read from a failing builder on
# 2026-12-24), so a `#!/usr/bin/env bash` stub cannot start there.
cat >"$root/sw/bin/nixos-version" <<STUB
#!$(command -v bash)
printf '{"configurationRevision":"%s","nixosVersion":"test"}\n' "\$(cat "$revision_file")"
STUB
chmod +x "$root/sw/bin/nixos-version"
set_running() {
  printf '%s' "$1" >"$revision_file"
}

# ── the reader ─────────────────────────────────────────────────────────
set_running "$B"
assert_eq "reader returns the revision of the running generation" "$(rollback_running_revision "$root")" "$B"
set_running ""
assert_eq "reader is empty when the system reports no revision" "$(rollback_running_revision "$root")" ""
assert_eq "reader is empty when the system root does not exist" "$(rollback_running_revision "$scratch/absent")" ""

# ── the decision table ─────────────────────────────────────────────────
verdict_of() {
  (cd "$repo" && rollback_verdict "$1" "$2")
}
assert_eq "tree newer than the running generation" "$(verdict_of "$C" "$B")" "newer"
assert_eq "tree is the running generation" "$(verdict_of "$B" "$B")" "same"
assert_eq "tree older than the running generation" "$(verdict_of "$A" "$C")" "older"
assert_eq "a dirty running generation counts as its base commit: same" "$(verdict_of "$B" "$B-dirty")" "same"
assert_eq "a dirty running generation counts as its base commit: older" "$(verdict_of "$A" "$C-dirty")" "older"
assert_eq "a revision that is no hash" "$(verdict_of "$A" "zzz")" "unknown"
assert_eq "a hash that is no commit of this repository" "$(verdict_of "$A" "$zeros")" "unknown"
assert_eq "a tree revision that is no commit" "$(verdict_of "$zeros" "$C")" "unknown"
assert_eq "no revisions at all" "$(verdict_of "" "")" "unknown"
assert_eq "two commits neither of which is an ancestor of the other" "$(verdict_of "$C" "$D")" "diverged"
assert_eq "the same two, the other way round" "$(verdict_of "$D" "$C")" "diverged"

# ── the gate, under the shell options of deploy.sh ─────────────────────
gate_output=""
gate_rc=0
run_gate() {
  # <tree commit> <running revision> [variable assignment for the gate]
  git -C "$repo" switch -q --detach "$1"
  set_running "$2"
  gate_output=$(env ROLLBACK_SYSTEM_ROOT="$root" ${3:-} bash -euo pipefail -c '
    source "$0"
    cd "$1"
    rollback_gate' "$LIB" "$repo" 2>&1)
  gate_rc=$?
}

run_gate "$A" "$C"
assert_eq "an older tree is refused with the gate's exit code" "$gate_rc" "12"
assert_has "the refusal names the direction" "$gate_output" "REFUSED: this tree is OLDER than the running generation"
assert_has "the refusal counts the commits it is behind" "$gate_output" "2 commits ahead of this tree"
assert_has "the refusal names the way to deploy forward" "$gate_output" "git worktree add --detach <dir> master"
assert_has "the refusal names the token of a rollback on purpose" "$gate_output" "DEPLOY_ALLOW_ROLLBACK=1 nix run .#deploy"

run_gate "$A" "$C" "DEPLOY_ALLOW_ROLLBACK=1"
assert_eq "the token lets an older tree through" "$gate_rc" "0"
assert_has "and says so" "$gate_output" "deploying the older tree on purpose"

run_gate "$C" "$B"
assert_eq "a newer tree passes" "$gate_rc" "0"
assert_has "and the gate says how much newer" "$gate_output" "1 commits behind it"

run_gate "$B" "$B"
assert_eq "the running commit passes" "$gate_rc" "0"
assert_has "and the gate says the switch applies it again" "$gate_output" "the switch applies it again"

run_gate "$A" "zzz"
assert_eq "a revision that is no hash is never a refusal" "$gate_rc" "0"
assert_has "and is named" "$gate_output" "cannot compare"

run_gate "$A" "$zeros"
assert_eq "a commit this repository does not know is never a refusal" "$gate_rc" "0"
assert_has "and is named the same way" "$gate_output" "cannot compare"

gate_output=$(cd "$scratch" && env ROLLBACK_SYSTEM_ROOT="$root" bash -euo pipefail -c '
  source "$0"
  rollback_gate' "$LIB" 2>&1)
assert_eq "outside a repository the gate steps aside" "$?" "0"
assert_has "and says why" "$gate_output" "not a git worktree"

# ── the mutation legs: each switched-off decision must turn this red ────
if [ -z "${ROLLBACK_MUTATING:-}" ]; then
  mutate() {
    # <name> <sed expression> <text the failing leg must print>
    local mutated="$scratch/lib-$1.log" rc=0
    sed "$2" "$LIB" >"$scratch/lib-$1.sh"
    if cmp -s "$LIB" "$scratch/lib-$1.sh"; then
      fail "mutation $1 changed nothing in the lib (its anchor is gone)"
    fi
    ROLLBACK_MUTATING=1 ROLLBACK_LIB="$scratch/lib-$1.sh" bash "$0" >"$mutated" 2>&1 || rc=$?
    if [ "$rc" -eq 0 ]; then
      fail "mutation $1: the selftest stayed green with the decision switched off"
    fi
    if ! grep -qF -- "$3" "$mutated"; then
      fail "mutation $1: the selftest failed for another reason:" >&2
      cat "$mutated" >&2
      exit 1
    fi
    tests=$((tests + 1))
    echo "ok $tests: mutation $1 turns the selftest red at the leg that needs it"
  }
  mutate no-refusal 's/^      exit 12$/      return 0/' "an older tree is refused with the gate's exit code"
  # Caught in the decision table, before any gate leg: the verdict is the decision.
  mutate unknown-refused 's/^    echo unknown$/    echo older/' "a revision that is no hash: got 'older', want 'unknown'"
fi

echo
echo "rollback-gate selftest: $tests assertions hold"
