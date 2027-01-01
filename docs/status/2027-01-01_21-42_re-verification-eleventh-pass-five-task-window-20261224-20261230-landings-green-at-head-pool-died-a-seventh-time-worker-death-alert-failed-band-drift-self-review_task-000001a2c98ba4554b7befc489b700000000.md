# Re-verification (eleventh pass) of the done prompt over the five-task window of 2026-12-24 to 2026-12-30: every landing green at HEAD, the eighteenth claim, the pool's seventh death fifteen minutes after the tenth pass's fill commit, that death's worker-death alert fired and failed, and the facts flag two passes read as an epoch — band drift, self-review

**Created:** 2027-01-01 21-42 CET (skeleton `7556fcb83`, author and committer time 21:42:50, placed on `94c8e9501`; the commit command returned after 119 s) · the status reporter of the queue's done prompt (task `000001a2c98ba4554b7befc489b700000000`), its eighteenth claim (`worker-80954`, claimed 21:38:46.156 CET, 42 ms after the `lease-expiry` release of the tenth pass's run and 46 s after the pool's `Started`; facts 44520 and 44521 of the task record) · filled in place from 21:50 CET · the tree was read at `94c8e9501` between 21:40 and 21:48; `7556fcb83` adds the skeleton alone.

> **Read this first on a resume.** This file was committed as a skeleton at `7556fcb83` and is filled: no placeholder remains.

**Why an eleventh pass and not an eleventh full report.** The dispatch-time window dedup found ten reports of this task set under `docs/status/` (one full, nine re-verifications). Sections a) to c) are satisfied by citation; this pass re-grepped the headline landings at HEAD, re-read the live state, read the pool's seventh death from the kernel's and the unit's lines, and read band drift fresh. Four things are new. The pool died again after the tenth pass's own fill commit (d) #1). That death's worker-death alert was tried and failed on the ingest API, the second logged instance of an open row (d) #2). A server of a dead agent run is still listening on every interface inside the pool's cgroup (d) #3). And `tq facts -after` takes a sequence number, not an epoch: the empty journal answers of the tenth pass and of this pass's first query were a unit error (d) #4 and e) #2).

| Earlier report                                                                                                                                                                                                                                                                                | Role                                           |
| -------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ---------------------------------------------- |
| [the re-verification of 21-15, the tenth pass](./2027-01-01_21-15_re-verification-tenth-pass-five-task-window-20261224-20261230-landings-green-at-head-seventeenth-claim-pool-died-a-sixth-time-band-drift-self-review_task-000001a2c98ba4554b7befc489b700000000.md) | the earlier report, read in full               |
| [the done-prompt report of 2026-12-31 07-46](./2026-12-31_07-46_done-prompt-five-task-window-20261224-20261230-whole-TLD-gate-caddy-wedge-error-page-headers-drive-ingest-fixture-canary-bounced-turso-known-red-miniflux-gate-proof-paperless-apply-ai-workflow-full-status-self-review.md)                 | the full window report (not opened this pass)  |
| the eight passes between                                                                                                                                                                                                                                                                      | by what the tenth pass cites                   |

**Provenance.** Sources: the tenth pass, read in full; the task record (one `tq show` dump, 408 lines, `~/.cache/tq-reverify-2027-01-01-eleventh/show.txt`, 21:40); `tq facts --help` and three `tq facts` queries by type; the tree (`rg -n`, `sed -n`, `git diff --stat`, `git log`); the live host between 21:40 and 21:48; the kernel's journal for 21:09 to 21:40 and the pool unit's journal for 21:28 to 21:48; `/proc/<pid>` of two processes and `ss -ltnp`; the unit's properties from `systemctl show`.

## a) FULLY DONE

