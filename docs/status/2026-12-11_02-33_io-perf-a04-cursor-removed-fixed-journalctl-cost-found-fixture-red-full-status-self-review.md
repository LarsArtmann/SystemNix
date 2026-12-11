# I/O performance plan, session 3: A04 cursor removed, the fixed journalctl cost found, fixture red (full status with self-review)

- **Created:** 2026-12-11 02:33 CET (`date`), boot `9d597963`, HEAD `d9fdc1f42` (master, tree clean at 02:34).
- **Plan:** [2026-12-10 02:42 SUPERB io-performance](../planning/2026-12-10_02-42_SUPERB-io-performance-stop-unrequested-readers-keep-the-page-cache-keep-it-so.md) (`EXECUTING`, instance `crush-io-perf-2026-12-10T0242`).
- **Previous report:** [2026-12-10 19:01](./2026-12-10_19-01_io-perf-resume-a04-in-tree-fixture-pending-full-status-self-review.md).
- **State:** PAUSED on the owner's order ("STATUS UPDATE RIGHT NOW, THEN WAIT"). Nothing is deployed: `/run/current-system` still reads `…-nixos-system-evo-x2-27.05.20261201.c555305`, the store name it had before this session (the generation number was not re-read).
- **Owner ruling this session:** continuation ordered at about 19:20 ("READ, UNDERSTAND, RESEARCH, REFLECT. Break this down… Execute and Verify them one step at the time. Repeat until done."), interrupted by this report order.

## Summary

The session resumed at A04 and spent most of its time measuring `journalctl` before touching more code. Two results change the plan. First, the oomd cursor that the last session built (decision D4) saves nothing: for a quiet unit the plain 24 h window query costs the same 3.4 MiB per journal file as a cursor walk, and a cursor adds a state machine with a silent-empty failure mode (probed live: a well-formed cursor that belongs to no open file gives rc 0, no output, no error, forever). It is removed from the tree. Second, every `journalctl` call pays a fixed cost in EVERY open journal file (index probes that each pull a 128 KiB readahead window): about 3.4 MiB per file for a unit-filtered query, 7 to 10 MiB with a time seek, with 100 files about 340 MiB to 1 GiB per cold invocation. That fixed cost, not the matched data, is what the small walkers read (plan fact F9: 386 to 961 MiB per run), so the byte targets of A04 to A09 cannot be reached by rewriting queries alone. The six cached 24 h counts (the real, large scans) are kept. The behavioral fixture for them was written and committed by the daemon, and its first real run is red (24 passed, 21 failed) on three fixture defects named below.

## a) Fully done

| # | What | Where | Verified by |
| --- | --- | --- | --- |
| 1 | Em dashes removed from the new A04 text (13 lines, not the "about 8" of the last report) | `modules/nixos/services/system-health.nix`, rev `4f11ae4ee` | `git diff 6ae62b2a2^ -- … \| grep '^+' \| grep -c '—'` = 0 |
| 2 | oomd cursor machinery removed again: `oomd_walk`, its reaper line, the 11-line D4 paragraph, the three-field consume block and both HELP texts are back to their pre-A04 shape | same file, same rev | `rg 'oomd_walk\|oomd_cursor\|oomd_new\|oomd_mode'` = 0 hits; `nix-instantiate --parse` rc 0 |
| 3 | The oomd walk is a plain `walk_journal … systemd-oomd "-24h" … 60 &` again; the numeric guard on the persisted total (`prev_oomd`) is kept | same file | same |
| 4 | `walk_cached` reads its cache line with `head -c 64` instead of `cat` (a planted large file can no longer be read whole) | same file | parse rc 0 |
| 5 | `journalctl --cursor-file` semantics probed live on systemd 262 (table R1 to R6) | probe scripts under `~/.cache/io-perf/probe/` | outputs in section "Research findings" |
| 6 | Cold cost of every `journalctl` call type the plan uses, measured in root scopes with IO accounting on one archived 109 MiB file and on the whole journal (R7 to R15) | same | same |
| 7 | Behavioral and wiring fixture written for `walk_cached`: 14 behavior legs (no cache, fresh, 1799 s, 1800 s, clock ahead, four corrupt shapes, cached rc 2, cached 124, walk rc 2, walk rc 2 over a stale cache, timeout, rc 1 empty, rc 1 replay, unwritable dir) and 20 static pins (six routes cached, six old routes absent, TTL, cache name, reaper, status gate, oomd still plain, no cursor residue, numeric guard) | `scripts/test-system-health-walk-cache.sh`, rev `f7a66a0cd` (daemon sweep) | `bash -n` ok, `shellcheck --severity=warning` rc 0; first run RED, see d) |
| 8 | Freshness fixture still green on the changed module | `scripts/test-system-health-freshness.sh` | 45 passed, 0 failed (02:34) |
| 9 | Session start probe run | `scripts/session-start-probe.sh` | 3 of 8 workflows green, backlog 3581 open rows, 20 failed units, load 96 at start |

