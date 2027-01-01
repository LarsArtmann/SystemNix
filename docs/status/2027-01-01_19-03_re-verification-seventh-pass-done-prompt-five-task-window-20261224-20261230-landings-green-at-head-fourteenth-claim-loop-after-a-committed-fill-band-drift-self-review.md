# Re-verification (seventh pass) of the done prompt over the five-task window of 2026-12-24 to 2026-12-30: whole-TLD eval gate, polkit verification row, drive-ingest fixture hardening, Miniflux gate-proof block, Paperless "Apply AI suggestions" workflow — landings green at HEAD, the fourteenth claim, band drift, self-review

**Created:** 2027-01-01 19:03 CET (skeleton `5b03f738d` on `5889e6e90`), filled in place from 19:15 CET · the status reporter of the queue's done prompt (task `000001a2c98ba4554b7befc489b700000000`), its fourteenth claim (`worker-40866`, claimed 18:54:00.918 CET after a `lease-expiry` release of `worker-80819` in the same millisecond, journal facts 44471 and 44472) · the tree was read at `1ec1435c4` (18:55 to 18:58 CET), at `5b03f738d` and at `0a4373bb3` (19:14 CET); the commits between them are daemon commits of other sessions and the skeleton of this report.

> **Read this first on a resume.** This file was committed as a skeleton of eight placeholders at `5b03f738d`. It is filled: no placeholder line remains. A reader who finds a section that still says it is a placeholder is looking at the skeleton commit, not at this text.

**Why a seventh pass and not a seventh full report.** The dispatch-time window dedup found six reports of this task set. So sections a) to c) are satisfied by citation; this pass re-grepped their headline landings at HEAD, re-read the live state, read from the kernel's and the unit's lines the death that ended the sixth pass's claim, and read band drift fresh. This file set out to be shorter than the sixth pass and is not: 148 lines against its 145, and as many bytes (its e) #4 asked for a shorter one; e) #5 says what went wrong).

| Earlier report                                                                                                                                                                                                                                                                               | Role                                |
| -------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ----------------------------------- |
| [the done-prompt report of 2026-12-31 07-46](./2026-12-31_07-46_done-prompt-five-task-window-20261224-20261230-whole-TLD-gate-caddy-wedge-error-page-headers-drive-ingest-fixture-canary-bounced-turso-known-red-miniflux-gate-proof-paperless-apply-ai-workflow-full-status-self-review.md) | the full window report (first pass) |
| [the re-verification of 2027-01-01 14-45](./2027-01-01_14-45_re-verification-done-prompt-five-task-window-20261224-20261230-same-window-second-pass-landings-rechecked-at-head-outage-of-2026-12-31-over-ai-meter-and-paperless-live-again-a-to-h.md)                                        | the second pass                     |
| [the re-verification of 15-48](./2027-01-01_15-48_re-verification-third-pass-done-prompt-five-task-window-20261224-20261230-whole-TLD-gate-polkit-row-drive-ingest-miniflux-gate-proof-paperless-apply-ai-landings-rechecked-at-head-band-drift-self-review.md)                              | the third pass                      |
| [the re-verification of 16-38](./2027-01-01_16-38_re-verification-fourth-pass-done-prompt-five-task-window-20261224-20261230-whole-TLD-gate-polkit-row-drive-ingest-miniflux-gate-proof-paperless-apply-ai-landings-rechecked-at-head-band-drift-self-review.md)                             | the fourth pass                     |
| [the re-verification of 17-17](./2027-01-01_17-17_re-verification-fifth-pass-done-prompt-five-task-window-20261224-20261230-whole-TLD-gate-polkit-row-drive-ingest-miniflux-gate-proof-paperless-apply-ai-landings-rechecked-at-head-band-drift-self-review.md)                              | the fifth pass                      |
| [the re-verification of 18-03](./2027-01-01_18-03_re-verification-sixth-pass-done-prompt-five-task-window-20261224-20261230-whole-TLD-gate-polkit-row-drive-ingest-miniflux-gate-proof-paperless-apply-ai-landings-rechecked-at-head-band-drift-self-review.md)                              | the sixth pass, read in full        |

