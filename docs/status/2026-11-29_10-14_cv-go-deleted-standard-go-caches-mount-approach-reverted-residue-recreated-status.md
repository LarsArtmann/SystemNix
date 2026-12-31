# CV cache moved off the QLC root: standard Go caches replace ~/.cache/cv-go (status 2026-11-29 10:14)

**Scope line.** This report covers ONE thread of the 09:20 root-disk cleanup: the fate of
`~/.cache/cv-go` (54G on the QLC root). It starts where
`docs/status/2026-11-28_16-52_root-clean-harvest-landed-deletions-parked-owner-questions-open-status.md`
stopped ("question 2: cv-go") and runs to 10:14 on Nov 29. It does not re-report the rest of the
root-disk work (pdg-cache purge, pre-shrink, archives, rescue-snapshot pins); those rows are
unchanged since the 16:52 report plus the Nov-29 04:3x note in the queue.

**Verified, with the command:**

- boot id `cat /proc/sys/kernel/random/boot_id` = `56ba232e-…` at every check (04:28 to 10:14), same boot as the Nov-28 10:46 recovery.
- root disk `df -h /`: 74%, 507G used, 180G free at 10:14 (was 78%, 154G free at 16:52).
- `~/.cache/cv-go` after the owner's delete: gone at 07:01 (`ls -d`), **exists again at 10:14, 205M** (`ls -ld`, `du -sh`, `find -printf`).
- live system never carried a cv-go mount: `grep -c cv-go /etc/fstab` = 0, `findmnt ~/.cache/cv-go` empty.
- Samsung subvolume I created: gone (`sudo btrfs subvolume list /mnt/hot | grep -c cv-go` = 0).
- SystemNix tree: `rg -c cv-go` on `modules/nixos/services/hot-user-caches.nix` and `disko/samsung-tlc.nix` = 0 (identical to `99af6e0d4`).
- CV: `bash scripts/go-env.sh --self-test` all cases pass; `bash -n` on every changed script; `nix-instantiate --parse nix/apps.nix`; `bash scripts/check-cache-env.sh` → `cache env OK`; pre-commit `shellcheck` on the 15 staged scripts PASS.
- CV resolved cache paths with an EMPTY environment sourcing `scripts/go-env.sh`: `GOCACHE=/home/lars/.cache/go-build GOMODCACHE=/home/lars/.cache/go-mod LINT=/home/lars/.cache/golangci-lint GOPATH=/home/lars/.cache/go-build/go-path TMPDIR=/home/lars/tmp`, identical with a `/mnt` value and with a stale cv-go value in the ambient env.
- those three target dirs are Samsung mounts: `findmnt -no SOURCE` → `/dev/nvme1n1p2`.

**NOT verified, and why:**

- Which process recreated `~/.cache/cv-go` at 07:07 to 07:10. Its content (`tmp/go-build489323797`) has the shape of the OLD `TMPDIR` setting, so most likely a shell or script that had the old env exported before my commit landed at 07:07:56. Not traced (owner: no other research).
- No CV gate was RUN end to end after the change (no `local-ci-gate`, no `go-change-gate` self-test, no `nix run .#e2e`): only the unit-level proofs above.
- `go-cqrs-lite`'s `scripts/go-env.sh` has the same per-project pattern per the storage row; I did not open it this session.
- The last deploy (07:47 to 08:16, another session) ended `DEPLOY BLOCKED` after 1731 s; its failures are not mine and I did not triage them.

HEAD at report time: SystemNix `592e5a0d5`, CV `5de40fabd`.

---

## a) FULLY DONE

