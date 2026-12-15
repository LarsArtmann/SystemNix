# Nix-declared state without a new dependency: the managed set with prune, the verified-API pin and a first-boot proof (Pareto plan, 24 tasks, 106 steps)

**Date:** 2026-12-15 06:15 CET (`date` CLI). **Tree:** HEAD `4c398290f` when the research for this plan ended (other sessions commit continuously).
**Request:** "Let's figure out what we should really do. 20% that deliver 80%, 4% that deliver 64%, 1% that deliver 51%. Comprehensive plan first (30 to 100 minute tasks), then a breakdown to tasks of at most 12 minutes. Write it with a mermaid execution graph to docs/planning. Commit, push."
**Outcome this plan buys:** this repository can revoke what Nix declared, and a provisioner's API contract is checked before a deploy, with no new dependency and no new failure mode. Source: the research report `docs/research/2026-12-14_the-state-nixos-wont-manage-applicability.html` and its status report of 2026-12-15 02:47.

**Scope.** Only the follow-up work of that session: the report's five findings, and the gaps it met in the tree. Not in scope: the ten NOW rows (root disk, keys in history, CI token, the 2026-11-07 block ruling, offsite Borg), which are incidents and owner steps and rank above everything here.

**What was read for this plan (all on 2026-12-15 between 04:26 and 06:10):**

- `TODO_LIST.md` NOW block and every open row matching the topics; `CHANGELOG.md` for the same terms; `ROADMAP.md` (no mention); `docs/planning/` file list (no plan on this topic exists).
- `modules/nixos/services/pocket-id.nix` lines 84 to 150, 298 to 408, 828 to 868 and its option lines; `flake/parts/checks/research-index.nix` in full; `.githooks/pre-commit` lines 548 to 566; `scripts/negative-test-lints.sh` lines 321 to 345 and its `warn_case` call sites; `tests/default.nix` lines 1 to 40; `tests/mock-sops.nix` lines 1 to 28; `tests/test-oauth2-proxy.nix` lines 1 to 30; `docs/agents/integration-registry.md` lines 20 to 25.
- `forgejo admin auth add-oauth --help` of the pinned binary (`forgejo-lts-15.0.12`): `--secret string`, no environment fallback shown.
- `/run/current-system/bin/switch-to-configuration`: a nine-line wrapper that execs a compiled binary, not the Python script of earlier nixpkgs.
- Push state: `git rev-list --count origin/master..master` = 2, `git ls-remote origin refs/heads/master` = `76a62f987`.

**Not verified:** box load and IO pressure at execution time (every VM test task below says how it stays safe); the SigNoz package attribute name (task T07 starts by finding it); whether the upstream `services.pocket-id` module starts in a VM without network (T09 is the proof); the hours are estimates.

## Step 0: what was already there (errata)

| Finding                                                                                                              | Consequence for this plan                                                                                                                                                                                                                                                                                                               |
| -------------------------------------------------------------------------------------------------------------------- | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `TODO_LIST.md:1637` (open, ready): force-sync the secret file after ANY client CREATE in the Pocket ID provisioner   | Adjacent to the managed set, same loop. It becomes T01 and runs first, so the managed set lands on a healed loop                                                                                                                                                                                                                        |
| `TODO_LIST.md:970` (open, ready): guard the pre-commit docs-only skip premise                                        | This IS the gap the research report named. The hook also drops `.md`, `.html` and `.txt` from the eval-relevant set (`.githooks/pre-commit` lines 553 to 557), so adding a `docs` path to the predicate alone would not close it. The plan adds a millisecond fast guard instead (T15) and the premise assertion the row asks for (T16) |
| `TODO_LIST.md:937` (open, ready): wire `dprint.json` into a gate or delete it                                        | Stays the owner's decision. The pipe guard (T17) protects against loss; it does not format                                                                                                                                                                                                                                              |
| `TODO_LIST.md:482` (done): the research-index check exists since 2026-11-14                                          | Nothing to mechanize. Only its negative legs are unconfirmed (T19)                                                                                                                                                                                                                                                                      |
| No row exists for the managed set, the `verifiedAgainst` pin, the first-boot VM test or the restart-trigger question | New work, planned here, not minted (see "Harvest")                                                                                                                                                                                                                                                                                      |
| Forgejo 15.0.12 shows no environment source for the OAuth secret                                                     | Finding 5 closes as a recorded decision (T14), not as a change                                                                                                                                                                                                                                                                          |
| The host runs Pocket ID 2.19.3 (running binary, read 2026-12-15 02:4x)                                               | The first-party Terraform provider 3.x is not for this host today. Watch item only                                                                                                                                                                                                                                                      |
| The deployed activator is a compiled binary                                                                          | The restart-trigger question (audit header against upstream behaviour) is settled by a VM test (T12), not by reading a script                                                                                                                                                                                                           |

