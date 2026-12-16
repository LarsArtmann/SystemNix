#!/usr/bin/env bash
# Fixture battery for the 2026-10-28 post-deploy probe additions (they
# shipped verification-checked-only: docs/status/2026-10-28_01-20_… §b.1/b.2):
#
#   Leg A  unit_enabled wants-symlink harness (lib/unit-enabled-probe.sh):
#          multi-user / timer-alias / late-applications / other-unit
#          carve-out / present-but-disabled / absent — against a fixture
#          root reached through a SYMLINKED /etc/systemd/system (the
#          trailing-slash trap the first version shipped with: find does
#          not follow a symlinked root, so the passing legs only stay
#          green while the slash survives).
#
#   Leg B  authenticated /api/ingest probe status matrix
#          (lib/pap-ingest-probe.sh) against a fixture HTTP server:
#          2xx pass; 401/403/405/400/422 each map to their NAMED fail
#          diagnosis; transport reset maps to the catch-all. The server
#          also records the winning request so the probe's wire shape
#          (method, Authorization bearer, JSON body keys) is pinned — the
#          body was mirrored from gatus-config.nix and never fired at
#          authoring time.
#
#   Leg C  wiring pins: post-deploy-check.sh must source every lib and
#          carry no inline definitions (a re-inline would silently orphan
#          legs A/B/D/E from the file deploys actually run).
#
#   Leg E  media-atlas Pocket ID door probe matrix
#          (media_atlas_oidc_probe in the same lib): one python3 process
#          plays the hub AND Pocket ID, records every request, and pins
#          each failure class of the sign-in the owner clicks (dead
#          button, wrong client, drifted callback, missing PKCE, a
#          request Pocket ID rejects, open registration) plus the order
#          of the legs: no register POST behind a broken door.
#
#   Leg F  mutation legs: copies of the lib with one regression each
#          (issuer verdict skipped, a register body that could create an
#          account, PKCE check dropped, register POST moved first) must
#          turn Leg E red on the assertion that pins the property; a
#          comment-only control must stay green.
#
#   Leg G  polkit agent block, extracted verbatim from
#          post-deploy-check.sh: it rules through polkit_agent_state
#          (scripts/lib/polkit-agent.sh), so with stubs it prints PASS for a
#          registered agent, FAIL for a down agent unit, SKIP without a
#          graphical session and WARN when nothing is declared or the user
#          manager cannot be asked, each with exit 0; the bus-name probe it
#          replaced (never satisfied by a libpolkit-agent agent) must not
#          return. Without a session bus (selftest sandbox) the block reports
#          skip instead.
#
# Run directly or via the post-deploy-probe-selftest flake check.
set -uo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib/unit-enabled-probe.sh disable=SC1091
source "$here/lib/unit-enabled-probe.sh"
# shellcheck source=lib/pap-ingest-probe.sh disable=SC1091
source "$here/lib/pap-ingest-probe.sh"
# shellcheck source=lib/media-atlas-auth-gate-probe.sh disable=SC1091
source "$here/lib/media-atlas-auth-gate-probe.sh"

PASS_CNT=0
FAIL_CNT=0
ok() { PASS_CNT=$((PASS_CNT + 1)); }
bad() {
  echo "FAIL: $1" >&2
  FAIL_CNT=$((FAIL_CNT + 1))
}
assert_eq() { # assert_eq <desc> <got> <want>
  if [ "$2" = "$3" ]; then ok; else bad "$1: got '$2', want '$3'"; fi
}
assert_contains() { # assert_contains <desc> <haystack> <needle>
  case "$2" in
  *"$3"*) ok ;;
  *) bad "$1: '$3' not found in: $2" ;;
  esac
}

WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

# ── Leg A: unit_enabled harness ───────────────────────────────────────────
# Fixture root: /etc/systemd/system as a symlink to the static tree — the
# live shape the trailing-slash comment documents. The stub find remaps the
# hardcoded probe root onto the fixture and execs the REAL find, so the
# symlink-following behavior under test is the real binary's.
FIX="$WORK/etcroot"
mkdir -p "$FIX/etc/systemd" "$FIX/etc/static/systemd/system" "$FIX/bin"
ln -s "$FIX/etc/static/systemd/system" "$FIX/etc/systemd/system"
SYSTEM_DIR="$FIX/etc/static/systemd/system"
mkdir -p \
  "$SYSTEM_DIR/multi-user.target.wants" \
  "$SYSTEM_DIR/timers.target.wants" \
  "$SYSTEM_DIR/late-applications.target.wants" \
  "$SYSTEM_DIR/paperless-scheduler.service.wants"
ln -s /dev/null "$SYSTEM_DIR/multi-user.target.wants/papdashboard.service"
ln -s /dev/null "$SYSTEM_DIR/timers.target.wants/gc.timer"
ln -s /dev/null "$SYSTEM_DIR/late-applications.target.wants/tq-agent-pool.service"
ln -s /dev/null "$SYSTEM_DIR/paperless-scheduler.service.wants/paperless-web.service"
: >"$SYSTEM_DIR/dead.service" # present but NOT enabled (the NixOS always-writes-unit-files class)

REAL_FIND="$(command -v find)"
cat >"$FIX/bin/find" <<EOF
#!$(command -v bash)
if [ "\$1" = "/etc/systemd/system/" ]; then
  shift
  exec "$REAL_FIND" "$FIX/etc/systemd/system/" "\$@"
fi
exec "$REAL_FIND" "\$@"
EOF
chmod +x "$FIX/bin/find"

