# The pool's gate runs in its own scope on the live host: overnight seven gates and three baseline probes ran outside the pool, three of them above its 8G bound, and the pool kept one process from 2026-12-21 10:51 to 2026-12-22 06:38; the proof row is not ticked, the scope's 45-minute runtime ended two stalled gates, and the release tag of go-taskqueue is not cut (2026-12-22 06:38)

**Created:** 2026-12-22 06:38 CET (the clock at report time) · the session the owner resumed on 2026-12-20 20:22: this report covers the stretch after the 07:10 report of 2026-12-21 (its push, the SystemNix side, the deploy of another session that carried it, and the first night on the live pool) · SystemNix `e73d40ddd` at report time · go-taskqueue master `2efea547` (read from the remote at 06:4x)

**Scope line.** One piece of work: the pool's verify gate, which ended the agent pool at every task exit until generation 1079. Since the last report it was pushed, wired, deployed and, overnight, proven on the live pool. Nothing else was changed in SystemNix by this session: one module, one test file, one lock entry, the runbook, the changelog, one bullet in `AGENTS.md`, two queue rows with their library mirrors. The owner's instruction to wait ends the stretch with this report; the rows and sections it corrects are listed in section f.

**Verified here** (each read between 2026-12-21 09:10 and 2026-12-22 06:45):

- go-taskqueue: `git push origin gate-release:master` moved `052f770e..2efea547` (two commits: `10484e7f` the battery's toolchain pin, `2efea547` the gate's run variables with `--verify-wrapper`); the remote's master read `2efea547` again at 06:4x today. On the pushed tree: `go test ./...` of `internal/executor` `ok` (40.6 s) and of the facade `executor` `ok`, `scripts/test-cmd-tq.sh` `ok` (10.9 s), `scripts/check-facade-parity.sh` `OK: 5 facades`; gofmt empty.
- Three gates failed before the push and were paid inside `2efea547`: `check-flag-count.sh` (`tq worker registered flags: expected 17, got 18`; `tq agent-pool … expected 69, got 70`; the baseline moved with `--update`, then `flag counts ok: 24 commands match the baseline`), `lint-lll-changed.sh` (six added lines over 120 characters in `cmd/tq/agentpool.go`, `cmd/tq/main.go` twice, `internal/executor/verifygate.go`, `internal/executor/verifycommand_test.go` twice; after the wrap `no added line exceeds 120 chars`), and `check-script-syntax.sh` (`154 checks ok, 1 failed`: two shellcheck warnings in `scripts/check-closeout-presence.sh:48` and `scripts/heal-daemon-sweep.sh:542`, two files this change does not touch). Green by name: version agreement, doc references, dead references (2034 baselined, 0 new), citation drift, push timing.
- CI on `2efea547` (run `50761425656`, 2026-12-21T08:35Z): `failure`. The same four jobs fail as on the last run before it (`49527648748`): `nix` stops at `checks.x86_64-linux.templ-freshness`, `govulncheck` fails, and `test` and `cqrs-lint` end between 08:36:09 and 08:36:39 at the checkout (credential cleanup is their last logged step): they ran no Go test. `consumer`, `gosec`, `test-postgres` and `test-windows` pass. No line of the failed-job log names `internal/executor` or `cmd/tq`.
- SystemNix: `nix flake update go-taskqueue` moved the input from `d03bbfad` (2026-12-17) to `2efea5474b99` (2026-12-21), read back from `flake.lock` (3 lines changed). `checks.x86_64-linux.tq-agent-pool` builds green with its two new legs (`pool-gate-runs-in-its-own-scope`, `pool-carries-the-user-bus`) after two corrections of the test (an invalid regular expression, then `attribute 'lars' missing` in the pure evaluation: the uid now reads `or 1000`). The evo-x2 evaluation on the main tree passed at 14:1x (toplevel `jppdcgiaf…`, pool package `bw2xp5xp…-go-taskqueue-0.4.2`, the unit's `ExecStart` 358 characters ending in the quoted wrapper line, its `Environment` holding `XDG_RUNTIME_DIR=/run/user/1000` and `DBUS_SESSION_BUS_ADDRESS=unix:path=/run/user/1000/bus`).
- Live: another session's deploy of 10:31 (`2026-12-21_10-31-37.log`: `✓ Boot-entry anchored`, `deploy exited code=3 at 10:58:46 after 1629s`, its FAIL line the health hub's `dnsblockd/reachable`; its three `tq` lines PASS) carried the change as generation 1079. At 14:1x the running system and the newest profile were both `system-1079`, the pool's process ran `/nix/store/bw2xp5xp…-go-taskqueue-0.4.2/bin/tq`, its command line held `--verify-wrapper` and the `systemd-run --user --scope` line, its environment both variables (2 of 2), and the new binary's help named the flag.
- The wrapper under signals: a `SIGKILL` or `SIGTERM` to `systemd-run --scope` ended the process it started and the scope read `inactive`, five times (a sleep of several minutes in the gate's place); no process was left.
- The first night on the live pool, from the watcher's log (`~/.cache/go-taskqueue-gate/live-gate-proof.log`, 16 lines, every line carrying the pool's `MainPID` at that moment):
  - the pool: `MainPID 23024`, `NRestarts 0`, on every line from 14:59:59 on 2026-12-21 to 06:34:07 on 2026-12-22, and the same at 06:38 today (running since 10:51:00 on 2026-12-21: 19 h 47 min);
  - seven gate scopes and three baseline probes ended, all under the user manager: `tq-verify-…81f1f66e….scope` three times (1 min 53 s wall, 6.2G peak; 9 min 18 s, 23G; 19 min 26 s, 26.9G) with one baseline probe (1 min 47 s, 6.2G); `tq-verify-…81f1f3….scope` twice at exactly the runtime limit (`Scope reached runtime time limit. Stopping.` at 01:20:13 and 02:09:43, `Failed with result 'timeout'`, about 2 min of CPU in 45 min of wall time each, 5.1G and 6.7G) with a baseline probe after each (1 min 45 s and 1 min 34 s, 6.2G); `tq-verify-…396a27….scope` (20 min 47 s, 24.8G); `tq-verify-…c050a3….scope` (2 min 26 s, 7.8G);
  - three gates peaked above the pool's own bound of 8G (23G, 24.8G, 26.9G), the highest at 84 % of the scope's 32G;
  - the pool's verdicts in its journal since 15:30 on 2026-12-21: `verify gate failed without judging the task; requeued without attempt burn … class=gate-dead … reason="exit status 1"` (01:28:28), `… class=gate-slow … reason="signal: killed"` (04:48:36, the gate that ended after 9 min 18 s at 23G), and `gate-slow guard: verify leg died after the work landed; completed without re-dispatch … class=gate-slow` (06:34:08); one task went on to a review after its gate (05:31:45, `review: skipped docs-only change`);
  - two more units passed under the watcher's filter that are not the pool's: `tq-verify-5c.service` and `tq-verify-5d.service` (02:30:55 and 02:35:24, 1G and 925.7M peaks), services with two-character names; nothing in SystemNix or go-taskqueue starts a unit by that name.
