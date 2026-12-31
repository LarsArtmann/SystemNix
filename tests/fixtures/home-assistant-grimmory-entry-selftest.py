"""Selftest for the Grimmory config-entry seeding script and custom component.

Usage: python home-assistant-grimmory-entry-selftest.py <script> <component> <config-check-report>

Runs the script against a fake Grimmory API on loopback and checks:
  - a fresh store gets the grimmory entry (version 2, all libraries, progress
    source grimmory, tokens from the login, mode 0600) beside an existing
    entry (which is unchanged),
  - a second run changes nothing and does not log in again,
  - an unreachable API, a refused login, a missing or placeholder password
    leave the store untouched and exit 0 so Home Assistant still starts,
  - a store Home Assistant cannot read exits 1 and changes nothing,
  - neither the password nor a token is printed,
  - the custom component package carries the expected manifest and files and
    the config gate loaded its config flow.
"""

import http.server
import json
import socket
import stat
import subprocess
import sys
import tempfile
import threading
from pathlib import Path

script, component, report = sys.argv[1:4]
component = Path(component)
failures = []


def check(name, condition, detail=""):
    if condition:
        print(f"PASS {name}", flush=True)
    else:
        failures.append(f"{name}: {detail}")
        print(f"FAIL {name}: {detail}", flush=True)


class Handler(http.server.BaseHTTPRequestHandler):
    def log_message(self, format, *args):
        pass

    def do_POST(self):
        length = int(self.headers.get("Content-Length", "0"))
        raw = self.rfile.read(length)
        try:
            body = json.loads(raw)
        except ValueError:
            body = None
        self.server.requests.append((self.path, body))
        if self.path != "/api/v1/auth/login":
            self.send_response(404)
            self.end_headers()
            return
        if self.server.mode == "refuse":
            payload = b'{"message":"Invalid credentials"}'
            self.send_response(401)
            self.send_header("Content-Type", "application/json")
            self.send_header("Content-Length", str(len(payload)))
            self.end_headers()
            self.wfile.write(payload)
            return
        if self.server.mode == "fail":
            self.send_response(503)
            self.end_headers()
            return
        payload = json.dumps(
            {
                "accessToken": "ACCESS-TOKEN-ONE",
                "refreshToken": "REFRESH-TOKEN-ONE",
                "expires": 7200,
                "isDefaultPassword": False,
            }
        ).encode()
        self.send_response(200)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(payload)))
        self.end_headers()
        self.wfile.write(payload)


def start_server(mode):
    server = http.server.ThreadingHTTPServer(("127.0.0.1", 0), Handler)
    server.mode = mode
    server.requests = []
    threading.Thread(target=server.serve_forever, daemon=True).start()
    return server


def stop_server(server):
    server.shutdown()
    server.server_close()


def unused_port():
    with socket.socket() as probe:
        probe.bind(("127.0.0.1", 0))
        return probe.getsockname()[1]


SECRET = "Super-Secret-Password-123"
PASSWORD_FILE = Path(tempfile.mkdtemp()) / "admin-password"
PASSWORD_FILE.write_text(SECRET + "\n")


def run(config_dir, host, password_file=PASSWORD_FILE, wait="0"):
    command = [
        sys.executable,
        script,
        str(config_dir),
        "--host",
        host,
        "--username",
        "lars",
        "--password-file",
        str(password_file),
        "--title",
        "Grimmory",
        "--wait",
        wait,
    ]
    result = subprocess.run(command, capture_output=True, text=True, timeout=30)
    output = result.stdout + result.stderr
    return result, output


def leaks(output):
    return (
        SECRET in output
        or "ACCESS-TOKEN-ONE" in output
        or "REFRESH-TOKEN-ONE" in output
    )


