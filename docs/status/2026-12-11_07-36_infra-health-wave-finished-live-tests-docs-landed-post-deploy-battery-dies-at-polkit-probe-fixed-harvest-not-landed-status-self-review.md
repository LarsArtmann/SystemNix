# Status: infra health wave finished end to end (live, tested, documented); post-deploy battery death found and fixed; harvest not landed

**Scope.** This report covers ONE manager session and its follow-ups: the continuation of the
2026-12-07 16:14 report from 2026-12-07 17:00 to 2026-12-09 03:05 (the work) plus a re-pin of the
live state on 2026-12-11 07:35 (the session idled in between). It describes tree `8d856200c`
(`git rev-parse --short HEAD` at 07:35). It reports only this session's own work and what the
session noticed on the way; nothing else was researched.

**Verified in this session (command, result):**

- `nix eval --raw .#nixosConfigurations.evo-x2.config.system.build.toplevel.drvPath` in a detached
  worktree at tree `93444419f`: rc=0 in 1m44s (2026-12-07 17:33 to 17:35). No audit threw.
- Raw loopback requests to the bridge (`/dev/tcp` in `bash -c`) on 2026-12-07 21:52, 2026-12-08
  20:14 and 2026-12-11 07:35: `/healthz`, `/postgres`, `/redis` all `HTTP/1.0 200 OK`, body `ok`.
- `GET /api/services` on the dashboard (127.0.0.1:8088) on 2026-12-07 21:5x and 2026-12-08 20:14:
  the PostgreSQL and Redis tiles carry `checkUrl` `http://127.0.0.1:8114/postgres` and `/redis`,
  `href: null`, status `state: up`.
- `nix build .#checks.x86_64-linux.infra-health .#checks.x86_64-linux.infra-health-vm --no-link -L`
  in the main tree on 2026-12-08: rc=0 in 1m10s (the VM test ran 30 s).
- `nix build .#checks.x86_64-linux.research-index .#checks.x86_64-linux.features-drift --no-link` in
  the main tree on 2026-12-09 03:0x: rc=0. `doc-counts` in the same tree: rc=1 (section d).
- `bash scripts/test-post-deploy-probe-fixtures.sh`: 217 passed, 0 failed (worktree 2026-12-08
  20:17, main tree 2026-12-09 02:3x). With the fix removed from the first substitution: 215 passed,
  2 failed ("polkit slot: unowned gdbus leaves the block alive: got '1', want '0'").
- `nix-store --realise /nix/store/ad170lgjm3nz1l61wa2ramj3wfhm5bn2-post-deploy-check.drv` (the
  `writeShellApplication` derivation of the frozen snapshot, shellcheck with the optional checks):
  rc=0 on 2026-12-09 03:01.
- `nix flake check --no-build` in a frozen snapshot of the staged tree (`3a1869112`): rc=1, it
  stopped at its first failing check, `doc-counts` (section b).
- Deploy logs: `/var/log/systemnix-deploys/2026-12-07_21-17-44.log` (`deploy exited code=0 at
  22:28:11 after 4227s`), `2026-12-08_17-08-36.log` (`code=0 at 19:21:04 after 7948s`),
  `2026-12-11_05-06-37.log` and `2026-12-11_06-18-11.log` (`code=1`, no switch).
- `gdbus call --session ... GetNameOwner org.freedesktop.PolicyKit1.AuthenticationAgent`:
  `NameHasNoOwner` on 2026-12-07 23:10, 2026-12-08 20:14 and 2026-12-11 07:35.

**Not verified in this session, and why:**

- The verdicts of the three Gatus checks: the Gatus API on port 9410 answers "token is missing or
  invalid" (it sits behind Pocket ID) and `/metrics` is not exposed. The evidence is indirect: the
  evaluated config, the live routes and one Gatus journal line (`endpoint=Redis;
  key=infrastructure_redis` at the config reload of 21:50:29).
- Everything in `nix flake check --no-build` after `doc-counts`: the run had no `--keep-going`, so
  it stopped at the first red check (my mistake, section e).
- That section 27 of the post-deploy battery works in a real deploy: no deploy has completed since
  the fix landed (the two attempts of 2026-12-11 exited 1 before the switch).
