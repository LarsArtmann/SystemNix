# Freeze #68 session 5: pstore-archive loss isolated to the capture boot's end, bep selftest green, ordering fixed, nothing ported, nothing deployed

**Scope:** continuation after the owner's "get it all done asap" (2026-12-03 about 17:00 CET) of the freeze #68 follow-up. This report covers this session only.
**Written:** 2026-12-03 18:55 CET. **HEAD** `42d3607a1` (shared tree clean at 18:54). **Boot** `9d597963`, no reboot. `kernel.hung_task_panic` = 0 (runtime). IO PSI some avg10 27.7 %.
**Verdict in one line:** the VM test is still RED (0 of 19 runs) on one new finding: the pstore archive that the capture boot writes is gone by the next boot; everything else on the triage side is green and backed up; nothing is in the shared tree; nothing is deployed. I stopped when the WAIT instruction arrived; VM run 19 was still building.

## a) Fully done

| Item                                                                                                                                                                                                                                                                                                                                                 | Evidence                                                                     |
| ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ---------------------------------------------------------------------------- |
| Session state pinned at start and at report time (HEAD, boot id, sysctl, worktrees)                                                                                                                                                                                                                                                                  | two probes in this session                                                   |
| Run 13 triaged: the capture boot archived pstore itself (lines 5917-5936 of `s3/r13.txt`), the main boot found `/sys/fs/pstore` empty AND `/var/lib/systemd-pstore/` absent                                                                                                                                                                          | `s3/r13.txt` 6612-6613, 6776, 6815, 7059-7060                                |
| Ordering fix in `wt`: `kdump-save` is now `After=` and `Wants=` `systemd-pstore.service`; proven in run 14 (pstore `Finished` at 17.99 s, save started 18.07 s)                                                                                                                                                                                      | `wt/modules/nixos/services/_kdump-capture-units.nix`, `s3/r14.txt` 6023-6028 |
| Test asserts the new `After=` line and logs the archive listing before the grep                                                                                                                                                                                                                                                                      | `wt/tests/test-kdump-capture-boot.nix` line ~242                             |
| `boot-evidence-pull.sh` selftest: all green (the two `bare:` checks fixed). Cause: the leg reused the stub journal of boot A, which answers with `capture-kernel-OOM` records; a journal-less capture boot that archived itself leaves the next boot nothing. Fix: per-boot empty fixture `records.0737ecd7….jsonl` for that leg, removed afterwards | `s3/bep-selftest.log` "all cases green", rc 0                                |
| `test-crash-triage.sh` rc 0, `pstore-records.sh selftest` rc 0, `shellcheck -S warning` rc 0 on the four triage scripts (run after the crash-triage header edit; NOT re-run after the boot-evidence-pull header edit)                                                                                                                                | `s3/triage-selftest.log`, `s3/pstore-selftest.log`                           |
| Header comments updated: `crash-triage.sh` (journal-less window, `archived-in-capture-boot`, `PSTORE_ARCHIVE_ROOT` seam, help range 2,28), `boot-evidence-pull.sh` (census rule, per-boot records fixture seam)                                                                                                                                      | both files, `bash -n` OK                                                     |
| Live triage from `wt-triage`, `--boots 3`, rc 0: `-1 9fa2b09d … [capture-boot] kdump=-(capture-boot)`, `-2 d9dee340 … dump=no-dump(emergency) kdump=main-kernel-panic-captured`, verdict `capture=1`                                                                                                                                                 | `s3/live-triage-boots3.log`                                                  |
| Backups: `port-modules.patch` (1057 lines), `port-triage.patch` (1379 lines), `port-fixture-d9dee340-vmcore-dmesg.txt`, under `~/.cache/systemnix-forensics/2026-12-02_14-28_freeze/` and copied to `~/.cache/systemnix-kdump-68-backup/` (taken at about 17:40, BEFORE the later diag edits in `wt`)                                                | `wc -l`                                                                      |
| `systemd-pstore` unit read on the host: no namespace keys (no ProtectSystem, no PrivateTmp, no RootDirectory), one NixOS drop-in with PATH/locale only                                                                                                                                                                                               | `systemctl show systemd-pstore.service`                                      |
| Upstream `src/pstore/pstore.c` fetched and read: plain `copy_file_atomic` + `unlink` of the source; nothing deletes the destination                                                                                                                                                                                                                  | `research/pstore.c` 143-155                                                  |

## b) Partially done