run_ue() { # run_ue <unit> — unit_enabled with the fixture find on PATH
  PATH="$FIX/bin:$PATH" unit_enabled "$1"
}
ue() { # ue <desc> <unit> <want:0|1>
  if run_ue "$2"; then got=0; else got=1; fi
  assert_eq "$1" "$got" "$3"
}
ue "multi-user wants symlink enables" papdashboard.service 0
ue "same-name timer alias enables" gc.service 0
ue "other-unit wants carve-out enables (paperless-web)" paperless-web.service 0
ue "late-applications wants enables" tq-agent-pool.service 0
ue "present-but-unenabled unit does NOT enable" dead.service 1
ue "absent unit does NOT enable" never-defined.service 1

# ── Leg B: ingest probe status matrix ─────────────────────────────────────
if ! command -v python3 >/dev/null 2>&1; then
  bad "python3 required for the fixture ingest server"
elif ! command -v curl >/dev/null 2>&1; then
  bad "curl required for the ingest probe legs"
else
  start_ingest_fixture() { # start_ingest_fixture <portfile> <status|reset>
    rm -f "$1"
    python3 - "$1" "$2" "$WORK/last_request" "$WORK/last_body" <<'PY' &
import http.server, os, sys

portfile, status, reqfile, bodyfile = sys.argv[1], sys.argv[2], sys.argv[3], sys.argv[4]

import socket, struct

class H(http.server.BaseHTTPRequestHandler):
    def do_POST(self):
        length = int(self.headers.get("Content-Length", "0"))
        body = self.rfile.read(length)
        with open(reqfile, "w") as f:
            f.write("%s %s\n" % (self.command, self.path))
            for k, v in self.headers.items():
                f.write("%s: %s\n" % (k, v))
        with open(bodyfile, "wb") as f:
            f.write(body)
        if status == "reset":
            # Force an RST close (linger 0): curl sees a mid-response reset
            # and reports 000 — the deterministic transport-fail shape. A
            # bare wfile.close() here crashes the handler's flush instead.
            self.connection.setsockopt(socket.SOL_SOCKET, socket.SO_LINGER, struct.pack("ii", 1, 0))
            self.close_connection = True
            return
        self.send_response(int(status))
        self.send_header("Content-Length", "2")
        self.end_headers()
        self.wfile.write(b"OK")

    def log_message(self, *a):
        pass

srv = http.server.HTTPServer(("127.0.0.1", 0), H)
with open(portfile, "w") as f:
    f.write(str(srv.server_port))
srv.handle_request()
PY
  }

  wait_portfile() { # wait_portfile <portfile>
    for _ in 1 2 3 4 5 6 7 8 9 10; do
      [ -s "$1" ] && return 0
      sleep 0.2
    done
    return 1
  }

  verdict_pass_msgs=()
  verdict_fail_msgs=()
  vpass() { verdict_pass_msgs+=("$1"); }
  vfail() { verdict_fail_msgs+=("$1"); }

  matrix_leg() { # matrix_leg <status|reset> <want:PASS|FAIL> <needle-in-msg>
    local status="$1" want="$2" needle="$3" portfile msg
    portfile="$WORK/port.$status"
    start_ingest_fixture "$portfile" "$status"
    if ! wait_portfile "$portfile"; then
      bad "matrix $status: fixture server never reported its port"
      return
    fi
    local port
    port="$(cat "$portfile")"
    verdict_pass_msgs=()
    verdict_fail_msgs=()
    local code
    code="$(pap_ingest_post "http://127.0.0.1:$port/api/ingest" "fixture-key" triggered)"
    pap_ingest_verdict "$code" vpass vfail
    if [ "$want" = PASS ]; then
      assert_eq "matrix $status verdict kind" "${#verdict_pass_msgs[@]}" 1
      assert_eq "matrix $status fail msgs empty" "${#verdict_fail_msgs[@]}" 0
      msg="${verdict_pass_msgs[0]:-}"
    else
      assert_eq "matrix $status verdict kind" "${#verdict_fail_msgs[@]}" 1
      assert_eq "matrix $status pass msgs empty" "${#verdict_pass_msgs[@]}" 0
      msg="${verdict_fail_msgs[0]:-}"
    fi
    assert_contains "matrix $status named diagnosis" "$msg" "$needle"
    wait # reap the fixture server
  }

  matrix_leg 200 PASS "accepted"
  matrix_leg 201 PASS "accepted"
  matrix_leg 204 PASS "accepted"
  matrix_leg 401 FAIL "rotation drift"
  matrix_leg 403 FAIL "rotation drift"
  matrix_leg 405 FAIL "method-token mismatch"
  matrix_leg 400 FAIL "schema drift"
  matrix_leg 422 FAIL "schema drift"
  matrix_leg 500 FAIL "returned 500"
  matrix_leg reset FAIL "returned 000"

  # Wire-shape leg: the 200 leg's recorded request must carry POST, the
  # ingest path, the bearer key, and the alert body keys gatus-config.nix
  # sends (the probe's body was mirrored from there, never live-fired).
  assert_eq "probe method+path" "$(head -1 "$WORK/last_request")" "POST /api/ingest"
  assert_contains "probe carries bearer key" "$(cat "$WORK/last_request")" "Authorization: Bearer fixture-key"
  assert_contains "probe body: aggregateId" "$(cat "$WORK/last_body")" '"aggregateId":"postdeploy-smoke"'
  assert_contains "probe body: event type" "$(cat "$WORK/last_body")" '"type":"alert.triggered"'
  assert_contains "probe body: metadata" "$(cat "$WORK/last_body")" '"metadata":{"correlationId":"postdeploy"'
  assert_contains "probe body: content type header" "$(cat "$WORK/last_request")" "Content-Type: application/json"

  # Key-discovery legs (PAP_INGEST_ENV_FILES seam): first matching key name
  # wins, the second file is consulted only when the first yields nothing,
  # and an env with neither key name resolves empty.
  printf 'PAP_API_KEY=alpha\nOTHER=1\n' >"$WORK/env-a"
  printf 'PAPDASHBOARD_INGEST_KEY=beta\n' >"$WORK/env-b"
  printf 'OTHER=1\n' >"$WORK/env-c"
  PAP_INGEST_ENV_FILES="$WORK/env-a" pap_ingest_resolve_key
  assert_eq "resolve prefers PAP_API_KEY" "${pap_ingest_key:-}" "alpha"
  PAP_INGEST_ENV_FILES="$WORK/env-c $WORK/env-b" pap_ingest_resolve_key
  assert_eq "resolve falls through empty-name file" "${pap_ingest_key:-}" "beta"
  PAP_INGEST_ENV_FILES="$WORK/env-c" pap_ingest_resolve_key
  assert_eq "resolve empty on no key name" "${pap_ingest_key:-}" ""
  PAP_INGEST_ENV_FILES="$WORK/env-missing $WORK/env-a" pap_ingest_resolve_key
  assert_eq "resolve skips unreadable files" "${pap_ingest_key:-}" "alpha"