Net A04 diff against the pre-A04 revision: about +55 / -6 lines in one file (the `walk_cached` function and six call sites, plus the three-line `prev_oomd` guard).

## b) Partially done

| # | Item | State | Missing |
| --- | --- | --- | --- |
| 1 | A04 fixture (`scripts/test-system-health-walk-cache.sh`) | written, linted, committed red | three defects fixed, green run, mutation legs proving it can fail |
| 2 | A04 as a task | code complete, unproven in a build | flake check pin, rendered-unique, collector build (shellcheck gate), `ExecStart` eval, three scope runs, metric parity, plan §12 line |
| 3 | Plan bookkeeping | plan file untouched since 02:57 on 2026-12-10 | §12 A04 line, §5 D4 row corrected, new tasks and gate for the fixed cost finding |
| 4 | Commit hygiene | three daemon sweeps carry the work (`6ae62b2a2`, `4f11ae4ee`, `f7a66a0cd`), none with a message that says what it is | no pathspec commit this session; attribution is this report only |
| 5 | Measurement harness | working but private: `~/.cache/io-perf/probe/{lib,inner,inner2}.sh`, `p1` to `p11` | not in the repo, no selftest |

## c) Not started

- A05 (`signoz-evaluator-deadman` newest match), A06 (`llama-vlm-cap-idle`, Q6), A07 (mail-relay and usb-flap, Q7), A08 (watchdog, canary), A09 (clickhouse timers, niri-health): no edit this session. Only the measurement that backs A05 exists (R9).
- A04.5 note (papdashboard `-1h` pair unchanged: it is a 1 h detector; the `:925` last-ok walk already uses `--reverse -n 1`) is still only in the 19:01 report, not in the plan.
- B01 (frozen worktree proof), B02 (gated deploy), B03 (verify reads): not started. Generation 1043 is still live; the tree is not deployed.
- Phases C, D, E: not started. Gates G2, G3, G5 are unanswered since the 17:02 and 19:01 reports; G4 has never been asked.

## d) What went wrong (totally fucked up)

1. **The fixture is red in HEAD.** First real run at 02:34: 24 passed, 21 failed. All 21 come from three defects in the fixture, none seen in the module:
   - the nix-escape step of the extraction (`sed 's/''\$/\$/g'`) leaves `''` in the extracted text: the mktemp error shows the template `…/tfd/.system_health_walk_''test-key_state.XXXXXX`, so every leg that needs the cache file breaks. Root cause not yet diagnosed.
   - the legs read the harness's stdout instead of the walk's result file, so every leg reports `got out ''`.
   - the reaper pin greps a pattern that begins with `-name`, which grep reads as options (`grep: invalid max count`): a false FAIL.
   It is referenced by no flake check, so no gate is red because of it. The daemon committed it before it ever ran.
