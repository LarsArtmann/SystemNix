#!/usr/bin/env bash
# Verify the narHash of every lock node a float changed (2026-12-23).
#
# A float can record a narHash that no fetch of the recorded rev yields. The
# machine that made the float does not notice: its fetcher cache and its store
# keep serving the path the float fetched. A cold fetch does: Hydra, a fresh
# clone, another host, and the shared tree itself once that path is collected,
# all die `NAR hash mismatch in input ...`. Four times so far: media-atlas on
# 2026-11-27, 2026-12-06 and 2026-12-11, nix-email on 2026-12-22 (rev 63ba366a
# recorded as sha256-H/NO6VwnKoW, every fetch yields sha256-c3hhFsKI7s7).
#
# This tool takes two lock files, lists the nodes whose `locked` attrset
# changed, and fetches each one with an empty nix cache into an empty private
# store, so nix itself verifies the recorded hash against a real fetch. It
# reads and fetches; it edits nothing and contacts no daemon.
#
# Usage:
#   scripts/verify-lock-float.sh
#                 the working tree's flake.lock against HEAD when the lock has
#                 uncommitted changes, else the last commit that changed
#                 flake.lock against its parent
#   scripts/verify-lock-float.sh --from <rev|file> --to <rev|file>
#                 two flake.lock files, or git revisions of this repository
#   scripts/verify-lock-float.sh --all
#                 every node that has a narHash (one cold fetch per node: slow)
#
# Exit: 0 every checked node hashes to its recorded value; 1 a mismatch or a
# failed fetch; 2 a usage error. Run it after a float and after a lock wave,
# before the lock is trusted, committed or deployed.
#
# Nodes fetched over `ssh://` need a shell that reaches the host by key: a
# transient user unit had none on 2026-12-23, and both such nodes read as FAIL
# (`Failed to fetch git repository`) until the same fetch ran from a shell.
#
# Repair of a FAIL, in a detached worktree (the diff must be hash lines only):
#   XDG_CACHE_HOME=$(mktemp -d) nix flake lock --override-input <node> '<original>'
set -euo pipefail

usage() {
  cat <<'EOF'
usage: scripts/verify-lock-float.sh [--from <rev|file>] [--to <rev|file>] [--all]

  no arguments      the working tree's flake.lock against HEAD when the lock
                    has uncommitted changes, else the last commit that changed
                    flake.lock against its parent
  --from, --to      two flake.lock files, or git revisions of this repository
  --all             every node that has a narHash (one cold fetch per node: slow)
EOF
}

die() {
  printf 'verify-lock-float: %s\n' "$1" >&2
  exit 2
}

FROM=""
TO=""
ALL=false
while [ $# -gt 0 ]; do
  case "$1" in
  --from)
    [ $# -ge 2 ] || die "--from needs a revision or a file"
    FROM=$2
    shift 2
    ;;
  --to)
    [ $# -ge 2 ] || die "--to needs a revision or a file"
    TO=$2
    shift 2
    ;;
  --all)
    ALL=true
    shift
    ;;
  -h | --help)
    usage
    exit 0
    ;;
  *)
    usage >&2
    die "unknown argument: $1"
    ;;
  esac
done

scratch=$(mktemp -d "${TMPDIR:-/tmp}/verify-lock-float.XXXXXX")
# nix makes the paths of the private store read-only
trap 'chmod -R u+w "$scratch" 2>/dev/null; rm -rf -- "$scratch"' EXIT
mkdir -p "$scratch/cache"
store="local?root=$scratch/store"
root=$(git rev-parse --show-toplevel 2>/dev/null || pwd)

# resolve_lock <output file> <revision or file>
resolve_lock() {
  if [ -f "$2" ]; then
    cp -- "$2" "$1"
  else
    git show "$2:flake.lock" >"$1" 2>/dev/null || die "cannot read flake.lock at revision '$2'"
  fi
}

