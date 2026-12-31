# 2026-12-03 12:07 — Freeze #68, third session: worktrees rebased onto HEAD, VM run 10 red on a real capture-artifact defect (journal flush race), triage tools found blind to the fixed capture boot; NOTHING ported, deployed or rebooted

**ANNOTATION 2026-12-03:** the "journal flush race" inference below is superseded for freeze #68: the capture boot went to emergency mode (local-fs.target failed) and kdump-save never ran. See docs/services/kdump-capture-path.md.

**Scope line.** This report covers ONE continued session run: the work between 2026-12-03 10:44 and 12:08 CET, after the owner's third instruction (the generic "READ … Keep going until everything works"). Diagnosis and the two earlier reports stay with `2026-12-02_16-53_…` and `2026-12-03_07-19_…`. Every number below comes from a command that ran in this session; commands and artifacts are named. **Nothing in the shared tree was edited by this session except this report file.** All code sits UNCOMMITTED in two detached worktrees under `~/.cache/systemnix-forensics/2026-12-02_14-28_freeze/` (`wt` and `wt-triage`), both moved this session from base `44e70810c` to `1a5c8e2a3`. Repo HEAD at report time: `b9df0a22c` (`git rev-parse --short HEAD`, 12:07:49; it was `1a5c8e2a3` at 10:44:41; the tree was clean at both reads).

**Verified here (command → result):**

