# broadwell runs generation 18, the first VM check went through its check door, the guest store trap is measured and the test fixed; one wrong claim of mine is corrected: full status a to g with a self-review

**Written at 18:08 CET on `71e618d06`** on the owner's prompt (a full status with sections a to g, up to fifty next items, up to three questions, then wait), by the interactive session that took the owner's "go" on what the laptop `broadwell` is for: the check door (the laptop as a remote nix build machine with KVM for the VM checks), the first VM check through it, the trap that made it fail, the redeploy of the laptop and the nix-email lock-wave finding.

## Scope line

**Verified here**, in this session, by the commands named beside each claim (every log under `/home/lars/.cache/broadwell-use/`):

- `broadwell-boot` on evo-x2, from a clean worktree at `7cc45bc07`: `nix build --no-link -L .#checks.x86_64-linux.broadwell-boot` ended `evo rc=0 after 200 s` with `VERIFIED after the first boot: 34 checks` and `VERIFIED after the reboot: 34 checks` (`fix-evo.out`).
- `broadwell-boot` through the door on the laptop: `nix run .#check-on-broadwell -- broadwell-boot` ended `door rc=0 after 175 s` with the same two lines; the laptop's journal: `check-broadwell-boot.service: Consumed 2min 53.549s CPU time over 2min 39.617s wall clock time, 2.2G memory peak` at 07:06 (`door-fix-1.log`).
- Four cheap checks through the door at `3d0cb8f4a` (`broadwell-deploy`, `broadwell-check`, `broadwell-watchdog`, `broadwell-config`): `--- 4 started on broadwell, 0 failed`, `door rc=0 after 161 s` at 08:01 (`door-gates-2.log`).
- The guest store overlay, by five debug runs: the share of the build sandbox lists 939 entries; the guest's `/nix/store` listed 894 of them at the boot of 02:40 and 900 at the boot of 16:13 of the same build (45 and 39 left out, 37 of them the same; 10 of the 39 are among the 1269 paths of broadwell's system closure; the certificate of the LAN door was left out both times; each hidden entry readable through `/nix/.ro-store/<name>`) (`door-debug-4.log`, `door-debug-5.log`, `hidden-45.txt`, `hidden-39.txt`, `share-listing.txt`, `guest-closure-names.txt`; the compare ran with one name planted on both sides).
- The deploy: `nix run .#deploy-broadwell -- switch` from the clean worktree at `3d0cb8f4a` ended `deploy rc=0 after 137 s` (15:14:51 to 15:17:12; `deploy-18.log`); `nix run .#deploy-broadwell -- verify` ended `verify rc=0 after 20 s` with `VERIFY PASS` at 15:22 (`verify-18.log`).
- The laptop, read over ssh at 15:22, 15:24 and 17:54: `/nix/var/nix/profiles/system` is `system-18-link` and `/run/current-system` the same store path (`adwzgv716i5…`, the path evo-x2 builds for the same tree), `configurationRevision` `3d0cb8f4a408d…`, kernel installed 6.18.71, running 6.18.68, uptime 11 days 21 h 16 min, the loader's default entry names the running system, the watchdog script `a21iagyra…` holds `sleep 1` once, 157 runs `watchdog: good` since 15:15 (one of them with evo-x2's own address silent for the name, the minute evo-x2 switched itself), `systemctl --failed` prints 0, runner and NetBird active, mesh address `100.112.225.2`, the time client on `192.168.1.151` with leap normal, `time-server-reanchor.timer` active, no `bn` at `/run/current-system/sw/bin/bn`.
- `scripts/broadwell-deploy.sh`, read by grep at 17:54: the words `loader.conf`, `anchor`, `rollback` and `is-ancestor` occur nowhere in it, so it has neither the boot-entry assertion nor the rollback gate of evo-x2's `scripts/deploy.sh`.
- The doc gates after this session's edits: `scripts/check-todo-system.sh` ends `OK: TODO queue/library structure clean`, `scripts/check-doc-links.sh` ends `OK: no broken relative links or anchors in living docs.`

**NOT verified here:**

