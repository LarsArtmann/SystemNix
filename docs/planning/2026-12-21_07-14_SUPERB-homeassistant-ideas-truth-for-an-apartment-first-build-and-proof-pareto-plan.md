# SUPERB Pareto plan: make the r/homeassistant drawing set true for an apartment, proven to the last sentence, and build its first idea

**Date:** 2026-12-21 07:14 CET (`date` CLI)
**Tree baseline:** SystemNix `master` at `25be3fe2f`, 40 commits ahead of origin; the working tree carries this session's appended corrections to the 04:06 status report and this plan, and nothing else of this session.
**Prior plans and reports read for Step 0:** this session's status report `docs/status/2026-12-21_04-06_r-homeassistant-drawing-set-at-rev-1-…-full-status-self-review.md` (with its corrections of 05:55), the research index `docs/research/README.md`, the changelog line of the report, the report's own sources. No earlier plan covers this report (`rg -il homeassistant docs/planning/ docs/brainstorming/`: nothing for it).

## Request

The owner asked, on the report and its follow-ups: "Start with easy quick wins! Btw I am in a apartment with no Garden", and then for the planning itself: read, understand, research, reflect; find the 20% that deliver 80% of the result, the 4% that deliver 64% and the 1% that deliver 51%; write a comprehensive plan of tasks between 30 and 100 minutes that includes every open item, then break it into steps of at most 12 minutes; sort both by importance, impact, effort and customer value; write the plan with context into a Markdown file with an execution graph; commit with a detailed message and push; and make nothing worse.

## Where this plan starts: quick wins done before planning

| Quick win                                                                   | State          | Evidence                                                                                                                                                                                                                                                                                                                                                                                                                |
| --------------------------------------------------------------------------- | -------------- | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| The garden sheet told the truth for an apartment (revision 2 of the report) | DONE           | Nine redlines rewritten in `src/ideas-c.json`; the sheet's header reads "9 ideas for a room this home does not have"; `ABSENT` in `build.py` and `DATA.absent` in `src/app.js`; the only-new filter leaves the garden out (93 of 114); revision block and colophon say rev 2; committed by the auto-commit daemon in `df83c7a95`; the committed file is byte-identical to the build that passed 34 of 34 harness checks |
| A new harness check for it                                                  | DONE           | `verify.mjs`: "the garden is marked as a room this home does not have and leaves the only-new filter"; first placed before the copy check it broke that check by its own timing, so it now runs after it                                                                                                                                                                                                                |
| Revision 2 printed and looked at                                            | DONE           | `pdf.mjs`: 33 pages of A4, two contact sheets; three pages carry one item or one line (T16)                                                                                                                                                                                                                                                                                                                             |
| Research index check re-run                                                 | DONE           | `nix build --no-link .#checks.x86_64-linux.research-index`, rc 0 at 05:44                                                                                                                                                                                                                                                                                                                                               |
| Every browser script removes its own profile                                | DONE           | `pdf.mjs`, `verify.mjs`, `probe.mjs` trash the profile in their `finally`; proven on the probe and the PDF script (directory gone, no process)                                                                                                                                                                                                                                                                          |
| The build sources have a second copy                                        | DONE (interim) | `~/.local/state/research-sources/2026-12-20_reddit-homeassistant-ideas/` (248 KB, on the root subvolume); `~/.cache` is the `@cache-home` subvolume, outside every snapshot and excluded from the offsite Borg job (`findmnt -T`, `snapshots.nix` line 32, `backup.nix` line 124); one sentence added to the cache rule in `AGENTS.md`                                                                                  |
| The index row and the changelog line say revision 2                         | DONE           | `docs/research/README.md` (formatted, `dprint check` rc 0), `CHANGELOG.md`                                                                                                                                                                                                                                                                                                                                              |
| The 04:06 status report carries its corrections                             | DONE           | Appended section "Corrections after writing"                                                                                                                                                                                                                                                                                                                                                                            |

## Errata: what the 04:06 status report got wrong (Step 0)