- Which commit moved the Gatus endpoint count from 336 to 337: not bisected.

---

## a) FULLY DONE

| #  | Item                                        | Evidence                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                          |
| -- | ------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| 1  | Full evo-x2 toplevel evaluation of the wave | rc=0 at tree `93444419f`, 1m44s (2026-12-07 17:35). The armed 16:06 deploy never switched: its battery was voided at 17:31 by an eval-relevant tree change during its section 11.                                                                                                                                                                                                                                                                                                                                                                 |
| 2  | Deploy                                      | Generation 1042: deploy started 2026-12-07 21:17:44, rc=0 at 22:28:11 after 4227 s; activation exit 4 from the failed units `bank-sync` and `pim-sync`; profile anchor self-repaired (1041 to 1042); log line "Boot-entry anchored". Generation 1043 followed on 2026-12-08 (17:08 deploy, rc=0 at 19:21:04) and is still running on 2026-12-11.                                                                                                                                                                                                  |
| 3  | Live proof of the bridge                    | Unit active as DynamicUser with the evaluated ExecStart (`-listen 127.0.0.1:8114 -timeout 3s -postgres 127.0.0.1:5432 -redis 127.0.0.1:6379 -redis /run/redis-paperless/redis.sock`); three routes 200 `ok` on three days, the Paperless unix socket included; RSS 8.3 MB against MemoryMax 64M, `memory.events` all zero (2026-12-07 21:52); both tiles `checkUrl` set and `state: up`.                                                                                                                                                          |
| 4  | Runbook                                     | `docs/services/infra-health.md`, 121 lines; one false statement about unprivileged `/redis` queries was caught in review and corrected before landing.                                                                                                                                                                                                                                                                                                                                                                                            |
| 5  | Package README                              | `pkgs/infra-health/README.md`, 62 lines; its commands were run (`nix build .#infra-health`, `go test ./...`, `buildflow -s 'golangci-lint@pkgs/infra-health'`): all rc=0.                                                                                                                                                                                                                                                                                                                                                                         |
| 6  | Glossary                                    | Two rows in the Observability table of `docs/DOMAIN_LANGUAGE.md`: "Infra health bridge", "Monitored-only tile".                                                                                                                                                                                                                                                                                                                                                                                                                                   |
| 7  | FEATURES row                                | One row for the bridge below the Mail Relay row of the service table; `features-drift` rc=0.                                                                                                                                                                                                                                                                                                                                                                                                                                                      |
| 8  | AGENTS.md                                   | Pre-deploy row now reads "23 numbered checks (0 to 22)" (was "19"); post-deploy row names section 27. Pipe counts of both rows unchanged.                                                                                                                                                                                                                                                                                                                                                                                                         |
| 9  | CHANGELOG                                   | Two bullets at the top: the bridge (live since generation 1042) and the post-deploy battery fix.                                                                                                                                                                                                                                                                                                                                                                                                                                                  |
| 10 | Eval test                                   | `tests/test-infra-health.nix`, 378 lines, 13 cases, registered as `infra-health`; the mutation `startLimitBurst = 7` fails exactly the start-limit case.                                                                                                                                                                                                                                                                                                                                                                                          |
| 11 | VM test                                     | `tests/test-infra-health-vm.nix`, 202 lines, registered as `infra-health-vm`: real PostgreSQL, one Redis over TCP, one socket-only; unit active; four routes 200 `ok`; loopback-only listener; a stopped socket server gives a 503 naming the socket while `/postgres` and `/healthz` stay 200; a stopped PostgreSQL gives a 503 with `/healthz` at 200. This closes the open runtime question of the 16:14 report: DynamicUser plus supplementary group does reach the 0660 socket under `harden {}`.                                            |
| 12 | Valkey research                             | `docs/research/2026-12-07_valkey-migration-research.md`, 74 lines, 28 lines with `path:line` citations, plus its index row. Headline: the pinned nixpkgs `c555305` has no `services.valkey.servers` module (verified by me against the source directory), so the lever is the global option `services.redis.package = pkgs.valkey`; both servers switch together; nothing else in the repo changes. A flush costs Immich its queued BullMQ jobs and Paperless its queued tasks and caches; no reindex is needed (the search index lives on disk). |
| 13 | The 11:07 report                            | Correction banner below the title plus two inline markers (additions only); renamed with `git mv` to `docs/status/2026-12-07_11-07_redis-vs-valkey-answer-papdashboard-live-dots-infra-health-bridge-status.md`; its one reference (the research brief) updated.                                                                                                                                                                                                                                                                                  |
| 14 | Post-deploy battery fix                     | `scripts/post-deploy-check.sh`: `                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                 |
| 15 | Ports                                       | Every landed file was committed by the auto-commit daemon and re-read at HEAD `8d856200c` (fix lines, FEATURES row text and CHANGELOG bullet present).                                                                                                                                                                                                                                                                                                                                                                                            |

## b) PARTIALLY DONE

1. **Final `nix flake check --no-build`.** Ran on a frozen snapshot of the staged tree and stopped at
   `checks.x86_64-linux.doc-counts`: "README gatus endpoints asserts 336, eval truth is 337". Still
   red in the main tree at `56b1e616b` on 2026-12-09 03:0x. The wave's own endpoint (+1 net) was
   already counted: `doc-counts` was rc=0 at `1832f4735` earlier that evening. The drift came from a
   later commit of another session (the SEV1 Gatus check is the likely one; not bisected). The rest
   of the check list was not evaluated because I did not pass `--keep-going`.
2. **TODO harvest.** Not landed. The harvest agent died twice on the model usage limit before it
   wrote a line (its worktree is clean). The four rows are fully specified in section f, items 1
   and 16 to 18.
3. **Harvest of the 16:14 report.** Its 27 "next tasks" are resolved below (table in section c) in
   this report; the planned appendix on the 16:14 report itself was not written (same agent
   failure).
4. **Gatus checks of the bridge.** Rendered in the evaluated config and visible in the Gatus journal
   at the reload; their live verdicts are not agent-readable (see scope).

## c) NOT STARTED, and how the 27 tasks of the 16:14 report ended

| #  | Task of the 16:14 report                                                                   | Outcome                                                                                                                                           |
| -- | ------------------------------------------------------------------------------------------ | ------------------------------------------------------------------------------------------------------------------------------------------------- |
| 1  | Toplevel eval before the armed deploy                                                      | DONE (a1)                                                                                                                                         |
| 2  | Runbook                                                                                    | DONE (a4)                                                                                                                                         |
| 3  | VM test                                                                                    | DONE (a11)                                                                                                                                        |
| 4  | Eval selftest                                                                              | DONE (a10)                                                                                                                                        |
| 5  | `--keep-going` build, `nix flake check --no-build`, doc-counts, loader selftest            | PARTIAL (b1): no separate build (the deploys built the toplevel); `doc-counts` red by a foreign drift; loader fixture passed 9 legs on 2026-12-07 |
| 6  | Deploy and live verification                                                               | DONE with two gaps (a2, a3): Gatus verdicts unreadable; section 27 did not run                                                                    |
| 7  | Harvest                                                                                    | NOT DONE (b2); the owner's report-then-wait order deferred it again                                                                               |
| 8  | Correct and rename the 11:07 report                                                        | DONE (a13)                                                                                                                                        |
| 9  | CHANGELOG                                                                                  | DONE (a9)                                                                                                                                         |
| 10 | Glossary terms                                                                             | DONE (a6)                                                                                                                                         |
| 11 | Package README                                                                             | DONE (a5)                                                                                                                                         |
| 12 | Check list in the monitoring docs                                                          | DONE as a no-op: neither `docs/agents/monitoring.md` nor `docs/operations/health-alerting.md` keeps a check list                                  |
| 13 | AGENTS.md                                                                                  | PARTIAL (a8): the BuildFlow module key went into the package README; the parse-gated batch editor is not adopted                                  |
| 14 | Valkey step 1                                                                              | DONE (a12)                                                                                                                                        |
| 15 | Valkey step 2                                                                              | DONE as research (a12): flush and restart; whether Valkey 9 loads a Redis 8 dump is unverified and avoided                                        |
| 16 | Valkey step 3 (owner gate)                                                                 | NOT STARTED: owner decision                                                                                                                       |
| 17 | Decide per-instance Redis routes and tiles                                                 | NOT STARTED: decision, stays open                                                                                                                 |
| 18 | Decide go-health documents for `health.home.lan`                                           | NOT STARTED: decision, stays open                                                                                                                 |
| 19 | PapDashboard upstream comment ("decorative card")                                          | NOT STARTED                                                                                                                                       |
| 20 | `paperless-exporter.service` failed                                                        | CLOSED by another session: absent from the failed-unit list of the probe of 2026-12-08 19:36                                                      |
| 21 | Confirm the `system_service_state_failed{service="infra-health"}` metric and a SigNoz rule | NOT STARTED                                                                                                                                       |
| 22 | Generalize the section harness                                                             | NOT STARTED; the two new polkit legs show the extract-and-stub shape                                                                              |
| 23 | Adopt `nixbatch.py` as a repo script                                                       | NOT STARTED                                                                                                                                       |
| 24 | "Same batch" line in the integration-registry checklist                                    | NOT STARTED                                                                                                                                       |
| 25 | Add the report to the "Live reports" table of `docs/status/README.md`                      | NOT STARTED: neither the 16:14 nor the renamed 11:07 report is listed (0 matches on 2026-12-09)                                                   |
| 26 | Upstream idea: native probe in PapDashboard tiles                                          | NOT STARTED (ROADMAP fuel)                                                                                                                        |
| 27 | Restart group of the bridge unit in `deploy.sh`                                            | CLOSED by evidence: the toplevel evaluation passes with the deploy-restart audit in force and the unit was started by the activation itself       |

## d) TOTALLY FUCKED UP!

1. **The desktop polkit agent slot has been unowned since 2026-12-07 21:51.** At writing that is
   two and a half days. With the graphical session active, the name
   `org.freedesktop.PolicyKit1.AuthenticationAgent` has no owner, so every GUI authentication
   prompt goes nowhere. The shell's own journal says otherwise: `dms[3656199]: INFO qml:
   [PolkitService] Initialized successfully` at 21:51:23. The shell logs success and the bus has
   no owner. The restart has to happen inside the graphical session; I did not restart the owner's
   shell from an agent session.
2. **The post-deploy battery has died silently in every deploy since 2026-11-25.** Of 593 deploy
   logs only 38 ever printed `=== Mail Relay ===`, the newest on 2026-11-25. `scripts/post-deploy-check.sh`
   runs under `set -euo pipefail`; with the session active and the agent name unowned, the
   assignment `_polkit_owner=$(gdbus call ... | grep -oE 'uint32 [0-9]+' | awk '{print $2}')`
   returns grep's exit 1 and errexit ends the whole script without a message. The 2026-12-07 21:17
   and 2026-12-08 17:08 logs both end right after `PASS Desktop - polkit dialog render sanity`.
   So the Mail Relay check, the memory sweep (section 17), storage history (19), kdump (26), the
   bridge (27) and the summary did not run in those deploys while the deploy exited 0. The site is
   fixed in tree, but no deploy has completed since: the attempts of 2026-12-11 05:06 and 06:18
   exited 1 before the switch.
3. **`nix flake check` is red tree-wide** on `doc-counts` (336 asserted, 337 true). A one-number
   restamp of `README.md` line 82 is owed by whichever session added the endpoint.
4. **The box is in a permanent storm.** Load average 147, 160 and 165 (1, 5, 15 minutes) and io PSI
   `some avg10=53%` at 2026-12-11 07:35; deploys fail in their pre-deploy battery; the memory
   guard trips every few minutes.
5. **Subagent operations failed four ways.** `glm-5.4` hit its five-hour usage limit after about
   three hours on three tasks with nothing written (about 1.10 US dollars each); the 21:17 switch
   restarted the local model proxy and every agent in flight died with "connection refused";
   `glm-5.3-flash` hit its own five-hour limit twice (2026-12-07 about 23:55 and 2026-12-09 about
   03:05), the second time killing the appendix and harvest agents before they wrote a line; one
   agent ended with "context deadline exceeded". One agent reported a FEATURES row whose details
   cell was empty in the file (the text had been passed through a shell variable, which does not
   survive between tool calls); the read-back caught it.

## e) WHAT WE SHOULD IMPROVE (and the honest self-review)

**What did I forget?**

- `--keep-going` on the final `nix flake check`. It is this repo's own first rule for a blocked
  build, and without it I have no verdict for any check after `doc-counts`.
- To raise the unowned polkit slot as an incident. I measured it on 2026-12-07 23:10, put it into
  prompts and never into a queue row or at the top of a message to the owner. It then sat unowned
  for two and a half days while the session idled.
- To land the harvest before the model pools ran dry. The harvest of the 16:14 report had already
  been deferred twice by report-then-wait orders; I scheduled it last and it was lost a third time.
- To put the two reports into the "Live reports" table of `docs/status/README.md`.
- To check that `nix build .#post-deploy-check` is not a valid installable (the app output is a
  set, not a derivation) before I handed it to a subagent as its verification command. The correct
  forms are `nix eval --raw .#apps.x86_64-linux.post-deploy-check.program` and a realise of the
  derivation path.