- The user journal holds no `Started tq-verify-…` line: the watcher counted 0 starts against 15 end lines.
- What else the pool's journal shows since 15:30 on 2026-12-21 (286 lines): preflight refusals `repo /home/lars/projects/SystemNix has uncommitted changes; refusing to run agent`, provider rate limits with waits up to `6h0m29s` (18:07), two `environmental requeue streak burned the attempt … code=env-streak` (00:37:11 and 01:07:11), one park `parked on owner question … "retry after"=71h49m58s` (02:12:12), one rescue by `dlqfix` (02:26:45), one fix task minted by a review (05:31:45), a new status report task enqueued (06:36:44) and refused by its preflight twice.
- At 06:38: running system `system-1079` (no deploy since), load 19.8, IO pressure `avg10=9.52`; the tree's two dirty entries (`CHANGELOG.md`, `modules/nixos/services/system-health.nix`, the second one staged) are another session's.

**Not verified here:** what the pool's own verify time budget is (the pool's configuration names none; a search of `cmd` and `internal` for a default found nothing, so the number is unread); what ended the 9 min 18 s gate with `signal: killed` at 23G (below the scope's 32G); what the two stalled gates of 45 minutes waited on; why the baseline probes of that task returned 1; which lines the pool wrote for the second timed-out gate (its task was parked two minutes later); who started `tq-verify-5c` and `tq-verify-5d`; whether the three verdicts are all the verdicts of the night (the journal was searched by verdict wording and by four task ids); the outcome of the status report task enqueued at 06:36; the full battery of go-taskqueue after its step 54; the three local commits of 2026-12-16 in `~/projects/go-taskqueue` (untouched); the origin of the pool's startup line `projection worker died: restart budget exhausted projection=readmodel` (seen at 10:51:37 on 2026-12-21 and twice in the three days before).

## a) Fully done

1. **The fix is on go-taskqueue's master** (`2efea547`, a fast-forward of two commits), with the three gates a red full battery had hidden paid and named. Effort was M.
2. **SystemNix carries it**: the lock entry, the flag and the wrapper in the pool module, the two bus variables on the unit, two test legs that build green, a runbook section in `docs/services/tq.md`, a `CHANGELOG.md` entry, one bullet in `AGENTS.md`.
3. **It is live** since generation 1079, carried by another session's deploy of 10:31; the pool runs the new binary with the flag and the variables.
4. **The live proof the last report was waiting for exists**: seven gates and three baseline probes ran in scopes of their own, three gates above the pool's bound, and the pool kept one process id and zero restarts through all of them and for 19 h 47 min.
5. **A killed wrapper leaves no gate behind** (five probes).
6. **The reports of this session**: the 03:41 report corrected (20 edits), the 07:10 report written, indexed and given an addendum.

## b) Partially done

1. **The proof's bookkeeping.** The evidence is in; the queue row "Prove the pool's verify gate scope on the live pool" and its library mirror are still open, and the row's own criterion cannot be met as written (it asks for one start and one end line; a scope writes no start line). Blocker: none; it is this report's first follow-up. Effort: S.
2. **The scope's runtime bound.** `RuntimeMaxSec=45min` was taken from the upstream module's stop time, not from the pool's own verify budget, which I did not read. Overnight it was the bound that ended two stalled gates (the pool's deadline is evidently longer than 45 minutes). Both outcomes were harmless (gate-dead without a burn; a park). Blocker: the pool's budget is unread; the policy is the owner's (section g). Effort: S to read, S to move.
3. **The release of go-taskqueue.** Master carries the fix; no tag. Blockers: the repository's three red gates and its CI (c1). Effort: L.
4. **The watcher** `tq-verify-proof-watch` still runs (until about 15:00 today) although its proof is in. Effort: S.
5. **The verification of the release tree.** 54 battery steps ran yesterday; the rest never did. Blocker: the box and the three red gates. Effort: M.

