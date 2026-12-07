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
# function against a fixture HTTP server. The Pocket ID door probe further
# down (media_atlas_oidc_probe, Leg E) takes its issuer URL, client id and
# provider key the same way.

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

# media_atlas_oidc_has_param <url> <name=value>: does the query string of
# <url> carry the parameter <name=value> (as a whole value: followed by `&`
# or the end of the string)? Pure bash: the probe lib runs in the selftest
# sandbox with no awk.
media_atlas_oidc_has_param() {
  case "$1" in
  *"?$2&"* | *"&$2&"* | *"?$2" | *"&$2") return 0 ;;
  esac
  return 1
}

# media_atlas_query_param <url> <name>: the raw (still percent-encoded)
# value of one query parameter, "" when the URL has no such parameter.
media_atlas_query_param() {
  local query="${1#*\?}" pair
  if [ "$query" = "$1" ]; then
    return 0
  fi
  query="${query%%#*}"
  while [ -n "$query" ]; do
    pair="${query%%&*}"
    if [ "$pair" = "$query" ]; then query=""; else query="${query#*&}"; fi
    case "$pair" in
    "$2="*)
      printf '%s' "${pair#*=}"
      return 0
      ;;
    esac
  done
  return 0
}

# media_atlas_url_unescape <value>: decodes `+` and %XX (form encoding) in
# pure bash, so an issuer's rejection text reaches the operator readable.
media_atlas_url_unescape() {
  local s="${1//+/ }"
  local out="" i=0 n=${#s} c h
  while [ "$i" -lt "$n" ]; do
    c="${s:$i:1}"
    if [ "$c" = "%" ] && [ "$((i + 2))" -lt "$n" ]; then
      h="${s:$((i + 1)):2}"
      case "$h" in
      [0-9A-Fa-f][0-9A-Fa-f])
        printf -v c "\\x$h"
        i=$((i + 2))
        ;;
      esac
    fi
    out+="$c"
    i=$((i + 1))
  done
  printf '%s' "$out"
}

# media_atlas_header_location <header-file>: the value of the first
# Location header in a curl -D capture, "" when the response carries none.
media_atlas_header_location() {
  local line
  while IFS= read -r line || [ -n "$line" ]; do
    case "$line" in
    [Ll]ocation:*)
      line="${line#*[Ll]ocation:}"
      line="${line#"${line%%[![:space:]]*}"}"
      printf '%s' "${line%$'\r'}"
      return 0
      ;;
    esac
  done <"$1"
}