fi

# ── Leg D: media-atlas auth gate probe matrix ──────────────────────────────
if ! command -v python3 >/dev/null 2>&1; then
  bad "python3 required for the fixture media-atlas server"
else
  start_gate_fixture() { # start_gate_fixture <portfile> <page-status> <page-body> <api-status>
    rm -f "$1"
    python3 - "$1" "$2" "$3" "$4" <<'PY' &
import http.server, sys

portfile, page_status, page_body, api_status = sys.argv[1], sys.argv[2], sys.argv[3], sys.argv[4]

class H(http.server.BaseHTTPRequestHandler):
    def do_GET(self):
        if self.path == "/":
            body = page_body.encode()
            self.send_response(int(page_status))
        else:
            body = b""
            self.send_response(int(api_status))
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def log_message(self, *a):
        pass

srv = http.server.HTTPServer(("127.0.0.1", 0), H)
with open(portfile, "w") as f:
    f.write(str(srv.server_port))
srv.handle_request()
srv.handle_request()
PY
  }

  gate_leg() { # gate_leg <desc> <page-status> <page-body> <api-status> <want-rc> <needle>
    local desc="$1" page_status="$2" page_body="$3" api_status="$4" want_rc="$5" needle="$6"
    local portfile="$WORK/gate-port" port rc
    start_gate_fixture "$portfile" "$page_status" "$page_body" "$api_status"
    if ! wait_portfile "$portfile"; then
      bad "gate $desc: fixture server never reported its port"
      return
    fi
    port="$(cat "$portfile")"
    media_atlas_auth_gate_probe "http://127.0.0.1:$port" 10
    rc=$?
    assert_eq "gate $desc rc" "$rc" "$want_rc"
    assert_contains "gate $desc verdict prefix" "${media_atlas_auth_gate_verdict:-}" "media-atlas auth gate: "
    assert_contains "gate $desc verdict needle" "${media_atlas_auth_gate_verdict:-}" "$needle"
    assert_eq "gate $desc page status global" "${media_atlas_auth_gate_page_status:-}" "$page_status"
    assert_eq "gate $desc api status global" "${media_atlas_auth_gate_api_status:-}" "$api_status"
    wait # reap the fixture server
  }

  gate_leg "gate closed" 200 "MediaAtlas login" 401 0 "401"
  assert_eq "gate PASS leaves page status 200" "${media_atlas_auth_gate_page_status:-}" "200"
  assert_eq "gate PASS leaves api status 401" "${media_atlas_auth_gate_api_status:-}" "401"
  gate_leg "foreign page body" 200 "OtherApp" 401 1 "lacks the MediaAtlas marker"
  gate_leg "page redirect" 303 "MediaAtlas login" 401 1 "login page returned 303"
  gate_leg "page 500" 500 "MediaAtlas login" 401 1 "login page returned 500"
  gate_leg "api open" 200 "MediaAtlas login" 200 1 "OPEN"
  gate_leg "api 500" 200 "MediaAtlas login" 500 1 "anonymous /api/assets returned 500"

  # Transport leg: a port a python3 one-liner bound and released, so nothing
  # listens there and curl reports 000.
  GATE_DEAD_PORT="$(python3 -c 'import socket; s=socket.socket(); s.bind(("127.0.0.1", 0)); print(s.getsockname()[1]); s.close()')"
  media_atlas_auth_gate_probe "http://127.0.0.1:$GATE_DEAD_PORT" 10
  rc=$?
  assert_eq "gate transport rc" "$rc" 1
  assert_contains "gate transport verdict" "${media_atlas_auth_gate_verdict:-}" "login page returned 000"
  assert_eq "gate transport page status" "${media_atlas_auth_gate_page_status:-}" "000"
fi