- **VM test `checks.x86_64-linux.kdump-capture-boot`: 0 of 19.** Progress by run:
  - 13: `fixed` passes the whole `assert_dump` (dump at uptime 17.49 s), fails on the pstore grep (exit 2).
  - 14 (ordering fixed): same failure. The save's own `ls /var/lib/systemd-pstore` right after its `sync` says "No such file or directory".
  - 15: diagnostics show `/var/lib` = `dhcpcd lastlog machines nixos portables private systemd`, no mount under `/var` or `/sysroot`, `find / -xdev -name systemd-pstore` empty.
  - 16: host-starved run (40 to 320 s between lines), the deadman fired at 321 s as designed and the box returned; in that window `ls -laR` DID list `/var/lib/systemd/pstore` (7 links, 5 epoch dirs) while the `ls -1R` 20 ms earlier had said absent. kdump-save then did not finish before the deadman (test red on `deadman-*.txt` present, which is correct for that world).
  - 17: `stat` at four points inside kdump-save: inode 171, root, 755, 5 epoch dirs, present after the final `sync`. Main boot: absent.
  - 18: diagnostics edit did not land (python assert), same red.
  - 19 (main-boot diagnostics: `ls -la /var/lib/systemd`, `findmnt /`, ext4 options, journal grep) was still building at report time.
- **What is isolated so far:** the archive exists in the capture boot right up to the save's `reboot -f` and does not exist in the next boot. Not the ordering, not a mount, not a namespace of the save, not pstore's own code. Remaining suspects: the main boot removes it (nothing found yet), or the capture boot's writes under `/var/lib` are not durable across `reboot -f` while `/var/crash` is (both written before the same `sync`; on the host, btrfs root, freeze #67's capture boot archive DID survive). Unresolved.
- **Negative legs `CASES=kdumpcapture`:** not run ( PSI 74 % at session start, chose not to stack nix evals on the VM runs).
- **Assertion for the new ordering:** `kdump-capture-path.nix` does not yet pin `systemd-pstore.service` in `save.after` (deliberate until the archive question is settled).
- **Temporary diagnostics** still sit in `wt` (`d()` probes, `ls -1R`, "diag files" line in kdump-save; the main-boot `execute` in the test). They must be reduced to the one `ls -1R` line or removed before porting.

## c) Not started

- Port of either worktree into the shared tree; `git apply --check`.
- Shared-tree verification (pre-reboot selftest, the three flake selftest checks, VM test, `nix fmt -- … --fail-on-change`).
- Evidence pulls for boots `9fa2b09d` and `d9dee340`.
- Deploy, post-deploy §26, reboot.
- Records: `docs/todo/stability.md` rows 557 (`hung_task_panic` decision), 559 (capture boot starts the fleet: closed by the new ordering once deployed), 569 (autopsy tooling); `TODO_LIST.md` mirror; `CHANGELOG.md`; STATE passages in `AGENTS.md`, `docs/agents/stability.md`, `docs/agents/storage.md`, `docs/services/kdump-capture-path.md`; dated annotations on the 07-19 and 12-07 reports.
- Health sweep, `session-start-probe.sh`, worktree cleanup.
- The two nextd items (`emeet-pixyd#26`, `typespec-asyncapi#295`): not touched, not re-checked.

## d) What went wrong

1. **Seven VM runs (13 to 19) on one check, about 2 h, still open.** I changed two things per run instead of instrumenting first: run 14 added the ordering on the inference "the save's sync ran before pstore finished", which run 17 disproved (the archive was intact after the sync).
2. **Run 16 hung the save and fired the deadman** under host starvation; the diagnostics I added were themselves unbounded `find /` and `ls -laR`, exactly the kind of call the unit's own comment says must not sit in the capture boot. They were removed again in run 17 but they cost a 7-minute run.
3. **Two edit batches failed after a partial write** (python `'''` inside a heredoc; an assert that fired after the first file was written), and in both cases the `&&` chain went on and spent a VM run on an unchanged tree (run 18). No `parse + grep -c` gate before launching.
4. **The `bare` leg cost three guesses**: two in the last session, one here (`STUB_BOOT_A_RECORDS=none`, a knob that belongs to `test-crash-triage.sh`, not to this script), before the "print the output" rule from the last report was followed. The print found it in one look.
5. **Backups are stale**: the patches were taken before the diag edits and before the final `boot-evidence-pull.sh` fix, so they do not cover the last 70 minutes of `wt` and `wt-triage`.
6. The triage selftests were not re-run after the header edit of `boot-evidence-pull.sh` (comment only, `bash -n` passed).

## e) What we should improve

