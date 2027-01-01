# Re-verification (fifth pass) of the done prompt over the five-task window of 2026-12-24 to 2026-12-30: whole-TLD eval gate, polkit verification row, drive-ingest fixture hardening, Miniflux gate-proof block, Paperless "Apply AI suggestions" workflow — landings re-read at HEAD, the mechanism of the loop read from the kernel's journal, band drift from the journal, self-review

**Created:** 2027-01-01 17:17 CET (skeleton, commit `169117477` on `70a71d850`), filled in place 17:28 to about 17:45 CET · the status reporter of the queue's done prompt (task `000001a2c98ba4554b7befc489b700000000`), its twelfth claim (`worker-61971`, claimed 17:11:02) · the tree was read at `169117477` between 17:11 and 17:27; its tree is `70a71d850` plus the skeleton. HEAD moved to `68c014c54` at 17:32:26, a commit of another session (`fix(deps): float go-taskqueue interim to ce9e8891`) that touches `flake.lock` and `flake.nix` and none of the files cited below.

> **Read this first on a resume.** This file was committed as a skeleton of eight placeholders at `169117477`. It is filled: no placeholder line remains. A reader who finds a section that still says it is a placeholder is looking at the skeleton commit, not at this text.

**Why a fifth pass and not a fifth full report.** The dispatch-time window dedup (each of the five task ids and the window's span against `docs/status/README.md` and `docs/status/`) found four reports of this window, listed below. So sections a) to d) are satisfied by citation to those four; this pass re-grepped their headline landings at HEAD, re-read the live state, read the release that caused this dispatch down to the kernel's own lines, and read band drift fresh from the journal. Nothing was re-derived from the task ids, and the three closeouts under `docs/status/tasks/` were not re-read (their content stands in the first report).

| Earlier report                                                                                                                                                                                                                                                                                   | Role                             |
| ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ | -------------------------------- |
| [the done-prompt report of 2026-12-31 07-46](./2026-12-31_07-46_done-prompt-five-task-window-20261224-20261230-whole-TLD-gate-caddy-wedge-error-page-headers-drive-ingest-fixture-canary-bounced-turso-known-red-miniflux-gate-proof-paperless-apply-ai-workflow-full-status-self-review.md) | the full window report (first pass) |
| [the re-verification of 2027-01-01 14-45](./2027-01-01_14-45_re-verification-done-prompt-five-task-window-20261224-20261230-same-window-second-pass-landings-rechecked-at-head-outage-of-2026-12-31-over-ai-meter-and-paperless-live-again-a-to-h.md)                                            | the second pass                  |
| [the re-verification of 2027-01-01 15-48](./2027-01-01_15-48_re-verification-third-pass-done-prompt-five-task-window-20261224-20261230-whole-TLD-gate-polkit-row-drive-ingest-miniflux-gate-proof-paperless-apply-ai-landings-rechecked-at-head-band-drift-self-review.md)                                 | the third pass                   |
| [the re-verification of 2027-01-01 16-38](./2027-01-01_16-38_re-verification-fourth-pass-done-prompt-five-task-window-20261224-20261230-whole-TLD-gate-polkit-row-drive-ingest-miniflux-gate-proof-paperless-apply-ai-landings-rechecked-at-head-band-drift-self-review.md)                                 | the fourth pass                  |

**Provenance.** Sources: the fourth report, read in full; the first three by what the fourth cites of them; the queue journal (`tq show` of the task, dumped once to `~/.cache/tq-reverify-2027-01-01-fifth/show.txt` at 17:14:46, its header read again at 17:22:30); the tree at HEAD (`rg -n`, `sed -n`, `ls`); the live host between 17:11 and 17:27 (`readlink` of the profile links, `nixos-version --json`, the newest deploy log, bus properties of seven units, `/health` over a bash `/dev/tcp` socket, the journals of the key mint and the proxy, the journal of the pool unit, the kernel's own journal, the command line and the cgroup of the pool's process, `stat` of the verify log); two `tq facts` queries with a control.

## a) FULLY DONE

**By citation.** The a) of the 07:46 report stands as re-read by the 14:45, the 15:48 and the 16:38 reports: tasks A, B, C, D and E are landed. Each headline landing of the fourth pass's table was re-grepped at HEAD `169117477` between 17:22 and 17:24; every one is green, and no line moved (the commits since the fourth pass's reading touch status documents, `TODO_LIST.md`, `flake.lock` and `flake.nix` alone):

