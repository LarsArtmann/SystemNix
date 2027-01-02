# SUPERB Pareto plan: the Wise statement import's downstream — two repairs live, one id law in the books, the seam visible, the statements durable

**Date:** 2027-01-02 06:35 CET (`date` CLI)
**Tree baseline:** SystemNix `master` at `7a88a20af`, 12 commits ahead of origin, one dirty path of another session (`AGENTS.md`); bank-sync `master` at `af65ec71`, 7 ahead of origin, with this task's two repairs `1af9a337` and `20106449` on origin; the journal repository 18 ahead of origin.
**Live baseline (read at 06:31):** generation 1111 (`627a28e62`, switched about 05:15) runs bank-sync `eb59f8dd`; the seam's Wise cycle still reads `published=19 failed=1` (06:18:28, balance 50739256); `/var/lib/nats` holds 655 MB; the root filesystem has 6.6 GB free (9.5 GB at 03:40: other sessions' work).
**Prior plans and reports read for Step 0:** this task's reports `docs/status/2027-01-01_15-24_…` (the import), `docs/status/2027-01-01_20-02_…` (the three findings, the four decisions, the repair order), `docs/status/2027-01-02_03-42_…` (the full status with the thirty next things); the library rows 1566 to 1572 of `docs/todo/services.md` and their queue row; bank-sync's `AGENTS/00-core.md` (the mesh seam law), `cmd/bank-sync/mesh.go`, `docs/runbooks/data-retention.md`; the runbooks `docs/services/bank-sync.md` ("What the import did downstream") and `docs/services/journal.md` ("Two delivery paths, one fact key"). No earlier plan in `docs/planning/` or `docs/brainstorming/` covers this task (the nine hits of the topic search are other tasks).

## Request

The owner asked, on the full status of 03:42 and its three open questions: find the 20 % that deliver 80 % of the result, the 4 % that deliver 64 %, the 1 % that deliver 51 %, and the other 20 % to reach 100 %; make a comprehensive plan of tasks of 30 to 100 minutes that includes every open item, sorted by importance, impact, effort and customer value; then break that plan into steps of at most 12 minutes; write it with its context into this file with an execution graph; commit and push. He added: do not verschlimmbessern this system.

## The result this plan buys, and how each part is measured

The outcome: every Wise statement row is in bank-sync's store once (done: 5,125 facts under 11 balances), it reaches the owner's books exactly once under one id law, a break anywhere on that path is seen within one deploy, nothing grows unbounded, and the statements and the store survive a lost disk. Five checks, each binary, with the share of the result it carries (my estimate):

| Check                   | True when                                                                                                                     | Share |
| ----------------------- | ----------------------------------------------------------------------------------------------------------------------------- | ----- |
| C1 seam complete        | every cycle reads `published=20 failed=0`, and the journal's log holds the first `mesh envelope ingested` of balance 50739256 | 30 %  |
| C3 one law in the books | 0 facts of the unchosen law, 0 double fee entries, every evidence link resolves                                               | 35 %  |
| C2 bounded              | the stream's ceiling is 1 GiB and `/var/lib/nats` grows by at most 5 MB a day                                                 | 15 %  |
| C4 visible              | a refused publish is on `/metrics` and fails the post-deploy battery within one deploy                                        | 10 %  |
| C5 durable              | the backup, the offsite Borg set and Paperless each have their owner's answer executed                                        | 10 %  |

## Step 1: the Pareto breakdown

**The 1 % (three moves, about 3 hours, one of them mine): about 45 % of the result.** One lock float (bank-sync at `20106449` or later), one configuration line (`services.nats.settings.max_payload = 16777216`), one deploy. It buys C2 and C1 together: the stream stops growing by every cycle (about 3 MB a day instead of 110, a ceiling of 1 GiB) and the books' main EUR account reaches the books again after a day and a half of being dropped on every cycle. The shares are honest rather than 51: the template's number is not reached by these three moves alone. Price: the owner's answer D1 (the line may go in the same deploy under A; under B or B2 the books come first) and his go-ahead for float and deploy.

**The 4 % (the 1 % plus one session in the books, about 8 hours): about 80 %.** The books under one law: a fresh backup, the unchosen law retired (under A: the 2,423 file facts waived and the 833 entries of 2026-12-30 and 12-31 reversed, which removes the 303 doubles), the 533 evidence links relinked, the 156 refused legs re-driven, the 1,690 exceptions closed, one read-only proof. It buys C3, the largest share: what the owner sees when he opens his books.

**The 20 % (about 8 hours more): about 90 %.** The seam can no longer fail in silence and the two paths can no longer drift: the publish metric in bank-sync, the post-deploy battery row, an alert, a contract test over the third path (`export wise-statement`) or its retirement as a path to the books, the same stream ceiling on the journal's side, a second deploy, one day of measurement. It buys C4 and keeps C1 and C3 true.