- To read the FEATURES row back from the file myself before the daemon committed it; I trusted
  the agent's report.
- To remove my worktrees: twelve under `~/.cache/infra-health-mgr/` (runbook, evaltest, vmtest,
  valkey, eval, readme, vland, domain, polkit, features, agentsmd, report, changelog, appendix,
  harvest, final) plus one unreachable snapshot commit object.
- To triage or queue the smoke failures of the generation 1042 deploy that are not mine:
  Monitor365 (four lines), the llama-chat router, Bank-Sync (four), InboxClean, Health Hub and the
  media-atlas Pocket ID door.

**What could I have done better?**

- The first mutation proof used a guessed four-space indentation, so both harness runs ran the
  unmutated script and "passed". I only noticed because the mutation script's own assertion
  failed. A mutation proof must assert that the mutation is present before it runs.
- The hard tasks (two Nix tests, the research brief) went to `glm-5.4` first and burned three hours.
  What worked was `glm-5.3-flash` with a prescriptive pass plan (pass 1 cases 1 and 2, build, pass
  2, build, pass 3) and an explicit stop-exploring order.
- Verify every subagent output by reading the file, never by its report. The empty FEATURES row is
  the proof that a confident five-line report can be false.
- Freeze a snapshot worktree for every verification (`git write-tree` plus `git commit-tree` gave a
  stable tree in one command); I did it only at the very end.
