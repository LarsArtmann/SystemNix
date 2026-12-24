#!/usr/bin/env bash
# Rollback gate (2026-12-23): a deploy from a tree OLDER than the running
# generation.
#
# A deploy runs the tree it is started from. A worktree frozen on 2026-12-22
# was started again on 2026-12-23 after a pause, when the host already ran a
# generation built from a commit 253 commits newer: the switch replaced the
# newer configuration with the older one for 42 minutes, and no line of the
# log named it. The battery's rev audit printed both revisions and called the
# difference normal, which it is in one direction only.
#
# Sourced by scripts/deploy.sh, which runs the gate at entry after its two
# pressure gates. It answers one question: is this tree an ancestor of the
# commit the running generation was built from? How far a detached tree is
# behind master, and how old its commit is, is the battery's own line
# (scripts/lib/tree-distance-gate.sh); this gate prints neither.
#
#   rollback_running_revision [system-root]
#       the revision the running generation was built from, read from
#       nixos-version --json; empty when there is none. The default root is
#       /run/current-system, the system that runs, not the profile.
#   rollback_verdict <tree-rev> <running-rev>
#       same, newer, older, diverged or unknown
#   rollback_gate
#       exits 12 on `older`, unless DEPLOY_ALLOW_ROLLBACK=1 names the
#       rollback as on purpose. It never refuses on a verdict it could not
#       establish. ROLLBACK_SYSTEM_ROOT is the fixture point of the selftest
#       (scripts/test-rollback-gate.sh).

rollback_running_revision() {
  local root="${1:-/run/current-system}" bin json
  bin="$root/sw/bin/nixos-version"
  if [ ! -x "$bin" ]; then
    return 0
  fi
  json=$("$bin" --json 2>/dev/null) || return 0
  # One scalar of a one-line document, read without a JSON tool so that the
  # gate can be the first thing a deploy runs.
  printf '%s\n' "$json" | sed -n 's/.*"configurationRevision"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p'
}

rollback_verdict() {
  local tree="$1" running="$2"
  # A tree with uncommitted changes builds `<rev>-dirty`: its base commit
  # is what the ancestor test can speak about.
  running="${running%-dirty}"
  if ! [[ $tree =~ ^[0-9a-f]{40}$ ]] || ! [[ $running =~ ^[0-9a-f]{40}$ ]]; then
    echo unknown
    return 0
  fi
  if ! git cat-file -e "$tree^{commit}" 2>/dev/null || ! git cat-file -e "$running^{commit}" 2>/dev/null; then
    echo unknown
  elif [ "$tree" = "$running" ]; then
    echo same
  elif git merge-base --is-ancestor "$tree" "$running" 2>/dev/null; then
    echo older
  elif git merge-base --is-ancestor "$running" "$tree" 2>/dev/null; then
    echo newer
  else
    echo diverged
  fi
}

rollback_gate() {
  local tree running verdict
  echo "=== Rollback gate (2026-12-23): is this tree older than the running generation? ==="
  if ! git rev-parse --is-inside-work-tree >/dev/null 2>&1; then
    echo "  not a git worktree (deploying from a copy): the running generation cannot be compared with the tree, continuing"
    return 0
  fi
  tree=$(git rev-parse HEAD 2>/dev/null || true)
  running=$(rollback_running_revision "${ROLLBACK_SYSTEM_ROOT:-/run/current-system}")
  verdict=$(rollback_verdict "$tree" "$running")
  case "$verdict" in
  older)
    echo "  REFUSED: this tree is OLDER than the running generation."
    echo "    running: built from ${running:0:9} ($(git log -1 --format=%ci "$running" 2>/dev/null || echo '?')), $(git rev-list --count "$tree..$running" 2>/dev/null || echo '?') commits ahead of this tree"
    echo "    tree:    ${tree:0:9} ($(git log -1 --format=%ci "$tree" 2>/dev/null || echo '?'))"
    echo "  A switch from here replaces the newer configuration with an older one."
    echo "  (2026-12-23: a tree frozen the day before displaced generation 1083 for 42 minutes.)"
    echo "  To deploy forward, cut a worktree at master or at the running commit:"
    echo "    git worktree add --detach <dir> master"
    echo "  To roll back on purpose:"
    echo "    DEPLOY_ALLOW_ROLLBACK=1 nix run .#deploy"
    if [ "${DEPLOY_ALLOW_ROLLBACK:-0}" != "1" ]; then
      exit 12
    fi
    echo "  DEPLOY_ALLOW_ROLLBACK=1 set: deploying the older tree on purpose"
    ;;
  same)
    echo "  OK: the running generation was built from this commit (${tree:0:9}); the switch applies it again"
    ;;
  newer)
    echo "  OK: this tree (${tree:0:9}) is newer than the running generation (${running:0:9}, $(git rev-list --count "$running..$tree" 2>/dev/null || echo '?') commits behind it)"
    ;;
  *)
    echo "  WARN: cannot compare the tree with the running generation (verdict $verdict, running revision '${running:-none}'), continuing"
    ;;
  esac
}
