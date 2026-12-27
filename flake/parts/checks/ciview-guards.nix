# Eval guards for CI View (services.ciview, 2026-12-26).
#
# WHY: the token unit lives in forgejo.nix and its consumer in ciview.nix,
# the configuration is rendered at every start from what the forge answers,
# and no eval sees a renamed option, a unit that stopped ordering itself
# after the token unit, or a broken rendering script. Both checks read the
# HOST config (the paperless-facts-guards pattern).
#
#   ciview-units: the viewer runs as its own user on the registry port over
#     loopback, reaches loopback and the host's LAN address and nothing
#     else, orders itself after the token unit, and its registry entry
#     carries the protected vHost, the tile and both checks.
#
#   ciview-config-script: the script that renders the configuration at every
#     start, run against a stand-in of the forge: it lists the organizations
#     of the owner page by page with the token from its file (never on a
#     command line), writes the owner and every organization, and refuses to
#     start without a token or against a forge that refuses it. The real
#     binary then starts on what it wrote.
{ inputs, ... }:
{
  perSystem =
    {
      pkgs,
      lib,
      system,
      ...
    }:
    lib.mkIf (system == "x86_64-linux") {
      checks.ciview-units =
        let
          host = inputs.self.nixosConfigurations.evo-x2.config;
          cfg = host.services.ciview;
          svc = host.systemd.services;
          unit = svc.ciview;
          api = unit.serviceConfig;
          apiEnv = unit.environment;
          tokenUnit = svc.forgejo-ciview-token;
          token = tokenUnit.serviceConfig;
          deliver = lib.head token.ExecStartPost;
          entry = host.services.integration.ciview;
          checkNames = map (check: check.name) entry.checks;
          localSubdomains = (import ../../../platforms/common/dns-local.nix).localSubdomains;
          lanIP = host.networking.local.lanIP;
          domain = host.networking.domain;
          configFile = "/run/ciview/ciview.toml";

          pin =
            cond: msg:
            lib.optionalString (!cond) ''
              echo 'FAIL: ${msg}' >&2
              exit 1
            '';
          pins =
            pin cfg.enable "CI View is disabled on evo-x2: the Actions overview is no longer served"
            + pin (
              api.User == "ciview" && api.Group == "ciview"
            ) "the viewer must run as its own service user (the user the token is delivered to)"
            +
              pin (apiEnv.SERVER_HOST or null == "127.0.0.1" && apiEnv.SERVER_PORT or null == toString cfg.port)
                "the viewer no longer binds 127.0.0.1 on its registry port: it is either not loopback-only or off the port the vHost proxies to"
            + pin (
              apiEnv.CIVIEW_CONFIG or null == configFile
            ) "the viewer no longer reads the configuration its ExecStartPre renders"
            + pin (
              apiEnv.CIVIEW_MCP_ALLOWED_HOSTS or null == null
            ) "MCP must stay on localhost: an allowed host would let the LAN vHost answer model queries"
            + pin (
              api.WorkingDirectory == "${cfg.package}/opt/ciview"
            ) "the viewer no longer starts in its package directory (its views resolve from there)"
            + pin (
              api.ExecStart == "${cfg.package}/opt/ciview/ciview"
            ) "the viewer no longer starts the binary of its package"
            + pin (
              lib.length api.ExecStartPre == 1
            ) "the viewer must render its configuration in exactly one ExecStartPre"
            +
              pin (unit.wantedBy == [ "late-applications.target" ])
                "the viewer must be wanted by late-applications.target: it orders itself after Forgejo, and on multi-user.target it drags Forgejo's readiness wait into the boot transaction"
            + pin (
              api.IPAddressDeny == "any"
            ) "the viewer lost IPAddressDeny=any: its address filter admits everything"
            +
              pin (api.IPAddressAllow == [ "localhost" ] ++ lib.optional (lanIP != null) lanIP)
                "the viewer must reach loopback and the host's LAN address (the forge's canonical name) and nothing else"
            + pin (
              api.ProtectSystem == "strict"
            ) "the viewer keeps nothing on disk: its filesystem must stay read-only (ProtectSystem=strict)"
            +
              pin
                (
                  lib.elem "forgejo-ciview-token.service" unit.after
                  && lib.elem "forgejo-ciview-token.service" unit.wants
                )
                "the viewer no longer orders itself after the token unit: a start before the token is delivered fails"
            + pin (
              token.Type == "oneshot" && token.RemainAfterExit == true && token.User == "forgejo"
            ) "the token unit must be a oneshot that stays active and runs as the forgejo user"
            +
              pin (lib.hasPrefix "+" deliver && lib.hasInfix "forgejo-ciview-token-deliver" deliver)
                "the token unit must deliver the token in a full-privilege ExecStartPost (the install changes the owner)"
            + pin (lib.elem "forgejo.service" tokenUnit.wantedBy) "the token unit must be wanted by forgejo.service: otherwise it runs at no boot"
            + pin (
              host.users.users.ciview.isSystemUser or false && host.users.users.ciview.group == "ciview"
            ) "the service user of the viewer is missing or not in its group"
            + pin (entry.subdomain == "ciview") "the registry entry lost its subdomain: no vHost, no DNS name"
            +
              pin (cfg.runnerScopes == [ "global:" ])
                "the runner scopes changed: the /runners page watches the instance's own runners (the two self-hosted runners of the fleet register there), and the rendered configuration and the minted token's admin scope move with this list"
            +
              pin (entry.vHost.layer == "protected")
                "the vHost must stay protected (the viewer has no sign-in of its own and shows every private repository)"
            + pin (
              entry.homepage != null && entry.homepage.icon != null
            ) "the registry entry lost its dashboard tile or its icon"
            + pin (
              checkNames == [
                "CI View"
                "CI View vHost"
              ]
            ) "the registry entry must carry exactly the loopback check and the vHost check"
            + pin (
              host.services.catalog.ciview.port == cfg.port
            ) "the catalog entry and the service disagree on the port"
            + pin (lib.elem "ciview" localSubdomains) "ciview is missing from the local subdomains: dnsblockd cannot resolve the vHost"
            +
              pin (lib.elem "ciview.${domain}" (host.networking.hosts.${lanIP} or [ ]))
                "the vHost name is no longer pinned to the LAN address: the vHost check fails whenever the resolver restarts";
        in
        pkgs.runCommand "ciview-units" { } ''
          ${pins}
          touch $out
        '';

      checks.ciview-config-script =
        let
          host = inputs.self.nixosConfigurations.evo-x2.config;
          cfg = host.services.ciview;
          script = lib.head host.systemd.services.ciview.serviceConfig.ExecStartPre;
          # The mint script runs through the unit script NixOS renders for
          # the token unit; its wrapper names the script by its store path.
          mintWrapper = host.systemd.services.forgejo-ciview-token.serviceConfig.ExecStart;
        in
        pkgs.runCommand "ciview-config-script"
          {
            nativeBuildInputs = [
              pkgs.curl
              pkgs.iproute2
              pkgs.jq
              pkgs.python3
              pkgs.strace
            ];
            # The sandbox points SSL_CERT_FILE at a file that does not exist;
            # the binary builds its HTTP client with a verifier whatever the
            # scheme of the forge, and refuses to start without a bundle.
            SSL_CERT_FILE = "${pkgs.cacert}/etc/ssl/certs/ca-bundle.crt";
          }
          ''
            set -euo pipefail
            fail() { echo "FAIL: $*" >&2; exit 1; }
            work=$(mktemp -d)
            token="$work/token"
            printf '%s' '0123456789abcdef0123456789abcdef01234567' > "$token"
            chmod 0400 "$token"

            # The stand-in of the forge: 52 organizations, so the listing needs
            # a full first page and a second one; an empty page ends it.
            cat > "$work/forge.py" <<'PY'
            import http.server, json, sys

            TOKEN = open(sys.argv[1]).read().strip()
            MODE = sys.argv[3]
            ORGS = ["org-%03d" % i for i in range(1, 53)]
            # The shape Forgejo sends for an organization (username and name;
            # no login): a stand-in with a field of its own listed every
            # organization as null on the first live start (2026-12-26).

            class Handler(http.server.BaseHTTPRequestHandler):
                def do_GET(self):
                    if MODE == "refuse" or self.headers.get("Authorization") != "token " + TOKEN:
                        self.reply(401, {"message": "token required"})
                        return
                    if MODE == "none":
                        self.reply(200, None)
                        return
                    if not self.path.startswith("/api/v1/user/orgs"):
                        if self.path.startswith("/api/v1/admin/actions/runners"):
                            # The shape Forgejo sends for a runner (the
                            # ActionRunner of the swagger): status names a
                            # runner offline, idle, or active (a job is
                            # running); there is no operating system.
                            self.reply(
                                200,
                                [
                                    {
                                        "id": 1,
                                        "name": "evo-x2",
                                        "status": "idle",
                                        "labels": ["native:host"],
                                        "version": "6.3.1",
                                        "uuid": "00000000-0000-0000-0000-00000000000a",
                                        "owner_id": 0,
                                        "repo_id": 0,
                                    },
                                    {
                                        "id": 2,
                                        "name": "broadwell",
                                        "status": "active",
                                        "labels": ["broadwell:host"],
                                        "version": "6.3.1",
                                        "uuid": "00000000-0000-0000-0000-00000000000b",
                                        "owner_id": 0,
                                        "repo_id": 0,
                                    },
                                ],
                                total=2,
                            )
                            return
                        self.reply(404, {"message": "not found"})
                        return
                    page = int(self.path.split("page=")[1].split("&")[0])
                    start = (page - 1) * 50
                    self.reply(
                        200,
                        [
                            {"id": i, "username": name, "name": name, "full_name": "Organization %d" % i}
                            for i, name in enumerate(ORGS[start:start + 50], start + 1)
                        ],
                        total=len(ORGS),
                    )

                def reply(self, status, body, total=None):
                    data = json.dumps(body).encode()
                    self.send_response(status)
                    self.send_header("Content-Type", "application/json")
                    if total is not None:
                        self.send_header("X-Total-Count", str(total))
                    self.send_header("Content-Length", str(len(data)))
                    self.end_headers()
                    self.wfile.write(data)

                def log_message(self, *args):
                    pass

            # The app opens one connection per selected organization at its
            # first pass (the rendered configuration names 52): python's
            # listen backlog defaults to 5, and the connections past it
            # stall until the reqwest timeout says provider unavailable
            # (seen 2026-12-27: every connect logged, none completed). The
            # size is read in TCPServer.__init__ (server_activate), so it
            # rides as a class attribute, not as a later assignment.
            class Server(http.server.ThreadingHTTPServer):
                request_queue_size = 128

            server = Server(("127.0.0.1", 0), Handler)
            open(sys.argv[2], "w").write(str(server.server_address[1]))
            server.serve_forever()
            PY

            forge_url=""
            forge_pid=""
            start_forge() {
              rm -f "$work/port"
              python3 "$work/forge.py" "$token" "$work/port" "$1" &
              forge_pid=$!
              for _ in $(seq 1 200); do
                [ -s "$work/port" ] && break
                sleep 0.05
              done
              [ -s "$work/port" ] || fail "the stand-in of the forge did not start"
              forge_url="http://127.0.0.1:$(cat "$work/port")"
            }
            stop_forge() {
              [ -n "$forge_pid" ] || return 0
              kill "$forge_pid" 2>/dev/null || true
              wait "$forge_pid" 2>/dev/null || true
              forge_pid=""
            }
            app_pid=""
            cleanup() {
              [ -z "$app_pid" ] || kill "$app_pid" 2>/dev/null || true
              stop_forge
            }
            trap cleanup EXIT

            # The script carries the forge URL, the output and the token path of
            # the host; the stand-in has its own.
            render_script() {
              # writeShellApplication indents the text it wraps.
              sed \
                -e "s|^[[:space:]]*forgejo_url=.*|forgejo_url=$forge_url|" \
                -e "s|^[[:space:]]*out=.*|out=$work/out/ciview.toml|" \
                -e "s|^[[:space:]]*token_file=.*|token_file=$work/token|" \
                "${script}" > "$work/script"
              chmod +x "$work/script"
              grep -q "^[[:space:]]*forgejo_url=http://127.0.0.1:" "$work/script" || fail "the script no longer names its forge in a forgejo_url= line: move this check with it"
              grep -q "^[[:space:]]*out=$work/out/ciview.toml$" "$work/script" || fail "the script no longer names its output in an out= line: move this check with it"
              grep -q "^[[:space:]]*token_file=$work/token$" "$work/script" || fail "the script no longer names the token in a token_file= line: move this check with it"
            }

            mkdir -p "$work/out"

            # The token travels in a header file in both scripts, never as a
            # word on a command line.
            mint_wrapper=$(printf '%s' "${mintWrapper}" | tr -d ' ')
            mint=$(grep 'forgejo-ciview-token/bin/forgejo-ciview-token$' "$mint_wrapper" | head -n 1 || true)
            [ -n "$mint" ] || fail "the token unit no longer starts the mint script forgejo-ciview-token: move this check with it"
            grep -q -- '-H @"$header"' "${script}" || fail "the rendering script no longer passes the token in a header file"
            grep -q -- '-H @"$PROBE_HEADER"' "$mint" || fail "the mint script no longer passes the token in a header file"
            grep -q 'read:admin' "$mint" || fail "the mint script no longer asks the admin category of scopes: the /runners page reads the instance's runners through the admin endpoint and the forge refuses a token without it (403, names read:admin)"

            # 1. A forge that lists the organizations of the owner.
            start_forge serve
            render_script
            "$work/script" > "$work/log" 2>&1 || { cat "$work/log"; fail "the script refused a forge that lists the organizations of the owner"; }
            conf="$work/out/ciview.toml"
            grep -Fxq 'users = [ "${host.users.primaryUser}" ]' "$conf" || fail "the configuration no longer lists the owner"
            grep -Fxq "token_file = \"$work/token\"" "$conf" || fail "the configuration no longer names the token file the viewer reads (as a quoted TOML string)"
            grep -Fxq "base_url = \"$forge_url\"" "$conf" || fail "the configuration no longer names the forge the script asked (as a quoted TOML string)"
            grep -Fxq "history_runs = ${toString cfg.historyRuns}" "$conf" || fail "the configuration no longer carries historyRuns"
            grep -Fxq "refresh_interval = \"${cfg.refreshInterval}\"" "$conf" || fail "the configuration no longer carries refreshInterval"
            orgs_line=$(grep '^orgs = ' "$conf" || true)
            [ "$(printf '%s' "$orgs_line" | grep -o '"org-' | wc -l)" -eq 52 ] || fail "expected the 52 organizations of two pages, got: $orgs_line"
            printf '%s' "$orgs_line" | grep -q '"org-001"' || fail "the first organization of the listing is missing"
            printf '%s' "$orgs_line" | grep -q '"org-052"' || fail "the second page of the listing is missing"
            grep -q 'organizations of the owner' "$work/log" || fail "the script no longer says what it wrote"
            grep -Fxq 'runner_interval = "${cfg.runnerInterval}"' "$conf" || fail "the configuration no longer carries runnerInterval"
            grep -Fxq '[[runners]]' "$conf" || fail "the configuration no longer carries a runner scope"
            grep -Fxq 'scope = "global:"' "$conf" || fail "the configuration no longer watches the instance's own runners"
            grep -Fxq 'source = "forgejo"' "$conf" || fail "the runner scope no longer names the forgejo source"

            # 1b. An owner without organizations (Go sends null for an empty
            # listing): an empty list, which the binary accepts.
            stop_forge
            start_forge none
            render_script
            "$work/script" > "$work/none.log" 2>&1 || { cat "$work/none.log"; fail "the script refused an owner without organizations"; }
            grep -Eqx 'orgs = \[ *\]' "$conf" || { cat "$work/none.log"; fail "an owner without organizations did not get an empty list: $(grep '^orgs = ' "$conf")"; }

            # 2. A forge that refuses the token: the start fails and names it.
            stop_forge
            start_forge refuse
            render_script
            if "$work/script" > "$work/refuse.log" 2>&1; then fail "the script started against a forge that refuses the token"; fi
            grep -q 'refused the organizations' "$work/refuse.log" || fail "a forge that refuses the token is not named as the cause"

            # 3. No token delivered: the start fails and names the unit.
            stop_forge
            start_forge serve
            render_script
            mv "$token" "$work/token.kept"
            if "$work/script" > "$work/notoken.log" 2>&1; then fail "the script started without a token"; fi
            grep -q 'forgejo-ciview-token.service' "$work/notoken.log" || fail "a missing token does not name the unit that delivers it"
            mv "$work/token.kept" "$token"

            # 4. The real binary starts on what the script wrote. Leg 3 ran
            #    the script with the token moved away, and the script checks
            #    the token BEFORE it renders anything, so the configuration
            #    on disk still names leg 2's forge. A fresh forge and a
            #    fresh render pair the app with a live one — what the unit
            #    does at every start.
            stop_forge
            start_forge serve
            render_script
            "$work/script" > "$work/log4" 2>&1 || { cat "$work/log4"; fail "the script refused the forge it had just listed"; }
            conf="$work/out/ciview.toml"
            grep -Fxq "base_url = \"$forge_url\"" "$conf" || fail "the re-rendered configuration no longer names the live forge"
            curl -fsS --max-time 2 -H "Authorization: token $(cat "$token")" \
              "$forge_url/api/v1/admin/actions/runners" > "$work/forge-probe.json" \
              || { cat "$work/forge-probe.json" 2>/dev/null; echo "forge_url=$forge_url"; fail "the stand-in forge does not answer the runners endpoint before the app starts"; }
            (
              cd "${cfg.package}/opt/ciview"
              strace -f -o "$work/strace.log" -e trace=network env \
                CIVIEW_CONFIG="$conf" SERVER_HOST=127.0.0.1 SERVER_PORT="${toString cfg.port}" \
                APP_ENV=production APP_DEBUG=false LOG_CHANNEL=stderr LOG_LEVEL=debug \
                SESSION_DRIVER=cookie CACHE_STORE=memory QUEUE_CONNECTION=sync \
                "${cfg.package}/opt/ciview/ciview" > "$work/app.log" 2>&1 &
              echo $! > "$work/app.pid"
            )
            app_pid=$(cat "$work/app.pid")
            healthy=""
            for _ in $(seq 1 200); do
              if curl -fsS --max-time 2 "http://127.0.0.1:${toString cfg.port}/healthz" > "$work/health.json" 2>/dev/null; then
                healthy=1
                break
              fi
              sleep 0.1
            done
            [ -n "$healthy" ] || { cat "$work/app.log"; fail "the binary did not start on the configuration the script wrote"; }
            grep -q '"status":"ok"' "$work/health.json" || fail "the health probe of the running binary answers something else"

            # 4b. The running binary reads the runners of the stand-in forge
            # through its scope: the collector's first pass runs at start, so
            # the overview answers the scope healthy with the two runners of
            # the fleet (the busy one is the one the forge names active).
            runners=""
            for _ in $(seq 1 100); do
              if curl -fsS --max-time 2 "http://127.0.0.1:${toString cfg.port}/api/overview" > "$work/overview.json" 2>/dev/null; then
                state=$(jq -r '.runners[0].state // ""' "$work/overview.json")
                if [ "$state" = "healthy" ]; then
                  runners=1
                  break
                fi
              fi
              sleep 0.1
            done
            [ -n "$runners" ] || { cat "$work/overview.json" 2>/dev/null; cat "$work/app.log"; echo "=== forge_url and conf ==="; echo "forge_url=$forge_url"; grep -E 'base_url|token_file' "$conf"; echo "=== python processes ==="; pgrep -af python3 || echo none; echo "=== forge probe after the failure ==="; curl -fsS --max-time 2 -H "Authorization: token $(cat "$token")" "$forge_url/api/v1/admin/actions/runners" | head -c 200 || echo "FORGE DEAD AFTER"; echo; echo "=== ss -ltnn ==="; ss -ltnn 2>&1 | head -10; echo "=== app connect syscalls (full) ==="; cat "$work/strace.log" 2>/dev/null | grep -vE 'AF_UNIX|getsockopt|setsockopt|socket\(' | head -40; fail "the viewer did not read the runners of the stand-in forge into a healthy scope"; }
            jq -e '.runners[0].scope == "global:" and (.runners[0].runners | length == 2)' "$work/overview.json" > /dev/null || fail "the healthy scope does not hold the two runners of the stand-in forge"
            jq -e '[.runners[0].runners[] | select(.name == "broadwell")][0].busy == true' "$work/overview.json" > /dev/null || fail "the runner the forge names active is not shown busy"
            kill "$app_pid" 2>/dev/null || true
            wait "$app_pid" 2>/dev/null || true
            app_pid=""
            stop_forge

            touch $out
          '';
    };
}
