# Freeze #68, session 4: the "journal flush race" was a wrong test string; capture path green on `fixed` up to the pstore archive check; triage extension built and self-tested; nothing ported, nothing deployed

**Scope of this report:** session 4 of the freeze #68 follow-up, 2026-12-03 13:16 to 16:35 CET, started by the owner's generic "READ, UNDERSTAND, RESEARCH, REFLECT ... keep going until everything works". It reports this session only.

- **Verified in this session** (command and artifact named per item below): the wrong assertion and its correction (VM run 11), the `fixed` node's full `assert_dump` passing (VM run 13), three script selftests, `shellcheck -S warning`, `nix-instantiate --parse`, the host facts in section b.
- **Not verified:** everything after the `fixed` subtest in the VM test (`stuck` cycles 1 to 3, `unsavable`, `splash`, `broken` under the new ordering), every real-host behaviour of the changed units, the triage tools against the live journal, the negative legs, the shared tree, HEAD deployability.
- **Pinned state:** HEAD `06d314c7b` at 16:34 (was `cba55d284` at 13:16, `1a5c8e2a3` is the base of both worktrees; none of the upstream commits touched my 12 files, `git diff --stat 1a5c8e2a3 HEAD -- <files>` empty). Boot `9d597963`, uptime 81,295 s at 13:16, `kernel.hung_task_panic` = 0. Shared tree at 16:34: clean. Worktrees `wt` and `wt-triage`: uncommitted, NOT ported.
- **Owner questions still open from the 12:07 report:** reboot window, Q2 cache placement, Q3 builder gate. No answer was given, so no reboot, no cache move, no gate.

## Verdict table

| #  | Item                                                                                         | State                                                    | Evidence                                                                                                                                                |
| -- | -------------------------------------------------------------------------------------------- | -------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------- |
| 1  | `kernel.hung_task_panic = 0` durable in tree                                                 | DONE, not deployed                                       | commit `ff494b600`; `/proc/sys/kernel/hung_task_panic` read 0 at 13:16                                                                                  |
| 2  | Journal barrier in the capture units (`--sync` before each journal read, every call bounded) | DONE in `wt`, uncommitted                                | `nix-instantiate --parse` OK; runs 12 and 13 built the unit                                                                                             |
| 3  | Deadman census hardened (every call bounded, grace 20 s to 45 s)                             | DONE in `wt`, uncommitted                                | same; the `unsavable` leg that proves it has NOT run yet                                                                                                |
| 4  | Test assertion `"Starting kdump-save"`                                                       | WRONG since authoring, FIXED in `wt`                     | run 11 journal copy: save's own line present, no such start string anywhere, serial console included                                                    |
| 5  | Test path bug (`/var/crash/%s` on an absolute path)                                          | FIXED in `wt`                                            | run 12 failure text; run 13 passes that point                                                                                                           |
| 6  | VM test `kdump-capture-boot`                                                                 | RED, 0 of 13 runs                                        | run 13: `fixed` dump saved at uptime 17.49 s, then `grep -rq 'sysrq triggered crash' /var/lib/systemd-pstore/` exit 2 (see d1)                          |
| 7  | Triage extension for the journal-less capture boot                                           | BUILT in `wt-triage`, selftests green, 1 leg of mine red | `bash scripts/lib/pstore-records.sh selftest` rc 0; `bash scripts/test-crash-triage.sh` rc 0; `boot-evidence-pull.sh selftest` rc 1 (2 checks, `bare:`) |
| 8  | Live triage run, runbook token table                                                         | NOT STARTED                                              | -                                                                                                                                                       |
| 9  | `CASES=kdumpcapture` negative legs                                                           | NOT STARTED                                              | -                                                                                                                                                       |
| 10 | Port into the shared tree                                                                    | NOT STARTED                                              | -                                                                                                                                                       |
| 11 | Shared-tree verification, `nix fmt`                                                          | NOT STARTED                                              | -                                                                                                                                                       |
| 12 | Evidence pulls (`9fa2b09d`, `d9dee340`)                                                      | NOT STARTED, both boots still UNEVIDENCED                | -                                                                                                                                                       |
| 13 | Deploy, reboot                                                                               | NOT STARTED                                              | -                                                                                                                                                       |
| 14 | Records (rows 557/559/569, queue mirror, CHANGELOG, STATE passages)                          | NOT STARTED                                              | -                                                                                                                                                       |

