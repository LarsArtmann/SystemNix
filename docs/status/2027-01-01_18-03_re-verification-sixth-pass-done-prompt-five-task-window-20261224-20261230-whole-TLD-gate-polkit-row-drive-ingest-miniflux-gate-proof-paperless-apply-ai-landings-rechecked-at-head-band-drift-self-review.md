# Re-verification (sixth pass) of the done prompt over the five-task window of 2026-12-24 to 2026-12-30: whole-TLD eval gate, polkit verification row, drive-ingest fixture hardening, Miniflux gate-proof block, Paperless "Apply AI suggestions" workflow — landings re-read at HEAD, the loop read again, band drift from the journal, self-review

**Created:** 2027-01-01 18:03 CET (skeleton `aaecff681` on `37664cafa`), filled in place from 18:21 CET · the status reporter of the queue's done prompt (task `000001a2c98ba4554b7befc489b700000000`), its thirteenth claim (`worker-80819`, claimed 17:59:48) · the tree was read at `37664cafa` and `f1585bee9` between 18:00 and 18:20 CET.

> **Read this first on a resume.** This file was committed as a skeleton of eight placeholders at `aaecff681`. It is filled: no placeholder line remains. A reader who finds a section that still says it is a placeholder is looking at the skeleton commit, not at this text.

**Why a sixth pass and not a sixth full report.** The dispatch-time window dedup found five reports of this task set. So sections a) to d) are satisfied by citation; this pass re-grepped their headline landings at HEAD, re-read the live state, read the release that caused this dispatch from the journal, the kernel's lines and the unit's own, and read band drift fresh.

| Earlier report                                                                                                                                                                                                                                                                                           | Role                                |
| -------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ----------------------------------- |
| [the done-prompt report of 2026-12-31 07-46](./docs/status/2026-12-31_07-46_done-prompt-five-task-window-20261224-20261230-whole-TLD-gate-caddy-wedge-error-page-headers-drive-ingest-fixture-canary-bounced-turso-known-red-miniflux-gate-proof-paperless-apply-ai-workflow-full-status-self-review.md) | the full window report (first pass) |
| [the re-verification of 2027-01-01 14-45](./docs/status/2027-01-01_14-45_re-verification-done-prompt-five-task-window-20261224-20261230-same-window-second-pass-landings-rechecked-at-head-outage-of-2026-12-31-over-ai-meter-and-paperless-live-again-a-to-h.md)                                        | the second pass                     |
| [the re-verification of 15-48](./docs/status/2027-01-01_15-48_re-verification-third-pass-done-prompt-five-task-window-20261224-20261230-whole-TLD-gate-polkit-row-drive-ingest-miniflux-gate-proof-paperless-apply-ai-landings-rechecked-at-head-band-drift-self-review.md)                              | the third pass                      |
| [the re-verification of 16-38](./docs/status/2027-01-01_16-38_re-verification-fourth-pass-done-prompt-five-task-window-20261224-20261230-whole-TLD-gate-polkit-row-drive-ingest-miniflux-gate-proof-paperless-apply-ai-landings-rechecked-at-head-band-drift-self-review.md)                             | the fourth pass                     |
| [the re-verification of 17-17](./docs/status/2027-01-01_17-17_re-verification-fifth-pass-done-prompt-five-task-window-20261224-20261230-whole-TLD-gate-polkit-row-drive-ingest-miniflux-gate-proof-paperless-apply-ai-landings-rechecked-at-head-band-drift-self-review.md)                              | the fifth pass, read in full        |

**Provenance.** Sources: the fifth pass, read in full; the first four by what it cites; the queue journal (`tq show`, dumped once to `~/.cache/tq-reverify-2027-01-01-sixth/show.txt` at 18:08:02); the tree at HEAD (`rg -n`, `sed -n`, `ls`, `git log`); the live host between 18:08 and 18:17; the pool's source in `~/projects/go-taskqueue` at `532a6d60` (one function and two call sites read; the running pool is generation 1110's binary and may differ); two `tq facts` queries with a control.

## a) FULLY DONE

**By citation.** The a) of the 07:46 report stands as re-read by the four re-verifications: tasks A, B, C, D and E are landed. Each headline landing of the fifth pass's table was re-grepped at HEAD `f1585bee9` between 18:08 and 18:09; every one is green and every cited line is where the fifth pass read it.