2. **A 28 minute probe bug.** The inner script of the cost probe read `a.args` instead of `p2.a.args`; the empty argument list turned all seven legs into a bare `journalctl`, a full dump of the journal: 2.1 to 3.8 GiB read and 209 to 280 s each, memory peak at the 4G cap. I learned it from the job report, after the seventh run. That is about 20 GiB of pointless reads on the box this plan exists to relieve.
3. **The oomd cursor was designed and landed without measuring the walk it replaced.** The last session built a 65-line state machine on the belief that the oomd 24 h count is a full day scan. One 0.05 s measurement (R7: 3.4 MiB for `-u systemd-oomd --since -24h --grep`, the same as `-n 1` and as the cursor walk) shows a quiet unit was never expensive. Two sessions of work went into it, then out again.
4. **The last session's "verified" for the extraction was hollow.** "Both functions extracted from the module pass `bash -n`" is true with `''` left in place. The first behavioral run is the one that counts and it came a session late.
5. **No pathspec commit, no plan line, for about seven hours of session.** Everything is a heuristic daemon commit (`chore: auto-commit 1 changed file(s) (heuristic)`).
6. Two failed attempts to decode the journal file header by memory of the struct layout (offsets did not line up), about 10 minutes, no result.
7. The tree sat idle from 23:20 (last daemon sweep) to 02:33 (this report's `date`); the interrupt reached me after the shellcheck call and no work ran in between.

## Research findings (measured this session, all on this box)

### `journalctl --cursor-file` on systemd 262

| # | Case | Result | Probe |
| --- | --- | --- | --- |
| R1 | valid cursor at the newest entry, nothing newer | rc 0, 0 lines, cursor file untouched | p1c |
| R2 | malformed cursor, or seqnum beyond the file | rc 1, `Failed to seek to cursor: Invalid argument` on stderr, file untouched | p1a, p1b |
| R3 | well-formed cursor whose seqnum id belongs to no open file | **rc 0, 0 lines, nothing on stderr, file untouched**: a silent empty result that never ends | p1f T2 |
| R4 | cursor whose entry is gone, seqnum below the open file | rc 0, every line of the open file walked (154 lines, 14 kills), nothing on stderr | p1f T1, T5 |
| R5 | cursor on the entry before the last kill line | 1 line, 1 kill, cursor advanced: the entry at the cursor is not re-read | p1f T4 |
| R6 | real cursor shape | `s=<32 hex seqnum id>;i=<seqnum hex>;b=<boot id>;m=<monotonic>;t=<realtime>;x=<hash>` | p1 |

### Cost per call

Each leg ran as root in its own transient scope (`sudo -n systemd-run --scope -p IOAccounting=yes -p MemoryAccounting=yes -p MemoryMax=4G`), after `dd if=<file> iflag=nocache count=0` evicted the named file.

| # | Query | Bytes read | Probe |
| --- | --- | --- | --- |
| R7 | one archived 109 MiB system file: `-u systemd-oomd -n 1 -o export`; `--cursor-file`; `--since --until --grep`; `--since --grep` | 3.4 MiB each | p4 s3 to s6 |
| R8 | same file: `--since -10 min -n 1` without unit; `-n 1 -o export` | 10.3 MiB; 7.2 MiB | p4 s1, s2 |
| R9 | busy unit (`signoz.service`), newest match: forward `--since --grep … \| tail -1` against `--reverse -n 1 --grep` | 57.1 MiB in 0.24 s against 12.9 MiB in 0.06 s, identical output line | p4 s7, s8 |
| R10 | same two queries without a unit filter | 56.8 MiB against 18.0 MiB, identical output line | p4 s9, s10 |
| R11 | whole journal: first cursor walk after a quiet minute, then seven more with cursors 2 min to 24 h old | 246 MiB, then 0 MiB each | p3 |
| R12 | whole journal: `-n 1 -o export` as first call, cursor walk right after | 11 MiB, then 134 MiB | p2 a, c |
| R13 | truncated 16 MiB `.journal~` file: unit-filtered, then newest entry | 5.8 MiB; 9.5 MiB | p5 t3, t4 |
| R14 | bare `journalctl` (whole journal to /dev/null), seven runs | 2.1 to 3.8 GiB, 209 to 280 s, memory peak at the 4G cap | p2 (the bugged run) |
| R15 | block IO of one cold call on one file (perf, `block:block_rq_issue`) | 549 to 584 read bios, 82 to 97 of them 128 KiB readahead | p8 |

### What the journal looks like

| # | Fact | Value | Source |
| --- | --- | --- | --- |
| R16 | journal directory | 100 files, 88 to 112 MiB each (multiples of 8 MiB); system files rotate about every 3 h, user files about every 5 h; `journald.conf`: `SystemMaxUse=8G`, `MaxFileSec=1week`, no `SystemMaxFileSize`; 0 rotation lines in 30 h of journald's own log | `ls`, `/etc/systemd/journald.conf`, journal |
| R17 | mount and layout | `/var/log/journal` is btrfs `compress=zstd:3,ssd` on `nvme1n1p2`; extents are "encoded", 128 KiB logical; on disk about 0.88 of logical size | `/proc/mounts`, `filefrag -v`, `stat` |
| R18 | journald under pressure | 37 `Under memory pressure, flushing caches.` lines in 30 h | journal |
| R19 | box during the session | load 96, io PSI some avg10 15 % and avg300 32 % at 19:2x; one traced `journalctl` read waited 5 to 7 s between bios at 22:0x | `/proc`, perf timestamps |
| R20 | tools | `vmtouch` is not installed; `dd iflag=nocache` evicts; `systemd-run --user --scope` fails with `Job failed` for user `lars` in the agent shell, `sudo -n systemd-run --scope` works; sudo drops the environment, so the probe hands data over through files | live |

### What follows from it

- **C1 (D4 is withdrawn).** A cursor for the oomd total buys no bytes: for a quiet unit the unit-filtered window query costs the same fixed 3.4 MiB per file (R7). The cursor variant is removed.
- **C2 (the fixed cost).** Every `journalctl` call opens all 100 journal files and probes an index in each; every probe pulls a 128 KiB readahead window (R15). A unit-filtered call therefore reads about 340 MiB cold on the whole journal (R11, R12: 134 to 246 MiB observed when partly warm), a time seek without a unit about 0.7 to 1 GiB (R8). The plan's byte targets for A04 to A09 (20 to 300 MiB per run) are below that floor for every walker that calls `journalctl` on a cold cache.
- **C3.** `--reverse -n 1 --grep` is the right newest-match form: 4.4 times fewer bytes than the forward scan with `tail`, same verdict (R9). A05 stays as planned.
- **C4.** The levers on the fixed cost are not in the plan: keep the journal's index pages resident (pin them), fewer journal files, fewer `journalctl` calls per cycle.

## e) What we should improve

1. **Attack the fixed cost, not only the queries.** Prototype a small root service that locks the head region (header and hash tables, about 4 MiB) of every journal file in RAM, about 400 MiB at today's file count, re-scanned when files rotate. A/B it against R7 and R11 before anything is wired. It needs the owner's word on memory (question 1).
2. **Find out why files rotate at about 100 MiB** (R16) when the configured file size limit is the 1 GiB default; if the count of files is what the fixed cost scales with, fewer and larger files help every walker at once (question 2).
3. **Rebase the phase A targets** on "data bytes the query reads" and treat the fixed cost as its own line, otherwise every A04 to A09 close-out reports a miss it cannot fix.
4. **Measure a walk before designing around it.** One evicted file and one scope answer in seconds what a session of design guesses at.
5. **Fixtures must fail closed on their own extraction** (assert the extracted text carries no `''`), and a fixture runs before the daemon can sweep it: write it, run it, then leave it.
6. **Probe hygiene:** wrap every probe command in `timeout`, assert the argument handoff inside the inner script, run one leg before a loop.
7. **Log plan deviations when they happen** (D4 withdrawn, the A04.5 note), not in the next status report.
8. Keep the measurement harness: it is the tool for B03 and E01 and currently lives only in `~/.cache`.

## f) Next things (in order)

| # | Thing | Done when |
| --- | --- | --- |
| 1 | Fix the three fixture defects (escape step, result file read, `grep -e` for the reaper pin) | fixture green |
| 2 | Mutation legs for the fixture: TTL 1800 changed to 180 and 18000, one route back on `walk_journal`, status gate removed, `oomd_walk` name reintroduced | each fails for its own reason, control passes |
| 3 | Pin it in `flake/parts/checks/selftests.nix` beside `system-health-freshness-selftest` | `checks.x86_64-linux.system-health-walk-cache-selftest` builds and passes |
| 4 | `system-health-rendered-unique` and the freshness selftest on the final tree | both green |
| 5 | Eval `systemd.services.system-health-metrics.serviceConfig.ExecStart`, build the collector script | shellcheck gate of `writeShellApplication` passes |
| 6 | A04.7: three runs of a copy of the built script with `textfileDir` substituted, in root scopes; metric names against the live `system_health.prom` | bytes per run written down (expect the fixed cost on the first, see C2); every metric name present |
| 7 | Plan: §12 A04 line (revs `6ae62b2a2`, `4f11ae4ee`, `f7a66a0cd`, the numbers above), §5 D4 withdrawn, A04.5 note, new tasks F01 to F03 and gate G9 for the fixed cost | plan reads whole |
| 8 | Pathspec commit for the fixture fix with a real message (the daemon commits cannot be amended: they sit under foreign commits) | `git show --stat HEAD` |
| 9 | F01: pin prototype (small Go tool, head region only), A/B against R7 and R11 | before and after table |
| 10 | F02: identify the rotation trigger at systemd 262 (`journalctl --header`, journald source), decide file size vs. file count | a written answer |
| 11 | A05 deadman: `--reverse -n 1 --grep`, cold A/B on a pristine copy of an archived file | same verdict, bytes per run |
| 12 | A06: Q6 two-scope probe (`llama-vlm.nix:208`, `_llama-idle-activity.nix:60-62`), then newest match and timeouts | Q6 answered, four constructed cases |
| 13 | A07: Q7 state files, clamp `since=0`, grep inside `journalctl`, both collector selftests | selftests green |
| 14 | A08: watchdog `harden {}` and timeout, canary grep inside | one run each, bytes written |
| 15 | A09: the two `clickhouse-client` timers and `niri-health` | bytes per run written |
| 16 | B01: frozen worktree, toplevel `--keep-going --no-link` | rc 0, or every failing derivation named |
| 17 | B02: `deploy-when-quiescent.sh --probe`, then `--fire` | `deploy exited code=0`, boot entry anchored |
| 18 | B03: overview `io.stat` flat 15 min, every timer's `Consumed`, metric parity, `post-deploy-check.sh` | before and after table |
| 19 | E01: `scripts/collector-read-budget.sh` with selftest, wired into pre- and post-deploy checks | 900 MiB fixture FAILs |
| 20 | E02: top-reader and refault metrics, the budget lint for journal walkers under small budgets | lint red on a 64M walker |
| 21 | E03: census and request-stage scripts out of `~/.cache`, pinned | both selftests in flake checks |
| 22 | E04: `docs/agents/stability.md` method and traps, two AGENTS.md bullets (measure a walk before a cursor; the fixed `journalctl` cost), CHANGELOG, at most 3 queue rows | docs present |
| 23 | E05: 24 h re-census, final report, `plan-marker.sh done`, push | "now, target, measured" filled |
| 24 | Land the probe harness as a repo script with a selftest (root scope, IO accounting, eviction, per-call bytes) | script and selftest present |
| 25 | Inventory the long-running `journalctl --follow` clients (two seen: an sshd follower, a JSON `--directory --all --after-cursor` follower) and what they re-read on rotation | list with owners |
| 26 | C04 moves up in value: fewer journal lines mean fewer files, which shrinks the fixed cost of C2 | lines per hour before and after |
| 27 | C01: units that thrash inside their budget (`tq-agent-pool`, `cv-server`, `cvagent-scan`, `llama-chat`), Q1 | table |
| 28 | C02: `papdashboard` re-reading a 51 MiB database at 69.5 MB/s | bursts gone |
| 29 | C03: forgejo mirror sync schedule and tier | per-run bytes |
| 30 | C05: build admission behind G4 | fixture refuses under PSI |
| 31 | D01: trim gate behind G2 | fixture under PSI |
| 32 | D02: scheduler A/B behind G3 | verdict |
| 33 | A02: upstream overview push behind G5 | lock rev moved |
| 34 | D03 to D05: scheduler rule, buildcache device, QLC root | numbers, decision rows |
| 35 | Gatus and SigNoz alert lists snapshotted before the deploy (O4) | snapshot file |
| 36 | Explain `systemd-run --user --scope` failing for user `lars` (R20) or document it | answer |
| 37 | `vmtouch` missing while `scripts/bench-cold-load.sh` documents it as its eviction path | package added or doc fixed |
| 38 | Why the 8 MiB `user-30010.journal` could not be evicted (R20, a follower may hold it mapped) | answer |
| 39 | journald's 37 "Under memory pressure" flushes in 30 h (R18): is journald's own cache limit part of the storm | a note or a row |
| 40 | Re-read `docs/agents/stability.md` "Unit-budget thrash" against C2 and correct it (the budget rule explains the thrash, not the fixed seek cost) | section reads true |

## g) Questions I cannot answer myself

1. **Memory for the journal index (new gate G9).** May a small root service lock the head region (header and hash tables, about 4 MiB) of every journal file in RAM, about 400 MiB at today's 100 files, re-scanned when files rotate? The alternative is locking the whole journal, about 8.5 GiB. I recommend the 400 MiB variant after a measured A/B. Locking memory is a policy decision, so I will not do it without your word.
2. **Journal layout (new gate G10).** If the fixed cost turns out to scale with the number of journal files: may I change the journal layout, larger files or a lower `SystemMaxUse`? Plan decision D10 keeps the evidence window, so this is your trade between days of evidence and I/O.
3. **The open gates and the deploy.** G2 (trim pressure gate, no USB cache disks), G3 (one-hour scheduler A/B on `nvme1n1`, restored) and G5 (push the upstream overview fix, float the input): "yes" to all three recommended defaults? And shall B02 (the deploy of phase A) go ahead while they are open? Without answers D01, D02 and A02 stay parked; the deploy does not depend on them.

## Self-review

- **What did I forget?** The plan file (no §12 line, D4 still describes the cursor), the A04.5 note, a pathspec commit, and the rule that a fixture runs before it is left alone.
- **What could I have done better?** Measure first: R7 would have deleted the cursor design before it was written; a one-leg smoke run would have caught the 28 minute probe bug in seconds; the fixture should have been written and run before the header archaeology.
- **What could I still improve?** Items e) 1 to 8 above; the fixture's unwritable-directory leg duplicates its harness call and should use the `leg` function.
- **Claims I did not verify:** the generation number (only the store name of `/run/current-system`); the cause of the `''` residue in the fixture's extraction; the cause of the 100 MiB rotation; that a head-region pin removes the fixed cost (it is the hypothesis behind question 1, untested).
- **The next resuming assistant:** read the newest owner message first; the last recorded instruction is to wait.
