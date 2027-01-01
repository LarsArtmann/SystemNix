# Re-verification (fourth pass) of the done prompt over the five-task window of 2026-12-24 to 2026-12-30: whole-TLD eval gate, polkit verification row, drive-ingest fixture hardening, Miniflux gate-proof block, Paperless "Apply AI suggestions" workflow — landings re-read at HEAD, the end of the deploy of 15:38, the release that caused this dispatch, band drift from the journal, self-review

**Created:** 2027-01-01 16:38 CET (skeleton, commit `cda1880a1` on `59ce57b2f`), filled in place 16:47 to about 16:58 CET · the status reporter of the queue's done prompt (task `000001a2c98ba4554b7befc489b700000000`), its eleventh claim (`worker-80942`) · every line of the tree below was read at `cda1880a1` between 16:43 and 16:46; its tree is `59ce57b2f` plus the skeleton, and no commit lies between the two.

> **Read this first on a resume.** This file was committed as a skeleton of eight placeholders at `cda1880a1`. It is filled: no placeholder line remains. A reader who finds a section that still says it is a placeholder is looking at the skeleton commit, not at this text.

**Why a fourth pass and not a fourth full report.** The dispatch-time window dedup grep (each of the five task ids against `docs/status`) found three reports that name all five, listed below. So sections a) to d) are satisfied by citation to those three; this pass re-greps their headline landings at HEAD, re-reads the live state, reads band drift fresh from the journal, and records the fourth dispatch as a finding. Nothing was re-derived from the task ids, and the three closeouts under `docs/status/tasks/` were not re-read (their content stands in the first report).

| Earlier report     | Role                               |
| ------------------ | ---------------------------------- |
| [the done-prompt report of 2026-12-31 07-46](./2026-12-31_07-46_done-prompt-five-task-window-20261224-20261230-whole-TLD-gate-caddy-wedge-error-page-headers-drive-ingest-fixture-canary-bounced-turso-known-red-miniflux-gate-proof-paperless-apply-ai-workflow-full-status-self-review.md) | the full window report (first pass) |
| [the re-verification of 2027-01-01 14-45](./2027-01-01_14-45_re-verification-done-prompt-five-task-window-20261224-20261230-same-window-second-pass-landings-rechecked-at-head-outage-of-2026-12-31-over-ai-meter-and-paperless-live-again-a-to-h.md)    | the second pass                    |
| [the re-verification of 2027-01-01 15-48](./2027-01-01_15-48_re-verification-third-pass-done-prompt-five-task-window-20261224-20261230-whole-TLD-gate-polkit-row-drive-ingest-miniflux-gate-proof-paperless-apply-ai-landings-rechecked-at-head-band-drift-self-review.md)    | the third pass                     |

**Provenance.** Sources: the third and the second report, read in full; the first by its section headings, its opening lines and what the two later reports cite of it; the queue journal (`tq show` of the task, dumped once to `~/.cache/tq-reverify-2027-01-01-fourth/show.txt` at 16:34, its header read again at 16:41); the tree at HEAD (`rg -n`, `sed -n`, `ls`); the live host between 16:43 and 16:44 (`readlink` of the profile links, `nixos-version --json`, the two newest deploy logs, bus properties of seven units, `/health` over a bash `/dev/tcp` socket, the journals of the key mint, the proxy and the pool, `stat` of the pool's verify log); two `tq facts` queries with a control.

## a) FULLY DONE

**By citation.** The a) of the 07:46 report stands as re-read by the 14:45 and the 15:48 reports: tasks A, B, C, D and E are landed. Each headline landing was re-grepped at HEAD `cda1880a1` in this run; every one is green, and no cited line moved since the third pass except the two named in the table:

| Landing                       | At HEAD `cda1880a1`                                                                                                                                                                                                                                                      | Verdict |
| ----------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ | ------- |
| A 1, the whole-TLD gate       | `modules/nixos/services/dns-blocker.nix:844` (`singleLabelKeys`), used at `:233`, named at `:289` and `:1513` (the option's own assertion at `:1515`); `scripts/lib/dns-blocker-single-label-gate.sh`; `flake/parts/checks/dnsblockd-guards.nix:179`; six `dnssinglelabel` hits in `scripts/negative-test-lints.sh` | GREEN   |
| A 2, the TLS wedge            | `modules/nixos/services/gatus-config.nix:613`; the draft under `docs/drafts/` of 2026-12-23; `docs/services/caddy.md:478`                                                                                                                                               | GREEN   |
| A 5, error-page headers       | `modules/nixos/services/caddy.nix:329` (`securityHeaderLines`), `:353` (`errorRouteHeaders`), `:914` (the `admin off` assertion), `:995` (rendered)                                                                                                                       | GREEN   |
| B, canary and mail failures   | the six scripts and module (three of the six files read with `ls`); `flake/parts/checks/selftests.nix:1135` and `:1159`                                                                                                                                                  | GREEN   |
| C, drive-ingest legs 7d and 7e | `scripts/test-drive-paperless.sh:30-36` (the two legs in the file's header) and `:87-107` (the stubs; lines 87, 94 and 96 read); nine `driveingest` hits in `scripts/negative-test-lints.sh`; `flake/parts/checks/fixtures-drive-ingest.nix`                        | GREEN   |
| D, Miniflux gate proof        | `docs/services/miniflux.md:122` (the block's heading; the third pass cited `:248`, a line inside the block) and `:248`; `tests/test-miniflux.nix:188-190` (`ssoonly`, `nooidc`); `docs/services/paperless.md:73`                                                            | GREEN   |
| E, the workflow               | `modules/nixos/services/paperless.nix:60`, `:68`, `:287` (the option), `:723` and `:731` (the two assertions), `:1616` (the done line); `tests/test-paperless.nix:212`, `:417`; `platforms/nixos/system/configuration.nix:1137`                                            | GREEN   |
| the two fixes of the key mint | `modules/nixos/services/ai-meter.nix:474` (`pkgs.diffutils`), `:890` (`restartTriggers`)                                                                                                                                                                                  | GREEN   |

**LIVE, read between 16:43:18 and 16:44:42 (what moved since the third pass's reading of 15:53 to 15:57):**

- **The host still runs generation 1110**, a `-dirty` revision (`configurationRevision` `efe9934360099c65a2d49a49c2fcb15276e0e1e2-dirty`): the profile, the newest `system-N-link` and `/run/current-system` agree. No deploy log is newer than `2027-01-01_15-38-04.log`.
- **The end of the deploy of 15:38** (the third pass's "not verified"): `deploy exited code=3 at 2027-01-01 16:06:59 after 1735s`, with `✓ Boot-entry anchored` (log line 406) and a battery of `PASS: 252 FAIL: 6 SKIP: 3 WARN: 17 STORM-SUSPECT: 0 STANDING: 5` (line 861). The switch and its anchor are done; the exit code 3 is the battery's (its six FAIL lines are in d) #2).
- **No eighth switch.** The journal of the key mint and the proxy since 15:45 holds the one sequence of 15:51 (the mint `Finished` at 15:51:07.4625, the proxy `Starting` at 15:51:07.4689) and no later start or stop; the seventh observation of the mint before the proxy stands, and none was added.
- **Serving at 16:43:** `ai-meter`, `ai-meter-keys`, `paperless-web`, `paperless-task-queue`, `paperless-scheduler`, `paperless-consumer` and `paperless-dashboard-provision` all `active`; `127.0.0.1:8107/health` answers `{"status":"ok"}`.

## b) PARTIALLY DONE

Each open row of the window re-read at HEAD; each is still open (`- [ ]`):

1. **Row `TODO_LIST.md:4299`** (the pin of the mint's ordering): `tests/test-ai-meter.nix` holds neither `restartTriggers` nor `diffutils`. OPEN.
2. **Row `:4300`**: the persistent branch still reads `! cmp -s` at `modules/nixos/services/ai-meter.nix:508` and `:513`. OPEN.
3. **Row `:4301`** (the two deploy-gate legs): `scripts/lib/rollback-gate.sh:44-46` strips `-dirty` from the running revision instead of refusing it, and `scripts/pre-deploy-check.sh:453` still prints the `failed unit(s) — review before deploying` warning. OPEN, and generation 1110 is the second live `-dirty` instance.
4. **Row `:4302`** (format, lint and walk of the three Nix files of task E), **row `:4303`** (`paperlesswf`: no hit in `scripts/negative-test-lints.sh`), **row `:4304`** (the two library twins). OPEN.
5. **Row `:4309`** (the `restartTriggers` audit). OPEN.
6. **Row `:4310`** (the post-deploy leg on key files and `/health`): `scripts/post-deploy-check.sh` holds no such leg; its matches of `ai-meter` and `/health` are a library source line (`:864-865`), Pocket ID's `/healthz` probe (`:920`) and the Gatus relay's (`:967`). OPEN.
7. **Row `:4311`** (the drain budget and the count of cut calls, the third pass's row): appended, not dispatched. OPEN.
8. **By citation of the 14:45 report's b) #4** (not re-read): the CI deploy key (`:508`), the Observable imports push (`:510`), the polkit owner part (`:635`), the relay question (`:846`), E item 4.

No tick: the three `[x]` rows of this window (`:4294`, `:4298`, `:4305`) are the earlier passes' ticks, and nothing else of the window is done.

## c) NOT STARTED

By citation of the 14:45 report's c); what this pass re-read:

- The wedge check in the live Gatus configuration: none of the four passes read it (the check's definition stands at `gatus-config.nix:613`; whether the live Gatus carries it is unread).
- B's canary: its timer was not re-read (the second pass: weekly, due 2027-01-04 00:00).
- The DOMAIN_LANGUAGE entry for `llmUpstream` and "AI suggestions" (the 07:46 report's f) #9): outside the scope list of every pass.
- The Caddy wedge upstream issue (row `:4307`, blocked) and the Caddy watchdog decision: no move.
- The pool's verify gate itself (d) #1): nothing in this tree or the pool changed between the third release and this dispatch.

## d) TOTALLY FUCKED UP

### 1. The done prompt's loop, fourth turn: the third pass's claim was released on lease expiry 22 minutes after its complete fill commit

- **Journal** (`tq show`, facts of the task): fact 44384 at 16:33:00.963 `task.released`, owner `worker-30432` (the run that wrote the 15:48 report; its commits `fd9518547` 15:48 and `59ce57b2f` 16:11), detail `{"effect":"unknown","reason":"lease-expiry"}`; fact 44385 at 16:33:00.986 `task.claimed worker-80942` (this run). The claim lasted 50 min 50 s.
- **Eleven claims, four reports, no completion.** `task.claimed` facts at 2026-12-31 01:41:41 (fact 43816, read in this run; the earlier reports date the first claim at its requeue, 01:42:17), 07:42:33, 10:58:02, 16:59:59; 2027-01-01 02:40:17, 08:40:13, 08:40:55, 14:41:26, 14:41:33, 15:42:10 and 16:33:00 (the middle ones by citation of the second pass's d) #2). Three releases carry `lease-expiry` (10:58:02, 15:42:10, 16:33:00), each re-claimed within 25 ms.
- **The task's record** (header read 16:41): `attempts: 0` of `maxAttempts: 3`, `status: running`, `timeout_minutes: 180`, `require_clean: true`, `dedupKey` `status:SystemNix:000001a2c713e5f37a501cdfc93400000000` (unchanged since the task's creation on 2026-12-31 01:41:41). Eleven claims burned no attempt.
- **The pool's verify log was written again and ends inside the walk.** `~/.local/state/tq/logs/000001a2c98ba4554b7befc489b700000000.verify-failure.log`: born 15:09:26.588, last written 16:19:10.786, 41,975 bytes. It holds a `nix flake check` evaluation that stops at `checking derivation checks.x86_64-linux.systemd-shape-audit...`: no `error:` line (its only flagged lines are two trace warnings about a placeholder `go-standard.vendorHash`) and no verdict line. The second pass read it at 146 lines, last written 15:09; so it was written again after 15:53.
- **The third pass's verdict file is gone.** `/tmp/tq-verdict-1379401954.json` (265 bytes at 15:57 by its own account) is absent at 16:41; four 0-byte files of other claims remain (`1440850198` 15:03, `4000447181` 15:06, `3989342866` 15:42, `2801995662` 16:33). Who removed it and whether it was read is not established.
- **The pool's journal** between 16:10 and 16:34 holds one status line at 16:33:00 (`3 agent(s) over CV,SystemNix,go-taskqueue … verify enforced`) and one rate-limit requeue of another task; no line names this task's release or a verify run.
- **What is established and what is not:** three claims wrote complete reports and none completed; the verify log grew after the third pass's commit and ends without a verdict; the claims then lapsed. Which of the two loses the completion (a gate that fails or is cut, or a close that never reads the verdict) is not established.
- **This run's counter-measures:** the verdict file `/tmp/tq-verdict-3341121712.json` was written at 16:38 with the skeleton's path (265 bytes, read back), before the skeleton commit; this fill's commit starts at minute 18 of the claim; the verdict file is overwritten with the final numbers in the same command as that commit.

### 2. Standing failures on the host, read in passing from the battery of the deploy of 15:38 (not diagnosed, not re-probed)

The battery that ended at 16:06:59 lists six FAIL lines, five of them `STANDING` (failing for at least three batteries in a row): `llama.cpp Embeddings (localhost:8848) - … /health unreachable` and the same for the `Reranker (localhost:8849)` (lines 559 and 560), their API probes `/v1/embeddings` and `/v1/rerank` (628 and 629), `Service Sanity CPU - sustained >100% of one core over 10s: tq-agent-pool.service=420%CPU` (771) and `cvagent scan - no 'done: scanned=' line in 26h` (797). This run did not probe the two servers or the scan, did not read their journals, and did not check which rows own them (f) #6). The deploy's exit code 3 is theirs.

### 3. Documentation debt found by this pass

One line of the third pass's report aged within the half hour (its "the log held no `deploy exited` line"): a dated addendum is appended to it (docs-health log). Nothing else found: `CHANGELOG.md` opens with the mint's two fixes and the root disk entry, as the third pass left it.

## e) WHAT WE SHOULD IMPROVE

1. **The quadruple dispatch (recorded as the prompt asks).** One window, eleven claims, four reports. The dedup grep did its work three times (each later pass was a re-verification of about 25 minutes, not a full derivation); what fails is the close. New in this pass: the pool's verify log shows a whole-flake walk behind report commits whose own hook skipped that walk as eval-irrelevant, and that walk ends without a verdict. Queued as one row (f) #1); the verdict rows own the rest (d) #1).
2. **A lease that outlives its report.** The third pass's claim lapsed 22 minutes after its fill commit and after its verdict file was written; the lease rows stand (`TODO_LIST.md:2036`, `:3879`).
3. **The queue could see this loop at dispatch** (by citation of the third pass's e) #2): a status task whose payload has not changed since 2026-12-31 01:41:41 and whose `attempts` stay at 0 is a loop, not a window (row `:4061` owns the watermark).
4. **A done-prompt run budgets its commit into its clock.** The third pass's fill landed at minute 29 of its claim and its closeout was not recorded; this run started its fill commit at minute 18. A practice, not a row.
5. **The verdict file is written, then read back** (byte count after each write; done here).

## f) UP TO 50 NEXT THINGS

Ordered by value. "Row" means the row exists in `TODO_LIST.md`; "queued" means appended by this run.

1. **Queued:** the pool's verify gate behind docs-only report commits (d) #1).
2. The verdict and lease rows with this window as their measured cost: `:1734`, `:2026`, `:2036`, `:3879`, `:4061`.
3. Rows `:4299` and `:4300` (the pins of the two mint fixes), row `:4309` (the `restartTriggers` audit), row `:4310` (the post-deploy leg), row `:4311` (the drain budget).
4. Row `:4301` (the two deploy-gate legs): the second `-dirty` generation is live since 15:50.
5. Rows `:4302`, `:4303`, `:4304` (format and lint of task E's Nix files; the `paperlesswf` legs; the library twins).
6. The six standing or failed smoke checks of the battery of 16:06 (d) #2): read once whether each is still red and which row owns it; no row minted here.
7. The wedge check in the live Gatus configuration, read once (four passes have not).
8. **Queued:** the owner question of g) #1.
9. By citation of the earlier passes' f): the CI deploy key, the Observable imports push, the polkit owner part, the relay question, E item 4, the DOMAIN_LANGUAGE entry.

## g) UP TO 3 QUESTIONS

1. **Shall the status task of this window be dismissed by hand, or left open as the test case for the pool's close?** It has a full report and three re-verifications on master and eleven claims without a completion; a further claim can only repeat the fourth pass. Queued as a blocked row. (The mechanism behind it is row `:3879`, `[decision]`, not re-asked.)
2. By citation, unchanged and not re-asked: gate A4 (row `:4306`) and the Caddy TLS wedge issue (row `:4307`).

## h) BAND DRIFT

**None recorded.** Read fresh at 16:43: `TQ_DB=/mnt/pool/services/tq/tq.db tq facts --after 0 --type task.reprioritized` answers `(0 facts)`; the control `--type task.dead-lettered` answers a fact line (seq 2240 of 2026-09-11), so the query ran. No priority of the window moved in the journal's record; this is the fourth pass that reads the same.

## Docs-health log

- **This report**, filled in place over the skeleton `cda1880a1`, as its own commit and not an amend: the index entry and the addendum below cite that hash, and an amend in a shared tree rewrites whatever another session put on top.
- **`docs/status/README.md`:** the index entry of this report at the top.
- **The 15:48 report:** a dated addendum at its end (the end of the deploy, no eighth switch, the release of its claim). Its body is not rewritten.
- **`TODO_LIST.md`:** two rows appended ((f) #1 and the question of g) #1); no tick (each open row re-read in b) is still open); no row reworded or deleted. The rows carry the library link the earlier passes' rows carry; `docs/todo/*.md` is outside this prompt's scope list, so no library twin was written.
- **Not edited, on purpose:** `CHANGELOG.md` (its first two entries re-read at HEAD and true), `FEATURES.md` and `AGENTS.md` (not re-read in this pass; the third pass found them current and nothing of this window changed since), the root `README.md`, `ROADMAP.md`, `docs/DOMAIN_LANGUAGE.md`.
- **Not archived:** no report moved to `docs/status/archived/`. The window keeps open follow-up rows (4299 to 4304, 4306, 4307, 4309 to 4311), and a move is a rename, which puts the commit through the hook's whole-flake walk.
- **Not formatted:** this file did not go through dprint (the run's clock went to its commit); its tables are hand-written.
- **Concurrent activity:** no commit between `59ce57b2f` (16:11:02) and the skeleton (16:38:12).

## Self-review

- **Claims and their evidence.** Every file:line of a) and b) was read at `cda1880a1` (`rg -n`, `sed -n`, `ls`); every LIVE line was read on the host between 16:43 and 16:44 (profile links, `nixos-version --json`, deploy logs, bus properties, a `/dev/tcp` probe, journals with full dates, `stat`); the journal figures come from one `tq show` dump and two `tq facts` queries with a control.
- **Not verified by this run:** the first report's body beyond its headings and opening lines; the three closeouts; the VM tests and negative legs (none rebuilt); why the verify walk's log ends inside the walk; who removed the third pass's verdict file and whether it was read; the pool's own reason for each release (its journal names none); the live Gatus configuration; `FEATURES.md:91` and the `AGENTS.md` bullet of the earlier passes; whether the six failed smoke checks are still red; the canary timer; whether rows 4299 to 4311 were dispatched since they were queued (their `[ ]` state was read, nothing more).
- **A claim this report makes that a reviewer should check first:** that the second write of the verify log (to 16:19:10) is the verify walk of the third pass's exit. It rests on the file's name, its mtime and the pool being its writer; no journal line names that run.
- **A count this report corrects:** the earlier passes call the third pass the task's tenth claim; the journal's first `task.claimed` fact is at 01:41:41 (43816), 36 s before the requeue they dated it by, so this run is the eleventh.
- **What this run would do differently:** nothing of substance; it kept its reads to three batches and started its fill commit at minute 18 of its claim.

_Attribution:_ written by the status reporter of the done prompt (task `000001a2c98ba4554b7befc489b700000000`), one session, 2027-01-01 16:33 to about 16:58 CET.

## Addendum (2027-01-01 17:36 CET, written by the fifth pass)

The open sentence of d) #1 (which of the gate or the close loses the completion) has an answer in the records, read by the fifth pass: the kernel's memcg OOM killer ended two `nix` evaluations inside `/system.slice/tq-agent-pool.service` at 17:00:50 and 17:04:05 (anon-rss 6,803,724 kB and 6,296,984 kB), the verify log's last write is 17:00:54, the pool unit died `oom-kill` at 17:04:18 and started again at 17:11:00, and this report's own claim was released on lease expiry at 17:11:02.142, 16 min 20 s after its fill commit `70a71d850`, then re-claimed in the same millisecond. The live pool passes `--verify-wrapper`, and the walk was inside the pool's cgroup all the same. Evidence, and what the inference does not cover: [the fifth pass](./2027-01-01_17-17_re-verification-fifth-pass-done-prompt-five-task-window-20261224-20261230-whole-TLD-gate-polkit-row-drive-ingest-miniflux-gate-proof-paperless-apply-ai-landings-rechecked-at-head-band-drift-self-review.md), d) #1.