| Landing                        | Read at HEAD `f1585bee9`                                                                                                                                                                                                                                                                                 | Verdict |
| ------------------------------ | -------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ------- |
| A 1, the whole-TLD gate        | `modules/nixos/services/dns-blocker.nix:233`, `:289`, `:844` (`singleLabelKeys`), `:1513`, `:1515`; `scripts/lib/dns-blocker-single-label-gate.sh`; `flake/parts/checks/dnsblockd-guards.nix:179`, `:183` (the gate), `:184` (`hostKeys`); six `dnssinglelabel` hits in `scripts/negative-test-lints.sh` | GREEN   |
| A 2, the TLS wedge check       | `modules/nixos/services/gatus-config.nix:613` (the check's name); `docs/drafts/2026-12-23_caddy-tls-wedge-after-rejected-load-issue.md`; `docs/services/caddy.md:478`                                                                                                                                    | GREEN   |
| A 5, error-page headers        | `modules/nixos/services/caddy.nix:329` (`securityHeaderLines`), `:353` (`errorRouteHeaders`), `:914` (the `admin off` assertion), `:995` (rendered)                                                                                                                                                      | GREEN   |
| B, canary and mail failures    | `flake/parts/checks/selftests.nix:1148` (`mail-relay-verdicts-selftest`), `:1159` (`mail-relay-canary-selftest`)                                                                                                                                                                                         | GREEN   |
| C, drive-ingest legs 7d and 7e | `scripts/test-drive-paperless.sh:32` to `:35` (the two legs in the file's header); nine `driveingest` hits in `scripts/negative-test-lints.sh`; `flake/parts/checks/fixtures-drive-ingest.nix`                                                                                                           | GREEN   |
| D, Miniflux gate proof         | `docs/services/miniflux.md:122` (the block's heading); `tests/test-miniflux.nix:188` (`ssoonly`), `:190` (`nooidc`); `docs/services/paperless.md:73`                                                                                                                                                     | GREEN   |
| E, the workflow                | `modules/nixos/services/paperless.nix:60`, `:68`, `:287` (the option), `:723` and `:729` (the two assertions); `tests/test-paperless.nix:214` (`workflows`), `:417`; `platforms/nixos/system/configuration.nix:1137` (the `paperless-ai` client entry)                                                   | GREEN   |
| the two fixes of the key mint  | `modules/nixos/services/ai-meter.nix:474` (`pkgs.diffutils`), `:890` (`restartTriggers`)                                                                                                                                                                                                                 | GREEN   |

**LIVE, read between 18:08 and 18:17 (what moved since the fifth pass's reading of 17:11 to 17:27: nothing on the host):**

- **The host still runs generation 1110**, a `-dirty` revision (`configurationRevision` `efe9934360099c65a2d49a49c2fcb15276e0e1e2-dirty`, kernel `7.4.0`): the profile, the newest `system-N-link` and `/run/current-system` agree (`bqr6wcc6nqmj5yqrfzdqhqrkqkxl8q9j`).
- **No newer deploy.** The newest deploy log is still `2027-01-01_15-38-04.log`, whose tail reads `deploy exited code=3 at 2027-01-01 16:06:59 after 1735s` (one new `Service Sanity CPU` failure under pool load, by the deploy-triage report of 18-01 of another session; not re-read here).
- **Serving:** `ai-meter`, `ai-meter-keys`, `paperless-web`, `paperless-task-queue`, `paperless-consumer` and `tq-agent-pool` all `active` at 18:08:03; `127.0.0.1:8107/health` answers 200 and `{"status":"ok"}` at 18:17:19. (A first probe with `curl -s` alone at 18:08:03 printed an empty body and no code; an empty read is no evidence, so it was asked again with the code.)

## b) PARTIALLY DONE

Each open row of the window re-read at HEAD between 18:08 and 18:17; each is still open (`- [ ]`):

1. **Row `TODO_LIST.md:4299`** (the pin of the mint's ordering): `tests/test-ai-meter.nix` holds neither `restartTriggers` nor `diffutils` (0 matches). OPEN.
2. **Row `:4300`**: the persistent branch still reads `! cmp -s` at `modules/nixos/services/ai-meter.nix:508` and `:513`. OPEN.
3. **Rows `:4301`** (the two deploy-gate legs), **`:4302`** (format, lint and walk of task E's Nix files), **`:4303`** (`paperlesswf`), **`:4304`** (the two library twins), **`:4306`** and **`:4307`** (the two blocked questions), **`:4309`** (the `restartTriggers` audit), **`:4310`** (the post-deploy leg), **`:4311`** (the drain budget), **`:4312`** (the pool's verify gate), **`:4313`** (the question to the owner): read `- [ ]` in the block of lines 4294 to 4313; their files were not re-read (by citation of the fifth pass's b)). OPEN.
4. By citation of the 14:45 report's b) #4 (not re-read): the CI deploy key, the Observable imports push, the polkit owner part, the relay question, E item 4.

No tick: the three `[x]` rows of this window (`:4294`, `:4298`, `:4305`) are the earlier passes' ticks; nothing else of the window is done, and this pass changed no code.

## c) NOT STARTED

By citation of the fifth pass's c); none of it was read in this pass either:

- The wedge check in the live Gatus configuration (its definition stands at `gatus-config.nix:613`; six passes have not read the live state).
- B's canary timer (the second pass: weekly, due 2027-01-04 00:00).
- The `DOMAIN_LANGUAGE` entry for `llmUpstream` and "AI suggestions" (the 07:46 report's f) #9).
- The Caddy wedge upstream issue (row `:4307`, blocked) and the Caddy watchdog decision.
- The pool's verify gate and its OOM death (rows `:4312` and `:938`): nothing in this tree changed them between the fifth release and this dispatch (d) #1).

## d) TOTALLY FUCKED UP

### 1. The done prompt's loop, thirteenth claim: the fifth pass's report was complete and committed, and its task was still re-claimed

- **The release.** Journal of the task: fact 44426 at 17:59:48.192 `task.released`, owner `worker-61971` (the run that wrote the fifth pass; its footer commit `8acca9cf1` at 17:45:24), reason `lease-expiry`; fact 44427 at the same millisecond, `task.claimed worker-80819` (this run). The fifth pass's claim lasted 48 min 46 s and was released 14 min 24 s after its footer commit.
- **Thirteen claims, five reports, no completion.** `task.claimed` facts at 2026-12-31 01:41:41, 07:42:33, 10:58:02, 16:59:59; 2027-01-01 02:40:17, 08:40:13, 08:40:55, 14:41:26, 14:41:33, 15:42:10, 16:33:00, 17:11:02 and 17:59:48 (the first nine by citation of the earlier passes, the rest read in the dump of this run; 26 `task.*` facts in all). Five releases carry `lease-expiry` (10:58:02, 15:42:10, 16:33:00, 17:11:02, 17:59:48), each re-claimed within 25 ms.
- **The task's record** (read 18:08:02): `attempts: 0` of `maxAttempts: 3`, `status: running`, `leaseOwner worker-80819`, `dedupKey` `status:SystemNix:000001a2c713e5f37a501cdfc93400000000`. Thirteen claims burned no attempt; the lease is five minutes and renewed (18:07:18 to 18:12:18 in the dump).
- **What ended the fifth claim.** The kernel's journal: at 17:52:01 the memory cgroup's OOM killer ended `nix`, pid 2606986, `anon-rss:7970512kB`, and at 17:55:58 a second `nix`, pid 2818756, `anon-rss:8053912kB` (the killer invoked by a `git` of the same unit); both lines name `/system.slice/tq-agent-pool.service` as `oom_memcg` and `task_memcg`. The unit's own journal: "The kernel OOM killer killed some processes in this unit" at both minutes; at 17:55:58 `Main process exited, code=killed, status=9/KILL` and `Failed with result 'oom-kill'`, after `44min 58.351s wall clock time, 8G memory peak, 4G memory swap peak`, with eight processes left running (`bun`, two `crush`, `golangci-lint`, `tail`, `bash`, `python3.14`, `git`). `Scheduled restart job` at 17:56:28, refused twice by the admission condition (`Skipped due to 'exec-condition'` at 17:56:28 and 17:57:00, an IO storm), started at 17:58:00 (pid 3175233); at 17:59:48 it released and re-claimed this task.
- **The verify log was written again and cut again.** `~/.local/state/tq/logs/000001a2c98ba4554b7befc489b700000000.verify-failure.log`: 37,759 bytes, last written 17:52:02, one second after the first kill, inside `checking derivation checks.x86_64-linux.dnsblockd-block-listener...`. Its `error` and verdict lines were not looked for this time (the fifth pass found neither in its own reading).
- **New in this pass, (i): the pool has a claim-time done preflight, and it did not close this task.** The pool's journal at 17:59:59: `done preflight: completed without agent run task=000001a2d22508e9c31b874f873000000000`, reason "commit(s) already carry this task's Task-Queue-ID footer", an `agent` task of go-taskqueue. Eleven seconds earlier this `status` task went to an agent although eleven commits on master carried its footer (`c1f2b84f6` of 2026-12-31 07:46 to `8acca9cf1`; `git log --all --grep` answers them in under a second on this repository of 16,487 commits and 6 refs, at load 100). So the preflight's 10 s bound is unlikely to be the cause; which gate returned not-done was not read (`donePreflightPayload`, the repo directory, or the trailer scan). Source read at `532a6d60`: `internal/harvest/donepreflight.go` (signal 1 is the footer rule; signal 4 a closeout report named `docs/status/tasks/*_task-<id>*` or a legacy `docs/status/*_task-<id>*`) and its call site at `internal/worker/worker.go:721`.
- **New, (ii): none of this task's five reports has a name signal 4 can see.** A count of the task id over the file names under `docs/status/` is 0, and under `docs/status/tasks/` 0: the done prompt writes its report under a name of its own, so the fourth signal can never complete a re-fired status task, whatever it wrote.
- **New, (iii): a verify death that leaves the pool alive is closed; the OOM death is not.** At 17:41:04 the pool logged `gate-slow guard: verify leg died after the work landed; completed without re-dispatch task=000001a2cc293e6402e2a2ee89e800000000 class=gate-dead`, reason "closeout report already exists (docs/status)". That guard needs a living pool process; the death of 17:55:58 killed it.
- **The chain, as the records give it:** a run commits its report and exits; the pool's verify starts a whole-flake evaluation inside the pool's 8G memory cgroup; the kernel ends it and, at the second kill, the unit; the restart waits for the admission condition; the new process finds the lease expired, releases and re-claims; the claim-time preflight does not close a status task; `attempts` stays at 0.
- **Rows that own the fix:** `TODO_LIST.md:938` (an OOM kill of the pool unit ends every run in it), `TODO_LIST.md:4312` (the verify walk of a docs-only commit), and the row this pass queues after `:4313` (the preflight's gap for status tasks, items (i) and (ii)). Rows `:1734`, `:2026`, `:2036`, `:3879` and `:4061` name the same family from 2026-10; when one of them lands, the others are read for a tick by reference.
- **The cost:** thirteen agent runs of 25 to 60 minutes for one window; this pass about 25 minutes.
- **This run's counter-measures:** the skeleton and the early verdict file were written in one command at minute 4 of the claim; the fill and its commit are taken under the daemon-pause lease; the verdict file is overwritten with the final numbers in the same command as the commit.

### 2. Failed units on the host, read in passing at 18:08 (not diagnosed)

`ListUnitsFiltered` with `failed` names three units: `service-health-check.service`, `crm-alarm-projection-lag.service` (both failed in the fifth pass's reading too) and `pim-sync.service` (new in this reading; the `television-hook.service` of that reading is no longer in the set). The pim-sync rows a grep on the name lists in `TODO_LIST.md` were not read against this failure. The battery of the 15:38 deploy exited 3 on one new check (`Service Sanity CPU`, `tq-agent-pool=420%CPU`), by the deploy-triage report of 18-01.

### 3. Noticed in passing: the pool's own read-model projection is dead

At each start of the pool (17:58:01 in this window) its journal says `projection worker died: restart budget exhausted projection=readmodel failed_at=2027-01-01T01:40:16.725Z`. The nearest row, `TODO_LIST.md:1356`, names the read-model poison fact that kills tq-serve's projection worker (dead since 2026-11-25); whether the pool's worker dies of the same fact was not read, and a grep for `projection worker died`, `restart budget exhausted` and `readmodel` over `TODO_LIST.md` and `docs/todo/` finds no row that names the pool's own worker. Reported here, not queued: the ask belongs to the owner of row 1356.

### 4. Documentation debt found by this pass

- `CHANGELOG.md` carries the window's entries (lines 27, 75 and 117 re-read: the workflow, the whole-TLD gate, the `.be` stopgap); `FEATURES.md`, `ROADMAP.md` and the root `README.md` were not re-read (by citation: nothing of this window changed since the fifth pass, and this pass changed no code).
- Rows `TODO_LIST.md:4312` and `:4313` (the fourth pass's) have no entry in any `docs/todo/*.md` library (a grep on their titles): the gate pairs a queue row with a library row, so these two read as unpaired. Not repaired here (`docs/todo/` is outside this prompt's scope list); the row queued by this pass shares that gap and says so.

## e) WHAT WE SHOULD IMPROVE

1. **The sixth dispatch (recorded as the prompt asks).** One window, thirteen claims, five reports before this one. The dedup grep held each time; what fails is the close (d) #1). The OOM cause has its rows (938, 4312); the gap in the pool's own way out is new: a status task with a footer commit is still re-run. One row queued.
2. **A status report the pool can find.** Either the footer rule learns the status payload or the done prompt writes its report where signal 4 looks; until then every re-fire of a status task is a paid run. (The same row.)
3. **One family, eight rows.** The loop is queued as rows 938, 1734, 2026, 2036, 3879, 4061, 4312 and the new one. A re-verification pass that finds new evidence appends it to its report and resists an eighth ask (the fifth pass did; this one queues one because its mechanism is new). When the fix lands, the family is ticked together.
4. **A short re-verification is the right size.** This file came out the size of the earlier passes (about 25 KB) for the same content by citation; a next pass of this window, if the owner leaves the task open, should be shorter still.
5. **Keep the skeleton, the early verdict and the lease in one command** (minute 4 here), and the fill under one lease with one commit.

## f) UP TO 50 NEXT THINGS

Ordered by value. "Row" means the row exists in `TODO_LIST.md`; one row was queued by this run.

1. **Row `:938` and row `:4312`, with the kernel lines of d) #1 as their evidence:** the fix that ends this loop and the deaths of the pool.
2. **The row after `:4313`** (the done preflight's gap for status tasks, d) #1 (i) and (ii)).
3. **Row `:4313`** (the owner question of g) #1).
4. Rows `:4299` and `:4300` (the pins of the two mint fixes), `:4309` (the `restartTriggers` audit), `:4310` (the post-deploy leg), `:4311` (the drain budget).
5. Row `:4301` (the two deploy-gate legs; generation 1110 is a `-dirty` generation).
6. Rows `:4302`, `:4303`, `:4304` (format and lint of task E's Nix files; the `paperlesswf` legs; the library twins).
7. The three failed units of d) #2: read each once and name the row that owns it (`pim-sync.service` first: new).
8. Row `:1356` read once against the pool's own projection worker (d) #3).
9. The wedge check in the live Gatus configuration, read once.
10. By citation of the earlier passes' f): the CI deploy key, the Observable imports push, the polkit owner part, the relay question, E item 4, the `DOMAIN_LANGUAGE` entry.

## g) UP TO 3 QUESTIONS

1. **Shall the status task of this window be cancelled by hand?** Row `:4313` holds the fourth pass's question (dismiss it, or keep it as the test case for the pool's close), unchanged and not asked twice. With thirteen claims and the mechanism of d) #1 read, this pass's recommendation is to cancel it: a further claim can only repeat this report, and the fix of rows 938, 4312 and the new row is proven on a task that costs less.
2. By citation, unchanged and not re-asked: gate A4 (row `:4306`) and the Caddy TLS wedge issue (row `:4307`).

## h) BAND DRIFT

**None recorded.** Read fresh at 18:08:02: `TQ_DB=/mnt/pool/services/tq/tq.db tq facts --after 0 --type task.reprioritized` answers `(0 facts)`; the control `--type task.dead-lettered` answers `(631 facts)`, so the query ran. No priority of the window moved in the journal's record; this is the sixth pass that reads the same.

## Docs-health log

- **This report**, filled in place over the skeleton `aaecff681` under the daemon-pause lease; one commit carries the fill with the footer.
  formatted through `dprint fmt --stdin md` after a copy-first test (word cores, backtick counts and fence lines equal before and after; the tables are the formatter's).
- **`docs/status/README.md`:** the index entry of this report at the top.
- **The 17-17 report:** a dated addendum at its end (the end of its claim, the kernel's two kills, the preflight's two facts). Its body is not rewritten.
- **`AGENTS.md`:** one dated addition inside the correction of the 2026-12-21 bullet on the pool's gate (the second death, the preflight's gap for status tasks, the pointer to this report). No other line touched.
- **`TODO_LIST.md`:** one row appended after `:4313` (the done preflight's gap for status tasks; its library link is `docs/todo/upstream.md`, and the library row itself was not written: `docs/todo/` is outside this prompt's scope list). No tick, no row reworded or deleted; every open row of the window is still open.
- **Not edited, on purpose:** `CHANGELOG.md` (the window's three entries stand, lines 27, 75 and 117 re-read), `FEATURES.md`, the root `README.md`, `ROADMAP.md`, `docs/DOMAIN_LANGUAGE.md`: nothing of this window changed since the fifth pass read them, and this pass changed no code.
- **Not archived:** no report moved to `docs/status/archived/`. The window keeps open follow-up rows, and a move is a rename, which puts the commit through the hook's whole-flake walk.

## Self-review

- **Claims and their evidence.** Every file:line of a) and b) was read at `f1585bee9` (`rg -n`, `sed -n`, `ls`); every LIVE line was read on the host between 18:08 and 18:17; the journal figures come from one `tq show` dump and two `tq facts` queries with a control; the kernel's and the unit's lines from dated journal reads; the preflight's behaviour from three lines of the pool's journal and three places of a source checkout that may be ahead of the running binary.
- **Not verified by this run:** the first four reports' bodies beyond what the fifth cites; the three closeouts; the VM tests and negative legs (none rebuilt); which gate of the preflight returned not-done for this task, and whether the running pool's binary matches the checkout read; that the two killed `nix` processes are this repo's verify walks (the fifth pass's caveat stands: their memcg and the timing say so, no line names the gate); the live Gatus configuration; the three failed units; `FEATURES.md` and the root `README.md`.
- **A claim this report makes that a reviewer should check first:** that signal 1 of the done preflight does not cover status tasks. It rests on one claim that went to an agent eleven seconds before the rule completed an `agent` task, on eleven footer commits on master at that minute and on a sub-second scan; the gate that returned not-done was not read.
- **What this run would do differently:** its first health probe (`curl -s` with no code shown) printed an empty line and was nearly read as a dead endpoint; a probe prints its code. And a `tail` over a filtered journal cut the lines it was written to find; a grep for the lines' own words came first the second time.

_Attribution:_ written by the status reporter of the done prompt (task `000001a2c98ba4554b7befc489b700000000`), one session, 2027-01-01 17:59 to about 18:30 CET.

---

**Addendum (2027-01-01 19:15 CET, the [seventh pass](./2027-01-01_19-03_re-verification-seventh-pass-done-prompt-five-task-window-20261224-20261230-landings-green-at-head-fourteenth-claim-loop-after-a-committed-fill-band-drift-self-review.md)).** This report's run ended about 18:30 and its fill is complete on master (`0155bccba`, 18:25:32), and its task was still re-claimed. The pool's walk of that commit was killed inside the pool's memory cgroup at 18:39:00 (`nix`, anon-rss 8,197,848 kB) and again at 18:44:12 (`nix`, anon-rss 8,168,900 kB); the unit died `oom-kill` at 18:44:12, its restart was refused by the admission condition at 18:44:42, and it started at 18:54:00. The claim of `worker-80819` was released `lease-expiry` and re-claimed by `worker-40866` in the same millisecond (18:54:00.918, journal facts 44471 and 44472), 28 min 28 s after the footer commit. The done preflight completed a second `agent` task of go-taskqueue on its footer at 18:54:01, and the pool's own worker-death alert failed on a timeout at 18:54:16. The body above is not rewritten.
