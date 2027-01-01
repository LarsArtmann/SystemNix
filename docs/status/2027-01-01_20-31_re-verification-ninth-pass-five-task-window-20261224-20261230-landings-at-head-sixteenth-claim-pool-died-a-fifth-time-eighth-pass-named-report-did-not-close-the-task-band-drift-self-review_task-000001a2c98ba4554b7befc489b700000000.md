# Re-verification (ninth pass) of the done prompt over the five-task window of 2026-12-24 to 2026-12-30: the landings re-read at HEAD, the sixteenth claim, the pool's fifth death, and the eighth pass's named report did not close the task — band drift, self-review

**Created:** 2027-01-01 20-31 CET (skeleton `f276cc32a`, walked by the hook in 2 min 45 s and committed 20:33:47 on `00fd9ecd2`) · the status reporter of the queue's done prompt (task `000001a2c98ba4554b7befc489b700000000`), its sixteenth claim (`worker-61395`, claimed 20:21:01.396 CET after a `lease-expiry` release of `worker-1761`, the run of the eighth pass, in the same second; journal facts 44501 and 44502) · filled in place from 20:40 CET · the tree was read at `00fd9ecd2` between 20:32 and 20:38, and no landing file moved to `824561c92`.

> **Read this first on a resume.** This file was committed as a skeleton at `f276cc32a` and is filled: no placeholder remains.

**Why a ninth pass and not a ninth full report.** The dispatch-time window dedup found eight reports of this task set (one full, seven re-verifications). Sections a) to c) are satisfied by citation; this pass re-grepped the headline landings at HEAD, re-read the live state, read the pool's fifth death from the kernel's and the unit's lines, and read band drift fresh. Three things are new. The eighth pass predicted that its report, named for the done preflight, would complete this task at its next claim without an agent run: it did not (d) #1). The gate that returned not-done was read, and it voids one alternative of an open queue row (d) #1, e) #3). One landing file moved under another session (a).

| Earlier report                                                                                                                                                                                                                                                                                | Role                             |
| -------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | -------------------------------- |
| [the re-verification of 19-54, the eighth pass](./2027-01-01_19-54_re-verification-eighth-pass-done-prompt-five-task-window-20261224-20261230-landings-rechecked-at-head-fifteenth-claim-report-named-for-the-done-preflight-band-drift-self-review_task-000001a2c98ba4554b7befc489b700000000.md) | the earlier report, read in full |
| [the done-prompt report of 2026-12-31 07-46](./2026-12-31_07-46_done-prompt-five-task-window-20261224-20261230-whole-TLD-gate-caddy-wedge-error-page-headers-drive-ingest-fixture-canary-bounced-turso-known-red-miniflux-gate-proof-paperless-apply-ai-workflow-full-status-self-review.md)                 | the full window report          |
| the six passes between                                                                                                                                                                                                                                                                       | by what the eighth pass cites    |

**Provenance.** Sources: the eighth pass, read in full; the task record (one `tq show` dump, `~/.cache/tq-reverify-2027-01-01-ninth/show.txt`, at 20:23) and one control dump of an `agent` task; two `tq facts` queries with a control; the tree (`rg -n`, `sed -n`, `git diff --stat`, `git log --grep`); the live host between 20:23 and 20:36; the kernel's journal since 20:00 and the pool unit's journal since 19:38; the go-taskqueue checkout at `b3be6668` and, for four lines, the deployed revision `8d611cb`.

## a) FULLY DONE

**By citation.** The a) of the 07:46 report stands as re-read by the eight re-verifications: tasks A, B, C, D and E are landed. Each headline landing was re-grepped at `00fd9ecd2`; `git diff --stat 00fd9ecd2 824561c92` over the same thirteen files is empty, so the reads hold at HEAD.

