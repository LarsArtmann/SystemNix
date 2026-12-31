# The deploy log of 2026-12-19 is triaged and its causes repaired; two deploys of the night aborted in the pre-deploy battery, so the repairs of the recovery unit and of the Hydra collector are still not deployed; the ai-meter conflict that stopped the evaluation is removed in tree and unproven; nine units fail; the pool is mounted by hand and does not survive a reboot

**Written:** 2026-12-21 06:34 CET. **Session:** the triage of the `DEPLOY_FORCE_PRESSURE=2 nix run .#deploy` of 2026-12-19 23:35 to 23:49 (tree `5814243a3`, activation exit 4, smoke `PASS: 233 FAIL: 4 SKIP: 6 WARN: 16`), interrupted and resumed nine times between 17:03 on 2026-12-20 and 05:47 on 2026-12-21. **Describes `98336c153`** (`git rev-parse --short HEAD` at 06:34). Third report of the session: the first is `docs/status/2026-12-20_23-52_port-gate-cgroup-fix-hydra-metrics-sql-fix-not-deployed-full-status-self-review.md`, the second `docs/status/2026-12-21_04-01_deploy-log-triage-…-full-status-self-review.md`, whose facts this one carries and updates.

## Scope line

**Verified for this report** (command and result):

- `date`: 2026-12-21 06:34:19 CET. `git rev-parse --short HEAD`: `98336c153`.
- Generation: `readlink /run/current-system` reads `92lpbcdp8w…` at 00:12, 00:53, 01:20, 03:43 and 06:34 (generation 1077 of 2026-12-20 22:18): nothing was switched since.
- Deploy logs under `/var/log/systemnix-deploys/`: `2026-12-21_02-46-58.log` ends `deploy exited code=1 at 2026-12-21 04:53:48 after 7610s` with `Deploy aborted, fix pre-deploy failures first`; `2026-12-21_05-18-27.log` ends `deploy exited code=1 at 2026-12-21 05:53:04 after 2078s` with three failures: `memory-emergency-guard tripped inside the last 60 min (472s ago)`, `nixosConfigurations.evo-x2 evaluation failed`, `toplevel --dry-run FAILED (exit 1) [tree cd348cb]`. No holder alive at 06:34 (`pgrep -f bin/deploy`: 0). Both attempts are other sessions'.
- My evaluation in the clean worktree `wt4` at `544f05a8e` (03:47:54 to 05:43:23, `live2/wt4-final-eval.log`): rc=1, `The option services.ai-meter.dashboard is read-only, but it's set multiple times`, defined by the ai-meter input's `nix/nixos-module.nix` and by `modules/nixos/services/ai-meter.nix`.
- `git log` on that module: five daemon commits between 01:35 and 06:24; `98336c153` (06:24) removes 20 lines of it. A search for `services.ai-meter.dashboard =` and `services.ai-meter.viewer =` under `modules`, `platforms` and `systems` finds nothing at `98336c153`.
- `hydra-metrics.service`: `failed`, `exit-code`, last exit 06:33:42.
- `systemctl --failed` at 06:34: nine units (section 1). `systemctl show` gave the exits where a main process ran.
- `buildcache-gc.service` since 04:55: `Starting …`, `buildcache-gc: legacy lint cache /home/lars/tmp/go-lint: nothing older than 7 days`, `Finished in 269.263s`, `Deactivated successfully`. No line of a `go clean` attempt in that window.
- `mountpoint /mnt/pool`: a mountpoint (my mount of 00:49:09).
- `bash scripts/check-todo-system.sh` after the harvest of 04:05: rc=0, five WARN lines (the count before). `bash scripts/check-doc-links.sh`: rc=0, no broken link. Each of the three harvested titles is in the queue once and in its library once.
- Machine at 06:34: io PSI some avg60 32.8 %, load average 39.6.

**NOT verified here:**

