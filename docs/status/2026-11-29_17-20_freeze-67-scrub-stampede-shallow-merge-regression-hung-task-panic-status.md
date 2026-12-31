# 2026-11-29 17:20 — freeze #67: four scrubs in one second, a kernel hung-task panic, the first captured panic text; cause: a one-line `//` regression

**Session type:** owner question "Why did we crash out of nowhere?" — diagnosis, fix in tree and
proven in frozen worktrees, deployed through the gated path (state in §e). Evidence live-probed
15:05–17:30 in boot 0 `854ac6dc` (up since 14:17:49). Ledger row #67 in `docs/agents/stability.md`.

## Verdict

**Not thermal, not a storm, not the watchdog.** The kernel panicked itself: `Kernel panic - not
syncing: hung_task: blocked tasks` at uptime 99046 s (2026-11-29 **14:16:45**), because one btrfs
scrub process had been blocked for 122 s in a transaction wait and `kernel.hung_task_panic = 1`
turns that into a panic. The box was alive and serving to the cut (ms-latency journal lines), so
the 90 s hardware watchdog would not have fired. This is the first cut of the series with the
crashed kernel's own log (`kdump = main-kernel-panic-captured`): the capture path built on
2026-11-25 worked on its first real panic, and it closes the owner's "one deliberate crash" row.

Three things stacked, each one proven:

1. **Trigger — a config regression from 12:14.** Commit `2d7803a77` ("Fix the units that failed
   every night and refused every deploy") closed the snapshots module's `systemd` block with
   `// { timers = …; }`. A plain `//` REPLACES the whole left-hand `systemd.timers` set. Casualties
   in gen-1035 (deployed 13:45:54): the scrub timer's `Persistent = false` pin and seven timers —
   `root-prune-guard` (the disk-full floor), `btrbk-pool-clean` (backup GC), `btrfs-verify-snapshots`,
   `btrfs-verify-pool-backups`, `pool-metrics`, `projects-subvol-backup-metrics`,
   `rust-cache-projects-links`. Proof from the delivering layer: `timers.target.wants` of
   gen-1034 minus gen-1035 lists all seven, and `diff` of the two `btrfs-scrub@.timer` files is
   the single line `Persistent=false` → `Persistent=true`.
2. **Stampede — the deploy restarted the scrub timers and all four catch-up-fired at once.**
   13:45:54 `switch-to-configuration`: "restarting the following units: btrfs-scrub@-.timer,
   btrfs-scrub@data.timer, btrfs-scrub@mnt-hot.timer, btrfs-scrub@mnt-pool.timer"; the same second,
   kernel: scrub started on `nvme0n1p6`, `nvme0n1p8`, `sda` (devid 1 + 2). The `After=` "serial
   chain" orders only START jobs on a `Type=simple` unit, so it never serialized the runs (all
   "Started btrfs scrub on …" lines share one second). The scrub deferral guard passed because the
   box looked calm at 13:45:54.
