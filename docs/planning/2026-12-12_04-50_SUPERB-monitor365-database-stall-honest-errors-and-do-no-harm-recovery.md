# SUPERB: monitor365 database stall — honest error messages and a recovery that does no harm

- **Created:** 2026-12-12 04:50 CET, HEAD `7d355aa7c`
- **Status:** PLAN, not approved, nothing executed. One owner decision gates execution (A6); A1-A5 need no decision.
- **Trigger:** owner question "Why did monitor365 server crash!?" (2026-12-12 ~03:45), follow-up "Can we get better error messages somehow? maybe at the caddy level!?"
- **Scope:** what a person sees when the monitor365 server's DuckDB stops answering, and what the watchdog does about it. NOT in scope: moving the database, the IO storm itself (see "Deliberately not in this plan").
- **Repos:** `~/projects/monitor365` (upstream, owner-owned, HEAD `2b5795147`, clean, equal to the SystemNix lock) and SystemNix (`modules/nixos/services/monitor365.nix`).

## 1. What happened (evidence, all read live 2026-12-12 03:45-04:50)

| Time (CET)                   | Fact                                                                                                         | Source                                              |
| ---------------------------- | ------------------------------------------------------------------------------------------------------------ | --------------------------------------------------- |
| 02:43:29                     | `/health` 200 in 4 ms, then 371 ms, then 921 ms for `/health/bootstrap`                                      | `journalctl -u monitor365-server`                   |
| 02:43:45                     | first `pool acquire failed: timed out waiting for connection` (bg.stale_sweep)                               | same                                                |
| 02:43:49, 02:44:19, 02:44:49 | `/ui/` still 200 in 0 ms while every data route answered 500 after 10 000-10 023 ms                          | same                                                |
| 02:45:40                     | io pressure `some avg10 88.28%`, `full avg10 21.44%`                                                         | `journalctl -u storage-collector`                   |
| 03:00:00                     | watchdog stops the server; 03:00:15 `stop-sigterm` timed out, SIGKILL, `Failed with result 'timeout'`        | journal                                             |
| 03:00:35                     | `monitor365-server-backup.service` among the IO writers                                                      | memory-emergency-guard IO-TOP                       |
| 03:02:16                     | restart: migration 027 fails to apply (known, `docs/todo/upstream.md`), server listens 03:03:15              | journal                                             |
| 03:03:05                     | the server is the top IO writer at 249 MB/s (cold re-read of its database)                                   | guard IO-TOP trip #15956                            |
| 03:38:06                     | second watchdog restart, again SIGKILL; heal step then DELETES the unclean WAL                               | journal                                             |
| 03:45                        | unit `activating`, its `create-admin` pre-start stuck since ~03:38 with 2 GB RSS; agent circuit breaker open | `busctl`, `/proc`                                   |
| 03:45                        | zram swap 100% full (236 kB free of 62 GiB), MemAvailable ~20 GB, io PSI some avg60 82%                      | `/proc/swaps`, `/proc/meminfo`, `/proc/pressure/io` |

**Why the server "crashed":** it did not die. The host ran out of IO (and swap), every DuckDB connection request waited out its 10 s pool timeout, the server answered 500, and its own watchdog restarted it twice. Each restart in the storm cost a SIGKILL, a discarded WAL and a cold database read.

**Not verified:** what the browser actually showed. Read from code: the UI parses the error body and would show `HTTP 500: database error` (`crates/server-ui/src/api/mod.rs` `ApiError::Http`, display `"HTTP {_0}: {_1}"`). Whether every view renders that string was not traced.

## 2. Findings that change the plan