if [ -z "$TO" ]; then
  if [ -n "$FROM" ]; then
    TO="$root/flake.lock"
  elif git show HEAD:flake.lock >"$scratch/head.lock" 2>/dev/null && cmp -s "$scratch/head.lock" "$root/flake.lock"; then
    last=$(git log -1 --format=%H -- flake.lock)
    [ -n "$last" ] || die "no commit of this repository changed flake.lock"
    FROM="$last~1"
    TO="$last"
  else
    FROM=HEAD
    TO="$root/flake.lock"
  fi
fi

before_lock="$scratch/before.lock"
after_lock="$scratch/after.lock"
resolve_lock "$before_lock" "$FROM"
resolve_lock "$after_lock" "$TO"

# list_nodes <verify|skipped>
list_nodes() {
  local expr
  expr='
    let
      all = @ALL@;
      want = "@WANT@";
      old = builtins.fromJSON (builtins.readFile "@BEFORE@");
      new = builtins.fromJSON (builtins.readFile "@AFTER@");
      nodes = new.nodes;
      isInput = n: n != "root";
      changed = n: !(old.nodes ? ${n}) || !(old.nodes.${n} ? locked) || old.nodes.${n}.locked != nodes.${n}.locked;
      skipped = n: !(nodes.${n} ? locked) || !(nodes.${n}.locked ? narHash) || nodes.${n}.locked.type == "path";
      wanted = n: isInput n && (if want == "skipped" then skipped n else !(skipped n)) && ((all && want == "verify") || changed n);
    in
    builtins.sort builtins.lessThan (builtins.filter wanted (builtins.attrNames nodes))'
  expr=${expr//@ALL@/$ALL}
  expr=${expr//@WANT@/$1}
  expr=${expr//@BEFORE@/$before_lock}
  expr=${expr//@AFTER@/$after_lock}
  nix eval --impure --json --store "$store" --expr "$expr"
}

to_lines() {
  tr -d '[]"' | tr ',' '\n' | grep . || true
}

listing=$(list_nodes verify) || die "the two lock files do not read as JSON"
mapfile -t nodes < <(to_lines <<<"$listing")
skipped=$(to_lines <<<"$(list_nodes skipped)" | grep -c . || true)

printf 'verify-lock-float: %s -> %s: %s node(s) to verify, %s skipped (no narHash, or a path node)\n' "$FROM" "$TO" "${#nodes[@]}" "$skipped"

# verify_node <node>
verify_node() {
  local node=$1 got short rc=0 err
  local locked="$scratch/locked.json"
  nix eval --impure --json --store "$store" --expr "(builtins.fromJSON (builtins.readFile \"$after_lock\")).nodes.\"$node\".locked" >"$locked" 2>"$scratch/node.err" ||
    {
      printf 'FAIL %s: its locked attrset does not read\n' "$node"
      return 1
    }
  got=$(XDG_CACHE_HOME="$scratch/cache" nix eval --impure --raw --store "$store" \
    --expr "(builtins.fetchTree (builtins.fromJSON (builtins.readFile \"$locked\"))).narHash" 2>"$scratch/node.err") || rc=$?
  if [ "$rc" -eq 0 ]; then
    short=${got#sha256-}
    printf 'PASS %s: a fresh fetch hashes to sha256-%s\n' "$node" "${short:0:12}"
    return 0
  fi
  err=$(grep -vE '^[[:space:]]*$' "$scratch/node.err" | tac | awk '/error:/ { print; exit } { print }' | tac | tr '\n' ' ' | sed 's/[[:space:]]\{2,\}/ /g' | cut -c1-300)
  printf 'FAIL %s: %s\n' "$node" "${err:-the fresh fetch exited with code $rc}"
  return 1
}

pass=0
fail=0
for node in "${nodes[@]}"; do
  if verify_node "$node"; then
    pass=$((pass + 1))
  else
    fail=$((fail + 1))
  fi
done

printf 'verify-lock-float: %s checked, %s pass, %s fail\n' "${#nodes[@]}" "$pass" "$fail"
if [ "$fail" -gt 0 ]; then
  printf 'verify-lock-float: relock each FAIL in a detached worktree with a cold cache (see the file header), then port the hash lines\n' >&2
  exit 1
fi