# The custom component and the config gate's report.
manifest = json.loads(
    (component / "custom_components/grimmory/manifest.json").read_text()
)
check("manifest domain", manifest.get("domain") == "grimmory", str(manifest))
check("manifest version", manifest.get("version") == "1.1.0", str(manifest))
check("manifest config_flow", manifest.get("config_flow") is True, str(manifest))
check("manifest requirements", manifest.get("requirements") == [], str(manifest))
for name in (
    "__init__.py",
    "api.py",
    "binary_sensor.py",
    "button.py",
    "config_flow.py",
    "const.py",
    "coordinator.py",
    "image.py",
    "oidc.py",
    "sensor.py",
    "update.py",
    "translations/en.json",
):
    check(
        f"component carries {name}",
        (component / "custom_components/grimmory" / name).is_file(),
        name,
    )
gate = json.loads(Path(report).read_text())
check(
    "config gate loaded the grimmory config flow",
    "grimmory" in gate.get("config_flows", []),
    str(gate.get("config_flows")),
)

# 1. A fresh store beside an existing entry: the entry is added, the other
#    entry stays untouched, the file is private and no secret is printed.
with tempfile.TemporaryDirectory() as scratch:
    config_dir = Path(scratch)
    storage = config_dir / ".storage"
    storage.mkdir()
    store = storage / "core.config_entries"
    foreign = {
        "created_at": "2026-01-01T00:00:00+00:00",
        "data": {"host": "192.168.1.10", "client_secret": "kept"},
        "disabled_by": None,
        "discovery_keys": {},
        "domain": "webostv",
        "entry_id": "01KEEPME000000000000000001",
        "minor_version": 1,
        "modified_at": "2026-01-01T00:00:00+00:00",
        "options": {},
        "pref_disable_new_entities": False,
        "pref_disable_polling": False,
        "source": "user",
        "subentries": [],
        "title": "Television",
        "unique_id": "kept-uuid",
        "version": 1,
    }
    store.write_text(
        json.dumps(
            {
                "version": 1,
                "minor_version": 5,
                "key": "core.config_entries",
                "data": {"entries": [foreign]},
            }
        )
    )
    server = start_server("ok")
    host = f"http://127.0.0.1:{server.server_address[1]}"
    result, output = run(config_dir, host)
    check(
        "fresh seed exits 0", result.returncode == 0, f"{result.returncode}: {output}"
    )
    check("fresh seed does not leak secrets", not leaks(output), output)
    check("fresh seed logs in once", len(server.requests) == 1, str(server.requests))
    if server.requests:
        path, body = server.requests[0]
        check("login path", path == "/api/v1/auth/login", path)
        check("login body", body == {"username": "lars", "password": SECRET}, str(body))
    document = json.loads(store.read_text())
    entries = document["data"]["entries"]
    check("store keeps two entries", len(entries) == 2, str(entries))
    check("foreign entry untouched", entries[0] == foreign, json.dumps(entries[0]))
    seeded = entries[1]
    check("seeded domain", seeded.get("domain") == "grimmory", str(seeded))
    check("seeded title", seeded.get("title") == "Grimmory", str(seeded))
    check(
        "seeded version",
        seeded.get("version") == 2 and seeded.get("minor_version") == 1,
        str(seeded),
    )
    check("seeded unique_id", seeded.get("unique_id") == host, str(seeded))
    check("seeded entry_id length", len(seeded.get("entry_id", "")) == 26, str(seeded))
    check(
        "seeded data",
        seeded.get("data")
        == {
            "host": host,
            "username": "lars",
            "token": "ACCESS-TOKEN-ONE",
            "refresh_token": "REFRESH-TOKEN-ONE",
            "library_id": None,
            "progress_source": "grimmory",
        },
        str(seeded.get("data")),
    )
    check("seeded options empty", seeded.get("options") == {}, str(seeded))
    check(
        "store mode 0600",
        stat.S_IMODE(store.stat().st_mode) == 0o600,
        oct(store.stat().st_mode),
    )

    before = store.read_bytes()
    result, output = run(config_dir, host)
    check(
        "second run exits 0", result.returncode == 0, f"{result.returncode}: {output}"
    )
    check("second run changes nothing", store.read_bytes() == before, "store rewritten")
    check(
        "second run logs in no more",
        len(server.requests) == 1,
        str(len(server.requests)),
    )
    stop_server(server)