**Provenance.** Sources: the sixth pass, read in full; the first five by what it cites; the queue journal (`tq show`, dumped once to `~/.cache/tq-reverify-2027-01-01-seventh/show.txt` at 18:57:29); two `tq facts` queries with a control; the tree (`rg -n`, `sed -n`, `ls`, `git diff --stat`); the live host between 19:04 and 19:05; the kernel's and the pool unit's journals between 18:20 and 18:57; the deploy log of 18:22; the size and the mtime of the verify log.

## a) FULLY DONE

**By citation.** The a) of the 07:46 report stands as re-read by the six re-verifications: tasks A, B, C, D and E are landed. Each headline landing was re-grepped at `1ec1435c4` between 18:57 and 18:58. `git diff --stat 1ec1435c4 0a4373bb3` over the sixteen landing files and the two living docs names one file that moved, `flake/parts/checks/selftests.nix` (52 lines added by another session), so B's two lines were read again at `0a4373bb3`: unchanged.

| Landing                        | Read at `1ec1435c4` (B again at `0a4373bb3`)                                                                                                                                                                                                                                                             | Verdict |
| ------------------------------ | -------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ------- |
| A 1, the whole-TLD gate        | `modules/nixos/services/dns-blocker.nix:233`, `:289`, `:844` (`singleLabelKeys`), `:1513`, `:1515`; `scripts/lib/dns-blocker-single-label-gate.sh`; `flake/parts/checks/dnsblockd-guards.nix:179`, `:183` (the gate), `:184` (`hostKeys`); six `dnssinglelabel` hits in `scripts/negative-test-lints.sh` | GREEN   |
| A 2, the TLS wedge check       | `modules/nixos/services/gatus-config.nix:613` (the check's name); `docs/drafts/2026-12-23_caddy-tls-wedge-after-rejected-load-issue.md`; `docs/services/caddy.md:478`                                                                                                                                    | GREEN   |
| A 5, error-page headers        | `modules/nixos/services/caddy.nix:329` (`securityHeaderLines`), `:353` (`errorRouteHeaders`), `:914` (the `admin off` assertion), `:995` (rendered)                                                                                                                                                      | GREEN   |
| B, canary and mail failures    | `flake/parts/checks/selftests.nix:1148` (`mail-relay-verdicts-selftest`), `:1159` (`mail-relay-canary-selftest`)                                                                                                                                                                                         | GREEN   |
| C, drive-ingest legs 7d and 7e | `scripts/test-drive-paperless.sh:32` to `:35` (the two legs in the file's header); nine `driveingest` hits in `scripts/negative-test-lints.sh`; `flake/parts/checks/fixtures-drive-ingest.nix`                                                                                                           | GREEN   |
| D, Miniflux gate proof         | `docs/services/miniflux.md:122` (the block's heading); `tests/test-miniflux.nix:188` (`ssoonly`), `:190` (`nooidc`)                                                                                                                                                                                      | GREEN   |
| E, the workflow                | `modules/nixos/services/paperless.nix:60`, `:68`, `:287` (the option), `:723` and `:729` (the two assertions); `tests/test-paperless.nix:214` (`workflows`), `:417`; `platforms/nixos/system/configuration.nix:1137` (the `paperless-ai` client entry)                                                   | GREEN   |
| the two fixes of the key mint  | `modules/nixos/services/ai-meter.nix:474` (`pkgs.diffutils`), `:890` (`restartTriggers`)                                                                                                                                                                                                                 | GREEN   |

**LIVE, read between 19:04 and 19:05 CET:**

- **The host still runs generation 1110**, a `-dirty` revision (`configurationRevision` `efe9934360099c65a2d49a49c2fcb15276e0e1e2-dirty`, kernel `7.4.0`): the profile, the newest `system-N-link` and `/run/current-system` agree (`bqr6wcc6nqmj5yqrfzdqhqrkqkxl8q9j`).
- **No switch since 15:51.** The next attempt (log `/var/log/systemnix-deploys/2027-01-01_18-22-19.log`, another session's) was refused by its own battery at 18:36:54 (d) #2).
- **Serving:** `ai-meter`, `ai-meter-keys`, `paperless-web`, `paperless-task-queue`, `paperless-consumer` and `tq-agent-pool` all `active` at 19:05:00; `127.0.0.1:8107/health` answers 200 and `{"status":"ok"}`.

## b) PARTIALLY DONE

Each open row of the window was read at HEAD between 18:58 and 19:00 (lines 4290 to 4314); each is still open (`- [ ]`):

1. **Row `TODO_LIST.md:4299`** (the pin of the mint's ordering): `tests/test-ai-meter.nix` holds neither `restartTriggers` nor `diffutils` (0 matches). OPEN.
2. **Row `:4300`**: the persistent branch still reads `! cmp -s` at `modules/nixos/services/ai-meter.nix:508` and `:513`, so the two mint fixes of 2026-12-31 are in the tree and unpinned. OPEN.
3. **Rows `:4301` to `:4304`, `:4306`, `:4307`, `:4309` to `:4314`:** read `- [ ]`; their files were not re-read (by citation of the sixth pass's b)). OPEN.
4. By citation of the 14:45 report's b) #4 (not re-read): the CI deploy key, the Observable imports push, the polkit owner part, the relay question, E item 4.

No tick: the three `[x]` rows of this window (`:4294`, `:4298`, `:4305`) are the earlier passes' ticks; nothing else of the window is done, and this pass changed no code.

## c) NOT STARTED

By citation of the sixth pass's c); none of it was read in this pass either: the wedge check in the live Gatus configuration; B's canary timer (weekly, due 2027-01-04); the `DOMAIN_LANGUAGE` entry for `llmUpstream` and "AI suggestions"; the Caddy wedge upstream issue (row `:4307`) and the Caddy watchdog decision; the pool's verify gate and its OOM deaths (rows `:4312` and `:938`), which this pass adds to in d) #1 and cannot fix from a documentation scope.

## d) TOTALLY FUCKED UP

### 1. The loop, fourteenth claim: the sixth pass's fill was complete and on master 28 minutes before its task was re-claimed, and the pool died a third time

- **The release.** Journal of the task: fact 44471 at 18:54:00.918 `task.released`, owner `worker-80819` (the run that wrote the sixth pass; its footer commit `0155bccba` at 18:25:32), reason `lease-expiry`; fact 44472 at the same millisecond, `task.claimed worker-40866` (this run). The sixth pass's claim lasted 54 min 12 s and was released 28 min 28 s after its footer commit.
- **Fourteen claims, six reports, no completion.** `task.claimed` facts at 2026-12-31 01:41:41, 07:42:33, 10:58:02, 16:59:59; 2027-01-01 02:40:17, 08:40:13, 08:40:55, 14:41:26, 14:41:33, 15:42:10, 16:33:00, 17:11:02, 17:59:48 and 18:54:00 (the first thirteen by citation of the sixth pass, the last two read in the dump of this run; 28 `task.*` facts in all: 1 enqueued, 14 claimed, 7 requeued, 6 released). Six releases carry `lease-expiry`, each re-claimed within 25 ms.
- **The task's record** (read 18:57:29): `attempts: 0` of `maxAttempts: 3`, `status: running`, `leaseOwner worker-40866`, `dedupKey` `status:SystemNix:000001a2c713e5f37a501cdfc93400000000`, band `backlog`. Fourteen claims burned no attempt.
- **The kernel:** at 18:39:00 the memory cgroup's OOM killer ended `nix`, pid 2188028, `anon-rss:8197848kB`, and at 18:44:12 a second `nix`, pid 2480218, `anon-rss:8168900kB`; both lines name `/system.slice/tq-agent-pool.service` as `oom_memcg` and `task_memcg` (`CONSTRAINT_MEMCG`). Control: the kernel's journal holds 319 lines in the window read.
- **The unit:** at 18:44:12 "The kernel OOM killer killed some processes in this unit. Killing process 3175233 (tq) with signal SIGKILL", `Main process exited, code=killed, status=9/KILL`, `Failed with result 'oom-kill'`, after `46min 12.017s wall clock time, 8G memory peak, 4G memory swap peak, 29.2G read from disk, 31.5G written to disk`; three processes were left running (`go` 1474095, `cv` 1949861, `crush` 2675309); `Triggering OnFailure= dependencies`.
- **The restart:** scheduled at 18:44:42 (restart counter 1), refused by the admission condition in the same second (`REFUSE: tq-agent-pool — IO PSI some avg10=49.96% (>= 30% band)`, `Skipped due to 'exec-condition'`); the unit's journal holds no line between that refusal and `Started` at 18:54:00 (admission `IO PSI some avg10=23.63% (< 30), last guard trip 2 min ago`), so the nine minutes in between are not explained by what was read.
- **The verify log was written again and cut again.** `~/.local/state/tq/logs/000001a2c98ba4554b7befc489b700000000.verify-failure.log`: 42,206 bytes, last written 18:39, cut inside `checking derivation checks.x86_64-linux.systemd-shape-audit...`. The pool logged its ordinary ticks until 18:38:02 and no line for the start of the walk. So the walk that died is the sixth pass's by time and by cgroup; no line names the gate (the fifth pass's caveat stands).
- **The second instance of the done preflight's gap** (row `:4314`): at 18:54:01 the pool logged `done preflight: completed without agent run task=000001a2d22509730d12e2d5a50600000000` (an `agent` task of go-taskqueue, as at 17:59:59), one second after this `status` task went to an agent with thirteen footer commits on master (`c1f2b84f6` to `0155bccba`).
- **The chain, as the records give it, a second time:** a run commits its report and exits; the pool's verify starts a whole-flake evaluation inside the pool's 8G memory cgroup; the kernel ends it and, at the second kill, the unit; the restart waits for the admission condition; the new process finds the lease expired, releases and re-claims; the claim-time preflight does not close a status task; `attempts` stays at 0. The two deaths that can be timed follow a footer commit of this task by 6 min 37 s (`8acca9cf1` 17:45:24 to the kill of 17:52:01) and by 13 min 28 s (`0155bccba` 18:25:32 to the kill of 18:39:00).
- **What this run cannot do about it.** The walk runs after the run exits and inside the pool's cgroup; a documentation pass has no lever on it. Rows `:938`, `:4312` and `:4314` own the fix. No new row for the loop.
- **The cost:** fourteen agent runs of 25 to 60 minutes for one window; this pass about 40 minutes; and each death since 17:00 has ended every other agent run the pool held.

### 2. A deploy of another session, forced through two red gates, was refused by its battery (read in passing, not diagnosed)

Log `/var/log/systemnix-deploys/2027-01-01_18-22-19.log`: `DEPLOY_FORCE_PRESSURE=2` carried it past `I/O PSI some avg10 = 35.72% (>= 20%) WITH disk busy = 107.1%` and past `memory-emergency-guard tripped inside the last 60 min (107s ago)`; the rollback gate passed (tree `fedf0db33`); the battery ended `157 passed, 8 warnings, 1 failed`, the one failure `nixosConfigurations.evo-x2 evaluation failed` (its section 2; the log keeps the first lines of the error only: an empty first line, then the frame `… while evaluating attribute 'drv'` at line 16 of the battery's expression); `deploy exited code=1 at 2027-01-01 18:36:54 after 875s`. So the host stays on generation 1110. Another session committed `scripts/test-pre-deploy-eval-failed.sh` at 19:02:18 (`5889e6e90`), so that gate is being worked on; the cause of the failed evaluation was not read here.

### 3. The pool's own worker-death alert was not delivered at the restart (new, one row queued)

At 18:54:16 the pool logged `ERROR worker-death alert failed triggered=true` with `ingest alert.triggered: Post "http://127.0.0.1:8088/api/ingest": context deadline exceeded`, sixteen seconds after it came back from the death of d) #1; its `answer poll failed; keeping cursor` with the same timeout at 18:35:15 and 18:54:35. Whether the unit's `OnFailure=` dependency (triggered at 18:44:12) reached Discord was not read, so this is a statement about the pool's own alert and no other channel. `TODO_LIST.md` and `docs/services/tq.md` name neither line (grep `worker-death`, `answer poll`: 0 and 0). Queued as `TODO_LIST.md:4315`.

### 4. Failed units on the host, read at 19:05 (not diagnosed)

`ListUnitsFiltered` with `failed` names three units: `service-health-check.service`, `crm-alarm-projection-lag.service` and `pim-sync.service`, the same three as at 18:08. Still unread against their rows.

### 5. The pool's read-model projection is still dead

`projection worker died: restart budget exhausted projection=readmodel failed_at=2027-01-01T01:40:16.725Z` at each start of the pool, the third reading of it (17:58:01, 18:54:01). Row `TODO_LIST.md:1356` names tq-serve's worker; whether the pool's dies of the same fact is still unread.

### 6. Documentation debt

- Rows `TODO_LIST.md:4312`, `:4313` and `:4314` have no entry in any `docs/todo/*.md` library (the sixth pass's finding), and the row queued by this pass shares that gap: `docs/todo/` is outside this prompt's scope list.
- `CHANGELOG.md` carries the window's entries (lines 27, 75 and 117 re-read at HEAD). `FEATURES.md`, `ROADMAP.md`, the root `README.md` and `docs/DOMAIN_LANGUAGE.md` were not re-read: nothing of this window changed since the sixth pass read them, and this pass changed no code.
- No report was archived: the window keeps open follow-up rows.

### 7. This run's own slip

The first skeleton command named its file with 264 bytes; the filesystem's limit is 255 per name, so `open` failed, nothing was written, the commit found no pathspec, and the early verdict file named a file that did not exist for about five minutes (about 19:02:00 to 19:07:44). The lease and the deadman were released by the same command, so the daemon was not held. Rule for the next pass: a report's name stays under 255 bytes; the skeleton's commit and the verdict file are written after the file exists (`test -s`).

## e) WHAT WE SHOULD IMPROVE

1. **The seventh dispatch (recorded as the prompt asks).** One window, fourteen claims, six reports before this one. The dedup grep held each time; what fails is the close (d) #1). The death is now read from the journals at 17:04, 17:55 and 18:44 with the same lines each time; rows 938, 4312 and 4314 own it, and this pass queues nothing for the loop.
2. **Cancel the task** (the question of row `:4313`). This pass's recommendation is stronger than the sixth's: each re-fire now ends in a death of the pool, which ends every agent run the pool holds, so the task costs more than its own run.
3. **A status report the pool can find** (row `:4314`): the second instance of the gap was logged one second after this claim.
4. **A death alert that outlives the storm** (row `:4315`): a pool that dies should not depend on one request to the API it could not reach.
5. **Short is right, and this pass did not manage it.** This file is the size of the sixth pass for the same verdict by citation (148 lines against 145), although it set out to be half: the landing table, the journal facts and the new findings took as many words as the sixth pass's. A next pass, if the owner leaves the task open, should be one table of landings and ten lines of journal facts, nothing else, and should measure its own length before it calls it short.
6. **Skeleton, lease, deadman and early verdict in one command work**, with one rule added: the name's length and `test -s` before the commit (d) #7).

## f) UP TO 50 NEXT THINGS

Ordered by value. "Row" means the row exists in `TODO_LIST.md`; one row was queued by this run.

1. **Row `:938` and row `:4312`, with the kernel lines of d) #1 as their evidence:** the fix that ends this loop and the deaths of the pool.
2. **Row `:4314`** (the done preflight's gap for status tasks; two instances logged).
3. **Row `:4313`** (the owner question of g) #1).
4. **Row `:4315`** (the undelivered worker-death alert, d) #3).
5. Rows `:4299` and `:4300` (the pins of the two mint fixes), `:4309` (the `restartTriggers` audit), `:4310` (the post-deploy leg), `:4311` (the drain budget).
6. Row `:4301` (the two deploy-gate legs; generation 1110 is a `-dirty` generation, and the tree of 18:22 did not evaluate, d) #2).
7. Rows `:4302`, `:4303`, `:4304` (format and lint of task E's Nix files; the `paperlesswf` legs; the library twins).
8. The three failed units of d) #4: read each once and name the row that owns it (`pim-sync.service` first: it is the newest of the three).
9. Row `:1356` read once against the pool's own projection worker (d) #5).
10. By citation of the earlier passes' f): the live Gatus wedge check, the CI deploy key, the Observable imports push, the polkit owner part, the relay question, E item 4, the `DOMAIN_LANGUAGE` entry.

## g) UP TO 3 QUESTIONS

1. **Shall the status task of this window be cancelled by hand?** Row `:4313` holds the fourth pass's question, unchanged and not asked twice. This pass's recommendation: cancel it. With the chain read from the journals three times, a further claim can only repeat this file, and since 17:00 each one has ended in a death of the pool that takes every other agent run of the unit with it; the fix of rows 938, 4312 and 4314 is proven on a task that costs less.
2. By citation, unchanged and not re-asked: gate A4 (row `:4306`) and the Caddy TLS wedge issue (row `:4307`).

## h) BAND DRIFT

**None recorded.** Read fresh at 19:04: `tq facts --after 0 --type task.reprioritized` answers `(0 facts)`; the control `--type task.dead-lettered` answers `(631 facts)`, so the query ran. No priority of the window moved in the journal's record; this is the seventh pass that reads the same.

## Docs-health log

- **This report**, filled in place over the skeleton `5b03f738d` under the daemon-pause lease; one commit carries the fill with the footer. Formatted through `dprint fmt --stdin md` only after a copy-first test found the word cores, the backtick counts and the fence lines equal.
- **`docs/status/README.md`:** the index entry of this report at the top.
- **The 18-03 report:** a dated addendum at its end (the end of its claim, the kernel's two kills, the preflight's second instance). Its body is not rewritten.
- **`AGENTS.md`:** one dated addition beside the sixth pass's inside the 2026-12-21 bullet on the pool's gate (the third death, the limit of a documentation pass, the undelivered alert). No other line touched.
- **`TODO_LIST.md`:** one row appended after `:4314` (the undelivered worker-death alert; its library link is `docs/todo/services.md`, and the library row itself was not written: `docs/todo/` is outside this prompt's scope list). No tick, no row reworded or deleted; every open row of the window is still open. `scripts/check-todo-system.sh` after the append: rc 0, `OK: TODO queue/library structure clean`, its standing WARNs only (the ratchet 96 rows over its cap, of which one is this pass's).
- **Not edited, on purpose:** `CHANGELOG.md`, `FEATURES.md`, the root `README.md`, `ROADMAP.md`, `docs/DOMAIN_LANGUAGE.md` (d) #6).
- **Not archived:** no report moved to `docs/status/archived/`.

## Self-review

- **Claims and their evidence.** Every file:line of a) and b) was read at `1ec1435c4` and the one landing file that moved after was re-read at `0a4373bb3`; every LIVE line was read on the host between 19:04 and 19:05; the journal figures come from one `tq show` dump and two `tq facts` queries with a control; the kernel's and the unit's lines from dated journal reads with a line count as the control; the deploy's outcome from its own log.
- **Not verified by this run:** the first five reports' bodies beyond what the sixth cites; the three closeouts; the VM tests and negative legs (none rebuilt); that the two killed `nix` processes are this task's verify walks (time and cgroup say so; no line names the gate); why the pool's restart waited nine minutes after its refusal; whether `OnFailure=` reached Discord; the cause of the failed evaluation of d) #2; the three failed units; `FEATURES.md` and the root `README.md`.
- **A claim this report makes that a reviewer should check first:** that a further claim of this task will again end in a death of the pool. It rests on two deaths that each followed a footer commit of this task by 6 and 13 minutes and on the sixth pass's reading of the verify path; the first death of the day (17:04:18) was not timed against a commit here.
- **What this run would do differently:** it composed a file name the filesystem refused and wrote the verdict before the file existed (d) #7); both checks belong in the command that places the skeleton. And it called this file half the length of the sixth pass in three places before measuring it (148 lines against 145); the three were corrected before the commit.

_Attribution:_ written by the status reporter of the done prompt (task `000001a2c98ba4554b7befc489b700000000`), one session, 2027-01-01 18:54 to about 19:35 CET.
