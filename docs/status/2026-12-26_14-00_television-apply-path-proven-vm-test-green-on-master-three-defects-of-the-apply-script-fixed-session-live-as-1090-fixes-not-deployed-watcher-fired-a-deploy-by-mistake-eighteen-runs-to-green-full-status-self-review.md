# Television, the apply path proven: the VM test is green on master's own commit and three defects of the apply script are fixed with it; everything of the session is live as generation 1090, the three fixes are not deployed; a watcher of this session fired a deploy by mistake, and the test took eighteen runs to its first green

**Scope line.** This report covers one interactive session from 2026-12-24 16:40 to 2026-12-26 14:19 CET: the failure toast, the battery's tree-distance line, four stale `vendorHash` repairs, a freshness rule for a watch that does not run, the deploys, the Hydra jobset that stays red, and the apply-path test of the television. Its first report is the one of 2026-12-24 16:40 (`docs/status/2026-12-24_16-40_failure-toast-says-why-battery-names-a-stale-tree-hook-watch-watched-for-not-running-three-changes-in-tree-none-live-deploys-stopped-at-gates-stale-hashes-upstream-test-full-status-self-review.md`, sections a to g and two appendices); this one is written after a checkpoint and describes the stretch from 08:05 to 14:19, with the earlier hours only where their state moved. The commit it describes is `eeb045243` (`git rev-parse --short HEAD`, 2026-12-26 14:19:04).

**Verified here, with the artifact named:**

- **The test.** `checks.x86_64-linux.television-hook-vm`, 24 legs, exit 0 three times: 09:16:16 (legs 20 to 22) and 09:33:01 (legs 20 to 24) from a scratch worktree at `a5f3da324` plus the change, and 09:48:02 on master's own commit `8031aa7a9` from a clean worktree (351.08 s of test script, its unit ending at 09:48:02). Logs: `~/.cache/lg-monitor/tv/dashboard-stop/tvh-build.log` and `tvh-master.log`; the units were `tvh-build6`, `tvh-build8` and `tvh-master1` (their journals).
- **One leg with teeth.** With the message of the failed session taken out of the script (unit `tvh-fast-16`, ended 09:26:13 with exit 1), leg 24 went red on exactly that assertion, and the script's words in that run held no line of its own (grep for `did not run this` in the assertion's text: 0). The script was restored and compared by hash with the saved copy.
- **The compare unit's own check** (`checks.x86_64-linux.television-hook`, the script of the unit against a fake): exit 0 at 09:21 and 09:27 with the changed script (`tvh-scenario.log`, `tvh-scenario2.log`: "all cases OK").
- **Three tree checks a commit meets** (unit `tvh-final`, 09:39, log `final-checks.log`): `features-drift` evaluates; `doc-counts` builds, exit 0; `nix-import-lint` is red on master (exit 1 at 09:48:05, three findings in two files, none of this session).
- **The port.** The two files are on master as `77dee141d`, `de4796a92` and `1d16a2e99` (`git log -- <files>`); `cmp` found the main tree's copies identical to the proven worktree's at 09:27. The tree was clean at 14:03.
- **The host.** `system-1090-link` is the newest generation link, and the profile and `/run/current-system` are the same store path (09:50 and 14:03). No deploy since 07:00:45 (`ls /var/log/systemnix-deploys/`). The compare unit of the running generation names the apply script `gbzxqg40gjn848vc7bn6qlakn5yyz04w-television-apply`: it names no failed session (0 places) and strips the label of a fingerprint in one spelling (4 places), where master's script does both otherwise (sha256 `c53f004dfa531c05` against `b83b11ff4daaf40f`, 14:04).
- **The mirror.** `origin/master` is `1349ce8a1`, last updated by a push at 2026-12-25 23:41:15 (`git reflog show origin/master`; 22:41 UTC, the time the Hydra row cites); master was 85 commits ahead at 14:03.
- **The box at 14:03.** I/O pressure `some avg10=8.94 avg60=11.71 avg300=27.62`, load `46.41 71.42 47.83`; the guard tripped last at 13:58:36, so the entry gates of a deploy close until about 14:58.
- **The todo gate at 14:04** (`bash scripts/check-todo-system.sh`): exit 0; open queue rows 3640 against a cap of 3555 (+85), 132 queue/library drifts, 192 reports with an unharvested section f.

