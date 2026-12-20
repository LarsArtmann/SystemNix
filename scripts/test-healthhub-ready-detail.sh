#!/usr/bin/env bash
# Fixture selftest for scripts/lib/healthhub-ready-detail.sh, the detail
# the post-deploy battery prints when the Health Hub's /readyz does not
# pass. The legs feed go-health answers as fixtures: every failing check
# with its reason, the first five warnings and a count, a missing reason,
# a long one cut, an "off" check (not a failure), a body that is not JSON,
# an empty one, and the wrapper's `set -Eeuo pipefail` discipline. Exits
# non-zero on the first violated expectation.
# Wired as checks.<system>.healthhub-ready-detail-selftest.
set -uo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
LIB="${LIB:-$here/lib/healthhub-ready-detail.sh}"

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

scratch="$(mktemp -d "${TMPDIR:-/tmp}/healthhub-ready-detail-selftest.XXXXXX")"
trap 'rm -rf "$scratch"' EXIT

# shellcheck source=scripts/lib/healthhub-ready-detail.sh disable=SC1091
source "$LIB"

warn() {
  # warn <name> [error] - one warning entry for a jq fixture
  printf '{"status":"warn","error":"%s","since":"2026-12-20T16:04:47+01:00"}' "${2:-no reason field}"
}

# 1. One failing check and seven warnings: the failure with its reason,
#    the first five warnings, the count of the rest.
{
  echo -n '{"status":"fail","shutting_down":false,"checks":{'
  echo -n '"dnsblockd/reachable":{"status":"fail","error":"fetch: unexpected HTTP status 503 Service Unavailable"},'
  echo -n '"cv/SystemResources":'"$(warn cv-memory 'high memory usage: 562.21 MB allocated (threshold 500)')"','
  echo -n '"discordsync/disk-space":'"$(warn discordsync 'disk nearly full: 41.0 GiB free of 927.5 GiB (4.4%)')"','
  echo -n '"indexer-web/projection-lag":'"$(warn indexer 'projection lag beyond tolerance: 14h40m')"','
  echo -n '"renamer/file_watcher":{"status":"off","error":"watcher runs in the watcher process"},'
  echo -n '"tq/dlq":'"$(warn dlq '559 dead-lettered task(s)')"','
  echo -n '"tq/projection":'"$(warn fold 'fold 30391 fact(s) behind the journal head')"','
  echo -n '"tq/workers":'"$(warn workers 'no worker heartbeat in 10m0s')"','
  echo -n '"cv/database":{"status":"pass","since":"2026-12-19T01:49:27+01:00"}}}'
} >"$scratch/readyz.json"
out="$(healthhub_ready_detail "$scratch/readyz.json")"
expect "failing check named" "$out" "failing 1: dnsblockd/reachable (fetch: unexpected HTTP status 503 Service Unavailable)"
expect "first warning named" "$out" "warning 6: cv/SystemResources (high memory usage: 562.21 MB allocated (threshold 500))"
expect "fifth warning named" "$out" "tq/projection (fold 30391 fact(s) behind the journal head)"
expect "the rest counted" "$out" "; and 1 more"
reject "the sixth warning left out" "$out" "tq/workers"
reject "an off check is not a warning" "$out" "renamer/file_watcher"
reject "a passing check is not named" "$out" "cv/database"
expect "the reader is pointed at the answer" "$out" "the whole answer is the /readyz page of the hub"
ok "one failure and seven warnings: failure with reason, five warnings, the rest counted"

# 2. Warnings only: no failure, all warnings listed.
{
  echo -n '{"status":"warn","checks":{"a/disk":'"$(warn a 'disk full')"',"b/lag":'"$(warn b 'lag 9s')"'}}'
} >"$scratch/warn.json"
out="$(healthhub_ready_detail "$scratch/warn.json")"
expect "no failure" "$out" "failing 0: none"
expect "both warnings" "$out" "warning 2: a/disk (disk full); b/lag (lag 9s)"
reject "no count line without a rest" "$out" "and"
ok "warnings only: failing none, both warnings"

# 3. A failing check without a reason field.
printf '{"status":"fail","checks":{"x/y":{"status":"fail","since":null}}}' >"$scratch/noreason.json"
out="$(healthhub_ready_detail "$scratch/noreason.json")"
expect "missing reason" "$out" "failing 1: x/y (no reason given)"
ok "a failing check without a reason: said so"

# 4. A long reason is cut at 140 characters.
long="$(head -c 300 /dev/zero | tr '\0' 'x')"
printf '{"status":"warn","checks":{"long/reason":%s}}' "$(warn long "$long")" >"$scratch/long.json"
out="$(healthhub_ready_detail "$scratch/long.json")"
expect "long reason kept to its start" "$out" "long/reason ($(printf '%s' "$long" | cut -c1-140))"
reject "long reason is cut" "$out" "$(printf '%s' "$long" | cut -c1-160)"
ok "a long reason is cut at 140 characters"

# 5. A reason that is not a string.
printf '{"status":"fail","checks":{"n/umber":{"status":"fail","error":503}}}' >"$scratch/number.json"
out="$(healthhub_ready_detail "$scratch/number.json")"
expect "numeric reason" "$out" "failing 1: n/umber (503)"
ok "a non-string reason is printed"

# 6. Not JSON, empty, missing: nothing, and never a failure.
printf '<html>503</html>' >"$scratch/html"
out="$(healthhub_ready_detail "$scratch/html")"
[ -z "$out" ] || abort "a non-JSON body must print nothing (got: $out)"
: >"$scratch/empty"
out="$(healthhub_ready_detail "$scratch/empty")"
[ -z "$out" ] || abort "an empty body must print nothing (got: $out)"
out="$(healthhub_ready_detail "$scratch/absent")"
[ -z "$out" ] || abort "a missing body must print nothing (got: $out)"
ok "a non-JSON, empty or missing body: nothing printed"

# 7. No checks object at all.
printf '{"status":"fail"}' >"$scratch/nochecks.json"
out="$(healthhub_ready_detail "$scratch/nochecks.json")"
expect "no checks object" "$out" "failing 0: none; warning 0: none"
ok "an answer without checks: zero and zero"

# 8. Under the wrapper's discipline: the non-JSON body is an ordinary
#    outcome, not an exit.
cat >"$scratch/strict.sh" <<STRICT
set -Eeuo pipefail
source "$LIB"
out="\$(healthhub_ready_detail "$scratch/html")"
[ -z "\$out" ]
out="\$(healthhub_ready_detail "$scratch/readyz.json")"
case "\$out" in *"dnsblockd/reachable"*) ;; *) exit 3 ;; esac
printf '%s\n' "strict-ok"
STRICT
out="$(bash "$scratch/strict.sh" 2>&1)"
expect "strict discipline" "$out" "strict-ok"
ok "set -Eeuo pipefail: an unparsable body does not exit the battery"

echo "healthhub-ready-detail selftest: ${#PASS[@]} of 8 checks passed"
