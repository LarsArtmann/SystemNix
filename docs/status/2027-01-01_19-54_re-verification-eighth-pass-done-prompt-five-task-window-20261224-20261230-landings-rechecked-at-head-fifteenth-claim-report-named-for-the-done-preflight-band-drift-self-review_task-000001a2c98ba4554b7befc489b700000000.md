# Re-verification (eighth pass) of the done prompt over the five-task window of 2026-12-24 to 2026-12-30: the landings re-read at HEAD, the fifteenth claim, a report the done preflight can find, band drift, self-review

**Created:** 2027-01-01 19:54 CET (skeleton `1d0561f1d` on `1c7014b5b`), filled in place from 20:05 CET · the status reporter of the queue's done prompt (task `000001a2c98ba4554b7befc489b700000000`), its fifteenth claim (`worker-1761`, claimed 19:47:47 CET after a `lease-expiry` release of `worker-40866`, the run of the seventh pass, in the same second; journal facts 44491 and 44492) · the tree was read at `1d0561f1d` between 19:58 and 20:02 CET.

> **Read this first on a resume.** This file was committed as a skeleton at `1d0561f1d` and is filled: no placeholder remains.

**Why an eighth pass and not an eighth full report.** The dispatch-time window dedup found seven reports of this task set (one full, six re-verifications). Sections a) to c) are satisfied by citation; this pass re-grepped the headline landings at HEAD, re-read the live state, read the pool's fourth death from the kernel's and the unit's lines, and read band drift fresh. One thing is new: the name of this file carries `_task-<id>`, so the pool's claim-time done preflight can find it (e) #2).

| Earlier report                                                                                                                                                                                                                                                                               | Role                           |
| -------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ------------------------------ |
| [the done-prompt report of 2026-12-31 07-46](./2026-12-31_07-46_done-prompt-five-task-window-20261224-20261230-whole-TLD-gate-caddy-wedge-error-page-headers-drive-ingest-fixture-canary-bounced-turso-known-red-miniflux-gate-proof-paperless-apply-ai-workflow-full-status-self-review.md) | the full window report         |
| [the re-verification of 14-45](./2027-01-01_14-45_re-verification-done-prompt-five-task-window-20261224-20261230-same-window-second-pass-landings-rechecked-at-head-outage-of-2026-12-31-over-ai-meter-and-paperless-live-again-a-to-h.md)                                                   | the second pass                |
| [the re-verification of 15-48](./2027-01-01_15-48_re-verification-third-pass-done-prompt-five-task-window-20261224-20261230-whole-TLD-gate-polkit-row-drive-ingest-miniflux-gate-proof-paperless-apply-ai-landings-rechecked-at-head-band-drift-self-review.md)                              | the third pass                 |
| [the re-verification of 16-38](./2027-01-01_16-38_re-verification-fourth-pass-done-prompt-five-task-window-20261224-20261230-whole-TLD-gate-polkit-row-drive-ingest-miniflux-gate-proof-paperless-apply-ai-landings-rechecked-at-head-band-drift-self-review.md)                             | the fourth pass                |
| [the re-verification of 17-17](./2027-01-01_17-17_re-verification-fifth-pass-done-prompt-five-task-window-20261224-20261230-whole-TLD-gate-polkit-row-drive-ingest-miniflux-gate-proof-paperless-apply-ai-landings-rechecked-at-head-band-drift-self-review.md)                              | the fifth pass                 |
| [the re-verification of 18-03](./2027-01-01_18-03_re-verification-sixth-pass-done-prompt-five-task-window-20261224-20261230-whole-TLD-gate-polkit-row-drive-ingest-miniflux-gate-proof-paperless-apply-ai-landings-rechecked-at-head-band-drift-self-review.md)                              | the sixth pass                 |
| [the re-verification of 19-03](./2027-01-01_19-03_re-verification-seventh-pass-done-prompt-five-task-window-20261224-20261230-landings-green-at-head-fourteenth-claim-loop-after-a-committed-fill-band-drift-self-review.md)                                                                 | the seventh pass, read in full |

**Provenance.** Sources: the seventh pass, read in full; the first six by what it cites; the queue journal (`tq show`, dumped once to `~/.cache/tq-reverify-2027-01-01-eighth/show.txt` at 19:58); two `tq facts` queries with a control; the tree (`rg -n`, `sed -n`, `git diff --stat`); the live host at 19:58; the kernel's and the pool unit's journals from 19:00; the go-taskqueue checkout at `b3be6668` for the preflight's source.

## a) FULLY DONE