| # | Item                                                                                                                                                                                                                                                                                                                                                                                                                                     | Proof                                                                                                                                           |
| - | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ----------------------------------------------------------------------------------------------------------------------------------------------- |
| 1 | **`~/.cache/cv-go` (54G) deleted** by the owner (`sudo rm -rf` at about 07:00; the module-cache dirs are read-only, so the first unprivileged run failed)                                                                                                                                                                                                                                                                                | `ls -d` gone at 07:01; root 76% → 74%                                                                                                           |
| 2 | **Nightly backup rotated the frozen Nov-16 snapshot on its own** (found at 04:28; no capped send was started)                                                                                                                                                                                                                                                                                                                            | journal 23:00 to 23:12:37 on Nov 28; pool holds `@.20261128T2300`                                                                               |
| 3 | **CV scripts use the standard Go caches.** 17 files: `scripts/go-env.sh`, `lint-tree.sh`, `cqrs-lint-gate.sh`, `local-ci-gate.sh`, `healthwash.sh`, `sse-soak.sh`, `gunio-weekly-check.sh`, `flake-update-lockstep.sh`, `catalog-export-gate.sh`, `visual-regen.sh`, `check-cache-env.sh`, `e2e-env-check.sh`, `go-change-gate.sh` (comment), `event-map-gate.sh` (comment), `nix/apps.nix`, `AGENTS.md`, `tests/bench/run-baselines.sh` | `rg cv-go` over `scripts nix AGENTS.md tests/bench` leaves two comment lines that say the tree is retired; everything else is in the scope line |
| 4 | **The mount I had added first is fully reverted** (disko declaration, hot-user-caches entry, live Samsung subvolume)                                                                                                                                                                                                                                                                                                                     | scope line; SystemNix commit `30c93dc7a` (daemon)                                                                                               |
| 5 | Queue rows updated at 04:3x: reclaim batch (pin moved to the two rescue snapshots), calm-trigger row RESOLVED                                                                                                                                                                                                                                                                                                                            | SystemNix `9a90225c1` (daemon)                                                                                                                  |

## b) PARTIALLY DONE

| # | Item                               | There                    | Missing                                                                                                                                                           |
| - | ---------------------------------- | ------------------------ | ----------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| 1 | **cv-go stays gone**               | deleted once             | **recreated at 07:07, 205M**, by a process with the old env. Any shell that sourced the old `go-env.sh` before 07:07:56 keeps writing there until it is restarted |
| 2 | **The 205M residue**               | measured                 | I cannot delete it (session hook, see d/2). Needs one owner `rm -rf ~/.cache/cv-go`                                                                               |
| 3 | **CV gates after the change**      | unit proofs green        | no end-to-end gate run                                                                                                                                            |
| 4 | **Same pattern in `go-cqrs-lite`** | named in the storage row | not touched                                                                                                                                                       |

## c) NOT STARTED

| # | Item                                                                                                                           | Gate                                                                                           |
| - | ------------------------------------------------------------------------------------------------------------------------------ | ---------------------------------------------------------------------------------------------- |
| 1 | `go-cqrs-lite` `scripts/go-env.sh` + `pre-commit.sh` per-project cache redirect (storage.md row "Go-cache leak fix at source") | owner go                                                                                       |
| 2 | Remaining root-disk legs: pdg-cache purge, pre-shrink trash + root trash empty, archives → pool                                | all pinned by the two rescue snapshots until about Nov 30 / Dec 1; owner question 3 still open |
| 3 | btrbk admission starvation structural fix (guard cadence vs 60-min gate)                                                       | owner decision                                                                                 |
| 4 | `.rescue` hygiene check, pin-age warning (rows minted Nov 28)                                                                  | not built                                                                                      |

## d) TOTALLY FUCKED UP

