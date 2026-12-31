# Status of the deploy-log triage session at 2026-12-23 07:25: both changes are live, the offsite Borg seed is running for the first time in eleven nights, a wrong claim of this session is corrected, and what was forgotten, done badly and left open

**Written:** 2026-12-23 07:25 CET. **Session:** the follow-ups of the triage of the `DEPLOY_FORCE_PRESSURE=2 nix run .#deploy` of 2026-12-19 23:35 to 23:49, from 2026-12-21 about 04:00 to 2026-12-23 07:25, cut eight times for length. **Describes `d947f1fc1`** (`git rev-parse --short HEAD` at 07:23). Earlier reports of the same session: 2026-12-21 04:01, 2026-12-21 06:34, 2026-12-22 21:55 (with its addendum and correction).

| Section                   | Count |
| ------------------------- | ----- |
| a) fully done             | 12    |
| b) partially done         | 4     |
| c) not started            | 5     |
| d) totally fucked up      | 12    |
| e) what we should improve | 10    |
| f) next                   | 32    |
| g) questions              | 3     |

## Scope line

**Verified for this report** (command and result, read on 2026-12-23 between 01:05 and 07:24 unless dated):

- `git rev-parse --short HEAD`: `d947f1fc1`. `git log -3`: `d947f1fc1` fix(ops) 07:17, `3719950f2`, `ff76ada43` (daemon sweeps 07:14). `git status --short`: empty; `.tq/`: empty; `git worktree list | grep -c wanted-timers`: 0.
- Commits of this session on master: `2c36c810c` (closeout: ticks, report, README stamp, 22:12), `67ff4ab28` (addendum: both changes live, 01:19), `d947f1fc1` (the warning's wording, 07:17); the code itself is in `10d87007c` (20:41, a sweep of the auto-commit daemon made without the hook).
- Generation: `/run/current-system` equals `/nix/var/nix/profiles/system-1082-link` (written 01:29:50); `system` points at `system-1082-link`; the deploy `2026-12-23_01-03-49.log` ends `deploy exited code=0 … after 2100s`. No deploy holder at 07:24.
- §31 in two batteries: `/var/log/systemnix-deploys/2026-12-22_21-56-43.log` line 1027 and `/var/log/systemnix-deploys/2026-12-23_01-03-49.log` line 943, both `PASS wanted timers - 187 timer(s) the generation wants are active (1 inactive by design)`. By hand at 07:24 with the corrected wording: `bash scripts/post-deploy-check.sh --section-31-only`, `PASS: 1 FAIL: 0 SKIP: 0 WARN: 0`.
- The Borg job: `systemctl show -p ActiveState,SubState,ExecMainStartTimestamp borgbackup-job-hetzner.service`: `activating`, `start`, 06:30:00; at 07:23, 54 minutes in: one `borg create --compression auto,zstd,9` and two `borg serve` (`pgrep -af` through `scripts/redact-argv.sh`), `MemoryCurrent` 615 MB, one journal line since 06:29 (`Starting BorgBackup job hetzner...`). `systemctl show -p Environment` carried `BORG_HOST_ID=evo-x2` at 01:06.
- The wording correction: `cmp` of `television-hook.service` and `television-hook.timer` between `system-1079-link` and `system-1080-link`: same text; `journalctl -u television-hook.timer` 17:37:30 to 17:38:20 on 2026-12-22: one line, `Started` at 17:38:05; `journalctl _COMM=sudo` in that window: no line naming a timer; `journalctl -u television-hook.service` 17:37 to 18:05: three starts (17:38:06, 17:48:06, 17:58:06), six `cannot read the key` lines; 44 runs with that error between 00:00 and 07:22 of that day.
- Proofs of the corrected and the earlier text, in clean worktrees: `bash scripts/test-post-deploy-wanted-timers.sh` rc 0 (07:17), `shellcheck --severity=warning` rc 0, `nix build --no-link` rc 0 for `post-deploy-wanted-timers-selftest` and `post-deploy-journal-reads-selftest` (07:17); on 2026-12-22 in a worktree of `50140facb`: the same two plus `doc-counts`, `offsite-borg-positive-render`, `borg-restore-drill-fixture` rc 0, `nix flake check --no-build --all-systems` rc 0 (`all checks passed!`, 550 derivations, 21:19 to 21:43), `gitleaks git` on `10d87007c` rc 0, `nix-import-lint` tree check rc 1 (3 `NIL005`, section d).
- `doc-counts` on `c1e3e1514`: rc 0 at 01:06. Not re-run on `d947f1fc1`.

**NOT verified here:**

- That the Borg run finishes, what it archives and how long it takes: it was in its 54th minute when this was written.
- Why the switch started the stopped timer: the mechanism is not established (unit text, wants entries, `timers.target` text and the deploy log were compared and explain nothing).
- What interrupted the Borg run of 2026-12-12 06:31:24: the journal of that hour is gone.
- Whether any monitor went red during the ten nights without an offsite archive: the Gatus history of the offsite Borg checks was not read.
- The three vHost readings (`inboxclean` 404, `cvagent` 500, `inbox` no answer): last read 2026-12-22 18:27, not re-read.
- The Hydra evaluation: last read 2026-12-21.
- The batteries of the two deploys that ended with exit code 3 (2026-12-22 17:24 and 21:56): which units were the new failures was not read.
- The state of every queue and library row named in section f: only the rows this session wrote or ticked were read; the others are marked "not re-read".

## What did you forget? What could you have done better? What can you still improve?

**Forgotten**

- The pre-flight list of the guide names `doc-counts`; my pre-flight of 2026-12-22 skipped it, so the hook refused the commit and the daemon swept the change without the hook.
- The hook's `nix-import-lint` leg needs the binary on PATH in a transient unit. I learned it at 20:34, wrote it into the guide at 01:19, and was refused for the same reason at 07:13.
- `doc-counts` reads the stamp after the embedded command; I first changed the number in the prose, which the check does not read.
- Before building a fix for the hook watch I did not look for the session that owned it: forty minutes on a duplicate.
- The session's own commit scripts assumed a clean shared tree; two starts aborted (20:16, 20:19) before I switched to a worktree with a compare-and-swap.
- I printed a 10 KB README line into the session instead of reading it from a file, and used `nix eval --raw` on an integer (one wasted run).

**Done badly**

- I replaced an untested sentence ("a switch restarts only a timer whose text changed") by another ("nothing starts it again but a boot, a switch that changes its unit, or a person") without comparing the unit files first. The evidence contradicts the second too; corrected in `d947f1fc1`.
- The guide said "its two runs failed" where three runs failed; corrected in the same commit.
- I read `systemctl show -p LoadCredential` printing `[unprintable]` as "set" and wrote that a fix was deployed.
- A probe I believed read-only saved borg's lock roster again (same content).
- A LAN probe went to a guessed address (192.168.1.2) and read as silence.
- I started a second proof unit before stopping the first.

**Can still improve** (section e has the concrete fixes): the proofs of my own claims before they go into the guide, the pre-flight as a script, a repo helper for commits in the shared tree, and a hand-off note after each step so that a cut costs minutes, not an hour.

## 1. Live state at 07:25

| What                        | State                                                                                                                                                                                                                                    |
| --------------------------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Generation                  | 1082, switched by the deploy of 01:03:49 (exit 0 at 01:38:49, profile written 01:29:50); it carries §31 with the wording of 2026-12-22 and `BORG_HOST_ID`; the corrected warning of `d947f1fc1` reaches the battery with the next deploy |
| Offsite Borg                | The timer's run of 06:30:00 is in progress: past the lock where every run from 2026-12-13 to 12-22 died at 06:30:05, creating an archive against the StorageBox                                                                          |
| Timers the generation wants | 187 active, 1 inactive by design (`boot-metrics-emit.timer`, stopped by its own service)                                                                                                                                                 |
| Television hook watch       | Active and passing under the reshaped unit (generation 1081 and later): the last runs end `television-apply: 192.168.1.10 carries what the tree carries (check)`; the television session's work                                          |
| Hydra                       | `flakes:systemnix-evaluates` red on a `github:` tarball of a private repository (last read 2026-12-21)                                                                                                                                   |
| Tree                        | Clean; no lease; no worktree of this session                                                                                                                                                                                             |

## a) FULLY DONE

1. **Runbook sections for the three repairs of 2026-12-20** (the follow-ups 183, 824 and 825 of the report of 2026-12-21; 824 and 825 closed in the queue and their libraries): `docs/services/bank-sync.md`, `docs/services/hydra.md`, `docs/agents/storage.md`. Daemon commits of 2026-12-21; read live then.
2. **The Hydra cause corrected:** a private repository fetched as a tarball without a token, not a vanished revision (`docs/services/hydra.md`, both tick notes).
3. **§31 of the post-deploy battery** (`scripts/lib/wanted-timers-probe.sh`, `--section-31-only`, fixture test `scripts/test-post-deploy-wanted-timers.sh`, flake check `post-deploy-wanted-timers-selftest`): in `10d87007c`, live in two batteries with a PASS line (Scope line).
4. **§31's warning says what was observed** since `d947f1fc1`: a boot starts a stopped timer again, and so can a switch; fixture test, shellcheck and both selftest checks rc 0.
5. **The offsite Borg failure root-caused:** a lock left by the run interrupted on 2026-12-12 06:31:24, never taken over because under the unit's PATH borg's default host id is random per process (read in borg 1.4.5, measured with three calls).
6. **The stale lock cleared** at 17:57 on 2026-12-22 (`lock.exclusive`, `lock.roster` moved to `/mnt/hot/borg/stale-locks/2026-12-22-run-of-12-12/`) and proven free with borg's own class (`LockTimeout` before, `acquired and released` after).
7. **`BORG_HOST_ID` in the job and in the restore drill**, pinned by an assertion of the module and by `offsite-borg-positive-render` (which fails without it): in `10d87007c`, live in the unit (`BORG_HOST_ID=evo-x2`).
8. **Runbook `docs/services/offsite-borg.md`:** the bullet on a lock of the local cache, with the repair recipe and the state "live since generation 1081".
9. **The offsite Borg queue row and its library row closed** in both surfaces (`2c36c810c`, with the cause and the proof in the tick note).
10. **The README's Gatus stamp** names its check (`Infrastructure / Backup Freshness: journal-documents`, derived against the stamp commit `961f66f5a`); `doc-counts` green on `c1e3e1514`.
11. **Three reports with their index rows:** 2026-12-21 04:01, 06:34, 2026-12-22 21:55 (with addendum and correction).
12. **The legs the daemon's sweep skipped, run by hand** on the committed copies (Scope line), and every worktree, lease and transient unit of this session removed.

## b) PARTIALLY DONE

1. **The offsite Borg seed.** Works: the run of 06:30:00 is creating an archive 54 minutes in (first time past the lock in eleven nights). Open: its end, the archive's name, size and duration. Blocker: time. Effort: S (read the journal and the archive list after it ends; record in runbook and changelog).
2. **The proof that borg now takes over its own stale lock.** Read in `locking.py`, not exercised: the runbook says so. Effort: M (a scratch repository, an interrupted run, the next run).
3. **§31 on one host.** Proven on evo-x2 only; the battery is evo-x2's. The warning's corrected wording is not yet in a generation. Effort: S (read its line at the next deploy).
4. **The three vHost findings of the first report** (`inboxclean` 404 on `/`, `cvagent` 500 on `/`, `inbox` no answer in 12 s; read 2026-12-22 18:27). Unchanged then, not worked on since. Effort: M each.

## c) NOT STARTED

1. **Aging the warnings of §31** (a stop by hand older than N days named in the summary or exported as a metric): a decision is needed (question 3).
2. **The offsite Borg alert path:** whether the ten failed nights alarmed anyone. Not read; it decides item e 7.
3. **The two dangling secret references** that make the tree check `nix-import-lint` red: not my modules (question 2 for one of them).
4. **The new failures of the two deploys that exited 3** on 2026-12-22 (17:24, 21:56): not triaged in this session.
5. **A helper for commits in the shared tree** (`scripts/tq-commit.sh`, as the CV repository has one): three private copies of the same sixty lines exist under `~/.cache/wanted-timers/`.

## d) TOTALLY FUCKED UP

1. **Ten nights without an offsite archive** (2026-12-13 to 12-22), each run dead at 06:30:05, and `systemctl show -p Result` reading `success` because every deploy attempt runs `reset-failed`. Severity: the third copy did not exist; nobody was told, as far as this session read. Root cause: the stale lock and the random host id (fixed, live). Open: whether the checks "Offsite Borg Job Service" and "Backup Freshness: offsite-borg" were red in that time.
2. **A wrong sentence of this session sat in the tree for twelve hours** (20:41 to 07:17): "nothing starts it again but a boot, a switch that changes its unit, or a person", in the warning of §31, the changelog and the report. The switch of 17:37:46 started the stopped timer with the unit text unchanged. Fixed in `d947f1fc1`; the mechanism is unknown.
3. **The code reached the tree without the hook** (`10d87007c`): gitleaks, shellcheck, the linters and the walk were skipped by the daemon's `--no-verify`. Mitigation: all re-run by hand on the committed copies (Scope line).
4. **Refused twice for the same missing binary** (20:34, 07:13), the second time after writing the lesson into the guide.
5. **"Deployed" written from an unreadable property** (`[unprintable]`), corrected the same day, nothing built on it.
6. **The television hook watch failed every run for 31 hours** (2026-12-21 10:49 to 2026-12-22 18:04: 44 failed runs on the last day alone), its timer stopped by hand twice, started again by a switch. Fixed by the television session (reshaped unit, live since generation 1081).
7. **The tree check `nix-import-lint` is red on master:** three `NIL005 dangling-reference` in 484 files. `platforms/nixos/broadwell/forgejo-runner.nix` names `platforms/nixos/secrets/forgejo-runner-broadwell.yaml` (committed 2026-12-16 17:16, removed the same evening, `3c402f742`); `platforms/nixos/rpi3/default.nix` lines 363 and 368 name `netbird-rpi3.yaml`, never in the tree. It blocks nobody's commit today (the eval-only walk does not build it).
8. **Hydra's evaluation jobset is red** on a private repository fetched as a tarball: an owner step since 2026-12-21.
9. **Three vHost readings without an owner in this session** (b 4).
10. **Two deploys exited 3 on 2026-12-22** (new failures against the baseline) and five of the day's seven attempts were refused or failed before the switch (06-43 code 1, 11-46 code 12, 17-49 code 1, 18-10 code 12, 21-42 code 12).
11. **This session's cost:** about seven hours lost to eight cuts, an hour to the duplicate fix, an hour to two refused commits and their repair.
12. **The session minted no guard against its own class:** the timer stop by hand had no paper trail until §31, and the failed oneshot had none until a person read the journal.

## e) WHAT WE SHOULD IMPROVE

1. **A causal sentence about systemd goes into the tree only as what was seen, or with the mechanism read.** Impact: one wrong sentence in three files for twelve hours. Fix: state the observation and name the unknown, as `d947f1fc1` does; for this one, read `switch-to-configuration` or test a scratch timer under `systemd-run`.
2. **The pre-flight of a commit as a script, not as a list to remember:** `scripts/commit-preflight.sh` that evaluates `features-drift`, builds `doc-counts`, runs the import linter on the tree, and prints the `PATH=` prefix for the linter. Impact: two refused commits in one session. Effort: S.
3. **The hook locates `nix-import-lint` itself** (or prints the store path to put on PATH). Impact: every commit made from a transient unit. Effort: S.
4. **A helper for commits in the shared tree:** worktree, edit, hook, compare-and-swap onto master, merge of pending lines (`scripts/tq-commit.sh`). Impact: every session with a lease; this one wrote three copies. Effort: M.
5. **The fixture test asserts the whole warning text,** not its head and tail: a wording change is then a deliberate edit of the test. Effort: S.
6. **§31 exports what it sees** (a textfile metric per stopped wanted timer, with the stop command), so Gatus can alert on a stop older than N days while a deliberate containment is acknowledged. Effort: M.
7. **Prove the offsite alert path:** read the Gatus history of the two offsite Borg checks for 2026-12-13 to 12-22; if they stayed green, a failed oneshot whose `Result` a deploy resets is invisible to them, and the freshness check needs the job's own stamp. Effort: S to read, M to fix.
8. **A deploy attempt must not erase failed oneshots before the health checker records them** (the blanket `reset-failed`, known since 2026-11-29). Effort: M; may already be queued (`docs/todo/pipeline.md`, not re-read).
9. **Exercised, not read:** the stale-lock takeover under `BORG_HOST_ID` on a scratch repository (b 2).
10. **A hand-off note after each step** (`~/.cache/<topic>/NEXT.md`: state, next command, open risk), so a cut costs minutes.

## f) Up to 50 things to get done next

Ranked by impact. "Who": agent, owner, or the session that owns the module. "State": in the queue or a library (read), or new.

| #  | Task                                                                                                                                                                                                                                            | Impact   | Effort    | Category      | Who, state                                                  |
| -- | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | -------- | --------- | ------------- | ----------------------------------------------------------- |
| 1  | Read the end of the Borg run of 06:30 (`journalctl -u borgbackup-job-hetzner.service --since 06:29`), the archive list and its size; record name, duration and size in `docs/services/offsite-borg.md` and the changelog                        | Critical | S         | Documentation | agent, new                                                  |
| 2  | Read the Gatus history of "Offsite Borg Job Service" and "Backup Freshness: offsite-borg" for 2026-12-13 to 12-22; if green, fix the freshness check so a failed seed alerts                                                                    | Critical | S, then M | Monitoring    | agent, new                                                  |
| 3  | Establish why the switch of 17:37:46 started a stopped timer whose unit text was unchanged (read `switch-to-configuration`, or a scratch timer under `systemd-run`); replace "mechanism not established" in the report of 21:55 and the runbook | High     | M         | Quality       | agent, new                                                  |
| 4  | At the next deploy, read §31's line for the corrected warning and confirm it still passes (187 active)                                                                                                                                          | High     | S         | Verification  | agent, new                                                  |
| 5  | Hydra evaluator: a read-only GitHub token, or spell the private input `git+` upstream; then read `hydra_jobset_error` (runbook `docs/services/hydra.md`)                                                                                        | High     | S         | Bug           | owner                                                       |
| 6  | Decide `forgejo-runner-broadwell.yaml`: restore the file, or drop the default path in `platforms/nixos/broadwell/forgejo-runner.nix` (line 70) so the tree check is green                                                                       | High     | S         | Bug           | owner, broadwell session; new                               |
| 7  | `netbird-rpi3.yaml`: create it with sops and `git add -f`, or declare the reference intentional until the Pi's NetBird is armed (`platforms/nixos/rpi3/default.nix` 363, 368)                                                                   | Medium   | S         | Bug           | Pi session; new                                             |
| 8  | Build `checks.x86_64-linux.nix-import-lint` again after 6 and 7 and read rc 0                                                                                                                                                                   | Medium   | S         | Quality       | agent, new                                                  |
| 9  | `cvagent.home.lan`: why `/` answers 500 (read 2026-12-22 18:27); fix or document                                                                                                                                                                | High     | M         | Bug           | agent; library state not re-read                            |
| 10 | `inbox.home.lan`: why `/` does not answer within 12 s; fix or document                                                                                                                                                                          | High     | M         | Bug           | agent; library state not re-read                            |
| 11 | `inboxclean.home.lan`: confirm that 404 on `/` is the intended answer of an API host and write it in its runbook, else fix                                                                                                                      | Medium   | S         | Bug           | agent; library state not re-read                            |
| 12 | Delete `/mnt/hot/borg/stale-locks/2026-12-22-run-of-12-12/` once the first archive exists                                                                                                                                                       | Low      | S         | Cleanup       | owner, new                                                  |
| 13 | Exercise the stale-lock takeover under `BORG_HOST_ID` on a scratch repository and replace "read, not exercised" in the runbook                                                                                                                  | Medium   | M         | Quality       | agent, new                                                  |
| 14 | Read the next run of `borg-restore-drill` under `BORG_HOST_ID` and confirm it passes                                                                                                                                                            | Medium   | S         | Verification  | agent, new                                                  |
| 15 | Triage the new failures of the two deploys that exited 3 on 2026-12-22 (logs 17-24-52 and 21-56-43)                                                                                                                                             | High     | M         | Bug           | agent, new                                                  |
| 16 | §31: a textfile metric per stopped wanted timer with the stop command, and a Gatus check on "stopped by hand for more than N days"                                                                                                              | Medium   | M         | Feature       | agent after question 3; new                                 |
| 17 | `scripts/commit-preflight.sh` (e 2)                                                                                                                                                                                                             | Medium   | S         | Quality       | agent, new                                                  |
| 18 | The hook finds `nix-import-lint` itself (e 3)                                                                                                                                                                                                   | Medium   | S         | Quality       | agent, new                                                  |
| 19 | `scripts/tq-commit.sh`: worktree, hook, compare-and-swap, merge of pending lines (e 4)                                                                                                                                                          | Medium   | M         | Quality       | agent, new                                                  |
| 20 | The fixture test of §31 asserts the whole warning text (e 5)                                                                                                                                                                                    | Low      | S         | Quality       | agent, new                                                  |
| 21 | Move deploy.sh's blanket `reset-failed` behind the health checker's sweep, or give failed oneshots a ledger (e 8)                                                                                                                               | High     | M         | Bug           | agent; check `docs/todo/pipeline.md` first                  |
| 22 | Close out the hook watch in the television session's report (deployed, first passing run)                                                                                                                                                       | Low      | S         | Documentation | television session                                          |
| 23 | Append the changelog entry "first complete offsite archive" when item 1 is read                                                                                                                                                                 | Medium   | S         | Documentation | agent, new                                                  |
| 24 | Annotate the report of 21:55 again if item 3 finds the mechanism                                                                                                                                                                                | Low      | S         | Documentation | agent, new                                                  |
| 25 | `docs/DOMAIN_LANGUAGE.md`: the terms "wanted timer" and "stopped by hand" of §31                                                                                                                                                                | Low      | S         | Documentation | agent, new                                                  |
| 26 | A `restamp` helper that runs the README's embedded count commands and rewrites the stamps (the class returns every week)                                                                                                                        | Medium   | M         | Feature       | agent, ROADMAP fuel                                         |
| 27 | Read the 01:03 deploy's battery for anything beyond its exit line                                                                                                                                                                               | Low      | S         | Verification  | agent, new                                                  |
| 28 | From the earlier reports, still open: the power cut of the enclosure and the pool's mount source                                                                                                                                                | Medium   | S         | Decision      | owner                                                       |
| 29 | From the earlier reports, still open: `chmod 644` on the six dnsblockd files                                                                                                                                                                    | Low      | S         | Cleanup       | owner                                                       |
| 30 | The DEPLOY_FORCE_PRESSURE ladder split (five of seven attempts of 2026-12-22 refused or failed)                                                                                                                                                 | Medium   | M         | Pipeline      | owner decision; row in `docs/todo/pipeline.md`, not re-read |
| 31 | Keep the evidence of this session under `~/.cache/wanted-timers/` (`lockprobe-before.txt`, `lockprobe-after.txt`, `derive.log`, `walk.log`) until the first archive is recorded, then trash it                                                  | Low      | S         | Cleanup       | agent, new                                                  |
| 32 | Re-run `doc-counts` and `nix-import-lint` on the current master after the next wave of modules                                                                                                                                                  | Low      | S         | Quality       | agent, new                                                  |

**Harvest:** the session's cap of three new queue rows is spent (three minted on 2026-12-21; rows 824, 825 and the Borg row closed since), so the items marked new are deliberately not harvested into `TODO_LIST.md` now; they are the input for the next harvest or for the owner's pick. The Borg row is closed in both surfaces.

## g) Questions I cannot answer myself

1. **What interrupted the offsite Borg run on 2026-12-12 at 06:31:24?** The journal of that hour is gone and no deploy log, boot record or crash record explains it. I tried the journal, the deploy logs of that hour and the boot evidence. If you stopped it by hand, nothing is missing; if you did not, something on this box can still kill a backup run, and that needs a guard.
2. **Was removing `platforms/nixos/secrets/forgejo-runner-broadwell.yaml` from the tree on 2026-12-16 at 19:51 deliberate?** Both commits that touched it are daemon sweeps with no message. If it was retired on purpose, the module's default path goes (one line); if not, the broadwell runner's token must be minted again, and its next deploy would find the runner unarmed.
3. **Should §31 fail a deploy when a wanted timer has been stopped by hand for more than N days** (my suggestion: 3), or stay a warning forever? A stop can be a deliberate containment (the four scrub timers of 2026-11-29), which is why it warns today; but the hook watch's timer was off for eleven hours on the second day because nobody looked at a warning that did not exist yet.