# ── Leg E: media-atlas Pocket ID door probe matrix ─────────────────────────
# One python3 process plays both sides: the hub (login page, begin route,
# register route) and the issuer (authorize endpoint). Every request is
# recorded in a hits file, so each leg also pins WHICH requests the probe
# sent: the register POST is never sent behind a door that already failed,
# and Pocket ID is asked only after the hub's redirect carried the
# registered client and callback.
if ! command -v python3 >/dev/null 2>&1; then
  bad "python3 required for the fixture media-atlas servers"
else
  # start_oidc_fixture <portfile> <stopfile> <hitsfile> <page-status> <page-body>
  #   <begin-status> <begin-location-file> <register-status>
  #   <issuer-status> <issuer-location-file> <register-body-file>
  # Both redirect targets are read from their file at request time: they
  # embed the ports the servers only know once they listen.
  start_oidc_fixture() {
    rm -f "$1"
    python3 - "$1" "$2" "$3" "$4" "$5" "$6" "$7" "$8" "$9" "${10}" "${11}" <<'PY' >"$WORK/oidc-fixture.log" 2>&1 &
import http.server, os, sys, threading, time

(portfile, stopfile, hits, page_status, page_body, begin_status, begin_location_file,
 register_status, issuer_status, issuer_location_file, register_body_file) = sys.argv[1:12]
last = [time.time()]


def located(name):
    with open(name) as f:
        return f.read() or None


class Quiet:
    def log_message(self, *a):
        pass

    def note(self):
        last[0] = time.time()
        with open(hits, "a") as f:
            f.write("%s %s\n" % (self.command, self.path))


class Hub(Quiet, http.server.BaseHTTPRequestHandler):
    def reply(self, status, body=b"", location=None):
        self.send_response(int(status))
        if location:
            self.send_header("Location", location)
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        if body:
            self.wfile.write(body)

    def do_GET(self):
        self.note()
        if self.path == "/":
            self.reply(page_status, page_body.encode())
        elif self.path == "/auth/oauth/pocket-id/begin":
            self.reply(begin_status, location=located(begin_location_file))
        else:
            self.reply(404)

    def do_POST(self):
        self.note()
        body = self.rfile.read(int(self.headers.get("Content-Length") or 0))
        with open(register_body_file, "wb") as f:
            f.write(body)
        self.reply(register_status)


class Issuer(Quiet, http.server.BaseHTTPRequestHandler):
    def do_GET(self):
        self.note()
        self.send_response(int(issuer_status))
        location = located(issuer_location_file)
        if location:
            self.send_header("Location", location)
        self.send_header("Content-Length", "0")
        self.end_headers()


hub = http.server.HTTPServer(("127.0.0.1", 0), Hub)
hub.timeout = 0.2
issuer = http.server.HTTPServer(("127.0.0.1", 0), Issuer)
threading.Thread(target=issuer.serve_forever, daemon=True).start()
with open(portfile, "w") as f:
    f.write("%s %s\n" % (hub.server_port, issuer.server_port))
deadline = time.time() + 60
while time.time() < deadline and time.time() - last[0] < 20 and not os.path.exists(stopfile):
    hub.handle_request()
issuer.shutdown()
issuer.server_close()
hub.server_close()
PY
  }

  # Pure-bash helpers of the lib, pinned on their own before the legs use them.
  # run_leg_e: the legs below. Leg F also runs them against mutated copies
  # of the lib. Returns the number of failed assertions.
  run_leg_e() {
    local failed_before=$FAIL_CNT

    assert_eq "query param: last value wins" "$(media_atlas_query_param 'https://a.b/cb?state=s&error=invalid_request&error_description=This+client+requires+PKCE%2C+but+no+code_challenge+was+provided.' error_description)" 'This+client+requires+PKCE%2C+but+no+code_challenge+was+provided.'
    assert_eq "query param: first of two" "$(media_atlas_query_param 'https://a.b/cb?error=one&error=two' error)" 'one'
    assert_eq "query param: absent" "$(media_atlas_query_param 'https://a.b/interaction?interaction=x' error)" ''
    assert_eq "query param: no query string" "$(media_atlas_query_param 'https://a.b/interaction' error)" ''
    assert_eq "unescape: form and percent" "$(media_atlas_url_unescape 'The+redirect_uri+%27https%3A%2F%2Fevil.example%2Fcb%27+is+not+registered.')" "The redirect_uri 'https://evil.example/cb' is not registered."
    assert_eq "unescape: comma and plain text survive" "$(media_atlas_url_unescape 'requires+PKCE%2C+but+no+code_challenge')" 'requires PKCE, but no code_challenge'
    assert_eq "unescape: literal percent stays" "$(media_atlas_url_unescape '100%25+sure%')" '100% sure%'

    # oidc_encoded <url>: a callback the way Go's url.Values.Encode() writes it.
    oidc_encoded() {
      local r="${1//:/%3A}"
      printf '%s' "${r//\//%2F}"
    }

    # oidc_begin_location <mode> <hub-base> <issuer-base>: the begin route's
    # redirect for one leg. `ok` is Pocket ID's authorization request with the
    # registered client, callback and PKCE; every other mode breaks one thing
    # (none = no Location header at all).
    oidc_begin_location() {
      local mode="$1" hub="$2" issuer="$3" query red
      red="$(oidc_encoded "$hub/auth/oauth/pocket-id/callback")"
      query="client_id=media-atlas&redirect_uri=$red&response_type=code&scope=openid%20profile%20email&state=0123456789abcdef0123456789abcdef&code_challenge=E9Melhoa2OwvFrEMTJguCHaoeK1t8URWbuGJSstw-cM&code_challenge_method=S256"
      case "$mode" in
      ok)
        printf '%s/authorize?%s' "$issuer" "$query"
        ;;
      wrong-host)
        printf '%s/authorize?%s' "${issuer/127.0.0.1/localhost}" "$query"
        ;;
      wrong-client)
        printf '%s/authorize?%s' "$issuer" "${query/client_id=media-atlas/client_id=another-app}"
        ;;
      drifted-redirect)
        printf '%s/authorize?%s' "$issuer" "${query/redirect_uri=$red/redirect_uri=$(oidc_encoded "$hub/auth/oauth/pocket-id/other")}"
        ;;
      no-pkce)
        printf '%s/authorize?%s' "$issuer" "${query/&code_challenge=*/}"
        ;;
      none) ;;
      esac
    }

    # oidc_issuer_location <mode> <issuer-base> <hub-base>: what the fixture
    # issuer answers to the replayed authorization request (none = no
    # Location header). The two error shapes are Pocket ID's live wording
    # (probed 2026-12-07).
    oidc_issuer_location() {
      local mode="$1" issuer="$2" hub="$3"
      case "$mode" in
      interaction)
        printf '%s/interaction?interaction=11111111-2222-3333-4444-555555555555' "$issuer"
        ;;
      unknown-client)
        printf '%s/interaction/error?error=The+requested+OAuth+2.0+Client+does+not+exist.' "$issuer"
        ;;
      unregistered-callback)
        printf '%s/interaction/error?error=The+redirect_uri+%%27%s%%27+is+not+registered+for+this+client.' "$issuer" "$(oidc_encoded "$hub/auth/oauth/pocket-id/callback")"
        ;;
      oauth-error)
        printf '%s/auth/oauth/pocket-id/callback?error=invalid_request&error_description=This+client+requires+PKCE%%2C+but+no+code_challenge+was+provided.&state=0123456789abcdef0123456789abcdef' "$hub"
        ;;
      none | down) ;;
      esac
    }

    # oidc_leg <desc> <want-rc> <verdict-needle> <button:yes|no|n/a> <begin-status>
    #   <begin-mode> <issuer-status> <issuer-mode> <register-status>
    #   <issuer-requests-wanted> <register-requests-wanted> [<page-status=200>]
    # (n/a = the login page is not a 200, so the button is never evaluated)
    oidc_leg() {
      local desc="$1" want_rc="$2" needle="$3" button="$4" begin_status="$5" begin_mode="$6"
      local issuer_status="$7" issuer_mode="$8" register_status="$9" want_issuer="${10}" want_register="${11}"
      local page_status="${12:-200}"
      local portfile="$WORK/oidc-ports" stopfile="$WORK/oidc-stop" hits="$WORK/oidc-hits"
      local begin_file="$WORK/oidc-begin" issuer_file="$WORK/oidc-issuer" page_body pid rc
      local hport iport hub issuer
      case "$button" in
      yes) page_body='<a href="/auth/oauth/pocket-id/begin">Sign in</a>' ;;
      *) page_body='MediaAtlas login' ;;
      esac
      rm -f "$stopfile"
      : >"$begin_file"
      : >"$issuer_file"
      start_oidc_fixture "$portfile" "$stopfile" "$hits" "$page_status" "$page_body" "$begin_status" "$begin_file" "$register_status" "$issuer_status" "$issuer_file" "$WORK/oidc-register-body"
      pid=$!
      if ! wait_portfile "$portfile"; then
        : >"$stopfile"
        bad "oidc $desc: fixture servers never reported their ports"
        return
      fi
      read -r hport iport <"$portfile"
      hub="http://127.0.0.1:$hport"
      issuer="http://127.0.0.1:$iport"
      if [ "$issuer_mode" = down ]; then
        # A port python3 bound and released, so nothing listens there: the
        # issuer is unreachable (curl reports 000).
        issuer="http://127.0.0.1:$(python3 -c 'import socket; s=socket.socket(); s.bind(("127.0.0.1", 0)); print(s.getsockname()[1]); s.close()')"
      fi
      printf '%s' "$(oidc_begin_location "$begin_mode" "$hub" "$issuer")" >"$begin_file"
      printf '%s' "$(oidc_issuer_location "$issuer_mode" "http://127.0.0.1:$iport" "$hub")" >"$issuer_file"
      : >"$hits"
      rc=0
      media_atlas_oidc_probe "$hub" 10 "$issuer" media-atlas pocket-id || rc=$?
      : >"$stopfile"
      wait "$pid"
      assert_eq "oidc $desc rc" "$rc" "$want_rc"
      assert_contains "oidc $desc verdict prefix" "${media_atlas_oidc_verdict:-}" "media-atlas Pocket ID door: "
      assert_contains "oidc $desc verdict needle" "${media_atlas_oidc_verdict:-}" "$needle"
      if [ "$button" != n/a ]; then
        assert_eq "oidc $desc button global" "${media_atlas_oidc_page_has_button:-}" "$button"
      fi
      assert_eq "oidc $desc issuer requests" "$(grep -c '^GET /authorize' "$hits")" "$want_issuer"
      assert_eq "oidc $desc register requests" "$(grep -c '^POST /auth/register' "$hits")" "$want_register"
    }

    oidc_leg "door open" 0 "Pocket ID accepts the authorization request" yes 302 ok 302 interaction 404 1 1
    assert_eq "oidc door open issuer status global" "${media_atlas_oidc_issuer_status:-}" 302
    assert_eq "oidc door open register status global" "${media_atlas_oidc_register_status:-}" 404
    assert_contains "oidc door open begin location global" "${media_atlas_oidc_begin_location:-}" '/authorize?client_id=media-atlas&redirect_uri=http%3A%2F%2F127.0.0.1%3A'
    assert_contains "oidc door open issuer location global" "${media_atlas_oidc_issuer_location:-}" '/interaction?interaction='
    # The register POST must stay unable to create an account on a hub with
    # open registration (there it would take the single account slot): its
    # body is not valid JSON, so that hub's handler rejects it before any
    # service call.
    assert_eq "register probe body is the invalid-JSON sentinel" "$(cat "$WORK/oidc-register-body" 2>/dev/null)" '{'
    if python3 -c 'import json, sys; json.load(open(sys.argv[1]))' "$WORK/oidc-register-body" 2>/dev/null; then
      bad "register probe body parses as JSON: an open hub could register the sender"
    else
      ok
    fi
    oidc_leg "issuer renders its sign-in page directly (200)" 0 "registration closed" yes 302 ok 200 none 404 1 1
    oidc_leg "passkey-only page: no button" 1 "links no Pocket ID sign-in" no 302 ok 302 interaction 404 0 0
    oidc_leg "page 500" 1 "login page returned 500" n/a 500 none 302 none 404 0 0 500
    oidc_leg "dead button (begin 500)" 1 "sign-in door is BROKEN" yes 500 none 302 interaction 404 0 0
    oidc_leg "begin 302 without Location" 1 "answered 302 without a Location header" yes 302 none 302 interaction 404 0 0
    oidc_leg "begin to another host" 1 "instead of the issuer's authorize endpoint" yes 302 wrong-host 302 interaction 404 0 0
    oidc_leg "wrong client id" 1 "carries no client_id=media-atlas" yes 302 wrong-client 302 interaction 404 0 0
    oidc_leg "drifted callback" 1 "registered callback drifted" yes 302 drifted-redirect 302 interaction 404 0 0
    oidc_leg "no PKCE" 1 "carries no PKCE S256 challenge" yes 302 no-pkce 302 interaction 404 0 0
    oidc_leg "Pocket ID: unknown client" 1 "rejects the authorization request: The requested OAuth 2.0 Client does not exist." yes 302 ok 302 unknown-client 404 1 0
    oidc_leg "Pocket ID: callback not registered" 1 "rejects the authorization request: The redirect_uri 'http://127.0.0.1:" yes 302 ok 302 unregistered-callback 404 1 0
    assert_contains "oidc callback-not-registered decodes the callback" "${media_atlas_oidc_verdict:-}" "/auth/oauth/pocket-id/callback' is not registered for this client."
    oidc_leg "Pocket ID: OAuth error redirect" 1 "rejects the authorization request (invalid_request): This client requires PKCE, but no code_challenge was provided." yes 302 ok 303 oauth-error 404 1 0
    oidc_leg "Pocket ID unreachable" 1 "Pocket ID answered 000 to the authorization request" yes 302 ok 000 down 404 0 0
    oidc_leg "Pocket ID answers 500" 1 "Pocket ID answered 500 to the authorization request" yes 302 ok 500 none 404 1 0
    oidc_leg "registration open (400)" 1 "POST /auth/register answered 400" yes 302 ok 302 interaction 400 1 1
    oidc_leg "registration answers 201" 1 "POST /auth/register answered 201" yes 302 ok 302 interaction 201 1 1
    return $((FAIL_CNT - failed_before))
  }
  run_leg_e
