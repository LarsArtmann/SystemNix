#!/usr/bin/env bash
# Fixture selftest for scripts/lib/auth-gateway-verdict.sh: the line the
# post-deploy battery prints when a forward-auth vHost answers an
# anonymous request with a 4xx. The legs are the two live shapes of
# 2026-12-20 (pimsync 401, paperless-facts 404, each the same on the
# backend's own port), the squatter shape (404 through the gateway, a
# different answer on the port), a silent backend, a static vHost without
# a port, and the two-field split the battery reads. Exits non-zero on the
# first violated expectation. Wired as checks.<system>.auth-gateway-verdict-selftest.
set -uo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
LIB="${LIB:-$here/lib/auth-gateway-verdict.sh}"

abort() {
  echo "SELFTEST FAIL: $*" >&2
  exit 1
}
PASS=()
ok() {
  PASS+=("$*")
  echo "PASS $*"
}

scratch="$(mktemp -d "${TMPDIR:-/tmp}/auth-gateway-verdict-selftest.XXXXXX")"
trap 'rm -rf "$scratch"' EXIT

# shellcheck source=scripts/lib/auth-gateway-verdict.sh disable=SC1091
source "$LIB"

line_of() {
  auth_gateway_4xx_line "$@"
}
line3_of() {
  auth_gateway_3xx_line "$@"
}

# 1. pimsync: 401 through the gateway, 401 on its own port.
line="$(line_of "pimsync.home.lan" 401 8111 401)"
case "$line" in
"PASS$(printf '\t')pimsync.home.lan → 401 (auth gateway healthy: the backend on :8111 answers / with the same status"*) ;;
*) abort "pimsync shape must PASS (got: $line)" ;;
esac
ok "a 401 the backend gives too: PASS"

# 2. paperless-facts: 404 through the gateway, 404 on its own port.
line="$(line_of "paperless-facts.home.lan" 404 8124 404)"
case "$line" in
"PASS$(printf '\t')paperless-facts.home.lan → 404 (auth gateway healthy"*) ;;
*) abort "paperless-facts shape must PASS (got: $line)" ;;
esac
ok "a 404 the backend gives too: PASS"

# 3. the squatter: 404 through the gateway, the real service answers 401
#    on the port, or anything else.
line="$(line_of "paperless-facts.home.lan" 404 8124 401)"
case "$line" in
"WARN$(printf '\t')paperless-facts.home.lan → 404 through the gateway but 401 on the backend's own port :8124"*) ;;
*) abort "differing answers must WARN (got: $line)" ;;
esac
ok "differing answers through the gateway and on the port: WARN"

# 4. a silent backend: no answer is not the same status.
line="$(line_of "pimsync.home.lan" 401 8111 "")"
case "$line" in
"WARN$(printf '\t')pimsync.home.lan → 401 through the gateway but no answer on the backend's own port :8111"*) ;;
*) abort "a silent backend must WARN (got: $line)" ;;
esac
ok "a backend that does not answer its own port: WARN"

# 5. a static vHost (port -): nothing to compare.
line="$(line_of "signoz.home.lan" 404 - "")"
case "$line" in
"WARN$(printf '\t')signoz.home.lan → 404 through the gateway but no answer on the backend's own port :-"*) ;;
*) abort "a static vHost must WARN (got: $line)" ;;
esac
ok "a static vHost: WARN, nothing to compare with"

# 6. exactly two fields, the first PASS or WARN: the battery splits them.
for shape in "a.home.lan 401 8111 401" "a.home.lan 404 8124 500"; do
  # shellcheck disable=SC2086
  mapfile -t fields < <(line_of $shape | tr '\t' '\n')
  [ "${#fields[@]}" -eq 2 ] || abort "expected two fields for [$shape], got ${#fields[@]}"
  case "${fields[0]}" in
  PASS | WARN) ;;
  *) abort "the first field must be PASS or WARN for [$shape] (got: ${fields[0]})" ;;
  esac
done
ok "every line is a verdict and a message, two fields"

# 7. the battery reads the two fields the way it splits them.
cat >"$scratch/split.sh" <<SPLIT
set -Eeuo pipefail
source "$LIB"
line="\$(auth_gateway_4xx_line a.home.lan 401 8111 401)"
IFS="\$(printf '\t')" read -r verdict message <<<"\$line"
[ "\$verdict" = PASS ] || exit 3
case "\$message" in *"a.home.lan → 401"*) ;; *) exit 4 ;; esac
printf 'split-ok\n'
SPLIT
out="$(bash "$scratch/split.sh" 2>&1)"
[ "$out" = "split-ok" ] || abort "the battery's split failed (got: $out)"
ok "the battery's two-field read under set -Eeuo pipefail"

# 8. legal-graph: 307 through the gateway, its own 307 to /legal-graph.
line="$(auth_gateway_3xx_line "legal-graph.home.lan" 307 8134 307 "/legal-graph")"
case "$line" in
"PASS$(printf '\t')legal-graph.home.lan → 307 (auth gateway healthy"*) ;;
*) abort "the legal-graph 307 must PASS (got: $line)" ;;
esac
ok "a 307 the backend gives too: PASS"

# 9. 302 through the gateway, the backend's own 302.
line="$(auth_gateway_3xx_line "redirector.home.lan" 302 8200 302 "/login")"
case "$line" in
"PASS$(printf '\t')redirector.home.lan → 302 (auth gateway healthy"*) ;;
*) abort "a matching 302 must PASS (got: $line)" ;;
esac
ok "a 302 the backend gives too: PASS"

# 10. a 307 the backend does not give: it answers 200 on the port.
line="$(auth_gateway_3xx_line "legal-graph.home.lan" 307 8134 200 "")"
case "$line" in
"WARN$(printf '\t')legal-graph.home.lan → 307 through the gateway but 200 on the backend's own port :8134"*) ;;
*) abort "a differing 3xx must WARN (got: $line)" ;;
esac
ok "a 3xx differing between the gateway and the port: WARN"

# 11. a silent backend: no answer is not the same status.
line="$(auth_gateway_3xx_line "legal-graph.home.lan" 307 8134 "" "")"
case "$line" in
"WARN$(printf '\t')legal-graph.home.lan → 307 through the gateway but no answer on the backend's own port :8134"*) ;;
*) abort "a silent backend must WARN (got: $line)" ;;
esac
ok "a 3xx with a backend that does not answer its own port: WARN"

# 12. exactly two fields, the first PASS or WARN: the battery splits them.
for shape3 in "a.home.lan 307 8134 307 /legal-graph" "b.home.lan 302 8200 200 /login"; do
  # shellcheck disable=SC2086
  mapfile -t fields3 < <(auth_gateway_3xx_line $shape3 | tr '\t' '\n')
  [ "${#fields3[@]}" -eq 2 ] || abort "expected two fields for [$shape3], got ${#fields3[@]}"
  case "${fields3[0]}" in
  PASS | WARN) ;;
  *) abort "the first field must be PASS or WARN for [$shape3] (got: ${fields3[0]})" ;;
  esac
done
ok "every 3xx line is a verdict and a message, two fields"

echo "auth-gateway-verdict selftest: ${#PASS[@]} of 12 checks passed"