# media_atlas_oidc_probe, the Pocket ID door: a post-deploy battery leg.
#
# The auth gate probe above proves the hub is CLOSED. This one proves the
# sign-in the owner is meant to use WORKS, as far as a probe can without a
# passkey:
#   - the login page links the Pocket ID button: the hub runs with an OIDC
#     provider (a passkey-only hub renders no such link; the 2026-12-06
#     build rendered a DEAD one that answered 500)
#   - GET <base>/auth/oauth/<provider>/begin answers 302 to
#     <issuer>/authorize?... carrying client_id=<client>, the registered
#     redirect_uri (<base>/auth/oauth/<provider>/callback, percent-encoded
#     the way Go's url.Values encodes it) and a PKCE S256 challenge. That
#     redirect exists only if discovery, DNS, the CA-signed TLS path and the
#     client secret all worked INSIDE the hub's sandbox: the whole OIDC
#     front half, short of the passkey ceremony.
#   - the issuer accepts that authorization request: replaying the redirect
#     against Pocket ID must open its sign-in interaction. An unknown
#     client, an unregistered callback or a missing PKCE challenge makes
#     Pocket ID answer with an error redirect instead; that is the failure the
#     owner would see after clicking the button, caught here before the
#     first click.
#   - POST <base>/auth/register answers 404: OIDC mode closes passkey
#     self-registration (the passkey-only build has OPEN registration).
#
# The register POST CANNOT create an account, whatever the hub answers: its
# body is not valid JSON, so a hub with open registration rejects the
# request before any service call (400) instead of registering the sender.
# The status still tells the two postures apart (404 = route closed).
#
# `<issuer>/authorize` and `<issuer>/interaction` are Pocket ID's
# authorization and sign-in endpoint shapes; an error redirect is detected
# by its `error` parameter, not by one endpoint shape.
#
# The lib carries no hostname and no names: the caller passes the base URL,
# the timeout, the issuer URL, the client id and the provider key.
#
# Sets:
#   media_atlas_oidc_page_status        HTTP code of GET / (000 = transport fail)
#   media_atlas_oidc_page_has_button    yes | no | "" (not evaluated)
#   media_atlas_oidc_begin_status       HTTP code of the begin route ("" = not sent)
#   media_atlas_oidc_begin_location     the begin redirect's Location header
#   media_atlas_oidc_issuer_status      HTTP code of the replayed authorize request ("" = not sent)
#   media_atlas_oidc_issuer_location    that answer's Location header
#   media_atlas_oidc_register_status    HTTP code of POST /auth/register ("" = not sent)
#   media_atlas_oidc_verdict            the message to print
# Returns 0 = door open, 1 = broken. The verdict is always set.
media_atlas_oidc_probe() { # <base-url> <timeout-seconds> <issuer-url> <client-id> <provider-key>
  local base="$1" timeout="$2" issuer="$3" client_id="$4" provider="$5"
  local page_tmp header_tmp body location encoded_redirect issuer_location raw_error description
  media_atlas_oidc_page_status=""
  media_atlas_oidc_page_has_button=""
  media_atlas_oidc_begin_status=""
  media_atlas_oidc_begin_location=""
  media_atlas_oidc_issuer_status=""
  media_atlas_oidc_issuer_location=""
  media_atlas_oidc_register_status=""
  media_atlas_oidc_verdict="media-atlas Pocket ID door: probe did not run"

  page_tmp="$(mktemp)"
  media_atlas_oidc_page_status="$(curl -s --max-time "$timeout" -o "$page_tmp" -w '%{http_code}' "$base/" 2>/dev/null || true)"
  body="$(cat "$page_tmp" 2>/dev/null || true)"
  rm -f "$page_tmp"
  if [ "$media_atlas_oidc_page_status" != "200" ]; then
    media_atlas_oidc_verdict="media-atlas Pocket ID door: login page returned $media_atlas_oidc_page_status (expected 200)"
    return 1
  fi

  media_atlas_oidc_page_has_button=no
  case "$body" in
  *"/auth/oauth/$provider/begin"*) media_atlas_oidc_page_has_button=yes ;;
  esac
  if [ "$media_atlas_oidc_page_has_button" != "yes" ]; then
    media_atlas_oidc_verdict="media-atlas Pocket ID door: the login page links no Pocket ID sign-in (the hub runs without its OIDC provider)"
    return 1
  fi

  header_tmp="$(mktemp)"
  media_atlas_oidc_begin_status="$(curl -s --max-time "$timeout" -o /dev/null -D "$header_tmp" -w '%{http_code}' "$base/auth/oauth/$provider/begin" 2>/dev/null || true)"
  location="$(media_atlas_header_location "$header_tmp")"
  rm -f "$header_tmp"
  # shellcheck disable=SC2034  # read by the sourcing scripts (deploy evidence)
  media_atlas_oidc_begin_location="$location"

  if [ "$media_atlas_oidc_begin_status" != "302" ]; then
    media_atlas_oidc_verdict="media-atlas Pocket ID door: /auth/oauth/$provider/begin returned $media_atlas_oidc_begin_status (expected 302 to the issuer)"
    case "$media_atlas_oidc_begin_status" in
    5*) media_atlas_oidc_verdict="$media_atlas_oidc_verdict: the sign-in door is BROKEN (the dead-button failure of 2026-12-06)" ;;
    esac
    return 1
  fi
  if [ -z "$location" ]; then
    media_atlas_oidc_verdict="media-atlas Pocket ID door: /auth/oauth/$provider/begin answered 302 without a Location header"
    return 1
  fi
  case "$location" in
  "$issuer/authorize?"*) ;;
  *)
    media_atlas_oidc_verdict="media-atlas Pocket ID door: begin redirects to ${location%%\?*} instead of the issuer's authorize endpoint ($issuer/authorize)"
    return 1
    ;;
  esac
  if ! media_atlas_oidc_has_param "$location" "client_id=$client_id"; then
    media_atlas_oidc_verdict="media-atlas Pocket ID door: the authorize redirect carries no client_id=$client_id"
    return 1
  fi

  # Go's url.Values.Encode() escapes `:` and `/` and leaves the rest of this
  # ASCII path alone.
  encoded_redirect="$base/auth/oauth/$provider/callback"
  encoded_redirect="${encoded_redirect//:/%3A}"
  encoded_redirect="${encoded_redirect//\//%2F}"
  if ! media_atlas_oidc_has_param "$location" "redirect_uri=$encoded_redirect"; then
    media_atlas_oidc_verdict="media-atlas Pocket ID door: the authorize redirect carries a redirect_uri other than $base/auth/oauth/$provider/callback (the registered callback drifted)"
    return 1
  fi
  if ! media_atlas_oidc_has_param "$location" "code_challenge_method=S256"; then
    media_atlas_oidc_verdict="media-atlas Pocket ID door: the authorize redirect carries no PKCE S256 challenge"
    return 1
  fi

  # Pocket ID's verdict on the request: does it know this client with this
  # callback? A rejected request comes back as a redirect that carries the
  # reason (to its error page, or to the callback as an OAuth error).
  header_tmp="$(mktemp)"
  media_atlas_oidc_issuer_status="$(curl -s --max-time "$timeout" -o /dev/null -D "$header_tmp" -w '%{http_code}' "$location" 2>/dev/null || true)"
  issuer_location="$(media_atlas_header_location "$header_tmp")"
  rm -f "$header_tmp"
  # shellcheck disable=SC2034  # read by the sourcing scripts (deploy evidence)
  media_atlas_oidc_issuer_location="$issuer_location"
  raw_error="$(media_atlas_query_param "$issuer_location" error)"
  if [ -n "$raw_error" ]; then
    description="$(media_atlas_query_param "$issuer_location" error_description)"
    if [ -n "$description" ]; then
      media_atlas_oidc_verdict="media-atlas Pocket ID door: Pocket ID rejects the authorization request ($raw_error): $(media_atlas_url_unescape "$description")"
    else
      media_atlas_oidc_verdict="media-atlas Pocket ID door: Pocket ID rejects the authorization request: $(media_atlas_url_unescape "$raw_error")"
    fi
    return 1
  fi
  case "$media_atlas_oidc_issuer_status" in
  2??) ;;
  3??)
    if [ -z "$issuer_location" ]; then
      media_atlas_oidc_verdict="media-atlas Pocket ID door: Pocket ID answered $media_atlas_oidc_issuer_status to the authorization request without a Location header (expected a 302 to its sign-in interaction)"
      return 1
    fi
    ;;
  *)
    media_atlas_oidc_verdict="media-atlas Pocket ID door: Pocket ID answered $media_atlas_oidc_issuer_status to the authorization request (expected a 302 to its sign-in interaction; 000 = not reachable or its certificate is not trusted)"
    return 1
    ;;
  esac

  # Last leg (see the header: this request cannot create an account).
  media_atlas_oidc_register_status="$(curl -s --max-time "$timeout" -o /dev/null -w '%{http_code}' -X POST --data '{' "$base/auth/register" 2>/dev/null || true)"
  if [ "$media_atlas_oidc_register_status" != "404" ]; then
    media_atlas_oidc_verdict="media-atlas Pocket ID door: POST /auth/register answered $media_atlas_oidc_register_status (expected 404: OIDC mode closes passkey self-registration; another status means the route is live)"
    return 1
  fi

  media_atlas_oidc_verdict="media-atlas Pocket ID door: login page links the sign-in, begin redirects to the issuer with the registered client and callback, Pocket ID accepts the authorization request, registration closed"
  return 0
}
