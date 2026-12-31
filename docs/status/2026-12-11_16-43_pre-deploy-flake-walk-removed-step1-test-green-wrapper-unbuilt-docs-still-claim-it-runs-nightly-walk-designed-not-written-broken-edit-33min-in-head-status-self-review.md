# Pre-deploy battery: the whole-flake walk is out of step 1 (test green, wrapper unbuilt), the docs still say it runs, the nightly walk is designed and not written; a broken edit of the battery script sat in HEAD for 33 minutes

**Report time:** `date` → `2026-12-11 16:43:12 CET`; this file was written until about 17:00.
**Session window:** 2026-12-11 about 01:05 → 16:55, in two working stretches: 01:16 to 04:20 and 15:38 to now. The owner ordered this report at 16:30 and a stop after it.
**Decisions taken by the owner in this session** (structured prompt, answered before 15:38): (1) remove the whole-flake walk from the deploy battery, (2) replace it with a nightly PSI-gated walk on the host (once per tree hash, alert-only via the failure toast; new unit, script, runbook).
**HEAD at report time:** `git rev-parse --short HEAD` → `8cb60cd70` (2026-12-11 16:14:23). Working tree clean at 16:30 (`git status --short` empty).
**Previous reports on this topic:** none. This is the first report on the pre-deploy step 1 removal.

## 0. Scope line

**Verified here** (each with the command or artifact that produced it):

- Memory census ring `/var/lib/prometheus-node-exporter/textfile_collectors/census-memory-ring.log` (sudo read, awk): the sample series of pid 4177510 (12 samples, 00:44:12 to 01:08:55 CET, peak 24.35 GB) and the peak RSS of 50 `nix` processes over the ring's 26 h (43 at or below 4.26 GiB, 7 between 8.1 and 22.9 GiB).
- `.crush/crush.db` (sqlite, read-only, index-backed time window): session `92f16527` started `nix flake check --no-build` at 00:25:51 and again at 00:43:39 CET, the second one in the background.
- `~/.cache/fc-doccounts.log` (mtime 00:41:01) and `~/.cache/fc-doccounts2.log` (mtime 01:11:23, last lines `all checks passed!`).
- cgroup `user.slice/user-1000.slice/session-26500.scope`: `memory.peak` 24.62 GB, `memory.swap.peak` 16.6 GB.
- `/var/log/systemnix-deploys/*.log` (509 files, 30-day retention): grep counts of step 1 verdicts (0 clean pass, 126 warn-only, 13 cached skip, 53 fail) and a classification of the 53 fails (saved in `~/.cache/predeploy-flakecheck-class.txt`).
- `nix --version` 2.35.6; `readelf -d` on the nix binary (needs `libgc.so.1` = boehm-gc 8.2.12 and `libmimalloc.so.3`); `nix flake check --help` (no worker flag; `--keep-going` keeps evaluating and reports errors as encountered).
- `bash scripts/test-deploy-pipeline.sh` → exit 0, 107 ok, 0 FAIL. Negative leg in `~/.cache/flake-walk/mut-pipeline/`: a copy with the walk re-added fails exactly the new tripwire (exit 1).
- `bash -n scripts/pre-deploy-check.sh` OK; greps for `flakecheck`, `FLAKE_CHECK`, `REAL_ERRORS` and non-comment `flake check` lines all return 0 in HEAD's copy.
- `git show --stat` of the daemon commits named below.

**NOT verified here:**

- The `pre-deploy-check` wrapper of the modified script was never built, so shellcheck has not run on it (section d, D2).
- No evaluation of the tree after the edit: no `nix flake check`, no evo-x2 toplevel eval. The box sat in the storm band the whole afternoon (io PSI some avg10 52.84 % at 15:45 and 67.73 % at 16:34, load 115 at 16:34, MemAvailable 10.8 GiB at 16:34).
- Which step failed in the 15:46:04 deploy attempt (log not inspected beyond the step headers and the last lines).
- The last successful deploy and the live generation (not checked).
- Whether `nix flake check` really evaluates every `nixosModules.<name>` standalone, as `docs/agents/nix-flakes.md:144` says. I found no such wiring in `flake.nix` and did not correct the line.
- What command produced four of the seven large `nix` processes in the census (only three were attributed).
- The README prose count "76 alert rules" (not re-derived).
- CI state (not probed in this session; AGENTS.md records the nix-check workflow red as of 2026-11-26).
- Nothing is deployed. No file of the nightly walk exists.

