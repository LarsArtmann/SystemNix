#!/usr/bin/env bash
# Fixture tests for scripts/fix-nixpkgs-lock.sh.
#
# The recovery must address the ROOT nixpkgs node, nodes[<root key>.inputs.nixpkgs]:
# the root key carries a suffix whenever other inputs lock their own nixpkgs
# (nixpkgs_14 on 2026-12-17), while the bare key `nixpkgs` belongs to a nested
# copy. A bare nodes.nixpkgs read answers for that copy, so the tool printed
# "already github type" on a tarball-regressed root and repaired nothing.
# Offline: a stub nix answers the prefetch, the re-lock and the check.
#
# Run: bash scripts/test-fix-nixpkgs-lock.sh [path to fix-nixpkgs-lock.sh]  (also a flake check)
# Exit codes: 0 = every leg green, 1 = a contract is broken, 2 = script not found.
set -uo pipefail

SCRIPT="${1:-$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/fix-nixpkgs-lock.sh}"
case $SCRIPT in
  /*) ;;
  *) SCRIPT="$PWD/$SCRIPT" ;;
esac
[ -f "$SCRIPT" ] || {
  echo "fix-nixpkgs-lock.sh not found: $SCRIPT" >&2
  exit 2
}

ROOT_REV="23bf3288d87fd6d46b0f2ef6e7050b770839f5d6"
NESTED_REV="c555305170f8bdcc9d420912c04cdf3d6d61d08c"
TARBALL_URL="https://channels.nixos.org/nixos-unstable/nixos-25.05pre555.abcdef.tar.xz"
fails=0
fail() {
  echo "FAIL: $*" >&2
  fails=$((fails + 1))
}

WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

mkdir -p "$WORK/stub"
# The stub's interpreter is the bash running this test: a build sandbox has no /usr/bin/env.
printf '#!%s\n' "$BASH" >"$WORK/stub/nix"
cat >"$WORK/stub/nix.body" <<'EOF'
case "$1 $2" in
  "flake prefetch")
    printf '{"locked":{"owner":"NixOS","repo":"nixpkgs","rev":"%s","type":"github"},"hash":"sha256-STUBSTUBSTUBSTUBSTUBSTUBSTUBSTUBSTUBSTUBSTUB="}\n' "${3##*/}"
    ;;
  "flake lock" | "flake check") exit 0 ;;
  *)
    echo "stub nix: unexpected call: $*" >&2
    exit 9
    ;;
esac
EOF
cat "$WORK/stub/nix.body" >>"$WORK/stub/nix"
chmod +x "$WORK/stub/nix"
export PATH="$WORK/stub:$PATH"

# A lock whose ROOT nixpkgs node is a tarball while a nested copy holds the
# bare key `nixpkgs` at another rev: the 2026-10-08 regression shape.
make_regressed_lock() {
  cat >"$1/flake.lock" <<EOF
{"nodes":{"nixpkgs":{"locked":{"narHash":"sha256-BBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBB=","owner":"NixOS","repo":"nixpkgs","rev":"$NESTED_REV","type":"github"},"original":{"owner":"NixOS","ref":"nixos-24.11","repo":"nixpkgs","type":"github"}},"nixpkgs_2":{"locked":{"narHash":"sha256-AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA=","rev":"$ROOT_REV","type":"tarball","url":"$TARBALL_URL"},"original":{"type":"tarball","url":"$TARBALL_URL"}},"root":{"inputs":{"nixpkgs":"nixpkgs_2","tool":"nixpkgs"}}},"root":"root","version":7}
EOF
}

# $1 = lock dir, $2 = field path under the ROOT nixpkgs node (e.g. original.type)
root_field() {
  jq -r --arg path "$2" '.root as $r | .nodes[$r].inputs.nixpkgs as $k | .nodes[$k] | getpath($path | split("."))' "$1/flake.lock"
}

run_script() { # $1 = lock dir ; the script reads ./flake.lock, so it runs inside the fixture
  (cd "$1" && bash "$SCRIPT" 2>&1)
}

# Leg 1: the regressed root is repaired in place at its own rev; the nested copy is not touched.
mkdir -p "$WORK/regressed"
make_regressed_lock "$WORK/regressed"
out="$(run_script "$WORK/regressed")"
rc=$?
[ "$rc" -eq 0 ] || fail "regressed lock: exit $rc: $out"
[ "$(root_field "$WORK/regressed" original.type)" = github ] || fail "regressed lock: the ROOT nixpkgs node is still $(root_field "$WORK/regressed" original.type)"
[ "$(root_field "$WORK/regressed" locked.rev)" = "$ROOT_REV" ] || fail "regressed lock: the root rev moved to $(root_field "$WORK/regressed" locked.rev)"
[ "$(root_field "$WORK/regressed" locked.type)" = github ] || fail "regressed lock: the root node still locks a $(root_field "$WORK/regressed" locked.type)"
[ "$(jq -r '.nodes.nixpkgs.locked.rev' "$WORK/regressed/flake.lock")" = "$NESTED_REV" ] || fail "regressed lock: the nested copy with the bare key was rewritten"
case "$out" in
  *"now github type at rev $ROOT_REV"*) ;;
  *) fail "regressed lock: the script did not report the repair: $out" ;;
esac

# Leg 2: a healthy lock is left byte-identical and reported as done.
mkdir -p "$WORK/healthy"
make_regressed_lock "$WORK/healthy"
jq '.nodes.nixpkgs_2.original = {"owner":"NixOS","ref":"nixos-unstable","repo":"nixpkgs","type":"github"} | .nodes.nixpkgs_2.locked = (.nodes.nixpkgs_2.locked | del(.url) + {"owner":"NixOS","repo":"nixpkgs","type":"github"})' \
  "$WORK/healthy/flake.lock" >"$WORK/healthy/lock.tmp"
mv "$WORK/healthy/lock.tmp" "$WORK/healthy/flake.lock"
before="$(sha256sum "$WORK/healthy/flake.lock" | cut -d' ' -f1)"
out="$(run_script "$WORK/healthy")"
rc=$?
[ "$rc" -eq 0 ] || fail "healthy lock: exit $rc: $out"
case "$out" in
  *"already github type"*) ;;
  *) fail "healthy lock: expected the nothing-to-do report, got: $out" ;;
esac
[ "$(sha256sum "$WORK/healthy/flake.lock" | cut -d' ' -f1)" = "$before" ] || fail "healthy lock: the lock file was rewritten"

# Leg 3 (mutation): the bare-key read is the defect these legs pin. A copy of
# the script with every keyed node read replaced by the bare key must fail to
# repair the regressed root.
sed "s/\\[\$k\\]/.nixpkgs/g; s/\\[\$nk\\]/.nixpkgs/g" "$SCRIPT" >"$WORK/mutated.sh"
grep -q 'nodes.nixpkgs.original' "$WORK/mutated.sh" || fail "mutation leg: the sed anchor no longer matches the script (update the test with the script)"
mkdir -p "$WORK/mutated"
make_regressed_lock "$WORK/mutated"
(cd "$WORK/mutated" && bash "$WORK/mutated.sh") >"$WORK/mutated.log" 2>&1
[ "$(root_field "$WORK/mutated" original.type)" = tarball ] || fail "mutation leg: the bare-key read repaired the root anyway, so legs 1 and 2 pin nothing"

if [ "$fails" -eq 0 ]; then
  echo "fix-nixpkgs-lock: 3 legs green (regressed root repaired, healthy lock untouched, bare-key mutation caught)"
else
  echo "fix-nixpkgs-lock: $fails leg(s) FAILED" >&2
  exit 1
fi