**By citation.** The a) of the 07:46 report stands as re-read by the seven re-verifications: tasks A, B, C, D and E are landed. Each headline landing was re-grepped at `1d0561f1d` between 19:58 and 20:02. `git diff --stat 0a4373bb3 1d0561f1d` over the sixteen landing files names one file that moved since the seventh pass read them, `platforms/nixos/system/configuration.nix` (21 lines added by another session); its line was read again: unchanged at `:1137`.

| Landing                        | Read at `1d0561f1d`                                                                                                                                                                                                                                   | Verdict |
| ------------------------------ | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ------- |
| A 1, the whole-TLD gate        | `modules/nixos/services/dns-blocker.nix:233` (`singleLabelKeys`, five hits); `scripts/lib/dns-blocker-single-label-gate.sh`; `flake/parts/checks/dnsblockd-guards.nix:179` (the check); six `dnssinglelabel` hits in `scripts/negative-test-lints.sh` | GREEN   |
| A 2, the TLS wedge check       | `modules/nixos/services/gatus-config.nix:613` (the check's name)                                                                                                                                                                                      | GREEN   |
| A 5, error-page headers        | `modules/nixos/services/caddy.nix:329` (`securityHeaderLines`), `:353` (`errorRouteHeaders`)                                                                                                                                                          | GREEN   |
| B, canary and mail failures    | `flake/parts/checks/selftests.nix:1159` (`mail-relay-canary-selftest`)                                                                                                                                                                                | GREEN   |
| C, drive-ingest legs 7d and 7e | `scripts/test-drive-paperless.sh:32` to `:35` (the two legs in the file's header); nine `driveingest` hits in `scripts/negative-test-lints.sh`                                                                                                        | GREEN   |
| D, Miniflux gate proof         | `docs/services/miniflux.md:122` (the block's first line); `tests/test-miniflux.nix:188` (`ssoonly`), `:190` (`nooidc`)                                                                                                                                | GREEN   |
| E, the workflow                | `modules/nixos/services/paperless.nix:287` (`llmUpstream`), `:723` and `:729` (the two assertions); `platforms/nixos/system/configuration.nix:1137` (the `paperless-ai` client entry)                                                                 | GREEN   |
| the two fixes of the key mint  | `modules/nixos/services/ai-meter.nix:474` (`pkgs.diffutils`), `:890` (`restartTriggers`)                                                                                                                                                              | GREEN   |

**LIVE, read at 19:58 CET:** the host still runs generation 1110, a `-dirty` revision (`configurationRevision` `efe9934360099c65a2d49a49c2fcb15276e0e1e2-dirty`, kernel `7.4.0`); the profile's newest link is `system-1110-link`. No switch since 15:51: the only later attempt (`/var/log/systemnix-deploys/2027-01-01_18-22-19.log`) was refused by its own battery at 18:36:54 (the seventh pass's d) #2).

## b) PARTIALLY DONE

Every open row of the window was read at HEAD at 20:00 (lines 4290 to 4315); each is still open:

1. **Row `TODO_LIST.md:4299`** (the pin of the mint's ordering): `tests/test-ai-meter.nix` holds neither `restartTriggers` nor `diffutils` (0 hits). OPEN.
2. **Row `:4300`**: the persistent branch still reads `! cmp -s` at `modules/nixos/services/ai-meter.nix:508` and `:513`. OPEN.
3. **Rows `:4301` to `:4304`, `:4306`, `:4307`, `:4309` to `:4315`:** read `- [ ]`; their files were not re-read (by citation of the seventh pass's b)). OPEN.

No tick: the three `[x]` rows of this window (`:4294`, `:4298`, `:4305`) are the earlier passes' ticks; nothing else of the window is done, and this pass changed no code.

## c) NOT STARTED

By citation of the seventh pass's c); none of it was read in this pass either: the wedge check in the live Gatus configuration; B's canary timer (weekly, due 2027-01-04); the `DOMAIN_LANGUAGE` entry for `llmUpstream` and "AI suggestions"; the Caddy wedge upstream issue (row `:4307`) and the Caddy watchdog decision; the pool's verify gate and its OOM deaths (rows `:4312` and `:938`), which d) #1 adds to and a documentation pass cannot fix.

## d) TOTALLY FUCKED UP

### 1. The loop, fifteenth claim: the pool died a fourth time, 90 seconds after its last ordinary tick

- **The release.** Journal of the task: fact 44491 at 19:47:47.413 `task.released`, owner `worker-40866` (the seventh pass's run), reason `lease-expiry`; fact 44492 in the same second, `task.claimed worker-1761` (this run).
- **Fifteen claims, eight reports, no completion.** The task's record (read 19:58): 15 `task.claimed`, 7 `task.released`, 12 `task.requeued` facts; `attempts: 0`, `status: running`, dedupKey `status:SystemNix:000001a2c713e5f37a501cdfc93400000000`.
- **The kernel:** at 19:40:55 the memory cgroup's OOM killer ended `nix`, pid 1398417, `anon-rss:8101708kB`, and at 19:43:05 a second `nix`, pid 1528892, `anon-rss:7944044kB`. The kernel's journal holds two `Killed process` lines since 19:00; both are these.
- **The unit:** `The kernel OOM killer killed some processes in this unit` at 19:40:55 and 19:43:05, `Killing process 3270033 (tq) with signal SIGKILL`, `Failed with result 'oom-kill'` at 19:43:05, after `49min 5.461s wall clock time, 8G memory peak, 4G memory swap peak`; five processes were left running (`go`, `cv`, two `crush`, one `bun`). The pool's own log holds its ordinary `harvest tick done` line at 19:39:17 and nothing of a walk.
- **The restart:** scheduled at 19:43:35, refused by the admission condition in the same second (`REFUSE: tq-agent-pool — IO PSI some avg10=61.96% (>= 30% band)`); `Started` at 19:45:01; this task was claimed 2 min 46 s later.
- **The verify log was written again and cut again.** `~/.local/state/tq/logs/000001a2c98ba4554b7befc489b700000000.verify-failure.log`: 9,937 bytes, last written 19:40. The seventh pass's footer commit is `7f08c979e` at 19:32:31, so the first kill followed it by 8 min 24 s; the walk that died is that pass's by time and by cgroup, and no line names the gate (the fifth pass's caveat stands).
- **What this run cannot do about it.** The walk runs after the run exits and inside the pool's cgroup. Rows `:938`, `:4312` and `:4314` own the fix. No new row for the loop.

### 2. Failed units on the host, read at 19:58 (not diagnosed)

Four now: `service-health-check.service`, `inboxclean-sync.service`, `crm-alarm-projection-lag.service` and `pim-sync.service`. `inboxclean-sync.service` is new since the seventh pass's three; row `TODO_LIST.md:4291` owns its panic. Nothing was read against the other three.

### 3. The pool's answer poll timed out five times between 19:00 and 19:28

`answer poll failed; keeping cursor` with `context deadline exceeded` against `127.0.0.1:8088/api/questions` at 19:00:45, 19:01:15, 19:27:40, 19:28:10 and 19:28:40: the ingest API was slow before the death, not only after it. Row `:4315` names the alert class after a storm; this is the same endpoint before one. Not diagnosed; no new row.

### 4. Documentation debt

Rows `:4312` to `:4315` have no entry in any `docs/todo/*.md` library (the sixth and seventh passes' finding; `docs/todo/` is outside this prompt's scope list).

## e) WHAT WE SHOULD IMPROVE

1. **The eighth dispatch (recorded as the prompt asks).** One window, fifteen claims, eight reports including this one. The dedup grep held each time; what fails is the close (d) #1).
2. **This report is named so that the done preflight finds it.** The preflight's fourth signal completes a task when `docs/status/*_task-<id>*` or `docs/status/tasks/*_task-<id>*` exists (`closeoutReportExists`, `internal/harvest/redispatch.go:203` of the go-taskqueue checkout at `b3be6668`; `reportExists` in `internal/harvest/donepreflight.go`). None of the seven earlier reports of this window matched that name, which is the gap of row `:4314`. This file's name ends in `_task-000001a2c98ba4554b7befc489b700000000.md` on purpose: the next claim of this task should complete on it, without an agent run. Two things this run did not prove: that the deployed pool binary carries the same source, and that the task's payload decodes with both `repo` and `prompt` set (its `repo` was read; `tq show` prints no `prompt` key, so the gate may return before its first signal).
3. **Cancel the task** (the question of row `:4313`) stands as the fallback if the next claim still re-fires.
4. **Short.** This file set out to be one landing table and the journal facts; it measures 122 lines. The seventh pass has 148.

## f) UP TO 50 NEXT THINGS

Ordered as the seventh pass ordered them; no row was queued by this run.

1. **Row `:938` and row `:4312`, with the kernel lines of d) #1 as their evidence:** the fix that ends this loop and the deaths of the pool.
2. **Row `:4314`** (the done preflight's gap for status tasks): the name of this file is a work-around for one task, not the fix.
3. **Row `:4313`** (the owner question of g) #1).
4. **Row `:4315`** (the pool's own alert after a storm; d) #3 adds the five timeouts before one).
5. Rows `:4299` and `:4300` (the pins of the two mint fixes), `:4309` (the `restartTriggers` audit), `:4310` (the post-deploy leg), `:4311` (the drain budget).
6. Row `:4301` (the two deploy-gate legs; generation 1110 is a `-dirty` generation).
7. Rows `:4302`, `:4303`, `:4304` (format and lint of task E's Nix files; the `paperlesswf` legs; the library twins).
8. The four failed units of d) #2: read each once and name the row that owns it.
9. By citation of the earlier passes' f): the live Gatus wedge check, the CI deploy key, the Observable imports push, the polkit owner part, the relay question, E item 4, the `DOMAIN_LANGUAGE` entry.
10. Read the pool's journal at the next claim of this task for `done preflight: closeout report already exists`: that line ends the loop; its absence sends g) #1 to the owner.

## g) UP TO 3 QUESTIONS

1. **Shall the status task of this window be cancelled by hand?** Row `:4313` holds the question, unchanged and not asked twice. This pass's recommendation: give the name of this file one claim (e) #2), then cancel it if the task re-fires; each re-fire since 17:00 has ended in a death of the pool that takes every other agent run of the unit with it.
2. By citation, unchanged and not re-asked: gate A4 (row `:4306`) and the Caddy TLS wedge issue (row `:4307`).

## h) BAND DRIFT

**None recorded.** Read fresh at 19:58: `tq facts --after 0 --type task.reprioritized` answers `(0 facts)`; the control `--type task.dead-lettered` answers `(631 facts)`, so the query ran. No priority of the window moved in the journal's record; this is the eighth pass that reads the same.

## Docs-health log

- **This report**, filled in place over the skeleton `1d0561f1d` under the daemon-pause lease; the fill carries the same footer.
- **`docs/status/README.md`:** the index entry of this report at the top.
- **`TODO_LIST.md`:** not edited. No row appended: every finding of this pass has a row (`:938`, `:4291`, `:4312` to `:4315`), and no row of the window landed since the seventh pass read it.
- **Not edited, on purpose:** `CHANGELOG.md`, `FEATURES.md`, the root `README.md`, `ROADMAP.md`, `AGENTS.md`, `docs/DOMAIN_LANGUAGE.md`: nothing of this window changed since the seventh pass, and this pass changed no code.
- **Not archived:** no report moved to `docs/status/archived/` (the window keeps open follow-up rows).

## Self-review

- **Claims and their evidence.** Every file:line of a) and b) was read at `1d0561f1d`; the LIVE line on the host at 19:58; the journal figures from one `tq show` dump and two `tq facts` queries with a control; the kernel's and the unit's lines from journal reads since 19:00 with the line count as the control; the preflight's rule from its source.
- **Not verified by this run:** the first six reports' bodies beyond what the seventh cites; the three closeouts; the VM tests and negative legs (none rebuilt); that the two killed `nix` processes are this task's verify walks (time and cgroup say so; no line names the gate); that the deployed pool binary equals the checkout read for e) #2; the `prompt` key of the task's payload; the four failed units; the cause of the five timeouts of d) #3.
- **A claim this report makes that a reviewer should check first:** that the name of this file completes the task at its next claim. It rests on the fourth signal's glob as the source states it, and on no run.
- **What this run would do differently:** nothing in its order; it wrote the skeleton, the verdict file and the deadman before the first analysis, as the seventh pass asked.

_Attribution:_ written by the status reporter of the done prompt (task `000001a2c98ba4554b7befc489b700000000`), one session, 2027-01-01 19:48 to about 20:15 CET.

---

**Appendix (2027-01-01 20:45 CET, the ninth pass of the same task).** The claim this report asked a reviewer to check first did not hold. The task was claimed again at 20:21:01.396 (journal fact 44502, `worker-61395`) with this file on master since `2c84d8f93` (20:08:37): the pool had died a fifth time at 20:11:38 (two `nix` processes ended by the memory cgroup's OOM killer, at 20:10:45 and 20:11:38), and the claim came one second after its restart. The gate that returned not-done was then read: `DonePreflight` calls `decodeHarvestPayload` before its first signal, which answers false for a payload without a `prompt` key (`internal/harvest/donepreflight.go`, line 114 at the deployed revision `8d611cb` of tq 0.4.2), and a `status` payload has none (`executor.StatusPayload`; this task's five keys as `tq show` prints them). No report name and no footer commit can close a status task through the preflight. The evidence is in [the ninth pass](./2027-01-01_20-31_re-verification-ninth-pass-five-task-window-20261224-20261230-landings-at-head-sixteenth-claim-pool-died-a-fifth-time-eighth-pass-named-report-did-not-close-the-task-band-drift-self-review_task-000001a2c98ba4554b7befc489b700000000.md), d) #1. The text above is unchanged.
