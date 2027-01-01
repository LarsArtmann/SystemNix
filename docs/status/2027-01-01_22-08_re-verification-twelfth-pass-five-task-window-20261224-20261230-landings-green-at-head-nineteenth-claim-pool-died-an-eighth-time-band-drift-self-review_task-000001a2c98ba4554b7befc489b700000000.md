# Re-verification (twelfth pass) of the done prompt over the five-task window of 2026-12-24 to 2026-12-30: every landing green at HEAD, the nineteenth claim, the pool's eighth death after the 21-42 report's fill commit, the journal read by sequence number — band drift, self-review

**Created:** 2027-01-01 22-08 CET (skeleton `2c8b20ad6` on `bb69cbdd2`, author time 22:08:47; the commit command returned after 115 s) · the status reporter of the queue's done prompt (task `000001a2c98ba4554b7befc489b700000000`), its nineteenth claim (`worker-41063`, claimed 22:02:31.873 CET, fact 44549 of the task record) · filled in place by the same run after 22-14 CET; the tree was read at `bb69cbdd2` between 22:05 and 22:07, and `2c8b20ad6` adds the skeleton alone.

> **Read this first on a resume.** This file was committed as a skeleton at `2c8b20ad6` and is filled: no placeholder remains.

| Earlier report                                                                                                                                                                                                                                                                       | Role                                                     |
| ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ | -------------------------------------------------------- |
| [the eleventh re-verification, written at 21-42](./2027-01-01_21-42_re-verification-eleventh-pass-five-task-window-20261224-20261230-landings-green-at-head-pool-died-a-seventh-time-worker-death-alert-failed-band-drift-self-review_task-000001a2c98ba4554b7befc489b700000000.md) | the earlier report, read in full                        |
| [the done-prompt report of 2026-12-31 07-46](./2026-12-31_07-46_done-prompt-five-task-window-20261224-20261230-whole-TLD-gate-caddy-wedge-error-page-headers-drive-ingest-fixture-canary-bounced-turso-known-red-miniflux-gate-proof-paperless-apply-ai-workflow-full-status-self-review.md) | the full window report (not opened in this re-verification) |
| the nine re-verifications between                                                                                                                                                                                                                                                    | by what the 21-42 report cites                           |

**Provenance.** Sources: the 21-42 report, read in full; the task record (one `tq show` dump, 423 lines, `~/.cache/tq-reverify-2027-01-01-twelfth/show.txt`, 22:05); five `tq facts` queries by sequence number and type (22:06) and two over the whole journal; the tree (`rg -n`, `sed -n`, `git diff --stat`, `git log`); the live host between 22:05 and 22:07; the kernel's journal since 21:45 and the pool unit's journal since 21:38; `ss -ltnp` and `/proc/<pid>` of two processes.

**Why a twelfth re-verification and not a twelfth full report.** The dispatch-time window dedup found eleven reports of this task set under `docs/status/` (one full, ten re-verifications). Sections a) to c) are satisfied by citation; this re-verification re-grepped the headline landings at HEAD, re-read the live state, read the pool's eighth death from the kernel's and the unit's lines, and read band drift fresh. Three things are new. The pool died again after the 21-42 report's own fill commit (d) #1). That death's alert was accepted by the ingest API, where the seventh death's had failed (d) #2). And the journal was read by sequence number for the first time, which settles the 21-42 report's claim about the flag (d) #4 and h)).

## a) FULLY DONE

**By citation.** The a) of the 07-46 report stands as re-read by the eleven re-verifications: tasks A, B, C, D and E are landed. Each headline landing was re-grepped at `bb69cbdd2`; `git diff --stat 94c8e9501 bb69cbdd2` over the thirteen landing files of the 21-42 report's table, `tests/test-ai-meter.nix` and `TODO_LIST.md` is empty. When this run began the whole-tree diff since `94c8e9501` was seven files, none of them a landing file: two runbooks (`docs/services/bank-sync.md`, `docs/services/journal.md`), one line of `docs/todo/services.md`, three status reports and the index. Nothing of the window moved since the 21-42 report read it.