# 2. An unreachable Grimmory leaves the store absent and exits 0.
with tempfile.TemporaryDirectory() as scratch:
    config_dir = Path(scratch)
    host = f"http://127.0.0.1:{unused_port()}"
    result, output = run(config_dir, host)
    check(
        "unreachable exits 0", result.returncode == 0, f"{result.returncode}: {output}"
    )
    check(
        "unreachable leaves no store",
        not (config_dir / ".storage" / "core.config_entries").exists(),
        "store created",
    )
    check("unreachable says so", "did not answer" in output, output)
    check("unreachable does not leak", not leaks(output), output)

# 3. A refused login leaves the store absent and exits 0.
with tempfile.TemporaryDirectory() as scratch:
    config_dir = Path(scratch)
    server = start_server("refuse")
    host = f"http://127.0.0.1:{server.server_address[1]}"
    result, output = run(config_dir, host)
    check("refused exits 0", result.returncode == 0, f"{result.returncode}: {output}")
    check(
        "refused leaves no store",
        not (config_dir / ".storage" / "core.config_entries").exists(),
        "store created",
    )
    check("refused says so", "refused the admin login" in output, output)
    check("refused does not leak", not leaks(output), output)
    stop_server(server)

# 4. A 503 is retried until the wait budget is spent and leaves the store
#    absent.
with tempfile.TemporaryDirectory() as scratch:
    config_dir = Path(scratch)
    server = start_server("fail")
    host = f"http://127.0.0.1:{server.server_address[1]}"
    result, output = run(config_dir, host)
    check(
        "failing API exits 0", result.returncode == 0, f"{result.returncode}: {output}"
    )
    check(
        "failing API leaves no store",
        not (config_dir / ".storage" / "core.config_entries").exists(),
        "store created",
    )
    check("failing API says so", "did not answer" in output, output)
    stop_server(server)

# 5. A store Home Assistant cannot read fails the step and changes nothing.
with tempfile.TemporaryDirectory() as scratch:
    config_dir = Path(scratch)
    storage = config_dir / ".storage"
    storage.mkdir()
    store = storage / "core.config_entries"
    store.write_text("not json")
    server = start_server("ok")
    host = f"http://127.0.0.1:{server.server_address[1]}"
    result, output = run(config_dir, host)
    check(
        "broken store exits 1", result.returncode == 1, f"{result.returncode}: {output}"
    )
    check("broken store untouched", store.read_text() == "not json", store.read_text())
    check(
        "broken store logs in nowhere", len(server.requests) == 0, str(server.requests)
    )
    check("broken store says so", "nothing was changed" in output, output)
    stop_server(server)

# 6. A missing password file or a placeholder leaves the store absent and
#    logs in nowhere.
with tempfile.TemporaryDirectory() as scratch:
    config_dir = Path(scratch)
    server = start_server("ok")
    host = f"http://127.0.0.1:{server.server_address[1]}"
    result, output = run(config_dir, host, password_file=Path(scratch) / "missing")
    check(
        "missing password exits 0",
        result.returncode == 0,
        f"{result.returncode}: {output}",
    )
    check(
        "missing password leaves no store",
        not (config_dir / ".storage" / "core.config_entries").exists(),
        "store created",
    )
    placeholder = Path(scratch) / "placeholder"
    placeholder.write_text("PLACEHOLDER\n")
    result, output = run(config_dir, host, password_file=placeholder)
    check(
        "placeholder exits 0", result.returncode == 0, f"{result.returncode}: {output}"
    )
    check(
        "placeholder leaves no store",
        not (config_dir / ".storage" / "core.config_entries").exists(),
        "store created",
    )
    check(
        "placeholder logs in nowhere", len(server.requests) == 0, str(server.requests)
    )
    stop_server(server)

if failures:
    print(f"\n{len(failures)} failure(s):", file=sys.stderr)
    for line in failures:
        print(f"  {line}", file=sys.stderr)
    sys.exit(1)
print("home-assistant-grimmory-entry-selftest: all checks passed", flush=True)