- `cat /proc/sys/kernel/random/boot_id` → `9d597963-cd19-4dba-af68-b2e1d2391879` at 10:44 and 12:07 (no reboot since 2026-12-02 14:41:43). `cat /proc/sys/kernel/hung_task_panic` → `0` at both reads. `sudo -n true` → `SUDO_OK`.
- Load: `/proc/loadavg` 185.57 and `/proc/pressure/io` some avg10 40.02 % at 10:44; 87.53 and 31.52 % at 12:07.
- `bash scripts/session-start-probe.sh` → rc 0 (`s3/probe.log`): 4 of 9 workflows green (dns-blocklist-drift, hermes-bump, llama-rag-pin-expiry, nixpkgs-compat), 5 red; 3580 open rows (2454 ready), net +24 in 7 days; pool tasks last 7 days 96 (cancelled 80, completed 11, dead 4, pending 1); 12 failed units (borgbackup-job-hetzner, btrbk-data, crm-alarm-memory-budget, crowdsec-setup, cvagent-scan, inboxclean-sync, monitor365-pool-copy, nix-optimise, paperless-exporter, pim-sync, post-crash-calm-gate, service-health-check).
- `journalctl -b 0 -q --no-pager -g 'IO-PAUSE \(trip' | tail -2` → trips #14140 at 10:44:09 and #14141 at 10:46:40, the last two of this boot at 12:07.
- `git log --oneline 44e70810c..HEAD -- <my 12 files>` → one commit (`c4b3ec3b1`, `scripts/negative-test-lints.sh`, +24 lines); `git rev-list --count 44e70810c..HEAD` → 22.
- Worktree rebase (`git stash push` / `git switch --detach 1a5c8e2a3` / `git stash pop` in `wt`; `git switch --detach 1a5c8e2a3` in `wt-triage`): "Auto-merging scripts/negative-test-lints.sh", no conflict. Diff stats before and after identical: `wt` 6 files +636/−54 (now +648/−54 after this session's test edit), `wt-triage` 5 modified + 1 added fixture, +698/−80.
- Live capture boot journal of freeze #68, boot `9fa2b09d`: `journalctl -b 9fa2b09d718f4d389aba4884bdcff140 -q --no-pager --no-hostname -o cat | sed -n '2655,2735p'`. Verbatim: `home-lars-.cache-go\x2dbuild.automount: Mount path /home/lars/.cache/go-build is not canonical (contains a symlink).`, `… Failed with result 'resources'.`, `Failed to set up automount …`, `Dependency failed for Local File Systems.`, `local-fs.target: Job local-fs.target/start failed with result 'dependency'.`, `local-fs.target: Triggering OnFailure= dependencies.`, `Started Emergency Shell.`, `Reached target Emergency Mode.` The same boot grepped for `Failed to mount` over its whole journal (line numbers 834 to 2960 shown): no such line.
- `/etc/systemd/system/local-fs.target` on this host: `OnFailure=emergency.target`, `OnFailureJobMode=replace-irreversibly`; `emergency.service`: `Conflicts=rescue.service`; `sysinit.target`: `Conflicts=emergency.service emergency.target`.
- nixpkgs capture command line (`nixos/modules/misc/crashdump.nix`): `init=… irqpoll maxcpus=1 reset_devices 1 boot.shell_on_fail`.
- `nix-instantiate --parse` on the three changed `.nix` files → `PARSE_OK` ×3; the rendered `testScript` (161 lines, `nix-instantiate --eval --json`) passes `ast.parse`.
- VM run 10 (`wt`, `nix build .#checks.x86_64-linux.kdump-capture-boot -L`, `vmtest-run10.log`, 7,874 lines): start 11:34:13, `rc=1` at 11:35:55. Four subtests passed (main boot ×3 nodes in 22.73 s; fixed legs; broken control; stuck main-boot mount skipped). The `fixed` capture boot wrote `/var/crash/20261203-103531/{vmcore-dmesg.txt (contains "sysrq triggered crash"),capture-boot-meminfo.txt,capture-boot-journal.txt}` and the box came back (`waiting for unit multi-user.target, in 21.02 seconds`). It FAILED at `fixed: kdump-save never started` (the assertion `"Starting kdump-save" in stage2`).
- The last 14 lines of that `capture-boot-journal.txt` (logged by the test before the assertion): eight `systemd-pstore[318]: PStore dmesg-efi_pstore-… moved to /var/lib/systemd-pstore/1796294122/001/…` lines, `Finished Create Static Device Nodes in /dev.`, `Reached target Preparation for Local File Systems.`, `Mounting /run/wrappers...`, `Starting Rule-based Manager for Device Events and Files...`, `Finished Platform Persistent Storage Archival.` (last stamp 10:35:32). No `kdump-save` line anywhere in the tail.
- Triage baseline in `wt-triage`: `bash -n` OK ×4; `bash scripts/test-crash-triage.sh` rc 0 ("test-crash-triage: PASS (… capture-boot end-kind, dump= census …)"); `bash scripts/lib/pstore-records.sh selftest` rc 0 ("all cases green"); `BEP_FIXTURE_DIR=$PWD/tests/fixtures/boot-evidence-pull bash scripts/boot-evidence-pull.sh selftest` rc 0 ("all cases green"); `grep -c '^FAIL'` → 0 in all three logs; `shellcheck -S warning` on the four scripts rc 0. Logs: `s3/{triage,pstore,bep}-selftest.log`.
- `/var/crash/` holds `20261129-141702` (freeze #67). `ls /var/lib/systemd-pstore/` → `No such file or directory` (unprivileged read at 11:5x).

**NOT verified here:**

- No VM leg past the `fixed` journal assertion ran: the three `stuck` crash cycles, `unsavable`, `splash` and `broken` under the new ordering are still UNRUN (ten runs, none reached them).
- The mechanism I give for the run-10 failure (journald had not yet written PID 1's "Starting kdump-save.service" line when kdump-save read the journal) is an INFERENCE from the tail: I logged 14 lines, not the file. I cannot exclude a different wording or a dropped message. The proposed fix (`journalctl --sync` before the capture) is designed, NOT implemented, NOT proven.
- The triage extension for the fixed capture boot is designed, NOT implemented. No live triage run (`bash scripts/crash-triage.sh --boots 3`) happened.
- The selftests stub `journalctl`: they prove the call shape `-b <id> -k --no-pager -o cat`, not what the real binary returns for an explicit boot id with `-k`.
- Not run: `CASES=kdumpcapture` negative legs, port into the shared tree, selftests from the shared tree, `nix fmt`, evidence pulls, any deploy or pre-deploy section, `pre-reboot-check`.
- HEAD deployability was not re-checked. The sibling report `2026-12-03_07-25_forgejo-…` says HEAD was not deployable at 22:05 on 12-02 (stale vendorHash + five go-modules FODs "NOT REALISED").
- `/var/lib/systemd-pstore` absent: an unprivileged read; not confirmed with sudo.
- Whole-boot census of the crashed boot `d9dee340` and attribution of the two guard trips: not touched.

**Harvest note.** Section f is **deliberately not harvested** into `TODO_LIST.md` / domain libraries: the owner ordered report-then-wait. Three rows are ready to mint and four to close at harvest time (f.18, f.19).

## Verdict

| Question | Answer | Evidence |
| -------- | ------ | -------- |
| Is the capture-side fix in the repo? | **No.** Third session, about 21 h after the freeze; two worktrees are the only copy | `git -C …/wt diff --stat` 6 files +648/−54; `git -C …/wt-triage diff HEAD --stat` 6 files +698/−80 |
| Is the VM test green? | **No, 0 of 10 runs.** Run 10 got further than any before and failed on the capture artifact, not on the test wording | `vmtest-run10.log`: 4 subtests passed, dump written, then `fixed: kdump-save never started` |
| Did the test edits help? | Yes: three assertions that could never pass were corrected against the live journal before the run; diagnostics now precede the assertions | this file, a) item 3 |
| Is the subagent's triage work usable? | Its selftests and shellcheck pass, but its model is wrong for the world the fix creates | b) item 3, d) item 3 |
| Is anything deployed? | **No.** No deploy attempted. Live still: `hung_task_panic=0` at runtime, capture-side units of the old ordering | `readlink /run/current-system` unchanged since 12-02 14:41 (boot id) |
| What blocks the port? | One small unit fix + one green VM run + the triage extension | f.1 to f.7 |
| What blocks the deploy? | The port, HEAD's FOD state (unknown since 22:05 yesterday), guard-trip recency (60 min after each trip; last 10:46:40) | scope line |

## a) Fully done

1. **Session pinned and probed.** HEAD, boot id, sysctl, sudo, load, PSI, the probe, the last two guard trips. Scope: `s3/probe.log`. Evidence: scope line.
2. **Both worktrees rebased 22 commits forward** (`44e70810c` → `1a5c8e2a3`) with their uncommitted work intact, so every proof from now on covers a tree 22 commits closer to the port target. Only `scripts/negative-test-lints.sh` had moved upstream and it auto-merged. Evidence: "Auto-merging scripts/negative-test-lints.sh", identical diff stats.
3. **The VM test's journal assertions were checked against real artifacts and three were wrong.** In `wt/tests/test-kdump-capture-boot.nix`: (i) `assert_dump` read `cat /var/crash/%s/…` from a helper that already returns the full path (the run-9 failure, confirmed in `vmtest-run9.log` line 7126: `cat: /var/crash//var/crash/20261202-203133/capture-boot-journal.txt: No such file`), now `cat %s/…`; (ii) the "targets reached" regex listed `Timers`, the target is `Timer Units` (live journal line 837: `Reached target Timer Units.`); (iii) the `stuck` cycles grepped `Failed to mount /var/cache/kdump-stuck-mount`, a wording that does not occur in the live capture boot; they now assert the lines that do: `Mounting /var/cache/kdump-stuck-mount`, `…mount: Failed with result`, `local-fs.target/start failed with result`, `local-fs.target: Triggering OnFailure= dependencies`. Also: the capture-boot tail and the mount-failure lines are logged BEFORE the assertions (a red run now leaves its evidence), the uptime bound went from 30 s to 120 s (the guest clock runs while a loaded host starves its vCPUs; the journal checks are the precise proof), cycle 3 overwrites its drop-in instead of `rm`-ing it. Parse and Python-syntax proof: scope line.
4. **Design cross-check against systemd's real unit files.** `local-fs.target` fails through `OnFailure=emergency.target` with `replace-irreversibly`, not an isolate: the emergency start enqueues stop jobs for what conflicts with or requires `sysinit.target`; `kdump-save` and the deadman have `DefaultDependencies=false` and no such link, so no stop job reaches them. That is the reason the design should hold and the reason the old unit died (default dependencies put it on that chain). Evidence: the three unit files quoted in the scope line. The VM legs that prove it have not run.
5. **Baseline check of the subagent's 698 lines:** `bash -n`, three selftests, shellcheck, all rc 0 (scope line). Review of all five diffs plus the fixture: done (outcome in b and d).
6. **Run 10's failure diagnosed to a mechanism with a fix proposal** (b) item 1, d) item 1.

## b) Partially done

1. **Capture-boot hardening, worktree `wt`** (`_kdump-capture-units.nix` +102, `kdump-capture-path.nix` +47, `pre-reboot-check.sh` +176, `post-deploy-check.sh` +154, `negative-test-lints.sh` +18, `test-kdump-capture-boot.nix` +205). Works: evaluates, builds, the `fixed` node's capture boot saves `vmcore-dmesg.txt`, `capture-boot-meminfo.txt`, `capture-boot-journal.txt` and returns to multi-user (runs 8, 9, 10). Open: the journal copy lacks PID 1's `Starting kdump-save.service` line (d) item 1); four legs unrun. Fix proposed: `timeout 20 journalctl --sync || true` before both journal reads in the capture boot (the save's copy and the deadman's census), which also bounds a read on a stalled root device. Blocker: none but the next VM run. Effort: S for the edit, M for the runs (about 2 min each when the eval is cached).
2. **The VM test itself.** Four of five nodes pass their main-boot legs; the `fixed` capture path is proven up to the files on disk. Open: the journal assertion and everything after it. Effort: M.
3. **Triage tools, worktree `wt-triage`** (`crash-triage.sh` +141, `boot-evidence-pull.sh` +236, `lib/pstore-records.sh` +139, `test-crash-triage.sh` +168/−80, `selftests.nix` comment, new fixture `tests/fixtures/boot-evidence-pull/d9dee340-vmcore-dmesg.txt` 86 lines). Works: `[capture-boot]` end kind via `elfcorehdr=` on the kernel command line, `dump=` census over `/var/crash`, `+2` pstore fallback, dump tail and deadman rendering, all green in selftests. Open: the tools read `/var/crash` only when the NEXT journal-visible boot is a capture boot (d) item 3); live run missing. Designed extension: when the next visible boot is not a capture boot, census `/var/crash` against the crashed boot's own window `[start − 60 s, end + 15 min]`; override the `kdump=none` token with `archived-in-capture-boot` when `/var/lib/systemd-pstore/<epoch-seconds>/` holds a dir in that window; a `census-saved` state in the evidence pull that quotes `kdump-save: wrote` from the dump's own `capture-boot-journal.txt`. Effort: M.
4. **Records.** The STATE passages corrected at 07:2x (`AGENTS.md`, `docs/agents/stability.md`, `docs/services/kdump-capture-path.md`) are still true because nothing landed. Open: rows 557, 559, 569, queue mirror `TODO_LIST.md:4113`, CHANGELOG, this session's findings. Effort: S each.