- **One hypothesis, one instrumented run.** For "the archive is gone after reboot" the first run should have printed: exists in capture boot before reboot? exists in main boot? Both answers were available in run 14 with two `ls` lines and took until run 17.
- **Gate every VM launch** on `nix-instantiate --parse` AND a `grep -c` of the intended change in the SAME command, with the launch after it.
- **Diag code in a unit must be bounded like the unit.** No `find /`, no unbounded `-R` listings in kdump-save; a `stat` and `ls -A | head -c` are enough.
- **A check that was never green has no positive control.** The pstore grep had never executed before run 13 (confirmed: no earlier log reaches it). The 2026-11-25 green run predates the `reboot -f` save, so this is the first time the capture-boot-archived world is asserted end to end. The test should say so in its header.
- **Decide the contract, not the world:** with `kdump-save` ordered after `systemd-pstore`, the capture boot always archives, and the host's `/var/lib/systemd-pstore` is written by the capture boot. If the VM turns out to lose it because of the test disk (ext4 image, `reboot -f`), the test must either prove durability differently or the save must copy the archive into the dump directory (`/var/crash/<ts>/pstore/`), which would also make the triage census simpler and give one evidence root. That copy is my recommended fix if run 19 shows the main boot is innocent: it removes the dependency on a second directory surviving the reset.
- **The `stuck` cycles 2/3, `unsavable` and `splash` legs have still never run** (five sessions). Consider splitting the test so the `fixed` leg cannot block the others: one subtest failure ends the whole script today.

## f) Next, in order

1. Read `vmtest-run19.log` (`s3/r19.txt`): the main-boot `ls -la /var/lib/systemd`, `findmnt /`, ext4 options and the journal grep for pstore/fsck. Decide between "main boot removes it" and "not durable".
2. If not durable in the VM: have kdump-save copy `/var/lib/systemd-pstore` into `<dump>/pstore/` before the `sync`, and assert that in the test (plus keep the main-boot grep as the host-shaped claim, or relax it to the copy).
3. If the main boot removes it: name the unit in the report and fix the module (ordering or `ProtectSystem` on that unit), not the test.
4. Strip the diagnostics down to the `ls -1R` line; parse; launch run 20 with the launch gate.
5. Green run through all 12 subtests (`stuck` x3, `unsavable`, `splash`); if `stuck` cycles 2/3 fail on a read-only root, fix via `systemd-remount-fs` in the module.
6. Add the `systemd-pstore.service` assertion to `kdump-capture-path.nix` and an `eval_case` leg in `scripts/negative-test-lints.sh`.
7. `CASES=kdumpcapture bash scripts/negative-test-lints.sh` from `wt`.
8. Re-take both patches (the 17:40 backups are stale) and refresh `~/.cache/systemnix-kdump-68-backup/`.
9. Port both worktrees atomically (`git apply --check`, apply, parse + `bash -n` in the same batch); watch `flake/parts/checks/selftests.nix` for the upstream conflict.
10. Shared tree: `pre-reboot-check.sh selftest`, the three selftest checks, the VM test once, `nix fmt -- <files> --fail-on-change`.
11. Evidence pulls for `9fa2b09d` and `d9dee340` from `wt-triage` tools.
12. `pre-deploy-check.sh --section-11-only`, deploy through the gates, read back `hung_task_panic`, `post-deploy-check.sh --section-26-only` (expect STAGED).
13. Reboot in the owner's window; §12 before, §26 after.
14. Records: rows 557/559/569, queue mirror, CHANGELOG, the five STATE passages, dated annotations on the 07-19 and 12-07 reports.
15. Health sweep, `session-start-probe.sh`, cleanup of worktrees and helper files.
16. Mint at most three rows: hung-task log alert `[ready]`, crash-image reload on deploy `[decision]`, VM-launch gate rule `[ready]`.

## g) Questions for the owner

1. **Reboot window.** The hardened capture units and the `hung_task_panic = 0` boot.nix change are live only after a reboot. When may I reboot evo-x2?
2. **Cache placement.** Keep the Go caches (about 100 GiB) on the USB build cache (then I need an unplug window to probe the DAS bridge `152d:0567` for `uas`), or move them to the Samsung (`/mnt/hot`, 396 GiB free)?
3. **Builder gate.** Do you want a cap or gate on agent-launched `go build` / `go test` / `golangci-lint` waves against that disk (you declined a PSI gate on 2026-11-05; none added), and does `kernel.hung_task_panic = 0` stay?

## Timeline (CET)

- 17:05 session start; HEAD `06d314c7b`; PSI some avg10 73.9 %.
- 17:07 run 13 triaged. 17:12 ordering edit. 17:17 run 14 red (archive absent).
- 17:20-17:30 bep `bare` leg: printed, cause found, fixed; three selftests green.
- 17:44 run 15 red (diagnostics). 17:40 patches backed up; live triage rc 0.
- 18:38 run 16 red (starved, deadman fired; archive listed inside the capture boot).
- 18:45 run 17 red (archive present after the save's sync, absent in the main boot).
- 18:50 run 18 red (edit did not land). 18:53 run 19 launched. 18:55 report.

WAITING for instructions.