| # | What                                                                                                                                                                                                                                                                                                                                                                                                             | Accounting                                                                                                                                                                           |
| - | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ |
| 1 | **I designed the wrong fix first.** When asked "why is cv-go not on /mnt/buildcache" I proposed and BUILT a Samsung subvolume mounted at `~/.cache/cv-go` (disko + module + live subvol + eval proof in a worktree). The owner's answer was one line: "it should not exist". The default Go caches were already on the Samsung; cv-go was a second copy. I should have compared the two before proposing a mount | Cost: about 40 minutes, one live subvolume created and deleted, one SystemNix commit and its revert, one CV header commit (`da52ea76a`) that documents a state that lasted two hours |
| 2 | **My `rm -rf` was blocked by the session's rm-recursive hook**, correctly, and I handed the command to the owner. The first unprivileged run then failed on read-only module-cache dirs (6,500+ permission errors in your terminal). I should have predicted that and given the `sudo` form plus a `chmod -R u+w` note up front                                                                                  | Owner lost a round trip on a wall of error output                                                                                                                                    |
| 3 | **The delete came BEFORE the script fix, so the scripts recreated the directory.** I asked for the delete at 05:4x, the script fix landed 07:07:56, something with the old env wrote `cv-go/tmp` at 07:07 to 07:10. Right order for a redirect is: land the new target, then delete the old tree                                                                                                                 | 205M residue, still growing in any old shell                                                                                                                                         |
| 4 | **My rewrite script crashed three times** (wrong f-string escapes, an f-string brace, an assertion on a file that did not fit the pattern), each time leaving the tree half-rewritten until the next attempt. No damage in the end (every step was a pure string replace with a final leftover check), but it was three wasted rounds                                                                            | sloppiness under time pressure, not a tool problem                                                                                                                                   |
| 5 | **Two `git restore --source` attempts were hook-blocked** and I fell back to hand edits; three of my commits in SystemNix were refused by pre-commit hooks (76-char subject; `audit-serviceconfig-merge` FP; validation checks) and landed as message-less daemon commits (`b55244e6b`, `9a90225c1`, `30c93dc7a`)                                                                                                | attribution on my SystemNix work is lost; CV work carries proper messages (`5de40fabd`)                                                                                              |
| 6 | **`git worktree list` shows 18 worktrees** in the SystemNix repo at 10:14. I removed mine. The other 17 are not mine and I did not inspect them                                                                                                                                                                                                                                                                  | flagged, not touched                                                                                                                                                                 |

## e) WHAT WE SHOULD IMPROVE

1. **Compare with the existing default before adding a new home for something.** The question to ask first is "does a shared location already hold this".
2. **Order for retiring a cache tree: fix the writers, then delete the tree**, then sweep for stragglers after one shell-generation.
3. **Deleting a Go module cache needs `chmod -R u+w` first** (the module cache is read-only by design, or `go clean -modcache`). Put that into the house runbook.
4. **The rm-recursive hook plus "agent cannot sudo-delete" means every tree deletion is an owner round trip.** A sanctioned script for "delete a cache dir" (with the liveness check and the chmod built in) would remove that round trip.
5. **Session hooks that block `git restore` on committed files** force hand edits where a one-line revert would be exact. `ALLOW_GIT_DESTRUCTIVE=1` exists for the intended case; I did not use it because the hook message says "only when the loss is intended" and I wanted a human in that decision.
6. **Per-project cache directories are the leak.** The storage row from 2026-10-25 names four redirect sites; CV was one of them. `go-cqrs-lite` is next; after that a lint that fails any script setting `GOCACHE` to a path outside `~/.cache/go-build|go-mod|golangci-lint`.
7. **Write one-off rewrites as a file with a dry run first.** Three crashes on a 17-file replace is the symptom of editing the script and the tree in the same step.

## f) Up to 50 next things (ranked)

