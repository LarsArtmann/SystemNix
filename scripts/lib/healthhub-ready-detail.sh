#!/usr/bin/env bash
# healthhub_ready_detail <body file> - the checks that keep a go-health
# /readyz answer from passing, for the Health Hub line of the post-deploy
# battery. The answer is the hub's aggregate over every remote
# ({"status":"fail","checks":{"<remote>/<check>":{"status":"pass","since":…}
# …}}); the battery used to print the bare status ("a remote is dark or
# reporting fail") and leave the reader to fetch the body. Every failing
# check is named with its reason, the first five warnings after it, and a
# count. An empty, missing or non-JSON body prints nothing: the caller
# keeps its generic line. Never fails, under `set -Eeuo pipefail` too (a jq
# that cannot parse the body is an ordinary outcome here).
# Fixture test: scripts/test-healthhub-ready-detail.sh.
healthhub_ready_detail() {
  local body="$1"
  [ -s "$body" ] || return 0
  jq -r '
    [(.checks // {}) | to_entries[] | select(.value.status == "fail")
      | "\(.key) (\((.value.error // "no reason given") | tostring | .[0:140]))"] as $fail
    | [(.checks // {}) | to_entries[] | select(.value.status == "warn")
      | "\(.key) (\((.value.error // "no reason given") | tostring | .[0:140]))"] as $warn
    | "not passing - failing \($fail | length): \(if ($fail | length) == 0 then "none" else ($fail | join("; ")) end)"
      + "; warning \($warn | length): \(if ($warn | length) == 0 then "none" else ($warn[0:5] | join("; ")) end)"
      + "\(if ($warn | length) > 5 then "; and \(($warn | length) - 5) more" else "" end)"
      + " (a failing remote fails the hub; a warning is tolerated by design; the whole answer is the /readyz page of the hub)"
  ' "$body" 2>/dev/null || true
}
