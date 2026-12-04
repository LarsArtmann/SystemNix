# shellcheck shell=bash
# media-atlas auth gate probe — post-deploy battery leg.
#
# The media-atlas hub (a loopback backend behind the map vHost) switched
# from an API key to a session login. After a deploy, post-deploy-check.sh
# must prove the auth gate is CLOSED before anything else is trusted:
#   - an anonymous GET /          must be the login page: HTTP 200 whose body
#                                  carries the MediaAtlas marker (a 200 with a
#                                  foreign body means another backend sits
#                                  behind the vHost)
#   - an anonymous GET /api/assets must be refused with HTTP 401. Anything
#                                  else is a failed gate, and a 2xx there is
#                                  the plan's risk R1: the machine API is OPEN
#                                  to anonymous callers.
# A redirect on the page is a failure too (the request is sent WITHOUT -L so
# a 3xx stays visible instead of being followed into a green-looking 200).
#
# The lib carries no hostname and no port: the caller passes the base URL
# (production: the published https URL; the selftest: a fixture server).
# The wiring in post-deploy-check.sh is separate; the selftest
# (scripts/test-post-deploy-probe-fixtures.sh, Leg D) drives this SAME
# function against a fixture HTTP server.

media_atlas_auth_gate_probe() { # media_atlas_auth_gate_probe <base-url> <timeout-seconds>
  # Always issues BOTH requests, then evaluates. Returns 0 = gate closed,
  # 1 = open or broken. Sets:
  #   media_atlas_auth_gate_page_status  HTTP code of GET / (000 = transport fail)
  #   media_atlas_auth_gate_api_status   HTTP code of GET /api/assets
  #   media_atlas_auth_gate_page_body    body of GET / (empty on transport fail)
  #   media_atlas_auth_gate_verdict      the message to print
  local base="$1" timeout="$2" page_tmp
  page_tmp="$(mktemp)"
  media_atlas_auth_gate_page_body=""
  # curl ALWAYS prints the -w output (000) even when the transport fails, so
  # the fallback must be `|| true`, never `|| echo 000` (that would
  # double-emit "000\n000" into the capture).
  media_atlas_auth_gate_page_status="$(curl -s --max-time "$timeout" -o "$page_tmp" -w '%{http_code}' "$base/" 2>/dev/null || true)"
  media_atlas_auth_gate_api_status="$(curl -s --max-time "$timeout" -o /dev/null -w '%{http_code}' "$base/api/assets" 2>/dev/null || true)"
  if [ -r "$page_tmp" ]; then
    media_atlas_auth_gate_page_body="$(cat "$page_tmp" 2>/dev/null || true)"
  fi
  rm -f "$page_tmp"

  if [ "$media_atlas_auth_gate_page_status" != "200" ]; then
    media_atlas_auth_gate_verdict="media-atlas auth gate: login page returned $media_atlas_auth_gate_page_status (expected 200)"
    return 1
  fi
  case "$media_atlas_auth_gate_page_body" in
  *MediaAtlas*) ;;
  *)
    media_atlas_auth_gate_verdict="media-atlas auth gate: login page is 200 but its body lacks the MediaAtlas marker (another backend behind the vHost?)"
    return 1
    ;;
  esac
  if [ "$media_atlas_auth_gate_api_status" != "401" ]; then
    media_atlas_auth_gate_verdict="media-atlas auth gate: anonymous /api/assets returned $media_atlas_auth_gate_api_status (expected 401)"
    case "$media_atlas_auth_gate_api_status" in
    2*) media_atlas_auth_gate_verdict="$media_atlas_auth_gate_verdict: the machine API is OPEN to anonymous callers" ;;
    esac
    return 1
  fi
  media_atlas_auth_gate_verdict="media-atlas auth gate: login page 200 with the MediaAtlas marker, anonymous /api/assets 401"
  return 0
}