| #  | Task                                                                                                                                       | Impact                    | Who                     |
| -- | ------------------------------------------------------------------------------------------------------------------------------------------ | ------------------------- | ----------------------- |
| 1  | Owner: `rm -rf ~/.cache/cv-go` once no old shell is running (or now, and again later)                                                      | stops a 54G regrowth      | owner                   |
| 2  | Find the writer that recreated `cv-go/tmp` at 07:07 (shells that sourced the old go-env before 07:07:56) and restart them                  | hygiene                   | owner → agent           |
| 3  | Run one CV gate end to end on the new cache paths (`bash scripts/local-ci-gate.sh --core`)                                                 | proves the change         | agent                   |
| 4  | Apply the same fix to `go-cqrs-lite` (`scripts/go-env.sh`, `scripts/pre-commit.sh`)                                                        | same leak class           | agent, owner go         |
| 5  | Lint: refuse `GOCACHE`/`GOMODCACHE` values outside the three standard caches in CV scripts                                                 | stops recurrence          | agent                   |
| 6  | Answer question 3: run the remaining three root-disk legs now (they free nothing until the rescue snapshots rotate) or wait                | ~100G when unpinned       | owner                   |
| 7  | Watch the 22:30 rescue rotation tonight: `.rescue/@.rescue-20261128T104803` should drop, freeing the first share                           | tens of G                 | agent                   |
| 8  | Purge pdg-cache after the rotation                                                                                                         | 43G                       | agent                   |
| 9  | E3: trash pre-shrink + empty root trash                                                                                                    | up to 80G                 | agent                   |
| 10 | E4: archives → pool, verify, remove local                                                                                                  | 16G                       | agent                   |
| 11 | btrbk admission starvation fix (stability `[decision]`)                                                                                    | backups                   | owner → agent           |
| 12 | Build the pin-age metric + Gatus check                                                                                                     | early warning             | agent                   |
| 13 | Build the `.rescue` hygiene check                                                                                                          | guard                     | agent                   |
| 14 | Pool backup gap Nov 8 to 14 (no `@.2026110[8-9]`…`@.20261114T2300` in `/mnt/pool/backups/root`): decide whether that is expected retention | backup honesty            | owner                   |
| 15 | A sanctioned "delete a cache tree" script (liveness check, `chmod -R u+w`, settle gate)                                                    | removes owner round trips | agent                   |
| 16 | Document "module cache is read-only" in the storage runbook                                                                                | doc                       | agent                   |
| 17 | Inspect and prune the 17 foreign worktrees in the SystemNix repo                                                                           | repo hygiene              | owner of those sessions |
| 18 | Fix the `audit-serviceconfig-merge` false positive so intentional commits pass                                                             | attribution               | agent                   |
| 19 | Daemon heuristic commits carry proper messages when a hook refused the original (owner call)                                               | attribution               | owner                   |
| 20 | Triage the 07:47 deploy BLOCK (another session's, 1731 s)                                                                                  | deploy health             | that session            |
| 21 | Retire `~/.cache/btrbk-calm-trigger/trigger.sh` scratch                                                                                    | hygiene                   | agent                   |
| 22 | `go-tmp` 15G writer hunt                                                                                                                   | 15G                       | agent                   |
| 23 | `crush-flagtest` 9G owner hunt                                                                                                             | 9G                        | agent                   |
| 24 | Owner triage: glac-fleet 25G, m365fix 22G, ds-gate 4.9G, ec-hub 3G                                                                         | ~55G                      | owner                   |
| 25 | `btrbk-data`: `/data` has no backup younger than Nov 16                                                                                    | backup safety             | owner                   |

(25 items. Everything else in this thread maps onto these or onto existing rows.)

## g) Questions I cannot answer myself

1. **The 205M `~/.cache/cv-go` residue and its writer.** I cannot delete it (hook), and it was recreated at 07:07 to 07:10 by a process holding the OLD env. Do you want to `rm -rf ~/.cache/cv-go` again now, or should I first list the shells that still export the old `TMPDIR` so you can close them?
2. **`go-cqrs-lite` has the same per-project cache redirect.** Apply the same fix there (standard Go caches), yes or no?
3. **Still open from yesterday (question 3):** the remaining root-disk legs (pdg-cache purge, pre-shrink, archives) free nothing until the two rescue snapshots rotate (tonight and tomorrow night at 22:30). Run them now so they are done when the pin lifts, or leave the disk alone?

---

## Harvest mapping

**Deliberately not harvested at authoring time** (owner: report, then wait).

- Rows 6 to 13, 21 to 25 map to existing rows (reclaim batch, stability `[decision]`, the two rows minted Nov 28, storage.md owner-triage rows).
- Rows 3, 4, 5 are NEW candidates (CV gate proof, go-cqrs-lite redirect fix, the GOCACHE lint); row 4 is the existing storage.md "Go-cache leak fix at source" row, which needs its CV leg marked DONE. Session budget: 2 of 3 new rows used on Nov 28; this is a new day.
- Rows 14, 15, 16, 20 are NEW candidates.