1. **Caddy cannot see this failure.** The UI shell is served 200 with 0 ms during the stall; only the data calls fail. Caddy already serves branded 502/503/504 pages when the backend is dead (`modules/nixos/services/caddy.nix:313`). An upstream 500 passes through by recorded decision (`docs/services/caddy.md` "Error pages"). Caddy-level work is therefore out, except one optional task (A12).
2. **The server already has the right machinery.** `ServerError::ServiceUnavailable` yields 503 + `Retry-After: 30`. Only the `Database` arm maps everything to 500 `"database error"` (`crates/server/src/error.rs:196-203`).
3. **Database errors are sanitized on purpose** (`crates/server/src/tests/db_error_sanitization_tests.rs`). The new message must be a fixed sentence, never the raw DB error text.
4. **`/health` hangs twice as long as one stall.** It calls `db.ping()` and then `verify_event_store()`, each needing a pool connection (10 s timeout each, `crates/db/src/lib.rs:179`). That is the 20 003 ms `/health` of 03:38:01. The watchdog comment "The /health endpoint might not require a DB connection" is wrong.
5. **The watchdog's reason line is poor and has a bug.** It prints `health check failed (HTTP 000000)` (`curl -f` prints `000`, then the `|| echo` appends another), and it never says the cause.
6. **Upstream builds are storm-gated.** monitor365's `cargo` wrapper refuses compile commands at io PSI avg10 >= 60% (`~/projects/monitor365/AGENTS.md` target-disk freeze rule). Code can be edited now; `cargo test` and `clippy` wait for a calm window.
7. **Errata (stale claims corrected here):**
   - `TODO_LIST.md` row "monitor365-server storm wedge ... (89 gatus flaps/24h)" is ticked done; the wedge recurred on 2026-12-12 with the same signature.
   - `docs/services/monitor365.md` and the watchdog comment both say `/health` may not need a DB connection. It does (finding 4).

## 3. Pareto breakdown

**Outcome:** when the monitor365 database stalls, the owner reads one plain sentence that says what is wrong, that no data is lost and what the system does next, and the system's own reaction does not make it worse.

### The 1% that delivers 51% (one function)

- **A1.** Map "pool acquire failed" to 503 with a fixed, honest message and `Retry-After`. Every API call, the UI and the agent all read this one answer.

### The 4% that delivers 64%

- **A2.** `/health` says WHY it is degraded and waits once, not twice (10 s instead of 20 s).
- **A3.** UI: one banner "database is not answering, nothing is lost, it recovers by itself" instead of N widget errors, and no 3x retry storm against a stalled database.
- **A4.** Watchdog log line names the cause and the IO pressure at restart time; fix `HTTP 000000`.

### The 20% that delivers 80%

- **A5.** The alert and the dashboard tile say the same sentence (gatus "Monitoring/Monitor365 Server" + relay wording).
- **A6.** Decision with evidence: should the watchdog skip a restart while the host is in an IO storm?
- **A7-A9.** Ship it: upstream tests at a calm window, lock float, deploy at a calm window, verify.

### The other 20% (to 100%)

- **A10.** Runbook and errata.
- **A11.** Queue bookkeeping (library-only rows; the queue is over its cap).
- **A12.** Optional, only if the owner still wants it: branded Caddy page for HTML navigations on upstream 500/503.

## 4. Execution graph

```mermaid
flowchart TD
  A1[A1 server: pool stall -> 503 + honest message] --> A7[A7 upstream: fmt, clippy, tests at calm window, push]
  A2[A2 server: /health reason, single wait] --> A7
  A3[A3 UI: banner, no retry on unavailable] --> A7
  A7 --> A8[A8 SystemNix: float lock, fix hash, eval]
  A4[A4 watchdog: cause + IO pressure in log line] --> A8
  A5[A5 gatus + tile wording] --> A8
  A6{A6 owner decision: storm-aware watchdog} -->|yes| A6b[watchdog skips restart in storm] --> A8
  A6 -->|no| A8
  A8 --> A9[A9 deploy at calm window + verify]
  A9 --> A10[A10 runbook + errata]
  A9 --> A11[A11 queue rows]
  A12[A12 optional Caddy page] -.-> A8
```

Order of work: A1, A2, A4, A3, A5, A6 (decision can run in parallel from the start), A7, A8, A9, A10, A11, A12.

## 5. Comprehensive plan (tasks of 30-100 min, sorted by impact, then effort)

