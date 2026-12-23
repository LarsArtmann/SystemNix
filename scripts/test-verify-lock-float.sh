#!/usr/bin/env bash
# Selftest for scripts/verify-lock-float.sh (2026-12-23): a real nix, no
# network, two throwaway git repositories and private stores.
#
# Legs: a sound lock passes; a node whose narHash no fetch yields fails and is
# named, also with a warm cache and the sound tree already in a store; two
# equal locks verify nothing; a path node is skipped; a missing revision and an
# unknown argument are usage errors; and both no-argument modes (uncommitted
# lock, last lock commit) read the pair they promise.
# Run: bash scripts/test-verify-lock-float.sh   (also a flake check)
set -euo pipefail

HERE=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
TOOL="$HERE/verify-lock-float.sh"
scratch=$(mktemp -d "${TMPDIR:-/tmp}/verify-lock-float-selftest.XXXXXX")
# nix makes the paths of the private stores read-only
trap 'chmod -R u+w "$scratch" 2>/dev/null; rm -rf -- "$scratch"' EXIT
export XDG_CACHE_HOME="$scratch/cache"
export NIX_CONFIG="${NIX_CONFIG:-}
experimental-features = nix-command flakes"

pass=0
fail=0

# in_dir <directory> <command...>
in_dir() {
  local dir=$1
  shift
  cd "$dir"
  exec "$@"
}

# expect <name> <exit code> <text the output must contain> -- <command...>
expect() {
  local name=$1 want=$2 needle=$3 out rc=0
  shift 4
  out=$("$@" 2>&1) || rc=$?
  if [ "$rc" = "$want" ] && grep -qF -- "$needle" <<< "$out"; then
    printf 'PASS %s\n' "$name"
    pass=$((pass + 1))
  else
    printf 'FAIL %s: exit %s, want %s; output:\n%s\n' "$name" "$rc" "$want" "$out"
    fail=$((fail + 1))
  fi
}

# commit <repository> <message>
commit() {
  git -C "$1" add -A
  git -C "$1" -c user.name=selftest -c user.email=selftest@example.invalid -c commit.gpgsign=false commit -q -m "$2"
}

up="$scratch/up"
consumer="$scratch/consumer"
mkdir -p "$up" "$consumer"
git -C "$up" init -q
printf '{ description = "upstream"; outputs = { self }: { }; }\n' > "$up/flake.nix"
printf 'one\n' > "$up/file.txt"
git -C "$up" add -A
commit "$up" one

printf '{ description = "consumer"; inputs.up.url = "git+file://%s"; outputs = { self }: { }; }\n' "$up" > "$consumer/flake.nix"
gen_store="local?root=$scratch/gen-store"
if ! (cd "$consumer" && nix flake lock --store "$gen_store" > "$scratch/lock.log" 2>&1); then
  printf 'FAIL fixture: nix flake lock did not run:\n'
  cat "$scratch/lock.log"
  exit 1
fi
good="$consumer/flake.lock"

printf '{"nodes":{}}' > "$scratch/empty.lock"
bogus="sha256-$(head -c 43 /dev/zero | tr '\0' A)="

# variant <nix expression over l> <output lock>
variant() {
  nix eval --impure --json --store "$gen_store" --expr "let l = builtins.fromJSON (builtins.readFile \"$good\"); in $1" > "$2"
}
variant 'l // { nodes = l.nodes // { up = l.nodes.up // { locked = l.nodes.up.locked // { narHash = "'"$bogus"'"; }; }; }; }' "$scratch/poisoned.lock"
variant 'l // { nodes = l.nodes // { local.locked = { type = "path"; path = "/nix/store"; narHash = "'"$bogus"'"; }; }; }' "$scratch/with-path.lock"

nix eval --impure --raw --store "local?root=$scratch/warm-store" --expr "(builtins.fetchTree (builtins.fromJSON (builtins.readFile \"$good\")).nodes.up.locked).narHash" > /dev/null

expect "sound lock passes" 0 "PASS up:" -- bash "$TOOL" --from "$scratch/empty.lock" --to "$good"
expect "sound lock checks one node" 0 "1 checked, 1 pass, 0 fail" -- bash "$TOOL" --from "$scratch/empty.lock" --to "$good"
expect "poisoned node fails by name" 1 "FAIL up:" -- bash "$TOOL" --from "$scratch/empty.lock" --to "$scratch/poisoned.lock"
expect "poisoned node quotes the mismatch" 1 "hash mismatch" -- bash "$TOOL" --from "$scratch/empty.lock" --to "$scratch/poisoned.lock"
expect "poisoned node counts one fail" 1 "1 checked, 0 pass, 1 fail" -- bash "$TOOL" --from "$scratch/empty.lock" --to "$scratch/poisoned.lock"
expect "equal locks verify nothing" 0 "0 node(s) to verify, 0 skipped" -- bash "$TOOL" --from "$good" --to "$good"
expect "path node is skipped" 0 "1 node(s) to verify, 1 skipped" -- bash "$TOOL" --from "$scratch/empty.lock" --to "$scratch/with-path.lock"
expect "path lock still passes the fetched node" 0 "PASS up:" -- bash "$TOOL" --from "$scratch/empty.lock" --to "$scratch/with-path.lock"
expect "missing revision is a usage error" 2 "cannot read flake.lock at revision" -- bash "$TOOL" --from no-such-revision-zz --to "$good"
expect "unknown argument is a usage error" 2 "unknown argument" -- bash "$TOOL" --bogus

repo="$scratch/repo"
mkdir -p "$repo"
git -C "$repo" init -q
cp "$scratch/empty.lock" "$repo/flake.lock"
git -C "$repo" add flake.lock
commit "$repo" empty
cp "$scratch/poisoned.lock" "$repo/flake.lock"
expect "uncommitted lock is checked against HEAD" 1 "HEAD -> " -- in_dir "$repo" bash "$TOOL"
commit "$repo" poisoned
expect "clean tree checks the last lock commit" 1 "~1 -> " -- in_dir "$repo" bash "$TOOL"
expect "last lock commit is the one compared" 1 "FAIL up:" -- in_dir "$repo" bash "$TOOL"
cp "$good" "$repo/flake.lock"
commit "$repo" sound
expect "a sound lock commit passes" 0 "PASS up:" -- in_dir "$repo" bash "$TOOL"

printf 'verify-lock-float selftest: %s pass, %s fail\n' "$pass" "$fail"
[ "$fail" -eq 0 ]