## Step 1: Pareto breakdown

The total is about 36 hours. The percentages in the headings are the owner's framing; the hour share next to each heading is the measured one, so nobody reads "1%" as a count.

**The 1% that delivers 51% (one cluster, 4.5 of 36 hours): the record.**
Give `pocket-id-provision` a managed set: after every converge, write which clients Nix declared, list the live clients Nix did not declare, and delete one only when it is undeclared on two consecutive runs. Pocket ID is the identity every consumer depends on, it is the one provisioner with 16 declared clients, and this is the only convergence rule in the repository that nothing covers today (finding 1). Every later task reads the record this creates. Nothing here can delete on its first day: report mode ships first (T02), apply mode is opt-in (T03).

**The 4% that delivers 64% (two clusters more, 4.5 more hours): the pin.**
The two live outages were API-shape drift after a package bump (finding 2). One option per provisioner names the service version its routes were read against, and evaluation warns when the pinned package has moved (T06, T07), with a negative test that proves the warning fires (T08). The convergence class of each provisioner family becomes one declared table instead of a sentence in each script (T04).

**The 20% that delivers 80% (three clusters more, 15 more hours): the proof and the gates.**

- A first boot with a real Pocket ID in a VM, provisioner and one consumer through the DNS and OIDC gates (T09, T10, T11): the repository's proof standard, missing since 2026-08-02 (finding 3).
- The same managed set for Forgejo's auth sources, report mode (T05).
- Two gate gaps found on the way: an unindexed research report can pass a hand commit (T15, T16), and one raw pipe in a table cell costs 635 characters of memory (T17, T18).
- The restart-trigger question, settled by a VM test instead of two disagreeing comments (T12, T13).

**The other 80% of the effort for the last 20% of the result (12 more hours):**

- The `declarative-runtime` Forgejo pairing in a VM (T21): trigger-bound, never scheduled. Its provider does not cover push mirrors, the OAuth2 source or runners.
- A second VM slice that revives an `oauth2-proxy` variant (inside T10, only if the first slice is cheap).
- Decisions and owner steps (T14, T22, T23), the index check's negative legs (T19), docs and close-out (T20, T24).

## Step 2: comprehensive plan (24 tasks, 30 to 100 minutes each)

Sorted by importance, then impact, then customer value (fewer outages and less drift for the owner), then effort (low before high). "Gate" names what must pass before the next task starts.

