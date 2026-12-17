# Hydra's first-night fixes are proven and live since generation 1069: an atomic dump, a quiet evaluator stop, a five-minute webhook probe, oneshot units; two live proofs are still pending

**Date:** 2026-12-17 16:30 CET (`date` CLI). **Session window:** 2026-12-17 11:55 to 16:40 CET (the session sat paused from about 13:00 to 16:30). **Earlier reports of this task:** [2026-12-16 20:28](./2026-12-16_20-28_hydra-proven-in-vm-and-in-tree-not-deployed-guard-window-blocked-another-sessions-deploy-in-flight-what-was-forgotten-and-what-is-next-full-status-self-review.md) and the other session's [2026-12-17 11:26](./2026-12-17_11-26_hydra-deploy-unblocked-seven-fixes-generation-1067-collation-guard-jobset-only-credential-path-full-status-self-review.md).
**Task:** the owner's go-tail after the 20:28 report ("Break this down into multiple actionable steps … Execute and Verify them one step at the time … Keep going until everything works"), then this status report.
**Scope:** this session's run only: the five defects the first live night showed that were mine to fix (empty dump files, the evaluator's stop read as a failure, the `deadnix` job, the webhook probe's log flood, and one defect the proof found on the way), their proof, their port, and what is and is not live. The other session's seven fixes (collation refresh, credential path, `only` list, unit keys) are read, not redone.

## Verdict in six lines