Impact = how much of the outcome it carries. Effort in minutes of focused work, excluding waits for a calm window.

| #   | Task                                                                                       | Tier | Impact    | Effort | Repo       | Gate                                   |
| --- | ------------------------------------------------------------------------------------------ | ---- | --------- | ------ | ---------- | -------------------------------------- |
| A1  | Server: pool-exhaustion error becomes 503 with a fixed message + `Retry-After`; unit test  | 1%   | very high | 45     | monitor365 | calm window for `cargo test`           |
| A2  | Server: `/health` reports a reason and skips the second DB call when the first fails; test | 4%   | high      | 45     | monitor365 | calm window                            |
| A4  | SystemNix: watchdog restart line states cause + io PSI; fix `HTTP 000000`                  | 4%   | high      | 40     | SystemNix  | none                                   |
| A3  | UI: `ApiError::Unavailable` + one page-level banner; excluded from `is_transient`; test    | 4%   | high      | 90     | monitor365 | calm window                            |
| A6  | Decision pack: storm-aware watchdog yes/no (evidence table, no code)                       | 20%  | high      | 60     | SystemNix  | owner                                  |
| A5  | Alert + tile wording: gatus condition, relay text, PapDashboard tile                       | 20%  | medium    | 60     | SystemNix  | discovery first                        |
| A7  | Upstream ship: fmt, clippy, tests, commit, push                                            | 20%  | high      | 45     | monitor365 | calm window, calm tree                 |
| A8  | SystemNix intake: float lock, crate hash, eval, fixture tests                              | 20%  | high      | 60     | SystemNix  | A7                                     |
| A9  | Deploy at a calm window; post-deploy verification legs                                     | 20%  | high      | 60     | SystemNix  | owner PSI exemption rules, calm window |
| A10 | Docs: runbook incident section, errata, AGENTS.md bullet                                   | 20%  | medium    | 30     | SystemNix  | none                                   |
| A11 | Queue: library-only rows in `docs/todo/{services,upstream}.md`                             | 20%  | low       | 20     | SystemNix  | none                                   |
| A12 | Optional: branded Caddy page for HTML navigations on upstream 500/503                      | 20%  | low       | 45     | SystemNix  | owner wants it                         |

Total about 10.5 hours of work plus calm-window waits.

## 6. Detailed breakdown (every task at most 12 minutes, in execution order)