fi

# ── Leg F: Leg E must be able to fail (persisted mutation legs) ────────────
# Each mutation breaks a COPY of the lib the way a regression would and runs
# Leg E against that copy: it must fail, naming the assertion that pins the
# property. A mutation whose copy stays green means the matrix above pins
# nothing (the vendor-freshness fixture rule of 2026-11-27). The last one
# changes a comment only and must stay green.
if declare -F run_leg_e >/dev/null && command -v sed >/dev/null 2>&1; then
  mut_issuer_verdict_skipped() {
    sed -i '/^  raw_error="\$(media_atlas_query_param "\$issuer_location" error)"$/,/^  esac$/d' "$1"
  }
  mut_register_body_valid_json() {
    sed -i "s|--data '{'|--data '{\"email\":\"probe@example.invalid\"}'|" "$1"
  }
  mut_pkce_check_dropped() {
    sed -i '/media_atlas_oidc_has_param "\$location" "code_challenge_method=S256"; then/,/^  fi$/d' "$1"
  }
  # The register POST sent first, before the door is proven.
  mut_register_first() {
    local line
    # The curl line, not the globals reset above it (which starts the same).
    line="$(grep -m1 '^  media_atlas_oidc_register_status="$(curl ' "$1")"
    sed -i "/^  media_atlas_oidc_verdict=\"media-atlas Pocket ID door: probe did not run\"$/a\\
$line" "$1"
  }
  mut_comment_control() {
    sed -i 's|^# media_atlas_oidc_probe, the Pocket ID door: a post-deploy battery leg\.$|# mutation control|' "$1"
  }

  # mut_leg <desc> <want:fail|pass> <FAIL-marker> <mutator-function>
  mut_leg() {
    local desc="$1" want="$2" marker="$3" out rc=0
    mkdir -p "$WORK/mut/lib"
    if ! cp -f "$here/lib/media-atlas-auth-gate-probe.sh" "$WORK/mut/lib/media-atlas-auth-gate-probe.sh"; then
      bad "mutation $desc: could not refresh the copy of the lib"
      return
    fi
    chmod u+w "$WORK/mut/lib/media-atlas-auth-gate-probe.sh"
    "$4" "$WORK/mut/lib/media-atlas-auth-gate-probe.sh"
    if cmp -s "$here/lib/media-atlas-auth-gate-probe.sh" "$WORK/mut/lib/media-atlas-auth-gate-probe.sh"; then
      bad "mutation $desc: a NO-OP (the copy equals the lib, so the mutation no longer matches)"
      return
    fi
    out="$(
      # shellcheck source=/dev/null
      source "$WORK/mut/lib/media-atlas-auth-gate-probe.sh"
      run_leg_e 2>&1
    )" || rc=$?
    if [ "$want" = pass ]; then
      if [ "$rc" -eq 0 ]; then
        ok
      else
        bad "mutation control ($desc) turned Leg E red: $(grep -m2 '^FAIL' <<<"$out")"
      fi
    elif [ "$rc" -eq 0 ]; then
      bad "mutation $desc: Leg E stayed green against a broken lib"
    elif ! grep -qF "$marker" <<<"$out"; then
      bad "mutation $desc: Leg E failed, but not on '$marker': $(grep -m2 -E '^FAIL|error' <<<"$out")"
    else
      ok
    fi
  }

  mut_leg "issuer verdict skipped" fail 'FAIL: oidc Pocket ID: unknown client rc' mut_issuer_verdict_skipped
  mut_leg "register body is valid JSON" fail 'FAIL: register probe body is the invalid-JSON sentinel' mut_register_body_valid_json
  mut_leg "PKCE check dropped" fail 'FAIL: oidc no PKCE rc' mut_pkce_check_dropped
  mut_leg "register POST sent before the door is proven" fail 'FAIL: oidc dead button (begin 500) register requests' mut_register_first
  mut_leg "comment control" pass '' mut_comment_control