**The other 20 % (about 10 hours): the last 10 %.** C5 (the backup, the offsite Borg set, Paperless, the archive remainder: two QIF-only accounts and two profiles whose downloads are missing) and the hygiene that keeps the next task from tripping (a read of the stream's configuration, a growth metric, a liveness check of `journal-mesh`, a leased-commit helper in `scripts/`, bank-sync's red format check and its hook framework, the nine open doc items of the 15-24 report, the archive cadence of this task's three reports). Ten percent of the result for a third of the hours: the long tail, last on purpose.

## The gates only the owner opens

| Gate      | The question                                                                                                                                                                                                                                                                        | Unlocks                                      |
| --------- | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | -------------------------------------------- |
| D1        | the id law of a Wise fact in the books: A (the store is the only source: raw main ids, legs as `id@balance`; the file facts and their entries are retired; 533 links relinked), B (the file law everywhere: today's 2,070 raw facts and 414 entries reversed), B2 (split by origin) | T03 at once under A; T09 to T13; T17's shape |
| D2        | what the books reverse and who writes them (the owner, a journal session, or this session on his word), on a fresh backup                                                                                                                                                           | T08 to T13                                   |
| go        | float bank-sync and deploy evo-x2 (the deploy carries everything on bank-sync master, `af65ec71` included)                                                                                                                                                                          | T02, T04                                     |
| trio      | the 813 MB backup (trash or keep), the store into the offsite Borg set, the statement PDFs into Paperless                                                                                                                                                                           | T21                                          |
| remainder | the two QIF-only accounts and the two profiles without downloads                                                                                                                                                                                                                    | T22                                          |

My recommendation stands: D1 is A. The store is the book of record, the mesh is the live path, the replay drill and the dashboard read the store, and `export wise-statement` is a side door that put the history into the books a second time. Under B the mesh would have to qualify every id by balance and keep two field mappings for one row. Under B2 two truths stay for one row forever.

## Step 2: the comprehensive plan (27 tasks, 30 to 100 minutes each, sorted)

Columns: tier (1 to 4), who does it (me; owner; a journal session; me on his word), minutes (estimates under this box's load: a deploy's battery alone runs 45 to 60 minutes), impact (1 to 5: the share of the result it delivers or unlocks), effort (1 to 5), value (1 to 5: what the owner sees), after (the tasks it waits for), and the proof that it is done.

| #   | Task                                                                 | Tier | Who                                      | Min | Impact | Effort | Value | After         | Done when                                                                                                                       |
| --- | -------------------------------------------------------------------- | ---- | ---------------------------------------- | --- | ------ | ------ | ----- | ------------- | ------------------------------------------------------------------------------------------------------------------------------- |
| T01 | D1 answered                                                          | 1    | owner                                    | 0   | 5      | 0      | 5     | none          | A, B or B2 is written in the answer                                                                                             |
| T02 | Float bank-sync in SystemNix by the lock ritual                      | 1    | me                                       | 90  | 5      | 3      | 4     | go            | `flake.lock` names a rev at or after `20106449`; narHash, `verify-lock-float.sh` and the evo-x2 evaluation green                |
| T03 | `max_payload` 16 MiB with an eval contract                           | 1    | me                                       | 30  | 5      | 1      | 5     | T01, T02      | `journal-mesh.nix` sets it; a mutant of 1 MiB throws; parsed and evaluated                                                      |
| T04 | Deploy evo-x2 from a frozen worktree                                 | 1    | me                                       | 90  | 5      | 3      | 5     | T02, T03      | `deploy exited code=0` with its summary line; profile, boot entry and running system agree                                      |
| T05 | Post-deploy reads of the seam                                        | 1    | me                                       | 30  | 4      | 1      | 4     | T04           | `mesh stream bound`, `skipped=` and `failed=0` in the journal; the stream's ceiling is 1073741824; the first ingest of 50739256 |
| T06 | Runbooks, rows and CHANGELOG of the wave                             | 1    | me                                       | 30  | 2      | 1      | 2     | T05           | generation and time in both runbooks; row 1570 ticked with its queue twin                                                       |
| T07 | D2 answered                                                          | 2    | owner                                    | 0   | 5      | 0      | 5     | T01           | the law's set to reverse is named, and who writes                                                                               |
| T08 | Backup and the before-table of the books                             | 2    | me                                       | 30  | 4      | 1      | 3     | T07           | a fresh `journal.db` copy passes `integrity_check`; counts per law on paper                                                     |
| T09 | Retire the unchosen law in the books                                 | 2    | owner or journal session, me on his word | 90  | 5      | 4      | 5     | T08           | rehearsed on a copy first; live counts equal the plan's                                                                         |
| T10 | Relink the 533 evidence links                                        | 2    | as T09                                   | 60  | 3      | 3      | 4     | T09           | every link resolves; 0 dangling                                                                                                 |
| T11 | Re-drive the 156 refused legs, close the 1,690 exceptions            | 2    | as T09                                   | 45  | 3      | 3      | 3     | T09           | 0 `ingest.transaction_mutated`; each exception class closed with a reason                                                       |
| T12 | Prove one law, read-only                                             | 2    | me                                       | 30  | 4      | 2      | 4     | T10, T11      | 0 facts of the unchosen law; 0 double entries; the books' own check is green                                                    |
| T13 | Record the books' new state                                          | 2    | me                                       | 30  | 2      | 1      | 2     | T12           | rows 1567 and 1571 ticked with counts; runbook and CHANGELOG                                                                    |
| T14 | The publish metric in bank-sync                                      | 3    | me                                       | 90  | 4      | 3      | 3     | T06           | three counters and two gauges on `/metrics`; tests green; the battery green                                                     |
| T15 | The post-deploy battery row for `mesh publish failed`                | 3    | me                                       | 100 | 4      | 4      | 3     | T06           | the row fails a fixture with one failure and passes a clean one; built in the flake                                             |
| T16 | An alert on the seam                                                 | 3    | me                                       | 45  | 3      | 2      | 3     | T14           | a Gatus check or a SigNoz rule reads the metric; evaluated and built                                                            |
| T17 | A contract over the third path                                       | 3    | me                                       | 90  | 3      | 4      | 3     | T13           | `export wise-statement` and the mesh give one store row one id and one content, or the file path is refused for Wise under A    |
| T18 | The journal's stream ceiling                                         | 3    | me                                       | 30  | 2      | 1      | 1     | none          | the journal's create-only config declares `MaxBytes`; its tests green                                                           |
| T19 | The second deploy and its reads                                      | 3    | me                                       | 60  | 3      | 2      | 3     | T14, T15, T18 | the metric lines, the battery row PASS, the alert green                                                                         |
| T20 | The measurement day                                                  | 3    | me                                       | 30  | 2      | 1      | 2     | T19           | bytes per day under 5 MB; the figures in the runbook                                                                            |
| T21 | The owner's trio executed                                            | 4    | owner, me on his word                    | 100 | 2      | 3      | 3     | trio, T09     | the backup decision carried out; the store in the Borg set with a green mount audit; the PDFs consumed                          |
| T22 | The archive remainder                                                | 4    | owner, me                                | 45  | 1      | 2      | 2     | remainder     | row 1566 ticked or re-worded with the decision                                                                                  |
| T23 | A read of the stream's configuration, a growth metric, the watch row | 4    | me                                       | 45  | 1      | 2      | 1     | T20           | one documented read; a collector line; row 1572 ticked                                                                          |
| T24 | `journal-mesh` liveness and ingest freshness                         | 4    | me                                       | 45  | 2      | 2      | 2     | T19           | a check that was red during the 02:41 to 15:50 outage                                                                           |
| T25 | A leased-commit helper in `scripts/`                                 | 4    | me                                       | 90  | 1      | 3      | 1     | none          | subject check, index guard, deadman and marker trap in one script with a selftest                                               |
| T26 | bank-sync's hygiene routed                                           | 4    | owner                                    | 30  | 1      | 1      | 1     | none          | four notes with owners: the foreign format red, the hook framework, `checks.test` in a Hydra job, `autoPush`                    |
| T27 | The nine open doc items and the archive cadence                      | 4    | me                                       | 100 | 1      | 2      | 1     | T13           | items 26, 32, 28, 30, 31, 18, 27, 14 and 10 of the 15-24 report closed or re-worded; cadence read                               |

Total: 1,455 minutes, about 24 hours of work, of which about 6 hours wait on a deploy's battery or on the owner.

## Execution graph

```mermaid
flowchart TD
  subgraph G1["Tier 1, the 1 percent: about 45 percent of the result"]
    direction TB
    GO{"Owner: float and deploy go-ahead"}
    D1{"Owner D1: the id law, A recommended"}
    T02["T02 float bank-sync, the lock ritual, 90 min"]
    T03["T03 max_payload 16 MiB with an eval contract, 30 min"]
    T04["T04 deploy evo-x2, 90 min"]
    T05["T05 post-deploy reads, 30 min"]
    T06["T06 runbooks, rows, CHANGELOG, 30 min"]
  end
  GO --> T02
  T02 --> T04
  D1 -->|"A"| T03
  T03 --> T04
  T04 --> T05
  T05 --> T06
  subgraph G2["Tier 2, the 4 percent: to about 80 percent"]
    direction TB
    D2{"Owner D2: what the books reverse, and who writes"}
    T08["T08 backup and before-table, 30 min"]
    T09["T09 retire the unchosen law, 90 min"]
    T10["T10 relink 533 evidence links, 60 min"]
    T11["T11 re-drive 156 legs, 1,690 exceptions, 45 min"]
    T12["T12 prove one law, 30 min"]
    T13["T13 record, 30 min"]
  end
  D1 --> D2
  D2 --> T08
  T08 --> T09
  T09 --> T10
  T10 --> T11
  T11 --> T12
  T12 --> T13
  T09 -.->|"only under B or B2: the books first"| T03
  subgraph G3["Tier 3, the 20 percent: to about 90 percent"]
    direction TB
    T14["T14 bank-sync publish metric, 90 min"]
    T15["T15 post-deploy battery row, 100 min"]
    T16["T16 alert on the seam, 45 min"]
    T17["T17 contract over the third path, 90 min"]
    T18["T18 journal-side stream ceiling, 30 min"]
    T19["T19 second deploy and reads, 60 min"]
    T20["T20 measurement day, 30 min"]
  end
  T06 --> T14
  T14 --> T15
  T15 --> T16
  T13 --> T17
  T14 --> T19
  T15 --> T19
  T18 --> T19
  T19 --> T20
  subgraph G4["Tier 4, the other 20 percent: to 100 percent"]
    direction TB
    T21["T21 owner trio: backup, Borg, Paperless, 100 min"]
    T22["T22 archive remainder, 45 min"]
    T23["T23 stream read, growth metric, watch row, 45 min"]
    T24["T24 journal-mesh liveness check, 45 min"]
    T25["T25 leased-commit helper, 90 min"]
    T26["T26 bank-sync hygiene routed, 30 min"]
    T27["T27 nine doc items, archive cadence, 100 min"]
  end
  T09 --> T21
  T20 --> T23
  T20 --> T24
```

## Step 3: the fine breakdown (141 steps, at most 12 minutes each)

Every step names the proof of its own end. A step marked copy runs on a copy of `journal.db` under `~/.cache/`, never on the owner's books; a step marked lease commits under the daemon-pause marker with the deadman armed first (the 03-42 status report's section d lists what each skipped check cost).

### Tier 1

| Step   | What                                                                                                                                                       | Min | Done when                                                             |
| ------ | ---------------------------------------------------------------------------------------------------------------------------------------------------------- | --- | --------------------------------------------------------------------- |
| T02.01 | Reads before anything: `git status -sb` of both repositories, bank-sync's origin at or after `20106449`, SystemNix's lock still at `eb59f8dd`              | 3   | the three readings on paper                                           |
| T02.02 | At bank-sync's tip: `go test ./cmd/bank-sync/` and `nix flake check --no-build` (with `GOEXPERIMENT=jsonv2` on every Go command)                           | 10  | both rc 0, or the float waits and the red is named                    |
| T02.03 | A detached SystemNix worktree at HEAD (`git worktree add --detach`); `nix flake update bank-sync --refresh` there, never in the main tree                  | 6   | the worktree's lock shows the new rev                                 |
| T02.04 | `nix flake prefetch --json --refresh` of the input; the `narHash` compared with the lock's                                                                 | 6   | equal                                                                 |
| T02.05 | `scripts/verify-lock-float.sh` in the worktree                                                                                                             | 5   | rc 0                                                                  |
| T02.06 | The lock audit and the evo-x2 toplevel evaluation in the worktree (`nix eval --raw .#nixosConfigurations.evo-x2.config.system.build.toplevel.drvPath`)     | 10  | no twin error, a derivation path                                      |
| T02.07 | `nix build --no-link` of `inputs.bank-sync.packages.x86_64-linux.default` from the worktree                                                                | 10  | rc 0 (the package runs no Go tests: `doCheck = false`)                |
| T02.08 | Both files into the main tree in one batch; the same evaluation there                                                                                      | 8   | equal derivation path                                                 |
| T02.09 | Commit under the lease: pathspec `git add`, subject of at most 72 characters counted by the script, the shared index empty first                           | 10  | a labeled commit; the marker gone                                     |
| T02.10 | Read back: the lock's rev at HEAD, the `[ready]` row's state sentence                                                                                      | 5   | both name the new rev                                                 |
| T03.01 | `services.nats.settings.max_payload = 16777216` in `journal-mesh.nix`, a comment naming bank-sync's `meshMaxMsgSize` and the journal's `defaultMaxMsgSize` | 6   | in the file                                                           |
| T03.02 | An eval assertion beside it: the value is at least the 16 MiB both declare                                                                                 | 6   | `nix-instantiate --parse` and a module evaluation in the same command |
| T03.03 | A negative leg in `scripts/negative-test-lints.sh`: a mutant of 1 MiB throws the assertion                                                                 | 8   | the control green, the mutant red                                     |
| T03.04 | Commit under the lease                                                                                                                                     | 6   | labeled; marker gone                                                  |
| T04.01 | Entry reads: the quiescence probe, guard trips of the last hour, `df`, the running generation against its revision                                         | 5   | a green window named                                                  |
| T04.02 | A frozen worktree at the commit to deploy; staged-but-uncommitted paths applied with `git diff --cached` if any                                            | 6   | the worktree's HEAD is the commit                                     |
| T04.03 | The toplevel evaluation of the frozen tree                                                                                                                 | 8   | a derivation path                                                     |
| T04.04 | `nix run .#deploy` in the foreground shell: never a transient unit (its activation stops the user manager), never a background job                         | 12  | the pre-deploy battery started                                        |
| T04.05 | The battery's log read at the tail only after `deploy exited code=` (a holder means the log is still written)                                              | 12  | the code and the summary line                                         |
| T04.06 | The anchors: profile equals `readlink /run/current-system` equals the newest `system-N-link`; `✓ Boot-entry anchored` in the log                           | 5   | all three agree                                                       |
| T04.07 | The post-deploy battery's summary read: `PASS: N FAIL: M` with the standing-failure line                                                                   | 12  | M is 0, or each FAIL is named and older than the switch               |
| T05.01 | `journalctl -u bank-sync --since <switch>`: `mesh stream bound`, `mesh seam published` with `skipped=` and `failed=0`                                      | 6   | the lines exist                                                       |
| T05.02 | The stream's ceiling read from the file store's metadata with sudo (or a scratch program of twenty lines): `max_bytes` is 1073741824                       | 8   | the number                                                            |
| T05.03 | `journalctl -u journal-mesh --since <switch>`: the first `mesh envelope ingested` of balance 50739256                                                      | 6   | the line exists                                                       |
| T05.04 | `sudo du -sh /var/lib/nats` and the per-stream directory                                                                                                   | 4   | a first reading for T20                                               |
| T05.05 | The four readings into a scratch note for T06                                                                                                              | 3   | written                                                               |
| T06.01 | `docs/services/bank-sync.md`: the generation, the time, the readings                                                                                       | 10  | in the file                                                           |
| T06.02 | `docs/services/journal.md`: the first ingest and the law note                                                                                              | 6   | in the file                                                           |
| T06.03 | Row 1570 ticked by a one-line script (a queue row is one physical line), `bash scripts/check-todo-system.sh` quiet                                         | 6   | the gate silent                                                       |
| T06.04 | The CHANGELOG entry                                                                                                                                        | 5   | in the file                                                           |
| T06.05 | Commit under the lease                                                                                                                                     | 5   | labeled; marker gone                                                  |

### Tier 2

| Step   | What                                                                                                                                                             | Min | Done when                        |
| ------ | ---------------------------------------------------------------------------------------------------------------------------------------------------------------- | --- | -------------------------------- |
| T08.01 | A fresh copy of `journal.db` through SQLite's backup API into `~/books/backups/` with the time in its name; `PRAGMA integrity_check` on the copy; its byte count | 8   | `ok` and the count               |
| T08.02 | A read-only inventory: facts per law (qualified main ids against raw), entries per day, links whose target is a qualified id                                     | 8   | the before-table                 |
| T08.03 | The before-table into the scratch note and the runbook draft                                                                                                     | 8   | written                          |
| T09.01 | The journal's commands for waiving facts and reversing entries read in its help and runbook; a copy of the books as the rehearsal ground                         | 8   | the two commands named           |
| T09.02 | Rehearsal on the copy under A: waive the 2,423 file facts; reverse the 833 entries of 2026-12-30 and 12-31                                                       | 12  | the copy's counts                |
| T09.03 | The copy's counts against the plan: 0 qualified main facts, 0 entries of the two days, today's 414 intact                                                        | 5   | equal                            |
| T09.04 | The same two commands on the live books, once, with the owner's word                                                                                             | 12  | the live counts equal the copy's |
| T09.05 | The branch under B or B2: today's 414 entries reversed and the 2,070 raw facts waived instead                                                                    | 12  | the counts of that law           |
| T09.06 | The commands and the counts recorded                                                                                                                             | 5   | in the scratch note              |
| T10.01 | The 533 links listed read-only: document and the qualified fact id each points at                                                                                | 6   | a table of 533 rows              |
| T10.02 | Each qualified id mapped to its raw twin (the transaction id before the `@`, the balance after it)                                                               | 8   | every row has a twin or a reason |
| T10.03 | Rehearsal on the copy                                                                                                                                            | 10  | 0 dangling on the copy           |
| T10.04 | Applied to the live books; every link resolved again                                                                                                             | 10  | 0 dangling                       |
| T10.05 | Recorded                                                                                                                                                         | 4   | in the note                      |
| T11.01 | The 1,690 exceptions listed by code and stream, read-only                                                                                                        | 8   | the classes counted              |
| T11.02 | The 156 refused legs listed: ids and balances                                                                                                                    | 6   | a table                          |
| T11.03 | The journal's re-drive command run on the copy                                                                                                                   | 8   | the copy books them              |
| T11.04 | Applied live; the journal's log read for `ingest.transaction_mutated` since                                                                                      | 8   | 0                                |
| T11.05 | Each exception class closed or parked with its reason                                                                                                            | 8   | a reason per class               |
| T12.01 | One law: 0 facts of the unchosen law (read-only script, its pattern proven on a known row first)                                                                 | 8   | 0                                |
| T12.02 | No doubles: 0 pairs of one day, amount and fee kind                                                                                                              | 8   | 0                                |
| T12.03 | Links: 0 dangling                                                                                                                                                | 4   | 0                                |
| T12.04 | The books' own check (`journal doctor` or its current name)                                                                                                      | 6   | green                            |
| T13.01 | Rows 1567 and 1571 ticked with the counts, one-line script, the gate quiet                                                                                       | 8   | ticked                           |
| T13.02 | `docs/services/journal.md`: the law in force and the counts                                                                                                      | 8   | in the file                      |
| T13.03 | The CHANGELOG entry                                                                                                                                              | 5   | in the file                      |
| T13.04 | Commit under the lease                                                                                                                                           | 5   | labeled; marker gone             |

### Tier 3

| Step   | What                                                                                                                                                                                                   | Min | Done when                        |
| ------ | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ | --- | -------------------------------- |
| T14.01 | `internal/server/metrics.go`: three counters (`bank_sync_mesh_envelopes_published_total`, `skipped`, `failed`) and two gauges (`failed_last_cycle`, `last_cycle_timestamp_seconds`); `RecordMeshCycle` | 12  | compiles                         |
| T14.02 | The render lines with their help texts                                                                                                                                                                 | 8   | on `/metrics` of a scratch run   |
| T14.03 | `internal/server/metrics_test.go`: the five names in its list                                                                                                                                          | 8   | the test green                   |
| T14.04 | `cmd/bank-sync/mesh.go`: a tally interface on the publisher (nil in tests), fed at the summary point                                                                                                   | 12  | compiles                         |
| T14.05 | Wiring: `cmd/bank-sync/helpers.go` hands the registry to the publisher; `run.go`                                                                                                                       | 8   | the daemon publishes the lines   |
| T14.06 | A test with a fake tally: 19 published, 1 skipped, 1 failed land as 19, 1, 1                                                                                                                           | 12  | green                            |
| T14.07 | The battery: `gofumpt`, `go vet ./...`, the package tests, `-race` on the mesh tests, `cqrs-lint --strict .`, `nix flake check --no-build`, the package build                                          | 12  | every leg rc 0                   |
| T14.08 | `AGENTS/00-core.md` (the law) and the `CHANGELOG.md`                                                                                                                                                   | 6   | in both                          |
| T14.09 | Commit by the bank-sync ritual (detached worktree, explicit paths, `--no-verify` with the vulnix disclosure, fast-forward of master)                                                                   | 12  | on master; its ancestor check    |
| T15.01 | `scripts/post-deploy-check.sh` and `scripts/lib/smoke-fail-streaks.sh` read for the house pattern of a journal-reading row                                                                             | 8   | the pattern named                |
| T15.02 | `scripts/lib/bank-sync-mesh-seam.sh`: reads `journalctl -u bank-sync` since the switch, counts `mesh publish failed`, lists balance ids with `bytes` and `max_payload`                                 | 12  | runs by hand on the live journal |
| T15.03 | The numbered section wired into the battery, FAIL with the standing-failure logic                                                                                                                      | 8   | in the script                    |
| T15.04 | `scripts/test-post-deploy-bank-sync-mesh.sh`: a healthy journal, one failure, a silent journal                                                                                                         | 12  | three legs                       |
| T15.05 | The flake check wired in `flake/parts/checks/selftests.nix`                                                                                                                                            | 6   | `nix build` of it green          |
| T15.06 | `scripts/test-post-deploy-journal-reads.sh`: the capture is guarded (every `journalctl` capture sits in an `if` or is followed by a true-returning fallback)                                           | 4   | green                            |
| T15.07 | A runbook line in `docs/services/bank-sync.md`                                                                                                                                                         | 6   | in the file                      |
| T15.08 | `bash -n` and shellcheck in the sandbox shape (a copy of the script alone, cwd outside the repo)                                                                                                       | 6   | clean                            |
| T15.09 | Both checks built from the tree                                                                                                                                                                        | 10  | rc 0                             |
| T15.10 | Commit under the lease                                                                                                                                                                                 | 6   | labeled; marker gone             |
| T16.01 | A Gatus check on bank-sync's `/metrics` whose body must hold `bank_sync_mesh_failed_last_cycle 0` (or a SigNoz rule on the failed counter over 15 minutes)                                             | 10  | in the config                    |
| T16.02 | The check evaluated (`nix eval` of the gatus config) and shown red on a scratch metrics file with a 1                                                                                                  | 8   | both legs                        |
| T16.03 | Runbook line and commit under the lease                                                                                                                                                                | 8   | labeled                          |
| T17.01 | `export wise-statement` and `buildBalanceEnvelope` read side by side: where the id and the five fields part                                                                                            | 10  | the divergence named             |
| T17.02 | A test over one store row: the file export and the mesh give it one id and one content                                                                                                                 | 12  | written                          |
| T17.03 | On red, the decision written down: one content mapping for both (an ADR note), or under A the Wise file path refused by the journal's import with a reason                                             | 12  | decided                          |
| T17.04 | Implemented                                                                                                                                                                                            | 12  | the test green                   |
| T17.05 | The battery                                                                                                                                                                                            | 12  | every leg rc 0                   |
| T17.06 | AGENTS, CHANGELOG, ADR                                                                                                                                                                                 | 8   | in the files                     |
| T17.07 | Commit by the ritual                                                                                                                                                                                   | 6   | on master                        |
| T18.01 | The journal's `internal/mesh/mesh.go` at its `CreateStream`: `MaxBytes` of 1 GiB beside `MaxAge`                                                                                                       | 5   | in the file                      |
| T18.02 | A test asserting the created configuration                                                                                                                                                             | 8   | green                            |
| T18.03 | The journal repository's own battery                                                                                                                                                                   | 8   | rc 0                             |
| T18.04 | Commit by that repository's ritual                                                                                                                                                                     | 5   | on its master                    |
| T19.01 | Float both repositories by the lock ritual (T02's steps once more)                                                                                                                                     | 10  | the lock names both revs         |
| T19.02 | Deploy                                                                                                                                                                                                 | 12  | the battery started              |
| T19.03 | The log and the anchors read                                                                                                                                                                           | 12  | as T04.05 to T04.07              |
| T19.04 | The reads: the five metric lines on `/metrics`, the battery row PASS, the alert green                                                                                                                  | 8   | all three                        |
| T19.05 | Runbooks: the generation and the time                                                                                                                                                                  | 6   | in the files                     |
| T20.01 | The first reading of `/var/lib/nats` (t0)                                                                                                                                                              | 4   | written                          |
| T20.02 | The reading at t plus 6 hours                                                                                                                                                                          | 3   | written                          |
| T20.03 | The reading at t plus 24 hours                                                                                                                                                                         | 4   | under 5 MB a day                 |
| T20.04 | The stream's state: messages and bytes against the ceiling                                                                                                                                             | 5   | written                          |
| T20.05 | The figures into `docs/services/bank-sync.md`; the watch row 1572's figures corrected                                                                                                                  | 8   | in the file                      |

### Tier 4

| Step   | What                                                                                                                                                                       | Min | Done when                  |
| ------ | -------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | --- | -------------------------- |
| T21.01 | The owner's three answers                                                                                                                                                  | 5   | written                    |
| T21.02 | The 813 MB backup trashed (and purged by its full original path) or kept with a reason                                                                                     | 3   | done as answered           |
| T21.03 | The offsite Borg set: bank-sync's store path declared in `services.offsite-borg`, the mount audit green                                                                    | 10  | the evaluation green       |
| T21.04 | One dry run of the job; its file list read for the store's files                                                                                                           | 10  | the list names them        |
| T21.05 | The statement PDFs put where the documents pipeline reads them (or declined with a reason in the row)                                                                      | 10  | listed                     |
| T21.06 | The pipeline's run read; the documents found in Paperless (the API, a count)                                                                                               | 10  | the count                  |
| T21.07 | Row 1568 ticked or re-worded; commit under the lease                                                                                                                       | 10  | labeled                    |
| T22.01 | The owner's decision on the two QIF-only accounts                                                                                                                          | 5   | written                    |
| T22.02 | The two missing downloads arrive (the owner's download)                                                                                                                    | 0   | the two files              |
| T22.03 | `import wise-statement` for what arrived, with the dry run read first                                                                                                      | 10  | the store's new rows       |
| T22.04 | The store's counts read after, against the files' row counts                                                                                                               | 10  | equal                      |
| T22.05 | Row 1566 ticked or re-worded; commit                                                                                                                                       | 5   | labeled                    |
| T23.01 | One documented read of the stream's configuration: `natscli` in the system packages, or the file store's metadata with sudo, in the runbook                                | 12  | in the runbook             |
| T23.02 | A textfile collector line for the bytes under `/var/lib/nats`                                                                                                              | 12  | the metric on the exporter |
| T23.03 | A dashboard tile or a rule on that metric                                                                                                                                  | 10  | evaluated                  |
| T23.04 | Row 1572 ticked; commit under the lease                                                                                                                                    | 6   | labeled                    |
| T24.01 | A Gatus check on `journal-mesh`'s health and an ingest-freshness reading                                                                                                   | 12  | in the config              |
| T24.02 | Evaluated and built; shown red on a stopped scratch instance                                                                                                               | 8   | both legs                  |
| T24.03 | A runbook line in `docs/services/journal.md`                                                                                                                               | 6   | in the file                |
| T24.04 | Commit under the lease                                                                                                                                                     | 6   | labeled                    |
| T25.01 | CV's `scripts/tq-commit.sh` read for its shape                                                                                                                             | 8   | the shape named            |
| T25.02 | `scripts/tq-commit.sh` written: refuse a held marker, an empty index check, the subject's length, the deadman armed before the marker, the marker removed on every exit    | 12  | `bash -n` clean            |
| T25.03 | Its selftest in a detached worktree: a refused long subject, a refused shared index, a commit that lands, a deadman that fires                                             | 12  | four legs                  |
| T25.04 | Wired as a flake check                                                                                                                                                     | 6   | built                      |
| T25.05 | `docs/CONTRIBUTING.md` names it in place of the hand-rolled shape                                                                                                          | 8   | in the file                |
| T25.06 | Commit under the lease (through the script itself, its first real use)                                                                                                     | 6   | labeled                    |
| T26.01 | The four notes with owners: the foreign `checks.format` red on `internal/server/feed_pages.go`, the hook framework's 32 findings, `checks.test` in a Hydra job, `autoPush` | 10  | written                    |
| T26.02 | Each landed where its owner reads it (a row or a note in bank-sync)                                                                                                        | 10  | in place                   |
| T26.03 | Named in the answer to the owner                                                                                                                                           | 5   | said                       |
| T27.01 | On-go item 26 (the browser read)                                                                                                                                           | 8   | closed or re-worded        |
| T27.02 | On-go item 32 (MT940 and camt re-read)                                                                                                                                     | 8   | closed or re-worded        |
| T27.03 | On-go item 28 (the README)                                                                                                                                                 | 8   | closed or re-worded        |
| T27.04 | On-go item 30 (the start-time annotation)                                                                                                                                  | 8   | closed or re-worded        |
| T27.05 | On-go item 31 (the first-link rule row)                                                                                                                                    | 8   | closed or re-worded        |
| T27.06 | On-go item 18 (the data-ownership row)                                                                                                                                     | 8   | closed or re-worded        |
| T27.07 | On-go item 27 (the cadence sentence)                                                                                                                                       | 8   | closed or re-worded        |
| T27.08 | On-go item 14 (the "through" date text)                                                                                                                                    | 8   | closed or re-worded        |
| T27.09 | On-go item 10 (the fallback-read-rule test)                                                                                                                                | 8   | closed or re-worded        |
| T27.10 | The archive cadence of this task's three reports read (`docs-gates cadence`); the two older ones moved with their manifest rows when superseded                            | 6   | read                       |
| T27.11 | Commit under the lease                                                                                                                                                     | 6   | labeled                    |

## What this plan must not do (the guards against a well-meant repair)

1. `max_payload` is never raised before the float is live: alone it would write about 290 MB a day onto a root filesystem with 6.6 GB free and push about 2,500 facts under the raw law into books whose law is not decided.
2. The books are never written without a fresh backup and the answers to D1 and D2; no session books Wise fees until T13.
3. The float runs in a detached worktree with `nix flake update bank-sync --refresh`; a bare `nix flake lock` in the main tree is forbidden (the re-lock that undid the root nixpkgs on 2026-12-30).
4. A deploy runs in the foreground shell, never as a transient unit (its activation stops the user manager and with it the deploy) and never as a background job of the agent shell.
5. bank-sync is never pushed by this session unless the owner asks; its two repairs are on origin already.
6. No statement content, profile name, payee-shaped string or secret value reaches either repository: balance ids, counts and currencies only.
7. The foreign red of bank-sync's `checks.format` and the foreign dirty paths of other sessions are not touched.
8. The queue gets no new row from this plan (the intake rule allows three a session and asks for as many closed): every task above rides row 1569, 1570, 1571, 1572, 1566, 1567 or 1568, whose state sentences carry the plan's name.
9. Every rehearsal on the books runs on a copy under `~/.cache/`, and the scratch is trashed and purged at the end of the task.

## Step 0 errata (what the planning read corrected)

- The float's blocker is gone: bank-sync master was pushed in the night, `20106449` is on origin (it was 89 commits ahead at 21:51).
- Generation 1110 became 1111 at about 05:15; the bank-sync binary is still `eb59f8dd`, so nothing of this task is live.
- The status report of 03-42 quoted "1 % deliver 51 %": the three moves of tier 1 buy about 45 % by the table above; the plan says 45.
- The `[ready]` row's title still reads as if the `max_payload` naming in the WARN were open; it landed in `1af9a337` (the row's state sentence says so; the title stays because the queue row pairs with it).

## Harvest

Deliberately not harvested into `TODO_LIST.md`: no new row. The plan's tasks are the scope of seven existing rows (1566, 1567, 1568, 1569, 1570, 1571, 1572), whose queue twins pair by title; the state sentence of row 1569 names this plan. The four items no row names today (T17's contract, T18's journal-side ceiling, T23's metric and read, T24's liveness check, T25's helper) are recorded here and ride row 1569's next re-wording at its close-out, within the intake rule.

## Self-review

- Every open state this plan relies on was read at 06:31: the lock at `eb59f8dd`, no `max_payload` in `journal-mesh.nix`, no mesh metric in `internal/server/metrics.go`, no `mesh publish failed` row in `scripts/post-deploy-check.sh`, no `MaxBytes` in the journal's stream configuration, the seam's Wise cycle failing, the seven rows at 1566 to 1572.
- The minutes are estimates from this task's measured work (a docs commit's hook walk about 2 minutes; a battery of bank-sync about 10 minutes; a deploy's battery 45 to 60 minutes under load), not measurements of the tasks themselves.
- The shares of the five checks are my estimate, stated as one.
- Not read again for this plan: the books' counts (the 03-42 report's, with no entry recorded since 23:00) and the nine on-go items' current wording (T27 re-reads each before it edits).