| Landing                        | Read at `00fd9ecd2`                                                                                                                                                                                                                                 | Verdict |
| ------------------------------ | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ------- |
| A 1, the whole-TLD gate        | `modules/nixos/services/dns-blocker.nix:233`, `:844` (the option), `:1513` to `:1515` (the assertion); `scripts/lib/dns-blocker-single-label-gate.sh`; `flake/parts/checks/dnsblockd-guards.nix:179` (the check); six `dnssinglelabel` hits in `scripts/negative-test-lints.sh` | GREEN   |
| A 2, the TLS wedge check       | `modules/nixos/services/gatus-config.nix:613` (the check's name), `:615` (its URL)                                                                                                                                                                 | GREEN   |
| A 5, error-page headers        | `modules/nixos/services/caddy.nix:329` (`securityHeaderLines`), `:353` (`errorRouteHeaders`), used at `:370`, `:389`, `:416`                                                                                                                        | GREEN   |
| B, canary and mail failures    | `flake/parts/checks/selftests.nix:1159` (`mail-relay-canary-selftest`)                                                                                                                                                                              | GREEN   |
| C, drive-ingest legs 7d and 7e | `scripts/test-drive-paperless.sh:32` to `:35` (the two legs in the file's header); nine `driveingest` hits in `scripts/negative-test-lints.sh`, `:2548` to `:2586`                                                                                  | GREEN   |
| D, Miniflux gate proof         | `docs/services/miniflux.md:122` (the block's first line); `tests/test-miniflux.nix:188` (`ssoonly`), `:190` (`nooidc`)                                                                                                                             | GREEN   |
| E, the workflow                | `modules/nixos/services/paperless.nix:290` (`llmUpstream`), `:747` to `:758` (the two assertions); `platforms/nixos/system/configuration.nix:1137` (the `paperless-ai` client entry)                                                                 | GREEN   |
| the two fixes of the key mint  | `modules/nixos/services/ai-meter.nix:474` (`pkgs.diffutils`), `:890` (`restartTriggers`)                                                                                                                                                             | GREEN   |

**One landing file moved.** Since the eighth pass's commit `2c84d8f93` another session added 27 lines to `modules/nixos/services/paperless.nix`: E's lines are three higher for the option (`:287` then) and 24 higher for the assertions (`:723` and `:729` then). Nothing of E changed.

**LIVE, read between 20:23 and 20:36 CET:** the host still runs generation 1110 (`/run/current-system` is `…-nixos-system-evo-x2-27.05.20261229.0a961f2`; the profile's newest link is `system-1110-link`). No deploy attempt since the one refused by its own battery at 18:36:54 (`/var/log/systemnix-deploys/2027-01-01_18-22-19.log`, `deploy exited code=1 … after 875s`). The box at 20:23: IO PSI some avg10 24.6 %, load 34.7, `MemAvailable` 71 GiB.

## b) PARTIALLY DONE

The open rows of the window were read at HEAD at 20:33 (`TODO_LIST.md`, 4316 lines). **Their numbers moved:** a row was inserted at `:4291` ("Television dashboard: the page says how old its picture is …") since the eighth pass read the file at `1c7014b5b`, so every row it cites below that line is one lower in its text than at HEAD. This pass names rows by title.

1. **"ai-meter: a changed client list must re-run the key mint before the proxy restarts"** (`:4300`; the eighth pass's `:4299`): `tests/test-ai-meter.nix` holds neither `restartTriggers` nor `diffutils` (0 hits). OPEN.
2. **"ai-meter-keys-mint: `cmp` is not on the mint's PATH"** (`:4301`): the persistent branch still reads `! cmp -s` at `modules/nixos/services/ai-meter.nix:508` and `:513`. OPEN.
3. **The rest:** the two deploy-gate legs of `deploy.sh` (`:4302`), the format and lint of task E's Nix files (`:4303`), the `paperlesswf` legs (`:4304`), the library twins of the window of 2026-12-23 to 2026-12-31 (`:4305`), the bank-sync key message (`:4309`), the `restartTriggers` audit (`:4310`), the post-deploy leg (`:4311`), the drain budget (`:4312`) and the four tq rows (`:4313` to `:4316`) read `- [ ]`. OPEN; their files were not re-read (by citation of the eighth pass's b)).

No tick: the two `[x]` rows inside this range (`:4299`, `:4306`) are the earlier passes' ticks, and nothing else of the window is done. This pass changed no code.

## c) NOT STARTED

By citation of the eighth pass's c); none of it was read in this pass either: the wedge check in the live Gatus configuration; B's canary timer (weekly, due 2027-01-04); the `DOMAIN_LANGUAGE` entry for `llmUpstream` and "AI suggestions"; the Caddy wedge upstream issue and the Caddy watchdog decision; the pool's verify gate, its preflight and its OOM deaths, which d) #1 adds to and a documentation pass cannot fix.

## d) TOTALLY FUCKED UP

### 1. The loop, sixteenth claim: the pool died a fifth time, and the eighth pass's named report did not close the task — the gate was read

- **The facts.** Fact 44501 at 20:21:01.396, `task.released`, owner `worker-1761` (the eighth pass's run), reason `lease-expiry`; fact 44502 in the same second, `task.claimed worker-61395` (this run), 1.4 s after the pool's `Started`. The record (read 20:23): 16 `task.claimed`, 8 `task.released`, 7 `task.requeued`; `attempts: 0`, `status: running`.
- **The fifth death.** The kernel's journal (transport `kernel`, since 20:00; the same read for 19:00 to 20:00 counts the fourth death's two lines): at 20:10:45 the memory cgroup's OOM killer ended `nix`, pid 3105711, `anon-rss:3390932kB`, and at 20:11:38 a second `nix`, pid 3167205, `anon-rss:3998276kB`; both `CONSTRAINT_MEMCG`, `oom_memcg=/system.slice/tq-agent-pool.service`. The unit: `Failed with result 'oom-kill'` at 20:11:38, after `26min 37.304s wall clock time, 8G memory peak, 4G memory swap peak`, 17 processes left running.
- **The restart.** Refused at 20:12:08 (`IO PSI some avg10=61.63% (>= 30% band)`); `Started` at 20:21:00 (`avg10=21.43% (< 30)`).
- **The verify log was written again and cut again.** `~/.local/state/tq/logs/000001a2c98ba4554b7befc489b700000000.verify-failure.log`: 1,941 bytes and 16 lines, last written 20:10 (9,937 bytes at 19:40): a new evaluation, ended while checking `nixosConfigurations.evo-x2`, no error line, no verdict. The eighth pass's final commit `2c84d8f93` is 20:08:37, so the first kill followed it by 2 min 8 s. No line names that walk as this task's (time and cgroup say so; the fifth pass's caveat stands).
- **The contradiction, and its cause.** The eighth pass wrote: "the next claim of this task should complete on it, without an agent run", on the fourth signal's glob. Its next claim was this run. The pool's journal holds no `done preflight` line at 20:21:01, and the source says why — the gate returns before its first signal:
  1. `DonePreflight` (`internal/harvest/donepreflight.go:61` to `:66` of the go-taskqueue checkout at `b3be6668`) calls `donePreflightPayload(t)` and returns `false, ""` when it is not ok, before `footerCommitExists`, `fixTicketCured`, `itemStale` and `reportExists`.
  2. `decodeHarvestPayload` (`:107` to `:119`) answers false for `decoded.Repo == "" || decoded.Prompt == ""`. **Read at the deployed revision:** the pool's binary is `tq 0.4.2 (8d611cb)` (`/run/current-system/sw/bin/tq`), and line 114 of that file at `8d611cb` is this condition.
  3. This task's payload, as `tq show` prints it, has five keys: `repo`, `project`, `completed` (five entries), `require_clean`, `timeout_minutes`. `"prompt"`: 0 hits in the dump. Control: the record of the `agent` task `000001a2d22508e9c31b874f873000000000`, dumped under the same `TQ_REDACT` (which masks token-shaped secrets in output tails, `cmd/tq/agentpool.go:487`), shows one.
  4. That is the shape, not an accident of this task: `executor.StatusPayload` (`internal/executor/status.go:46`) has no `Prompt` field; the executor builds the prompt at run time (`statusPrompt(payload)`, `:153`). At `8d611cb` that file holds the same type and the same three `Prompt` hits.
- **What follows.** Every minted `status` task is invisible to all four signals of the done preflight. No footer commit (17 on master at 20:38, 16 at the claim: `git log --grep`) and no report named `docs/status/*_task-<id>*` (on disk since 19:54, on master since `2c84d8f93`) can complete one. The only completion is the worker's own, and it is written after the executor returns: `execErr := p.runExecutor(runCtx, t)` (`internal/worker/worker.go:786`), `p.store.Complete(…)` under `execErr == nil` (`:805` to `:808`; both lines at `8d611cb` too, the second at `:485` on the preflight-done path). The executor's verify leg is the walk the cgroup kills, and with the pool it goes the completion.
- **So the loop, end to end:** a run commits and exits with its verdict; the verify walk needs more memory than the pool's 8G and 4G allow and is ended by the kernel inside the pool's unit; systemd ends the pool; the restart releases the claim as `lease-expiry` and re-claims it in the same second; the preflight that could complete it there returns at its payload gate. Nothing inside this repository can end it. Rows `:938`, `:4313`, `:4315` own the fixes; `:4314` holds the owner's question. No new row.

### 2. Failed units on the host, read at 20:36 (not diagnosed)

Four: `crm-alarm-projection-lag.service`, `health-dashboard-rediscover.service`, `pim-sync.service` and `service-health-check.service`. One changed since the eighth pass's four: `health-dashboard-rediscover.service` joined and `inboxclean-sync.service` left. Whether the sync's panic is fixed was not read (a unit also leaves the failed set when its flag is reset), so row `:4292` is not ticked.

### 3. The pool's own death alert: nothing logged at either restart

Between 19:38 and 20:21 the pool's journal holds no `worker-death` line (0 hits) and no `ERROR` line. What the ingest API accepted at both starts (19:45:01 and 20:21:01) is the `worker-exhausted` alert of the projection worker (`status=200`), whose death has rows (`TODO_LIST.md:1357`, `docs/todo/upstream.md:436`). Whether the two deaths of that stretch (19:43:05, 20:11:38) reached their page is therefore not known from this log; the row "tq: the pool's worker-death alert is not delivered when the pool comes back after a storm" (`:4316`) owns the ask, and this reading refines it. No new row. One `answer poll failed` line in the same span, at 20:10:46 with `interrupted`, one second after the kernel's first kill: the kill cut the poll, not a slow API (the eighth pass's d) #3 did not repeat).

### 4. Documentation debt

The drain-budget row and the four tq rows (`:4312` to `:4316`) still have no entry in any `docs/todo/*.md` library (a grep of each title stem over `docs/todo/` finds none; the sixth to eighth passes' finding). `docs/todo/` is outside this prompt's scope list.

## e) WHAT WE SHOULD IMPROVE

1. **The ninth dispatch (recorded as the prompt asks).** One window, sixteen claims, nine reports including this one. The dedup grep held each time; what fails is the close (d) #1).
2. **The eighth pass's prediction failed where it said it was unproven.** It named two unproven preconditions of its own claim (the deployed binary's source, the payload's `prompt` key) and still staked the close on it. Both are read now, and the second was the one that mattered. Lesson: a work-around that rides a gate is read from the gate's first line, and a prediction whose precondition is named as unproven is written as a question, not as the next claim's outcome. Cost of the prediction: this claim and one more death of the pool.
3. **Row `:4315` has one alternative left.** "Extend the footer rule to status payloads, or give the status report the name the fourth signal reads": the second is void (d) #1, items 3 and 4). The fix is at the gate: teach `decodeHarvestPayload` the status shape (`repo` and `completed`), or mint a key it reads. The row also carries "(not read)" for the gate that returned not-done; that is read now, and the row text cannot be edited.
4. **Only a cancel costs nothing.** Until rows `:4313` and `:4315` land, each claim of this task is a full paid run whose verdict the pool loses when the walk is killed, and each death ends every other agent run in the unit: five deaths since 17:00. g) #1 goes to the owner with a plain recommendation.
5. **Row numbers in prose rot.** Three passes cited queue rows by line; one inserted row moved them all. Cite a row by its title (the key the gate itself uses) and give the line as of a commit.

## f) UP TO 50 NEXT THINGS

Ordered as the eighth pass ordered them, by title; no row was queued by this run.

1. **Row `:938`** ("tq agent pool: an OOM kill of the pool unit ends every run in it, and each comes back as a repeat prompt") and **row `:4313`** ("tq: the pool's verify gate walks a docs-only report commit like a code change…"), with the kernel lines of d) #1 as their evidence: the fix that ends the deaths.
2. **Row `:4315`** ("tq: the done preflight hands a re-fired `status` task to a paid agent run…"): the fix is `decodeHarvestPayload`'s `Prompt` requirement against `executor.StatusPayload`, read at `8d611cb` in d) #1.
3. **Row `:4314`** (the owner question of g) #1).
4. **Row `:4316`** (the pool's worker-death alert; d) #3 adds two restarts with no such line).
5. Rows `:4300` and `:4301` (the pins of the two mint fixes), `:4310` (the `restartTriggers` audit), `:4311` (the post-deploy leg), `:4312` (the drain budget).
6. Row `:4302` (the two deploy-gate legs; generation 1110 is a `-dirty` generation).
7. Rows `:4303`, `:4304`, `:4305` (format and lint of task E's Nix files; the `paperlesswf` legs; the library twins).
8. The four failed units of d) #2: read each once and name the row that owns it.
9. By citation of the earlier passes' f): the live Gatus wedge check, the CI deploy key, the Observable imports push, the polkit owner part, the relay question, E item 4, the `DOMAIN_LANGUAGE` entry.
10. Library twins for the five tq rows (`docs/todo/upstream.md` or `docs/todo/services.md`), once a pass may edit `docs/todo/`.

## g) UP TO 3 QUESTIONS

1. **Shall the status task of this window be cancelled by hand now?** The queue holds the question in its row "The status task of the five-task window of 2026-12-24 to 2026-12-30 … dismiss it, or leave it open as the test case for the pool's close" (`:4314`), unchanged and not asked twice. This pass's recommendation is a plain yes: nine reports cover the window and every landing is green at HEAD; the preflight cannot complete the task at any claim (d) #1), so each re-fire is a full run that ends in a lost verdict and a dead pool; and the fix can be proven on a status task minted after rows `:4313` and `:4315` land.
2. By citation, unchanged and not re-asked: gate A4 (row `:4307`) and the Caddy TLS wedge issue (row `:4308`).

## h) BAND DRIFT

**None recorded.** Read fresh at 20:35: `tq facts --after 0 --type task.reprioritized` answers `(0 facts)`; the control `--type task.dead-lettered` answers facts (the first of 2026-09-11), so the query ran. No priority of the window moved in the journal's record; this is the ninth pass that reads the same. The pool's own harvest says why at every tick: `skipped reason=blocked count=577` with "owner ruling required (enable `prioritize = true` in the deployed tq-pool.conf vs accept a manual `tq reprioritize` cadence)".

## Docs-health log

- **This report**, filled in place over the skeleton `f276cc32a` under the daemon-pause lease, as a second commit (HEAD had moved past the skeleton); the fill carries the same footer.
- **`docs/status/README.md`:** the index entry of this report filled in; the eighth pass's paragraph carries the answer to the claim it left open.
- **The eighth pass's report:** an end-of-file appendix records that its checked claim did not hold and where the gate was read. Nothing of its text changed.
- **`AGENTS.md`:** one sentence at the end of the pool-gate bullet of "Session Discipline": the preflight's payload gate, the completion after the verify leg, the row numbers of that bullet being one line low.
- **`TODO_LIST.md`:** not edited. No row appended: every finding of this pass has a row (`:938`, `:4292`, `:4313` to `:4316`), and no row of the window landed since the eighth pass read it. No tick.
- **Not edited, on purpose:** `CHANGELOG.md`, `FEATURES.md`, the root `README.md`, `ROADMAP.md`, `docs/DOMAIN_LANGUAGE.md`: nothing of this window changed since the eighth pass, and this pass changed no code.
- **Not archived:** no report moved to `docs/status/archived/` (the window keeps open follow-up rows).

## Self-review

- **Claims and their evidence.** Every file:line of a) and b) was read at `00fd9ecd2`; the LIVE lines on the host between 20:23 and 20:36; the journal figures from one `tq show` dump, one control dump and two `tq facts` queries; the kernel's and the unit's lines from journal reads with a line count as the control; the gate, the payload type, the completion order and the glob from the go-taskqueue source, four of them at the deployed revision.
- **Not verified by this run:** the seven reports before the eighth beyond what it cites; the three closeouts; the VM tests and negative legs (none rebuilt); that the two killed `nix` processes are this task's verify walks (time and cgroup say so; no line names the gate); that the version string of the deployed binary names the revision it was built from (read as given); the four failed units; whether the pool's two deaths of this stretch reached their page; the working tree of the go-taskqueue checkout as the source of a later deploy.
- **A claim this report makes that a reviewer should check first:** that a `status` payload can never pass `decodeHarvestPayload`. It rests on the struct's field list at two revisions and on one task's printed payload, not on a minted task that passed.
- **What this run would do differently:** nothing in its order; the skeleton, the verdict file and the deadman came before the first analysis. The first skeleton died on a file name over 255 bytes and held the lease for 90 seconds; the second took the commit.

_Attribution:_ written by the status reporter of the done prompt (task `000001a2c98ba4554b7befc489b700000000`), one session, 2027-01-01 20:21 to about 20:50 CET.