- Why the overlay leaves entries out (the mechanism inside the guest), and how a `github:` input of nix-email came to be hashed from a working tree with CRLF line ends: both open, with the facts written down and no cause.
- `broadwell-runner` and `broadwell-netbird` were not run through the door today; that their driver-only files go through the shared directory is a reading of three lines of each file, not a run.
- `deploy-broadwell -- verify --calls` was not run (it spends about 25,000 prompt tokens through the door).
- No real page of the watchdog was ever sent; no CI job ran on broadwell with the shared labels (the option is off by the owner's ruling).
- No boot into generation 18: the laptop still runs the boot of 2026-12-18 20:38.
- The laptop's `nix-store` entry `48fbp9is…-nixos-test-driver-broadwell-boot.drv`, no longer valid while its output is: not pursued.
- Other sessions' edits in the tree at 17:54 (`TODO_LIST.md` and `docs/todo/services.md` staged by another session, two untracked reports of 17:45 and 17:50): not read, not judged.
- Everything marked "read earlier in this session" below was read before this report and not read again for it.

## What this session was about

The owner ruled on 2026-12-28 what the laptop is for: CI before evo-x2 (once his workflows allow it), the off-box watchdog that pages Discord when evo-x2 or the LAN's DNS stops answering, a remote nix build machine with KVM for the VM checks that get deferred during storms (the check door), no backup target for now, and Hydra as an open question. This session carried the third role to its first green run, found and removed the trap in its way, and brought the laptop onto the tree that holds all of it.

## a) FULLY DONE

1. **The first VM check through the check door passes** (`broadwell-boot`): the laptop built the three derivations that had changed and ran the guest twice under KVM in 2 min 40 s (2.2 GB at the peak); evo-x2 runs the same test green from a clean worktree. Evidence: `door rc=0 after 175 s` and `evo rc=0 after 200 s`, 34 checks after each of the two boots on both hosts. Files: `tests/test-broadwell-boot.nix` (commit `7cc45bc07`).
2. **The trap is named, measured and closed as a row.** The guest's `/nix/store` is an overlay over the virtiofs share of the build sandbox's store, and it does not list every entry of that share: 45 left out at one boot, 39 at another of the same build, 37 shared. The test hands its certificate over through the shared directory (`machine.copy_from_host`), the pattern the other broadwell VM tests already used. The rule is in `AGENTS.md` (the bullet on a VM test's guest), the trap in `docs/services/broadwell.md` ("Traps"), and the watch row of 2026-12-19 about the lost store path is closed (`docs/todo/services.md`).
3. **The four cheap checks of the laptop pass through the door** at `3d0cb8f4a` in 161 s (`broadwell-check`: 72 passed, 0 failed).
4. **broadwell runs generation 18** (`3d0cb8f4a`, switched 2026-12-30 15:16, built on the laptop, anchored, boot entry the loader's default, `VERIFY PASS`). Live on it since then: the watchdog's retry (a probe that fails is asked once more after a second, `140a10507`), the runner's checkout credentials of the owner's session of 2026-12-29 (its uuid and token as two files), the time client's re-anchor timer (live now; whether it has run there since generation 13 or only since 18 was not read), kernel 6.18.71 installed.
5. **Read on the laptop after the switch, each written down:** the watchdog ran 157 times good in 2 h 39 min; the time client names the Pi; the re-anchor timer's first run after the switch finished; `bn` is not on the laptop's PATH, because `systems/broadwell-modules.nix` names that host's packages itself and does not read the set of first-party tools.
6. **The nix-email lock-wave finding is on record** (read earlier in this session): the CRLF rendering of rev `0be7c572` equals the owner's working tree (907 bytes with 8 CR beside a blob of 899 bytes with none), while a plain tarball of a third rev stayed byte-stable over 90 minutes; facts in `docs/agents/nix-flakes.md` (the `verify-lock-float` bullet), a decision row in `docs/todo/pipeline.md`.
7. **Docs:** `docs/services/broadwell.md` (the door paragraph, the trap, the retry's proof, the generation paragraph, the time client), `FEATURES.md` (the check-door row), `CHANGELOG.md` (two bullets), `AGENTS.md` (one bullet), `docs/DOMAIN_LANGUAGE.md` (the sentence about where `bn` is), `TODO_LIST.md` and `docs/todo/services.md` (the door row ticked in both, three rows stamped, one closed).
8. **Before this report's cut, read earlier in this session:** the Gatus check `broadwell SSH` live since evo-x2's generation 1099 (2026-12-29 18:06); the watchdog armed since generation 17; CI routing in tree as shared labels with `runs-on: evo-x2` as the opt-out, the switch off; Hydra answered "not now" with its facts in a decision row.

## b) PARTIALLY DONE

1. **CI before evo-x2.** In tree and off: `takeSharedLabels` waits for the owner's seven workflows to say `runs-on: evo-x2` for the jobs that write evo-x2's build cache. Not seen: one CI job on the laptop. Remaining: the owner's edits and pushes, the flip, the first job read (`docs/todo/services.md`, the row "broadwell: give the seven jobs …", `[blocked:user]`). Effort S once the edits exist.
2. **The watchdog.** Armed, retry live, 157 runs good, its readings equal `verify`'s own. Not seen: a real page, and whether a planned reboot of evo-x2 lasts three bad runs (the row "broadwell: the watchdog's first real page …", `[watch]`). Effort S, waits for the event or the owner's reboot.
3. **The check door.** One VM check and four cheap checks green through it. Not done: the two heavier VM tests (`broadwell-runner`, about five minutes; `broadwell-netbird`) have not gone through it. Effort S (one door run, about fifteen minutes).
4. **The reboot of broadwell into 18.** Installed and the default entry, not booted: the laptop runs kernel 6.18.68 while 18 carries 6.18.71; the boot test boots the configuration of 18 twice under KVM, the machine itself has not. Effort S, the owner's step (question 2).
5. **The LAN time server's client half on every host.** broadwell names the Pi and runs the re-anchor timer (both read on 18); kaby is off and undeployed (`docs/todo/services.md`, the row "Deploy the LAN time server's client half …", `[blocked:deploy]`).
6. **The nix-email lock waves.** The fact is on record, the cause is not: who ran the two waves of 2026-12-29 (19:02 and 21:28) and from which tree is unread (the shim's log `~/.local/state/nix-flake-update.log` would name a call from the owner's shell; the daemon's waves may not pass through it). Effort S for the read; the repair is the owner's decision (question 3).

## c) NOT STARTED

1. **Why the guest's overlay leaves entries out.** No reproduction outside the nix build sandbox, nothing filed upstream. Wanted: ten of the 39 hidden entries were in the guest's own system closure, so the class touches more than one test.
2. **The two gates of evo-x2's deploy script for the laptop's:** the boot-entry assertion after a switch and the refusal of a tree older than the running generation. Verified absent by grep today; both are the classes of 2026-11-25 and 2026-12-23 on evo-x2.
3. **Hydra on the laptop, the laptop as a backup target:** by the owner, not now; one decision row exists for the first, nothing for the second.
4. **`verify --calls` on generation 18:** not run (tokens).

## d) TOTALLY FUCKED UP

1. **I wrote a false statement into four files for about an hour.** "None of the 45 hidden entries is among the 1269 paths of broadwell's system" came from a `comm` of two sorted lists of which one carried a trailing blank on every line: the intersection was empty because no line matched, and I read that as a finding. The fifth debug run's data contradicted it (10 of 39 in the closure), I re-ran the compare with one name planted on both sides, and corrected `AGENTS.md`, `docs/services/broadwell.md`, `CHANGELOG.md` and the library row; the re-read for this report found a fifth surface (the done library row of the door), also corrected. The wrong sentence is in git history through the daemon's commits of that hour. Severity: no effect on the machine or the test; a wrong fact in the agent's memory file for an hour is what the rule "the number must survive one known-value check" exists for, and I skipped that check on a compare I would have quoted.
2. **I fired the laptop's deploy right after a six-hour interruption without re-pinning.** At 14:13:25, a minute after resuming, the unit was running while another session's activation of evo-x2 was in progress (its deploy log of 14:02, `nh os switch` alive). I had read the clock only after firing. I stopped the unit within about a minute, before one path was copied (0 archive lines in its log); the user manager's restart of that activation had already happened at 14:11:32, so nothing would have died, which I learned afterwards, not before. The rule exists in this file (a resumed session reads the clock, HEAD and status before any write; a unit under the user manager dies when a deploy restarts it).
3. **The overlay mechanism is open after five debug runs.** The fix needed one rule; the hunting cost about a third of the session and established facts, not a cause. The runbook says so and stops there.
4. **The VM test trap is not this repository's to fix.** Any VM test that reads a store path of the driver's closure by its path in the guest can fail this way: deterministically often on the laptop, now and then on evo-x2 (four runs on 2026-12-19). The test here is independent of it; the class stays in nixpkgs' VM tests for every repository, and nothing is filed upstream because no reproduction outside the build sandbox exists.
5. **`scripts/broadwell-deploy.sh` has neither the boot-entry assertion nor the rollback gate.** Today both held by luck and by hand: the default entry named 18 when I read it at 15:24, and the frozen tree was newer than the running generation. Whether `scripts/rpi3-deploy.sh` has them was not read.
6. **The nix-email input can be locked from a tree that exists only on this machine.** Two waves of 2026-12-29 hashed a CRLF rendering of a rev that GitHub does not serve; the class is the NAR mismatch that stopped every evaluation of this repository on 2026-12-26. Mechanism open, the verifier is a decision row.

## Self-review (the twelve questions, on this session's work)

1. **Forgotten:** the re-pin after the interruption before the first action; the known-value check on the list compare; the fifth surface of the corrected claim until this report's re-read; the heavier VM tests through the door (not forgotten, deferred: the deploy came first).
2. **Stupid that we do anyway:** heuristic daemon commits carry a day's work under one line (`chore: auto-commit N changed file(s)`), so a fix like `7cc45bc07` is findable only because the docs name it. And deploys of three hosts share one user manager that evo-x2's own activation restarts.
3. **Better:** fire the laptop's deploy only after `pgrep -f 'nh os switch'` is empty and the clock is read; write the rule after the second debug run and keep the remaining runs for the reproduction that could settle the cause; give every compare its planted name.
4. **Still to improve:** the two missing gates in the laptop's deploy script; the reproduction of the overlay trap; the heavier VM tests through the door.
5. **Did I lie?** No. I stated one false fact as a finding for an hour (d.1), from a bad measure, not from invention, and corrected it everywhere I found it.
6. **Less stupid:** the gates and checks above, made mechanical: a planted-name compare in the evidence file, a deploy wrapper that refuses while another activation runs, a lint one day for the driver-closure read in VM tests.
7. **Ghost systems:** none found in this session's scope. The check door is wired (an app, a unit on the laptop, a runbook); the watchdog is wired (timer, credential, page path proven by its own selftest, not by a real page yet).
8. **Scope creep:** the overlay hunt (about a third of the session) was beyond what the fix needed; the fifth debug run was worth it only because it corrected my own claim.
9. **Removed something useful?** Nothing removed.
10. **Split brains:** one corrected: the domain language said `bn` is on the PATH of every host while the laptop's module names its packages itself; the sentence now says what is. The count of the hidden entries is stated in five places (AGENTS.md, the runbook, the changelog, two library rows), each worded by hand; they agree now and will drift with the next reading.
11. **Tests:** the fix is proven on both hosts by the test itself, twice per host. Not proven by a test: the deploy script's post-switch state (boot entry, anchoring), which `verify` reads only when asked and nobody ran after a reboot.
12. **Inherited claims re-verified:** the "driver-only" wording of my own earlier reading was re-verified against the listings and did not hold exactly (ten of 39 in the closure); the original is corrected in place, not only in this report.

## e) WHAT WE SHOULD IMPROVE

1. **A list compare without a planted name is not a finding.** Impact: one false fact in four files for an hour. Fix: a three-line habit made a rule where the other measurement rules stand (`AGENTS.md`, the quote-scrutiny bullet): a compare of two lists prints one name known to be on both sides before its count.
2. **The deploy wrappers of the other hosts wait while evo-x2 activates.** Impact: a transient unit that dies with the user manager, a laptop half switched. Fix: one library (`scripts/lib/`) that `broadwell-deploy.sh` and `rpi3-deploy.sh` call first: a live `nh os switch` or `bin/deploy` holder means wait or refuse, with the words.
3. **The laptop's deploy script gets evo-x2's two gates:** the boot-entry assertion after a switch (`boot_entry_anchor_status`, today a function inside `scripts/deploy.sh`, moved to `scripts/lib/`) and the rollback gate (`scripts/lib/rollback-gate.sh` exists). Impact: the two classes evo-x2 met on 2026-11-25 and 2026-12-23, on a machine nobody watches.
4. **Time-box a cause hunt.** Impact: about a third of a session on an open mechanism. Fix: after the second debug run write what is measured, the rule and the open question, then stop unless a reproduction can be built in a bounded time.
5. **A correction is grepped by its number across the whole tree before it is called done** (`grep -n '1269' …` would have found the fifth surface).
6. **Waiting time is work time:** fifty-eight minutes went into polls of another session's activation; the draft of this report and the library stamps could have been written then.
7. **The check door should say in its own summary whether the guest ran under KVM** (today the words `Hypervisor detected: KVM` sit in the test's log, found by grep): a laptop that silently falls back to TCG would pass, slowly.
8. **The watchdog's death is seen only by `verify`.** evo-x2 notices the laptop gone (`broadwell SSH`); nothing pages when the laptop is up and its watchdog timer is not running. A freshness stamp of the watchdog read by one Gatus check on evo-x2 would close that.

## f) Next tasks (thirty-two, ranked by impact; "row" names the queue or library row that already holds it)

1. Owner: give the seven cache-writing workflows `runs-on: evo-x2`, push, flip `takeSharedLabels`, read the first CI job on broadwell. Critical, S, Feature. Row exists (`[blocked:user]`).
2. Reboot broadwell into 18 and read the boot-time half: `uname -r` 6.18.71, the runner declaring itself, the watchdog timer, the window, the greeter. High, S, Verification. Runbook step; question 2.
3. `broadwell-deploy.sh`: the boot-entry assertion after a switch and the rollback gate, both from the shared libraries, with a negative leg each. High, M, Quality. New row (harvested).
4. Owner: the Hydra role of the laptop. Medium, S, Decision. Row exists (`[decision]`).
5. Owner: `bn` on broadwell's PATH or not. Medium, S, Decision. Row exists (the watch row, stamped today); question 1.
6. Run `broadwell-runner` and `broadwell-netbird` once through the door and write down times and peaks. Medium, S, Verification. New row (harvested).
7. Reproduce the overlay trap in a minimal VM (virtiofsd, an overlay, a share of about a thousand entries) and file upstream if it reproduces. Medium, L, Research. New library row, `[decision]` (the time is the owner's).
8. Read the two virtiofsd warnings of every run ("Failed to open file handle for the root node", the fd limit) as part of 7. Low, S, Research. Part of 7.
9. Run `broadwell-boot` on evo-x2 once a week for a month and keep the log of a red one: is the intermittency gone with the fix, and does a hidden entry ever hit a unit of the guest itself. Medium, S, Verification. Part of 7's row.
10. The watchdog's first real page and the planned-reboot test (three bad runs). Medium, S, Verification. Row exists (`[watch]`).
11. A freshness stamp of the watchdog that one Gatus check on evo-x2 reads, so a dead timer pages. Medium, M, Feature. Not harvested (intake limit of three new rows); candidate for the next session.
12. The door's summary prints whether the guest ran under KVM. Low, S, Feature. Not harvested (same limit).
13. A shared activation gate for the other hosts' deploy wrappers (e.2). Medium, M, Quality. Not harvested (same limit); goes with 3.
14. Owner: the nix-email waves, the verifier or `.gitattributes` (question 3). Medium, S, Decision. Row exists (`[decision]`, `docs/todo/pipeline.md`).
15. Read `~/.local/state/nix-flake-update.log` for 2026-12-29 19:02 and 21:28 and stamp the row of 14 with who ran the waves. Low, S, Research. Part of 14's row.
16. Owner: retire or keep broadwell's NetBird enrollment key. Low, S, Decision. Row exists (`[decision]`).
17. Owner: delete the superseded evo-x2 runner registrations at the Forgejo. Low, S, Cleanup. Row exists (`[blocked:user]`).
18. Deploy kaby for the time client's half and read `timedatectl timesync-status` there. Medium, S, Verification. Row exists (`[blocked:deploy]`).
19. Deploy rpi3-dns and read `bn` there (or its absence) for the watch row. Low, S, Verification. Row exists (`[watch]`).
20. `verify --calls` once on 18, after the reboot: the AI route end to end. Low, S, Verification. Runbook step.
21. Read whether `scripts/rpi3-deploy.sh` has the two gates of 3; if not, the same change there. Medium, M, Quality. Part of 3.
22. The laptop's `.drv` of the test driver that is no longer valid while its output is: read the referrers and the GC journal once. Low, S, Research. Not harvested (folded into 7's row by its executor if wanted).
23. Align `docs/agents/nix-flakes.md` and `docs/todo/pipeline.md` with dprint once their pending content of other sessions has landed. Low, S, Cleanup. Deliberately not harvested: foreign content.
24. `AGENTS.md`: one sentence in the resume rule that names the activation holder (`pgrep -f 'nh os switch'`) before a deploy of another host. Low, S, Documentation. Not harvested: two bullets already carry the halves.
25. The evidence rule for compares (e.1) beside the other measurement rules. Low, S, Documentation. Not harvested: a habit, not a task; said here so the next reader of this report finds it.
26. After the first CI job on broadwell: read the cache trim timer's log and the runner's journal for a week. Low, S, Verification. Part of 1.
27. After the reboot: read the first run of every unit the boot starts (`journalctl -u broadwell-watchdog.service -b`, the runner, the re-anchor timer). Medium, S, Verification. Part of 2.
28. Add the door's timings for the two heavier tests to the `FEATURES.md` row once 6 is done. Low, S, Documentation. Part of 6.
29. The planned reboot of evo-x2, when the owner does one: read the watchdog's runs across it (three bad runs page). Medium, S, Verification. Part of 10.
30. Owner: the backup-target role, when wanted. Low, S, Decision. No row (the owner said not now).
31. A status report of this session's nix-email finding is not owed: the facts sit in `docs/agents/nix-flakes.md`. None.
32. The two untracked reports of 17:45 and 17:50 and the staged edits of another session: theirs to land; a later session reads them before touching the same rows. Low, S, Cleanup. None.

## g) Questions I cannot answer myself

1. **Should `bn` be on broadwell's PATH?** The domain language said "every host"; the laptop's module names its packages itself and does not read the set of first-party tools (its own comment on `hwid` says so), so `bn` is not there and neither private input is in its closure. Adding it is one line in `systems/broadwell-modules.nix`; whether the laptop (and kaby, rpi3-dns) should carry the CLI and the two private inputs is yours to say.
2. **May a session reboot broadwell on its own?** The laptop stands at its greeter with nobody logged in, its runner and watchdog come back by themselves, and the boot test boots this configuration twice under KVM; the owner's machine at the desk is what stops me. If a reboot at a quiet moment is allowed, name the conditions (no CI job running, nobody logged in, a time window).
3. **The nix-email waves:** (a) were the two lock waves of 2026-12-29 (19:02 and 21:28) run by you from the working tree of the checkout? (b) Should the nix shim run `scripts/verify-lock-float.sh` after every `nix flake update` or `lock` in this repository (the decision row), should nix-email get a `.gitattributes` so a working tree cannot differ from the blob, or both?

## Harvest record

- Landed in `TODO_LIST.md` and `docs/todo/services.md` at authoring time: f.3 (the two gates of the laptop's deploy script, `[ready]`) and f.6 (the two heavier VM tests through the door, `[ready]`).
- Landed in `docs/todo/upstream.md` only, `[decision]`: f.7 with f.8, f.9 and f.22 (the reproduction of the overlay trap; the owner's go for the time).
- Deliberately not harvested: f.11, f.12, f.13 (intake limit of three new rows a session; f.13 rides with f.3), f.23 (foreign pending content), f.24 and f.25 (covered by two existing bullets), f.31 and f.32 (no task). Every other item points at a row that exists and says so.

## Evidence

- `/home/lars/.cache/broadwell-use/`: `fix-evo.out`, `door-fix-1.log`, `door-gates-2.log`, `door-debug-2.log` to `door-debug-5.log`, `hidden-45.txt`, `hidden-39.txt`, `share-listing.txt`, `guest-closure-names.txt`, `deploy-18.log` (and `deploy-18.stopped-at-14-14.log`, the stopped first start), `verify-18.log`, `nix-email-crlf-watch.log`; the clean worktrees `wt-deploy` (`3d0cb8f4a`) and `wt-debug` (`eef4ad2fe`, the test with its probe).
- evo-x2's own deploy of the afternoon: `/var/log/systemnix-deploys/2026-12-30_14-02-13.log` (another session's; its activation wrote `system-1101-link` at 15:11:48).