fi

# ── Leg C: wiring pins against the deployed-artifact copy ─────────────────
PC="$here/post-deploy-check.sh"
if [ ! -r "$PC" ]; then
  # Direct-run outside the selftest staging: resolve the repo copy.
  PC="$here/../post-deploy-check.sh"
fi
assert_contains "post-deploy-check sources unit-enabled-probe" "$(cat "$PC")" 'lib/unit-enabled-probe.sh'
assert_contains "post-deploy-check sources pap-ingest-probe" "$(cat "$PC")" 'lib/pap-ingest-probe.sh'
assert_contains "post-deploy-check sources media-atlas-auth-gate-probe" "$(cat "$PC")" 'lib/media-atlas-auth-gate-probe.sh'
assert_contains "post-deploy-check probes the chat stats snapshot" "$(cat "$PC")" '/api/chat/stats'
assert_contains "post-deploy-check treats chat 404 as a skip, not a failure" "$(cat "$PC")" 'chat not mounted (needs chat.enabled + llm.api_key)'
if grep -q '^unit_enabled() {' "$PC"; then bad "post-deploy-check re-inlined unit_enabled (orphans leg A from the deployed file)"; else ok; fi
if grep -q '^pap_ingest_post() {' "$PC"; then bad "post-deploy-check re-inlined pap_ingest_post (orphans leg B from the deployed file)"; else ok; fi
if grep -q '^media_atlas_auth_gate_probe() {' "$PC"; then bad "post-deploy-check re-inlined media_atlas_auth_gate_probe (orphans leg D from the deployed file)"; else ok; fi
assert_contains "post-deploy-check calls the Pocket ID door probe" "$(cat "$PC")" 'media_atlas_oidc_probe "https://map.$DOMAIN" "$VHOST_PROBE_TIMEOUT" "https://auth.$DOMAIN" "media-atlas" "pocket-id"'
if grep -q '^media_atlas_oidc_probe() {' "$PC"; then bad "post-deploy-check re-inlined media_atlas_oidc_probe (orphans leg E from the deployed file)"; else ok; fi