1. **Item 16, "stop the orphan headless Chromium", is void.** The process is the Hermes worker's own browser: user `hermes`, cgroup `hermes-worker-cron-…-exec-….scope` under `user@975.service`, profile under `/home/hermes/cache/chromium-cdp`, port 9322 on loopback. It starts with its unit. It is not touched.
2. **Item 19 is larger:** `TODO_LIST.md` holds 432 `[x]` rows (`grep -c -E '^- \[x\]'`), not one.
3. **Item 13 is closed:** the research index check passed on the tree with revision 2.
4. **Item 22 is closed:** the cache directory is in no snapshot and no offsite copy (fact above); the sources are copied.
5. **Items 17 and 23 leave this plan.** The research index check did not need a longer timeout: nix was busy and is not now. The size of `AGENTS.md` is the subject of the pipeline library's own decision row ("AGENTS.md context tax").
6. **Six of the "no purchase" ideas are not builds.** Of the eleven ideas that need nothing bought, three are limits (110.1, 110.7, 110.14), two describe what exists (110.4, 110.18), one is a habit for the runbook (110.16), one is a shopping list (110.11), and two need the owner's taste (102.6, 112.10). One is a build for an agent: 110.8.

## Facts the plan rests on

| Fact                                                                                                                                                                                                           | Evidence                                                                                                         |
| -------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ---------------------------------------------------------------------------------------------------------------- |
| The owner lives in an apartment with no garden                                                                                                                                                                 | owner, 2026-12-21 05:04                                                                                          |
| The floor plan of the report is an imagined house; the garage, the rack below and the entrance are not confirmed for this apartment                                                                            | the report's own legend; only the garden was corrected by the owner                                              |
| The Home Assistant config gate is one Python script inside `modules/nixos/services/home-assistant.nix` (lines 1233 to 1765) that collects failures and exits 1 if there are any; it runs in every evo-x2 build | read at 06:0x (`configCheckScript`, `main(config_dir)`, `return 1 if failures else 0`)                           |
| No rule of that gate looks at state words today                                                                                                                                                                | `grep -c -i -E 'state_words\|capitali[sz]ed state\|On is not On'` on the module: 0                               |
| The runbook has no troubleshooting order and no sensor list                                                                                                                                                    | `grep -c -i "who was home" docs/services/home-assistant.md`: 0; `leak sensor\|freezer`: 0; the file is 631 lines |
| A Firefox binary is in the store (`firefox-unwrapped-155.0.1`); no screen reader is installed (no Orca)                                                                                                        | `ls -d /nix/store/*-firefox-*/bin/firefox`, `ls -d /nix/store/*-orca-*`                                          |
| The evidence (31,355 posts, 448 comment trees, 252 MB) can be fetched again; the ids are in the page                                                                                                           | the sources README                                                                                               |
| The queue is above its ratchet cap (3,613 open rows against 3,555 at 04:2x) and the intake rule asks a session to close as many rows as it mints                                                               | `bash scripts/check-todo-system.sh`, rc 0 with that WARN                                                         |
| The box's nix database was busy for an hour under load about 75 and free at load 12                                                                                                                            | two timeouts (rc 124) and one pass (rc 0) of the same command                                                    |

## Pareto breakdown

The percentages are the owner's ranking shorthand. The real effort shares are given, so nobody mistakes the 1% for a measured number: the whole plan is 21 tasks and about 21 hours, of which fifteen minutes are the owner's.

### The 1% that deliver 51% of the result

- **T01: the owner's three answers** (15 minutes, 1.2% of the effort). Which ideas are built, if any; where the build sources live; whether the drawing-set form is wanted again. Until then every other task is either waiting or guessing. With them, the report turns from a reading list into a decision; fifteen minutes is one percent of the effort, the only tier here that is close to its number.

### The 4% that deliver 64% of the result

- **T01 plus T02** (105 minutes, 8% of the effort): the first idea is built and proven, the config gate refusing a capitalized state word, so the one failure class the subreddit hit most often cannot reach this home through YAML.

### The 20% that deliver 80% of the result

- **T01 to T03, T09 to T12** (410 minutes, 33% of the effort): the prose every reader reads first (the twelve room intros, the general notes, the demolition notes, the classics) is verified against the archive; the sources are in the place the owner named; two habits are written into the runbook (ask who was home before the logs; boring sensors first); the print check lives in the harness.

### The other 20%, to reach 100%

- **T04 to T08** (490 minutes): the long read of the 114 idea texts, then revision 3.
- **T13 to T19** (355 minutes): a second browser engine, an accessibility-tree pass, the commit-rule sentence, the three near-empty print pages, the two taste ideas as concrete options, the number check kept as a script, hollow symbols for a room that is not here.
- **T20 and T21**: the queue's 432 done rows (the owner's go first) and the annotations that keep the record true.