- The evo-x2 toplevel at `98336c153`: not evaluated by me. Whether the 20 removed lines end the conflict is unknown.
- My last two edits (the atticd names at 02:1x; the member fallback of `pool-recovery.nix` at 02:1x) have no evo-x2 evaluation: my one attempt stopped at the ai-meter option.
- The two selftests I meant to run beside that evaluation were not run: I named two check attributes that do not exist (`pool-recovery-metrics-selftest`, `port-gate-selftest`).
- Why the 02:46:58 attempt failed: its 535 lines hold the battery's verdicts; I read the last three lines only.
- The four units that failed since 04:00 (`borgbackup-job-hetzner`, `inboxclean-backup`, `nix-optimise`, `system-health-metrics`): exits read, journals not.
- Whether the three attempts of `go clean -cache` were reached in the 05:00 run (no line, and I have not read whether the path logs one).
- `checks.x86_64-linux.hydra` (the collector's VM test): never run by me.
- The reboot's cause (read from the title of another session's report), why `mount` answers 0 without a device on this host, why the bridge reports 130 PB, and the data on the pool beyond superblocks, error counters and one clean replay.

## 1. Live state at 06:34

| Fact        | Reading                                                                                                                                                        |
| ----------- | -------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Generation  | 1077 (22:18 on 2026-12-20); two attempts of the night aborted before the switch                                                                                |
| Pool        | mounted since 00:49:09 by hand from a member device; not the declared by-label link; gone at the next reboot                                                   |
| Disk bridge | all four DAS disks still report 253879390758630 sectors; the next boot repeats the outage until the enclosure is power-cycled or the repaired unit is deployed |
| Machine     | io PSI some avg60 33 %, load 40 (74 % and 197 at 01:40); the guard tripped inside the hour before 05:53                                                        |
| Clock       | the three timers of this session: the gc ran at 05:00, the cvagent scan was due at 05:54 (not read), the qonto import at 07:19:40 (open)                       |

Failed units at 06:34 (`systemctl show`: status, code, time):

| Unit                                | Exit                | Read                                                                    |
| ----------------------------------- | ------------------- | ----------------------------------------------------------------------- |
| `hydra-metrics.service`             | exit-code, 06:33:42 | my column defect, every 5 minutes since 22:14 on 2026-12-20: 8 h 20 min |
| `paperless-exporter.service`        | 1, 01:36:17         | not triaged                                                             |
| `btrfs-verify-pool-backups.service` | 1, 00:07:24         | its run fell in the pool outage; next run Tuesday 00:33                 |
| `nix-gc.service`                    | no main exit        | failed at boot; not triaged                                             |
| `nix-optimise.service`              | 1, 04:13:04         | new since 04:00; not triaged                                            |
| `inboxclean-backup.service`         | 2, 05:00:00         | new since 04:00; not triaged                                            |
| `borgbackup-job-hetzner.service`    | 1, 06:30:05         | new since 04:00; the offsite archive; not triaged                       |
| `system-health-metrics.service`     | no main exit        | new since 04:00; not triaged                                            |
| `service-health-check.service`      | the notifier        | follows the others                                                      |

## a) FULLY DONE