| Landing                        | Read at `bb69cbdd2`                                                                                                                                                                                                                                                                                      | Verdict |
| ------------------------------ | -------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ------- |
| A 1, the whole-TLD gate        | `modules/nixos/services/dns-blocker.nix:232` and `:233` (the allowlist file), `:292` and `:293` (the gate's call), `:844` (the option), `:1513` (the assertion); `scripts/lib/dns-blocker-single-label-gate.sh` present; `flake/parts/checks/dnsblockd-guards.nix:179` (the check), `:183` (the gate's path), `:214` (the message that the mapping no longer carries the gate), `:217` and `:218` (both hosts keep one list); six `dnssinglelabel` hits in `scripts/negative-test-lints.sh` | GREEN   |
| A 2, the TLS wedge check       | `modules/nixos/services/gatus-config.nix:606` and `:607` (the comment block that names "The TLS wedge"), `:613` (the check's name), `:623` (the alert text)                                                                                                                                               | GREEN   |
| A 5, error-page headers        | `modules/nixos/services/caddy.nix:329` (`securityHeaderLines`), `:353` and `:355` (`errorRouteHeaders`), used at `:370`, `:389`, `:416`                                                                                                                                                                 | GREEN   |
| B, canary and mail failures    | `flake/parts/checks/selftests.nix:1159` (`mail-relay-canary-selftest`)                                                                                                                                                                                                                                  | GREEN   |
| C, drive-ingest legs 7d and 7e | `scripts/test-drive-paperless.sh:32` and `:34` (the two legs in the file's header), `:362` (leg 7d's run), `:371` (its exit assertion); nine `driveingest` hits in `scripts/negative-test-lints.sh`                                                                                                     | GREEN   |
| D, Miniflux gate proof         | `docs/services/miniflux.md:122` (the block's first line), `:248` (step 5); `tests/test-miniflux.nix:188` (`ssoonly`), `:190` (`nooidc`)                                                                                                                                                                 | GREEN   |
| E, the workflow                | `modules/nixos/services/paperless.nix:290` (`llmUpstream`), `:63` (the URL it names), `:747` to `:750` (the first assertion and its message); `platforms/nixos/system/configuration.nix:1137` (the `paperless-ai` client entry)                                                                            | GREEN   |
| the two fixes of the key mint  | `modules/nixos/services/ai-meter.nix:474` (`pkgs.diffutils`), `:890` (`restartTriggers`)                                                                                                                                                                                                                 | GREEN   |

**LIVE, read at 22:05 CET:** the host still runs generation 1110 (`/run/current-system` is `…-nixos-system-evo-x2-27.05.20261229.0a961f2`; the profile's newest link is `system-1110-link`). No deploy attempt since the one its own battery refused at 18:36:54 (`/var/log/systemnix-deploys/2027-01-01_18-22-19.log`, `deploy exited code=1 … after 875s`). The box: IO PSI some avg10 22.22 %, load 14.29, `MemAvailable` 79,098,392 kB.

## b) PARTIALLY DONE

The queue was read at `bb69cbdd2`: `TODO_LIST.md`, 4315 lines, its last commit `65bc16c3e` of 20:35, the same state the 21-42 report read. **Rows are named by title; the lines are those of `bb69cbdd2`.**

1. **"ai-meter: a changed client list must re-run the key mint before the proxy restarts"** (`:4299`): `tests/test-ai-meter.nix` holds neither `restartTriggers` nor `diffutils` (0 hits, re-grepped). OPEN.
2. **"ai-meter-keys-mint: `cmp` is not on the mint's PATH"** (`:4300`): the persistent branch still reads `! cmp -s` at `modules/nixos/services/ai-meter.nix:508` and `:513` (re-grepped). OPEN.
3. **Re-read by line, all `- [ ]`:** `:938` and `:1731` (both `[ready]`), `:3770` (`[blocked:user]`), `:4299` to `:4304`, `:4306` to `:4315`. `:4298` and `:4305` read `- [x]`. **The rest by citation of the 21-42 report's b)**: the two deploy-gate legs of `deploy.sh` (`:4301`), the format and lint of task E's Nix files (`:4302`), the `paperlesswf` legs (`:4303`), the library twins (`:4304`), gate A4 (`:4306`), the Caddy wedge issue (`:4307`), the bank-sync message (`:4308`), the `restartTriggers` audit (`:4309`), the post-deploy leg (`:4310`) and the drain budget (`:4311`); their files were not re-read.

No tick: nothing of the window landed since the 21-42 report, and this re-verification changed no code.

## c) NOT STARTED

By citation of the 21-42 report's c); none of it was read here either: the wedge check in the live Gatus configuration; B's canary timer (weekly, due 2027-01-04); the `DOMAIN_LANGUAGE` entry for `llmUpstream` and "AI suggestions"; the Caddy wedge upstream issue and the Caddy watchdog decision; the pool's verify gate, its preflight and its OOM deaths, which d) #1 adds to and a documentation run cannot fix. No deploy has been attempted since 18:36:54, so the mint fixes and the wedge check are still not live.

## d) TOTALLY FUCKED UP

### 1. The loop, nineteenth claim: the pool died an eighth time, under five minutes after the 21-42 report's fill commit

- **The facts.** Fact 44548 at 22:02:31.873, `task.released`, owner `worker-80954` (the 21-42 report's run), reason `lease-expiry` (the record's `detail` field, decoded: `effect` unknown, reason `lease-expiry`); fact 44549 in the same millisecond, `task.claimed`, owner `worker-41063` (this run). The record (read 22:05): 19 `task.claimed`, 11 `task.released`, 0 `task.completed` (the 21-42 report read 18 and 10); priority band `backlog`, current 0; the lease of this run was to end at 22:10:01 CET, seven and a half minutes after the claim. Twenty-one commits on master carried this task's footer before this run (counted with `git log --grep`), the skeleton of this report is the twenty-second.
- **The eighth death.** The kernel's journal (transport `kernel`): at 21:56:06 the memory cgroup's OOM killer ended `nix`, pid 3670055, `anon-rss:7246636kB`; at 21:57:51 a second `nix`, pid 3746247, `anon-rss:8151540kB`. The unit: `Main process exited, code=killed, status=9/KILL` and `Failed with result 'oom-kill'` at 21:57:51. That incarnation ran from 21:38:00 (19 min 51 s).
- **Dead 1 min 9 s.** The restart was `Skipped due to 'exec-condition'` at 21:58:21; `Started` at 21:59:00 (`3 agent(s) over CV,SystemNix,go-taskqueue (… verify enforced)`). This run was claimed 3 min 31 s after that start.
- **The verify log was written again and cut again.** `~/.local/state/tq/logs/000001a2c98ba4554b7befc489b700000000.verify-failure.log`: 3,150 bytes, 33 lines, 6 `checking derivation checks.x86_64-linux…` lines, last written 21:56:07, one second after the first kill (4,051 bytes, 46 lines, 13 checks, read by the 21-42 report). It was rewritten after the 21-42 report's fill commit `bb69cbdd2` (author time 21:51:28) and ends at `checking derivation checks.x86_64-linux.nsfw-classifier...`: no error line, no verdict. Six checks in under five minutes, against the pool's 8G; when the walk began was not read.
- **The cgroup at 22:05.** `memory.events`: `oom 31`, `oom_kill 18` (the 21-42 report read 29 and 16: two kills since). `memory.current` 611,037,184 of `memory.max` 8,589,934,592, six minutes after the restart.
- **The journal since the 21-42 report's claim** (seq above 44521, read 22:06), all tasks: 15 `task.claimed`, 4 `task.released`, 9 `task.requeued`, 3 `task.completed`. Which tasks the nine requeues belong to was not read.
- **What no line says.** Which `nix` the kernel ended: this task's walk, a baseline probe, or another evaluation of the unit. Time and cgroup say this task's walk; the 21-42 report's caveat stands.
- **Forward.** When this run exits, its own verify walk starts in the same cgroup. By the record of the eight deaths it is ended by the kernel and ends the pool with it, unless the tree or the gate changed in between. This run changed neither.

### 2. The eighth death's alert was accepted; the seventh death's had failed

- At 21:59:00, the second of the restart: `tq: agent-pool: dead-pool detection: alert after 3 all-repo scan-failed tick(s)`; at 21:59:01 `papdashboard ingest accepted event=alert.triggered status=200 idempotencyKey=go-taskqueue-worker-exhausted-1798837141`. The key's number decodes to 2027-01-01 21:59:01 CET (`date -d @`, read back in this run).
- Since 21:58 no `worker-death alert failed` line exists; the seventh death's restart (21:38:16) logged one, and the sixth's logged none (the 21-42 report, d) #2 and #4). So of the three restarts read since the sixth death, one alert failed on the ingest API's timeout and one was accepted with 200. What the dashboard did with the accepted event was not read. The row "tq: the pool's worker-death alert is not delivered when the pool comes back after a storm" (`:4315`) keeps its one failed POST as evidence and gains one delivered instance; no new row.

### 3. The dead run's server still listens on every interface, and a second left-over came and went

- **Read at 22:05.** pid 1474095, `go run ./cmd/cv serve`, and its child pid 1949861, `/tmp/go-build3860039941/b001/exe/cv serve`; both in `/system.slice/tq-agent-pool.service`; `ss -ltnp`: pid 1949861 holds `LISTEN *:8093`. The 21-42 report left `8093` in `lib/ports.nix` unread: it is not there (0 hits), so the port is no registered one.
- **systemd's own lines.** At 21:57:51: `Unit process 1474095 (go) remains running after unit stopped` (the same for 1949861), and for the first time `Unit process 3605271 (crush) remains running after unit stopped`: an agent run of another task that outlived the pool's eighth death. That process was gone at 22:06; whether its task completed, was requeued or lost its run was not read. At 21:59:00: `Found left-over process 1474095 (go) in control group while starting unit. Ignoring.`
- **Why they live.** `KillMode=process`, `OOMPolicy=stop` (the 21-42 report, d) #3; deliberate, `docs/services/tq.md`). The row "Reap the orphaned counterkey dev DBs from the tq-agent-pool cgroup + rule on the deploy-stop orphan class (KillMode=process)" (`TODO_LIST.md:3770`, `[blocked:user]`) owns the class; this is its third instance read today, the second with a listening socket. Nothing was stopped.

### 4. The journal read by sequence number: the 21-42 report's claim holds

`tq facts --after 44521 --type task.released` (the seq of the 21-42 report's claim) answers 4 facts, where the epoch queries of the tenth and eleventh re-verifications answered `(0 facts)` for every window; `--after 0 --type task.claimed` answers 18,616 (18,609 at 21:46). The flag is a sequence number, as its help line says. The window of this re-verification is seq above 44521.

### 5. Failed units on the host, read at 22:05 (not diagnosed)

Five: `crm-alarm-projection-lag.service`, `health-dashboard-rediscover.service`, `inboxclean-sync.service`, `pim-sync.service` and `service-health-check.service`. `inboxclean-sync.service` is back in the set: the 21-42 report read it out at 21:44. Whether it succeeded a run in between was not read, so its row is not ticked.

### 6. Documentation debt (by citation, not re-read)

The drain-budget row and the four tq rows still have no entry in any `docs/todo/*.md` library (the sixth to eleventh re-verifications' finding). `docs/todo/` is outside this prompt's scope list.

## e) WHAT WE SHOULD IMPROVE

1. **The twelfth dispatch (recorded as the prompt asks).** One window, nineteen claims, twelve reports including this one. The dedup grep held again; what fails is the close (d) #1).
2. **The journal window is `-after <seq>`, and this time it was proven, not only stated.** The tenth and eleventh re-verifications' epoch queries were empty for every window; the seq query of d) #4 answers. Rule: read `--help` before the first query of an unfamiliar flag, and let a control differ from the query in the type alone.
3. **Row `:1731` stays the in-repo lever, and the recommendation stays a plain yes to a cancel by hand (g) #1).** One more claim now costs two things: a run whose verdict the pool loses, and a pool death that ends the other agent runs in the unit, eight since 17:00.
4. **A deadman is read back before it is called armed.** This run's skeleton armed one with the store bash and one timer was listed; the fill armed another the same way. The eleventh re-verification's had been refused and reported armed (its e) #3).
5. **`KillMode=process` cuts both ways (d) #3).** It keeps in-flight agents alive through a stop, and it keeps whatever they started: a dead run's server on `*:8093`. The row of the orphan class is `[blocked:user]`; nothing in a status run moves it.

## f) UP TO 50 NEXT THINGS

Ordered by what ends the loop first; rows by title; no row was queued by this run.

1. **Row `:1731`** ("Unblock the dispatch verify gate … scope `.tq-verify` for docs-only diffs to a docs-safe command"): the in-repo half, with the kernel lines of d) #1 as its evidence.
2. **Row `:938`** ("tq agent pool: an OOM kill of the pool unit ends every run in it…") and **row `:4312`** ("tq: the pool's verify gate walks a docs-only report commit like a code change…"): the fix that ends the deaths.
3. **Row `:4314`** ("tq: the done preflight hands a re-fired `status` task to a paid agent run…").
4. **Row `:4313`** (the owner question of g) #1).
5. **Row `:4315`** (the pool's worker-death alert; d) #2 adds one delivered instance beside the failed one).
6. **Row `:3770`** (the orphan class of the pool's cgroup; d) #3 adds a third instance and a second left-over kind).
7. Rows `:4299` and `:4300` (the pins of the two mint fixes), `:4309` (the `restartTriggers` audit), `:4310` (the post-deploy leg), `:4311` (the drain budget).
8. Row `:4301` (the two deploy-gate legs; generation 1110).
9. Rows `:4302`, `:4303`, `:4304` (format and lint of task E's Nix files; the `paperlesswf` legs; the library twins).
10. The five failed units of d) #5: read each once and name the row that owns it, `inboxclean-sync` first (it left the failed set at 21:44 and is back at 22:05).
11. By citation of the earlier reports' f): the live Gatus wedge check, the CI deploy key, the Observable imports push, the polkit owner part, the relay question, E item 4, the `DOMAIN_LANGUAGE` entry; library twins for the tq rows.

## g) UP TO 3 QUESTIONS

1. **Shall the status task of this window be cancelled by hand now?** The queue holds the question in its row "The status task of the five-task window of 2026-12-24 to 2026-12-30 … dismiss it, or leave it open as the test case for the pool's close" (`:4313`), unchanged and not asked twice. That row's text still counts four reports and eleven claims; there are twelve reports and nineteen claims now. This re-verification's recommendation stays a plain yes. If the fix is to be proven on a live status task, the task to keep is one minted after row `:1731` or rows `:4312` and `:4314` land, not this one.
2. **Shall row `:1731` go before the tq fixes?** It changes this repository alone and moves the gate of every dispatch; whether a docs-only diff may be verified by the docs-safe gates alone is the owner's call. The row exists and is `[ready]`, so no second, blocked item is appended for it.
3. By citation, unchanged and not re-asked: gate A4 (row `:4306`) and the Caddy TLS wedge issue (row `:4307`).

## h) BAND DRIFT

**None recorded.** Read fresh at 22:05 and 22:06: `tq facts --after 0 --type task.reprioritized` answers `(0 facts)` over the whole journal; the control is `--after 0 --type task.claimed`, the same form with another type, which answers `(18616 facts)`, so the query ran and the journal is there. The window since the 21-42 report's claim (seq above 44521) holds 0 `task.reprioritized` beside 15 `task.claimed`, 4 `task.released`, 9 `task.requeued` and 3 `task.completed`, the control that shares the window. The pool's harvest at its start (21:59:00) was not read this time. No priority of the window moved in the journal's record; this is the twelfth report that reads the same.

## Docs-health log

- **This report**, filled in place over the skeleton `2c8b20ad6`, as a second commit carrying the same footer. The prompt allows an amend; a second commit was chosen because the tree is shared and an amend after a foreign commit rewrites that commit.
- **`docs/status/README.md`:** the index entry of this report, prepended as the file's convention is.
- **`TODO_LIST.md`:** not edited. No row appended: each finding of this re-verification has a row (`:1731`, `:3770`, `:938`, `:4311` to `:4315`), and no row of the window landed since the 21-42 report read it. No tick.
- **Not edited, on purpose:** `CHANGELOG.md`, `FEATURES.md`, the root `README.md`, `ROADMAP.md`, `AGENTS.md`, `docs/DOMAIN_LANGUAGE.md`, `docs/todo/`: the landing files and `TODO_LIST.md` are byte-identical since `94c8e9501`, this run changed no code, and the lesson of e) #2 is already written in the 21-42 report.
- **Not archived:** no report moved to `docs/status/archived/` (the window keeps open follow-up rows). The docs-health skill was loaded (its `SKILL.md`, the mode table); this run is a VERIFY over the window's living docs, by citation of the eleven earlier reports, and it re-opened no report besides the 21-42 report.

## Self-review

- **Claims and their evidence.** Every file:line of a) and b) was read at `bb69cbdd2`; the LIVE lines on the host between 22:05 and 22:07; the journal figures from one `tq show` dump and seven `tq facts` queries; the kernel's and the unit's lines from journal reads bounded by time; the two processes from `/proc/<pid>/cgroup`, `/proc/<pid>/cmdline` and `ss -ltnp`.
- **Not verified by this run:** the nine other re-verifications and the 07-46 report beyond what the 21-42 report cites; the three closeouts; the VM tests and negative legs (none rebuilt); that the two killed `nix` processes are this task's verify walks; what the dashboard did with the accepted alert; which tasks the nine `task.requeued` facts since seq 44521 belong to and what became of the run behind pid 3605271; the five failed units; which row of `docs/todo/services.md` another session changed since `94c8e9501`; whether a scoped `.tq-verify` would complete a status task.
- **A claim this report makes that a reviewer should check first:** that the alert accepted at 21:59:01 is the worker-death alert. It rests on the prefix of its idempotency key (`go-taskqueue-worker-exhausted-`) and on the key's number decoding to that second; no line of 21:59 names `worker-death`.
- **What this run would do differently:** nothing in the order of the work; the lease, the skeleton, the read-back of the deadman and the seq window each cost one step and each held.

_Attribution:_ written by the status reporter of the done prompt (task `000001a2c98ba4554b7befc489b700000000`), one session, 2027-01-01 22:02 to about 22-20 CET.