oidc_call_site="$(sed -n '/^ *media_atlas_oidc_rc=/,/^ *report_fail "\$media_atlas_oidc_verdict"$/p' "$PC")"$'\n'"fi"
oidc_call_grade() { # <probe-exit-code>: the report line the call site prints
  local probe_rc="$1"
  (
    export DOMAIN="home.lan"
    export VHOST_PROBE_TIMEOUT=1
    media_atlas_oidc_probe() {
      media_atlas_oidc_verdict="stub verdict"
      return "$probe_rc"
    }
    report_pass() { printf 'PASS %s\n' "$1"; }
    report_fail() { printf 'FAIL %s\n' "$1"; }
    eval "$oidc_call_site"
  )
}
assert_eq "door call site: a healthy probe prints PASS (the 2026-12-07 22:28 deploy printed the healthy verdict behind FAIL)" "$(oidc_call_grade 0)" "PASS stub verdict"
assert_eq "door call site: a failing probe prints FAIL" "$(oidc_call_grade 1)" "FAIL stub verdict"

# ── Leg G: the polkit agent block rules from the shared verdict ─────────────
# The block looked for an owner of the session-bus name
# org.freedesktop.PolicyKit1.AuthenticationAgent, which no libpolkit-agent
# agent ever owns (19 FAIL, 3 SKIP, 0 PASS in the retained deploy logs through
# a registered agent), and until 2026-12-07 it died on that probe under
# pipefail. It now calls polkit_agent_state (scripts/lib/polkit-agent.sh), the
# one verdict the collector and deploy.sh's heal share. The real block,
# extracted verbatim, must print PASS for a registered agent, FAIL for a
# session whose agent unit is down, SKIP without a graphical session, WARN
# when nothing is declared or the user manager cannot be asked, and return 0
# in every case. The socket gate keeps its real /run/user path: where no
# session bus exists (this selftest's sandbox) the block legitimately reports
# skip, so the other verdicts pin on hosts that have one.
pk_scratch="$WORK/polkit-agent-block.sh"
pk_block="$(sed -n '/^_polkit_uid=\$(id -u)$/,/^fi  # polkit agent probe$/p' "$PC")"
if grep -q 'polkit_agent_state "/run/user/' <<<"$pk_block" && ! grep -q 'GetNameOwner' <<<"$pk_block"; then
  ok
