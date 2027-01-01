# Re-verification (tenth pass) of the done prompt over the five-task window of 2026-12-24 to 2026-12-30: every landing green at HEAD, the seventeenth claim, the pool's sixth death minutes after the ninth pass's fill commit, and the in-repo half of the loop's fix found in an open row — band drift, self-review

**Created:** 2027-01-01 21-15 CET (skeleton `c5cbd224e`, placed 21:15:28 on `5b0cdeeea`, walked by the hook in 2 min 30 s, committed 21:17:58) · the status reporter of the queue's done prompt (task `000001a2c98ba4554b7befc489b700000000`), its seventeenth claim (`worker-760`, claimed 21:10:00.856 CET, 96 ms after the `lease-expiry` release of the ninth pass's run and 856 ms after the pool's `Started`; facts 44512 and 44513) · filled in place from 21:22 CET · the tree was read at `5b0cdeeea` between 21:12 and 21:21; `c5cbd224e` adds this file alone.

> **Read this first on a resume.** This file was committed as a skeleton at `c5cbd224e` and is filled: no placeholder remains. The skeleton's title said "two minutes after the ninth pass's last commit"; that was the eighth pass's interval, corrected below once the kernel's lines were read against the commit's time.

**Why a tenth pass and not a tenth full report.** The dispatch-time window dedup found nine reports of this task set under `docs/status/` (one full, eight re-verifications). Sections a) to c) are satisfied by citation; this pass re-grepped the headline landings at HEAD, re-read the live state, read the pool's sixth death from the kernel's and the unit's lines, and read band drift fresh. Two things are new. The pool died again after the ninth pass's own fill commit (d) #1). The ninth pass wrote that nothing inside this repository can end the loop; one open queue row of October names a change in this repository that might (d) #2).

| Earlier report                                                                                                                                                                                                                                                                                | Role                             |
| -------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | -------------------------------- |
| [the re-verification of 20-31, the ninth pass](./2027-01-01_20-31_re-verification-ninth-pass-five-task-window-20261224-20261230-landings-at-head-sixteenth-claim-pool-died-a-fifth-time-eighth-pass-named-report-did-not-close-the-task-band-drift-self-review_task-000001a2c98ba4554b7befc489b700000000.md) | the earlier report, read in full |
| [the done-prompt report of 2026-12-31 07-46](./2026-12-31_07-46_done-prompt-five-task-window-20261224-20261230-whole-TLD-gate-caddy-wedge-error-page-headers-drive-ingest-fixture-canary-bounced-turso-known-red-miniflux-gate-proof-paperless-apply-ai-workflow-full-status-self-review.md)                 | the full window report          |
| the seven passes between                                                                                                                                                                                                                                                                      | by what the ninth pass cites    |

**Provenance.** Sources: the ninth pass, read in full; the task record (one `tq show` dump, `~/.cache/tq-reverify-2027-01-01-tenth/show.txt`, 21:12:29); two `tq facts` queries with a control; the tree (`rg -n`, `sed -n`, `git diff --stat`, `git log`); the live host between 21:12 and 21:20; the kernel's journal for 20:50 to 20:57 and the pool unit's journal for 20:46 to 21:11; the go-taskqueue checkout at the deployed revision `8d611cb` (its working tree is at `895200ad`).

## a) FULLY DONE

**By citation.** The a) of the 07:46 report stands as re-read by the nine re-verifications: tasks A, B, C, D and E are landed. Each headline landing was re-grepped at `5b0cdeeea`; `git diff --stat 824561c92 5b0cdeeea` over the thirteen landing files of the ninth pass's table is empty, so nothing of the window moved since that pass read it.