- Heavy agent work during a switch is wasted: the switch restarts the model proxy and kills the
  agents.

**What could I still improve?** (ranked, concrete)

1. Land the four TODO rows of section f and restamp `README.md` (336 to 337), then run
   `nix flake check --no-build --keep-going` on a fresh snapshot and fix what it lists.
2. Get one deploy through, then prove sections 12 to 27 and the summary in its log.
3. Make the battery's next death impossible to miss: an `ERR` trap in `scripts/post-deploy-check.sh`
   that prints the dying line number, plus the same-shape audit (section f).
4. Root-cause the polkit registration: the shell logs "Initialized successfully" while the name is
   unowned, and the Gatus "Polkit Agent Slot" check of 2026-11-24 is described in the CHANGELOG as
   green by construction.
5. Make Gatus verdicts agent-readable (a loopback token for the API or a textfile collector).
6. Subagent operations: probe model availability with one cheap call before a fan-out, keep the
   fallback order flash then `glm-5.4`, never fan out during a switch, and require a read-back line
   in every report.
7. Deploy from a frozen tree: the 16:06 deploy lost an 85-minute battery to a tree change during
   section 11, and the attempts of 2026-12-11 died in pre-deploy too.

## f) Things we should get done next (ranked)

Harvest note: none of these rows exists in `TODO_LIST.md` or a domain library yet. The owner's
order was report-then-wait, so the harvest was deliberately not run after this report.