| #   | Task                                                                                                                                            | Tier | Impact   | Effort  | Customer value                                               | Depends on            | Gate                                                          |
| --- | ----------------------------------------------------------------------------------------------------------------------------------------------- | ---- | -------- | ------- | ------------------------------------------------------------ | --------------------- | ------------------------------------------------------------- |
| T02 | Managed set, report mode, in `pocket-id-provision`: declared ids file, undeclared list, pending file, no delete                                 | 1%   | Critical | 90 min  | the first honest list of what Nix did not declare            | T01                   | script derivation builds; fixture lists the undeclared client |
| T03 | Prune mode `off`, `report`, `apply` as an option; apply deletes only after two confirming runs and removes the secret file                      | 1%   | Critical | 100 min | stale credentials stop outliving their declaration           | T02                   | fixtures for all four paths; assertion negative-tested        |
| T01 | Force-sync the secret file after any client CREATE (existing row `TODO_LIST.md:1637`)                                                           | 1%   | High     | 45 min  | no consumer crash-loops after a Pocket ID recovery           | none                  | fixture; both TODO surfaces ticked                            |
| T06 | `verifiedAgainst` option and evaluation warning for the Pocket ID provisioner                                                                   | 4%   | High     | 60 min  | the 2026-09-02 class is seen at eval, not after a deploy     | none                  | evo-x2 eval unchanged today                                   |
| T07 | The same for the SigNoz provisioner                                                                                                             | 4%   | High     | 60 min  | the 2026-11-12 class is seen at eval                         | none                  | evo-x2 eval unchanged today                                   |
| T08 | Negative tests for both warnings (`warn_case`, group `verifiedagainst`) with a silent control                                                   | 4%   | High     | 45 min  | the warning cannot go phantom-quiet                          | T06, T07              | `CASES=verifiedagainst` green                                 |
| T04 | One declared table of convergence classes per provisioner family, with an assertion for Pocket ID                                               | 4%   | Medium   | 60 min  | a rule is declared once, not written per script              | T03                   | assertion negative-tested                                     |
| T09 | VM test, slice 1: real upstream Pocket ID, the SystemNix module, mock sops, one client, its secret file                                         | 20%  | High     | 100 min | the OIDC chain is proven on a first boot, not after a deploy | T01                   | the test passes once                                          |
| T11 | Register the test in `tests/default.nix`, run it as a flake check under a runtime-bounded unit, read the log                                    | 20%  | High     | 45 min  | the proof runs on every flake check                          | T09                   | `nix build` of the check succeeds                             |
| T10 | VM test, slice 2: one consumer oneshot behind the OIDC gate, Pocket ID made slow on purpose                                                     | 20%  | High     | 60 min  | the gate is proven to wait                                   | T11                   | the test passes                                               |
| T15 | Fast guard `scripts/check-research-index.sh` (forward and reverse) with fixtures, called by the pre-commit hook when `docs/research/` is staged | 20%  | High     | 75 min  | an unindexed report cannot pass a hand commit                | none                  | selftest green; hook leg runs                                 |
| T16 | Premise assertion of row 970: a selftest leg that fails when a check reads a `docs` directory that is not on a declared list                    | 20%  | High     | 45 min  | the skip premise breaks loudly next time                     | T15                   | negative leg fails as intended                                |
| T17 | Pipe guard `scripts/check-md-table-pipes.sh` plus its fixture and a hook leg for staged markdown                                                | 20%  | High     | 60 min  | the formatter can no longer eat a table cell unnoticed       | none                  | the 3-column fixture is flagged                               |
| T12 | VM test: does a plain switch re-run an active oneshot whose restart triggers changed?                                                           | 20%  | Medium   | 75 min  | one true sentence replaces two disagreeing comments          | none                  | the test passes                                               |
| T13 | Write the answer into the audit header and `docs/agents/systemd.md`                                                                             | 20%  | Medium   | 30 min  | no session is misled by the header                           | T12                   | docs link gate green                                          |
| T05 | Managed set, report mode, for Forgejo auth sources in `forgejo-oidc-setup`                                                                      | 20%  | Medium   | 90 min  | the same record for the second OIDC writer                   | T03, T11              | fixture lists an undeclared auth source                       |
| T14 | Decision record for the OAuth secret on the Forgejo command line                                                                                | tail | Medium   | 30 min  | the exposure is a written choice, not an accident            | none                  | owner ruling                                                  |
| T19 | Read the `research-index` negative legs; add the missing direction                                                                              | tail | Low      | 30 min  | the index check is proven to fail                            | none                  | legs green                                                    |
| T18 | Escape remaining pipes inside code spans in the three big markdown files; format lines 71 to 77 of `AGENTS.md` on a proven-neutral copy         | tail | Low      | 30 min  | one less loss trap                                           | T17                   | guard prints nothing                                          |
| T20 | Dated note in the research report (live Pocket ID version) and the managed-set section of `docs/services/pocket-id.md`                          | tail | Low      | 30 min  | the next session reads current truth                         | T03                   | link gate green                                               |
| T22 | Draft the watch and decision rows (Pocket ID v3, tree-wide format, Forgejo secret) for the owner's ruling                                       | tail | Low      | 30 min  | nothing is lost between report and queue                     | none                  | owner ruling                                                  |
| T23 | Owner step: count the live Pocket ID clients no module declares (command in this plan; the key never enters a command line)                     | tail | Medium   | 15 min  | the report's open question gets a number                     | none                  | owner                                                         |
| T24 | Close-out: CHANGELOG entry, status report, harvest decision, trash the scratch directory                                                        | tail | Low      | 30 min  | the work is findable                                         | T02 to T20            | TODO gate green                                               |
| T21 | `declarative-runtime` Forgejo pairing in a scratch VM, first slice                                                                              | tail | Low      | 100 min | a measured answer instead of a guess                         | a trigger (see below) | never before the 20% tier                                     |