## 1. Where everything is

| What                                | Where                                                                                                                                                                                      | State                                                         |
| ----------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ | ------------------------------------------------------------- |
| Step 1 removed from the battery     | `scripts/pre-deploy-check.sh`, master `0165cd03c` (16:14:23)                                                                                                                               | in master, `bash -n` clean, wrapper unbuilt                   |
| Battery test updated (new tripwire) | `scripts/test-deploy-pipeline.sh`, master `8cb60cd70` (16:14:23)                                                                                                                           | 107 ok / 0 FAIL, negative leg proven                          |
| Re-measure paragraph                | `docs/agents/nix-flakes.md` ("flake-check memory profile"), master `8f9fbdf3f` (03:25:40)                                                                                                  | in master; its rule (1) now needs a rewording                 |
| crush.db `created_at` is seconds    | `AGENTS.md`, master `050cbd56a` (03:36:17)                                                                                                                                                 | in master                                                     |
| The broken intermediate commit      | `1fa8955b7` (15:41:27)                                                                                                                                                                     | in history, superseded two commits later, nothing consumed it |
| Nightly walk                        | nothing in the repo; design in section 4 of this report                                                                                                                                    | not written                                                   |
| Scratch artifacts                   | `~/.cache/flake-walk/` (`step1-replacement.txt`, `pdc.orig`, `pdc.new`, `pdc.out`, `mut-pipeline/`, `test-deploy-pipeline.out`, `a4-build.log`), `~/.cache/predeploy-flakecheck-class.txt` | outside the repo, to trash when done                          |

## a) FULLY DONE