3. **Kill — 30 min 51 s later.** Six zone-6 trips 13:59:54→14:12:54 (#13927–#13932) name
   `btrfs-scrub@mnt-pool.service` the top mover (151, 189, 314, 249, 265 MB/s) and pause nothing:
   the scrub is outside every `cgroupPatterns` entry, and the churn-unit stop needs a prior pause.
   The scrub process's blocking wait began no later than 14:14:43; at 14:16:45 `task btrfs:2957281
   blocked for more than 122 seconds` in `btrfs_ioctl → btrfs_scrub_dev → scrub_enumerate_chunks →
   btrfs_inc_block_group_ro → btrfs_wait_for_commit`, and `khungtaskd` panicked the box.

Timeline: journal cut 14:16:34 (11 s flush lag, `SyncIntervalSec=15s`) → panic 14:16:45 → pstore
archived 14:16:46 → capture boot `40396d10` 14:16:47–14:17:10 (23 s; `elfcorehdr=` on its kernel
command line = the kdump capture kernel, NOT a second crash; wrote `/var/crash/20261129-141702/
vmcore-dmesg.txt` at uptime 16.6 s, 15 EFI pstore records) → boot 0 `854ac6dc` 14:17:49. About
two minutes down. `crash-triage.sh` proposed `C combined` for this cut; the dump overruled it.

## a) Evidence of record

| Probe                                                                   | Finding                                                                                                                                                         |
| ----------------------------------------------------------------------- | --------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `journalctl --list-boots`                                               | `56ba232e` ends 14:16:34; `40396d10` lives 23 s; `854ac6dc` from 14:17:49                                                                                       |
| `/nix/var/nix/profiles/system-1035-link/…/btrfs-scrub@.timer`           | `Persistent=true` (gen-1034: `false`) — the only diff in that unit                                                                                              |
| `journalctl -b 56ba232e --since 13:20`                                  | 13:45:54 timer restart + four "Started btrfs scrub on …" + three kernel "scrub: started" lines in one second; six IO-PAUSE no-match trips naming the pool scrub |
| `/var/crash/20261129-141702/vmcore-dmesg.txt` (world-readable)          | panic line, `task:btrfs state:D … blocked for more than 122 seconds`, call trace, `Comm: khungtaskd`                                                            |
| `scripts/crash-triage.sh --boots 6`                                     | `56ba232e … trips=29 throttle_ENTER=77 oom=0 hung_task=2 kdump=main-kernel-panic-captured`                                                                      |
| `git diff 2d7803a77^ 2d7803a77 -- platforms/nixos/system/snapshots.nix` | the `} // { timers = builtins.listToAttrs … };` tail                                                                                                            |
| `diff <(ls gen-1034 timers.target.wants) <(ls gen-1035 …)`              | seven timers gone, three catch-up timers added                                                                                                                  |
| `scripts/boot-evidence-pull.sh -b <id>` for both boots                  | `docs/status/tasks/2026-11-29_14-44_boot-56ba232e-evidence-pull.md`, `…_14-43_boot-40396d10-evidence-pull.md`                                                   |

## b) Defenses that did not hold

1. **The in-tree guard was red and the deploy went through anyway.** `checks.x86_64-linux.scrub-exit-contract`
   evaluates the real evo-x2 config and threw `scrub timer Persistent must be false` on that tree
   (reproduced: 22 s at `d6505d182`). It only runs under `nix flake check`, which is red in CI since
   2026-07-29. Nothing at deploy time evaluated it.
2. **The `After=` "serial chain" was hollow.** `Type=simple` completes its start job at fork; the
   selftest pins the `after` arrays and never the behavior.
3. **The guard's zone-6 escalation has no first rung.** The ratified 2026-10-28 table escalates to
   the churn-unit stop only after ≥3 trips "with trees already paused" (`PAUSE_FILE` must exist).
   With zero pausable trees the ladder never starts, and the pool scrub is IN `ioChurnUnits`.
   The gatus alert text still says the churn units "were force-stopped"; today they were not.
4. **The `/mnt/hot` scrub instance (added to autoScrub 2026-10-28) is in neither churn list**
   (`ioChurnUnits`, `agent-unit-control.units`), so even a churn stop could not name it.
5. **`tests/test-scrub-guard.nix` could not run on this host.** Two pre-existing defects: the test
   derivation sliced the guard's store path out of a string with `builtins.split` (context dropped,
   so the path was never a declared input and is invisible under `sandbox = true`), and its stub
   heredocs kept two leading spaces after Nix stripped the indented string, so bash read each stub
   to end of input with the `chmod +x` line inside it. Fixed with the scenarios below.

## c) What changed (in tree)