1. Land the library row in `docs/todo/pipeline.md` plus one queue line in `TODO_LIST.md`:
   "Post-deploy battery errexit audit: every command substitution whose grep can match nothing
   must not end the script" (ready; list every `var=$(cmd | grep ...)` assignment in
   `scripts/post-deploy-check.sh`, fix each the same way, one fixture leg per class).
2. Restamp the Gatus endpoint count in `README.md` line 82 (336 to 337, re-derive first) and turn
   `doc-counts` green again.
3. `nix flake check --no-build --keep-going` on a frozen snapshot of the final tree; fix every
   check it lists.
4. After the next completed deploy: read its log for `=== Mail Relay ===` through `=== Summary ===`,
   tick the section 27 row, and confirm the polkit leg prints its verdict instead of dying.
5. Land the library row in `docs/todo/desktop.md`: "Desktop polkit agent slot unowned since the
   2026-12-07 switch: GUI auth prompts go nowhere" (blocked on the user: restart the shell in the
   session, then find why the restarted shell did not register).
6. Land the library row in `docs/todo/services.md`: "Prove post-deploy section 27 (infra health
   bridge) in a real deploy log" (blocked on the next deploy).
7. Land the library row in `docs/todo/services.md`: "Switch the Immich and Paperless Redis servers
   to Valkey via `services.redis.package`" (blocked on the owner; recipe in the research brief).