## Step 3: detailed breakdown (106 steps, at most 12 minutes each)

Steps are in parent order, which is the importance order of step 2; inside a parent they run top to bottom. "Check" is what proves the step.

| Step   | What to do                                                                                                                                                              | Min | Check                           |
| ------ | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------- | --- | ------------------------------- |
| T02.1  | Read `pocket-id.nix` lines 84 to 150 and 298 to 403; note the list call at line 305 and the loop end at line 403                                                        | 8   | notes name both lines           |
| T02.2  | Define a state directory next to `clientSecretsDir` (line 29) and create it in the script after line 101                                                                | 8   | script derivation builds        |
| T02.3  | Write the declared ids file after the loop: every `clientId` of the Nix list, sorted, one per line                                                                      | 10  | file equals the Nix list        |
| T02.4  | Fetch the live client list with the existing call (line 305)                                                                                                            | 8   | jq prints the ids               |
| T02.5  | Compute undeclared ids (live minus declared) and print one "would revoke" line per id                                                                                   | 12  | journal shows the lines         |
| T02.6  | Write the pending file: the ids undeclared in this run                                                                                                                  | 8   | file exists, sorted             |
| T02.7  | Build the script derivation so shellcheck runs on it                                                                                                                    | 10  | `nix build` rc 0                |
| T02.8  | Fixture with a curl stub: declared A and B, live A, B, C: C is listed, nothing is deleted                                                                               | 12  | fixture output                  |
| T02.9  | Run the fixture twice: the pending file holds C both times                                                                                                              | 8   | `cmp` of both files             |
| T03.1  | Add option `pruneMode` with values `off`, `report`, `apply`, default `off`, with a description                                                                          | 10  | `nix eval` prints the default   |
| T03.2  | Gate the report block on a mode other than `off`                                                                                                                        | 6   | mode `off` writes nothing       |
| T03.3  | Apply branch: delete an id only if it was in the pending file before this run and is still undeclared                                                                   | 12  | fixture, below                  |
| T03.4  | Remove the secret file of a deleted client and log both actions                                                                                                         | 10  | fixture                         |
| T03.5  | Rewrite the pending file after the apply branch                                                                                                                         | 6   | fixture                         |
| T03.6  | Fixture: C undeclared on run 1 and run 2: deleted on run 2                                                                                                              | 12  | stub records one DELETE         |
| T03.7  | Fixture: C undeclared on run 1, declared again on run 2: kept, pending empty                                                                                            | 8   | stub records no DELETE          |
| T03.8  | Fixture: mode `off`: no list call, no files                                                                                                                             | 8   | stub records only the old calls |
| T03.9  | Assertion: `apply` requires `provision.enable`                                                                                                                          | 6   | eval throws without it          |
| T03.10 | Render the script in both modes and check that only `apply` contains the delete call                                                                                    | 10  | `grep -c` is 0 and 1            |
| T03.11 | Negative leg for the assertion in `scripts/negative-test-lints.sh`                                                                                                      | 12  | leg fails without the assertion |
| T04.1  | Write `lib/provisioner-convergence.nix`: the six classes and their provisioners as one attribute set                                                                    | 12  | file evaluates                  |
| T04.2  | Assertion: the Pocket ID entry must agree with `pruneMode`                                                                                                              | 10  | eval throws on disagreement     |
| T04.3  | Table in `docs/agents/integration-registry.md`, linked from step 8                                                                                                      | 12  | link gate green                 |
| T04.4  | Negative leg for the assertion                                                                                                                                          | 10  | leg green                       |
| T01.1  | Read lines 321 to 366 and the text of row 1637                                                                                                                          | 8   | notes agree                     |
| T01.2  | After a CREATE (the path at line 314), remove a stale secret file so the generate block runs                                                                            | 10  | diff is two lines               |
| T01.3  | Fixture: file present, client re-created: file rewritten with the new value                                                                                             | 12  | fixture output                  |
| T01.4  | Tick row 1637 in `TODO_LIST.md` and `docs/todo/services.md` in one command                                                                                              | 10  | gate green                      |
| T06.1  | Evaluate the package version expression once; expect 2.19.3                                                                                                             | 8   | printed                         |
| T06.2  | Add option `verifiedAgainst`, type string, default that version                                                                                                         | 10  | eval prints it                  |
| T06.3  | Add the evaluation warning when the two differ, naming the routes to read again                                                                                         | 10  | text present                    |
| T06.4  | Evaluate `config.warnings` of evo-x2: unchanged today                                                                                                                   | 8   | no new line                     |
| T07.1  | Find the package attribute the SigNoz units run                                                                                                                         | 10  | eval prints a version           |
| T07.2  | Add the option and the warning in the SigNoz module                                                                                                                     | 12  | as T06                          |
| T07.3  | Evaluate `config.warnings` of evo-x2: unchanged today                                                                                                                   | 10  | no new line                     |
| T08.1  | Read the `warn_case` definition (line 330) and its call sites (793, 892)                                                                                                | 6   | notes                           |
| T08.2  | Add group `verifiedagainst`: a changed pin must produce the warning                                                                                                     | 12  | leg green                       |
| T08.3  | Control leg: the untouched tree must produce no such warning                                                                                                            | 10  | leg green                       |
| T08.4  | Run `CASES=verifiedagainst scripts/negative-test-lints.sh`                                                                                                              | 12  | rc 0                            |
| T09.1  | Read `tests/default.nix`, `tests/mock-sops.nix` and one small existing test                                                                                             | 10  | notes                           |
| T09.2  | New test file: one node, upstream `services.pocket-id`, the SystemNix module, the sops mock                                                                             | 12  | file evaluates                  |
| T09.3  | Static API key: a mock secret file with a fixed test value                                                                                                              | 12  | key visible in the VM           |
| T09.4  | Provision options: one confidential client                                                                                                                              | 8   | eval of the node                |
| T09.5  | Test script: wait for the service, wait for the provisioner, assert the secret file                                                                                     | 12  | eval of the test                |
| T09.6  | Evaluate the test's derivation path (no build)                                                                                                                          | 10  | a store path prints             |
| T09.7  | Build and run once under `systemd-run --user` with a log file                                                                                                           | 12  | log read                        |
| T09.8  | Fix and run again (budget: two rounds)                                                                                                                                  | 12  | test passes                     |
| T11.1  | Register the test in `tests/default.nix`                                                                                                                                | 6   | name appears in the check list  |
| T11.2  | Confirm the check name the flake gives it                                                                                                                               | 6   | `nix eval` lists it             |
| T11.3  | Build the check under a unit with a runtime limit and a log                                                                                                             | 12  | rc 0                            |
| T11.4  | Read the log and write the run time into the plan's errata                                                                                                              | 6   | note                            |
| T10.1  | Add a consumer oneshot that uses the OIDC gate                                                                                                                          | 10  | eval                            |
| T10.2  | Make Pocket ID slow on purpose (`preStart` sleep)                                                                                                                       | 8   | service starts late             |
| T10.3  | Assert the consumer starts only after the provisioner                                                                                                                   | 10  | test passes                     |
| T10.4  | Run as a flake check                                                                                                                                                    | 12  | rc 0                            |
| T15.1  | Read `flake/parts/checks/research-index.nix` in full                                                                                                                    | 6   | notes                           |
| T15.2  | Script: forward check (every file named in the README)                                                                                                                  | 12  | fails on a fixture              |
| T15.3  | Script: reverse check (every relative link resolves)                                                                                                                    | 12  | fails on a fixture              |
| T15.4  | Fixtures under `tests/fixtures/research-index/`                                                                                                                         | 10  | four cases                      |
| T15.5  | Selftest script that runs the four cases                                                                                                                                | 10  | rc 0                            |
| T15.6  | Hook leg: run the script when a staged path starts with `docs/research/`                                                                                                | 10  | hook output                     |
| T15.7  | Prove the leg in a detached worktree commit with a report missing its row                                                                                               | 12  | commit refused                  |
| T16.1  | Read `scripts/test-precommit-eval-skip.sh`                                                                                                                              | 8   | notes                           |
| T16.2  | Add a declared list of check directories that read `docs`, next to the predicate                                                                                        | 10  | file parses                     |
| T16.3  | Assertion in the selftest: every `flake/parts/checks/*.nix` that reads a `docs` path must be on that list                                                               | 12  | green on today's tree           |
| T16.4  | Negative leg: a temporary check reading an unlisted `docs` path fails the selftest                                                                                      | 10  | fails as intended               |
| T17.1  | Script: list table rows that carry an unescaped pipe inside a code span                                                                                                 | 12  | flags the fixture               |
| T17.2  | Fixture: the three-column table of 2026-12-14                                                                                                                           | 6   | one row flagged                 |
| T17.3  | Selftest                                                                                                                                                                | 10  | rc 0                            |
| T17.4  | Hook leg for staged `.md` files                                                                                                                                         | 10  | hook output                     |
| T17.5  | Run it on `AGENTS.md`, `README.md`, `TODO_LIST.md`                                                                                                                      | 6   | list written into T18           |
| T12.1  | Read `tests/test-deploy-restart-audit.nix` for the harness pattern                                                                                                      | 8   | notes                           |
| T12.2  | Node: a oneshot with `RemainAfterExit` and a restart trigger; a specialisation changes the trigger                                                                      | 12  | eval                            |
| T12.3  | Test script: switch to the specialisation, count the unit's runs through a marker file                                                                                  | 12  | eval                            |
| T12.4  | Run                                                                                                                                                                     | 12  | result                          |
| T12.5  | Run the same with a plain `nixos-rebuild switch` shape if the first is unclear                                                                                          | 10  | result                          |
| T13.1  | Write the result into the audit header (or the module comment, whichever is wrong)                                                                                      | 10  | diff                            |
| T13.2  | One paragraph in `docs/agents/systemd.md`                                                                                                                               | 10  | link gate                       |
| T13.3  | CHANGELOG entry                                                                                                                                                         | 6   | gate green                      |
| T05.1  | Read `oidcSetupScript` (`_forgejo-scripts.nix` lines 2714 to 2777)                                                                                                      | 8   | notes                           |
| T05.2  | List the live auth sources by name                                                                                                                                      | 10  | output                          |
| T05.3  | Compute undeclared sources; print "would revoke" lines; no delete                                                                                                       | 12  | journal                         |
| T05.4  | Fixture with a stubbed CLI                                                                                                                                              | 12  | fixture output                  |
| T05.5  | Build the script derivation and evaluate the unit                                                                                                                       | 10  | rc 0                            |
| T14.1  | Decision record in `docs/services/forgejo.md`: what the help shows, the two options, the owner question                                                                 | 12  | link gate                       |
| T14.2  | Owner ruling (asked once, in the close-out)                                                                                                                             | 4   | answer                          |
| T19.1  | Read the `research-index` legs in `scripts/negative-test-lints.sh`                                                                                                      | 8   | list of directions              |
| T19.2  | Add the missing direction                                                                                                                                               | 10  | leg green                       |
| T19.3  | Run the group                                                                                                                                                           | 6   | rc 0                            |
| T18.1  | Escape every row the guard listed in T17.5                                                                                                                              | 10  | guard prints nothing            |
| T18.2  | Format `AGENTS.md` on a copy; compare word multisets; write it back only when equal                                                                                     | 10  | zero difference                 |
| T20.1  | Dated appendix note in the research report: live Pocket ID 2.19.3, read 2026-12-15                                                                                      | 6   | lint and citation check         |
| T20.2  | Managed-set section in `docs/services/pocket-id.md`                                                                                                                     | 12  | link gate                       |
| T20.3  | Point `integration-registry.md` step 8 at it                                                                                                                            | 6   | link gate                       |
| T22.1  | Draft the three rows in the plan's "Harvest" section                                                                                                                    | 10  | text                            |
| T22.2  | Ask for the ruling in the close-out                                                                                                                                     | 4   | answer                          |
| T23.1  | Owner runs the prepared count on the host (the key stays in a shell variable)                                                                                           | 5   | a number                        |
| T23.2  | Write the number into the status report and next to the research report's open item                                                                                     | 6   | note                            |
| T24.1  | CHANGELOG entry for everything shipped                                                                                                                                  | 12  | gate green                      |
| T24.2  | Status report with scope line                                                                                                                                           | 12  | written                         |
| T24.3  | Harvest decision recorded; scratch directory trashed                                                                                                                    | 6   | `ls` fails                      |
| T21.1  | Only on a trigger: the canonical repository list outgrows the hand list, a second host needs the same repositories, or the provider gains the missing Forgejo resources | 5   | trigger named                   |
| T21.2  | Detached worktree; add the input unpinned; evaluate the pairing for one VM node                                                                                         | 12  | eval                            |
| T21.3  | VM: first boot, read the state file and the journal                                                                                                                     | 12  | log                             |
| T21.4  | Measure: time to ready, store size, one provider bump                                                                                                                   | 12  | numbers                         |
| T21.5  | Write the verdict next to the research report; nothing joins the tree                                                                                                   | 12  | note                            |