## c) Not started

| Item | Why not | Still wanted |
| ---- | ------- | ------------ |
| `CASES=kdumpcapture bash scripts/negative-test-lints.sh` (four toplevel evals) | Order: the VM test comes first; the evals need a calm box | Yes, before the port |
| Port of both worktrees into the shared tree | Blocked by b) 1 and b) 3 | Yes, critical |
| Shared-tree verification (pre-reboot selftest 23 cases, three selftest checks, VM test, `nix fmt -- <paths> --fail-on-change`) | Follows the port | Yes |
| `bash scripts/pre-deploy-check.sh --section-11-only` on HEAD | Not reached | Yes |
| Deploy through the gates; read back `hung_task_panic`; `--section-26-only` (expect capture-side STAGED) | Not reached | Yes |
| `nix run .#pre-reboot-check` (§12) and the reboot that loads the new crash image | Needs the owner's window | Yes, owner |
| Evidence pulls `-b 9fa2b09d…` (capture) and `-b d9dee340…` (crashed): both UNEVIDENCED since 12-02 | Calm window not sought yet; the journal vacuum eats oldest boots at the 8 G cap (19 boots retained) | Yes, High |
| TODO close-outs 557/559, tick 569 + queue 4113; mint at most three rows; CHANGELOG entry; STATE update; annotate the 07-19 report | Nothing landed to record | Yes |
| Post-crash health sweep (`busctl` failed units, `sudo -n btrfs device stats` on `/`, `/mnt/hot`, `/mnt/pool`, DB readiness) and a second `session-start-probe` | After the deploy | Yes |
| Cleanup: `git worktree remove` for both worktrees; trash `debug-test.nix`, `wt-eval-stuck.nix`, `fake-new/`, the `result` symlink; keep the `vmtest-run*.log` files | After the port | Yes |