8. Add an `ERR` trap that prints `$LINENO` to `scripts/post-deploy-check.sh`.
9. Re-examine the Gatus "Polkit Agent Slot" check and the polkit-agent-metrics collector against
   the live unowned slot.
10. Decide Valkey go/no-go and the flush (owner).
11. Make Gatus check verdicts readable for agents.
12. Triage the generation 1042 smoke failures of other domains: Monitor365 API and UI, llama-chat
    router `/v1/models`, Bank-Sync (three lines and HTTPS 502), InboxClean dashboard body, Health
    Hub `/readyz` 503, Monitor365 agent and watchdog timer, media-atlas Pocket ID door.
13. Add the 16:14 report, the renamed 11:07 report and this report to the "Live reports" table of
    `docs/status/README.md`.
14. Confirm that the system-health collector emits `system_service_state_failed{service="infra-health"}`
    and decide whether it needs a SigNoz rule.
15. Add the "same batch" line (module, registry entry, runbook, selftest) to the integration
    registry checklist in `docs/agents/integration-registry.md`.
16. Decide whether the bridge offers per-instance Redis routes and tiles so that a dot names the
    failing cache.
17. Decide whether the bridge emits go-health documents so that `health.home.lan` federates it.
18. Fix the stale "decorative card" comment in PapDashboard's `internal/servicestatus/config.go`.
19. Generalize the extract-and-stub harness shape used by the two polkit legs.
20. Adopt `nixbatch.py` (parse-gated batch edits of Nix files) as a repo script.
21. Write the subagent operations lessons into `AGENTS.md` (model limits, the proxy restart during
    a switch, the context deadline, the read-back rule).
22. Deploy from a frozen tree so that section 11 cannot be voided by a parallel edit.
23. Remove the worktrees under `~/.cache/infra-health-mgr/`.
24. The stability owners: load average above 140 and io PSI above 50% for days.
25. Verify whether Valkey 9 loads a Redis 8 dump, if a switch without a flush is ever wanted.
26. `scripts/verify-deployment.sh` calls the Gatus API on `localhost:9410` without a token; the
    call cannot succeed against the OIDC-gated API (noticed, not checked further).
27. The VM test agent noticed that `ss` (iproute2) is no longer among the default packages of the
    pinned nixpkgs; other VM tests that use it may depend on it implicitly.
28. ROADMAP: a native TCP or command probe in PapDashboard tiles would retire the bridge.
29. Record the lesson "a mutation proof must assert the mutation is present" next to the negative
    test harness documentation.
30. Write a continuation note on the 16:14 report pointing at this report (its 27 tasks are
    resolved here).

## g) Questions I cannot answer myself

1. **The polkit slot.** May I restart the desktop shell in your graphical session myself
   (`systemctl --user restart dms`) the next time the slot is unowned after a deploy, or do you
   want to do that by hand? I cannot see whether you are in the middle of something on the desktop,
   and the restart interrupts the bar and notifications.
2. **Valkey.** Go or no-go for `services.redis.package = pkgs.valkey`, and do you accept the flush
   of both caches (Immich loses queued BullMQ jobs; Paperless loses queued tasks and caches; no
   reindex is needed)? The alternative is a no-flush switch, which first needs the RDB cross-load
   verified.
3. **The queue.** The queue is over its cap and this session closes no row. Do you accept the four
   rows of items 1, 5, 6 and 7 as written (one queue row under the incident exception, three
   library rows), or should I first close rows of the same size, or drop some?