1. **Root cause of the 25 GB process.** Pid 4177510 was the background `nix flake check --no-build` of agent session `92f16527` (tool call at 00:43:39 CET, "Re-run flake syntax check"), started to confirm a doc-counts fix after the 00:05:55 deploy attempt had been refused by step 1 (verified: that attempt's step 1 tripped on `checks.x86_64-linux.doc-counts`, "README nixosModules asserts 164, eval truth is 165", and its step 2 passed). It ended 01:11:23 with `all checks passed!`; RSS rose 1.0 → 7.5 → 11.0 → 14.4 → 18.1 → 22.8 GB between 00:44 and 00:54 and peaked at 24.35 GB at 01:08:55. Evidence: census ring and crush.db rows named in the scope line.
2. **The cost is the command, not Nix.** Of 50 `nix` processes in the ring, 43 peaked at or below 4.26 GiB. The walk keeps everything it evaluated until exit (nix 2.35.6 evaluates on a Boehm-GC heap), so RSS is a running total.
3. **Evidence that the deploy step earned nothing.** 509 deploy attempts in 30 days: the walk ran 179 times and never completed without an error (126 warn-only, 53 fail, 0 clean pass; 13 further attempts reused a cached verdict). Of the 53 fails, 29 were blocked by step 1 alone: the evo-x2 eval passed and a check derivation failed to evaluate (`doc-counts` 16 of the 36 check-derivation fails, `nix-email-contract` 5, `root-prune-guard` 3, `features-drift` 3). Those 29 attempts sum to 27,109 s. The other 24 would have been stopped by step 2.
4. **Re-measure recorded.** `docs/agents/nix-flakes.md`, master `8f9fbdf3f`: 22.7 to 22.9 GiB per walk, 15 min and 28 min measured, the staircase, the two-rules note, the UTC stamp note.
5. **One tool trap recorded.** `AGENTS.md`, master `050cbd56a`: crush.db `messages.created_at` holds Unix seconds although its schema comment says milliseconds.
6. **Step 1 removed from the battery** (`0165cd03c`). The block (82 lines: the walk, its 12 h stamp, the benign-class filter, the verdict ladder) is replaced by a header line, a dated why-comment and one output line. Step numbers 1b, 1c, 2 and up are unchanged. Step 2, the evo-x2 toplevel eval, remains the gate. Net diff against the last hand-made state (`ba563c3f8`): 82 lines removed, 8 added, plus the stale "SECOND most expensive / as check #1" comment of step 2 reworded.
7. **Battery test updated** (`8cb60cd70`). Section B now pins the toplevel-eval stamp alone and carries a new tripwire: no non-comment `flake check` call in the battery script. 107 ok, 0 FAIL. Negative leg: with the walk re-added, that assertion and only that assertion fails.

## b) PARTIALLY DONE

1. **Battery removal, build proof missing.** Code and test are in master. The wrapper derivation (a `writeShellApplication`, so shellcheck with the optional checks) is unbuilt: my build attempt failed on my own command (D2) and the box is storming. Blocker: pressure. Effort S (one `nix build` in a calm window).
2. **Docs for the removal: none updated, so the docs contradict the code right now.** Still to change: `docs/agents/nix-flakes.md:154` ("Full `nix flake check` remains mandatory as the pre-deploy/CI gate"), `docs/agents/nix-flakes.md:146` rule (1) of my own paragraph, `docs/services/dnsblockd.md:151` (describes step 1 as blocking), `docs/CONTRIBUTING.md:341`, and an AGENTS.md pointer. Effort S.
3. **Superseded TODO row unticked.** `TODO_LIST.md:4101` and `docs/todo/pipeline.md:1258` ("pre-deploy check 1 (flake check): warn only when a benign error line is present") ask for a fix to a branch that no longer exists. Both still open. Effort S.
4. **Nightly walk: design complete, zero files written** (section 4). Effort L.
5. **Section (f) is not harvested.** Deliberately: the owner ordered report-then-wait. The rows are listed in (f) ready to mint.

## c) NOT STARTED

- `scripts/flake-walk.sh` (calm gate, tree-hash stamp, verdicts, metric).
- `scripts/test-flake-walk.sh` and its wiring as the flake check `flake-walk-selftest` in `flake/parts/checks/selftests.nix`.
- `modules/nixos/services/flake-walk.nix` and `services.flake-walk.enable = true` in `platforms/nixos/system/configuration.nix` (next to `vm-top-metrics`, line 2073).
- Count re-stamps the new module requires: `README.md:82` (`nix eval .#nixosModules` 165 → 166) and `FEATURES.md:29` (165 → 166 modules, 174 → 175 files), or the `doc-counts` check goes red.
- FEATURES.md "Scheduled Tasks" row; runbook `docs/services/flake-walk.md`; SigNoz rule in `_signoz-alerts.nix`; `docs/status/README.md` addendum for this report; CHANGELOG entry (house convention for entries not checked).
- evo-x2 toplevel eval proving the host assembles with the new unit; one real walk under the real serviceConfig in a transient unit.

## d) TOTALLY FUCKED UP

**D1. I wrote a broken deploy-gate script into the shared tree, and the daemon committed it.** Severity: high, realized without damage.

- What happened: at about 15:39 my first range edit of `scripts/pre-deploy-check.sh` used `NR` instead of `FNR` for the second file of a two-file awk. It deleted original lines 119 to 128 instead of 129 to 211: the `else` and `pass "running nixpkgs == pinned nixpkgs"` of step 0, and the battery's outer `if [ "$SECTION10_ONLY" != true ] … ; then`. The old step 1 block stayed, now nested inside the nixpkgs-mismatch branch of step 0.
- Effect if a deploy had used it: steps 1b to the end would have run in every `--section-N-only` mode too, and the whole-flake walk would have run only when running nixpkgs differed from the pinned one.
- Exposure: working tree about 15:39 to 15:43; HEAD from 15:41:27 (`1fa8955b7`) to 16:14:23 (`0165cd03c`), 33 minutes.
- What consumed it: nothing found. No deploy attempt started before 15:46:04. That attempt built the wrapper at 15:46:24 from the restored tree, and its log lines 53 to 54 show the original step 1 (the old warn line, no "covered by step 2" line). No pre-deploy-check build log exists between 15:30 and 15:46:24. Another session's 15:50 report recorded the file as a foreign uncommitted modification and left it alone.
- Root cause: I edited in place a tracked file that every session's next deploy builds, with a one-line transformation I had not run on a copy first. I had noted that hazard myself two hours earlier and still did it. `bash -n` passed, so only a diff read could catch it, and I read the diff only after the write.
- Fix: restored the pre-edit blob `aa81d5f14` into the working tree at 15:43, rebuilt the edit in scratch, reviewed that diff, wrote it once (15:48). `1fa8955b7` stays in history; no rewrite.
- Still open: the wrapper build proof (b1).

**D2. The wrapper build was attempted in the storm band and then failed on my command anyway.**

- At 16:24 I launched `nix eval` plus `nix build` for the wrapper. The pressure reading came back in the same tool batch as the launch (io PSI some avg10 52.84 %, last guard trip 4 minutes earlier, MemAvailable 19.5 GiB, load 95.59), so nothing gated it. The repo's own admission gate refuses `build` in that band; it is wired into devshells only, and my shell is not one.
- The eval ran (8 s). The build never executed: `nix eval --raw … 2>&1` captured the pin-audit trace and the notice lines together with the store path, so `nix build` received a multi-line garbage installable and exited 1. `nix-store -q --deriver` on the real path `/nix/store/lvx95x64d5h8qbwxqzizlw7nf2ak5vlx-pre-deploy-check` answers "is not valid".
- Correct form for the calm window: `prog=$(nix eval --raw .#apps.x86_64-linux.pre-deploy-check.program 2>/dev/null | tail -n 1); nix build --no-link "$prog"`.

**D3. The tree is in a transitional state with a real coverage gap.**

- Since `0165cd03c` no deploy runs the whole-flake walk, the nightly walk does not exist, the pre-commit hook runs it only for hand-made commits with eval-relevant paths, and CI is red (per AGENTS.md, not probed). Until the nightly walk ships, a break in a non-deployed output (another host, a check derivation) surfaces on this host only when someone runs the walk by hand.
- The docs still state the opposite of the code (b2).
- The step 1 error classifier, five patches of operational knowledge (2026-08-08, 09-02, 09-05, 09-15, 10-17), was deleted with the block. It survives in git history (`ba563c3f8:scripts/pre-deploy-check.sh`, lines 155 to 199) and is meant to be re-homed in `flake-walk.sh`.

**D4. My first answer to the owner had every clock time one hour early.** The census ring stamps are UTC and I printed them as local. Corrected in the second answer of the session (all times in this report are CET).

**D5. Observed, not caused here: every deploy attempt today failed.** Eight attempts between 00:03 and 16:21, none switched: 00:03:58 exit 12 (guard-trip recency gate), 00:05:55 exit 1 (step 1), 00:46:05 exit 1 after 2400 s (`nh os switch` failed), 03:40:11 exit 1 after 2728 s (step 1 on `kaby-iso` and step 2), 04:07:37 exit 13 after 31 s, 05:06:37 aborted on pre-deploy failures (step 2 only), 06:18:11 exit 1 (step 1 and step 2, both on the evo-x2 config), 15:46:04 exit 1 after 2151 s (failing step not inspected). Only the 00:05:55 attempt was refused by step 1 alone; today's deploys are blocked by the evo-x2 evaluation and by switch failures, which this change does not touch.

**D6. The pre-commit hook still runs the same walk** (17 to 24 GiB, eval-relevant hand-made commits). Unchanged by this session. It is now the only automatic whole-flake gate on the box.

## e) WHAT WE SHOULD IMPROVE (with the self-review)

**Self-review, question by question.**

1. **What did I forget?**
   - Scratch-first discipline for a live gate script (D1).
   - That the pressure reading must come before the launch, not beside it (D2).
   - That `nix eval --raw` prints trace lines on stdout when stderr is merged.
   - To update the docs and the TODO row in the same change as the code. The tree now carries a doc that lies.
   - That a new module changes the counts the `doc-counts` check pins (found while researching, before writing the module).
   - That a typed `rm -f` is blocked by the session's deletion guard; it cost one blocked tool call and nothing else.
2. **What is stupid that we do anyway?**
   - A deploy gate that never passed cleanly in 30 days and needed five patches to stop blocking deploys wrongly.
   - `--no-build` without `--keep-going`: one benign "path is not valid" error ends the walk, so 126 of 179 runs covered less than the whole flake.
   - `doc-counts` (a README/FEATURES count contract) refused 16 deploy attempts in 30 days.
   - Agents chase a deploy gate by re-running the whole 17 to 24 GiB walk to "find the next failure", which is how the 25 GB process started.
3. **What could I have done better?** Build the edit on a copy and read its diff before the first in-tree write. Ask before editing a file that goes live for other sessions' deploys, or do it in a detached worktree. Finish code, test, docs and TODO in one change instead of leaving a gap. Run the wrapper build before reporting the removal as done.
4. **What can I still improve?** Ship the nightly walk with real verdicts (section 4), restore doc truth, get the build proof, and later split the walk into per-group processes so one process never needs 20 GiB.
5. **Did I lie?** No intentional lie. Four statements were wrong or imprecise and are corrected here: (i) the first answer's clock times (D4); (ii) my second answer said `nix flake check` forces the tests and the checks and omitted that it also checks every `nixosConfigurations` and `darwinConfigurations` host (the deploy logs show it); (iii) my last chat answer said both doc edits were swept into `0f40d677b` and `050cbd56a`: verified now, the nix-flakes paragraph is in `8f9fbdf3f` and the AGENTS clause in `050cbd56a`; (iv) I reported the removal as heading for a wrapper build without having a working build command.
6. **How can we be less stupid?** One owner per concern: the battery gates the deploy target, the nightly walk guards whole-flake health, neither blocks the other. A real verdict vocabulary (pass, partial, fail, inconclusive, skipped) instead of a WARN that fired on 126 of 179 runs. A freshness metric so a job that never runs is visible.
7. **Ghost systems?** The capability "whole-flake walk on the host" currently has no automatic owner for daemon-swept commits (D3). `scripts/validate.sh` evaluates the toplevel instead of the walk; whether anything calls it was not verified. The step 1 classifier is orphaned in git history until it moves into `flake-walk.sh`. The system-health top-12 process census answered this session's first question in one grep and has no agent-doc home beyond a freeze-table row.
8. **Scope creep?** Yes. The nightly walk was approved as "unit, script, runbook". My design adds a SigNoz rule, a textfile metric with five series, a five-way verdict scheme and a fixture selftest. The owner may trim any of them.
9. **Did we remove something useful?** Step 1's only unique contribution was detecting breakage outside the evo-x2 toplevel at deploy time (36 check-derivation refusals and 1 other-host refusal in 30 days). That detection is meant to return with the nightly walk, within 24 h instead of at the deploy. Its 24 real refusals are all covered by step 2.
10. **Split brains?** One exists now: docs against code (D3). A second is designed away: the calm-band thresholds (PSI 20 %, 30-minute trip window) live in `scripts/nix-admission-gate.sh`; the walk will call that gate as a probe (`REAL_NIX=$(type -P true)`) instead of copying its numbers.
11. **Tests?** Done: the battery tripwire with a negative leg. Missing: the wrapper build, the walk's fixture selftest with mutation legs, the flake-check wiring, the evo-x2 eval, one real walk under the real sandbox, and a full battery run that prints the new step 1 line (only a deploy runs the full battery).
12. **Inherited claims re-verified?** Two. The documented profile ("about 20 GB, 6 to 7 min") is now 22.7 to 22.9 GiB and 15 to 28 min. The documented composition of the walk was confirmed for the host configs, darwin, `lib`, `overlays` and `checks` from the deploy logs; its "every auto-discovered `nixosModules.<name>` standalone" clause was neither confirmed nor refuted.

**Architectural review.** The mistake was structural, not a tuning problem: one monolithic command inside the deploy path stood for two different questions ("is evo-x2 deployable" and "is the whole flake healthy"). The split fixes it. Two structural facts remain and are worth a row each: the walk cannot be sharded by a flag on nix 2.35.6, and the flake's eval-time guard army is O(repo) by design, so every output evaluation pays a full-repo scan.

## f) Things to get done next (33; not harvested into TODO_LIST.md, by the owner's report-then-wait order)

| #  | Task                                                                                                                                                                            | Impact   | Effort | Category      |
| -- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | -------- | ------ | ------------- |
| 1  | Make the docs true again for the removal: `docs/agents/nix-flakes.md:154` and `:146`, `docs/services/dnsblockd.md:151`, `docs/CONTRIBUTING.md:341`, one AGENTS.md pointer       | Critical | S      | Documentation |
| 2  | Build the pre-deploy-check wrapper in a calm window with the corrected command (D2) and record the store path                                                                   | Critical | S      | Quality       |
| 3  | Write `scripts/flake-walk.sh` per section 4 (calm gate via the admission gate, MemAvailable floor, tree-hash stamp, `--keep-going --all-systems`, verdicts, metric)             | Critical | M      | Feature       |
| 4  | Write `scripts/test-flake-walk.sh`: pass, partial, fail, inconclusive, killed, skip (pressure, memory floor, lock busy), cached skip, plus a classifier mutation leg            | Critical | M      | Quality       |
| 5  | Wire `flake-walk-selftest` in `flake/parts/checks/selftests.nix` (copy of the nix-admission-gate-selftest pattern) and build it                                                 | High     | S      | Quality       |
| 6  | Write `modules/nixos/services/flake-walk.nix` and enable it on evo-x2 in `platforms/nixos/system/configuration.nix`                                                             | Critical | M      | Feature       |
| 7  | Re-stamp `README.md:82` and `FEATURES.md:29` for the new module (166 modules, 175 files) in the same change as item 6                                                           | Critical | S      | Documentation |
| 8  | Add the SigNoz rule (fail verdict persists, or no finished walk in 48 h) to `_signoz-alerts.nix`; edit and `nix-instantiate --parse` in the same tool batch                     | High     | S      | Feature       |
| 9  | Write the runbook `docs/services/flake-walk.md` (verdicts, exit codes, how to run by hand, the trap that a deploy and a walk can overlap)                                       | High     | S      | Documentation |
| 10 | evo-x2 toplevel eval (`drvPath`) to prove the host assembles with the new unit and passes the eval-time audits                                                                  | Critical | S      | Quality       |
| 11 | One real walk under the real serviceConfig in a transient unit, only when the box is calm                                                                                       | Critical | M      | Quality       |
| 12 | Add the FEATURES.md "Scheduled Tasks" row for the nightly walk                                                                                                                  | Medium   | S      | Documentation |
| 13 | Tick `TODO_LIST.md:4101` and `docs/todo/pipeline.md:1258` as done by removal, both surfaces in one batch                                                                        | Medium   | S      | Cleanup       |
| 14 | Harvest this section into `TODO_LIST.md` and the domain libraries (at most 3 new queue rows per session)                                                                        | High     | M      | Documentation |
| 15 | AGENTS.md lesson: a tracked gate script such as `pre-deploy-check.sh` is live for every session's next deploy; build the new content in scratch, read its diff, then write once | High     | S      | Documentation |
| 16 | AGENTS.md lesson: `nix eval --raw` prints the pin-audit trace on stdout; take the last line                                                                                     | Medium   | S      | Documentation |
| 17 | Monitoring docs: document the system-health top-12 process census (`system_process_mem_bytes`, ring stamps are UTC) as the first probe for "why is pid X using RAM"             | High     | S      | Documentation |
| 18 | Decide the hook's own whole-flake leg (question 2); if it stays, let it reuse a fresh nightly pass for an identical tree                                                        | High     | M      | Decision      |
| 19 | Measure the night-time MemAvailable distribution and set the walk's floor from data instead of the 30 GiB default                                                               | Medium   | S      | Quality       |
| 20 | Make the CI private-input auth work so CI can own the whole-flake gate (owner step)                                                                                             | High     | M      | Decision      |
| 21 | Split the walk into per-group processes (hosts, checks, tests) so the peak is one group's footprint                                                                             | Medium   | L      | Feature       |
| 22 | Re-verify or correct the "every auto-discovered `nixosModules.<name>` standalone" clause at `docs/agents/nix-flakes.md:144`                                                     | Low      | S      | Documentation |
| 23 | Re-derive or drop the README prose count "76 alert rules"                                                                                                                       | Low      | S      | Documentation |
| 24 | Decide on a size or retention policy for `.crush/crush.db` (14.7 GB at 02:28, file and directory mode 0777)                                                                     | Medium   | S      | Decision      |
| 25 | Clean stale rows from the FEATURES.md "Scheduled Tasks" table (for example "Docker prune"; Docker was removed 2026-10-08)                                                       | Low      | S      | Cleanup       |
| 26 | Check whether `scripts/validate.sh` is called anywhere; wire it or document it as manual                                                                                        | Low      | S      | Cleanup       |
| 27 | Add this report to `docs/status/README.md` as a live pool addendum                                                                                                              | Low      | S      | Documentation |
| 28 | Add the CHANGELOG entry for "the pre-deploy battery no longer runs the whole-flake walk" (check the house convention first)                                                     | Medium   | S      | Documentation |
| 29 | Run the TODO gate (`scripts/check-todo-system.sh`) after items 13 and 14 and read its WARN counts                                                                               | Medium   | S      | Quality       |
| 30 | After the first deployed night: read `journalctl -u flake-walk` and the `.prom` file, and confirm the timer is `waiting`                                                        | High     | S      | Quality       |
| 31 | Trash the scratch files in `~/.cache/flake-walk/` and `~/.cache/predeploy-flakecheck-class.txt` once items 2 to 4 are done                                                      | Low      | S      | Cleanup       |
| 32 | After the nightly walk has run a week: re-read its verdict distribution and drop the `doc-counts` and `features-drift` refusals from the hook if the walk covers them           | Low      | M      | Decision      |
| 33 | Add a negative-test leg for the module (the timer must not be in `multi-user.target`'s want set; a oneshot there restarts on every switch)                                      | Medium   | S      | Quality       |

Items 21 and 32 are ROADMAP fuel; the rest are queue-shaped.

## g) Questions I can not answer myself

1. **May the nightly walk unit fetch?** It runs as `lars` without an ssh agent. If a locked input is missing from the store (the 2026-11-22 deploy logs show `git@github.com: Permission denied (publickey)` for a private input), the walk can only end "inconclusive" every night. Options: (a) offline only, as designed; (b) let it read the `access-tokens` line of lars's nix config, which it already can as that user; (c) give it an ssh key. (c) widens a secret's exposure, so it is your call. I did not read the nix config to see whether a token line exists.
2. **The hook's own walk.** The pre-commit hook still runs the same 17 to 24 GiB walk on hand-made commits with eval-relevant paths, and it is now the only automatic whole-flake gate here. Keep it as is, or slim it to parse plus the changed hosts' evals and make the nightly walk the sole whole-flake gate?
3. **Memory floor versus inference.** My default needs 30 GiB available before a walk starts. If idle llama models keep the box below that at night, the walk skips and a staleness alert fires. Should the walk ever be allowed to stop or evict idle llama units to make room, or always yield?

## 4. Design brief for the nightly walk (resume from here)

- **Script** `scripts/flake-walk.sh`, `writeShellApplication` with nix, git, coreutils, gawk, gnugrep, findutils, util-linux. Seams by env for the fixture test: repo, state dir, `.prom` path, gate path, meminfo source, MemAvailable floor.
- **Calm gate, in order:** pressure sources readable (else skip, fail closed); MemAvailable at or above the floor (else skip); `REAL_NIX=$(type -P true) "$gate" flake check` (the real `nix-admission-gate.sh`, seams shared with its own selftest) and skip on a refusal, with the gate's reason in the journal. `ADMISSION_GATE_FORCE` is unset first.
- **Once per tree hash:** key = sha256 of `git rev-parse HEAD` plus `git diff HEAD` (the recipe the battery used); a stored verdict for the key means skip. Pass, partial and fail are stamped; inconclusive is not.
- **Command:** `nix flake check --no-build --keep-going --all-systems --no-write-lock-file`.
- **Verdicts:** rc 0 → pass. Real error blocks → fail (exit 1). Only benign blocks (`is not valid`, narinfo) → partial (exit 0). Only fetch or lock errors (`Permission denied (publickey)`, `Could not read from remote repository`, `Could not resolve`, `--no-write-lock-file`) or a kill with no error text → inconclusive (exit 1, not stamped). An error block runs from one `error:` line to the next or to the next `warning:`, `trace:`, `checking` or `derivation evaluated` line.
- **Metric** `flake-walk.prom`: `flake_walk_last_attempt_unix`, `flake_walk_last_finish_unix`, `flake_walk_last_pass_unix`, `flake_walk_last_fail_unix`, `flake_walk_last_verdict{verdict="…"}` and the three error counts. Written by `mktemp` in the textfile dir plus rename, with an exit trap.
- **Unit:** oneshot, `User` = primary user, `WorkingDirectory` = the repo, `TimeoutStartSec` 90 min (overrides the 5 min default of `serviceOneshotDefaults`), `harden` with `MemoryMax` 40G and `ProtectHome = "read-only"`, `ReadWritePaths` for the nix cache, `StateDirectory`, `onFailure` (desktop toast), the timer in `timers.target` only, `Persistent = true`.
- **Constraints found while researching:** `doc-counts` pins the module count (items 7); `textfile-tmp`, `doc-links`, `serviceconfig-merge` and `shell-nullglob` rules in `pkgs/systemnix-lint/README.md`; `_signoz-alerts.nix` is evaluated by every eval, so a parse error there stops every session; a new `.nix` file and its reference must land in one batch; the step 1 classifier logic to re-home is at `ba563c3f8:scripts/pre-deploy-check.sh:155-199`.