## d) Totally fucked up

1. **The VM test is red for the tenth time, and this time the defect is in the thing being shipped, not in its test.** Severity: blocks the port. `capture-boot-journal.txt` is written by `kdump-save` reading the journal from inside the boot that produces it, so the copy stops at whatever journald had flushed when `journalctl -b` ran. Under a host at load 105 to 185 the flush lost PID 1's own `Starting kdump-save.service` line, and with it the last second of the boot's story: exactly the lines the file exists to keep (which mount failed, what emergency mode did). Root cause: by inference, journald's asynchronous write; not proven (see scope line). Mitigation: none live (the unit is not deployed). Fix: `journalctl --sync` before the read, bounded by `timeout`.
2. **Three sessions in, the capture-side fix is still not in the repo.** Severity: a panic today still gets freeze #68's capture-boot behaviour; the only thing standing between a 122 s hung task and that capture boot is `kernel.hung_task_panic=0`, which is live at runtime (since 12-02 15:24:20) and in tree (`ff494b600`) but not deployed. The fix exists only as uncommitted files under `~/.cache` on a box that has had nine emergency boots in 22 h. Root cause: six of nine earlier runs lost to my own test errors, this run to the artifact defect; nothing was landed in pieces. Mitigation: the sysctl relax.
3. **The triage tools I commissioned would have been wrong the day the fix lands.** The subagent's spec (which I wrote) assumes the capture boot is visible in the journal, as it was on 12-02 (emergency mode, 612 s). After the fix the capture boot ends with `reboot -f` before `/var/log/journal` is mounted, so on the host it leaves no journal at all, and it archives the EFI pstore records itself (run 10: eight `PStore … moved to /var/lib/systemd-pstore/…` lines inside the capture boot). Result after the fix: `dump=-(no-capture-boot)` beside every saved dump, `kdump=none` beside every archive, and the evidence pull answers "capture UNKNOWN" for every successful capture. Severity: the tool for row 569 would report the opposite of the truth; caught only because the review walked the fixed world. Root cause: the spec was written from the incident's shape, not from the fix's.
4. **The deploy path is closed by the environment, independent of my files.** Severity: blocks landing. Last two guard trips #14140 (10:44:09) and #14141 (10:46:40): the trip-recency gate refuses for 60 min after each; io PSI some avg10 was 40 % at 10:44. HEAD's FOD state is unknown since the 22:05 refusal yesterday. Root cause: the box is still stormy (load 87 to 185 all session). Mitigation: `scripts/deploy-when-quiescent.sh --fire` waits; whether it ever finds a window is not something I can force.
5. **Two boots are still UNEVIDENCED, 21 h after the crash**: `9fa2b09d` (capture) and `d9dee340` (crashed). Severity: the journal vacuum can eat them. Root cause: no calm window was used for the pull; I did not try. Mitigation: both journals were still readable at 10:5x (the capture boot's lines 2655 to 2735 were read this session).
6. **A premise of my own 07-19 report was wrong**: it listed "verify each remaining assertion against a real artifact first" as a step but three assertions in the file it described were never verified. Found and fixed this session (a) item 3; named here because the earlier report presented the test as needing only a one-line path fix.

## e) What we should improve

| # | What is suboptimal | Impact | Fix |
| - | ------------------ | ------ | --- |
| 1 | A fix is designed and tested against the incident's world, never against the world it creates | The triage tools (d) item 3); would have been "done" on paper | Before delegating or writing a reader of an artifact, write down how that artifact looks AFTER every pending fix, and test against that shape. Table in the runbook: artifact → what changes with the early save → who reads it |
| 2 | A journal captured from inside its own boot is read without a barrier | The dump's journal is missing its last second (d) item 1); the deadman's `journalctl -b -n 300` has the same race | `timeout 20 journalctl --sync` before every such read; one rule in the runbook |
| 3 | VM-test wording and timing assertions written from memory | Three impossible assertions cost runs; a 30 s uptime bound would have failed under today's load | Every journal-wording assertion cites the boot id or log line it was taken from; timing bounds are loose and paired with a precise structural check |
| 4 | Red runs leave nothing to read | Runs 1 to 9 forced a new run for each finding | Log the artifact BEFORE asserting on it (done for this test: 14-line tail, mount-failure lines, deadman head); on run 11 also log `grep -n kdump` over the whole journal file to settle d) item 1's inference |
| 5 | The subagent got a spec with no step reports and no check that its premise matched the fix | 698 lines that pass their own tests and miss the point; the 2026-11-28 lesson (report after each step, logs under `~/.cache`) was not applied | Every delegation names the AFTER shape of each artifact it reads and requires a report per step |
| 6 | The change is landed as one 1,300-line batch | Three sessions without a landing; each red run holds everything | Split: (1) the early ordering + assertions, (2) the deadman, (3) the gate legs, (4) the tools; each ported with its own proof. The sysctl already showed the small-first way works (`ff494b600`) |
| 7 | Heavy verification under a loaded host | A five-node VM test at load 185 starves its guests and reads as a code failure | Run VM tests when io PSI some avg10 is below about 20 %, or say in the report that the run was under load |
| 8 | The triage vocabulary grows per incident (`[capture-boot]`, `dump=`, `+2`, and now `archived-in-capture-boot`) | Readers cannot tell the tokens apart without the source | One token table in `docs/services/kdump-capture-path.md`, and every token has a selftest leg |
| 9 | The pstore archive is absent on the host (`/var/lib/systemd-pstore`: no such directory, unprivileged read) | The archive census I propose has no input until the next capture; whether `systemd-pstore.service` runs on the host at all is unconfirmed | Confirm with sudo after the next capture; until then the token override must stay silent, not guess |