| Landing                        | Read at HEAD `169117477`                                                                                                                                                                                                                                                                                            | Verdict |
| ------------------------------ | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ------- |
| A 1, the whole-TLD gate       | `modules/nixos/services/dns-blocker.nix:233`, `:289`, `:844` (`singleLabelKeys`), `:1513`, `:1515`; `scripts/lib/dns-blocker-single-label-gate.sh`; `flake/parts/checks/dnsblockd-guards.nix:179`; six `dnssinglelabel` hits in `scripts/negative-test-lints.sh`                                                        | GREEN   |
| A 2, the TLS wedge             | `modules/nixos/services/gatus-config.nix:613`; `docs/drafts/2026-12-23_caddy-tls-wedge-after-rejected-load-issue.md`; `docs/services/caddy.md:478`                                                                                                                                                                   | GREEN   |
| A 5, error-page headers        | `modules/nixos/services/caddy.nix:329` (`securityHeaderLines`), `:353` (`errorRouteHeaders`), `:914` (the `admin off` assertion), `:995` (rendered)                                                                                                                                                                | GREEN   |
| B, canary and mail failures    | `flake/parts/checks/selftests.nix:1148` (`mail-relay-verdicts-selftest`) and `:1159` (`mail-relay-canary-selftest`); the six scripts and the module not re-listed                                                                                                                                                  | GREEN   |
| C, drive-ingest legs 7d and 7e | `scripts/test-drive-paperless.sh:30-36` (the two legs in the file's header); nine `driveingest` hits in `scripts/negative-test-lints.sh`; `flake/parts/checks/fixtures-drive-ingest.nix`                                                                                                                          | GREEN   |
| D, Miniflux gate proof         | `docs/services/miniflux.md:122` (the block's heading); `tests/test-miniflux.nix:188` (`ssoonly`), `:190` (`nooidc`); `docs/services/paperless.md:73`                                                                                                                                                               | GREEN   |
| E, the workflow                | `modules/nixos/services/paperless.nix:60`, `:68`, `:287` (the option), `:723` and `:731` (the two assertions); `tests/test-paperless.nix:214` (`workflows`), `:417`; `platforms/nixos/system/configuration.nix:1137` (the `paperless-ai` client entry)                                                            | GREEN   |
| the two fixes of the key mint  | `modules/nixos/services/ai-meter.nix:474` (`pkgs.diffutils`), `:890` (`restartTriggers`)                                                                                                                                                                                                                          | GREEN   |

Two lines of the fourth pass's citations sit where this pass's grep found a neighbour (B: `:1135` against `:1148`; E: `:212` against `:214`), and one of its lines was not re-read (`paperless.nix:1616`): no commit touched those files between the two readings, so these are lines cited differently, not lines that moved.

**LIVE, read between 17:11 and 17:26 (what moved since the fourth pass's reading of 16:43 to 16:44: nothing on the host):**

- **The host still runs generation 1110**, a `-dirty` revision (`configurationRevision` `efe9934360099c65a2d49a49c2fcb15276e0e1e2-dirty`, kernel `7.4.0`): the profile, the newest `system-N-link` and `/run/current-system` agree (`bqr6wcc6nqmj5yqrfzdqhqrkqkxl8q9j`).
- **No newer deploy.** The newest deploy log is still `2027-01-01_15-38-04.log`, whose tail reads `deploy exited code=3 at 2027-01-01 16:06:59 after 1735s`.
- **No start or stop of the key mint or of the proxy since 16:50** (0 lines of `Starting`, `Started`, `Finished`, `Stopping`, `Stopped`); the control, the same pipeline over the window since 15:45, prints the sequence of 15:50:52 to 15:51:07. The seventh observation of the mint before the proxy stands; none was added.
- **Serving:** `ai-meter`, `ai-meter-keys`, `paperless-web`, `paperless-task-queue`, `paperless-scheduler`, `paperless-consumer` and `paperless-dashboard-provision` all `active` at 17:26:06; `127.0.0.1:8107/health` answers `{"status":"ok"}` at 17:22:30.

## b) PARTIALLY DONE

Each open row of the window re-read at HEAD; each is still open (`- [ ]`):

1. **Row `TODO_LIST.md:4299`** (the pin of the mint's ordering): `tests/test-ai-meter.nix` holds neither `restartTriggers` nor `diffutils` (0 matches). OPEN.
2. **Row `:4300`**: the persistent branch still reads `! cmp -s` at `modules/nixos/services/ai-meter.nix:508` and `:513`. OPEN.
3. **Rows `:4301`** (the two deploy-gate legs), **`:4302`** (format, lint and walk of task E's Nix files), **`:4303`** (`paperlesswf`), **`:4304`** (the two library twins), **`:4309`** (the `restartTriggers` audit), **`:4310`** (the post-deploy leg), **`:4311`** (the drain budget): their `- [ ]` state was read in the block of lines 4294 to 4312 (15 open, 3 ticked); their files were not re-read (by citation of the fourth pass's b)). OPEN.
4. **The fourth pass's two rows**, `:4312` (the pool's verify gate behind docs-only report commits) and `:4313` (its question to the owner): appended, open.
5. **By citation of the 14:45 report's b) #4** (not re-read): the CI deploy key, the Observable imports push, the polkit owner part, the relay question, E item 4.

No tick: the three `[x]` rows of this window (`:4294`, `:4298`, `:4305`) are the earlier passes' ticks, and nothing else of the window is done.

## c) NOT STARTED

By citation of the fourth pass's c); none of it was read in this pass either:

- The wedge check in the live Gatus configuration (the check's definition stands at `gatus-config.nix:613`).
- B's canary timer (the second pass: weekly, due 2027-01-04 00:00).
- The DOMAIN_LANGUAGE entry for `llmUpstream` and "AI suggestions" (the 07:46 report's f) #9).
- The Caddy wedge upstream issue (row `:4307`, blocked) and the Caddy watchdog decision.
- The pool's verify gate: nothing in this tree changed it between the fourth release and this dispatch (d) #1).

## d) TOTALLY FUCKED UP

### 1. The done prompt's loop, fifth turn: its mechanism read this time from the kernel's and the unit's own lines

- **The release.** Journal of the task (`tq show`): fact 44408 at 17:11:02.142 `task.released`, owner `worker-80942` (the run that wrote the fourth pass; its fill commit `70a71d850` at 16:54:42), reason `lease-expiry`; fact 44409 at the same millisecond, `task.claimed worker-61971` (this run). The fourth pass's claim lasted 38 minutes and was released 16 min 20 s after its complete fill commit.
- **Twelve claims, four reports, no completion.** `task.claimed` facts at 2026-12-31 01:41:41, 07:42:33, 10:58:02, 16:59:59; 2027-01-01 02:40:17, 08:40:13, 08:40:55, 14:41:26, 14:41:33, 15:42:10, 16:33:00 and 17:11:02 (the ones before 16:33 by citation of the fourth pass, the rest read in the dump of this run). Four releases carry `lease-expiry` (10:58:02, 15:42:10, 16:33:00, 17:11:02), each re-claimed within 25 ms.
- **The task's record** (header read 17:22:30): `attempts: 0` of `maxAttempts: 3`, `status: running`, `leaseOwner worker-61971`, `dedupKey` `status:SystemNix:000001a2c713e5f37a501cdfc93400000000`. Twelve claims burned no attempt. The lease is five minutes long and renewed while the pool lives: `leaseExpires` is `updatedAt` plus five minutes in both reads (17:13:32 to 17:18:32; 17:22:17 to 17:27:17).
- **What ends each claim (new in this pass).** The kernel's journal (`_TRANSPORT=kernel`, 16:55 to 17:11): at 17:00:50 the memory cgroup's OOM killer ended `nix`, pid 3827008, `anon-rss:6803724kB`, with `oom_memcg=/system.slice/tq-agent-pool.service` and `task_memcg=/system.slice/tq-agent-pool.service`, invoked by `crush`; at 17:04:05 a second `nix`, pid 3956150, `anon-rss:6296984kB`, in the same memcg. Those are the two `Killed process` lines of the kernel's journal between 16:25 and 17:11.
- **The pool unit's own journal.** pid 2271692 logged its last harvest tick at 16:58:02. At 17:04:18 `Main process exited, code=killed, status=9/KILL`, `Failed with result 'oom-kill'`, `Consumed 52min 27.362s CPU time over 31min 18.569s wall clock time, 8G memory peak, 4G memory swap peak`. At 17:04:48 `Scheduled restart job, restart counter is at 1`, then `Condition check resulted in tq agent-pool (...) being skipped`, with two processes left running (`go`, `link`); which condition held the start is not read. At 17:11:00 the unit started again (pid 227863), and at 17:11:02 it released and re-claimed this task.
- **The verify log was written again and cut again.** `~/.local/state/tq/logs/000001a2c98ba4554b7befc489b700000000.verify-failure.log`: 10,429 bytes, 124 lines, 51 `checking derivation` lines, no `error` line, no verdict line; last written 17:00:54, four seconds after the first kill, inside `checking derivation checks.x86_64-linux.hermes...`. The fourth pass read it at 41,975 bytes and 16:19:10.
- **The wrapper is on, and the walk was inside the cgroup.** The command line of pid 227863 carries `--verify-wrapper` (read 17:26:58) and the pool's banner says `verify enforced`; the kernel names the pool's memcg as the `task_memcg` of both killed `nix` processes. So a verify walk of a docs-only report commit ran inside the pool's 8G bound although the pool passes the wrapper. That contradicts the sentence of `AGENTS.md` that since generation 1079 each gate runs in a scope of its own; the sentence carries a dated correction since this pass (docs-health log). Which gates the wrapper covers, and why this one stayed inside, is not established.
- **The chain, as the records give it:** a run commits its report and exits; the pool's verify starts a whole-flake evaluation; it outgrows the pool's memcg; the kernel ends it and the unit dies `oom-kill`, so the renewals stop; systemd starts the unit again; the new process finds the lease expired, releases and re-claims; `attempts` stays at 0, so nothing counts the loop. Rows that own the fix: `TODO_LIST.md:4312` (skip the walk for a docs-only commit, or run it in a scope of its own that always writes a verdict) and `TODO_LIST.md:938` (an OOM kill of the pool unit ends every run in it, and each comes back as a repeat prompt; open since 2026-12-23). **No row minted:** this pass adds evidence to those two, not a third ask.
- **The cost:** each turn is one agent run of 25 to 60 minutes that can only repeat the last report, and each death of the pool ends every run of every other repo in it.
- **This run's counter-measures:** the verdict file `/tmp/tq-verdict-862379344.json` was written at 17:22:30 with the skeleton's path (264 bytes, read back), before the fill; it is overwritten with the final numbers in the same command as the fill commit. The skeleton was committed at minute 6 of the claim; the fill commit starts at about minute 30.

### 2. Failed units on the host, read in passing at 17:22 (not diagnosed)

`ListUnitsFiltered` with `failed` names three units: `television-hook.service` (`Failed to start` at 17:21:27, after 38.6 s), `crm-alarm-projection-lag.service` (`exit-code` at 17:22:48) and `service-health-check.service` (`exit-code` at 17:15:10, then `Triggering OnFailure= dependencies`). Nine lines of `TODO_LIST.md` name the first unit and ten the alarm (not read); none names the third by name. The six FAIL lines of the battery of 16:06 (the fourth pass's d) #2) were not re-probed.

### 3. Documentation debt found by this pass

- One sentence of `AGENTS.md` (the 2026-12-21 bullet "A pool's gate must not run inside the pool's cgroup") claimed more than the host keeps; corrected inline, dated.
- The fourth pass's "not established" (which of the gate or the close loses the completion) is answered by a dated addendum at that report's end.

## e) WHAT WE SHOULD IMPROVE

1. **The fifth dispatch (recorded as the prompt asks).** One window, twelve claims, four reports before this one. The dedup grep held each time (this pass is a re-verification of about half an hour, not a full derivation); what fails is the close, and d) #1 names its mechanism from the kernel's and the unit's own lines. Rows 938 and 4312 own the fix; this pass's evidence lives in d) #1 because a row's text cannot be extended under the tick-only rule.
2. **A looping status task is dismissed by hand once its loop is measured** (g) #1; row `:4313` holds the question and is unanswered).
3. **A claim about where a gate runs is proven by the cgroup of the process, not by a flag on a command line.** The kernel's OOM line (`task_memcg=`) or `/proc/<pid>/cgroup` is the read; the flag stood in `AGENTS.md` as the proof for eleven days. A practice, no row.
4. **By citation of the fourth pass's e) #2 and #4:** the queue could see the loop at dispatch (row `:4061`), and a done-prompt run budgets its commit into its clock (done here: skeleton at minute 6, fill at about minute 30).
5. **The verdict file is written early, then overwritten in the same command as the fill commit** (byte count read back after each write).

## f) UP TO 50 NEXT THINGS

Ordered by value. "Row" means the row exists in `TODO_LIST.md`; nothing was queued by this run.

1. **Row `:938` and row `:4312`, with the kernel lines of d) #1 as their evidence:** the highest-value fix in this list; it ends this loop and the deaths of the pool.
2. **Row `:4313`** (the owner question of g) #1).
3. The verdict and lease rows with this window as their measured cost: `:1734`, `:2026`, `:2036`, `:3879`, `:4061` (by citation of the earlier passes).
4. Rows `:4299` and `:4300` (the pins of the two mint fixes), `:4309` (the `restartTriggers` audit), `:4310` (the post-deploy leg), `:4311` (the drain budget).
5. Row `:4301` (the two deploy-gate legs; generation 1110 is a `-dirty` generation).
6. Rows `:4302`, `:4303`, `:4304` (format and lint of task E's Nix files; the `paperlesswf` legs; the library twins).
7. The six failed smoke checks of the battery of 16:06 and the three failed units of d) #2: read once whether each is still red and which row owns it.
8. The wedge check in the live Gatus configuration, read once (five passes have not).
9. By citation of the earlier passes' f): the CI deploy key, the Observable imports push, the polkit owner part, the relay question, E item 4, the DOMAIN_LANGUAGE entry.

## g) UP TO 3 QUESTIONS

1. **Shall the status task of this window be cancelled by hand?** Row `:4313` holds the fourth pass's question (dismiss it, or keep it as the test case for the pool's close), unchanged and not asked twice. With d) #1 measured, this pass's recommendation is to cancel it: a further claim can only repeat this report, and the fix of rows 938 and 4312 is proven on a task that costs less than one whose every turn writes a report.
2. By citation, unchanged and not re-asked: gate A4 (row `:4306`) and the Caddy TLS wedge issue (row `:4307`).

## h) BAND DRIFT

**None recorded.** Read fresh at 17:22:30: `TQ_DB=/mnt/pool/services/tq/tq.db tq facts --after 0 --type task.reprioritized` answers `(0 facts)`; the control `--type task.dead-lettered` answers `(631 facts)`, so the query ran. No priority of the window moved in the journal's record; this is the fifth pass that reads the same.

## Docs-health log

- **This report**, filled in place over the skeleton `169117477` (the skeleton commit carries the task's footer). The fill and the three edits below were written between 17:34 and 17:40 without the daemon-pause lease, and the auto-commit daemon took each one within a minute as a footerless `chore: auto-commit`: the addendum (`8c7f4d1a0`, 17:34:26), the index entry (`72c4246a9`, 17:37:31), the `AGENTS.md` correction (`9862ea217`, 17:39:54) and this report's fill (`35ddb3e91`, 17:42:22). This paragraph rides the follow-up commit that carries the footer, taken under the lease; no history was rewritten.
- **`docs/status/README.md`:** the index entry of this report at the top.
- **The 16:38 report:** a dated addendum at its end (the kernel's lines, the end of its claim). Its body is not rewritten.
- **`AGENTS.md`:** one dated correction inside the 2026-12-21 bullet on the pool's gate (the post-exit verify walk ran inside the pool's memcg with the wrapper on the command line; the kernel's two kills; the pointer to this report and to rows 938 and 4312). No other line touched.
- **`TODO_LIST.md`:** no row appended, no tick, no row reworded or deleted. The one candidate (the verify walk inside the pool's memcg although the wrapper is passed) is the ask of rows 938 and 4312; every open row of the window is still open.
- **Not edited, on purpose:** `CHANGELOG.md`, `FEATURES.md`, the root `README.md`, `ROADMAP.md`, `docs/DOMAIN_LANGUAGE.md`: nothing of this window changed since the fourth pass read them, and this pass changed no code. `docs/todo/*.md` is outside this prompt's scope list.
- **Not archived:** no report moved to `docs/status/archived/`. The window keeps open follow-up rows, and a move is a rename, which puts the commit through the hook's whole-flake walk.
- **Not formatted:** this file did not go through dprint (the run's clock went to its commit); its tables are hand-written.
- **Concurrent activity:** `68c014c54` (`flake.lock`, `flake.nix`) landed at 17:32:26 between the skeleton and this fill; it is not this run's and touches none of the cited files. The four `chore: auto-commit` commits named above are this run's own files, each taken by the daemon within a minute of its write.

## Self-review

- **Claims and their evidence.** Every file:line of a) and b) was read at `169117477` (`rg -n`, `sed -n`, `ls`); every LIVE line was read on the host between 17:11 and 17:27 (profile links, `nixos-version --json`, the deploy log's tail, bus properties with object paths built by real bash, a `/dev/tcp` probe, journals with full dates, the kernel's journal, `/proc/227863/cmdline` through `scripts/redact-argv.sh`, `/proc/227863/cgroup`, `stat` of the verify log); the journal figures come from one `tq show` dump, one header re-read and two `tq facts` queries with a control.
- **Not verified by this run:** the first three reports' bodies beyond what the fourth cites; the three closeouts; the VM tests and negative legs (none rebuilt); which gates the verify wrapper covers and why the killed walk stayed in the pool's memcg; the condition that held the pool's restart from 17:04:48 to 17:11:00; the releases before 16:33 beyond their journal lines; the live Gatus configuration; `FEATURES.md` and the root `README.md`; whether the failed smoke checks and the three failed units are owned and still red; whether rows 4299 to 4311 were dispatched since they were queued.
- **A claim this report makes that a reviewer should check first:** that the two killed `nix` processes are the pool's verify walks of report commits. It rests on their memcg in the kernel's lines, the verify log's last write four seconds after the first kill, and their timing after the fourth pass's exit; no journal line names the gate that ran them.
- **A claim this report keeps small on purpose:** the chain is read for the release of 17:11:02 alone; that the three earlier `lease-expiry` releases ended the same way is an inference from one line of the pool's journal (its unit had run 31 minutes at 17:04:18, so it was started at 16:33, the minute of the third release).
- **What this run would do differently:** its first skeleton command died on an unused argument check (no marker was left, the deadman found nothing), and two bus probes used systemd-escape's `\x2d` form where the object path wants `_2d` and `_2e`; both cost a turn and neither changed a reading. And it held the lease for the skeleton commit alone: the four writes of the fill went out without it, so each became a footerless commit of the daemon within a minute (docs-health log). The lease belongs to every write of a run, from the first to the commit.

_Attribution:_ written by the status reporter of the done prompt (task `000001a2c98ba4554b7befc489b700000000`), one session, 2027-01-01 17:11 to about 17:48 CET.

---

**Addendum (2027-01-01 18:21 CET, the sixth pass).** The claim that wrote this report (`worker-61971`, claimed 17:11:02) was released at 17:59:48.192 on `lease-expiry`, 14 min 24 s after its footer commit `8acca9cf1` (17:45:24), and the task was re-claimed in the same millisecond for the [sixth pass](./docs/status/2027-01-01_18-03_re-verification-sixth-pass-done-prompt-five-task-window-20261224-20261230-whole-TLD-gate-polkit-row-drive-ingest-miniflux-gate-proof-paperless-apply-ai-landings-rechecked-at-head-band-drift-self-review.md). What ended it: the kernel's OOM killer ended two `nix` walks inside the pool's memory cgroup at 17:52:01 and 17:55:58, the pool unit died `oom-kill` at 17:55:58, its restart was refused by the admission condition at 17:56:28 and 17:57:00, and it started again at 17:58:00. Two facts this report did not have: the pool's claim-time done preflight completed an `agent` task of go-taskqueue on its footer at 17:59:59 but handed this `status` task to a thirteenth run with eleven footer commits on master, and no report of this task has the name its fourth signal reads. Both are in d) #1 of the sixth pass.