| Step                             | Task (<= 12 min)                                                                                                                                                                                       | Done when                       | Verify                                                                  |
| -------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ | ------------------------------- | ----------------------------------------------------------------------- |
| **A1**                           |                                                                                                                                                                                                        |                                 |                                                                         |
| A1.1                             | Read `crates/server/src/error.rs` `status_and_message` and the `Database` arm; read `db_error_sanitization_tests.rs` fully                                                                             | both read                       | notes in the commit body                                                |
| A1.2                             | Add a branch: error text contains `pool acquire failed` -> `(503, fixed message)`                                                                                                                      | branch written                  | `cargo fmt --all -- --check` (calm window)                              |
| A1.3                             | Fix the message text: "The database is not answering. The server is still running and keeps retrying; its watchdog restarts it if it does not recover. Devices keep their events buffered until then." | one string, no DB text          | read it back                                                            |
| A1.4                             | Unit tests: pool timeout -> 503 + exact message; a unique-violation still 409; a generic DB error still 500 "database error"; message never contains the raw error                                     | 4 tests                         | `nix develop -c cargo test -p monitor365-server db_error` (calm window) |
| A1.5                             | Check `error_code()` stays `DatabaseError`; add `Retry-After` assertion                                                                                                                                | test green                      | same command                                                            |
| **A2**                           |                                                                                                                                                                                                        |                                 |                                                                         |
| A2.1                             | Read `crates/server/src/handlers/health.rs` and `crates/server/src/tests/health.rs`                                                                                                                    | read                            |                                                                         |
| A2.2                             | When `ping` fails, skip `verify_event_store` and set `event_store` to "not checked (database not answering)"                                                                                           | edited                          | `cargo fmt --check`                                                     |
| A2.3                             | `database` field: "not answering within 10s (busy or disk slow)" instead of "unreachable"                                                                                                              | edited                          | read back                                                               |
| A2.4                             | Tests: ping fail -> one DB call, 503, reason text; ping ok unchanged                                                                                                                                   | 2 tests                         | `cargo test -p monitor365-server health` (calm window)                  |
| A2.5                             | Read `HealthResponse` in `crates/api-types/src/api/`; confirm no schema break for Gatus consumers                                                                                                      | noted                           | grep consumers in SystemNix                                             |
| **A4**                           |                                                                                                                                                                                                        |                                 |                                                                         |
| A4.1                             | Read watchdog lines 1277-1365 in `monitor365.nix` again; pin HEAD with `git rev-parse HEAD`                                                                                                            | read                            |                                                                         |
| A4.2                             | Fix the code capture: `HTTP_CODE=$(curl ... -w '%{http_code}' ...)` without `                                                                                                                          |                                 | echo`, or`set +e`form; print`000` once                                  |
| A4.3                             | Health-fail line: "restarting server: /health answered HTTP X (database stalled or starting)"                                                                                                          | edited                          |                                                                         |
| A4.4                             | Pool-error line: "restarting server: N database timeouts in 5 min (database stalled)"                                                                                                                  | edited                          |                                                                         |
| A4.5                             | Append io pressure to both lines: read `some avg60=` from `/proc/pressure/io`                                                                                                                          | edited                          |                                                                         |
| A4.6                             | Fix the stale comment "/health might not require a DB connection"                                                                                                                                      | comment true                    |                                                                         |
| A4.7                             | Add a rendered-unit fixture leg: the unit text contains both new lines (pattern of `tests/test-caddy-auth.nix`)                                                                                        | test green                      | `nix flake check` scoped, or the test attribute                         |
| A4.8                             | `nix-instantiate --parse modules/nixos/services/monitor365.nix` in the same batch as the edit                                                                                                          | rc 0                            |                                                                         |
| **A3**                           |                                                                                                                                                                                                        |                                 |                                                                         |
| A3.1                             | Trace where a view shows an error string: start at `hooks.rs` `FetchState`, `use_fetch`, then two views                                                                                                | one or more render sites listed |                                                                         |
| A3.2                             | Decide banner mechanism from what A3.1 found (shared layout vs per view); write it down                                                                                                                | 5-line note                     |                                                                         |
| A3.3                             | Add `ApiError::Unavailable(String)`; map `ServiceUnavailable` code and the new 503 in `from_response`                                                                                                  | compiles (calm window)          | `cargo check -p monitor365-server-ui`                                   |
| A3.4                             | `is_transient`: `Unavailable` is not retried; comment why (10 s per attempt against a stalled DB)                                                                                                      | edited                          | unit test                                                               |
| A3.5                             | Unit tests: 503 + DatabaseError body -> `Unavailable`; 500 -> `Http`; `is_transient` false for `Unavailable`                                                                                           | 3 tests                         | `cargo test -p monitor365-server-ui` (calm window)                      |
| A3.6                             | Banner text: "monitor365's database is not answering. Nothing is lost: devices keep events buffered. The server recovers by itself; its watchdog restarts it if it does not."                          | one string                      |                                                                         |
| A3.7                             | Wire the banner at the site from A3.2; existing per-widget error text stays for other errors                                                                                                           | wired                           | `trunk`/wasm build (calm window)                                        |
| A3.8                             | One manual look at the built UI with a forced 503 (local mock), screenshot into the status report                                                                                                      | screenshot                      |                                                                         |
| **A5**                           |                                                                                                                                                                                                        |                                 |                                                                         |
| A5.1                             | Find the gatus conditions for monitor365: `rg -n -i 'monitor365' modules/nixos/services/gatus-config.nix` returned nothing by name; search conditions and the registry entry                           | entry listed                    |                                                                         |
| A5.2                             | Read the alert relay wording for "Monitoring/Monitor365 Server" (`gatus-alert-relay.nix:122`)                                                                                                          | read                            |                                                                         |
| A5.3                             | Write the new condition text (one sentence, same wording as A1/A3)                                                                                                                                     | text                            |                                                                         |
| A5.4                             | Apply to the gatus condition and relay text                                                                                                                                                            | edited                          | eval                                                                    |
| A5.5                             | Check the PapDashboard tile: name, `checkUrl`; adjust only if it is misleading                                                                                                                         | noted                           | `ls`-free: eval the tile list                                           |
| A5.6                             | Eval the affected config (`nix eval` of the gatus config attribute)                                                                                                                                    | rc 0                            | quiescent moment                                                        |
| **A6 (decision, evidence only)** |                                                                                                                                                                                                        |                                 |                                                                         |
| A6.1                             | Collect: for every watchdog restart in the last 7 days, time, cause line, and whether the server was healthy 10 min later                                                                              | table                           | `journalctl -u monitor365-server-watchdog --since '7 days ago'`         |
| A6.2                             | Join each with io PSI at that time (storage-collector pressure lines)                                                                                                                                  | table column                    |                                                                         |
| A6.3                             | Count restarts that happened in a storm (psi >= 60%) vs calm                                                                                                                                           | two numbers                     |                                                                         |
| A6.4                             | Write the option paper: (a) keep as is, (b) skip restart above a PSI threshold with a max delay, (c) restart only on pool-error evidence, never on a slow `/health`                                    | one page                        |                                                                         |
| A6.5                             | State the risk of (b): a real pool deadlock would stay down through a long storm                                                                                                                       | written                         |                                                                         |
| A6.6                             | Hand to the owner as a `[decision]` row                                                                                                                                                                | row exists                      |                                                                         |
| **A7**                           |                                                                                                                                                                                                        |                                 |                                                                         |
| A7.1                             | Calm-window check: `df -h /mnt/rust-cache`, `head -1 /proc/pressure/io` (avg10 < 60%)                                                                                                                  | both OK                         |                                                                         |
| A7.2                             | `nix develop -c cargo fmt --all`                                                                                                                                                                       | clean diff                      | `git diff --stat`                                                       |
| A7.3                             | `nix develop -c cargo clippy --all --all-targets -- -D warnings`                                                                                                                                       | rc 0                            |                                                                         |
| A7.4                             | Targeted tests: the A1, A2, A3 test filters                                                                                                                                                            | green                           |                                                                         |
| A7.5                             | Broader: `cargo test -p monitor365-server -p monitor365-server-ui`                                                                                                                                     | green                           |                                                                         |
| A7.6                             | Commit (detailed message), `git push`                                                                                                                                                                  | pushed                          | `git status -sb`                                                        |
| **A8**                           |                                                                                                                                                                                                        |                                 |                                                                         |
| A8.1                             | Find how the monitor365 crate hash is pinned (cargoLock or vendorHash) in the monitor365 flake                                                                                                         | known                           |                                                                         |
| A8.2                             | `nix flake update monitor365`; re-read the lock rev                                                                                                                                                    | rev == A7 commit                | python/grep read of `flake.lock`                                        |
| A8.3                             | If a hash is fixed: update it via the build error's got-hash (never hand-guess)                                                                                                                        | builds                          | `nix build .#monitor365-server --no-link` at a calm moment              |
| A8.4                             | `nix eval --raw .#nixosConfigurations.evo-x2.config.system.build.toplevel.drvPath` from a detached worktree                                                                                            | rc 0                            |                                                                         |
| A8.5                             | Run the A4 fixture test and the A5 eval                                                                                                                                                                | green                           |                                                                         |
| A8.6                             | Commit with a pathspec (`git commit -- <paths>`) and a detailed message                                                                                                                                | committed                       | `git show --stat HEAD`                                                  |
| **A9**                           |                                                                                                                                                                                                        |                                 |                                                                         |
| A9.1                             | Quiescence check (`scripts/deploy-when-quiescent.sh --probe`)                                                                                                                                          | clean                           |                                                                         |
| A9.2                             | `nix run .#deploy`                                                                                                                                                                                     | rc 0                            | deploy log                                                              |
| A9.3                             | Anchor checks: profile == current system, boot entry, `Boot-entry anchored` in the log                                                                                                                 | all three                       | `readlink`, log grep                                                    |
| A9.4                             | Live: `/health` JSON of the running server shows the new fields                                                                                                                                        | seen                            | raw-TCP probe                                                           |
| A9.5                             | Live: watchdog journal line format                                                                                                                                                                     | one run seen                    | `journalctl -u monitor365-server-watchdog`                              |
| A9.6                             | Live: the UI loads and shows data                                                                                                                                                                      | 200                             | raw-TCP probe of `/ui/`                                                 |
| A9.7                             | Record: the 503 message and banner are proven by unit tests and a local mock only (a real stall cannot be forced in production)                                                                        | written in the report           |                                                                         |
| **A10**                          |                                                                                                                                                                                                        |                                 |                                                                         |
| A10.1                            | Runbook: add "2026-12-12 stall during IO storm" section (timeline table from section 1)                                                                                                                | section                         |                                                                         |
| A10.2                            | Runbook: correct the `/health` claim; describe the new 503 message                                                                                                                                     | corrected                       |                                                                         |
| A10.3                            | AGENTS.md: one bullet on the "watchdog restart in a storm costs WAL + cold read" lesson                                                                                                                | bullet                          |                                                                         |
| A10.4                            | Status report in `docs/status/` with the verify table                                                                                                                                                  | file                            |                                                                         |
| **A11**                          |                                                                                                                                                                                                        |                                 |                                                                         |
| A11.1                            | Library-only `[decision]` row in `docs/todo/services.md` pointing at this plan                                                                                                                         | row                             | `scripts/check-todo-system.sh`                                          |
| A11.2                            | Correct the ticked "storm wedge" row wording per errata (library + queue must match)                                                                                                                   | both edited                     | same gate                                                               |
| A11.3                            | Tick + commit in ONE tool call; `git log -1` peek                                                                                                                                                      | committed                       |                                                                         |
| **A12 (optional)**               |                                                                                                                                                                                                        |                                 |                                                                         |
| A12.1                            | Only on owner request: `status 500 503` matcher + `handle_response` for `Accept: text/html` inside the monitor vHost, `respond` with the upstream status                                               | rendered                        | `tests/test-caddy-auth.nix` pattern                                     |
| A12.2                            | Sandbox proof: dead-slow backend -> branded page for a browser, raw body for `Accept: application/json`                                                                                                | proven                          | sandbox                                                                 |

## 7. Verification summary

- Upstream: `cargo fmt --check`, `cargo clippy -D warnings`, targeted unit tests (A1, A2, A3), all at a calm window.
- SystemNix: `nix-instantiate --parse` right after each edit, one rendered-fixture test (A4), eval from a detached worktree (A8), deploy with anchor checks (A9).
- The production stall itself is not reproducible on demand; the new 503 and banner are proven by tests and a local mock, and that limit is written into the close-out (A9.7).

## 8. Deliberately not in this plan

- **Moving the DuckDB off the root disk.** Open rows exist ("Move monitor365 DuckDB to the Samsung hot tier", owner `[decision]` on contain vs relocate, 125 GB). It needs its own plan and an owner decision. It is the actual prevention of the stall.
- **The IO storm and the full zram swap.** Tracked in `docs/todo/{stability,storage}.md`. This plan makes the failure legible; it does not remove the pressure.
- **WAL deletion on unclean shutdown** (`docs/todo/upstream.md`: "WAL deletion desyncs indexes"). Each storm restart hits it. Worth a decision after A6.
- **Caddy active health checks.** `/health` can take 20 s today (10 s after A2); a Caddy probe would add a second stall path for little gain.