| File                                                | Change                                                                                                                                                                         |
| --------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ |
| `platforms/nixos/system/snapshots.nix`              | the `// { timers = … }` tail is gone: the catch-up timers enter through `imports = [ { systemd.timers = …; } ]`, so the module system merges them                              |
| same                                                | eval-time assertions (fire in every evo-x2 toplevel eval, so a deploy cannot carry it): every hand-declared timer exists; scrub timer `Persistent == false`                    |
| same                                                | scrub guard takes `flock` on `/run/lock/btrfs-scrub.lock` BEFORE its checks and holds it through `exec btrfs scrub start -B` (the `-B` waiter keeps fd 9): one scrub at a time |
| same                                                | `After=` chain extended to `/mnt/hot`; its comment now says it orders start jobs only                                                                                          |
| `modules/nixos/services/memory-emergency-guard.nix` | `btrfs-scrub@mnt-hot.service` added to `ioChurnUnits`                                                                                                                          |
| `modules/nixos/services/agent-unit-control.nix`     | same list                                                                                                                                                                      |
| `tests/test-scrub-guard.nix`                        | sandbox-correct input; stubs via base64; scenarios 4 (lock held → defer, free → proceed) and 5 (the lock outlives the exec into the btrfs waiter)                              |
| `scripts/negative-test-lints.sh`                    | `eval_case scrub declared-timer-dropped` and `eval_case scrub scrub-persistent-restored`                                                                                       |
| `docs/agents/stability.md`                          | ledger row #67; autopsy rule: read `vmcore-dmesg.txt` before proposing a family; a sub-minute boot after a cut is the capture boot                                             |

## d) Verification

| What                                              | Where                                                                      | Result                                                                                                                  |
| ------------------------------------------------- | -------------------------------------------------------------------------- | ----------------------------------------------------------------------------------------------------------------------- |
| in-tree guard on the broken tree                  | `d6505d182`                                                                | throws `scrub timer Persistent must be false (boot catch-up stampede)` in 22 s                                          |
| same check with the fix                           | three worktrees, see §e                                                    | builds                                                                                                                  |
| evo-x2 toplevel eval (assertions included)        | worktree `802f1adc6` + fix                                                 | rc=0; timer set reads back complete; scrub `Persistent = false`                                                         |
| negative harness, scrub group                     | worktree `802f1adc6` + fix                                                 | 4 passed, 0 failed (both new assertions fire with their own markers on the mutated trees)                               |
| `checks.x86_64-linux.scrub-guard` (VM)            | worktree `802f1adc6` + fix                                                 | `scrub-guard VM test: all scenarios passed` — with the lock held the scrub start "must fail", after release it proceeds |
| toplevel build                                    | `802f1adc6` + fix: 1 m 33 s, 18 drvs; `cc8f1f1db` + fix: 2 m 07 s, 22 drvs | rc=0 both                                                                                                               |
| `nix run .#guard-sim -- host` / `-- --units host` | `802f1adc6` + fix                                                          | 14 passed, 0 failed; 4 passed, 0 failed                                                                                 |
| pinned formatter on the five files                | shared tree                                                                | 0 changed                                                                                                               |

Not verified: the negative harness and any eval on current HEAD (`d6505d182` and later). HEAD's
evo-x2 toplevel does not evaluate there, for a reason outside this change: the 15:00 lock float
(`642188bca`, nixpkgs `58d0d3e9d527` → `78cc855faf43`) makes `nixos/modules/services/hardware/sane.nix`
throw `sane-backends-1.4.0 … does not set passthru.saneBackendNames` for
`hardware.sane.extraBackends = [ pkgs.sane-backends ]` (`platforms/nixos/system/networking.nix:177`).
Every eval-case in the harness on HEAD fails for that reason, not for the audit under test.

## e) State: live vs in tree (re-read 2026-11-29 20:31)