## Execution graph

```mermaid
flowchart LR
  classDef tier1 fill:#fde68a,stroke:#92400e,color:#1c1917
  classDef tier2 fill:#bfdbfe,stroke:#1e40af,color:#1c1917
  classDef tier3 fill:#bbf7d0,stroke:#166534,color:#1c1917
  classDef tail fill:#e7e5e4,stroke:#57534e,color:#1c1917
  classDef owner fill:#fbcfe8,stroke:#9d174d,color:#1c1917
  subgraph G1["1 percent tier, the record, about 4.5 hours"]
    T02["T02 managed set, report mode"]
    T03["T03 prune after two confirming runs"]
  end
  subgraph G2["4 percent tier, the pin, about 4.5 hours"]
    T04["T04 convergence classes"]
    T06["T06 verifiedAgainst, Pocket ID"]
    T07["T07 verifiedAgainst, SigNoz"]
    T08["T08 warning negative tests"]
  end
  subgraph G3["20 percent tier, proof and gates, about 15 hours"]
    T05["T05 managed set for Forgejo auth sources"]
    T09["T09 VM test, real Pocket ID"]
    T10["T10 VM test, the OIDC gate waits"]
    T11["T11 register and run the check"]
    T12["T12 VM test, restart triggers"]
    T13["T13 correct the audit header"]
    T15["T15 research-index fast guard"]
    T16["T16 skip-premise assertion"]
    T17["T17 pipe guard"]
    T18["T18 escape and format"]
  end
  subgraph G4["Last 20 percent, gated and tail, about 12 hours"]
    T14["T14 Forgejo secret decision"]
    T19["T19 index negative legs"]
    T20["T20 docs"]
    T21["T21 declarative-runtime trial, on a trigger"]
    T24["T24 close-out"]
  end
  T01["T01 force-sync after CREATE"] --> T02
  T02 --> T03
  T03 --> T04
  T03 --> T05
  T06 --> T08
  T07 --> T08
  T01 --> T09
  T09 --> T11
  T11 --> T10
  T11 --> T05
  T12 --> T13
  T15 --> T16
  T17 --> T18
  T03 --> T20
  T22["T22 rows for the owner's ruling"]
  T23["T23 owner counts undeclared clients"]
  T02 --> T20
  T20 --> T24
  T14 --> T24
  T19 --> T24
  T22 --> T24
  class T02,T03 tier1
  class T04,T06,T07,T08 tier2
  class T05,T09,T10,T11,T12,T13,T15,T16,T17,T18 tier3
  class T14,T19,T20,T21,T24 tail
  class T22,T23 owner
```