else
  bad "polkit agent block extraction drifted (the shared verdict is gone, or the bus-name probe is back)"
fi
assert_contains "post-deploy-check sources polkit-agent" "$(cat "$PC")" 'lib/polkit-agent.sh'
pk_has_bus=no
if [ -S "/run/user/$(id -u)/bus" ]; then pk_has_bus=yes; fi
pk_lib="$(dirname "$PC")/lib/polkit-agent.sh"
pk_contract="$WORK/polkit-contract"
mkdir -p "$pk_contract"
printf 'polkit-gnome.service\n' >"$pk_contract/declared"

{
  printf '#!%s\n' "$(command -v bash)"
  cat <<'STUB'
set -euo pipefail
report_pass() { printf 'PASS %s\n' "$1"; }
report_fail() { printf 'FAIL %s\n' "$1"; }
report_warn() { printf 'WARN %s\n' "$1"; }
report_skip() { printf 'SKIP %s\n' "$1"; }
systemctl() {
  case "$*" in
    *" is-active graphical-session.target")
      case "$PK_SESSION" in
        active) echo active; return 0 ;;
        inactive) echo inactive; return 3 ;;
        *) echo "Failed to connect to user scope bus via local transport: No such file or directory" >&2; return 1 ;;
      esac
      ;;
    "--user is-active polkit-gnome.service")
      case "$PK_UNIT" in
        active) echo active; return 0 ;;
        *) echo inactive; return 3 ;;
      esac
      ;;
    *) echo "unexpected systemctl call: $*" >&2; return 99 ;;
  esac
}
STUB
  printf '# shellcheck source=/dev/null disable=SC1091\n'
  printf 'source "%s/polkit-agent.sh"\n' "$(dirname "$pk_lib")"
  printf '%s\n' "$pk_block"
} >"$pk_scratch"
chmod +x "$pk_scratch"

pk_run() { # pk_run <session> <unit> <contract or absent>
  if [ "$3" = absent ]; then
    PK_SESSION="$1" PK_UNIT="$2" POLKIT_AGENT_CONTRACT="$pk_contract/absent" "$pk_scratch" 2>/dev/null
  else
    PK_SESSION="$1" PK_UNIT="$2" POLKIT_AGENT_CONTRACT="$3" "$pk_scratch" 2>/dev/null
  fi
}

pk_rc=0
pk_out="$(pk_run active active "$pk_contract/declared")" || pk_rc=$?
if [ "$pk_has_bus" = yes ]; then
  assert_eq "polkit agent: a registered agent keeps the block alive" "$pk_rc" 0
  assert_contains "polkit agent: registered verdict reported" "$pk_out" 'PASS Desktop - polkit agent registered (polkit-gnome.service active)'
else
  assert_eq "polkit agent: no session bus reports skip, exit 0" "$pk_rc" 0
  assert_contains "polkit agent: no-session-bus skip line" "$pk_out" 'SKIP Desktop - polkit agent probe (no user session bus'
fi

pk_rc=0
pk_out="$(pk_run active down "$pk_contract/declared")" || pk_rc=$?
if [ "$pk_has_bus" = yes ]; then
  assert_eq "polkit agent: a down agent unit keeps the block alive" "$pk_rc" 0
  assert_contains "polkit agent: down verdict names the unit and the exit" "$pk_out" 'FAIL Desktop - graphical session ACTIVE but the polkit agent is not running (polkit-gnome.service inactive (rc 3))'
fi

pk_rc=0
pk_out="$(pk_run inactive active "$pk_contract/declared")" || pk_rc=$?
if [ "$pk_has_bus" = yes ]; then
  assert_eq "polkit agent: no graphical session exits 0" "$pk_rc" 0
  assert_contains "polkit agent: no graphical session reports skip" "$pk_out" 'SKIP Desktop - polkit agent probe (no graphical session'
fi

pk_rc=0
pk_out="$(pk_run active active absent)" || pk_rc=$?
if [ "$pk_has_bus" = yes ]; then
  assert_eq "polkit agent: an undeclared agent exits 0" "$pk_rc" 0
  assert_contains "polkit agent: undeclared agent is a warning, never a pass" "$pk_out" 'WARN Desktop - no polkit agent declared'
fi

pk_rc=0
pk_out="$(pk_run dead active "$pk_contract/declared")" || pk_rc=$?
if [ "$pk_has_bus" = yes ]; then
  assert_eq "polkit agent: an unreachable user manager exits 0" "$pk_rc" 0
  assert_contains "polkit agent: an unreachable user manager is a warning, never a pass" "$pk_out" 'WARN Desktop - polkit agent probe unreadable'
fi

echo "post-deploy probe fixtures: $PASS_CNT passed, $FAIL_CNT failed"
if [ "$FAIL_CNT" -gt 0 ]; then exit 1; fi
exit 0