## a) Fully done

1. **State pinned at session start.** `git rev-parse HEAD` = `cba55d284` 13:16:37; `git status --short` showed three files of other sessions; `git worktree list`; boot id, sysctl, load 126.47, io PSI some avg10 19.13 %.
2. **Worktrees confirmed intact and still current for my files.** Both at `1a5c8e2a3`, `wt` 6 files +648/-54, `wt-triage` 5 modified + 1 staged fixture. `git diff --stat 1a5c8e2a3 HEAD -- <12 paths>` printed nothing, so proofs on the worktrees still cover those files.
3. **The journal barrier, in `wt/modules/nixos/services/_kdump-capture-units.nix`.** `kdump-save`: `timeout 20 journalctl --sync || true`, then `timeout 30 journalctl -b --no-pager > capture-boot-journal.txt || true`. Deadman census: a `timeout=` helper variable; `systemctl show` 5 s, `systemctl --failed` 5 s, `journalctl --sync` 5 s, `journalctl -b -n 300` 10 s, `dmesg` 5 s; the grace after the background writer went from `sleep 20` to `sleep 45`; the comment states the budget sum (30 s) must stay under the grace. Reason for bounding `systemctl`: the real unit reads show nothing bounds it and its own default call timeout is 90 s, which is the whole grace.
4. **Research on the barrier, verified on artifacts.** Host: `journalctl --version` = systemd 262 (262.2); `journalctl --help` lists `--sync`; `timeout 20 journalctl --sync` as the unprivileged user returned rc 0 in 34 ms. Source (sourcegraph, `src/journal/journald-manager.c` main): the SIGRTMIN+1 sync source is created with the comment "We process this very late, so that everything else queued at this point is really written to disk" and priority `SD_EVENT_PRIORITY_NORMAL+15`. Not read: the client side of `--sync` (the downloaded `sd-journal.c` holds no `sd_journal_sync`; I stopped there).
5. **Real unit files read** (`systemctl show -p FragmentPath`, then grep): `local-fs.target` has `OnFailure=emergency.target`, `OnFailureJobMode=replace-irreversibly`; `emergency.target` `Requires=`/`After=emergency.service`, `AllowIsolate=yes`; `emergency.service` `Conflicts=rescue.service`; `systemd-journald.service` `IgnoreOnIsolate=yes`; `systemd-remount-fs.service` `DefaultDependencies=no`, `After=systemd-fsck-root.service`, `Before=local-fs-pre.target local-fs.target`, and NO `IgnoreOnIsolate` line (see e3).
6. **The wrong assertion found and corrected** (the main result, section d1). `wt/tests/test-kdump-capture-boot.nix`: `assert_dump` now asserts `Starting Save vmcore-dmesg evidence` and `kdump-save: wrote` in stage 2, and logs every `kdump-save` line of the journal copy before asserting.
7. **Test path bug fixed.** Four lines built `/var/crash/%s/...` on `newest_dump`'s already absolute path (run 12: `/var/crash//var/crash/20261203-145925/...`).
8. **VM run 13 proves the first capture leg end to end on `fixed`**: log line 7055 `fixed: dump /var/crash/20261203-152031, saved at uptime 17.49 s`, which sits after every `assert_dump` assertion (start line present, save line present, no target reached after switch-root, no rescue shell, no deadman file).
9. **Library, `wt-triage/scripts/lib/pstore-records.sh`**: `pstore_crash_saved_dump` and `pstore_crash_deadman` return the NEWEST match (glob is sorted; no early return); new `pstore_archive_dir_in_window <root> <lo> <hi>` (newest non-empty `<root>/<epoch-seconds>/` dir in the window, silent on an absent root); 7 new selftest checks. Selftest rc 0: `pstore-records selftest: all cases green`.
10. **`wt-triage/scripts/crash-triage.sh`**: when the boot after an abrupt end is NOT a visible capture boot, the census now reads `CRASH_DIR` against `[end - 60 s, end + 900 s]` (`NOJOURNAL_WINDOW_S=900`): `saved(<dir>)`, `no-dump(deadman)`, else `-(no-capture-boot)`; and `kdump=none` becomes `kdump=archived-in-capture-boot` when `pstore_archive_dir_in_window` hits. Selftest rc 0 with new legs 4g (dump in the window + archive dir, panic line quoted) and 4h (empty: `kdump=none` kept, `no-capture-boot` kept); stub knob `STUB_BOOT_A_RECORDS=none`; `PSTORE_ARCHIVE_ROOT` exported to a fixture root so the test never reads the host archive.
11. **`wt-triage/scripts/boot-evidence-pull.sh`**: window for a normal next boot `[cut - 60 s, cut + 900 s]` (`BEP_NOJOURNAL_WINDOW_S=900`); a saved dump whose own `capture-boot-journal.txt` holds `kdump-save: wrote` turns state `none` into `census-saved` (verdict line "kdump: capture SAVED (by the crash-dir census) ...") and token `none` into `archived-in-capture-boot`; new verdict branch "kdump: capture ARCHIVED (by the pstore-archive census)" naming the archive dir; kdump verdict is now computed after the census. `shellcheck -S warning` rc 0 on all four scripts. `bash -n` OK.