Reading it: the yellow chain (T01, T02, T03) is the whole first tier and nothing else depends on the blue, green or grey boxes. Every arrow is a real "must exist first": T03 needs T02's pending file, T05 needs T03's mode switch and T11's proof that the chain boots, T13 needs T12's result.

## Rules for whoever executes this

- **Nothing deletes on day one.** `pruneMode` defaults to `off`; the first deploy carries `report`; `apply` is a second, explicit deploy after the report's lists were read on two converges.
- **Warnings before errors.** The `verifiedAgainst` pin warns at eval. A hard failure would block every build on a routine package float.
- **Prove on a copy before a format run.** Format a copy, compare word multisets, then write (the 635-character lesson of 2026-12-14).
- **No table cell with a raw pipe inside backticks.** Write it as an escaped pipe.
- **VM tests only under a runtime-bounded unit with a log** (`systemd-run --user`), after reading `/proc/pressure/io`. A background job of the agent shell dies with the turn.
- **Commit under the daemon-pause lease** with a pathspec commit, never a bare `git add`.
- **Before executing this plan**, write the execution marker: `scripts/plan-marker.sh <this file> start`, and `done` at the end.

## Harvest

Nothing in this plan is minted into `TODO_LIST.md` or a domain library. Two rows it executes already exist (`TODO_LIST.md:1637`, `TODO_LIST.md:970`); the rest waits for the owner's ruling on three questions:

1. **Intake.** Should T02 and T03 become `[ready]` rows now (they need no owner step), and should T21 stay a trigger-bound idea in the library?
2. **Forgejo.** The OAuth secret is on the command line of a `runuser` call on a single-user host (Forgejo 15.0.12 offers no environment source, read from its help). Accept and record, or draft an upstream feature ask?
3. **The count.** From the host, read the static Pocket ID key into a shell variable, call the client list route of the admin API with it, and count the ids that no module declares. The number decides how loud the first `report` deploy will be.
