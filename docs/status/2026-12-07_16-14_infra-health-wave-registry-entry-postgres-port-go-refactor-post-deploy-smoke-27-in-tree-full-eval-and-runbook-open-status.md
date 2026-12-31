# Status: infra-health wave, second pass: registry entry, real PostgreSQL port, Go refactor, post-deploy smoke §27 (in tree; full eval, runbook and tests still open)

**Scope.** One continuation session (2026-12-07, 11:24 to 16:17 CET) that resumed the infra-health /
PapDashboard wave after the 11:07 report, on the owner's "break it down, execute and verify step by
step, keep going until everything works" instruction, and was stopped by the owner's status request.
It covers the tree at `ab59bcd9b` (`git rev-parse --short HEAD` at 16:17). Nothing of this wave was
deployed by this session. Other sessions committed ~40 times into the same tree during the window;
their work is out of scope.

**Verified in this session (command, result):**

- `git status --short` at 16:08 → clean except two other sessions' files (`docs/status/README.md`
  modified, the 16:10 sibling report untracked). Every edit of this session is in HEAD through daemon
  commits: `03c066741` 14:08, `7083859be` 14:23, `e2811190a` 14:31, `e5b9e79a7` 14:45,
  `05ab03165` 15:23, `92a5d7eb0` 15:51, `9b7110c7a` 15:53.