1. **The deploy log of 2026-12-19 is triaged: every FAIL and WARN line has a cause** (the table of the 04:01 report, section a 1): the paperless-facts start limit (another session's trial), the qonto import start limit, the binsh start limit, the DNS blocker's 503 (six files read-only since 2026-12-16 21:12), the health hub (its pool-bound checks), the Hydra jobset count without a name, the pimsync and paperless-facts warnings (the backends' own answers), the cvagent scan (the AI extractor's retries exceeded), the sops line (noise, by inference), the gc journal flood.
2. **`bank-sync-qonto-import` runs from a timer** (07:29, an import stamp, a readiness wait; `modules/nixos/services/bank-sync.nix`), live since generation 1076; the stage directory belongs to the `bank-sync` user since 1077. The first timer run of 2026-12-20 (16:54 to 17:07) imported and failed at the stamp on the root-owned directory; both boot catch-ups after the reboot failed on the absent pool (20:13:11, 20:48:12).
3. **The activation clears a stale `/.bin.tmp`** (`platforms/nixos/system/binsh-stale-tmp.nix`, `scripts/lib/binsh-stale-tmp.sh`, `scripts/test-binsh-stale-tmp.sh`). Evidence: line 375 of the 22:08 deploy's log, `binsh-stale-tmp: removed the stale symlink directory //.bin.tmp`.
4. **The legacy go-lint trim of `buildcache-gc` runs as root before the sandboxed gc** (`modules/nixos/services/buildcache.nix`), with three attempts for `go clean -cache`. Evidence: the gc journal of 2026-12-20, `removed about 60933 file(s) older than 7 days`; the 05:00 run of 2026-12-21 finished in 269 s and found `nothing older than 7 days` in `~/tmp/go-lint` (the tree held 14,217 files, 98M, at 01:50, all written after the trim of 20:00).
5. **The smoke test names its causes** (the 22:08 battery's lines 122, 199, 262, 264, 378, 385, 386, quoted in the 04:01 report, section a 5).
6. **The Hydra collector lists each failing jobset** (`hydra_jobset_error{name,message}` in `modules/nixos/services/_hydra-ops.nix`); its column repaired by another session (`bbe19f93a`); its statement read against the live database as `postgres`: one row, `flakes:systemnix-evaluates`, the stale 8126 error.
7. **The pre-deploy battery has a port gate** (`scripts/lib/port-gate.sh`, section 9, fixture 21 of 21 at 00:35), with the cgroup and manager defects of my first version repaired by another session (`02b4d2e37`, `5db8ebaf8`).
8. **The pool is mounted again** (by hand at 00:49:09 with the fstab's options from the member `ata-TOSHIBA_MG08ACA16TE_72U0A0ZUFWTG`); `pool-usb-recovery.service` started eleven consumers at 00:50:19; `tq-api` on its sixth start at 00:55:33. Outage 20:11:36 to 00:49:09.
9. **`pool-usb-recovery` asserts the mount, mounts by the first present member when the fstab device does not mount, and exits nonzero when nothing is mounted** (`3cc127a58`, `156fc0f3e`, `f0055815e`; legs in `tests/test-pool-recovery.nix` at `d2442357d`, `f0055815e`). VM test at `f0055815e`: rc=0, 01:26:57 to 01:33:14, the lines `the fstab device did not mount /mnt/pool — mounting by member /dev/vdb`, `recovered /dev/vdb`, `the fstab mount of /mnt/pool answered 32 (its device /dev/disk/by-label/pool does not exist)`, `/mnt/pool is NOT mounted after the recovery attempt`, and no `recovered` line on the partial node.
10. **The two attic units left the recovery list** (both `not-found` on the host since the decommission of 2026-11-24).
11. **Documents of the first stretch:** four CHANGELOG entries; three lessons in `AGENTS.md`; the rows of the go-lint drain proof and number reconciliation ticked in `docs/todo/storage.md` and `TODO_LIST.md` (14,217 files, 98M at 01:50; a live writer exists); the corrected premise of the reclaim row; today's evidence on the tq-api lock row and the cvagent row of `docs/todo/services.md`; the test result on another session's two pool rows.
12. **The self-harvest of the 04:01 report** (04:05): three queue rows with their library rows, each present once: "pool-usb-recovery: a fixture test with a stubbed mount that answers 0 and mounts nothing" (queue 183, `docs/todo/storage.md` 403), "Runbook sections for the fixes of 2026-12-20: …" (queue 824, `docs/todo/services.md` 1480), "Run the collector's own VM test for the Hydra jobset-error series in a quiet window" (queue 825, library 1481). Gate rc=0, links rc=0. Written without the arrow between ask and library link, which the edit guard refuses in `TODO_LIST.md`.
13. **The second report's index row** and its addendum of 05:45 are in `docs/status/README.md`.

## b) PARTIALLY DONE

| Item                         | There                                                                                   | Open                                                                                                                                     | Size            |
| ---------------------------- | --------------------------------------------------------------------------------------- | ---------------------------------------------------------------------------------------------------------------------------------------- | --------------- |
| Deploy of the repairs        | two attempts of other sessions                                                          | both aborted in the battery (04:53, 05:53); generation 1077; the collector's repair, the recovery unit's repair and the list change wait | M               |
| The tree's evo-x2 evaluation | 20 lines removed from `modules/nixos/services/ai-meter.nix` at 06:24 by another session | evaluated by nobody I know of; my verdict is the failure at `544f05a8e`                                                                  | S               |
| `hydra-metrics.service`      | column repaired in tree                                                                 | dead every 5 minutes for 8 h 20 min; no Hydra gauge; the alert rule blind                                                                | S once deployed |
| My two last edits            | parsed                                                                                  | no evo-x2 evaluation; the selftests not run under their real names                                                                       | S               |
| `bank-sync-qonto-import`     | timer live, ownership repaired                                                          | the first run on the repaired unit at 07:19:40; the stamp must appear at `/mnt/pool/services/bank-sync/qonto-import/.import.sha256`      | S               |
| `go clean -cache` retries    | in tree since 1077                                                                      | not shown to have run (no line at 05:00)                                                                                                 | S               |
| Recovery unit                | VM test green                                                                           | the host's zero exit of `mount` is not reproduced in the VM; a stub fixture is queued                                                    | S               |
| Runbooks                     | lessons and changelog                                                                   | three sections unwritten (queued)                                                                                                        | S               |
| Pool                         | mounted, consumers up                                                                   | hand-made mount; the bridge still lies; the enclosure needs a power cut                                                                  | owner           |
| Queue files                  | my rows pass the gate                                                                   | `TODO_LIST.md` and `docs/todo/services.md` unformatted on other sessions' rows                                                           | S               |
| Worktrees                    | `wt4` served every proof                                                                | `wt` (`c5477f01d`), `wt3`, `wt4` under `~/.cache/deploy-2026-12-19-triage/` not removed                                                  | S               |

## c) NOT STARTED

1. The journals of the four units that failed since 04:00: `nix-optimise` (04:13), `inboxclean-backup` (05:00), `borgbackup-job-hetzner` (06:30), `system-health-metrics`.
2. `nix-gc.service` and `paperless-exporter.service` (seen at 03:44, still unread).
3. Why the 02:46:58 attempt's battery failed (535 lines; only its tail read).
4. The durable mount source of the pool; the power cut of the enclosure; `chmod 644` on the six DNS blocker files (three owner steps).
5. Hydra's `systemnix-evaluates` jobset: clears at the next mirror update and evaluation; the battery's Hydra probe FAILs on it until then.
6. The recovery script's fixture with a stubbed `mount`; the collector's VM test; the three runbook sections (all queued now).
7. An ordering of `tq-api` after `tq-serve` (existing rows).

## d) TOTALLY FUCKED UP

1. **Three defects of mine in the shared tree** (unchanged since the 04:01 report): the port literal `127.0.0.1:8126` in a fixture, which failed `script-port-audit` for every evo-x2 evaluation from 17:03:37 to 18:46:50 on 2026-12-20 (1 h 43 min) and still sits in Hydra's stored error; an apostrophe inside a `${var:-…}` default, which broke `scripts/post-deploy-check.sh` from 19:06 to 19:12; the column `jobset` in the collector series (the table's column is `name`), which kills `hydra-metrics.service` every five minutes since 22:14: **8 h 20 min at this report, the longest-lived damage of the session**, because no deploy has passed the battery since.
2. **The first port gate**: 41 false failures in another session's deploy of 21:36 on 2026-12-20.
3. **A stale live claim in my answer of 05:47:** I wrote that another session's forced deploy "has been in its configuration evaluation since 02:46:58" while it had already aborted at 04:53:48. I had pinned that state at 04:00 and repeated it 1 h 47 min later without a new read. The owner was asked a question (deploy under the storm) on a state that no longer existed.
4. **Two guessed check names** in the evaluation job of 03:47: `pool-recovery-metrics-selftest` and `port-gate-selftest` do not exist, so the two selftests I promised beside the evaluation did not run; a trap this repository wrote down on 2026-12-05.
5. **The pool outage of 2026-12-20, not mine:** 4 h 38 min without the pool; `pool-usb-recovery` said "recovered" twice over an unmounted pool (20:11:43, 23:07:30); nobody acted for 3 h 50 min.
6. **Live now:** `hydra-metrics` dead; the DNS blocker's dashboard at 503 and the health hub's one failing check the same cause; nine failed units, six of them unread by me; the I/O storm of the night stopped two deploys (one refused by the guard trip inside the hour).
7. **A reading of mine was wrong:** "pool 95.6 % full" at 23:08 on 2026-12-20; the pool is 31 % used and the check had read the root filesystem behind the empty mount point (the root reads 90 %).

## e) WHAT WE SHOULD IMPROVE, and the self-review

**Changes to make:**

1. A collector's SQL, a unit's command line and a script's assumptions are run against the real thing before the edit is left (the statement against the live database, once, read-only).
2. A deferred test is an undeployed change: when the one test that covers a change is put off, the change must not ride the next deploy unseen; name it in the commit until a gate exists.
3. An edit under `scripts/` or a check name is followed by one evaluation of the whole host and one `nix eval` of the check's attribute name.
4. A recovery unit asserts its outcome (`findmnt`), never an exit code; every oneshot named recover or repair gets a leg against the broken state it exists for.
5. A host-only behaviour needs a host-shaped fixture: the VM answers 32 where the host answers 0.
6. A live claim in an answer is read again in the minute it is written (my 05:47 mistake); a state pinned at 04:00 is not a state at 05:47.
7. A repair that waits for a deploy is in the first lines of every report until it is live, with its age.

**Self-review:**

- **What did I forget?** To re-read the deploy's state before my last answer; the real names of two checks; the three worktrees; the journals of six failed units; the runbooks; that "dead for N hours" is the number the owner needs first.
- **What is stupid that we do anyway?** A shared tree where an untested edit of one session stops every evaluation for all; a queue file whose edit guard refuses an arrow; a collector without a test that runs its statement against a schema.
- **What could I have done better?** The three one-command proofs before leaving each edit; start the pool recovery at 22:08 instead of 00:17; take the check names from `flake/parts/checks` instead of guessing them; re-pin before answering.
- **What can I still improve?** Evaluate HEAD once the tree evaluates; run the two selftests by their real names; remove the worktrees; write the three runbook sections.
- **Did I lie?** No. Two wrong claims are corrected: the pool's fullness (d 7) and the deploy "in flight" (d 3).
- **Ghost systems?** None new: `pool-usb-recovery` is wired to its failure; the attic names are gone.
- **Scope creep?** The pool recovery (inside the goal, outside the letter); the row corrections of other sessions' entries (listed in a 11 of the 04:01 report).
- **Did we remove something useful?** No.
- **Split brains?** The declared mount source and the live mount disagree until the next reboot; the pool outage is described in three places with the same facts.
- **Tests?** Two VM legs and a fixture added; the stub fixture and the collector's VM test are still missing.
- **Inherited claims re-verified?** The live claims were re-read from logs and the journal; "the ownership repair is in generation 1077" still rests on commit times.

## f) Next, ranked (40 items; "where" says where it lives)

| #  | Task                                                                                                                                              | Impact   | Effort | Category      | Where                                              |
| -- | ------------------------------------------------------------------------------------------------------------------------------------------------- | -------- | ------ | ------------- | -------------------------------------------------- |
| 1  | Evaluate the evo-x2 toplevel at HEAD (the ai-meter conflict removed at 06:24) from a clean worktree; one command, one verdict                     | Critical | S      | Bug           | this session                                       |
| 2  | If it evaluates: deploy from the clean worktree (unforced if the gates pass; forced only on the owner's word, question 2)                         | Critical | M      | Bug           | owner                                              |
| 3  | After that deploy: `hydra-metrics.service` without the `jobset` error, a fresh `hydra.prom`; `pool-usb-recovery`'s first run without atticd lines | Critical | S      | Bug           | this session                                       |
| 4  | Power-cut the disk enclosure; confirm real sizes in `/sys/block/*/size` and `ls /dev/disk/by-label/pool`                                          | Critical | S      | Hardware      | owner (question 1)                                 |
| 5  | Make the six DNS blocker files writable: ends the 503 and the hub's one failing check                                                             | High     | S      | Bug           | row `docs/todo/services.md` 26; owner (question 3) |
| 6  | Prove the first timer run of the repaired qonto unit at 07:19:40 (the stamp file, the unit's journal)                                             | High     | S      | Bug           | existing row                                       |
| 7  | Read why the 02:46:58 battery failed (535 lines): a failure that is mine gets fixed first                                                         | High     | S      | Bug           | this session                                       |
| 8  | Read the journals of `borgbackup-job-hetzner` (06:30), `inboxclean-backup` (05:00), `nix-optimise` (04:13), `system-health-metrics`               | High     | M      | Bug           | not harvested (cap); asked in question 2           |
| 9  | Triage `nix-gc.service` (boot) and `paperless-exporter.service` (01:36)                                                                           | High     | S      | Bug           | not harvested (cap); exporter rows exist           |
| 10 | Re-run `btrfs-verify-pool-backups.service` while the pool is mounted                                                                              | High     | S      | Bug           | none                                               |
| 11 | Order `tq-api` after `tq-serve`, or wait longer between its restarts (five locked starts at 00:50)                                                | High     | S      | Bug           | queue 1310, library 1342                           |
| 12 | A reboot with the repaired unit deployed proves the member fallback on the host; read the unit's journal at that boot                             | High     | S      | Bug           | rows 401 and 4222 of another session               |
| 13 | Run the two selftests by their real check names (take the names from `flake/parts/checks`)                                                        | Medium   | S      | Quality       | this session                                       |
| 14 | Run `checks.x86_64-linux.hydra` in a quiet window                                                                                                 | High     | M      | Quality       | queue 825                                          |
| 15 | The recovery script's fixture with a stubbed `mount`                                                                                              | High     | S      | Quality       | queue 183                                          |
| 16 | The three runbook sections                                                                                                                        | Medium   | S      | Documentation | queue 824                                          |
| 17 | Decide the pool's durable mount source                                                                                                            | Medium   | S      | Decision      | owner (question 1)                                 |
| 18 | Find why the bridge reports 130 PB after a hard power-off                                                                                         | Medium   | M      | Bug           | row 4222 (other session)                           |
| 19 | cvagent scan after its 05:54 run: does the extractor's quota let it pass                                                                          | Medium   | S      | Bug           | library 1464                                       |
| 20 | `indexer-web` projection lag after the outage: confirm it drains                                                                                  | Medium   | S      | Bug           | none seen                                          |
| 21 | `tq/dlq` 559 dead-lettered tasks                                                                                                                  | Medium   | M      | Bug           | existing pool rows                                 |
| 22 | `tq/projection` behind; no worker heartbeat in 10 minutes                                                                                         | Medium   | M      | Bug           | existing pool rows                                 |
| 23 | Root filesystem at 90 % (76 GB free)                                                                                                              | Medium   | M      | Cleanup       | `docs/todo/storage.md`                             |
| 24 | Whether `go clean -cache` logs its attempts; if not, one line per attempt                                                                         | Low      | S      | Quality       | this session                                       |
| 25 | Remove `wt`, `wt3`, `wt4` under `~/.cache/deploy-2026-12-19-triage/`                                                                              | Low      | S      | Cleanup       | this session                                       |
| 26 | `~/tmp/go-lint` regrows daily (14,217 files a day): move the writer's `GOLANGCI_LINT_CACHE` to the buildcache                                     | Low      | S      | Decision      | row 337                                            |
| 27 | Hydra's `systemnix-evaluates` error clears at the next mirror update; the battery's Hydra probe FAILs until then                                  | Low      | S      | Bug           | none                                               |
| 28 | The sops `removing secrets` line of the 23:35 log: read the activation script's source once                                                       | Low      | S      | Bug           | none                                               |
| 29 | The night's I/O storm: which units wrote; the guard tripped inside the hour before 05:53                                                          | Medium   | M      | Stability     | `docs/todo/stability.md` (other sessions)          |
| 30 | The health hub's disk check names the filesystem it read (a pool check that reads the root behind an empty mount point)                           | Medium   | S      | Bug           | idea                                               |
| 31 | A lint that every name in `pool-recovery.restartUnits` resolves to a unit                                                                         | Low      | S      | Quality       | idea                                               |
| 32 | The battery refuses a deploy while the collector's stamp is older than its budget, whatever its exit code                                         | Low      | S      | Quality       | idea                                               |
| 33 | The formatter over `TODO_LIST.md` and `docs/todo/services.md` (other sessions' rows)                                                              | Low      | S      | Cleanup       | none                                               |
| 34 | The live reports of `docs/status/` against the cadence gate (15 reports)                                                                          | Low      | M      | Documentation | docs-gates cadence                                 |
| 35 | The queue's intake cap hides small real failures behind "not harvested" (items 8 and 9)                                                           | Low      | S      | Process       | ROADMAP                                            |
| 36 | A test that runs a collector's statement against the schema it will meet                                                                          | Medium   | M      | Quality       | idea                                               |
| 37 | One place for the pool outage narrative (three now)                                                                                               | Low      | S      | Documentation | idea                                               |
| 38 | A shorter interrupt path for long sessions (nine resumes; one subagent report lost)                                                               | Low      | M      | Process       | ROADMAP                                            |
| 39 | Read the three timers' results of the morning (cvagent 05:54, qonto 07:19, gc done) and close their rows if they pass                             | Medium   | S      | Bug           | this session                                       |
| 40 | Tell the owner which failed units are his to fix by hand and which a deploy repairs                                                               | High     | S      | Communication | questions                                          |

**Harvest record.** No new row for this report: its direct follow-ups are the three rows harvested at 04:05 (items 14 to 16), existing rows (items 5, 6, 11, 12, 18 to 22, 26), this session's own open verifications (items 1, 3, 7, 13, 24, 25, 39) and three owner steps (questions). Deliberately not harvested: items 8 and 9 (the session's cap of three new rows is spent; they are named in section 1 and asked in question 2) and items 30 to 32, 35 to 38 (ideas for the ROADMAP, not bounded tasks).

## g) Questions I cannot answer myself

1. **The disk enclosure:** it still reports every disk as 130 PB; a SCSI rescan and a USB re-enumeration changed nothing. Will you power-cut it, and which mount source do you want durably: the by-label link with the unit's member fallback (the tree now), or a member path in the fstab?
2. **The next deploy:** both attempts of the night aborted before the switch, and the ai-meter conflict that stopped the evaluation was removed from `modules/nixos/services/ai-meter.nix` at 06:24 by another session, unevaluated. Do you want me to evaluate HEAD, deploy it from a clean worktree (forced only if you say so) and read the four units that failed since 04:00 on the way, or does the session that edits ai-meter own the deploy?
3. **The DNS blocker:** six files under `/var/lib/dnsblockd` have been read-only since an interactive command of 2026-12-16 21:12; that is the dashboard's 503 and the health hub's one failing check. May I run `sudo chmod 644` on them, or was that intended?