## Execution graph

```mermaid
flowchart LR
  O["T01 owner answers"] --> S["T09 sources to their place"]
  O --> C["T15 commit rule sentence"]
  O --> P["T17 taste options as concrete choices"]
  G["T02 gate rule 110.8"] --> D["a deploy window"]
  H["T10 ask who was home"] --> D
  I["T11 boring sensors list"] --> D
  R1["T03 read part 1"] --> V["T08 revision 3"]
  R2["T04 T05 T06 T07 read the rest"] --> V
  Q["T12 print in the harness"] --> V
  E["T13 second engine"] --> V
  A["T14 accessibility tree"] --> V
  L["T16 T18 T19 small polish"] --> V
  V --> N["T21 annotations and closed rows"]
  X["T20 queue hygiene, owner's go first"]
```

## Comprehensive plan (tasks of 15 to 100 minutes, sorted by importance, then impact, then effort)

Effort: S is under 30 minutes, M is 30 minutes to 2 hours, L is more than 2 hours. Value is what the owner gets.

| Rank | ID  | Task                                                                                                                                                 | Min | Impact   | Effort | Value    | Category      | Waits for      |
| ---- | --- | ---------------------------------------------------------------------------------------------------------------------------------------------------- | --- | -------- | ------ | -------- | ------------- | -------------- |
| 1    | T01 | The owner answers three questions: which ideas to build (if any), where the build sources live, whether the drawing-set form is wanted again         | 15  | Critical | S      | Critical | Decision      | nothing        |
| 2    | T02 | Build 110.8: the Home Assistant config gate refuses a capitalized state word (`On`, `Off`) in every state condition and trigger, with a negative leg | 90  | High     | M      | High     | Prevention    | nothing        |
| 3    | T03 | Read the prose every reader reads first against the archive: 12 room intros, 11 general notes, 12 demolition notes, 10 classics                      | 80  | High     | M      | High     | Quality       | nothing        |
| 4    | T09 | Move the build sources to the place the owner named, with a README that says how to rebuild                                                          | 45  | High     | S      | High     | Documentation | T01            |
| 5    | T10 | Build 110.16 "ask the human before the logs": a troubleshooting order in the runbook, and automation aliases that name the person they surprise      | 60  | Medium   | M      | Medium   | Documentation | nothing        |
| 6    | T11 | Build 110.11 "boring sensors first": the list of sensors this apartment lacks (what, where, in which order), as a list without prices                | 45  | Medium   | S      | Medium   | Documentation | nothing        |
| 7    | T12 | Harness: the print check as four checks (page count, drawing visible, nothing fixed in print, near-empty pages counted)                              | 75  | Medium   | M      | Medium   | Quality       | nothing        |
| 8    | T04 | Read ideas 101 and 102 (25 ideas) word by word against their threads                                                                                 | 100 | High     | M      | High     | Quality       | nothing        |
| 9    | T05 | Read ideas 103 and 104 (28 ideas) word by word against their threads                                                                                 | 100 | High     | L      | High     | Quality       | nothing        |
| 10   | T06 | Read ideas 105 to 109 (31 ideas) word by word against their threads                                                                                  | 100 | High     | L      | Medium   | Quality       | nothing        |
| 11   | T07 | Read ideas 110 to 112 (30 ideas) word by word against their threads                                                                                  | 100 | High     | L      | High     | Quality       | nothing        |
| 12   | T08 | Revision 3 of the report from what the reads found: apply, build, harness, field diff against revision 2, print, records                             | 90  | High     | M      | High     | Quality       | T03 to T07     |
| 13   | T13 | Run the harness once in Firefox (in the store) and separate page defects from engine differences                                                     | 65  | Medium   | M      | Medium   | Quality       | nothing        |
| 14   | T14 | Accessibility pass over the accessibility tree (no screen reader is installed): cover, one schedule, one dialog                                      | 75  | Medium   | M      | Medium   | Quality       | nothing        |
| 15   | T15 | One sentence in `AGENTS.md` says which commit rule wins, once the owner has ruled                                                                    | 15  | Medium   | S      | Medium   | Documentation | T01            |
| 16   | T16 | Print: remove the three pages that carry one item or one line; look at the contact sheets again                                                      | 45  | Low      | M      | Medium   | Quality       | nothing        |
| 17   | T17 | The two taste ideas (102.6 the first light, 112.10 one joke on purpose) written as two concrete options each, for the owner's choice                 | 20  | Low      | S      | Low      | Decision prep | nothing        |
| 18   | T18 | Keep the number check of this session as `audit_numbers.py` beside `audit.py`, and run it on revision 3                                              | 25  | Low      | S      | Low      | Quality       | nothing        |
| 19   | T19 | Key plan: draw the symbols of a room that is not here hollow, on the plan and on its schedule                                                        | 35  | Low      | S      | Low      | Feature       | nothing        |
| 20   | T20 | Queue hygiene: the 432 `[x]` rows of `TODO_LIST.md`; a dry run of `scripts/prune-done-todos.sh` in a worktree, the owner's go, then the real pass    | 45  | Low      | S      | Low      | Cleanup       | the owner's go |
| 21   | T21 | Keep the record true: annotate the 04:06 report after revision 3, close the four decision rows as they are answered, refresh the index row           | 30  | Low      | S      | Low      | Documentation | T08            |