## f) Up to 50 things to get done next

Ranked by impact. Items 1 to 16 are this task's remaining path; 17 to 24 are records and hygiene; 25 to 30 are owner decisions; 31 to 35 is what I noticed on the box and did not touch.

| # | Task | Impact | Effort | Category |
| - | ---- | ------ | ------ | -------- |
| 1 | In `wt/modules/nixos/services/_kdump-capture-units.nix` put `timeout 20 journalctl --sync \|\| true` before the journal copy in `kdump-save` and before `journalctl -b -n 300` in the deadman census; bound both journal reads with `timeout` too | Critical | S | Bug |
| 2 | Log `grep -n kdump` over the whole `capture-boot-journal.txt` before the assertion in `assert_dump`, then VM run 11 from `wt` | Critical | M | Quality |
| 3 | If a `stuck` cycle or `unsavable` fails, check every failing grep against the lines the test now logs before editing | Critical | M | Bug |
| 4 | `crash-triage.sh`: when the next visible boot is not a capture boot, census `/var/crash` against `[boot start − 60 s, boot end + 15 min]` (saved / deadman / `-(no-capture-boot)` only when that window is empty) | Critical | M | Bug |
| 5 | `lib/pstore-records.sh`: `pstore_archive_dir_in_window` (newest `/var/lib/systemd-pstore/<epoch>/` in the window); make the two crash-dir helpers return the NEWEST match; selftest legs | High | S | Feature |
| 6 | `crash-triage.sh`: `kdump=archived-in-capture-boot` when the next boot answers `none` and the archive census hits | High | S | Feature |
| 7 | `boot-evidence-pull.sh`: same window for the no-visible-capture-boot case; `census-saved` kdump state quoting `kdump-save: wrote` from the dump's own journal copy | Critical | M | Bug |
| 8 | Selftest legs for 4 to 7 in `test-crash-triage.sh`, the pstore selftest and the pull's selftest; shellcheck | High | S | Quality |
| 9 | Live: `bash scripts/crash-triage.sh --boots 3` from `wt-triage`; expect `-1 9fa2b09d … [capture-boot]`, `-2 d9dee340 … dump=no-dump(emergency) kdump=main-kernel-panic-captured+2` or without `+2` if the capture boot's journal holds the pstore lines, `capture=1`; confirm `journalctl -b <id> -k` honours the explicit id on the real binary | High | S | Bug |
| 10 | Reconcile the runbook's "How to read a dump" with the real output and the new tokens | Medium | S | Documentation |
| 11 | `CASES=kdumpcapture bash scripts/negative-test-lints.sh` from `wt` in a low-PSI window | High | M | Quality |
| 12 | Port both worktrees atomically: `git diff` → patch, `git apply --check`, `git apply`, `nix-instantiate --parse` + `bash -n` in the same batch, restore on failure; copy the new fixture | Critical | M | Feature |
| 13 | Shared tree: `bash scripts/pre-reboot-check.sh selftest`, build the three selftest checks, VM test, `nix fmt -- <changed .nix files> --fail-on-change` | Critical | M | Quality |
| 14 | `bash scripts/pre-deploy-check.sh --section-11-only` on HEAD (is HEAD deployable at all?) | Critical | M | Quality |
| 15 | Deploy through `scripts/deploy-when-quiescent.sh --fire`; read `/proc/sys/kernel/hung_task_panic` → `0`; `scripts/post-deploy-check.sh --section-26-only` → capture-side STAGED | Critical | M | Feature |
| 16 | `nix run .#pre-reboot-check` (§12), reboot in the owner's window, `--section-26-only` → live; the owner's deliberate crash is the acceptance test | Critical | S | Feature |
| 17 | Evidence pulls `-b 9fa2b09d718f4d389aba4884bdcff140` and `-b d9dee340a4a849fb871347b9c612b872` before the vacuum eats them | High | M | Documentation |
| 18 | Close `docs/todo/stability.md` rows 557 and 559 with dated notes; tick 569 and `TODO_LIST.md:4113` after f.9 | High | S | Documentation |
| 19 | Mint at most three rows: hung-task log alert (`[ready]`, library + queue); crash-image reload on deploy (`[decision]`); journal-sync-before-capture rule (`[ready]` if not done in f.1) | Medium | S | Documentation |
| 20 | CHANGELOG entry for the landed fix | Medium | S | Documentation |
| 21 | Update the STATE passages in `AGENTS.md`, `docs/agents/stability.md`, `docs/services/kdump-capture-path.md` to the landed state | High | S | Documentation |
| 22 | Annotate the 07-19 report and this one with dated updates when things land (append, never rewrite) | Medium | S | Documentation |
| 23 | Post-crash health sweep and a second `session-start-probe.sh` after the deploy | High | S | Quality |
| 24 | Cleanup: `git worktree remove` for `wt` and `wt-triage`; trash `debug-test.nix`, `wt-eval-stuck.nix`, `fake-new/`, `result`; keep the run logs | Medium | S | Cleanup |
| 25 | Q2: let me probe the DAS bridge (`152d:0567`, `usb-storage`, `queue_depth=1`) for `uas` in an unplug window, or move the Go caches (about 100 GiB) to `/mnt/hot` | Critical | M | Owner |
| 26 | Q3: a cap or gate on agent-launched `go build` / `go test` / `golangci-lint` waves on the build cache | High | M | Owner |
| 27 | Reboot window for f.16 | Critical | S | Owner |
| 28 | Confirm `kernel.hung_task_panic = 0` stays (row 557) | High | S | Owner |
| 29 | Row 64 in `docs/todo/storage.md` (`[decision]`): placement versus bridge | Critical | M | Owner |
| 30 | Whether a hung-task that now only logs should raise a Gatus or log alert on the host (ties to f.19) | Medium | S | Feature |
| 31 | Whole-boot census of the crashed boot `d9dee340` (reset-reason line, thermal, OOM) for the ledger row | Medium | M | Documentation |
| 32 | `systemd-pstore` on the host: confirm with sudo that `/var/lib/systemd-pstore` is created by the next capture | Medium | S | Quality |
| 33 | Notice, not mine: 12 failed units, among them `borgbackup-job-hetzner`, `btrbk-data`, `nix-optimise`, `pim-sync` | High | M | Bug |
| 34 | Notice, not mine: pool tasks last 7 days 96, of which 80 cancelled, 4 dead, 11 completed | Medium | M | Bug |
| 35 | Notice, not mine: 5 of 9 GitHub workflows red; 3580 open rows | Medium | L | Bug |

