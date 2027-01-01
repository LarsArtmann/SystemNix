# Re-verification (third pass) of the done prompt over the five-task window of 2026-12-24 to 2026-12-30: whole-TLD eval gate, polkit verification row, drive-ingest fixture hardening, Miniflux gate-proof block, Paperless "Apply AI suggestions" workflow — landings re-read at HEAD, band drift from the journal, self-review

**Created:** 2027-01-01 15:48 CET (skeleton, commit `fd9518547` on `1cd734232`), filled in place 15:53 to about 16:15 CET · the status reporter of the queue's done prompt (task `000001a2c98ba4554b7befc489b700000000`), the task's tenth claim · every line of HEAD below is `fd9518547` unless a commit is named.

> **Read this first on a resume.** This file was committed as a skeleton of eight placeholders at `fd9518547`. It is filled: no placeholder line remains. A reader who finds a section that still says it is a placeholder is looking at the skeleton commit, not at this text.

**Why a third pass and not a third full report.** The dispatch-time window dedup grep (each of the five task ids against `docs/status`, `docs/todo`, `TODO_LIST.md` and `CHANGELOG.md`) found two reports that name all five: the full window report of 2026-12-31 07:46 and the second-pass re-verification of 2027-01-01 14:45. So sections a) to d) are satisfied by citation to those two; this pass re-greps their headline landings at HEAD, re-reads the live state, reads band drift fresh from the journal, and records the third dispatch as a finding. Nothing was re-derived from the task ids; the three closeouts were not re-read (their content stands in the 07:46 report).

| Earlier report                                                                                                                       | Role                               |
| -------------------------------------------------------------------------------------------------------------------- | ---------------------------------- |
| [the done-prompt report of 2026-12-31 07-46](./2026-12-31_07-46_done-prompt-five-task-window-20261224-20261230-whole-TLD-gate-caddy-wedge-error-page-headers-drive-ingest-fixture-canary-bounced-turso-known-red-miniflux-gate-proof-paperless-apply-ai-workflow-full-status-self-review.md) | the full window report (first pass) |
| [the re-verification of 2027-01-01 14-45](./2027-01-01_14-45_re-verification-done-prompt-five-task-window-20261224-20261230-same-window-second-pass-landings-rechecked-at-head-outage-of-2026-12-31-over-ai-meter-and-paperless-live-again-a-to-h.md)                                                                                          | the second pass, a re-verification   |

## a) FULLY DONE

**By citation.** The a) of the 07:46 report stands as re-read by the 14:45 report: tasks A, B, C, D and E are landed. Each headline landing was re-grepped at HEAD `fd9518547` in this run; every one is green, and no cited line moved since the second pass:

| Landing                       | At HEAD                                                                                                                                                                                                                                                                                          | Verdict |
| ----------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ | ------- |
| A 1, the whole-TLD gate       | `modules/nixos/services/dns-blocker.nix:844` (`singleLabelKeys`), used at `:233` and `:1513`, named at `:289`; `scripts/lib/dns-blocker-single-label-gate.sh`; `flake/parts/checks/dnsblockd-guards.nix:179`; six `dnssinglelabel` hits in `scripts/negative-test-lints.sh`                        | GREEN   |
| A 2, the TLS wedge            | `modules/nixos/services/gatus-config.nix:613`; the draft under `docs/drafts/` of 2026-12-23; `docs/services/caddy.md:478`                                                                                                                                                                        | GREEN   |
| A 5, error-page headers       | `modules/nixos/services/caddy.nix:329`, `:353`; `admin off` asserted at `:914`, rendered at `:995`                                                                                                                                                                                                | GREEN   |
| B, canary and mail failures   | the six scripts and module; `flake/parts/checks/selftests.nix:1135` and `:1159`                                                                                                                                                                                                                   | GREEN   |
| C, drive-ingest legs 7d and 7e | `scripts/test-drive-paperless.sh:32-34` (the legs) and `:87-107` (the stubs); nine `driveingest` hits in `scripts/negative-test-lints.sh`; `flake/parts/checks/fixtures-drive-ingest.nix`                                                                                                         | GREEN   |
| D, Miniflux gate proof        | `docs/services/miniflux.md:248`; `tests/test-miniflux.nix:188-190`; `docs/services/paperless.md:73`                                                                                                                                                                                                | GREEN   |
| E, the workflow               | `modules/nixos/services/paperless.nix:60`, `:68`, `:287` (the option), `:723` (the assertion), `:1616` (the done line); `tests/test-paperless.nix:212`, `:417`; `platforms/nixos/system/configuration.nix:1137`                                                                                      | GREEN   |
| the two fixes of the key mint | `modules/nixos/services/ai-meter.nix:474` (`pkgs.diffutils`), `:890` (`restartTriggers`)                                                                                                                                                                                                          | GREEN   |