- `nix eval --json .#nixosConfigurations.evo-x2.config --apply '…'` (one call, rc=0, about 14:10,
  leaf attributes only, output kept in `~/.cache/infra-health/eval-step1.json`):
  - `systemd.services.infra-health.serviceConfig.ExecStart` = `…-infra-health-0.1.0/bin/infra-health
    -listen 127.0.0.1:8114 -timeout 3s -postgres 127.0.0.1:5432 -redis 127.0.0.1:6379 -redis
    /run/redis-paperless/redis.sock`. The stderr of that eval carries no `Obsolete option` line any
    more (the 11:07 session's eval traced `services.postgresql.port`).
  - unit: `before = ["gatus.service"]`, no `after`/`wants`, `startLimitBurst = 5`,
    `startLimitIntervalSec = 300`, `onFailure = ["notify-failure@%n.service"]`,
    `wantedBy = ["multi-user.target"]`.
  - serviceConfig: `DynamicUser = true`, `SupplementaryGroups = ["redis-immich" "redis-paperless"]`,
    `MemoryMax = "64M"`, `MemoryHigh = "53687091"`, `RestrictAddressFamilies = [AF_INET AF_INET6
    AF_UNIX]`, `Restart = always`, `RestartSec = 5s`.
  - `services.gatus-coverage-audit.allowPorts` contains `5432` and `6379`.
  - `services.integration.infra-health`: `vHost.layer = "none"`, `port = 8114`, `monitored = true`,
    three checks with the relative paths `/healthz`, `/postgres`, `/redis`. They render as the
    endpoints `Infra Health Bridge`, `PostgreSQL` and `Redis` on `http://127.0.0.1:8114/…`, each with
    `[STATUS] == 200` and `[BODY] == pat(*ok*)`. No `tcp://…:6379` endpoint remains.
  - `services.system-health.extraMonitoredServices` contains `infra-health`.
  - `builtins.length services.gatus.settings.endpoints` = 334 on that tree.
- `nix eval --json …config.services.postgresql --apply '…'` → `settingsPort = 5432` and
  `legacyPort = 5432`, with the trace `Obsolete option services.postgresql.port is used. It was
  renamed to services.postgresql.settings.port`. The 11:07 report's claim that `settings.port` "has
  no value on evo-x2" was wrong.
- `nix eval --json …config.services.redis.servers --apply '…'` → `immich`: user and group
  `redis-immich`, port 6379, bind `127.0.0.1`, `unixSocketPerm = 660`, no password; `paperless`: user
  and group `redis-paperless`, port 0, socket `/run/redis-paperless/redis.sock`, `unixSocketPerm =
  660`, no password.
- Sources read at the locked revs: nixpkgs `nixos/modules/services/databases/postgresql.nix`
  (`mkRenamedOptionModule [ "services" "postgresql" "port" ] [ … "settings" "port" ]`, `settings.port`
  default 5432, `environment.PGPORT = toString cfg.settings.port`); the collection's
  `gatus-coverage-audit`, `port-registry-audit` and `dynamic-user-audit`; `lib/systemd.nix`,
  `lib/systemd/service-defaults.nix`, `lib/default.nix` (`harden` sets no `IPAddressDeny` and no
  `SystemCallFilter`; `MemoryHigh` is derived from the `MemoryMax` argument, so the 64M/51M pair
  passes the 50 % watermark rule); `modules/nixos/services/integration.nix`; the PapDashboard
  template `internal/templates/services.templ` at `8bdd8d4e` ("a monitored-only tile (checkUrl, no
  href) reports its real probe verdict like any linked tile").
- `nix build .#infra-health --no-link --print-out-paths -L` → rc=0 in 28 s; `go test` inside the
  sandbox printed `ok` for `cmd/infra-health`, `internal/probe`, `internal/server`; output
  `/nix/store/ch186dnbddpg1lw1yxyf121s9j12mhf9-infra-health-0.1.0`.
- In `pkgs/infra-health`: `gofmt -l .` printed nothing, `go vet ./...` ok, `go test -count=1 -race
  -cover ./...` ok (statement coverage: `cmd/infra-health` 80.0 %, `internal/probe` 89.1 %,
  `internal/server` 100.0 %).
- `buildflow -s 'golangci-lint@pkgs/infra-health' --format finding` → `golangci-lint> 0 issues.`,
  rc=0.
- `bash ~/.cache/infra-health/smoke.sh <that binary> 18114` (the bridge bounded by `timeout`, run as
  user lars, raw loopback TCP): `/healthz` 200 `ok` with `Cache-Control: no-store`; `/postgres` 200
  against the real PostgreSQL; `/redis` 503 `redis:///run/redis-paperless/redis.sock: dial unix
  /run/redis-paperless/redis.sock: connect: permission denied` (expected as lars, who is not in the
  group); `/` 503; `/nope` 404; PostgreSQL journal `0` lines across a 20-probe burst (the same
  pipeline reads 8991 lines for the last 30 days); `VmRSS 3196 kB`; `shutting down
  reason=context canceled` on SIGTERM.
- `bash -n` and `shellcheck -S warning` on `scripts/post-deploy-check.sh`,
  `scripts/lib/integration-manifest-loader.sh`, `scripts/test-integration-manifest-loader.sh` → clean.
- `bash scripts/test-integration-manifest-loader.sh ~/.cache/infra-health/manifest-fixture.json` (the
  live manifest plus `ports["infra-health"] = 8114` added with jq) → 9 passed, 0 failed, including
  `leg4 real manifest resolves infra-health=8114`.
- `bash ~/.cache/infra-health/section27-harness.sh …` (runs the real §27 section text with stubbed
  report helpers): healthy bridge → 3 PASS; one dead target → `FAIL Infra health bridge /redis -
  answers 503: redis://127.0.0.1:1: dial tcp 127.0.0.1:1: connect: connection refused`; no bridge →
  three `answers 000` FAILs; unit not deployed → 1 SKIP. The `unit - not active` FAIL in the first
  three shapes is the real state of this host (the unit is not deployed).
- `nix fmt -- lib/ports.nix modules/nixos/services/infra-health.nix
  modules/nixos/services/gatus-config.nix modules/nixos/services/papdashboard.nix` → `formatted 4
  files (0 changed)`.
- `rg -n "infraHealth…" modules/nixos/services/gatus-config.nix` at `4276493bd` → only the
  `infraHealthEnabled` binding and the disabled-bridge TCP fallback (`:51`, `:1769-1776`). The 14:45
  commit `e5b9e79a7` added one foreign check ("Helium Passkey Policy") to that file and touched
  nothing of this wave.
- `bash scripts/session-start-probe.sh` at 11:24: 3 of 8 workflows green; backlog 3593 open rows
  (2467 ready), +18 in 7 days; 11 failed units, among them `paperless-exporter.service`.

**NOT verified here:**

- **The full evo-x2 eval was not run.** Nothing evaluated `…system.build.toplevel.drvPath`, so
  `config.assertions` were never forced against this wave: the port-registry audit, systemd shape,
  io-tier coverage, the memory watermark, deploy-restart, tile coverage, mount gating and the rest.
  Every "green" above comes from leaf-attribute evals, which is exactly the trap the 2026-12-07 10:15
  report describes.
- No `nix flake check --no-build`, no `--keep-going` toplevel build, no `doc-counts` run. README says
  335 Gatus endpoints after a sibling's restamp; my eval measured 334 before that sibling's addition.
- Not proven at runtime that the `DynamicUser` unit reaches `/run/redis-paperless/redis.sock` (mode
  0660 inside a 0750 directory, group `redis-paperless`) under `harden {}`. The sources and the eval
  say it can; only a VM test or a deploy can show it.
- `integration-manifest-loader-selftest` was not run through nix with the tree-built manifest (only
  the local fixture above).
- `post-deploy-check.sh` §27 was not run on a deployed host (harness with stubs only).
- Nothing was deployed by this session. CI was not read (it was red before this session).

---

## a) FULLY DONE (in HEAD `ab59bcd9b`, not deployed)

1. **Obsolete option removed.** `modules/nixos/services/infra-health.nix` reads
   `config.services.postgresql.settings.port` (the value PostgreSQL is configured with) instead of the
   renamed `services.postgresql.port`. Evidence: the eval above, no `Obsolete option` trace.
2. **Port registry entry made honest.** `lib/ports.nix`: the stopgap `infra-health2 = 5432;` with
   the comment `TODO figure out what this does do!` (written by another session to make the
   port-registry audit pass, called a gate lie in the 11:14 report) is replaced by
   `postgresql = 5432;` with a comment that names the reason (outbound probe target of the bridge,
   registered like `cvagent-dashboard`). Evidence: `03c066741`, eval of `allowPorts`.
3. **Module completed against the service checklist.** Added `startLimitBurst = 5` and
   `startLimitIntervalSec = 300` (integration-registry step 5, missing in the first version); dropped
   `after`/`wants network-online.target` (loopback only, nothing to wait for); kept `before
   gatus.service`. Evidence: unit eval above.
4. **Registry entry for the bridge** (`services.integration.infra-health`): `vHost.layer = "none"`,
   `port`, `monitored = true` (the unit is now in `system-health`'s monitored list) and the three
   Gatus checks. This answers the 11:07 report's items 16 (integration entry: yes) and 18
   (system-health: through the registry).
5. **Gatus checks are now honest about the bridge.** A third check `Infra Health Bridge` on
   `/healthz` separates "the bridge is down" from "the database is down", and the PostgreSQL and Redis
   alert texts say that a failing bridge check means the databases are fine. The checks moved from
   the core list in `gatus-config.nix` into the registry entry; the core list keeps only the
   disabled-bridge fallback (TCP connect on the Immich Redis) and lost the dead `infraHealthBase`
   binding. Evidence: endpoint eval above, `rg` at `4276493bd`.
6. **Tile wording fixed at every known site.** `papdashboard.nix` (five sites) and
   `docs/services/papdashboard.md` (the dot-semantics block and the 2026-09-18 census line): "decorative"
   and "navigation-only" became the upstream term **monitored-only tile** (`checkUrl` set, no
   `href`: not clickable, carries the `MANUAL` chip, probed like a linked tile). Evidence:
   `03c066741`, `9b7110c7a`.
7. **Go package refactored and tested** (`pkgs/infra-health`):
   - `internal/probe`: typed `Kind` (`KindPostgreSQL`, `KindRedis`), one `exchange` helper for dial,
     write, read (the errcheck findings on `conn.Close` are gone), one time budget per probe
     (`deadline(ctx)` drives both the dialer deadline and the connection deadline; the second fixed
     3 s dial timeout is gone).
   - `internal/server`: shared header setup (`Cache-Control: no-store` now on `/healthz` too) and a
     `failingLines` function.
   - `cmd/infra-health`: `parseConfig(arguments, io.Writer)`, `run(ctx, …)`, a testable
     `serve(ctx, listener, config, logger)`, `signal.NotifyContext`, named constants; a second signal
     ends the process at once.
   - Tests added: `TestRunRejectsBadInput` (three legs), `TestServeStopsWhenItsContextIsCancelled`
     (serves, 503 for a dead target while `/healthz` stays 200, stops on cancel, listener closed),
     `TestNewLoggerEncodings`. Evidence: the go test, nix build and buildflow lines above;
     `7083859be`, `e2811190a`, `e5b9e79a7`.
8. **Post-deploy smoke §27** (`scripts/post-deploy-check.sh`, before the summary): gated on
   `unit_enabled infra-health.service`, port from the manifest by name (`PORT_INFRA_HEALTH`, added to
   `scripts/lib/integration-manifest-loader.sh`), checks the unit and the three routes, prints the 503
   body so the deploy log names the failing target. The loader fixture gained a leg that resolves
   the port from the manifest. Evidence: harness shapes above, `92a5d7eb0`, `05ab03165`.

## b) PARTIALLY DONE

1. **Evaluation of the wave.** What works: the leaf evals above (unit, registry entry, endpoints,
   monitored list, allowPorts). Open: the toplevel eval that forces every `config.assertions` audit,
   then `nix flake check --no-build` and a `--keep-going` build. No blocker; effort S for the eval,
   M for the build.
2. **Documentation of the wave.** What works: the dot-semantics block in `docs/services/papdashboard.md`.
   Open: `docs/services/infra-health.md` does not exist although the module header cites it; no
   CHANGELOG entry, no `docs/DOMAIN_LANGUAGE.md` term, no `pkgs/infra-health/README.md`;
   `docs/agents/monitoring.md` and `docs/operations/health-alerting.md` were not checked for a check
   list that should carry the three new endpoints. Effort S each.
3. **Post-deploy smoke §27.** What works: in tree, shellcheck clean, four shapes proven with stubs.
   Open: the flake check `integration-manifest-loader-selftest` with the tree-built manifest, and a
   run on a deployed host. Effort S.
4. **Doc counts.** README and FEATURES were restamped by sibling sessions today (162 modules, 62
   packages, 335 endpoints). I did not run `checks.doc-counts`; my change needs no new stamp unless
   the gate says otherwise.
5. **Report corrections.** The 11:07 report still says `services.postgresql.settings.port` has no
   value (false, see above) and its file name still says "unverified-eval". Not corrected, not
   renamed. Effort S.

## c) NOT STARTED

- **Runbook** `docs/services/infra-health.md` (routes, targets, the unix-socket group requirement,
  the gatus-coverage exemption, the three checks and what each failure means, §27, rollback =
  `services.infra-health.enable = false`). Deprioritised behind code by me; that was the wrong
  order, see §d.2.
- **Tests in the flake**: an eval selftest (`tests/test-infra-health.nix`: unit shape, tiles carry a
  `checkUrl` exactly when the bridge is enabled, the TCP fallback appears exactly when it is
  disabled) and a VM test (`DynamicUser` with `SupplementaryGroups` answers 200 through the 0660
  unix socket under `harden {}`; stopping one Redis turns the route into a 503 that names it;
  loopback-only listener). Both were designed this session, no file written.
- **TODO harvest** (ordered by the owner in the first session): no row in `TODO_LIST.md`, no row in
  `docs/todo/services.md`. Not done because the owner ordered report-then-wait, twice.
- **Valkey migration**: no research, no change.
- **Deploy**: not attempted.
- CHANGELOG entry, `docs/DOMAIN_LANGUAGE.md` term, package README, entry in the
  `docs/status/README.md` "Live reports" table (that file is modified by another session right now).
- AGENTS.md still says "19 numbered checks" for the post-deploy battery; the battery now runs to §27.

## d) TOTALLY FUCKED UP

1. **The full eval is still not run, and another session's deploy waiter is armed.** The 16:10
   sibling report says a waiter will fire `nix run .#deploy` through `scripts/deploy-when-quiescent.sh`
   once the memory-guard trip is old enough (earliest window about 16:49). That deploy carries this
   wave. If any audit throws on it, that session's deploy is blocked by my changes; if none throws,
   the bridge goes live without a runbook, without the VM proof and without the eval selftest.
   Severity: high. Mitigation available: run the toplevel eval now (about one minute in a frozen
   worktree) and fix what it throws, before the waiter fires.
2. **The runbook is still missing nine hours after the module cited it.** AGENTS.md: every enabled
   service has one. I rewrote the module header this session and left the dangling reference in
   place. Severity: medium (a doc rule, not a runtime fault). Root cause: I ordered the work
   code-first and docs-last.
3. **A non-compiling Go state was in HEAD for four minutes.** My first `probe.go` rewrite declared
   `PostgreSQL` twice (a `Kind` constant and the probe function) while `server.go` still passed a
   plain string. The daemon committed it as `91e26332a` (14:19); `7083859be` (14:23) fixed it. Any
   `nix build .#infra-health` in that window failed. Severity: low. Root cause: I wrote three files
   that depend on each other in separate tool calls instead of one batch, the same mistake as the
   unreferenced `pkgs/infra-health.nix` in the first session.
4. **Six wasted runs.** (a) `buildflow -s 'golangci-lint@github.com/larsartmann/systemnix/infra-health'`
   → `pipeline.unknown_module`; the module key is the path `pkgs/infra-health`. (b) An eval with a
   malformed `registryPorts` expression → `expected a set but found a function`. (c) and (d) The §27
   harness passed its variables as `$0` and then sourced the stubs from a wrong path. (e) A
   `multiedit` on a non-unique anchor (`kdump_capture_contract_section` appears twice). (f) A
   `write` to a cache script I had not read. No damage; about ten minutes.
5. **No descriptive commit for this wave.** Everything rides `chore: auto-commit N changed file(s)
   (heuristic)` commits that mix my files with other sessions'. I made no pathspec commit because
   the harness forbids commits without the owner's word. An amend-forward is no longer possible for
   the early ones (HEAD moved).
6. **The first design was not alert-honest.** With the bridge dead, the PostgreSQL and Redis checks
   would have paged "PostgreSQL is not accepting connections" with the database fine, and neither
   unit failure of the bridge nor a wedge had a check of its own. Fixed this session (the liveness
   check and the alert texts); recorded because the 11:07 report called the design "done".
7. **The 11:07 report contains a false premise** (`settings.port` has no value) and a misleading file
   name. Still unfixed.
8. **Not mine, noticed:** `paperless-exporter.service` is among the 11 failed units on the live host
   (11:24 probe), not triaged. CI is red for five workflows, so CI is no gate for this wave.

## e) WHAT WE SHOULD IMPROVE

1. **One wave, one batch, for anything with dependents.** A module that gains a registry entry,
   checks and a runbook should land module + registry + runbook + selftest together, and Go files
   that depend on each other in one write batch. Impact: no dangling runbook reference, no
   non-compiling HEAD. Fix: extend the integration-registry checklist with a "same batch" line.
2. **Toplevel eval before any claim of green, every time.** The leaf evals of this session cannot see
   `config.assertions`; the 10:15 report and AGENTS.md already say so, and I did it again because
   the targeted eval is fast. Fix: make "toplevel `drvPath` eval in a frozen worktree" the first
   verification step after a module edit, before polishing code.
3. **A parse-gated batch editor for fuse files worked and is not in the repo.**
   `~/.cache/infra-health/nixbatch.py` applies exact single-occurrence replacements to several Nix
   files, parses each with `nix-instantiate --parse` and restores every file if one fails. Four fuse
   files went through it in one batch. Fix: adopt it as a repo script and name it in the
   "eval-forced file is a fleet-wide fuse" rule of AGENTS.md.
4. **A section harness for the post-deploy battery.** `~/.cache/infra-health/section27-harness.sh`
   extracts a section's text from `post-deploy-check.sh` and runs it with stubbed report helpers in
   several shapes. Fix: generalize it next to `scripts/test-post-deploy-probe-fixtures.sh` so new
   sections ship with shape proofs instead of waiting for a deploy.
5. **Port-registry stopgaps should fail review.** `infra-health2 = 5432` made an audit pass without
   saying what the port is. Fix: the registry entry comment pattern used for `postgresql` (why it is
   registered, who dials it), and a lint that refuses registry names ending in a digit suffix.
6. **Record the BuildFlow module key.** AGENTS.md says BuildFlow's Nix steps scan zero files here; it
   should also say that `-s 'golangci-lint@<path>'` takes the module's directory path.
7. **Name the failure mode in alert texts.** "X is down" alerts for checks that depend on a probe
   bridge must name the bridge. Fix: add this to the Gatus checklist in `docs/agents/monitoring.md`.

## f) Next tasks (ranked)

| #  | Task                                                                                                                                                                                                                                     | Impact   | Effort | Category      |
| -- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | -------- | ------ | ------------- |
| 1  | Run the evo-x2 toplevel eval (`…toplevel.drvPath`) in a frozen worktree on the current HEAD and fix every audit it throws; do this before the armed deploy fires                                                                         | Critical | S      | Bug           |
| 2  | Write `docs/services/infra-health.md` (the module header cites it)                                                                                                                                                                       | High     | S      | Documentation |
| 3  | VM test `tests/test-infra-health-vm.nix`: `DynamicUser` + `SupplementaryGroups` answers 200 through the 0660 unix socket under `harden {}`; a stopped Redis gives a 503 that names it; loopback-only listener                            | High     | M      | Quality       |
| 4  | Eval selftest `tests/test-infra-health.nix`: unit shape, tiles carry a `checkUrl` exactly when the bridge is enabled, the TCP fallback appears exactly when it is disabled; one mutation run in a detached worktree to prove it can fail | High     | S      | Quality       |
| 5  | `--keep-going` toplevel build and `nix flake check --no-build` in the frozen worktree; run `checks.doc-counts` and `integration-manifest-loader-selftest`                                                                                | High     | M      | Quality       |
| 6  | Deploy (owner gate) and verify live: unit active as `DynamicUser`, `/redis` 200 with the Paperless socket, three Gatus checks green, both dots up, §27 in the post-deploy output                                                         | Critical | M      | Bug           |
| 7  | Harvest into `TODO_LIST.md` + `docs/todo/services.md` under the intake rules (at most 3 queue rows, paired; the rest as library rows)                                                                                                    | High     | S      | Documentation |
| 8  | Correct the 11:07 report in place (the `settings.port` premise) and rename it to drop "unverified-eval"                                                                                                                                  | Medium   | S      | Documentation |
| 9  | CHANGELOG entry: infra-health bridge (service, port 8114, registry checks, PostgreSQL check new, Redis check covers both instances, §27)                                                                                                 | Medium   | S      | Documentation |
| 10 | `docs/DOMAIN_LANGUAGE.md`: term for the health bridge and for the monitored-only tile                                                                                                                                                    | Medium   | S      | Documentation |
| 11 | `pkgs/infra-health/README.md` (routes, flags, how to run the tests; the `nix-import-lint` precedent)                                                                                                                                     | Low      | S      | Documentation |
| 12 | Check `docs/agents/monitoring.md` and `docs/operations/health-alerting.md` for a check list and add the three endpoints                                                                                                                  | Medium   | S      | Documentation |
| 13 | AGENTS.md: the post-deploy battery count (19 → §27), the BuildFlow module key, the parse-gated batch editor                                                                                                                              | Low      | S      | Documentation |
| 14 | Valkey migration step 1 (read-only): how the nixpkgs Immich and Paperless modules can be pointed at `services.valkey.servers.*`                                                                                                          | High     | M      | Feature       |
| 15 | Valkey migration step 2 (read-only): whether Redis 8 dumps load into Valkey 9, or which instance can be flushed                                                                                                                          | Medium   | M      | Feature       |
| 16 | Valkey migration step 3 (owner gate): switch `redis-immich` and `redis-paperless`, rename the checks and the tile                                                                                                                        | Medium   | M      | Feature       |
| 17 | Decide: per-instance Redis routes and tiles (`/redis/immich`, `/redis/paperless`) so a dot names the failing cache                                                                                                                       | Low      | S      | Decision      |
| 18 | Decide: emit go-health documents from the bridge so `health.home.lan` federates it, or keep plain 200/503                                                                                                                                | Low      | M      | Decision      |
| 19 | PapDashboard upstream: `internal/servicestatus/config.go` still says an empty `href` "renders a decorative card with no status dot", which contradicts the template; fix the comment                                                     | Low      | S      | Documentation |
| 20 | `paperless-exporter.service` is failed on the host: triage                                                                                                                                                                               | Medium   | S      | Bug           |
| 21 | After the deploy, confirm the `system-health` collector emits `system_service_state_failed{service="infra-health"}` and decide whether it needs a SigNoz rule                                                                            | Low      | S      | Feature       |
| 22 | Generalize the section harness into `scripts/` next to `test-post-deploy-probe-fixtures.sh`                                                                                                                                              | Low      | S      | Quality       |
| 23 | Adopt `nixbatch.py` as a repo script and reference it in the fleet-wide-fuse rule                                                                                                                                                        | Low      | S      | Quality       |
| 24 | Add the "same batch" line (module, registry entry, runbook, selftest) to the integration-registry checklist                                                                                                                              | Medium   | S      | Documentation |
| 25 | Add this report to the `docs/status/README.md` "Live reports" table once that file is no longer being edited by another session                                                                                                          | Low      | S      | Documentation |
| 26 | Upstream idea (ROADMAP): a native TCP or command probe in PapDashboard tiles would retire the bridge                                                                                                                                     | Low      | L      | Feature       |
| 27 | `scripts/deploy.sh`: confirm whether the bridge unit needs an entry in any restart group (the deploy-restart audit in task 1 answers this)                                                                                               | Low      | S      | Bug           |

Harvest note: none of these rows exists in `TODO_LIST.md` or a domain library yet. The owner ordered
report-then-wait, so the harvest was deliberately not run; the 16:10 sibling report also notes that
the queue is over its ratchet cap, so the intake rules apply to rows 1 to 25 when work resumes.

## g) Questions I cannot answer myself

1. **Deploy.** A sibling session's waiter is armed to deploy the shared tree (earliest window about
   16:49), and that deploy carries this wave without its full eval. May I run the toplevel eval now
   and fix what it throws before the waiter fires, or do you stop the waiter until the runbook and
   the tests are in?
2. **Valkey migration.** Go or no-go, and may the caches be flushed (Immich's is disposable;
   Paperless's rebuilds through a reindex)? I can do the read-only steps 1 and 2 first if you prefer.
3. **Is the in-tree Go bridge the shape you want?** Keeping it means one more loopback daemon and a
   registry entry; the alternatives are no dots for PostgreSQL and Redis (Gatus only) or a native
   TCP/command probe in PapDashboard upstream.
