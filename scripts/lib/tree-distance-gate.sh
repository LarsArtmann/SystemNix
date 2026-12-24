#!/usr/bin/env bash
# The tree-distance line of the pre-deploy battery (step 1c of
# scripts/pre-deploy-check.sh): how far the tree a deploy runs from is
# behind master, and how old its commit is.
#
# Why: generation 1080 was switched at 17:24 on 2026-12-22 from a worktree
# frozen at 07:58. Ten hours of other sessions' commits were not in it, and
# a unit of that tree kept failing until the next deploy carried the newer
# one. Step 1c printed the rev of the tree and said nothing about master.
#
# Rule. A deploy tree that is no branch (a detached worktree) is compared
# with master, whose ref every worktree of the repository shares: the
# commits master has and the tree lacks, and the age of the tree's commit.
# Behind by at least one commit AND at least TREE_DISTANCE_WARN_HOURS (8)
# old draws a WARN, as does a tree that is behind and cannot be dated. The
# line is printed whenever the tree is behind. On a branch, in a copy
# without master, or outside a work tree, the line says so and warns about
# nothing.
#
# The gate never blocks: which rev deploys is the operator's decision, and
# scripts/deploy.sh runs the battery in the main tree and in a frozen
# worktree alike. A tree that is behind and fresh (the usual worktree cut
# for a deploy, minutes old) is named and not warned about.
#
# Override points the fixture test uses, all optional: TREE_DISTANCE_GIT
# (the git command), TREE_DISTANCE_NOW (the clock, seconds since the epoch),
# TREE_DISTANCE_BRANCH (the branch to compare with, master),
# TREE_DISTANCE_WARN_HOURS.
# Fixture test: scripts/test-pre-deploy-tree-distance.sh.

# tree_distance_say <text> - the informational line, indented like the
# battery's own "deploying HEAD" line.
tree_distance_say() {
  echo "      tree distance: $1"
}

# tree_distance_warn <text> - the battery's `warn` when the caller has one
# (the line is counted), stderr otherwise.
tree_distance_warn() {
  if declare -F warn >/dev/null 2>&1; then
    warn "$1"
  else
    echo "  ⚠ $1" >&2
  fi
}

# tree_distance_detached - exit 0 when HEAD is no branch.
tree_distance_detached() {
  ! ${TREE_DISTANCE_GIT:-git} symbolic-ref -q HEAD >/dev/null 2>&1
}

# tree_distance_count <rev range> - a whole number of commits, or empty
# when the revisions cannot be resolved (no master ref here).
tree_distance_count() {
  local out
  out="$(${TREE_DISTANCE_GIT:-git} rev-list --count "$@" 2>/dev/null)" || return 0
  case "$out" in
  '' | *[!0-9]*) return 0 ;;
  esac
  printf '%s' "$out"
}

# tree_distance_age_hours - whole hours since the tree's commit, never
# below 0; empty when the commit cannot be dated.
tree_distance_age_hours() {
  local stamp now
  stamp="$(${TREE_DISTANCE_GIT:-git} log -1 --format=%ct HEAD 2>/dev/null)" || return 0
  case "$stamp" in
  '' | *[!0-9]*) return 0 ;;
  esac
  now="${TREE_DISTANCE_NOW:-$(date +%s)}"
  case "$now" in
  '' | *[!0-9]*) return 0 ;;
  esac
  if [ "$now" -gt "$stamp" ]; then
    printf '%s' "$(((now - stamp) / 3600))"
  else
    printf '0'
  fi
}

# tree_distance_report - the line of step 1c, and the WARN.
tree_distance_report() {
  local git="${TREE_DISTANCE_GIT:-git}" branch="${TREE_DISTANCE_BRANCH:-master}" behind age line
  if ! $git rev-parse --is-inside-work-tree >/dev/null 2>&1 ||
    [ "$($git rev-parse --is-inside-work-tree 2>/dev/null)" != true ]; then
    tree_distance_say "not a git work tree (deploying from a copy) — nothing to compare"
    return 0
  fi
  if ! tree_distance_detached; then
    tree_distance_say "on the branch $($git symbolic-ref --short HEAD 2>/dev/null || echo '?') — nothing to compare"
    return 0
  fi
  behind="$(tree_distance_count "HEAD..$branch")"
  if [ -z "$behind" ]; then
    tree_distance_say "no $branch ref in this repository — nothing to compare"
    return 0
  fi
  age="$(tree_distance_age_hours)"
  line="this tree is $behind commit(s) behind $branch"
  [ -z "$age" ] || line="$line, and its commit is $age h old"
  tree_distance_say "$line"
  if [ "$behind" -gt 0 ] && { [ -z "$age" ] || [ "$age" -ge "${TREE_DISTANCE_WARN_HOURS:-8}" ]; }; then
    tree_distance_warn "a tree $behind commit(s) behind $branch deploys: what landed on $branch since is not in this system (re-cut the worktree at $branch unless the distance is meant)"
  fi
}