| Landing                        | Read at `5b0cdeeea`                                                                                                                                                                                                                                             | Verdict |
| ------------------------------ | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ------- |
| A 1, the whole-TLD gate        | `modules/nixos/services/dns-blocker.nix:233`, `:844` (the option), `:1513` to `:1515` (the assertion); `scripts/lib/dns-blocker-single-label-gate.sh` present; `flake/parts/checks/dnsblockd-guards.nix:179` (the check), `:183` (the gate's path); six `dnssinglelabel` hits in `scripts/negative-test-lints.sh` | GREEN   |
| A 2, the TLS wedge check       | `modules/nixos/services/gatus-config.nix:606` to `:611` (the comment block that names "The TLS wedge"); the check's own lines `:613` and `:615` by citation of the ninth pass                                                                                | GREEN   |
| A 5, error-page headers        | `modules/nixos/services/caddy.nix:329` (`securityHeaderLines`), `:353` (`errorRouteHeaders`), used at `:370`, `:389`, `:416`                                                                                                                                 | GREEN   |
| B, canary and mail failures    | `flake/parts/checks/selftests.nix:1159` (`mail-relay-canary-selftest`)                                                                                                                                                                                         | GREEN   |
| C, drive-ingest legs 7d and 7e | `scripts/test-drive-paperless.sh:32`, `:34` (the two legs in the file's header), `:362` to `:373` (the body of leg 7d); nine `driveingest` hits in `scripts/negative-test-lints.sh`                                                                        | GREEN   |
| D, Miniflux gate proof         | `docs/services/miniflux.md:122` (the block's first line); `tests/test-miniflux.nix:188` (`ssoonly`), `:190` (`nooidc`)                                                                                                                                         | GREEN   |
| E, the workflow                | `modules/nixos/services/paperless.nix:290` (`llmUpstream`), `:63` (the URL it names), `:747` (the assertion); `platforms/nixos/system/configuration.nix:1137` (the `paperless-ai` client entry)                                                    | GREEN   |
| the two fixes of the key mint  | `modules/nixos/services/ai-meter.nix:474` (`pkgs.diffutils`), `:890` (`restartTriggers`)                                                                                                                                                                       | GREEN   |

**LIVE, read at 21:12 CET:** the host still runs generation 1110 (`/run/current-system` is `…-nixos-system-evo-x2-27.05.20261229.0a961f2`; the profile's newest link is `system-1110-link`). No deploy attempt since the one its own battery refused at 18:36:54 (`/var/log/systemnix-deploys/2027-01-01_18-22-19.log`, `deploy exited code=1 … after 875s`). The box: IO PSI some avg10 34.9 %, load 23.5, `MemAvailable` 72.5 GiB.

## b) PARTIALLY DONE

The queue was read at `5b0cdeeea` (`TODO_LIST.md`, 4315 lines, no change since `824561c92`). **Rows are named by title; the lines are those of `5b0cdeeea`.** The file lost one line between `00fd9ecd2` (4316 lines, where the ninth pass read it) and `824561c92` (4315), in the daemon's commit `65bc16c3e` of 20:35, so every row the ninth pass cites below its inserted row is one line lower here: its `:4300` is `:4299`.

1. **"ai-meter: a changed client list must re-run the key mint before the proxy restarts"** (`:4299`): `tests/test-ai-meter.nix` holds neither `restartTriggers` nor `diffutils` (0 hits). OPEN.
2. **"ai-meter-keys-mint: `cmp` is not on the mint's PATH"** (`:4300`): the persistent branch still reads `! cmp -s` at `modules/nixos/services/ai-meter.nix:508` and `:513`. OPEN.
3. **The rest read `- [ ]`:** the two deploy-gate legs of `deploy.sh` (`:4301`), the format and lint of task E's Nix files (`:4302`), the `paperlesswf` legs (`:4303`), the library twins of the window of 2026-12-23 to 2026-12-31 (`:4304`), gate A4 (`:4306`), the Caddy wedge issue (`:4307`), the bank-sync key message (`:4308`), the `restartTriggers` audit (`:4309`), the post-deploy leg (`:4310`), the drain budget (`:4311`) and the four tq rows (`:4312` to `:4315`), with row `:938`. OPEN; their files were not re-read (by citation of the ninth pass's b)).

No tick: the two `[x]` rows of this range (`:4298`, `:4305`) are the earlier passes' ticks, and nothing else of the window is done. This pass changed no code.

## c) NOT STARTED

By citation of the ninth pass's c); none of it was read in this pass either: the wedge check in the live Gatus configuration; B's canary timer (weekly, due 2027-01-04); the `DOMAIN_LANGUAGE` entry for `llmUpstream` and "AI suggestions"; the Caddy wedge upstream issue and the Caddy watchdog decision; the pool's verify gate, its preflight and its OOM deaths, which d) #1 adds to and a documentation pass cannot fix.

## d) TOTALLY FUCKED UP

### 1. The loop, seventeenth claim: the pool died a sixth time, six to eight minutes after the ninth pass's fill commit

- **The facts.** Fact 44512 at 21:10:00.760, `task.released`, reason `lease-expiry` (the ninth pass's run); fact 44513 at 21:10:00.856, `task.claimed` (`worker-760`, this run). The record (read 21:12:29): 17 `task.claimed`, 9 `task.released`, 7 `task.requeued`; `attempts: 0`, `maxAttempts: 3`, `status: running`.
- **The sixth death.** The kernel's journal (transport `kernel`, 20:50 to 20:57): at 20:53:45 the memory cgroup's OOM killer ended `nix`, pid 773399, `anon-rss:8023452kB`; at 20:55:42 a second `nix`, pid 897898, `anon-rss:7331416kB`. Both carry `CONSTRAINT_MEMCG`, and `oom_memcg` and `task_memcg` are `/system.slice/tq-agent-pool.service`. The unit: `Failed with result 'oom-kill'` at 20:55:42, after `34min 42.196s wall clock time, 8G memory peak, 4G memory swap peak, 10.6G read from disk, 6.1G written`.
- **Dead 14 min 18 s.** The restart was `Skipped due to 'exec-condition'` at 20:56:12 (`Wait for a quiet window; a refused run is free`); `Started` at 21:10:00.
- **The verify log was written again and cut again.** `~/.local/state/tq/logs/000001a2c98ba4554b7befc489b700000000.verify-failure.log`: 10,064 bytes, 119 lines, last written 20:53:46, one second after the first kill (1,941 bytes at 20:10, read by the ninth pass). It holds 48 `checking derivation checks.x86_64-linux…` lines and ends at `offsite-borg-mount-audit`: no error line, no verdict. The ninth pass's fill commit `ed2dedc0f` is of 20:46.
- **What no line says.** No line names the killed `nix` as this task's walk (time and cgroup say so; the fifth pass's caveat stands). One source read sharpened that caveat instead of settling it: at the deployed revision `8d611cb` the status executor hands its verify to `runVerify` through `withVerifyWrapper(agent.VerifyWrapper)` (`internal/executor/status.go:176`), so by the source the gate runs in a scope of its own under the user manager, while the kernel's lines put both killed processes in the pool's own memory cgroup. Which `nix` the kernel ended (this walk, a baseline probe, or another evaluation of the unit) is not named by any line this run read.

### 2. The in-repo half of the fix sits in an open row since October, and the ninth pass wrote that nothing in this repository can end the loop

- **The ninth pass's sentence.** "Nothing inside this repository can end it. Rows `:938`, `:4313`, `:4315` own the fixes."
- **Read at the deployed revision `8d611cb`.** `StatusPayload.Verify` carries the comment "Empty means the usual resolution: the repo's `.tq-verify` file, then auto-detection" (`internal/executor/status.go:65` to `:70`). This task's payload, as `tq show` prints it, has five keys (`repo`, `project`, `completed`, `require_clean`, `timeout_minutes`) and no `verify`, so its gate is this repository's `.tq-verify`. That file reads `nix flake check --no-build` (27 bytes, last touched by the daemon's `8be165e62` of 2026-09-09): the walk whose output fills the verify log of d) #1.
- **The open row.** "Unblock the dispatch verify gate: … AND/OR scope `.tq-verify` for docs-only diffs to a docs-safe command (check-todo-system + link check)" (`TODO_LIST.md:1731`, `[ready]`, its source the report of 2026-10-15 03-29) proposes exactly that change, for the agent dispatches of that month.
- **The corrected sentence.** Nothing inside a DOCUMENTATION-ONLY pass can end the loop. A `.tq-verify` that answers a docs-only diff with the docs-safe gates might: the status task would complete after a verify leg that fits the pool. That is unproven (no run has tried it; the mechanism is the walk's memory against the pool's 8G, as the kernel's lines show; and which gates a docs-only diff must still pass is its own question). `.tq-verify` is configuration, outside this pass's scope: reported here, not changed. No new row, because `:1731` is the row; f) #1 names it.

### 3. Failed units on the host, read at 21:19 (not diagnosed)

Five: `crm-alarm-projection-lag.service`, `health-dashboard-rediscover.service`, `inboxclean-sync.service`, `pim-sync.service` and `service-health-check.service`. `inboxclean-sync.service` is back: the ninth pass read four without it. Whether the sync's panic is fixed was not read, so its row is not ticked.

### 4. The pool's own death alert: nothing logged again

Between 20:46 and 21:11 the pool's journal holds no `worker-death` line. What the ingest API accepted at the start is the `worker-exhausted` alert of the projection worker (21:10:01, `status=200`). The row "tq: the pool's worker-death alert is not delivered when the pool comes back after a storm" (`:4315`) owns the ask; this reading adds one restart with no such line. No new row.

### 5. Documentation debt (by citation, not re-read)

The drain-budget row and the four tq rows still have no entry in any `docs/todo/*.md` library (the sixth to ninth passes' finding). `docs/todo/` is outside this prompt's scope list.

## e) WHAT WE SHOULD IMPROVE

1. **The tenth dispatch (recorded as the prompt asks).** One window, seventeen claims, ten reports including this one. The dedup grep held again; what fails is the close (d) #1).
2. **Nine passes missed row `:1731` (d) #2).** Lesson: a "nothing can end this" verdict is written only after the backlog is searched for the lever by its own vocabulary (here `.tq-verify`, `verify gate`, `docs-only`), never only by the loop's symptoms (`status task`, `done preflight`).
3. **Row numbers in prose rot, and now the cause is named.** One line left `TODO_LIST.md` in a daemon commit (`65bc16c3e`) and every row below it moved. Cite a row by its title and give the line as of a commit.
4. **Only a cancel costs nothing** until row `:1731` or rows `:4312` and `:4314` land: each claim is a full paid run whose verdict the pool loses, and each death ends every other agent run in the unit: six deaths since 17:00.
5. **Two small shapes of this run, for the next one.** (a) The lease was held by another session when this run started (`.tq/daemon-pause`, written 21:10 by the wise-import session): the skeleton was written under `~/.cache/tq-reverify-2027-01-01-tenth/`, outside the tree, and placed, committed and released in one command once the marker was gone (lease 21:15:28 to 21:17:58). (b) The first facts query of this run used an epoch literal one hour ahead (`--after 1798834860` is 21:21 CET) and answered 0; `date -d @1798831260` decoded the right one (20:21:00 CET). The trap the AGENTS.md rule names, caught by the decode it prescribes.

## f) UP TO 50 NEXT THINGS

Ordered by what ends the loop first; rows by title; no row was queued by this run.

1. **Row `:1731`** ("Unblock the dispatch verify gate … scope `.tq-verify` for docs-only diffs to a docs-safe command"): the in-repo half (d) #2), with the kernel lines of d) #1 as its evidence.
2. **Row `:938`** ("tq agent pool: an OOM kill of the pool unit ends every run in it, and each comes back as a repeat prompt") and **row `:4312`** ("tq: the pool's verify gate walks a docs-only report commit like a code change…"): the fix that ends the deaths.
3. **Row `:4314`** ("tq: the done preflight hands a re-fired `status` task to a paid agent run…").
4. **Row `:4313`** (the owner question of g) #1).
5. **Row `:4315`** (the pool's worker-death alert; d) #4 adds a restart with no such line).
6. Rows `:4299` and `:4300` (the pins of the two mint fixes), `:4309` (the `restartTriggers` audit), `:4310` (the post-deploy leg), `:4311` (the drain budget).
7. Row `:4301` (the two deploy-gate legs; generation 1110).
8. Rows `:4302`, `:4303`, `:4304` (format and lint of task E's Nix files; the `paperlesswf` legs; the library twins).
9. The five failed units of d) #3: read each once and name the row that owns it, `inboxclean-sync` first (it left the failed set and came back).
10. By citation of the earlier passes' f): the live Gatus wedge check, the CI deploy key, the Observable imports push, the polkit owner part, the relay question, E item 4, the `DOMAIN_LANGUAGE` entry; library twins for the tq rows.

## g) UP TO 3 QUESTIONS

1. **Shall the status task of this window be cancelled by hand now?** The queue holds the question in its row "The status task of the five-task window of 2026-12-24 to 2026-12-30 … dismiss it, or leave it open as the test case for the pool's close" (`:4313`), unchanged and not asked twice. This pass's recommendation stays a plain yes. If the fix is to be proven on a live status task, the task to keep is one minted after row `:1731` or rows `:4312` and `:4314` land, not this one.
2. **Shall row `:1731` go before the tq fixes?** It changes this repository alone and moves the gate of every dispatch; whether a docs-only diff may be verified by the docs-safe gates alone is the owner's call. The row exists and is `[ready]`, so no second, blocked item is appended for it.
3. By citation, unchanged and not re-asked: gate A4 (row `:4306`) and the Caddy TLS wedge issue (row `:4307`).

## h) BAND DRIFT

**None recorded.** Read fresh at 21:12: `tq facts --after 0 --type task.reprioritized` answers `(0 facts)`; the control `--type task.dead-lettered` answers facts (10,085 lines, the first of 2026-09-11), so the query ran. No priority of the window moved in the journal's record; this is the tenth pass that reads the same. The pool's harvest line at its start (21:10:01) says why: `skipped reason=blocked count=577` with "owner ruling required (enable `prioritize = true` in the deployed tq-pool.conf vs accept a manual `tq reprioritize` cadence)".

## Docs-health log

- **This report**, filled in place over the skeleton `c5cbd224e` under the daemon-pause lease, as a second commit carrying the same footer. The skeleton's "two minutes" was corrected to "six to eight minutes" in the title and in d) #1.
- **`docs/status/README.md`:** the index entry of this report.
- **`TODO_LIST.md`:** not edited. No row appended: every finding of this pass has a row (`:1731`, `:938`, `:4311` to `:4315`), and no row of the window landed since the ninth pass read it. No tick.
- **Not edited, on purpose:** `CHANGELOG.md`, `FEATURES.md`, the root `README.md`, `ROADMAP.md`, `AGENTS.md`, `docs/DOMAIN_LANGUAGE.md`, `docs/todo/`: nothing of this window changed since the ninth pass, this pass changed no code, and `docs/todo/services.md` carries another session's uncommitted edit. The lesson of e) #2 lives here and in row `:1731`.
- **Not archived:** no report moved to `docs/status/archived/` (the window keeps open follow-up rows).

## Self-review

- **Claims and their evidence.** Every file:line of a) and b) was read at `5b0cdeeea`; the LIVE lines on the host between 21:12 and 21:20; the journal figures from one `tq show` dump and two `tq facts` queries with a control; the kernel's and the unit's lines from journal reads bounded by time; the verify resolution and the wrapper call from the go-taskqueue source at the deployed revision `8d611cb`.
- **Not verified by this run:** the eight reports before the ninth beyond what it cites; the three closeouts; the VM tests and negative legs (none rebuilt); that the two killed `nix` processes are this task's verify walks; that a scoped `.tq-verify` would complete a status task (no run tried it); the five failed units; whether the pool's sixth death reached its page; that the version string of the deployed binary names the revision it was built from (read as given); what removed one line of `TODO_LIST.md` in `65bc16c3e`.
- **A claim this report makes that a reviewer should check first:** that the status executor's verify leg takes its command from this repository's `.tq-verify`. It rests on the struct's comment (`status.go:65` to `:70`) and on the resolver's documented order (`agent.go:1677`, `verifyFor`) at `8d611cb`, and on one task's printed payload, not on a run.
- **What this run would do differently:** the skeleton's title carried the eighth pass's interval before the kernel's lines were read against the ninth pass's commit time. A skeleton states only what the dispatch text and the clock say.

_Attribution:_ written by the status reporter of the done prompt (task `000001a2c98ba4554b7befc489b700000000`), one session, 2027-01-01 21:10 to about 21:30 CET.