**NOT verified here, and why:**

- The state of the Hydra jobset after all this (its API and the host were not read; it stays red by reasoning until master is pushed).
- The changed script against the real set: no run was made; the two live applies of 2026-12-21 and 2026-12-23 stay the proof of the set.
- The toast in Discord (not readable from a session), and the hosts kaby and broadwell (their generations were not read).
- Which component gives an ssh session the PATH of the system: observed with `SetEnv = "PATH=/usr/bin:/bin"` in place (the probe of 09:01 printed the system's PATH); the component that wins was not read.
- The daemon's commits of the documentation of this session were not read hunk by hunk (the two code files were, by `cmp`).
- The formatter's verdict on `TODO_LIST.md`, `docs/todo/pipeline.md`, `docs/todo/services.md` and `docs/agents/monitoring.md`: `dprint check` names rows of other sessions in every line it lists; nothing was repaired.

---

## a) FULLY DONE (in master; what is live says so)

### The apply-path test, legs 20 to 24 of `tests/test-television-hook-vm.nix` (on master since `1d16a2e99`)

The real `pkgs/television/apply.sh` runs over ssh against a stand-in of the set on the node of the test:

- The node's ssh server presents a host key made for the test (`standinHostKey`), and the legs run a second build of the package whose `host-key.sha256` is that key's fingerprint: the script takes its files from a path its package exports, so nothing a caller sets points it elsewhere.
- Every session runs through `ForceCommand` (`env -i PATH=/usr/bin:/bin … busybox sh -c`), over the set's BusyBox tools linked into `/usr/bin`.
- The service client of the set (`luna-send`) is a stand-in that does what the Homebrew Channel does with the call that blocks the updates; the server of the set is the real dropbear, in the foreground; the hosts file is a file.

Read: the compare from a difference names the hook, the certificate and a key given by hand and writes nothing (exit 1); the apply puts the files there, trims that key, starts the hook the way the boot does and reads every fact `ok`; the compare after it is quiet and a second apply changes nothing; a set that is off is named as such and nothing is written; an apply that fails halfway names the step and writes nothing past it, and one whose hook does not run is not read as done.

### Three defects of `pkgs/television/apply.sh`, found by the legs and fixed with them

| Where                      | What was wrong                                                                                                                                               | Since                                          |
| -------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------ | ---------------------------------------------- |
| `fingerprint()`, line 232  | The label of a fingerprint was stripped in one spelling; every openssl from 3.5 on prints `sha256 Fingerprint=` and read two equal certificates as different | the label is stripped whatever its case        |
| `on_television()`, line 85 | A session that failed ended the script on an exit code with no word                                                                                          | the step and the words sent are named          |
| `load_state()`, line 157   | A set that could not be read turned into twenty facts reading as missing                                                                                     | the script says that the set could not be read |

### Everything else the session built is live

- Generation 1088 (another session's deploy, 01:55:21): the fourth pass of the toast and the rule for a watch that does not run. Generation 1090 (07:04): the fifth pass of the toast, a fault that counts nothing is no cause; battery 157 passed and 0 failed; boot entry anchored. Details and the live reads: the appendix of 06:20 to 09:40 in the first report.
- The watcher script of this session (`~/.cache/lg-monitor/tv/dashboard-stop/deploy-patient2.sh`, 07:40): watching is the default and firing needs `FIRE=1`.
- Records written or completed: the changelog entry at the top of `CHANGELOG.md`; `docs/services/lg-tv.md` ("What proves the script" and the trap on the label of a fingerprint); `pkgs/television/README.md`; the row "Television boot hook kept true" of `FEATURES.md`; one bullet before "Multi-agent write discipline" in `AGENTS.md`; the index of `docs/status/README.md`.
- Queue rows: the apply-path row (`TODO_LIST.md` line 834 and its twin in `docs/todo/desktop.md` line 244) ticked on both surfaces with what was read; earlier today the rows on the Hydra jobset (four surfaces) and the media-atlas row upstream.
- Scratch: the worktrees of this session are gone (`git worktree list` names none at 14:29); the progress note `~/.cache/lg-monitor/tv/PROGRESS.md` stands at 09:41.

## b) PARTIALLY DONE

1. **The three fixes of the apply script are in master and not live.** What works: the legs and the mutation (above). Open: the compare unit of generation 1090 runs the old script (read at 14:04). Blocker: a deploy, and the box is in a storm (load 71 over fifteen minutes) with the guard tripped at 13:58. Effort: S, once the gates open (the next deploy by anyone carries it; then read `television-hook.service` for a green run and the store path of its script).
2. **The Hydra jobset `flakes:systemnix-evaluates`.** The cause is found and reproduced on the evaluation's own expression in three seconds: `NAR hash mismatch in input 'github:LarsArtmann/nix-email/eded4bb269e2…'`; the lock on the mirror pins that revision at a hash recorded on 2026-12-24, a cold fetch of the same revision gives another, and master carries the newer one since the lock wave `bfedc261e` (the row in `docs/todo/pipeline.md` line 1388; why one revision hashed differently two days apart is not established). Open: it turns green when master is pushed; 85 commits ahead, the last push on 2026-12-25 at 23:41. Blocker: the owner's push. Effort: none, once pushed; then one read of the jobset.
3. **The stand-in of the set.** It proves the script's sessions (BusyBox tools, the PATH of the set, the pin, the writes, the hook start). It does not stand for the set's own ssh server (OpenSSH with a forced command stands in for dropbear's door), its real service client, or its browsers. Effort: M (a row is queued, section f).
4. **The watch of the hook watch is visible in part** (`TODO_LIST.md` line 835 and its twin): the SigNoz rule for a watch that does not run is live since 1088; run stamps, an alert after three failed runs, one for a set that does not answer, and a Gatus check are still owed. Effort: M.
5. **The tree check `nix-import-lint` is red on master** for two files that are referenced and not in the tree: `platforms/nixos/secrets/netbird-rpi3.yaml` (known since 2026-12-12, the row at `TODO_LIST.md` line 515) and `platforms/nixos/secrets/forgejo-runner-broadwell.yaml` (found by this session at 09:48; the row now names it). Neither is this session's file; the secrets are the owner's hand. Effort: S for the allowance (the row), or the owner's for the files.

## c) NOT STARTED

1. The owner's: the push of master; a fetch type for `nix-email` that survives a lock drift (`[blocked:push]`, `docs/todo/pipeline.md`); a look at the dashboard page on the screen of the set; the fate of the root shell on port 23 (`[decision]`, `docs/todo/desktop.md` line 227); `DEPLOY_FORCE_PRESSURE` is his call.
2. `on_television_with_a_terminal()` (`apply.sh` lines 98 to 103): the session that asks for a pseudo-terminal still ends without a word when it fails, where `on_television()` names it since today. Not started because the legs of today never drove it to a failure. Queued with three more ends of the script (section f, item 9).
3. The stand-in as a module of the tests, with dropbear as its ssh door, and the pairing step (`home-assistant-television-pair`) proven against it. An idea of this session; queued (section f, item 10).
4. A quiet-window deploy script in the tree (`scripts/deploy-when-calm.sh`, item 4 of the first report's section f, deliberately not harvested there). The scratch `deploy-patient2.sh` is its draft; not started because the deploys of the session went through the foreground call.
5. kaby and broadwell: the toast's passes and the rest of the tree reach them with their own deploys (`nix run .#deploy-kaby`, `nix run .#deploy-broadwell`); this session made neither and read neither host. Who may is section g, question 2.

## d) TOTALLY FUCKED UP (this session's own)

1. **A watcher of this session fired deploy 1089 by mistake (06:29).** The script was armed to watch only; its guard read `'${WATCH_ONLY:-0}'` in single quotes, a Nix habit in a shell script, so it never saw the variable and went on to the deploy itself. Severity: low by luck. The deploy was the one planned next (master `9b2d2891f`, battery 155 passed and 0 failed, boot entry anchored); a storm or a bad tree would have made it a real fault. Root cause: a scratch script whose "do not fire" path was never run once. Mitigation: watching is the default since 07:40 and firing needs `FIRE=1`; the guard was proven on a copy.
2. **Eighteen runs to the first green test, and eleven of them were avoidable.** Full runs: a stand-in named after a script is not found by this system's `pidof`; the real server put itself into the background and its unit ended; the package exports the files path, so the pin read was the real one. Twin runs: a path literal named by its text; a key of the store is readable by all and the server refuses it; a directory the first stand-in used to make; a line of a script not executable; two quoting errors (an escaped quote too many, four dots where three belonged); `SHELLOPTS` refused as a prefix of a command line; a pattern that read the wrapper of the script instead of the script. Severity: about fifty minutes of runs and a third of a context. Root cause: guessing where one call through the door would have answered (the probe of 09:01 settled in thirty seconds what four runs had guessed at), and reading the script but not the package around it.
3. **A near miss on the queue.** The apply-path row was about to be ticked with legs 20 to 22 while its text asked for two more: "legs for a set that is off and for an apply that fails halfway". Caught by reading the row before the tick; the two legs were built (23 and 24), and the halfway leg found the silent failure of the script.
4. **A check that could not hold.** A "derivation identity" between the scratch worktree and master was designed before thinking: the test's inputs are paths inside the flake's own source copy, whose name changes with every commit. It cost one more full run, the right one, on master's commit.
5. **Two slips of discipline.** A one-line `sed -i` on the test file (the rule says the edit tool), which made the next edit be refused as modified since read; and one `git worktree list` printed 130 lines into the context.
6. **Claims from a summary.** The first progress note of the stretch carried the watcher's defect from a checkpoint summary; it was read back from the transcript and the script an hour later and holds.

Found and not this session's: the two referenced secret files (b, item 5); the formatter's debt in four shared todo files; more than a hundred worktrees of many sessions under `~/.cache` (the report of 2026-12-25 17:05 is about that disk).

## e) WHAT WE SHOULD IMPROVE

1. **Read the guest before guessing at it.** The first act on a stand-in that fails is one call through its own door that prints what it sees (PATH, the tool found, the exit). Impact: most of the eighteen runs. Fix: in the test's comments and in `AGENTS.md` (done today, one bullet); next time, first.
2. **Build the fast twin at the second failed run.** A copy of the test without its sleeping legs (never ported) turned six and a half minutes into one; it came at run six. Impact: an hour of the session. Fix: a script in the tree that cuts such a twin (`cut-twin.py` under `~/.cache/lg-monitor/tv/dashboard-stop/` is the draft).
3. **Read the package, not only the script.** The wrapper of four lines and its `export` answered what the script's `${TELEVISION_FILES:-…}` suggested. Impact: one run, and a wrong design (the pin by environment). Fix: stand in for a derivation by building a second derivation, never by an environment of the caller.
4. **One door for every session of the script.** `on_television()` names a failed session; `on_television_with_a_terminal()` does not. Impact: a silent exit in the install step. Fix: the same message there, and a leg.
5. **The stand-in of the set as a module.** The door, the BusyBox links, the service client and the server are three pages inside one test file; the pairing step and `television-open` talk to the same set. Fix: `tests/lib/television-standin.nix`, used by three tests.
6. **The test's runtime.** Of the 351 s of the test, 276 s are two legs that wait on the hook's real timers (leg 18: 151 s, leg 19: 125 s; legs 20 to 24 together take 45 s; read from `tvh-master.log`). Fix: a second node for them, or shorter waits with the same assertions.
7. **Scratch loops that can fire a deploy.** A loop with a "do not fire" switch needs that path run once and printed. Fix: bring the loop into the tree (c, item 4) or keep the switch as the default, as the script does now.
8. **Read a row to its end before ticking it.** Its "Do:" list is the contract; the tick of today would have closed two legs that did not exist. Fix: a habit; the gate cannot see it.
9. **A tree check that is red for two weeks binds nothing.** `nix-import-lint` has been red on master since 2026-12-12 (row 515), so every commit since was made against a red check. Fix: the allowance of the row, so that the next real finding (the broadwell file, today) is found on the day it appears.
10. **Report the runs with their logs.** The units and logs of this stretch are named above; the next session can read them instead of re-deriving.

## f) Things to get done next (ranked; thirty, the rest of fifty would be padding)

**Owner's hand (not harvested; rows and decisions exist):**

1. Push master (85 commits at 14:03; the Hydra jobset turns green with it). Impact: Critical. Effort: S. Category: Cleanup.
2. Rule on the fetch type of `nix-email` so the mirror's lock stops drifting from a cold fetch (`[blocked:push]`, `docs/todo/pipeline.md`). Impact: High. Effort: S. Category: Quality.
3. Look at the dashboard page on the screen of the set and say whether it shows. Impact: High. Effort: S. Category: Feature.
4. Rule on the root shell of the set on port 23 (`[decision]`, `docs/todo/desktop.md` line 227). Impact: Medium. Effort: S. Category: Security.
5. Say whether the two referenced secret files are to come or their references to go (section g, question 1). Impact: Medium. Effort: S. Category: Bug.

**Agent, when the gates open:**

6. Deploy evo-x2 from a clean worktree (the three fixes of the apply script and the other sessions' work ride along), then read the store path of the compare unit's script and one green run. Impact: High. Effort: S. Category: Deploy.
7. Read the Hydra jobset after the push and close the rows on four surfaces if it is green. Impact: Medium. Effort: S. Category: Documentation.
8. Close the rest of the hook watch's visibility: run stamps, an alert after three failed runs, one for a set that does not answer, a Gatus check (`TODO_LIST.md` line 835). Impact: High. Effort: M. Category: Monitoring. (Existing row.)

**Television, tests (harvested today as two rows, `TODO_LIST.md` and `docs/todo/desktop.md`):**

9. `on_television_with_a_terminal()` names a failed session, and four ends of the script get a leg: a host key that differs from the pin, an identity the set does not hold, the install of the second browser through the apply, an authority in the bundle the tree does not carry; and, with the same legs, a failed install of the second browser removes its copy from the set (item 26) and an absent stamp file is driven once (item 25). Impact: High. Effort: M. Category: Bug.
10. The stand-in of the set becomes a module of the tests with dropbear as its ssh door, and the pairing step is proven against it. Impact: High. Effort: L. Category: Quality.

**Television, known and not from this session's work (existing rows; listed because the session passed them):**

11. The two hosts kaby and broadwell get their deploys when the owner says who may (section g, question 2). Impact: Medium. Effort: M. Category: Deploy.
12. Legs 18 and 19 of the VM test: a second node or shorter waits, with the same assertions. Impact: Medium. Effort: M. Category: Quality. (Deliberately not harvested: the legs are another author's; named here for the next television session.)

**Repository:**

13. `nix-import-lint`: the allowance for deliberately absent files, both paths registered (`TODO_LIST.md` line 515 and its twin, extended today with the broadwell file). Impact: Medium. Effort: S. Category: Bug. (Existing row.)
14. The quiet-window deploy loop in the tree (`scripts/deploy-when-calm.sh`; the scratch script is the draft). Impact: Medium. Effort: M. Category: Quality. (Deliberately not harvested a second time, as in the first report: the owner's call whether a loop belongs in the tree at all.)
15. A script that cuts a fast twin of a VM test without named legs. Impact: Medium. Effort: S. Category: Quality. (Deliberately not harvested: two users so far; it becomes a row the day a third test needs it.)
16. The formatter's debt: `dprint check` names rows of other sessions in `TODO_LIST.md`, `docs/todo/pipeline.md`, `docs/todo/services.md`, `docs/agents/monitoring.md`, and `FEATURES.md` was unformatted before this session touched it (section g, question 3). Impact: Low. Effort: M. Category: Cleanup. (Deliberately not harvested: a tree-wide format is the owner's go-ahead.)
17. The daemon commits with `--no-verify`, so the hook's lint legs see hand-made commits only; the tree checks are what bind, and one of them is red (item 13). Impact: Medium. Effort: M. Category: Quality. (Existing decision rows in `docs/todo/pipeline.md`.)
18. The more than hundred worktrees under `~/.cache` of many sessions: a census and a prune by their owners. Impact: Low (disk). Effort: M. Category: Cleanup. (The report of 2026-12-25 17:05 owns the disk question.)

**Documentation of this session's work:**

19. After the deploy: one line in `docs/services/lg-tv.md` saying the three fixes are live, and the changelog entry's state. Impact: Low. Effort: S. Category: Documentation. (Stays with this session's next stretch.)
20. `docs/DOMAIN_LANGUAGE.md`: "stand-in" is used by three reports and two tests without an entry. Impact: Low. Effort: S. Category: Documentation. (Deliberately not harvested.)
21. The first report's section d gains the watcher's defect by appendix only (done); nothing more.

**Records and hygiene noticed on the way (not from this session's work):**

22. `docs/status/` holds 1887 report files beside its README and 1460 entries in `archived/` (`ls`, 14:04); the cadence rule counts fifteen live reports and twenty-one days for the oldest. The next docs-health pass archives. Impact: Low. Effort: M. Category: Cleanup.
23. The todo gate reads 3640 open queue rows against a cap of 3555, 132 drifts and 192 reports with an unharvested section f (14:04). Impact: Medium. Effort: L. Category: Cleanup. (Existing rows in `docs/todo/pipeline.md`.)
24. Hydra building VM tests: whether `checks` with a virtual machine run on its builder, and how long they take there, was not read. Impact: Low. Effort: S. Category: Quality. (Deliberately not harvested: not known to be a problem.)

**The remaining slots (25 to 30), small and real:**

25. `apply.sh` line 396 reads the last run's stamp with `tail -n 1 … || true`: an absent stamp file prints `note last run none written` (lines 399 to 403), and no leg drives that path. Impact: Low. Effort: S. Category: Quality. (In the first row of item 9.)
26. `apply.sh`: a failed install of the second browser leaves its copy on the set: `rm -f $remote` (line 280) is reached only after the two `die` lines before it, so `/media/developer/systemnix-chromium.ipk` stays there until the next apply overwrites it (read at 14:35, not driven). Impact: Low. Effort: S. Category: Bug. (In the first row of item 9.)
27. The stand-in's host key is made by a derivation that is not reproducible (a fresh builder makes another key); harmless, and worth a comment. Impact: Low. Effort: S. Category: Documentation.
28. `tvh-*` transient units of this stretch ended and were collected; the logs under `~/.cache/lg-monitor/tv/dashboard-stop/` (about forty files) can go once the next session has read this report. Impact: Low. Effort: S. Category: Cleanup.
29. The scratch scripts `run-fast.sh`, `cut-twin.py`, `final-checks.sh`, `build-tvh-master.sh`: drafts of items 15 and 6; the cache disk keeps them until pruned. Impact: Low. Effort: S. Category: Cleanup.
30. `AGENTS.md`: the lesson of today sits in "Session Discipline" at its end; when the next stand-in test is written, the bullet moves next to the rule about the first run on the real machine. Impact: Low. Effort: S. Category: Documentation.

**Harvest of this section:** items 9, 25 and 26 form one new row and item 10 the second (minted today: two; closed today: four). Item 13 extended an existing row and its twin. Items 1 to 5 are the owner's (rows or decisions exist for 2, 4; 1, 3 and 5 need none: they are answered by the owner). Items 8 and 11 are existing rows. Items 6, 7 and 19 stay with this session's next stretch. Items 12, 14, 15, 16, 20, 24, 28, 29 and 30 are deliberately not harvested, each with its reason in the line; items 17, 18, 21, 22, 23 and 27 belong to rows, reports or owners that already exist or are named in the line.

## g) Questions I can not answer myself

1. **Is the file `platforms/nixos/secrets/forgejo-runner-broadwell.yaml` meant to come, or is the reference to go?** `platforms/nixos/broadwell/forgejo-runner.nix` line 70 names it; it is neither on disk nor tracked (`ls`, `git ls-files`, 14:04), and the tree check `nix-import-lint` is red for it since it was committed. Tried: the todo files for the file's name (no row before today), the tree, the disk. Not tried: the other session's intent, which nothing in the tree states. The same question stands for `netbird-rpi3.yaml`, where the row of 2026-12-12 says the file is the owner's to create.
2. **May a session deploy kaby and broadwell on its own, or do the two hosts stay in your hand?** `AGENTS.md` names both deploy apps and neither says who runs them; their generations were not read by this session. The answer decides whether the toast's passes and today's tree reach them today.
3. **The formatter: once over the whole tree under the daemon-pause lease, or never by a session?** `dprint check` is red on files whose every named line is another session's (four shared todo files) and was red on `FEATURES.md` before this session touched it; the rule in `AGENTS.md` says a red formatter over the whole tree is not one session's to fix. A one-time format rewrites other sessions' lines, so it is your go-ahead or it does not happen.

---

_Written on the owner's prompt (a full status with sections a to g, then wait) under the standing instruction to read, understand, break down, execute and verify one step at a time. The session waits now._