Total: 21 tasks, about 21 hours, of which 15 minutes are the owner's.

## Fine breakdown (every step at most 12 minutes, sorted as above)

Impact and value are those of the task the step belongs to.

| ID    | Step                                                                                                                              | Min | Impact   | Value    |
| ----- | --------------------------------------------------------------------------------------------------------------------------------- | --- | -------- | -------- |
| T01.a | Answer 1: which ideas of the schedule are built, if any                                                                           | 5   | Critical | Critical |
| T01.b | Answer 2: where the build sources live                                                                                            | 5   | Critical | Critical |
| T01.c | Answer 3: is the drawing-set form wanted again                                                                                    | 5   | Critical | Critical |
| T02.a | Read the gate's `main` and one existing rule (`check_actions`) in `modules/nixos/services/home-assistant.nix` to copy their shape | 12  | High     | High     |
| T02.b | Find where a gate rule is proven today (its selftest or a negative-test group) and name the file in the notes                     | 10  | High     | High     |
| T02.c | Write `check_state_words`: walk automations and scripts; collect `state`, `to` and `from` values `On`, `ON`, `Off`, `OFF`         | 12  | High     | High     |
| T02.d | Wire it into `main` beside `check_actions`; the failure text names the alias and the word                                         | 8   | High     | High     |
| T02.e | Negative leg: a fixture with `state: "On"` fails the gate; the same with `state: "on"` passes                                     | 12  | High     | High     |
| T02.f | `nix-instantiate --parse` in the batch of the edit, then build the gate's derivation                                              | 10  | High     | High     |
| T02.g | Run the gate on the tree; read any finding before touching a configuration                                                        | 10  | High     | High     |
| T02.h | One runbook sentence in the config-gate section of `docs/services/home-assistant.md`                                              | 8   | High     | High     |
| T02.i | Changelog line                                                                                                                    | 6   | High     | High     |
| T03.a | List the 45 texts with their sources (which id each one rests on)                                                                 | 8   | High     | High     |
| T03.b | The 12 room intros against the archive                                                                                            | 12  | High     | High     |
| T03.c | General notes 1 to 6                                                                                                              | 12  | High     | High     |
| T03.d | General notes 7 to 11, demolition notes 1 and 2                                                                                   | 12  | High     | High     |
| T03.e | Demolition notes 3 to 8                                                                                                           | 12  | High     | High     |
| T03.f | Demolition notes 9 to 12, classics 1 to 3                                                                                         | 12  | High     | High     |
| T03.g | Classics 4 to 10                                                                                                                  | 12  | High     | High     |
| T03.h | Write every finding to a dated file in the evidence directory                                                                     | 6   | High     | High     |
| T03.i | No browser needed; confirm no profile and no process are left                                                                     | 2   | High     | High     |
| T04.a | List the ideas of this block with their sources                                                                                   | 6   | High     | High     |
| T04.b | 101.1 to 101.4                                                                                                                    | 12  | High     | High     |
| T04.c | 101.5 to 101.8                                                                                                                    | 12  | High     | High     |
| T04.d | 101.9 to 101.12                                                                                                                   | 12  | High     | High     |
| T04.e | 101.13 to 101.16                                                                                                                  | 12  | High     | High     |
| T04.f | 102.1 to 102.3                                                                                                                    | 12  | High     | High     |
| T04.g | 102.4 to 102.6                                                                                                                    | 12  | High     | High     |
| T04.h | 102.7 to 102.9                                                                                                                    | 12  | High     | High     |
| T04.i | Findings to the dated file                                                                                                        | 6   | High     | High     |
| T05.a | List the ideas of this block with their sources                                                                                   | 6   | High     | High     |
| T05.b | 103.1 to 103.4                                                                                                                    | 12  | High     | High     |
| T05.c | 103.5 to 103.8                                                                                                                    | 12  | High     | High     |
| T05.d | 103.9 to 103.12                                                                                                                   | 12  | High     | High     |
| T05.e | 103.13 to 103.16                                                                                                                  | 12  | High     | High     |
| T05.f | 104.1 to 104.4                                                                                                                    | 12  | High     | High     |
| T05.g | 104.5 to 104.8                                                                                                                    | 12  | High     | High     |
| T05.h | 104.9 to 104.12                                                                                                                   | 12  | High     | High     |
| T05.i | Findings to the dated file                                                                                                        | 6   | High     | High     |
| T06.a | List the ideas of this block with their sources                                                                                   | 6   | High     | Medium   |
| T06.b | 105.1 to 105.4                                                                                                                    | 12  | High     | Medium   |
| T06.c | 105.5 to 105.8, 106.1                                                                                                             | 12  | High     | Medium   |
| T06.d | 106.2 to 106.4, 107.1, 107.2                                                                                                      | 12  | High     | Medium   |
| T06.e | 107.3 to 107.5, 108.1                                                                                                             | 12  | High     | Medium   |
| T06.f | 108.2 to 108.5, 109.1                                                                                                             | 12  | High     | Medium   |
| T06.g | 109.2 to 109.5 (rewritten on 2026-12-21; read each against its thread once more)                                                  | 12  | High     | Medium   |
| T06.h | 109.6 to 109.9 (the same)                                                                                                         | 12  | High     | Medium   |
| T06.i | Findings to the dated file                                                                                                        | 6   | High     | Medium   |
| T07.a | List the ideas of this block with their sources                                                                                   | 6   | High     | High     |
| T07.b | 110.1 to 110.4                                                                                                                    | 12  | High     | High     |
| T07.c | 110.5 to 110.8                                                                                                                    | 12  | High     | High     |
| T07.d | 110.9 to 110.12                                                                                                                   | 12  | High     | High     |
| T07.e | 110.13 to 110.16                                                                                                                  | 12  | High     | High     |
| T07.f | 110.17 to 110.20                                                                                                                  | 12  | High     | High     |
| T07.g | 111.1 to 111.4                                                                                                                    | 12  | High     | High     |
| T07.h | 111.5 to 111.7, 112.1 to 112.3                                                                                                    | 12  | High     | High     |
| T07.i | Findings to the dated file                                                                                                        | 6   | High     | High     |
| T08.a | Apply the findings of T03 and T04, one data file at a time, in place                                                              | 12  | High     | High     |
| T08.b | Apply the findings of T05 and T06                                                                                                 | 12  | High     | High     |
| T08.c | Apply the findings of T07; the builder's expected count stays 114 unless an idea is withdrawn on purpose                          | 12  | High     | High     |
| T08.d | Build to the evidence directory                                                                                                   | 4   | High     | High     |
| T08.e | Run the harness (34 checks and whatever T12 added)                                                                                | 10  | High     | High     |
| T08.f | Field-by-field diff of the idea data against revision 2                                                                           | 8   | High     | High     |
| T08.g | Print and look at the contact sheets                                                                                              | 12  | High     | High     |
| T08.h | Revision block, colophon, changelog line                                                                                          | 10  | High     | High     |
| T08.i | Build into the repository, compare bytes, run the research index check                                                            | 8   | High     | High     |
| T09.a | Create the directory the owner named                                                                                              | 5   | High     | High     |
| T09.b | Copy the builder, `src/`, the harness, the print, the probe and the audits                                                        | 5   | High     | High     |
| T09.c | Compare each copy with the cache original                                                                                         | 6   | High     | High     |
| T09.d | Write the README: which evidence files the builder needs, the expected count, the output path                                     | 12  | High     | High     |
| T09.e | Run `checks.x86_64-linux.research-index` and the tree's import lint if the sources are inside the repository                      | 8   | High     | High     |
| T09.f | Say in that README whether `~/.local/state/research-sources/` stays as a second copy                                              | 5   | High     | High     |
| T09.g | Close the decision row in `docs/todo/pipeline.md`                                                                                 | 6   | High     | High     |
| T10.a | List the automations of the tree and their aliases                                                                                | 10  | Medium   | Medium   |
| T10.b | Fix the naming form (for example what it does, then the person it surprises)                                                      | 8   | Medium   | Medium   |
| T10.c | Rename the aliases to that form                                                                                                   | 12  | Medium   | Medium   |
| T10.d | Runbook section "Ask who was home first": the order of a troubleshooting evening                                                  | 12  | Medium   | Medium   |
| T10.e | Build the config gate on the changed configuration                                                                                | 10  | Medium   | Medium   |
| T10.f | Changelog line                                                                                                                    | 5   | Medium   | Medium   |
| T11.a | Inventory: which of the boring sensors exist here (tree and runbook)                                                              | 10  | Medium   | Medium   |
| T11.b | The list: what, where, in which order, without prices                                                                             | 12  | Medium   | Medium   |
| T11.c | Runbook section with the list                                                                                                     | 10  | Medium   | Medium   |
| T11.d | The decision row in `docs/todo/services.md` points at it                                                                          | 8   | Medium   | Medium   |
| T12.a | Read what `pdf.mjs` returns and what `pdftotext` can see                                                                          | 8   | Medium   | Medium   |
| T12.b | Give `verify.mjs` a print pass (the code of `pdf.mjs`, called once)                                                               | 12  | Medium   | Medium   |
| T12.c | Check: the page count is 32 to 34                                                                                                 | 10  | Medium   | Medium   |
| T12.d | Check: no skip link and no toolbar text in the printed text                                                                       | 10  | Medium   | Medium   |
| T12.e | Check: the plan drawing's print display is not `none`                                                                             | 10  | Medium   | Medium   |
| T12.f | Check: at most three pages carry fewer than 60 characters                                                                         | 10  | Medium   | Medium   |
| T12.g | Run the whole harness and read the count line                                                                                     | 8   | Medium   | Medium   |
| T13.a | Make the browser binary an option of `verify.mjs` (today it is a constant)                                                        | 10  | Medium   | Medium   |
| T13.b | Run it with `firefox-unwrapped-155.0.1` from the store                                                                            | 12  | Medium   | Medium   |
| T13.c | Read every failure and sort it: page defect or engine difference                                                                  | 10  | Medium   | Medium   |
| T13.d | Fix the first page defect                                                                                                         | 12  | Medium   | Medium   |
| T13.e | Fix the second page defect, or record why none                                                                                    | 12  | Medium   | Medium   |
| T13.f | Record the engine differences in the status note                                                                                  | 8   | Medium   | Medium   |
| T14.a | No screen reader is installed: dump the accessibility tree over the DevTools protocol instead                                     | 6   | Medium   | Medium   |
| T14.b | Probe the cover: names, roles and order                                                                                           | 12  | Medium   | Medium   |
| T14.c | Probe one schedule and one open dialog                                                                                            | 12  | Medium   | Medium   |
| T14.d | List the defects (missing names, wrong roles, wrong order)                                                                        | 10  | Medium   | Medium   |
| T14.e | Fix the first                                                                                                                     | 12  | Medium   | Medium   |
| T14.f | Fix the second, or record why none                                                                                                | 12  | Medium   | Medium   |
| T14.g | Record what was read and what cannot be read without a real screen reader                                                         | 8   | Medium   | Medium   |
| T15.a | After the ruling, edit the one `AGENTS.md` bullet that asks for amending daemon commits                                           | 8   | Medium   | Medium   |
| T15.b | `dprint check` on a copy of the file first; pipe count per line equal                                                             | 4   | Medium   | Medium   |
| T16.a | Name the three pages and what makes each one a widow                                                                              | 10  | Low      | Medium   |
| T16.b | Try one print rule (keep the last two ideas of a sheet together; one percent tighter lines)                                       | 12  | Low      | Medium   |
| T16.c | Rebuild, print, contact sheets                                                                                                    | 12  | Low      | Medium   |
| T16.d | Compare the page count and look                                                                                                   | 6   | Low      | Medium   |
| T16.e | Keep it, or put it back                                                                                                           | 5   | Low      | Medium   |
| T17.a | Read 102.6 and 112.10 again                                                                                                       | 6   | Low      | Low      |
| T17.b | Write two concrete options for each into the decision row in `docs/todo/services.md`                                              | 12  | Low      | Low      |
| T18.a | Write `audit_numbers.py` from the throwaway check of this session                                                                 | 12  | Low      | Low      |
| T18.b | Run it on revision 3                                                                                                              | 5   | Low      | Low      |
| T18.c | One paragraph in the sources README                                                                                               | 5   | Low      | Low      |
| T19.a | Find the garden's symbols in the plan drawing of `src/app.js`                                                                     | 8   | Low      | Low      |
| T19.b | Draw the symbols of a room in `DATA.absent` hollow                                                                                | 12  | Low      | Low      |
| T19.c | One harness check for it                                                                                                          | 8   | Low      | Low      |
| T19.d | One screenshot, looked at                                                                                                         | 5   | Low      | Low      |
| T20.a | Dry run of `scripts/prune-done-todos.sh` in a detached worktree                                                                   | 12  | Low      | Low      |
| T20.b | Read the warning counts before and after                                                                                          | 8   | Low      | Low      |
| T20.c | The owner's go                                                                                                                    | 5   | Low      | Low      |
| T20.d | The real pass, committed under the daemon-pause lease                                                                             | 12  | Low      | Low      |
| T21.a | Append the result of revision 3 to the 04:06 status report                                                                        | 8   | Low      | Low      |
| T21.b | Close each of the four decision rows as its answer comes                                                                          | 8   | Low      | Low      |
| T21.c | Refresh the index row of the report                                                                                               | 6   | Low      | Low      |

