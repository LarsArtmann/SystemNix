# `/banks` lists the two legal entities of the books since generation 1105: the fix landed upstream and here, the storm-time start outage is attributed to the weather and not to the file, and the owner's question shows that 19 of the 20 unassigned accounts sit under four profiles the books do not map — full status a to g with self-review

**Scope line.** Written at 18-34 on `907f9fa92` on the owner's request (a full
status update with a self-review, then wait). Covers one session, from the
evening of 2026-12-30 to 2026-12-31 18:34, cut by several compactions and
pauses: the task "fix it!?" after `https://banksync.home.lan/banks` showed one
`Unassigned` row under "Legal entities".

**Verified here** (each a command run this session; the time is the reading's):

- Production, 14:19 and 18:31: `bank-sync.service` active since 11:08:49
  (`systemctl show -p ActiveState -p ExecMainStartTimestamp -p NRestarts`),
  `NRestarts=7`; `/run/current-system/sw/bin/nixos-version --json` prints
  `configurationRevision 0474a4b52…`; `readlink -f` of the profile and of
  `/run/current-system` are equal (`system-1105-link`).
- The unit's command line carries the rendered entities file
  (`systemctl show -p ExecStart`, `--config /nix/store/8rdn6q50…-bank-sync.yaml`,
  307 bytes).
- `curl -s http://127.0.0.1:8097/partials/entities` lists
  `Artmann Holding GmbH` (holding, 3 accounts) and `Artmann Technologies GmbH`
  (operating, 5 accounts, 1 closed) beside `Unassigned` (20 accounts with no
  configured owner). `curl … https://banksync.home.lan/banks` answers 200
  (48 ms) at 14:19; `/health/ready` 200.
- The Gatus store (`sudo sqlite3 -readonly /var/lib/gatus/gatus.db`, table
  `endpoint_results`): the check "Bank-Sync Legal Entities" (endpoint 437) has
  94 results at 18:34, 89 of them passes; its five failures are
  `connection refused` from 10:48 to 11:08, the outage; last pass 17:33 UTC.
- Boot entry: `preferred` in `/boot/loader/loader.conf` names
  `nixos-907de27a…`, its file on disk is the `+3` shape (written 10:50:52), and
  that file's `init=` is the running store path; `diff -rq` of `/boot/loader`
  against the mirror prints nothing.
- The daemon since 11:09: 682 `balance synced` lines, 0 `ERROR`, 0 restarts
  (`journalctl -u bank-sync.service --since '2026-12-31 11:09'`).
- The outage: seven `bank-sync readiness gate: /health/ready did not answer 200
  within 90s` lines between 10:47:33 and 11:09:14, the daemon's own log silent
  between `encryption enabled` and the gate in each failed attempt; the same
  journal holds nine such failures between 06:58 and 07:20 on the previous
  binary, which carried no entities file; `git diff --stat e51d76ac..37b5feca`
  over the schema and migration files is empty.
- The frozen tree at `98ccb88a9` plus the change (byte-identical to `0474a4b52`,
  `cmp` on all 14 files): the evo-x2 toplevel evaluates; the checks
  `bank-sync-legal-entities`, `bank-sync-paperless`, `doc-counts`,
  `registry-matrix-drift`, `features-drift`, `statix`,
  `integration-manifest-shape-selftest` build rc=0; five mutations of the
  module each turn `bank-sync-legal-entities` red; the todo gate, the doc-link
  check and the scoped `nix fmt -- … --fail-on-change` pass.
- The whole-flake walk on that tree, 13:07 to 13:23
  (`nix flake check --no-build --all-systems --keep-going`): completed, rc=1,
  four failing checks (section b).
- Upstream: `37b5feca` is an ancestor of `origin/master` (`merge-base
  --is-ancestor`); the validator at that commit and at the tip accepts the
  kinds `operating` and `holding` only (`pkg/config/config.go:982`).
- The composition of the 20 unassigned accounts: `sudo sqlite3 -readonly` on
  the bank-sync database, `balances` joined to `profiles`, grouped by provider
  and profile type (18:2x).

**NOT verified here:**

- No whole-flake walk is green with this change. The walk ran once, named four
  failing checks, and was not repeated after three of them were built.
- No browser rendered `/banks`: the card's numbers were read from the fragment
  as text, the page only through its `data-bank-entity` markers.
- The new check was last built on the frozen tree, not on `907f9fa92` (the
  commits since touched documents only; `git diff --quiet 0474a4b52 HEAD` on
  the six non-document files prints nothing at 14:39).
- The second new failure of that deploy's battery, `Monitor365 API
  (localhost:3001)`, was not read.
- The cause of `checks.aarch64-darwin.post-crash-calm-gate-selftest` was not
  diagnosed beyond "it fails at `98ccb88a9` too".
- The cause of the storm-time start (what the daemon does in the 25 s to more
  than 90 s between its config line and `CQRS infrastructure initialized`) was
  not measured; the attribution rests on the comparison with the old binary.
- Nothing outside this task was researched, on the owner's instruction. The
  three files another session held uncommitted at 18:31 were not read.

## a) FULLY DONE

| What                                                                                                                                                                           | Where                                                                                                                                               | Evidence                                                                                                                                                                       |
| ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ | --------------------------------------------------------------------------------------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ |
| The upstream cause fixed: `bank-sync run` built its server without `server.WithEntities`, and the NixOS module had no option for a file-only `entities:` block                 | bank-sync `37b5feca` (`deploy/nixos/bank-sync.nix`, `cmd/bank-sync/run.go`, `server_wiring_test.go`, `flake.nix`, docs, ADR-024)                    | pushed; an ancestor of `origin/master`; the VM node `entities` and the eval legs were red on the unfixed command and green on the fixed one (read before the first compaction) |
| The lock floated to that commit (`e51d76ac` to `37b5feca`, twelve pinned nodes moved with it)                                                                                  | SystemNix `flake.lock` in `0474a4b52`                                                                                                               | `git show HEAD:flake.lock` prints the rev                                                                                                                                      |
| The two entities of the books declared, with the tripwire and the check                                                                                                        | `modules/nixos/services/bank-sync.nix`, `flake/parts/checks/bank-sync-guards.nix`, `flake.nix`, `tests/test-bank-sync-paperless.nix` in `0474a4b52` | five mutations red, clean green; built rc=0 on the frozen tree                                                                                                                 |
| The vendorHash shim of another session retired on both surfaces (the upstream flake of `37b5feca` carries the hash of its own tree)                                            | `modules/nixos/services/bank-sync.nix`, `systems/evo-x2.nix`                                                                                        | the toplevel evaluates and the deploy built                                                                                                                                    |
| Docs: CHANGELOG entry, the AGENTS rule, the runbook, the glossary section, the README and FEATURES stamps (386 to 387), the registry matrix row, the interval `[decision]` row | `0474a4b52`                                                                                                                                         | `doc-counts`, `registry-matrix-drift`, `features-drift` rc=0                                                                                                                   |
| The status lines brought to the live facts, and the storm-time start recorded                                                                                                  | `816533cee`, `82515a0cb`                                                                                                                            | `git log -- docs/services/bank-sync.md CHANGELOG.md`                                                                                                                           |
| Live and stable                                                                                                                                                                | generation 1105                                                                                                                                     | unit active since 11:08:49, 0 errors, 0 restarts, tripwire passing since 11:13                                                                                                 |
| Cleaned up                                                                                                                                                                     | four worktrees (`sn-wt`, `deploy-wt`, `base-wt`, `bs-wt`) and one stash                                                                             | `git worktree list` and `git stash list` hold none of them; the stash's ten files were all in the pushed fix                                                                   |

## b) PARTIALLY DONE

1. **The proof of the whole tree with this change.** The checks named above are
   green; the walk is not. It named `llama-mmproj`, `kaby-config` and
   `broadwell-netbird` with `path '…' is not valid` (the class AGENTS.md
   describes: a walk cannot restore the store paths its checks read), all
   three built rc=0 at 13:4x, and the walk was not run again. Remaining: one
   walk on a quiet box. Effort: S (one command, 17 minutes at 13:07).
2. **The declaration covers 8 of 28 accounts.** That is what the books map,
   and it is what prod shows (3 + 5 + 20). It is not what the profiles suggest:
   the owner's question of 18:0x showed that one more account belongs to a
   declared entity and eleven to owners the books do not name (section d, item
   1). Remaining: decisions of the owner (section g). Effort: S per entity
   once the books say so; M upstream for a natural person.
3. **The float stops at the fix.** Upstream's tip stood 77 commits further at
   the float (`afb84f15`, 08:51) and is `8f5a63eb` (16:05) now; production
   runs a commit that is not upstream's head. Remaining: the next lock wave
   with its own verification. Effort: M to L (a schema init and the `/banks`
   template are in that range).
4. **The deploy's exit 3.** `Bank-Sync (HTTPS)` was the tail of the outage and
   answers 200 since; `Monitor365 API (localhost:3001)` was new in that battery
   and is unread. Effort: S to read.
5. **The interval.** The module's comment promises 5 m, the daemon runs 15 m,
   the env var reaches no key: a `[decision]` row is queued, nothing changed.

## c) NOT STARTED

All of these are the task's natural follow-ups; none was begun.

1. The reverse check of the declaration: every account whose profile is a
   declared entity must be mapped. Not written, not queued as a check before
   this report.
2. An entity kind for a natural person upstream (`operating` and `holding` are
   the only two the validator accepts).
3. The readiness gate against a storm-time switch: 90 s gate, 3 min start
   budget, seven to nine restarts per switch into that weather, about 20
   minutes down each time.
4. The next lock wave to upstream's tip.
5. A startup line in bank-sync between the config and the CQRS
   infrastructure (25 s calm, more than 90 s in a storm, nothing logged).
6. `scripts/verify-deployment.sh` line 160: the Gatus probe calls
   `/api/v1/endpoints/status` with `-f`, and that route answers 401 here
   (`/api/v1/config` and `/health` answer 200) — a probe that cannot pass.
   Noticed while reading the check's state; not fixed.

## d) TOTALLY FUCKED UP

1. **I misdescribed the `Unassigned` row, and two committed sentences still
   do.** My close-out said the 20 unassigned accounts were the provider's own
   profile, out under the ruling of 2026-12-14. The books say only that the 8
   mapped ids belong to the two entities; they say nothing about the other 20.
   Read by profile, the 20 are: six accounts of the Mercury profile (whose
   name carries no entity), six of the owner's personal profile at Wise, seven
   of two Wise business profiles (5 and 2), and one Qonto account of Artmann
   Holding GmbH (balance `8342493570783497676`), an entity that IS declared.
   Severity: low on the page (every number is right and nothing is lost),
   medium on the documents: the CHANGELOG entry of `0474a4b52` reads "a
   provider's profile name stays out under the ruling of 2026-12-14, so its
   accounts stay Unassigned" and the runbook "so its accounts stay under
   `Unassigned` and that row is expected to remain", and both explain one of
   four groups. Root cause: I verified the mapping in one direction (the 8 ids
   of the books against the database) and framed the rest with the ruling I
   had in mind. Mitigation: both sentences corrected while this report was
   written (section f, item 1); the fourth books mapping is section f, item 2.
   Found only because the owner asked
   what became of two entities he expected on the page.
2. **A Qonto account of a declared entity sits under `Unassigned` since the
   feature went live, and did before under the single row.** The books map
   three balances to `artmann-holding`; the profile of Artmann Holding GmbH at
   Qonto holds a fourth. Severity: low (one account, EUR, type STANDARD, shown
   under the wrong heading). Root cause: the books' `source_mappings` (the
   owner's file, last changed 2026-12-04), not the declaration, which must
   equal the books. Whether it is an omission or on purpose is question 3.
3. **bank-sync was down 22 minutes on the switch that carried this change
   (10:46:54 to 11:09:14), and 20 minutes on the morning's switch (about 06:58
   to 07:20).** Not caused by the change (the old binary failed nine times
   the same way; no schema moved), but the class is standing and unfixed: a
   switch into an IO storm costs about 20 minutes of bank-sync and seven to
   nine failed starts. Severity: medium (a sync daemon with a 15-minute cycle;
   no data lost, the sync resumed). Root cause: unmeasured; the store's open
   takes longer than the gate under pressure (the runbook's `MemoryHigh`
   throttle class is a candidate). Mitigation: none; the deploy that carried
   it was forced by its operator against the pressure gate, which had refused
   correctly.
4. **The commit is not mine.** `0474a4b52` was committed at 10:26 by another
   hand (the daemon's queue was full; the message is hand-written) and the
   deploy at 10:37 was not run by me. Its content is byte-identical to the
   patch I had verified (14 files, `cmp`), so nothing unproven went live; the
   sequence I had planned (my own port, my own deploy from a frozen worktree)
   did not happen.
5. **Foreign reds on master, unchanged:** `checks.aarch64-darwin.post-crash-calm-gate-selftest`
   refuses to evaluate a Linux-only package on darwin (rc=1 at `98ccb88a9` and
   with the change), `deadnix` (three findings in `integration.nix`,
   `pkgs/television.nix`, `tests/test-storbi.nix`), `nix-import-lint` (three
   NIL005 in `platforms/nixos/broadwell/forgejo-runner.nix` and
   `platforms/nixos/rpi3/default.nix`). Every `--all-systems` walk is red
   until the first is fixed.

## e) WHAT WE SHOULD IMPROVE

1. **Verify a mapping in both directions, and state the composition of a
   remainder.** A "20 unassigned" that is explained by one of its four groups
   reads as complete and is not. Fix: whenever a count is reported as "the
   rest", group it by its natural key first (here: provider and profile), and
   write the groups down. Cost of not doing it: the owner had to ask.
2. **A tripwire for the reverse direction.** The check proves that every
   declared id exists and that the validator accepts the file; nothing proves
   that an account of a declared entity is never left out. Fix: a query or a
   Gatus pattern over `/banks` that fails while a balance whose profile name
   equals a declared entity's name sits under `Unassigned` (upstream knows
   both lists at runtime).
3. **A start contract that survives weather.** Units whose readiness depends
   on a store's open (bank-sync, and every unit with a 90 s gate) fail their
   gate in a storm and loop for 20 minutes. Fix candidates, to be measured:
   a gate of 150 to 240 s under a 3-minute budget, a startup line that names
   the step that takes the time, or a deploy that stops restarting a
   DB-backed unit while the pressure reading is in the extreme band.
4. **A log line between config and store.** 25 s calm and more than 90 s in a
   storm pass with nothing in the journal between `encryption enabled` and
   `CQRS infrastructure initialized`; one INFO line at the start and the end
   of the open would make every such failure legible in one read.
5. **Dead probes.** `scripts/verify-deployment.sh` asks a Gatus route that
   answers 401 with `-f`; a probe that cannot pass hides the state it stands
   for. Fix: read the store (as this report did) or drop the block.
6. **A lock float that stops short should carry its return path.** The
   CHANGELOG names the 77 commits; nothing queues the wave. Fix: a library row
   per wave that names what the range holds (here the schema init and the
   `/banks` template, which touch this very page).
7. **My session hygiene.** The work lost time to four compactions and to
   evaluations that ran 17 to 25 minutes under the storm; a smaller proof
   surface (the named checks) was the right call and should have been made
   earlier than the third interruption. And a report's remaining bucket should
   never be written from memory of a ruling: read the data again.

## f) Things to get done next

Ranked by impact. Impact: Critical, High, Medium, Low. Effort: S under 30 min,
M 30 min to 2 h, L over 2 h.

1. Correct the two sentences that explain `Unassigned` as one group (the
   runbook paragraph and a correcting CHANGELOG entry) with the four groups. —
   Medium, S, Documentation. **Done while this report was written** (the
   daemon's commits are named in the runbook's `git log`).
2. Books: map the Qonto account of Artmann Holding GmbH
   (`8342493570783497676`) or confirm it stays out; then the module list
   follows the books (3 becomes 4, `Unassigned` 20 becomes 19). — High, S,
   Bug. **Harvested** (library row, blocked on the owner).
3. Owner: which entity owns the six Mercury accounts; books, then module. —
   High, S, Feature. **Harvested** (library row, decision).
4. Owner and upstream: the owner's personal profile (six accounts) as a legal
   entity needs a third kind upstream (validator, template branch, tests),
   then a books entry and the declaration. — High, M, Feature. **Harvested**
   (library row, decision).
5. Owner: the two Wise business profiles (seven accounts) as entities, and
   whether a business profile's name may stand in this public tree (the
   validator refuses an entity without a name). — High, M, Feature.
   **Harvested** (library row, decision; the same row as item 3).
6. The reverse tripwire of item e2. — Medium, M, Quality. **Not harvested**:
   its shape depends on questions 1 and 2 (which entities exist) and on an
   upstream query that is not written; ROADMAP material until then.
7. One whole-flake walk on a quiet box after the three heals, and its result
   written down. — Medium, S, Quality. **Not harvested**: one command of the
   next session that touches the tree; no owner of its own.
8. Fix `checks.aarch64-darwin.post-crash-calm-gate-selftest` for darwin (a
   Linux-only package in a check offered to every system). — High, S, Bug.
   **Not harvested**: another session's check; named here for its owner.
9. The readiness gate against a storm-time switch (measure the open, then
   decide the gate's budget or a pressure-aware restart policy). — High, M,
   Stability. **Not harvested**: needs a measurement nobody has made; a
   stability-library row would be minted from a guess.
10. A startup INFO line in bank-sync around the store's open. — Medium, S,
    Quality (upstream). **Not harvested**: rides the next upstream change of
    `cmd/bank-sync`.
11. `scripts/verify-deployment.sh`: fix or drop the Gatus probe behind the
    401 route. — Low, S, Bug. **Harvested** (queue row 2).
12. Read `Monitor365 API (localhost:3001)`, new in the battery of the 10:37
    deploy. — Medium, S, Bug. **Not harvested**: one read, unknown owner.
13. The standing llama.cpp Embeddings and Reranker failures (standing in
    every battery of the day). — High, M, Bug. **Not harvested**: owned by the
    stability rows that exist.
14. The next lock wave to upstream's tip (now `8f5a63eb`: ADR-034, camt.053,
    the schema init, the `/banks` template) with eval and VM proof. — High, L,
    Feature. **Not harvested**: a wave is dispatched from the lock, not queued
    by a session that floated one input.
15. The interval decision (5 m or 15 m), the `[decision]` row already in the
    services library. — Medium, S, Feature. **Already in the library.**
16. Render `/banks` once in a headless browser and compare the card with the
    fragment. — Low, S, Quality. **Not harvested**: a check of this session's
    claim, done by whoever picks item 2.
17. The foreign `deadnix` and `nix-import-lint` findings. — Low, S, Cleanup.
    **Not harvested**: already carried by the tree checks that name them.
18. Teach the tripwire's pattern semantics with a negative leg (the mutation
    proved the registry carries the check, not that a missing entity fails
    it). — Medium, S, Quality. **Not harvested**: a row waits for an upstream
    fixture that can hide one entity.
19. Derive the module's list from the books instead of keeping two lists equal
    by hand (the books file is outside the repository and private, so this is
    a deploy-time comparison, not an eval-time read). — Medium, M, Quality.
    **Not harvested**: ROADMAP material until item 2 shows whether the books
    are the owner's intended source at all.
20. `docs/status/README.md`: this report's row sits above another session's
    uncommitted block at 18:31; whoever commits next carries both. — Low, S,
    Cleanup. **Nothing to harvest.**

## g) Questions

1. **Which legal entities should the page name beyond the two companies of the
   books?** You asked about a limited-liability company and about yourself as
   a natural person. Both are profiles at the same provider in bank-sync (five
   and six accounts), neither is in `~/books/journal.yaml`, and I cannot add to
   the books for you: is that file the source for this page, and should those
   two become entities there? For the company this also needs your ruling of
   2026-12-14 restated, because the validator refuses an entity without a
   name and that name is today "a business profile" in every file of this
   repository.
2. **Who owns the six Mercury accounts?** The profile is named after the
   provider; no document I may read says which entity they belong to.
3. **Is the Qonto account of Artmann Holding GmbH unmapped on purpose?** The
   books map three balances to the holding entity and that profile holds a
   fourth; if it is an omission I map it and the page shows 4, 5 and 19.

## Self-harvest

- Queue (`TODO_LIST.md`) and the services library: "verify-deployment: the
  Gatus probe reads a route that answers 401".
- Services library only: "the books map one Qonto balance of a declared entity
  to no owner" (`[blocked:user]`) and "which legal entities own the 19 other
  unassigned accounts, and may a business profile's name stand in the public
  tree" (`[decision]`).
- Deliberately not harvested: items 6 to 10 and 12 to 19 of section f, each
  with its reason in the list (another session's check, an unmade
  measurement, a wave, ROADMAP material, or a single read without an owner).

## Names

The profiles behind the 20 unassigned accounts are described by provider,
type and count. Their names were read from the bank-sync database and are "a
business profile" in every file of this repository (owner, 2026-12-14); the two
company names are the ones the tree declares.

## After the report (20:24 to 22:30, same session)

The owner repeated the standing instruction. These are the steps taken since,
in order, each verified before the next began.

1. **The file's name.** The report was renamed twice. The first rename (about
   18:45) held the auto-commit daemon off this tree from 18:52 to 19:17: its
   deletion guard refuses to sweep the deletion of a file it saw written
   within 30 minutes, and `git mv` is a deletion plus an addition
   (`pma-daemon/deletionguard.go`, default window 30 m, read from the source).
   The file went back under its committed name, and after the window it was
   renamed to the name it carries now; seven citations moved with it (the
   status index twice, the CHANGELOG entry, three library rows, one queue
   row) and no earlier name remains in the tree (`git grep`). The lesson is
   in `AGENTS.md`.
2. **Re-pinned.** Generation 1106 (`2ed5af376`) and 1107 (`4acd53062`) carry
   the same bank-sync input `37b5feca`; profile and running system agree.
   The unit is up since 11:09:14 without a restart. `/banks` read again at
   20:3x (raw HTTPS, 102,115 bytes) and at 00:27 (102,119 bytes): two entities
   and `Unassigned`. The lock moved after generation 1107 was built (bank-sync
   `ab43834f`, another session's wave of 21:54 and 22:05): a descendant of
   `37b5feca` that still carries the entities code (21 files at that
   revision), so the next deploy keeps the page. Five
   ERROR lines at 21:05 to 21:17 (`context deadline exceeded` on a scan and
   on three queries, among them the entities summaries of the patch stream)
   are storm-time reads of the kind the journal held 111 times in the seven
   days before the change.
3. **Where "(Natural Person)" comes from:** nowhere in bank-sync, its upstream
   repository or this tree; the books database holds the phrase only inside
   stored bank terms. It is the owner's own category for his personal
   profile. Question 1 stands.
4. **A whole-tree format run damaged 31 documents (found at 21:0x, not this
   session's run).** Daemon commit `01c4c8f4e` (20:26) carries a dprint run
   over 517 markdown files. Compared with its parent by word cores (runs of
   letters and digits), backtick counts and fence lines, 31 files lost about
   470 words or backticks or a fence: bare pipes inside code spans on table
   rows (the formatter ends the cell there and drops the overflow), two
   rows on one line, a wrapped paragraph running into a rule line (joined
   into a heading without spaces), and a fence inside a list item of
   `docs/agents/nix-flakes.md` whose broken jq block left 12 anchors dead,
   so `scripts/check-doc-links.sh` refused every hand commit. The 31 were
   restored from the commit's parent (no later commit had touched them and
   no file of the commit gained a word, so nothing of anyone's was left
   out), then repaired at those structures: 52 pipes escaped, two rows
   split, one blank line, the jq block made a standalone fence. Proof: each
   file equals its authored bytes in words and backticks, and
   `dprint fmt --config dprint.json --stdin md` on a copy now changes no
   word, backtick or fence in 28 of them (three keep every word and lose one
   list ordinal, a renumbering). My first escape dropped a closing backtick
   per span; the compare against the authored bytes caught it before
   anything was committed. Scripts and outputs under
   `~/tmp/banksync-legal-entities/` (`repair-format-damage.py`). Harvested:
   one row in the upstream library, library only (the queue holds ready rows;
   a push-gated row stays in its library); CHANGELOG entry; lesson in
   `AGENTS.md`.
5. **The storm starts, measured (section d, item 3).** Each of the seven
   failed starts ran its whole start budget and was killed at 180 s
   (`code=killed, status=9/KILL`, three minutes after `encryption enabled`):
   the store's open took more than three minutes in that weather, against
   25 s on the calm start that succeeded. A longer readiness gate alone
   under a 3-minute budget would have saved none of the seven. Written into
   the runbook paragraph.
6. **`Monitor365 API (localhost:3001)` (section f, item 12), read.** The
   10:37 battery read it during its restart in the storm (`/health`
   unreachable beside a 200 on the UI); the 18:32 and 20:35 batteries read
   it 200. The 21:06 and 21:50 deploys ended `code=1` with 2 failed each
   (other sessions'; their failures unread here).
7. **`scripts/verify-deployment.sh` (section f, item 11), fixed.** Liveness
   is `/health`; the certificate-expiration checks are counted from
   Gatus's store through `scripts/lib/gatus-store.sh`. The count reads the
   newest 30,000 results, and the window grows fourfold while they span less
   than two hours: measured on the live store at 22:15, two of the seven
   endpoints (`TLS Certificate Expiry`, `NetBird Relay`) write one result an
   hour and the whole stream runs 12,500 to 12,800 results an hour, so a
   fixed window would drop an hourly check as soon as the stream grew
   denser (an unreadable store warns by name, never as zero; a missing path
   is refused with its own code). `scripts/test-gatus-store.sh`: 16 checks,
   five mutations red (no join, no window clause, no widening, the
   comparison inverted, no path guard), a green control beside them;
   `checks.x86_64-linux.verify-deployment-gatus-selftest` built green in
   the sandbox twice. On the host the reader answered window 30000 and
   count 7 through `sudo -n` (the store is not readable as the primary
   user); that leg lives on the host alone, the sandbox fixtures are
   readable. The first probe of this reader on the host passed no store
   path and read the refusal as a dead reader: the second read the library
   again. The queue row is ticked in both surfaces.
   Reading the whole script on the host after that (12 passed, 2 warnings,
   0 failed) showed four more blind checks of the same class, fixed in the
   same pass: the hermes key, the bot token line and the fallback model were
   read with the caller's own eyes through a home of 0700 (installed since
   May, missing on every run of the primary user; a run as root reads them,
   which is why nobody saw it); the dashboards were counted at a v1 path
   that answers the frontend's HTML with 200 (0 on every run; the list is the
   v2 API on the SigNoz port, now read through
   `scripts/lib/signoz-dashboards-drift.sh`: 11 of 11 equal their files);
   and a webhook file no design writes was missed while that leg would have
   posted a test alert into Discord (an info line now; the validator posts
   nothing). The script read 7 passed, 6 warnings, 1 failed at the start of
   the pass. The selftest grew to 23 checks: eleven planted defects red
   beside a green control (the five of the library: no join, no window
   clause, no widening, the comparison inverted, no path guard).
8. **Not done in this pass.** The whole-flake walk (section b, item 1): the
   box was not quiet (20:27: load 34, IO PSI some avg10 33 % and full 14 %,
   six guard trips in the hour) and a full walk is the load class that rule
   names. The three questions of section g wait for the owner.

Nine checks that can see these files were built instead of the walk
(`nix-import-lint`, `journal-glob-lint`, `post-deploy-journal-reads-selftest`,
`precommit-shellcheck-leg-selftest`, `pre-deploy-port-gate-selftest`,
`port-guard-check`, `doc-counts`, `gatus-chronic-red-sql-selftest` and the
new check): eight green; `nix-import-lint` is red on three dangling
references to two sops files that exist nowhere (`forgejo-runner-broadwell`,
`netbird-rpi3`), carried since 2026-12-07 and 2026-12-16 by two open rows
(`Provision the two missing sops files`, `[blocked:user]`), not this pass's.
The TODO gate (rc 0), the link check and dprint on the edited documents are
green; the pinned formatter changed nothing in the four code files.

Self-harvest of this pass: the upstream library carries "buildflow:
`dprint-format --fix` compares each file's word cores before and after"
(`[blocked:push]`, library only: the queue's routing rule keeps a push-gated
row out of it); the Gatus-probe row is ticked in the queue and in the
services library; two findings went into rows that were open, in the queue
and in their libraries alike: the storm measurement into "Make the bank-sync
readiness gate storm-tolerant" (services) and the validator's dead Discord
leg into "SigNoz rule→Discord delivery E2E dry-fire" (monitoring). One row
was minted today and one closed.