## g) Questions I cannot answer myself

1. **When may the box be rebooted?** The reboot is the only thing that loads the hardened crash image (nixpkgs loads it once per boot by `kexec -p` in `boot.postBootCommands`; a deploy does not reload it). A reboot ends every parallel session and every service on a box that is at load 87 to 185. I read your generic continue as the go for the port and a deploy through the gates (reversible), not as a reboot window. Answer needed: a time, or "reboot when the pre-reboot check is green and the box is calm".
2. **Q2, cache placement (row 64):** keep the Go caches (about 100 GiB) on the USB build cache per the 2026-11-29 directive and let me probe the DAS bridge for `uas` in an unplug window, or move them to the Samsung (`/mnt/hot`, 396 GiB free)? The bridge is the ceiling that froze the box (`queue_depth=1`, 54.5 to 59.8 s busy per minute); I cannot take the disk or the caches away from running sessions on my own.
3. **Q3, builder gate:** should agent-launched `go build` / `go test` / `golangci-lint` waves on that disk get a cap or a gate? You declined a PSI gate on 2026-11-05; the processes that launched the writeback wave in the death window cannot be attributed from the evidence that exists. I will not add a gate you declined without a new word.

## Session timeline

| Time (CET) | What |
| ---------- | ---- |
| 10:44 | Pinned: HEAD `1a5c8e2a3`, boot `9d597963`, `hung_task_panic=0`, sudo OK, load 185, io PSI 40 % |
| 10:46 | Session-start probe (rc 0); skills loaded (next-queue, nix-review, buildflow) |
| 10:47 | Both worktrees moved to `1a5c8e2a3`; diff stats unchanged |
| 10:50 to 11:10 | Test script read against systemd's unit files and the live capture boot journal; three assertions found wrong |
| 11:10 to 11:31 | Test edits; parse and Python-syntax proof |
| 11:34 to 11:36 | VM run 10: rc 1 at `fixed: kdump-save never started`; tail read |
| 11:37 to 11:52 | Triage baseline: `bash -n`, three selftests, shellcheck, all green |
| 11:52 to 12:05 | Triage diffs reviewed; the journal-less capture boot gap found; extension designed |
| 12:07 | Owner interrupt: this report, then wait |