## b) Partially done

1. **`boot-evidence-pull.sh` selftest: rc 1 on 2 of my own new checks.** The `nojournal` leg (SAVED by census, line quoted, dump tail, never UNKNOWN) and the `outside` leg pass; `bare: ARCHIVED verdict names the archive dir` and `bare: archive dir is cited` fail. Isolated reproduction: the extracted `bep_kdump_verdict none "" archived-in-capture-boot ok` prints the ARCHIVED line correctly, so the function is right and the token is not reaching it in `bep_pstore_live` for that leg. Cause NOT found. I guessed twice (stale `kdump.range` fixture, then a timezone-dependent epoch) and changed the test each time; neither fixed it. The next step is to print `$tmp/pstore-bare.md` from the leg, not to guess again.
2. **VM test `kdump-capture-boot`: 13 runs, 0 green.** Run 13 got past `assert_dump` on `fixed` and failed on the next line (`grep -rq 'sysrq triggered crash' /var/lib/systemd-pstore/` exit 2). Untriaged: I stopped for this report before reading it. Exit 2 from grep is "no such file or directory", so the likely reading is that the archive path does not exist after the capture boot on that node, which would mean `systemd-pstore` did not archive there, or archived elsewhere; this is an inference from the exit code, not from a read log line. Run 10 showed eight "moved to /var/lib/systemd-pstore/..." lines inside the capture boot on the same node shape, so something differs between run 10 and run 13. Suspects, all unverified: the ordering versus my `--sync`/timeouts (unlikely to matter), the capture boot now ending before `systemd-pstore.service` finished (it is `Before=sysinit.target`, kdump-save `before local-fs.target`; which finishes first is a race), the pstore files being consumed but the grep running too early in the next boot.
3. **Triage review.** The diffs of `crash-triage.sh`, `pstore-records.sh`, `boot-evidence-pull.sh`, `test-crash-triage.sh` were read in full this session; `flake/parts/checks/selftests.nix` (comment only) read as diff. Not reviewed: whether the header comments of `crash-triage.sh` and `boot-evidence-pull.sh` still describe the `dump=` tokens and windows truthfully (they do not mention `archived-in-capture-boot` or the 900 s window; they need the update).
4. **Records from earlier sessions** (`AGENTS.md` bullet, `docs/agents/stability.md` #68 ledger, `docs/agents/storage.md` bullet, `docs/todo/storage.md` row 64, `docs/services/kdump-capture-path.md` STATE paragraph) are still true only because nothing landed. Once the port happens they go stale in the same minute.

## c) Not started

- Triaging VM run 13's pstore failure; a green VM run including `stuck` ×3, `unsavable`, `splash`, `broken`.
- Fixing the two red `bare:` checks; a clean `boot-evidence-pull.sh selftest`.
- Live `bash scripts/crash-triage.sh --boots 3` from `wt-triage`; reconciling the runbook's "How to read a dump" with real output; the token table (`dump=`, `kdump=` incl. `archived-in-capture-boot`, the 900 s window).
- `CASES=kdumpcapture bash scripts/negative-test-lints.sh`.
- Atomic port of both worktrees (patch, `git apply --check`, parse + `bash -n` in the same batch).
- Shared-tree verification (`pre-reboot-check.sh selftest`, the three selftest checks, the VM test, `nix fmt -- <files> --fail-on-change`).
- Evidence pulls for `9fa2b09d` and `d9dee340` (UNEVIDENCED since 2026-12-02, now about 50 h).
- Deploy through the gates, `hung_task_panic` read-back, post-deploy §26; reboot (owner window); pre-reboot §12.
- Records: `docs/todo/stability.md` rows 557, 559, 569; `TODO_LIST.md` queue mirror; `CHANGELOG.md`; STATE passages in `AGENTS.md`, `docs/agents/stability.md`, the runbook; dated annotations on the 07-19 and 12-07 reports.
- Post-crash health sweep; `scripts/session-start-probe.sh` rerun; worktree and helper cleanup.
- Section f of the 12:07 report was never harvested (owner ordered report-then-wait, then the generic continue sent me into the work).

## d) Totally fucked up

1. **I diagnosed a "journal flush race" that did not exist, and wrote it into a report and a design.** The 12:07 report says the copied journal lacked `Starting kdump-save.service` and infers journald had not written PID 1's line under host load 105 to 185. Run 11 shows the copy DID hold the unit's own output (`kdump-save-start[318]: kdump-save: wrote ...`, journal line 848) while no `Starting kdump-save` string exists anywhere, not even on the level-7 serial console of runs 10 and 11. The cause: PID 1 announces a unit by its DESCRIPTION ("Starting Save vmcore-dmesg evidence after crash-kexec boot..."), never by its name. The string I asserted is one systemd never prints. Ten VM runs were spent with that assertion, and one session's "designed fix" was built on it. The exact failure mode AGENTS.md names for this file family ("verify every VM-test assertion against a real artifact before spending a run", "a verification close-out must answer the question the item ASKED") recurred under my hand. The `--sync` barrier stays because a journal read from inside its own boot can still lag its writers, but it was never the fix for the observed failure, and its comment in `wt` now says so honestly (the run-10 citation was removed).
2. **The test path bug (`/var/crash/%s`) cost another run** (run 12). It sat four lines below the assertion I had been staring at and would have been caught by reading the rendered commands once.
3. **I broke the pstore selftest once** by passing a full path where an epoch was expected (`[: /tmp/.../1796294123: integer expected`, three times), caught by the selftest itself; fixed by stripping the directory.
4. **Two blind guesses on the `bare:` leg**, each changing the test instead of reading the output. The isolated reproduction then showed the function was right, which is what I should have run first.
5. **Research that went nowhere:** three sourcegraph queries with the wrong file name (`journald-server.c`; the file is `journald-manager.c` on main), then a 128 KB download of `sd-journal.c` that does not contain the function I wanted. About six calls for one useful paragraph.
6. **Pipestatus trap repeated:** I wrote `echo "triage rc=${PIPESTATUS[0]}"` although the handover lists it as a known trap; the rc printed empty. Re-ran with file redirection.
7. **VM test runs used in the summary:** the count is now 13, not 10.

## e) What we should improve

1. **A VM test assertion gets a positive control before its first run.** Every string asserted in a journal or on a console should be shown once from the real artifact (one `machine.log` of the relevant lines, in the same run, before the assert). The 12:07 session added "log before asserting" for some lines; the start-line assertion had none. Cheap rule: no assertion on a string that was never printed by a passing command.
2. **Read the failure text to the end before designing a fix.** Run 10's own logged tail ended at `Finished Platform Persistent Storage Archival.`; the save's output line was not in that tail because the tail was cut at 14 lines. A grep for the unit name over the whole copy, done at run 10, would have shown the description form.
3. **`systemd-remount-fs.service` has no `IgnoreOnIsolate`** (real unit file, section a5). `kdump-save` is `after` it. In the `stuck` cycles 2 and 3 the emergency isolation lands BEFORE kdump-save starts; if remount-fs is still queued at that moment the isolation cancels it, the root may stay read-only, and `mkdir /var/crash/<ts>` fails. This is exactly what cycles 2 and 3 exist to show, and they have still never run. If they fail for this reason the fix belongs in the module (keep remount-fs alive through an isolation in the capture boot, or have kdump-save remount `/` rw itself), not in the test.
4. **`systemd-pstore` versus `kdump-save` is an unordered race.** Both run in the capture boot, kdump-save ends the boot with `reboot -f`. If pstore has not finished by then, the EFI records stay in pstore and are archived by the NEXT boot (whose journal then does hold the lines, and `kdump_verdict` answers normally). So the "capture boot archives it itself" world and the "next boot archives it" world are both real, run to run. The triage tools must handle both (they do, after the extension), and the VM test must not depend on the winner (the `grep -rq ... /var/lib/systemd-pstore/` check does). Candidate: order kdump-save `after systemd-pstore.service` so the capture boot always archives, or drop that assertion and check either place.
5. **Deadman grace is a magic number tied to a budget sum** (`45` vs 30 s of per-call timeouts). Make it one `let` value in the Nix module with an assertion that grace exceeds the sum, the way `deadmanDelaySeconds` is done.
6. **The triage tools should print the boot-list shape they saw** (visible capture boot, or journal-less) next to `kdump=`, so a reader can tell which branch produced the token without knowing the code.
7. **The worktrees hold about 1,500 lines that exist nowhere else**, now across four sessions. They are outside git, under `~/.cache`, on a box that freezes. A WIP branch push or at least a patch copy under a second path would cost one command.
8. **Two boots stay UNEVIDENCED** because every session spends its time on the fix and runs out before the pull. The pull is independent of the fix (the triage tools in `wt-triage` already run). It should be the first step of the next session, not step 7.
9. **nextd lists two external-human items waiting on us** (`LarsArtmann/emeet-pixyd#26`, first response; `LarsArtmann/typespec-asyncapi#295`, review), read at 13:16 from `NEXT.md`. I did not claim them because the owner's instruction was this task. They are unclaimed as far as this session knows.
10. **The todo list in the `todos` tool is stale again** (journal-sync item marked in progress although done; VM item, triage items not updated after runs 12 and 13).

## f) Next items, ranked

1. Read VM run 13 around the pstore failure: print the `fixed` node's capture-boot console lines for `systemd-pstore` and `/var/lib/systemd-pstore` from `vmtest-run13.log`, and the exact failing command text.
2. Decide the pstore ordering (e4): either order kdump-save after `systemd-pstore.service` in `_kdump-capture-units.nix`, or make the test accept both archive places. Implement in `wt`, parse.
3. Print `$tmp/pstore-bare.md` in the `bare:` leg of the bep selftest (a temporary `cat`), read the token and state, fix the cause, remove the `cat`. Rerun to rc 0.
4. VM run 14; read `stuck` cycle 1 to 3 output; if cycles 2/3 fail on a read-only root, fix per e3 in the module, not the test.
5. VM run 15 or more until one run is green through all 12 subtests, including `unsavable` (deadman census with the new budgets and 45 s grace) and `splash`.
6. Rerun the three selftests and `shellcheck -S warning` on the four scripts after the last edit; store logs under `s3/`.
7. Live `bash scripts/crash-triage.sh --boots 3` from `wt-triage` (expect boot `d9dee340` `dump=no-dump(emergency)` or `-(no-capture-boot)` depending on the visible capture boot, `capture=1`); confirm on the real binary that `journalctl -b <id> -k` honours the explicit id.
8. Update header comments in `crash-triage.sh` and `boot-evidence-pull.sh` (tokens, 900 s window, `archived-in-capture-boot`).
9. `CASES=kdumpcapture bash scripts/negative-test-lints.sh` from `wt` in a low-PSI window.
10. Evidence pull `bash scripts/boot-evidence-pull.sh -b 9fa2b09d718f4d389aba4884bdcff140` (the capture boot) with the `wt-triage` tools.
11. Evidence pull `-b d9dee340a4a849fb871347b9c612b872` (the crashed boot).
12. Back up both worktrees as patches under a second path (`git -C <wt> diff > ...patch` plus the staged fixture) before anything else touches them.
13. Port atomically into the shared tree: `git apply --check`, `git apply`, `nix-instantiate --parse` on the `.nix` files and `bash -n` on the scripts in the SAME command; restore from a pre-edit copy on failure (the eval-forced-file rule: do it in `wt` first).
14. Shared tree: `bash scripts/pre-reboot-check.sh selftest` (23 cases expected).
15. Shared tree: build `checks.x86_64-linux.crash-triage-selftest`, `.pstore-records-selftest`, `.boot-evidence-pull-selftest`.
16. Shared tree: the VM test once, green.
17. `nix fmt -- <changed .nix files> --fail-on-change`; then `git status` for unintended rewrites.
18. Make the deadman grace a module value with an assertion (e5).
19. Print the branch shape next to `kdump=` in crash-triage (e6), with a selftest leg.
20. `bash scripts/pre-deploy-check.sh --section-11-only` on HEAD (HEAD deployability unknown since the 2026-12-02 22:05 refusal).
21. Deploy via `scripts/deploy-when-quiescent.sh --fire` or `nix run .#deploy`; read `/proc/sys/kernel/hung_task_panic` (expect 0); anchor check (`profile` equals `/run/current-system`, boot entry).
22. `scripts/post-deploy-check.sh --section-26-only`; expect capture-side units STAGED (not live before a reboot).
23. Reboot ONLY in an owner window: `nix run .#pre-reboot-check` (§12 must pass), reboot, `--section-26-only` must say live; the owner's deliberate crash is the acceptance test.
24. Close `docs/todo/stability.md` row 557 (`hung_task_panic = 0` stays, pending owner confirmation) with a dated note.
25. Close row 559 (capture-boot hardening) once the VM run is green and the deploy landed.
26. Tick row 569 and the queue mirror `TODO_LIST.md:4113` after the triage tools are verified live.
27. Mint at most three queue rows: hung-task log alert; crash-image reload on deploy `[decision]`; the assertion positive-control rule for VM tests.
28. `CHANGELOG.md` entry.
29. STATE passages: `AGENTS.md` bullet "State at 2026-12-03", `docs/agents/stability.md` #68 ledger and bullet, `docs/services/kdump-capture-path.md` STATE paragraph and token table.
30. Correct the 12-07 report with a dated annotation: the "journal flush race" inference was wrong (description versus name), the count of runs, the designed fix's status.
31. Dated annotation on the 07-19 report for the three assertions (one was a never-printed string, not a flush race).
32. Harvest the 12-07 report's section f into `TODO_LIST.md` and the domain libraries, or record why not.
33. Post-crash health sweep: `busctl` failed units, `sudo -n btrfs device stats` on `/`, `/mnt/hot`, `/mnt/pool`, database readiness.
34. `scripts/session-start-probe.sh` rerun; record workflow colours and backlog.
35. Clean up: `git worktree remove` for `wt` and `wt-triage` after the port is proven, trash `debug-test.nix`, `wt-eval-stuck.nix`, `fake-new/`, the `result` symlink, `/tmp/kv.sh`; keep `vmtest-run*.log`, `s3/`, `research/`.
36. Rerun `bash scripts/check-skill-fanout.sh` is not needed (no skill touched); skip unless the port adds a script under `scripts/`.
37. Re-run the `todos` tool list to match reality at the start of the next session.
38. Check whether the two nextd external-human items were handled by another session; if not, raise them to the owner.
39. Runbook `docs/services/kdump-capture-path.md`: add the journal barrier and the bounded census to the token table and the state paragraph.
40. Record the "description, not name" lesson in `AGENTS.md` next to the escaped-name bullet (one sentence, dated).
41. After the first real capture under the new path: read `/var/crash/<ts>/capture-boot-journal.txt`, run the triage, and compare with the selftest world.
42. `scripts/negative-test-lints.sh`: add a leg that a VM-test assertion string appears in a fixture journal (automates e1) if the harness supports it; otherwise record as deliberate non-fix.
43. Owner's Q2: decide the Go cache placement; until then no probe of the DAS bridge.
44. Owner's Q3: decide the builder gate; none added without a word.
45. Row 64 `[decision]` in `docs/todo/storage.md`: resolve once Q2/Q3 are answered.
46. Ask the owner for the reboot window again after the deploy (item 21) is done, with §12 output attached.
47. Update the NOW block of `TODO_LIST.md` if the ranking changed through this work (the freeze-#68 rows are not in it).

## g) Questions I cannot answer myself

1. **Reboot window.** Only a reboot loads the hardened crash image. May I reboot once the port, the green VM run and the deploy are done, and if so in which time window? Until answered: no reboot, and a panic today still gets the 2026-12-02 capture-boot behaviour.
2. **Q2, Go cache placement.** Keep the Go caches (about 100 GiB) on the USB build cache per the 2026-11-29 directive (I would then need an unplug window to probe the DAS bridge `152d:0567` for `uas`), or move them to the Samsung (`/mnt/hot`, 396 GiB free)? The freeze's blocked task was writeback on that USB disk; I cannot weigh the 2026-11-29 directive against that evidence for you.
3. **Q3 and `hung_task_panic`.** Do you want a cap or gate on agent-launched `go build`/`go test`/`golangci-lint` waves on that disk (you declined a PSI gate on 2026-11-05; none will be added without your word)? And confirm `kernel.hung_task_panic = 0` stays: with it, a hung-task panic becomes a hung box until the watchdog cuts, which costs a WDT reset instead of a clean kexec capture.

## Session timeline (CET)

- 13:16 state pinned; skills loaded (`next-queue`, `buildflow`, `nix-review`).
- 13:2x journal barrier + bounded deadman census written in `wt`; parse OK.
- 13:3x VM run 11 launched; triage diffs read.
- 15:47 run 11 rc 1: `fixed: kdump-save never started`; the journal copy holds the save's own line; the asserted string exists nowhere. Assertion corrected.
- 15:5x run 12 launched; library and crash-triage extension written; pstore selftest red once (integer expected), fixed.
- 16:00 run 12 rc 1: `/var/crash//var/crash/...` path bug; fixed. Run 13 launched.
- 16:0x bep extension written; selftest rc 1 (message text), then `internal error: unknown kdump state`, then the `bare:` checks.
- 16:21 run 13 rc 1: `fixed` dump saved at uptime 17.49 s; pstore archive grep exit 2.
- 16:3x `bare:` leg: two wrong guesses, then the isolated reproduction showing the verdict function is right.
- 16:35 report; WAIT.