## c) Not started

1. The tag wave of go-taskqueue (`v0.5.0` or later; a `v0.4.4` wave would skip the CLI's sub-tag that already exists).
2. The repository's debt: 170 error-lint findings in 28 files, the cadence of its status reports, 173 unbaselined sweeps.
3. The repository's CI: a credential for private inputs at checkout, `templ-freshness`, the http2 vulnerability.
4. The dead-lettered status task `000001a26af0da8c49793174f29400000000` (the row says "rescue it once the verify gate is fixed").
5. The stalled gates: what two gates of one task waited on for 45 minutes each with about 2 minutes of CPU.
6. The read model's projection worker (startup warning, three occurrences in four days).
7. `tq-verify-5c.service` and `tq-verify-5d.service`: who starts them.
8. `scripts/release.sh` refusing a version whose CLI sub-tag exists.
9. The working copy `~/.cache/go-taskqueue-gate/wt` and its local branch `gate-isolation`.
10. The formatting of `CHANGELOG.md`, `TODO_LIST.md` and `docs/services/tq.md` (`dprint check` fails on lines this session did not write).

## d) Totally fucked up

1. **I wrote a proof recipe from what I expected, not from a line I had seen.** The runbook and the queue row ask for one `Started` line and one end line per gate; a scope writes no start line, so the row could never pass as written. An agent dispatched to it would have parked it again. Found by reading the watcher's log this morning.
2. **I set the scope's runtime without reading the pool's own budget.** The two numbers sit in two places and I matched neither; the first night showed the scope's limit binding before the pool's.
3. **I said "first gate still unobserved" in three places** (the 15:25 addendum, its index sentence, the changelog entry) and left a 24-hour watcher for it; the proof arrived at 01:05 the same night. True when written, stale by morning.
4. **Yesterday's launch of a battery into a storm** (reported at 07:10) was not repeated: each heavy step since read the pressure first.
5. **Two wrong test legs before a right one** (an invalid regular expression, then a user the pure evaluation does not declare): each cost one evaluation.
6. **The battery's cheap gates were found by running the full battery three times** instead of by reading the script's step list once.
7. **The full battery was never finished**, on either branch; "tested" in the last report meant the modules of the change.

## e) What we should improve

1. **The pool's deadline, not the scope's, should end a gate.** Read the pool's verify budget, set the scope's runtime above it by a margin, and pin the pair in one test leg, so a slow gate keeps the pool's own classification.
2. **A proof recipe is written from an observed line.** The corrected recipe for a gate scope: one end line (`Consumed …` or `Failed with result …`) in the user journal and the pool's `MainPID` equal on both sides of it.
3. **A gate that is stopped by the scope reads `exit status 1` in the pool's log** (01:28:28), the same words as a gate that failed on its own: the wrapper should make a runtime stop visible, or the pool should log the scope's result.
4. **Two gates of one task spent 45 minutes each on about 2 minutes of CPU.** An evaluation that waits that long is frozen or locked (the memory guard's pause of eval workers is one known cause); a gate frozen for an hour reads as a timeout and costs the pool an hour per attempt.
5. **The pool's throughput is not limited by the gate any more but by what its journal shows**: refusals while other sessions leave the tree dirty, and the provider's budget (waits of six hours).
6. **A red battery hides cheap gates.** The flag count, the line length and the script syntax are three commands; they belong in a short list that runs before any push onto that repository.
7. **CI that dies at checkout is no verdict.** Two of the four red jobs of go-taskqueue ran no test on the pushed commit.
8. **"Not deployed" and "not yet observed" age within hours on this box**: the daemon commits within minutes and another session deploys; the state is re-pinned before it is written down, and the watcher is stopped when its proof is in.

## f) Things to get done next (ranked; 17 items, not padded to 50)

1. Tick the queue row "Prove the pool's verify gate scope on the live pool" and its library mirror with the evidence above, and correct the recipe in the row. High · S · Verification.
2. Correct the proof recipe in `docs/services/tq.md` (no start line for a scope) and in the `AGENTS.md` bullet; add the live proof to the `CHANGELOG.md` entry of 2026-12-21, which still says a gate on the live pool is not observed. High · S · Documentation.
3. Stop the watcher unit `tq-verify-proof-watch`. Medium · S · Cleanup.
4. Read the pool's verify time budget, move the scope's `RuntimeMaxSec` above it and pin the pair with a test leg; deploy with the next wave. High · S · Feature.
5. Rescue or dismiss the dead-lettered status task `000001a26af0da8c49793174f29400000000`, now that its gate can pass. Medium · S · Queue.
6. Diagnose the stalled gate: the run log of task `…81f1f3c6bbc…`, the guard's trips between 00:35 and 02:10, the nix daemon's state. Medium · M · Investigation.
7. Find what killed the 9 min 18 s gate at 04:48 (23G, `signal: killed`). Medium · S · Investigation.
8. go-taskqueue: pay the three release gates, then cut `v0.5.0` (the queue row of 2026-12-21). High · L · Feature.
9. go-taskqueue CI: a credential for private inputs at checkout, then `templ-freshness` and the http2 vulnerability. High · M · CI.
10. go-taskqueue: `release.sh` refuses a version whose CLI sub-tag exists. Medium · S · Bug.
11. The read model's projection worker and its startup warning. Medium · S · Investigation.
12. Identify the starter of `tq-verify-5c.service` and `tq-verify-5d.service`. Low · S · Investigation.
13. The pool's refusals on a dirty tree and the provider's budget: an owner decision (section g). High · owner · Policy.
14. Remove the working copy and the local branch `gate-isolation`. Low · S · Cleanup.
15. Run the whole battery of go-taskqueue once on master at a calm minute and list every failing gate. Medium · M · Verification.
16. Format the three shared documents whose lines fail `dprint check` (not this session's lines; one owner). Low · S · Documentation.
17. The three local commits of 2026-12-16 in `~/projects/go-taskqueue`: attribute and publish, or drop (section g). Medium · owner · Repository.

Harvest log: items 1 to 3 are done with this report (they close a row and correct text this session wrote); item 4 continues the two runbook and module surfaces and is a new row in `TODO_LIST.md` and `docs/todo/services.md`; item 5 is the existing status-task row of the queue; items 8 and 10 are inside the release row minted on 2026-12-21; items 6, 7, 9, 11, 12, 15 and 16 are NOT HARVESTED, on purpose: the session was told to stop after this report, the first two need a diagnosis before a row can name a fix, and the rest belong to go-taskqueue's own list.

## g) Questions only the owner can answer

1. **How long may one gate take at most?** The scope stops a gate after 45 minutes; last night that bound, not the pool's own deadline, ended two gates of one task (45 minutes each, about 2 minutes of CPU). I will read the pool's budget and set the scope above it; the number I cannot decide is the longest a SystemNix evaluation may hold a task on this box: 45 minutes as now, 90, or 120?
2. **What belongs to the three daemon commits of 2026-12-16 18:14 in `~/projects/go-taskqueue`** (17 files: session lineage, calibration resume, the pool's flags), on no remote and naming no task? My two commits went to master without them. Are they yours to attribute and push, or mine to take with the next wave, or to drop?
3. **Who gives go-taskqueue's CI a credential for its private inputs?** `test` and `cqrs-lint` die at the checkout on every run, so the pushed commit was never tested by CI. It is a secret on GitHub (the owner's hand): will you add the read-only token to the repository's Actions secrets, or should CI keep meaning four jobs?

WAIT FOR FURTHER INSTRUCTIONS!