Total: 126 steps.

## Rules for whoever executes

1. **Read the execution marker first.** Before any task of this file is started: `scripts/plan-marker.sh <this file> start "<task ids>"`, and `done` when the turn ends. Two sessions executed one plan in parallel once; the marker is the cheap guard.
2. **A Home Assistant change is proven three times or it is not done:** the config gate's build, the module's own test, and one run on a scratch instance of the deployed package for anything that decides something on its own (the lesson of 2026-12-17 in `AGENTS.md`).
3. **Deploy from a clean worktree in a calm window, never as a background job, never under `systemd-run --user`.** T02, T10 and T11 change nothing live until a deploy carries them; "in tree" is written as such.
4. **Data edits one file at a time, in place, then a field diff against the last committed build.** Two ideas were lost once to a rewrite across files.
5. **No new queue rows while the queue is above its cap.** The four decision rows exist; the plan file is the task list of this work.
6. **`trash`, never `rm`; `git mv`, never `mv`;** and every browser profile is removed by the script that made it.
7. **What this plan must not touch:** the Hermes browser (pid 178956, not an orphan), other sessions' files, the DNS filter, anything under `~/tmp` or `~/mnt`.
8. **Stop conditions:** a deploy gate that refuses, a scratch instance that contradicts a clean eval, or a finding that the report says something the archive does not hold. Each is written down before the next task.

## The owner's three answers (T01)

1. **Which ideas of the schedule are built, if any?** The plan assumes 110.8 first (it needs nothing bought and protects every automation), then the two runbook habits (110.16, 110.11). If nothing is to be built, T02, T10 and T11 fall away and the plan is 19 tasks.
2. **Where do the build sources live?** Options: a `src/` directory beside the report in this public repository (the curated text is already public inside the page; the scripts name this user's home directory), a private repository, or the report alone. Until the answer, the interim copy under `~/.local/state/research-sources/` stands.
3. **Is the drawing-set form the one wanted, and should it be reused for another source?** It decides whether T12 to T14 and T19 are worth their hours, and whether a second report is drawn the same way.

## Execution log

- 2026-12-21 09:05 CET: **T17 is done.** The three options for each taste idea stand in the decision row of `docs/todo/services.md` (`201c0b0c6`); the todo gate exits 0 and names neither the row nor the report in a warning. Nothing else of this plan is executed.
- Lesson for T15 and for every commit of this plan: the auto-commit daemon took that edit within a minute and origin carried it soon after, because the daemon-pause lease was armed after the edit and the gate run. Arm the lease before the first edit of a batch and commit at once; this log line is committed that way.