**By citation.** The a) of the 07:46 report stands as re-read by the ten re-verifications: tasks A, B, C, D and E are landed. Each headline landing was re-grepped at `94c8e9501`; `git diff --stat 5b0cdeeea 94c8e9501` over the thirteen landing files of the tenth pass's table, `tests/test-ai-meter.nix` and `TODO_LIST.md` is empty, so nothing of the window moved since that pass read it.

| Landing                        | Read at `94c8e9501`                                                                                                                                                                                                                                                       | Verdict |
| ------------------------------ | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ------- |
| A 1, the whole-TLD gate        | `modules/nixos/services/dns-blocker.nix:233`, `:844` (the option), `:1513` and `:1515` (the assertion); `scripts/lib/dns-blocker-single-label-gate.sh` present; `flake/parts/checks/dnsblockd-guards.nix:179` (the check), `:183` (the gate's path), `:214` (the message that the mapping no longer carries the gate); six `dnssinglelabel` hits in `scripts/negative-test-lints.sh` | GREEN   |
| A 2, the TLS wedge check       | `modules/nixos/services/gatus-config.nix:606` and `:607` (the comment block that names "The TLS wedge"), `:623` (the alert text)                                                                                                                                           | GREEN   |
| A 5, error-page headers        | `modules/nixos/services/caddy.nix:329` (`securityHeaderLines`), `:353` (`errorRouteHeaders`), used at `:370`, `:389`, `:416`                                                                                                                                               | GREEN   |
| B, canary and mail failures    | `flake/parts/checks/selftests.nix:1159` (`mail-relay-canary-selftest`)                                                                                                                                                                                                     | GREEN   |
| C, drive-ingest legs 7d and 7e | `scripts/test-drive-paperless.sh:32`, `:34` (the two legs in the file's header); nine `driveingest` hits in `scripts/negative-test-lints.sh`                                                                                                                              | GREEN   |
| D, Miniflux gate proof         | `docs/services/miniflux.md:122` (the block's first line); `tests/test-miniflux.nix:188` (`ssoonly`), `:190` (`nooidc`)                                                                                                                                                    | GREEN   |
| E, the workflow                | `modules/nixos/services/paperless.nix:290` (`llmUpstream`), `:63` (the URL it names), `:747` (the assertion); `platforms/nixos/system/configuration.nix:1137` (the `paperless-ai` client entry)                                                                             | GREEN   |
| the two fixes of the key mint  | `modules/nixos/services/ai-meter.nix:474` (`pkgs.diffutils`), `:890` (`restartTriggers`)                                                                                                                                                                                  | GREEN   |

**LIVE, read at 21:40 CET:** the host still runs generation 1110 (`/run/current-system` is `…-nixos-system-evo-x2-27.05.20261229.0a961f2`; the profile's newest link is `system-1110-link`). No deploy attempt since the one its own battery refused at 18:36:54 (`/var/log/systemnix-deploys/2027-01-01_18-22-19.log`, `deploy exited code=1 … after 875s`). The box: IO PSI some avg10 31.4 %, load 21.7, `MemAvailable` 77,994,188 kB.

## b) PARTIALLY DONE

The queue was read at `94c8e9501`: `TODO_LIST.md`, 4315 lines, its last commit `65bc16c3e` of 20:35, byte-identical to what the tenth pass read (the diff since `5b0cdeeea` is empty). **Rows are named by title; the lines are those of `94c8e9501`**, which are the tenth pass's.

1. **"ai-meter: a changed client list must re-run the key mint before the proxy restarts"** (`:4299`): `tests/test-ai-meter.nix` holds neither `restartTriggers` nor `diffutils` (0 hits). OPEN.
2. **"ai-meter-keys-mint: `cmp` is not on the mint's PATH"** (`:4300`): the persistent branch still reads `! cmp -s` at `modules/nixos/services/ai-meter.nix:508` and `:513`. OPEN.
3. **Re-read by grep, all `- [ ]`:** "tq agent pool: an OOM kill of the pool unit ends every run in it…" (`:938`, `[ready]`), "Unblock the dispatch verify gate: … scope `.tq-verify` for docs-only diffs to a docs-safe command" (`:1731`, `[ready]`), and the four tq rows (`:4312` to `:4315`). **The rest by citation of the tenth pass's b):** the two deploy-gate legs of `deploy.sh` (`:4301`), the format and lint of task E's Nix files (`:4302`), the `paperlesswf` legs (`:4303`), the library twins (`:4304`), gate A4 (`:4306`), the Caddy wedge issue (`:4307`), the bank-sync key message (`:4308`), the `restartTriggers` audit (`:4309`), the post-deploy leg (`:4310`) and the drain budget (`:4311`); their files were not re-read.

No tick: nothing of the window landed since the tenth pass, and this pass changed no code.

## c) NOT STARTED

By citation of the tenth pass's c); none of it was read in this pass either: the wedge check in the live Gatus configuration; B's canary timer (weekly, due 2027-01-04); the `DOMAIN_LANGUAGE` entry for `llmUpstream` and "AI suggestions"; the Caddy wedge upstream issue and the Caddy watchdog decision; the pool's verify gate, its preflight and its OOM deaths, which d) #1 adds to and a documentation pass cannot fix. No deploy has been attempted since 18:36:54, so the mint fixes and the wedge check are still not live.

## d) TOTALLY FUCKED UP

### 1. The loop, eighteenth claim: the pool died a seventh time, fifteen minutes after the tenth pass's fill commit

- **The facts.** Fact 44520 at 21:38:46.114, `task.released`, owner `worker-760` (the tenth pass's run), reason `lease-expiry`; fact 44521 at 21:38:46.156, `task.claimed`, owner `worker-80954` (this run). The record (read 21:40): 18 `task.claimed`, 10 `task.released`, 7 `task.requeued`, counted by type (the tenth pass read 17, 9 and 7); `attempts: 0`, `maxAttempts: 3`, `status: running`.
- **The seventh death.** The kernel's journal (transport `kernel`): at 21:33:05 the memory cgroup's OOM killer ended `nix`, pid 2567090, `anon-rss:8123284kB`; at 21:34:44 a second `nix`, pid 2637947, `anon-rss:7300104kB`. Both carry `CONSTRAINT_MEMCG`, and `oom_memcg` and `task_memcg` are `/system.slice/tq-agent-pool.service`. The unit: `Main process exited, code=killed, status=9/KILL` and `Failed with result 'oom-kill'` at 21:34:44, after `24min 43.946s wall clock time, 8G memory peak, 4G memory swap peak, 4.7G read from disk, 3.7G written to disk`. That incarnation ran from 21:10:00.
- **Dead 3 min 16 s.** The restart was `Skipped due to 'exec-condition'` at 21:35:14 (the admission script: `REFUSE: tq-agent-pool — IO PSI some avg10=42.01% (>= 30% band)`); `Started` at 21:38:00 (admission `OK`, 29.07 %).
- **The verify log was written again and cut again.** `~/.local/state/tq/logs/000001a2c98ba4554b7befc489b700000000.verify-failure.log`: 4,051 bytes, 46 lines, 13 `checking derivation checks.x86_64-linux…` lines, last written 21:33:06, one second after the first kill (10,064 bytes, last written 20:53:46, read by the tenth pass). It was rewritten after the tenth pass's fill commit `94c8e9501` (committed 21:17:58 by its report; the commit's author time is 21:15:28) and ends at `checking derivation checks.x86_64-linux.boot...`: no error line, no verdict. Thirteen checks in at most seventeen and a half minutes, against the pool's 8G.
- **The cgroup at 21:46.** `memory.events`: `oom 29`, `oom_kill 16` (counters of the cgroup since its creation; when that was, was not read). `memory.current` 1,571,479,552 of `memory.max` 8,589,934,592, eight minutes after the restart.
- **What no line says.** Which `nix` the kernel ended: this task's walk, a baseline probe, or another evaluation of the unit. Time and cgroup say this task's walk; the tenth pass's caveat stands.

### 2. That death's alert fired and failed: the second logged instance of an open row

- At 21:38:16, sixteen seconds after the pool's `Started`: `tq[2799175]: … ERROR worker-death alert failed triggered=true err="ingest alert.triggered: Post \"http://127.0.0.1:8088/api/ingest\": context deadline exceeded (Client.Timeout exceeded while awaiting headers)"`.
- The row "tq: the pool's worker-death alert is not delivered when the pool comes back after a storm" (`:4315`) carries the same line of the 18:54:16 restart. The sixth death's restart (21:10:00) logged none (the tenth pass, d) #4); the seventh's logged a failure. So the alert is tried at each restart, and its delivery rests on one POST to an ingest API that must answer inside the client's timeout. No new row.

### 3. A server of a dead agent run still listens on every interface, inside the pool's cgroup (the orphan class of an open row)

- **Read at 21:46.** pid 1474095, `go run ./cmd/cv serve` (VmRSS 36,628 kB), and its child pid 1949861, `/tmp/go-build3860039941/b001/exe/cv serve` (VmRSS 36,060 kB); both in `/system.slice/tq-agent-pool.service`. `ss -ltnp`: pid 1949861 holds `LISTEN *:8093`. A third process systemd named, pid 2650492 (`golangci-lint`), is gone.
- **systemd's own lines.** At 21:35:14: `Unit process 1474095 (go) remains running after unit stopped` (and the same for 1949861 and 2650492). At 21:38:00: `Found left-over process 1474095 (go) in control group while starting unit. Ignoring.` (and the same for 1949861).
- **Why they live.** The unit's properties: `KillMode=process`, `OOMPolicy=stop`, `SendSIGKILL=yes`, `TimeoutStopUSec=45min`. That is deliberate: `docs/services/tq.md` carries "`KillMode=process`, `TimeoutStopSec=45min` (in-flight agents must finish". So a pool death ends neither every run nor what the ended runs left. The row "Reap the orphaned counterkey dev DBs from the tq-agent-pool cgroup + rule on the deploy-stop orphan class (KillMode=process)" (`TODO_LIST.md:3770`, `[blocked:user]`) owns the class; this is a new instance of it, with a listening socket.
- **Not read:** which agent run started the pair, when that run ended, how long the pair has lived, what `8093` is in `lib/ports.nix`, and whether anything still uses the server. Nothing was stopped: whether these processes may be reaped is the decision of that blocked row.

### 4. The facts flag: two passes read an empty answer as a window

`tq facts -help` says of the flag: `-after int  only facts with seq > this`. This pass's first queries (21:40 and 21:44) passed an epoch, `--after 1798835100` (21:25:00 CET, decoded back with `date -d @`), and so did the tenth pass (its e) #5 b)). Every such query answers `(0 facts)`, whatever the window. The journal is whole: by type over all seqs it holds 18,609 `task.claimed` facts and 237 `task.released` (21:46), and its seq reached 44535 at 21:44:50. The lesson is e) #2.

### 5. Failed units on the host, read at 21:44 (not diagnosed)

Four: `crm-alarm-projection-lag.service`, `health-dashboard-rediscover.service`, `pim-sync.service` and `service-health-check.service`. `inboxclean-sync.service` is out of the set again (the tenth pass read it in, at 21:19). Whether its run in between succeeded was not read, so its row is not ticked.

### 6. Documentation debt (by citation, not re-read)

The drain-budget row and the four tq rows still have no entry in any `docs/todo/*.md` library (the sixth to tenth passes' finding). `docs/todo/` is outside this prompt's scope list.

## e) WHAT WE SHOULD IMPROVE

1. **The eleventh dispatch (recorded as the prompt asks).** One window, eighteen claims, eleven reports including this one. The dedup grep held again; what fails is the close (d) #1).
2. **`tq facts -after` is a sequence number, and a control that shares the fault proves nothing.** A journal window is `-after <seq>`, the seq read from the task record (`tq show` prints each fact's `seq` beside its time); an epoch in that flag answers `(0 facts)` for every window. This pass's first control used the same epoch as its query and was empty too, so it confirmed nothing. The tenth pass shipped the wrong diagnosis (a literal one hour ahead). Rule: read `--help` before the first query of an unfamiliar flag, and let a control differ from the query in the one thing tested (here the type), never in the unit suspected.
3. **The skeleton's deadman was never armed, and the script said it was.** `systemd-run` refused the interpreter (`Failed to find executable /bin/bash: No such file or directory`, the lesson of 2026-12-16 for scripts, here for a transient timer), the line went through a pipe to `head`, and the script printed `deadman armed rc=0`, the rc of `head`. The lease's own trap removed the marker when the commit ended (lease 21:42:50 to 21:44:49), so nothing stalled; a run killed inside that hook would have left the repository's auto-commit paused with no deadman. Rule: name the interpreter by its store path, and read a deadman back (`systemctl --user list-timers`) before writing "armed".
4. **Row `:1731` stays the in-repo lever, and the recommendation stays a plain yes to a cancel by hand (g) #1).** One more claim now costs two things: a run whose verdict the pool loses, and a pool death that ends the other agent runs in the unit, seven since 17:00.
5. **`KillMode=process` cuts both ways (d) #3).** It keeps in-flight agents alive through a stop, and it keeps whatever they started: a dead run's server on `*:8093`. The row of the orphan class is `[blocked:user]`; nothing in a status pass moves it.

## f) UP TO 50 NEXT THINGS

Ordered by what ends the loop first; rows by title; no row was queued by this run.

1. **Row `:1731`** ("Unblock the dispatch verify gate … scope `.tq-verify` for docs-only diffs to a docs-safe command"): the in-repo half, with the kernel lines of d) #1 as its evidence.
2. **Row `:938`** ("tq agent pool: an OOM kill of the pool unit ends every run in it…") and **row `:4312`** ("tq: the pool's verify gate walks a docs-only report commit like a code change…"): the fix that ends the deaths.
3. **Row `:4314`** ("tq: the done preflight hands a re-fired `status` task to a paid agent run…").
4. **Row `:4313`** (the owner question of g) #1).
5. **Row `:4315`** (the pool's worker-death alert; d) #2 adds a second logged instance).
6. **Row `:3770`** (the orphan class of the pool's cgroup; d) #3 adds a server listening on `*:8093`).
7. Rows `:4299` and `:4300` (the pins of the two mint fixes), `:4309` (the `restartTriggers` audit), `:4310` (the post-deploy leg), `:4311` (the drain budget).
8. Row `:4301` (the two deploy-gate legs; generation 1110).
9. Rows `:4302`, `:4303`, `:4304` (format and lint of task E's Nix files; the `paperlesswf` legs; the library twins).
10. The four failed units of d) #5: read each once and name the row that owns it, `inboxclean-sync` first (it left the failed set and came back before).
11. By citation of the earlier passes' f): the live Gatus wedge check, the CI deploy key, the Observable imports push, the polkit owner part, the relay question, E item 4, the `DOMAIN_LANGUAGE` entry; library twins for the tq rows.

## g) UP TO 3 QUESTIONS

1. **Shall the status task of this window be cancelled by hand now?** The queue holds the question in its row "The status task of the five-task window of 2026-12-24 to 2026-12-30 … dismiss it, or leave it open as the test case for the pool's close" (`:4313`), unchanged and not asked twice. That row's text still counts four reports and eleven claims; there are eleven reports and eighteen claims now. This pass's recommendation stays a plain yes. If the fix is to be proven on a live status task, the task to keep is one minted after row `:1731` or rows `:4312` and `:4314` land, not this one.
2. **Shall row `:1731` go before the tq fixes?** It changes this repository alone and moves the gate of every dispatch; whether a docs-only diff may be verified by the docs-safe gates alone is the owner's call. The row exists and is `[ready]`, so no second, blocked item is appended for it.
3. By citation, unchanged and not re-asked: gate A4 (row `:4306`) and the Caddy TLS wedge issue (row `:4307`).

## h) BAND DRIFT

**None recorded.** Read fresh at 21:40 and again at 21:46: `tq facts --after 0 --type task.reprioritized` answers `(0 facts)`. The control is `--after 0 --type task.claimed`, the same form with another type, which answers `(18609 facts)`, so the query ran and the journal is there: no `task.reprioritized` fact exists in it. The pool's harvest at its start (21:38:01) skipped 578 rows as `blocked`, each example it prints an owner ruling. No priority of the window moved in the journal's record; this is the eleventh pass that reads the same.

## Docs-health log

- **This report**, filled in place over the skeleton `7556fcb83`, as a second commit carrying the same footer. The prompt allows an amend; a second commit was chosen because the tree is shared: at 21:47 another session held the daemon-pause lease with four staged files, and an amend after a foreign commit rewrites that commit.
- **`docs/status/README.md`:** the index entry of this report, prepended as the file's convention is.
- **`TODO_LIST.md`:** not edited. No row appended: each finding of this pass has a row (`:1731`, `:3770`, `:938`, `:4311` to `:4315`), and no row of the window landed since the tenth pass read it. No tick.
- **Not edited, on purpose:** `CHANGELOG.md`, `FEATURES.md`, the root `README.md`, `ROADMAP.md`, `AGENTS.md`, `docs/DOMAIN_LANGUAGE.md`, `docs/todo/`: nothing of this window changed since the tenth pass, this pass changed no code, and `docs/todo/services.md` carried another session's staged edit at 21:47. The lesson of e) #2 (`tq facts -after` is a sequence number) is a one-line `AGENTS.md` candidate; it is left to the owner, because that file is shared and the tree held another session's commit in flight.
- **Not archived:** no report moved to `docs/status/archived/` (the window keeps open follow-up rows). The docs-health skill was loaded (its `SKILL.md`, the mode table); this pass is a VERIFY over the window's living docs, by citation of the ten earlier passes, and it re-opened no report besides the tenth pass.

## Self-review

- **Claims and their evidence.** Every file:line of a) and b) was read at `94c8e9501`; the LIVE lines on the host between 21:40 and 21:48; the journal figures from one `tq show` dump, `tq facts --help` and three `tq facts` queries by type; the kernel's and the unit's lines from journal reads bounded by time; the two processes from `/proc/<pid>/status`, `/proc/<pid>/cgroup`, `/proc/<pid>/cmdline` and `ss -ltnp`; the unit's properties from `systemctl show`.
- **Not verified by this run:** the nine reports before the tenth beyond what it cites (the 07:46 report was not opened); the three closeouts; the VM tests and negative legs (none rebuilt); that the two killed `nix` processes are this task's verify walks; that a scoped `.tq-verify` would complete a status task; the four failed units; whether the seventh death reached any page (its one POST failed, and nothing else was read); which agent run started the `cv serve` pair and when that run ended; when the pool's cgroup was created.
- **A claim this report makes that a reviewer should check first:** that `tq facts -after` takes a sequence number. It rests on the flag's own help line and on `--after 0` answering 18,609 facts where `--after 1798835100` answered none; no window query by seq was run in this pass.
- **What this run would do differently:** read `--help` before the first journal query, and name the deadman's interpreter by its store path.

_Attribution:_ written by the status reporter of the done prompt (task `000001a2c98ba4554b7befc489b700000000`), one session, 2027-01-01 21:38 to about 21:55 CET.
