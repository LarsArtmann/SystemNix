#!/usr/bin/env bash
# auth_gateway_4xx_line <vhost> <status through the gateway> <backend port
# or -> <status on the backend's own port, or ""> - one line for the
# post-deploy battery's auth-gateway probe, "PASS<TAB>message" or
# "WARN<TAB>message".
#
# A 4xx through a forward-auth vHost on the LAN is the backend's own
# refusal of an anonymous request for / (401: its own login, 404: no root
# route): the gateway is healthy when the backend's port gives the same
# answer without it. A different answer there means the gateway rewrote
# it, or another process holds the port: the 8124 squatter of 2026-12-19
# answered 404 in place of paperless-facts. Until 2026-12-20 every such
# answer was a bare "unexpected status" WARN on every deploy.
# Fixture test: scripts/test-auth-gateway-verdict.sh.
#
# The same holds for a 3xx: 2027-01-02 legal-graph's 307 from / to
# /legal-graph is the backend's own redirect passed by the gateway, and
# was a bare "unexpected status" WARN on every deploy until then.
# auth_gateway_3xx_line <vhost> <status through the gateway> <backend
# port> <status on the backend's own port, or ""> <path of the backend's
# redirect URL, or ""> - one line for that probe, same output contract.
auth_gateway_4xx_line() {
  local vhost="$1" status="$2" port="$3" direct="$4"
  if [ -n "$direct" ] && [ "$direct" = "$status" ]; then
    printf 'PASS\t%s → %s (auth gateway healthy: the backend on :%s answers / with the same status, its own refusal of an anonymous request)\n' "$vhost" "$status" "$port"
  else
    printf 'WARN\t%s → %s through the gateway but %s on the backend'"'"'s own port :%s (a 401 or 404 that the backend gives too is healthy; differing answers mean the gateway rewrote it or another process holds the port)\n' "$vhost" "$status" "${direct:-no answer}" "$port"
  fi
}
auth_gateway_3xx_line() {
  local vhost="$1" status="$2" port="$3" direct="$4" direct_path="$5"
  if [ -n "$direct" ] && [ "$direct" = "$status" ]; then
    printf 'PASS\t%s → %s (auth gateway healthy: the backend on :%s answers / with the same redirect, its own redirect of an anonymous request%s)\n' "$vhost" "$status" "$port" "${direct_path:+ to $direct_path}"
  else
    printf 'WARN\t%s → %s through the gateway but %s on the backend'"'"'s own port :%s (a 3xx that the backend gives too is healthy; differing answers mean the gateway rewrote it or another process holds the port)\n' "$vhost" "$status" "${direct:-no answer}" "$port"
  fi
}