**NOT LIVE.** Live is still gen-1035: `/etc/systemd/system/btrfs-scrub@.timer` reads `Persistent=true`,
none of the seven timers exists, the live scrub guard has no lock and the live churn list names three
scrubs. One gated deploy was tried, from the frozen worktree `cc8f1f1db` + fix (toplevel built
rc=0 there, evidence files carried along for the pre-vacuum gate), at 17:17:53 after the
trip-recency window cleared: **refused rc=12 by the pressure gate**: "I/O PSI some avg10 = 21.45%
(>= 20%) WITH disk busy = 101.1% (>= 20%)", top stalled cgroup
`app.slice/crm-diag-v3p-patchedlib-base.scope` (not this session's work). Not forced, not retried.
Two later attempts by other sessions from the shared tree (17:21:47 and 18:23:32) both exited 1 in
the pre-deploy battery on four stale vendorHashes (kith-crm, papdashboard, visionreviewd, buildflow),
so they carried nothing live either.

Until a deploy lands, all four scrub timers fire at `Mon 2026-11-30 00:00:00` on the live config with
neither the `Persistent=false` pin nor the lock; the scrub guard's PSI/zram/btrbk check is the only
thing that can keep them from starting together. Full state and next steps:
`docs/status/2026-11-29_20-31_freeze-67-diagnosis-fix-proven-deploy-refused-full-status-self-review.md`.

**Update 2026-11-30 02:40: LIVE.** The paragraphs above are the 20:31 state and stay as written. A
gate-respecting watcher deployed the frozen worktree `cc8f1f1db` + fix: generation 1036
(`gagbaqkxid5gz81dbz4sabsq6752q1r6`), switched 2026-11-30 00:00:10, deploy rc=0 at 00:10:48 (the
activation itself ended exit 4 on four midnight timer jobs; deploy.sh repaired the profile and the
boot entry). Verified read-only at 01:34: the seven timers exist, the scrub timer reads
`Persistent=false`, the live guard holds `flock -w` on `/run/lock/btrfs-scrub.lock`, all four scrub
units are in the churn lists, `current-system` equals profile `system-1036`, the boot entry names the
running system. The switch restarted the scrub timers ten seconds after their Monday elapse, so they
fired: one scrub ran (`/`, 343 of 527 GiB read, no errors) while the three others waited on the lock,
and the guard's zone-1 trip #13960 stopped all four units at 02:20:54 (the waiters deferred on the
pressure check). Full report, including the deploy caveats and the open owner questions:
`docs/status/2026-11-30_01-40_freeze-67-fix-live-gen-1036-verified-one-scrub-running-pins-root-disk-owner-rulings-status.md`.

## f) Follow-ups (self-harvested at authoring time)

- **Closed:** `docs/todo/stability.md` → "Make kdump capture one cut" (both surfaces ticked; the
  NOW-block bullet removed). The real cut of 14:16:45 is the proof the row asked for.
- **Updated:** `docs/todo/stability.md` → "`kernel.hung_task_panic`: keep 1 or relax" carries
  today's evidence. Not minted twice.
- **New `[decision]`:** zone-6 trips that match no pausable tree must still be able to stop a churn
  unit that is the measured top mover (stability.md; owner ruling on a first rung).
- **New `[decision]`:** the kdump capture boot starts the whole fleet from the booting generation
  for ~16 s before it reboots (stability.md).
- **Not harvested here, foreign:** the 15:00 lock float above blocks every deploy from the shared
  tree. Owner of that wave: drop `pkgs.sane-backends` from `extraBackends` or give it
  `passthru.saneBackendNames`, then re-prove the toplevel.

## g) Owner decisions

1. **`kernel.hung_task_panic`.** Today it turned a deferrable housekeeping job's slow wait into a
   two-minute outage. Upstream's default is 0: the detector logs the same `INFO: task … blocked for
   more than 122 seconds` with the call trace and keeps running. `softlockup_panic = 1`,
   `nmi_watchdog = panic` and the hardware watchdog stay for real lockups. Recommendation: 0. Not
   changed here: the value is a deliberate trade on record since 2026-08-22.
2. **Guard first rung (§b3).** A no-match trip whose driver list contains a churn unit could stop
   that unit at once, or the Nth consecutive no-match trip could stop the churn list. Either edits
   a ratified action table: `nix run .#guard-sim -- host` plus the guard VM test before deploy.
3. **Capture boot scope (§f).** Reduce the capture boot to `kdump-save` only, or accept that an
   older generation's services (postgresql, immich, paperless's SQLite→PostgreSQL migration
   bootstrap, …) start against live data for ~16 s on every panic.

## h) Probes of record

```
journalctl --list-boots | tail -8
journalctl -b <id> --no-pager > ~/.cache/<topic>/x.log          # dump once, grep the file
cat /var/crash/<ts>/vmcore-dmesg.txt | tail -95                   # panic line + call trace
diff <gen-1034>/etc/systemd/system/btrfs-scrub@.timer <gen-1035>/etc/systemd/system/btrfs-scrub@.timer
git diff 2d7803a77^ 2d7803a77 -- platforms/nixos/system/snapshots.nix
bash scripts/crash-triage.sh --boots 6
bash scripts/boot-evidence-pull.sh -b <boot-id>
```