**LIVE, read between 15:53 and 15:57 (what moved since the second pass's reading of 14:46):**

- **The host runs generation 1110** (`system-1110-link`; the profile and `/run/current-system` agree). Its `configurationRevision` is `efe9934360099c65a2d49a49c2fcb15276e0e1e2-dirty`: the deploy that switched it started at 15:38:04 (`/var/log/systemnix-deploys/2027-01-01_15-38-04.log`; battery `159 passed, 6 warnings, 0 failed`, `safe to deploy`), from a tree with uncommitted changes. Another session's; not this run's. At 15:55 the log held no `deploy exited` line, so its tail was still running.
- **The mint ran before the proxy at the switch, a seventh time.** The switch stopped the proxy at 15:50:52 and the mint at 15:51:07; the mint `Finished` at 15:51:07.4625, the proxy `Starting` at 15:51:07.4690 and `Started` at 15:51:07.5928. The mint's `Finished` lines since the by-hand restart of 2026-12-31 08:36:42 read 09:32:24, 09:34:43, 10:52:58, 18:39:45, 20:44:42, 2027-01-01 02:44:18, 12:06:26 and 15:51:07; this run re-read the order of the last one alone.
- **Serving after the switch:** `ai-meter.service` active (its main pid 116637, started 15:51:07), `127.0.0.1:8107/health` answering `{"status":"ok"}`; `ai-meter-keys`, `paperless-web`, `paperless-task-queue`, `paperless-scheduler` and `paperless-consumer` active; `paperless-dashboard-provision` ran 15:55:12 to 15:55:23 and `Finished`. The mint's journal since 15:40 holds no `command not found` line over a journal that answered (the lines above).

## b) PARTIALLY DONE

Each open row of the window re-read at HEAD; each is still open:

1. **Row `TODO_LIST.md:4299`** (the pin of the mint's ordering): `tests/test-ai-meter.nix` names neither `restartTriggers` nor `diffutils`. OPEN.
2. **Row `:4300`**: the persistent branch still reads `! cmp -s` at `modules/nixos/services/ai-meter.nix:508` and `:513`. OPEN.
3. **Row `:4301`** (the two deploy-gate legs): `scripts/lib/rollback-gate.sh:44-46` strips `-dirty` from the running revision instead of refusing it, and `scripts/pre-deploy-check.sh:453` still prints the `failed unit(s) — review before deploying` warning. OPEN, with a second live instance (d) #2).
4. **Row `:4310`** (the post-deploy leg): `scripts/post-deploy-check.sh` holds one line that names ai-meter (`:2385`, a comment on the dashboard); no leg reads a key file or `/health`. OPEN.
5. **Row `:4302`** (format and lint of the three Nix files of task E), **row `:4303`** (`paperlesswf`: no hit in `scripts/negative-test-lints.sh`), **row `:4309`** (the `restartTriggers` audit; not read beyond its first two candidates, rows 4299 and 4300). OPEN.
6. **By citation of the 14:45 report's b) #4** (not re-read): the CI deploy key (`:508`), the Observable imports push (`:510`), the polkit owner part (`:635`), the relay question (`:846`), the library twins (`:4304`), E item 4.

## c) NOT STARTED

By citation of the 14:45 report's c); two re-reads:

- The wedge check in the live Gatus configuration: none of the three passes read it.
- B's canary: its next run is the weekly timer's (due 2027-01-04 00:00 per the second pass; the timer was not re-read here).
- The DOMAIN_LANGUAGE entry for `llmUpstream` and "AI suggestions" (the 07:46 report's f) #9): `docs/DOMAIN_LANGUAGE.md` is outside the scope list of all three passes.
- The Caddy wedge upstream issue (row `:4307`) and the Caddy watchdog decision: no move.

## d) TOTALLY FUCKED UP

### 1. The done prompt's loop, third turn: the second pass's claim was released on lease expiry and the task re-claimed in the same millisecond

- **Journal** (`tq show` of the task, facts 44342 to 44366): claimed 14:41:33 by `worker-17152` (the run that wrote the 14:45 report; its commits `3e02a1793` 14:45, `318b60e15` 14:59, `910f2d613` 15:03); fact 44365 at 15:42:10.658 `task.released` with the detail `{"effect":"unknown","reason":"lease-expiry"}`; fact 44366 at 15:42:10.659 `task.claimed worker-30432` (this run).
- **The verdict file of that claim is empty.** `/tmp/tq-verdict-1440850198.json` is 0 bytes with an mtime of 15:03, the minute of that run's last commit. That it is the second pass's file is an inference from the time: the 14:45 report's e) #1 says the run wrote its verdict file in the same command as its commit, and the file was written to in that minute and holds nothing. `TODO_LIST.md:2026` names the class ("`tq verdict` writes a 0-byte `$TQ_RESULT_FILE`").
- **The pool's verify walk ran and its log ends inside the walk.** `~/.local/state/tq/logs/000001a2c98ba4554b7befc489b700000000.verify-failure.log` (146 lines, last written 15:09) is a `nix flake check` evaluation (`evaluating flake…`, `checking flake output 'lib'…`, then derivation evaluations) and ends on an evaluation warning with no verdict line. Whether it failed, was cut or timed out is not established.
- **Ten claims, three reports, no completion.** Claims at 2026-12-31 01:42:17, 07:42:33, 10:58:02, 16:59:59; 2027-01-01 02:40:17, 08:40:13, 08:40:55, 14:41:26, 14:41:33 and 15:42:10. The rows that own the class are open and unclaimed: `TODO_LIST.md:1734` (write `$TQ_RESULT_FILE` right after the report commit), `:2026` (the 0-byte file), `:2036` (the lease), `:3879` (verdict-complete on a footer-bearing commit).
- **This run's counter-measure:** the verdict file `/tmp/tq-verdict-1379401954.json` was written at 15:57 with the skeleton's path (265 bytes), before any long step, and is overwritten with the final numbers right after the fill commit. AGENTS.md's Session Discipline already says "Record the verdict file before the long steps" (its bullet of 2026-12-22); the second pass's empty file says the rule was not enough, or not followed.

### 2. A second `-dirty` generation in 33 hours

Generation 1110 runs with `configurationRevision …-dirty` (a) above). The 06:46 deploy of 2026-12-31 was the first instance (the 07:46 report's d) #1); row `:4301` was queued for it on 2026-12-31 and is `[ready]` and unclaimed while the class recurred. Not read by this run: whether the battery of 15:38 printed the dirty revision, and the deploy's end.

### 3. The switch of 15:51 cut a streaming call, and the meter keeps no line for it

The proxy's journal at 15:51:07.174: `server did not drain in time` with `server shutdown failed: context deadline exceeded`, and in the line's own `fix` field: "nothing to do: the process is on its way out; the call it cut off was still streaming and has no ledger line". The stop ran from `Stopping` (15:50:52.160) to `Stopped` (15:51:07.192), 15 s. So each switch of the proxy can end a call the client still receives, and the ledger under-counts it. No row existed for it (grepped `did not drain`, `drain in time` and `no ledger line` across `TODO_LIST.md`, `docs/todo/services.md` and `docs/services/ai-meter.md`); one is queued (f) #1).

### 4. Documentation debt found by this pass

The 14:45 report's a) says the host runs generation 1109 and counts six switches; both lines aged within the hour. A dated addendum is appended to it (docs-health log). Nothing else: `CHANGELOG.md` (its first entry names both mint fixes and their being live), `FEATURES.md:91` and `AGENTS.md` (the bullet of the second pass, line 185) still say what is true.

## e) WHAT WE SHOULD IMPROVE

1. **The triple dispatch (recorded as the prompt asks).** One window, ten claims, three reports. The dedup grep did its work twice (each later pass was a re-verification of about 30 minutes, not a full derivation); what fails is the close: two claims that wrote a report ended in a release on lease expiry with no completion. The repair is queued in four open rows (d) #1); the part a run owns today is the non-empty verdict file before the first long step, done here.
2. **The queue could see this loop at dispatch.** The task's payload lists the same five completions (2026-12-24 to 2026-12-31) since its creation on 2026-12-31 01:41:41, and its `dedupKey` is `status:SystemNix:` plus the last completed task's id; a status task whose payload is that old and that has been released on lease expiry twice is a loop, not a window. That is pool logic (row `:3879`, the `go-taskqueue` repo), not this tree.
3. **The verdict file is written, then read back.** A 0-byte file passes an unaware writer; a byte count of `$TQ_RESULT_FILE` after the write belongs in the close (this run reads it back in the script that writes it).
4. **A stop that cuts metered calls should count them.** The proxy says a cut call has no ledger line; a counter for cuts at shutdown, or a drain budget against the wait budget, makes the loss visible (queued).
5. **`-dirty` deploys recur while the row is open** (two in 33 hours). The row is small; the class took Paperless down once.

## f) UP TO 50 NEXT THINGS

Ordered by value. "Row" means the row exists in `TODO_LIST.md`; "queued" means appended by this run.

1. **Queued:** ai-meter's stop budget against the calls it holds, and a count of the cuts (d) #3).
2. The four verdict rows, with this window as their measured cost: `:1734`, `:2026`, `:2036`, `:3879` (d) #1).
3. Row `:4301` (the two deploy-gate legs), second instance today.
4. Rows `:4299` and `:4300` (the pins of the two mint fixes).
5. Row `:4310` (the post-deploy leg on key files and `/health`) and row `:4309` (the `restartTriggers` audit).
6. Rows `:4302`, `:4303`, `:4304` (format and lint of task E's Nix files; the `paperlesswf` legs; the library twins).
7. The wedge check in the live Gatus configuration, read once (three passes have not).
8. By citation of the 14:45 report's f) #11: the CI deploy key, the Observable imports push, the polkit owner part, the relay question, E item 4, the queue's intake.

## g) UP TO 3 QUESTIONS

No new question. The two of the earlier passes stand as blocked rows, unchanged and not re-asked: gate A4 (row `:4306`) and the Caddy TLS wedge issue (row `:4307`). The owner question behind (d) #1 is a row already (`:3879`, `[decision]`).

## h) BAND DRIFT

**None recorded.** Read fresh at 15:54: `TQ_DB=/mnt/pool/services/tq/tq.db tq facts --after 0 --type task.reprioritized` answers `(0 facts)`; the control `--type task.dead-lettered` answers a fact line (seq 2240 of 2026-09-11), so the query ran. No priority of the window moved in the journal's record; this is the third pass that reads the same.

## Docs-health log

- **This report**, filled in place over the skeleton `fd9518547`, as its own commit and not an amend: the report, its index entry and the addendum below cite that hash, and an amend would orphan it.
- **`docs/status/README.md`:** the index entry of this report at the top.
- **The 14:45 report:** a dated addendum at its end (the generation, the seventh switch, the release of its claim). Its body is not rewritten.
- **`TODO_LIST.md`:** one row appended (f) #1); no tick (each open row re-read in b) is still open); no row reworded or deleted.
- **Not edited, on purpose:** `CHANGELOG.md` (its first entry is true and needs no generation update: it records the fixes and their first live generation), `FEATURES.md:91` (true), `AGENTS.md` (the lesson of the verdict file exists, Session Discipline, the bullet of 2026-12-22), the root `README.md`, `ROADMAP.md` (nothing here is a long-term idea), `docs/todo/*.md` and `docs/DOMAIN_LANGUAGE.md` (outside the scope list).
- **Not archived:** no report moved to `docs/status/archived/`. The 07:46 report keeps open follow-up rows (rows 4299 to 4304), and a move is a rename, which puts the commit through the hook's whole-flake walk.
- **Concurrent activity:** seven daemon commits at 15:41 and the deploy of 15:38 (generation 1110) landed under this run; neither is this run's.

## Self-review

- **Claims and their evidence.** Every file:line of a) and b) was read at `fd9518547` (`rg -n`, `sed -n`); every LIVE line was read on the host between 15:53 and 15:57 (bus properties, a bash `/dev/tcp` probe of `/health`, journals with full dates and precise times, the profile links, the deploy log); the journal figures come from `tq show` and two direct `tq facts` queries with a control.
- **Not verified by this run:** the boot entry of generation 1110 and the end of the 15:38 deploy (still running at 15:55; `/boot/loader` was not read); the `TimeoutStopUSec` of the proxy (a bus read of the property returned nothing; the 15 s is the journal's span between `Stopping` and `Stopped`); which verdict file was the second pass's (an inference by its minute); why the verify walk's log ends inside the walk; the live Gatus configuration; the VM tests and negative legs (none rebuilt); whether rows 4299 to 4310 were dispatched since they were queued; the canary timer.
- **A claim this report makes that a reviewer should check first:** that the 0-byte file `/tmp/tq-verdict-1440850198.json` is the second pass's verdict file. It rests on its mtime (15:03, the minute of that run's last commit) and on no other file of that minute; the pool's own record of which file a claim owns was not read.
- **What this run would do differently:** nothing of substance; it wrote its verdict file before its first long step, which is the one thing the two earlier passes did not achieve.

_Attribution:_ written by the status reporter of the done prompt (task `000001a2c98ba4554b7befc489b700000000`), one session, 2027-01-01 15:42 to about 16:15 CET.

---

**Addendum 2027-01-01 16:55 CET (the done prompt's fourth pass, task `000001a2c98ba4554b7befc489b700000000`; [its report](./2027-01-01_16-38_re-verification-fourth-pass-done-prompt-five-task-window-20261224-20261230-whole-TLD-gate-polkit-row-drive-ingest-miniflux-gate-proof-paperless-apply-ai-landings-rechecked-at-head-band-drift-self-review.md)).** Three lines of this report are completed or aged. (1) The deploy of 15:38 ended: `deploy exited code=3 at 2027-01-01 16:06:59 after 1735s`, with `✓ Boot-entry anchored` and a battery of `PASS: 252 FAIL: 6 SKIP: 3 WARN: 17 STANDING: 5` (its six FAIL lines: the embeddings and reranker health probes and their API probes, the pool's CPU, the cvagent scan line). The host still ran generation 1110 at 16:43. (2) No eighth switch: the journal of the mint and the proxy since 15:45 holds the sequence of 15:51 alone. (3) The claim that wrote this report did not complete either: the journal holds its release at 16:33:00 (fact 44384, `{"effect":"unknown","reason":"lease-expiry"}`) and the re-claim 23 ms later, although e) #1 says its verdict file was written; that file is absent now, and the pool's verify log was written again until 16:19:10 and ends inside the walk with no verdict line. This run is the task's eleventh claim by the journal's own count (its first `task.claimed` fact is at 01:41:41).