1. **All fixes are in the tree and live since generation 1069** (another session's deploy of 13:06 to 13:43; the profile was written at 13:39:06): the live units read `SuccessExitStatus=1` on `hydra-evaluator` and `Type=oneshot` on `hydra-metrics` and `hydra-backup`, and Hydra's log went from 118 to 123 webhook warnings an hour to about 12.
2. **The proof is complete:** the VM test passes ten sections (75.03 s); the evo-x2 toplevel evaluates; the `hydra` negative legs pass 3 of 3 and the control 1 of 1; `deadnix` is green; and three mutation runs, each with one fix undone, fail the VM test on their own assertion.
3. **The committed tree is the proven tree:** the Hydra test's derivation in a clean worktree of `aaacfeb39` is `gb16x73mx9jbb76wji9dbkniga7r5rzk`, the derivation the passing run built.
4. **Two fixes have no live proof yet, because only time shows them:** the next deploy is the first that stops the evaluator under the new unit, and the next dump run (03:10, or ten minutes after a boot) is the first that removes the two empty files.
5. **One gate is red and not mine:** `checks.x86_64-linux.nix-import-lint` fails on three findings in files of other sessions (row `TODO_LIST.md:504` covers the class).
6. **Nothing was forced, committed, pushed or activated by hand:** the daemon committed the ported files (six footless `chore: auto-commit` commits between 12:44 and 12:55), and the deploy was another session's.

## a) Fully done

| What                                                                                                                     | Where                                                                                                                                                     | Proof                                                                                                                                                       |
| ------------------------------------------------------------------------------------------------------------------------ | --------------------------------------------------------------------------------------------------------------------------------------------------------- | ----------------------------------------------------------------------------------------------------------------------------------------------------------- |
| The dump is written under a part name and renamed after `pg_dump` succeeds; empty dumps and stale part files are removed | `modules/nixos/services/_hydra-ops.nix:243-248`                                                                                                           | VM section 10; mutation `m2-dump` (the old script restored) fails on "the failed run changed the dump"                                                      |
| Stopping the evaluator is not a failure of the unit (`SuccessExitStatus = [ 1 ]`)                                        | `modules/nixos/services/hydra.nix:520`                                                                                                                    | VM section 9; mutation `m1-stop` (the line removed) fails on "a stopped evaluator fired the failure alert"; live: the unit property reads 1                 |
| The collector and the dump are oneshot units                                                                             | `modules/nixos/services/hydra.nix:601`, `:644`                                                                                                            | live: `systemctl show hydra-metrics -p Type` and `hydra-backup` read `oneshot`                                                                              |
| The Gatus probe "Hydra Webhook Endpoint Rejects Unsigned Pushes" runs every five minutes                                 | `modules/nixos/services/hydra.nix:687`                                                                                                                    | live: `hydra-server` journal lines "Webhook authentication failed" per hour: 118 (11h), 123 (12h), 72 (13h, mixed), 13 (14h), 12 (15h), 5 (16h until 16:30) |
| The jobset gauge ignores empty error messages (the other session's fix of `da2898ea9`, proven here)                      | `modules/nixos/services/_hydra-ops.nix:186`                                                                                                               | VM section 8 reads 0 healthy and 1 with a planted jobset error; mutation `m3-gauge` (the old query) fails on "hydra_jobsets_with_error 1, not 0"            |
| Three unused bindings left `tests/test-broadwell-runner.nix`; the `deadnix` check is green again                         | `tests/test-broadwell-runner.nix`                                                                                                                         | chain step DEADNIX rc=0; the VM test of the runner evaluates (`hcfvximdxazivw77v3pvsgms3x4n1qbl`, clean worktree of `aaacfeb39`)                            |
| The VM test covers what the night showed                                                                                 | `tests/test-hydra.nix:292`, `:321`, `:329`                                                                                                                | ten sections, 112 must-succeed and must-fail commands, output `9vc1b3r60m9afh8f61bk80a5lblamfqf-vm-test-run-hydra`                                          |
| Runbook, feature row, changelog, routing row                                                                             | `docs/services/hydra.md`, `FEATURES.md` (the Hydra CI row), `CHANGELOG.md` (entry of 2026-12-17), `AGENTS.md` (routing row "Working on Hydra …", line 25) | `dprint check` rc=0 on the runbook; my rows in the two shared files are in the formatter's form (checked with `dprint fmt --config dprint.json` on copies)  |

The full chain on the final worktree (`/home/lars/.cache/hydra/wt-fix`, base `7971a311d`), unit `hydra-fix-7`, 12:30 to 12:39: EVAL rc=0, TEST-DRV rc=0 (`gb16x73m…`), DRIVER rc=0, VM rc=0, DEADNIX rc=0, RUNNER-EVAL rc=0, LEGS 3 passed 0 failed, CONTROL 1 passed, GATES rc=1 on `nix-import-lint-check.drv` alone (the other 23 of 24 gates built). Logs: `~/.cache/hydra/logs/fix-chain.log`, `fix-vm-full.log`, `fix-gates.log`, `mutate.log`.

## b) Partially done

- **Live proof of the evaluator stop.** The switch to 1069 stopped the evaluator at 13:32:07 under the OLD unit file, so that one stop still logged "Failed with result 'exit-code'" and triggered `OnFailure` (expected: systemd judges a stop by the unit it is stopping). No deploy has happened since; the next one is the first live proof. `notify-failure@hydra-evaluator.service` has not started since 13:00.
- **Live proof of the dump.** `hydra-backup` has not run since the deploy; `/mnt/pool/backups/hydra` still holds two files of 0 bytes (`hydra-2026-12-16.dump`, `hydra-2026-12-17.dump`), which the fixed script removes at its next successful run.
- **`deadnix` job on Hydra.** Green in tree; the jobset evaluates a new revision only when the Forgejo mirror `lars/SystemNix` receives a push (six evaluations in the database so far), so the green build is not on the board yet.
- **Live verification script.** `~/.cache/hydra/verify-live.sh` reads the anchors and the unit table correctly, then has two defects of its own: it reports `ANCHOR boot entry: DIFFERS` because it resolves only the plain entry name and not the boot-counting `+3` file (by hand: preferred `nixos-40e8b08c…` points at the `+3` file whose `init=` is the running system `8bqvbb2r…`, so the anchor is fine), and it hung for 120 s after the unit table under load 103 (the step it hung in was not read).

## c) Not started

- The first OIDC sign-in by the owner (the provisioner still defers the admin grant until the Pocket ID identity has signed in once).
- More repositories as jobsets, and the question of a binary cache: both wait for the owner's answer (they were asked on 2026-12-16 and not answered).
- Cleaning up eleven worktrees under `~/.cache/hydra/` (`wt`, `wt2`, `wt3`, `wt-deploy`, `wt-fix`, `wt-mut`, `wt-mut-m1-stop`, `wt-mut-m2-dump`, `wt-mut-m3-gauge`, `wt-mut-m2b`, `wt-post`); five hold nothing but reproducible patches. I stopped because removing a dirty worktree needs a forced removal the hook guards, and the owner said to wait.

## d) What went wrong in this stretch

1. **My own module defect, found late.** `hydra-metrics` and `hydra-backup` carried `serviceOneshotDefaults` without `Type = "oneshot"` (the rule is written at `lib/systemd.nix:12-15`), so both were `simple` units: a `systemctl start` returned before the script ran. The VM test found it by hitting the start limit (five starts in ten seconds). Fixed; cost two chain rounds.
2. **A guessed test API.** `machine.succeed("cmd", "message")` runs two commands in the NixOS test driver (the message became `bash: line 1: one: command not found`). I should have read the driver's signature before writing the line. Cost one round.
3. **A toothless assertion, caught only by designing its mutation.** The first dump assertion ("one `.dump` file, no `.part` left") passes for the old script too, because the old script truncates the good dump in place and leaves the same single name. The test now compares the dump's size before and after the failing run.
4. **A wrong mutation of mine.** The first `m2-dump` left `chmod 0644 "$part"` in place and the successful run failed; I read the failure text before blaming the test and restored the whole old script.
5. **A blocked command.** I tried `git restore --worktree` on the mutation worktree; the hook refused (rightly, it discards work). The mutation runs now use one worktree each and discard nothing.
6. **A vacuous formatter check.** My first `dprint fmt` on copies under `/tmp` ran without the repository's config and changed nothing; I nearly read that as "formatted". Redone with `--config dprint.json`, which showed that my FEATURES row needed the formatter's padding for the check-mark cell. My python padding counts characters, and the emoji cell is two columns wide.
7. **A stale claim.** My summary said no status report of today mentions Hydra; the other session's 11:26 report does. I did not read it before continuing, and only its summary says our changes do not overlap; I verified nothing in it.
8. **An edit in a file another session was editing.** The three unused bindings in `tests/test-broadwell-runner.nix` were removed while that session committed `20b24953c` on the same file (12:16). Their change and mine merged cleanly, by luck of distance. The owner can veto this edit.
9. **A malformed edit call** for the runbook (missing anchor parameter) went out while the chain was already running; redone after the chain, and the doc-only delta was covered by a later `dprint check`.
10. **A deploy of mine did not happen, and that is fine.** At 13:00 the host had five guard trips in the last hour and an IO pressure of 47 percent, so a deploy would have needed forcing; I did not force. Another session's regular deploy at 13:06 carried the fixes instead. Their deploy exited code 3 (post-battery failures of other services, for example `buildcache-gc` journal volume), which is theirs to report.

## e) What we should improve

1. **A run-once unit should not be able to come out `simple`.** Either `serviceOneshotDefaults` sets `Type = "oneshot"` itself, or `systemd-shape-audit.nix` refuses a unit that has no `Restart`, is started by a timer with `OnUnitActiveSec`, and is not `oneshot`. This cost two rounds here and would be silent on a host (a deploy's restart block returns before the script runs).
2. **Every new VM assertion gets its mutation in the same session.** Section 10 looked right and proved nothing; the mutation showed it in one minute. The three mutation worktrees under `~/.cache/hydra/` are the pattern, but a `--mutate <sed>` flag on `scripts/negative-test-lints.sh` for VM tests would make it a one-liner.
3. **A type check for the test driver's calls.** `pycheck2.py` (my scratch script) parses the embedded Python; one more rule (a second argument to `succeed` or `fail`) would have caught item d2 before a four-minute VM run.
4. **The boot-anchor read in a script must resolve both entry names** (plain and `+N`), as `boot_entry_anchor_status` in deploy.sh does; my verify script is the counterexample.
5. **Reports must read the day's earlier reports on their own topic before continuing** (the pre-read rule of AGENTS.md); I skipped it after the checkpoint and carried a wrong claim for five hours.
6. **Hydra evaluates only when the mirror gets a push.** With `autoPush = false` on the daemon, the board shows the last pushed revision, not the tree; a row in the runbook's "What the board shows" section would spare the next reader the question of why the last evaluation is hours old (`hydra_last_evaluation_age_seconds` read 4115 at 16:30 with six evaluations in total).

## f) What is next

1. After the next deploy: `journalctl -u hydra-evaluator.service --since '<switch time>'` must hold no "Failed with result" and no "OnFailure" line for the stop (library row, watch).
2. After the 03:10 dump: one non-empty `hydra-2026-12-18.dump`, the two empty files gone, Gatus "Backup Freshness: hydra" green (library row, watch).
3. The owner's first OIDC sign-in to `https://hydra.home.lan/`, then the admin grant on the next `hydra-provision` run (blocked on the owner).
4. The owner's two answers: which repositories come next, and a binary cache or not (decision).
5. Read the next evaluated revision's `deadnix` build on the board.
6. Fix the two defects of `verify-live.sh` (boot-counting entry name; the hanging step) before its next use.
7. Remove the eleven worktrees under `~/.cache/hydra/` when the owner agrees (five are dirty with reproducible patches).
8. `nix-import-lint` green again: three foreign findings (`platforms/nixos/broadwell/forgejo-runner.nix:70:24`, `platforms/nixos/rpi3/default.nix:361:36` and `:366:27`); the class has its queue row (`TODO_LIST.md:504`).
9. The 13:06 deploy's exit code 3: its three post-battery failures belong to the session that ran it.
10. A second look at the Gatus readings 106 of 107 on "Hydra" and "Hydra Webhook Endpoint Rejects Unsigned Pushes": each has one refused sample at 09:29:52 during a restart, nothing since.

## g) Questions for the owner

1. Which repositories should become Hydra jobsets next, and should that be every repository with a Forgejo mirror or a chosen list?
2. Should Hydra's builds feed a binary cache that the hosts substitute from (a signing key, and who trusts it), or stay CI only?
3. I removed three unused bindings from `tests/test-broadwell-runner.nix` while another session was editing that file; keep the removal, or restore the lines and leave the file to that session?

## Live readings at 16:30 (unprivileged or `sudo -n` reads)

| Reading                               | Value                                                                                                                                                                                                     |
| ------------------------------------- | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `/run/current-system`, newest profile | `system-1069-link`, store path `8bqvbb2rw82s1qrc918hcapcwwfqrxz7`, profile written 13:39:06                                                                                                               |
| Boot entry                            | preferred `nixos-40e8b08c…`; its `+3` file starts `init=/nix/store/8bqvbb2r…/init` (the running system)                                                                                                   |
| Hydra units                           | server, evaluator, queue runner, builder, notify active and running, 0 restarts each; init, secrets, forgejo-token, backup-dir active and exited; backup inactive, result success                         |
| Unit properties                       | evaluator `SuccessExitStatus=1`; metrics and backup `Type=oneshot`                                                                                                                                        |
| Gauges (`hydra.prom`)                 | `hydra_jobsets_with_error 0`, `hydra_builds_unfinished 0`, `hydra_builds_failed_last_24h 3`, `hydra_queue_runner_rest_up 1`, `hydra_last_evaluation_age_seconds 4115`                                     |
| Database                              | 1 project, 2 jobsets, 14 builds (11 with status 0, none with status 3), 6 evaluations                                                                                                                     |
| Dump directory                        | 2 files, both 0 bytes                                                                                                                                                                                     |
| Host                                  | IO pressure some avg60 68.7 percent, load 103, 32 GB available, 1 guard trip in the last hour, no deploy holder; another session's attempt at 16:31:54 was refused by the entry gates (exit 12 after 4 s) |

The gauge's "3 failed in 24 hours" and my count of "0 with status 3" are two readings of two queries; I did not reconcile which status the gauge counts, so the failed-build count on the board is unverified.

## Self-review

- Every number above was read in this session after 12:00, with the command named beside it or in the text; the mutation and chain results come from the logs named under a).
- The claims "live" rest on unit properties and journal lines of the running system, not on the tree; the two time-gated fixes are listed as pending, not as done.
- Follow-ups: items f1 and f2 are one `[watch]` row, f3 one `[blocked:user]` row and f4 one `[decision]` row in `docs/todo/pipeline.md`; none is `[ready]`, so the queue takes none (deliberately not harvested into `TODO_LIST.md`). No existing row covers them (searched both files for "Hydra").
- The changelog entry of 2026-12-17 says "live at the next deploy" for these fixes; corrected in the same pass to generation 1069.
