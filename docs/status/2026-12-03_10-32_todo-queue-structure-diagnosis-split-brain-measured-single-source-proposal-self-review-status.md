# TODO queue structure: diagnosis, queue↔library split-brain measured, single-source proposal (status + self-review)

**Created:** 2026-12-03 10:32 CET (`date`), boot `9d597963`, branch `master`, HEAD at writing `1a5c8e2` · crush session (`zai/glm-5.4`) · backlog basis: this session only (one question, "How can we improve the structure of our todolist?", answered from 06:46; this report written 10:32 onward).
**Measured at:** `775ebb3` (every queue, library, gate and join number below) · **Re-measured at:** `1a5c8e2` (flow table and gate counts only).

## Scope

**Verified here** (every command run in this session; captured output under `~/.cache/todo-structure/`):

- `bash scripts/session-start-probe.sh` at 06:46 CET, exit 0.
- `bash scripts/backlog-flow.sh` twice, rc 0 both: at `775ebb3` (`flow.txt`) and at `1a5c8e2` (`flow-1032.txt`); each run also executes the TODO gate.
- `bash scripts/check-todo-system.sh` at `775ebb3`, rc 0, 381 output lines (`gate.txt`).
- Section, tag and row-length census of `TODO_LIST.md` and `docs/todo/*.md` by awk and grep at `775ebb3`.
- Queue↔library join by exact bold title at `775ebb3`: one awk parser (`q.tsv`, `l.tsv`), set operations with `sort -u` and `comm`, class counts by awk, a known-value check against `backlog-flow.sh`, and a 5+5 random spot check with fixed-string fragments.
- Read: `TODO_LIST.md` lines 1–42 plus samples, the headings of `docs/todo/pipeline.md` and `docs/todo/services.md`, `scripts/check-todo-system.sh` lines 296–570, `docs/services/tq.md` lines 1–40, plan v6 in full, the 2026-11-07 block ruling pack in full, the docs-health, status-report and brutal-self-review skills.
- `gh run view 47044181847 --repo LarsArtmann/SystemNix --log-failed` (CI classification).

**NOT verified here:**

- `tq harvest` internals were not read: the row grammar the pool accepts, its selection order, and what it does with untagged rows. The statement that dispatch order is file position is inherited from the ruling pack (that session measured it for 2026-11-19 to 2026-11-26).
- Plan v6's and the ruling pack's own numbers are cited as inherited, not re-measured, except where my two runs agree.
- No TODO row's premise was verified, ticked or closed. This session closed zero rows.
- The prune dry-run (`scripts/prune-done-todos.sh`) was not run.
- Whether an earlier report already joined the whole queue against the libraries: a five-phrase grep over `docs/status/` found only harvest-log wording; not an exhaustive search.
- Why the flow script's tag counts differ from a positional parse (ready 2,452 against 2,471; untagged 434 against 404): not root-caused.
- The title join was not re-run at `1a5c8e2`. Between the two revs `TODO_LIST.md` moved by 11 added and 8 removed lines and `docs/todo/storage.md` by 4, so the join numbers can be off by a handful of rows.
- Pool cancel causes, the 11 failed units the probe lists, and the tq read-model lag: noticed, not investigated.
- Formatter and gate after this report was written: see "Post-write verification".

## TL;DR

- The queue and the ten libraries are two hand-kept copies of one backlog that have diverged in both directions. By exact bold title at `775ebb3`: 2,182 items are in both files, 980 dispatchable queue rows have no library entry, and 1,129 dispatchable library rows (1,047 ready-tagged, 82 blocked-deploy) sit in no queue row, so the pool cannot see them.
- The gate that is meant to hold the two together reports 133 drifts because it checks report filenames, not items; the title join finds 1,385 queue rows with no library twin. It exits 0 and prints "OK: TODO queue/library structure clean".
- The session's own work was read-only until this report. Its first join was wrong (it reported zero unpaired rows); a second method caught it before anything was reported. The chat answer still carried two imprecise labels, two unverified assertions and join digits off by up to ten rows; all are corrected in section d.
- Proposed target, already on record as a decision row (`docs/todo/pipeline.md:1243`): one store (the libraries), one id per row, one rendered queue. Nothing of it is implemented or planned in detail.

## a) FULLY DONE

1. **Queue census** (`775ebb3`). `TODO_LIST.md`: 4,119 lines, 1,607,063 bytes, 3,580 open rows, 366 `[x]` rows. By tag (`backlog-flow.sh`): ready 2,452, blocked:deploy 43, blocked:user 154, blocked:push 36, decision 275, watch 185, untagged 434, blocked:root 1. Open row length: mean 350 bytes, p50 291, p90 575, p99 1,115, max 4,276. Evidence: the awk and grep census in the session, numbers reproduced by the flow script.
2. **Queue layout.** `## Queue` (lines 17–1257) holds 892 open rows in ten domain sections. `## Libraries` (lines 1258–4119) holds 2,688 open rows, 75% of the file, in six sections: desktop 34, three dated 2026-09-30 harvest headings with 573, `### network / router` 1,693, one dated 2026-11-11 harvest heading with 388. The library index table sits at line 1260.
3. **Library census.** Ten files, 4,572 lines, 4,237 open rows, of which 4,117 carry a bold title. By heading class (of the 4,117): `## Backlog (untriaged harvest)` 2,366 in all ten files, dated or incident headings 869, `## Prioritized` 343, other 539.
4. **Gate and flow, captured twice.** At `775ebb3`: gate exit 0 with a ratchet WARN (3,580 open against a cap of 3,555), 133 drift WARNs, 111 unharvested §f reports. At `1a5c8e2`: 3,580 open, 369 ticked, 2,454 ready, 112 unharvested, 133 drifts. Flow at `775ebb3`: 7 days +59 open and 27 ticked (net +23); 30 days +2,203 open and 163 ticked (net +1,989).
5. **Queue↔library join by exact bold title** (`775ebb3`, 3,567 queue rows and 4,117 library rows parsed; 13 queue and 119 library rows have no bold title and are outside the join). Evidence: `~/.cache/todo-structure/{q,l}.tsv`, `both`, `qonly`, `lonly`, `classes.tsv`.

| Class | Queue rows | Library rows |
| --- | ---: | ---: |
| In both files (same bold title) | 2,182 | 2,182 |
| Only on this surface, dispatchable (ready or blocked:deploy) | 980 (951 ready, 29 blocked:deploy; 213 in `## Queue`, 767 in `## Libraries`) | 1,129 (1,047 ready, 82 blocked:deploy) |
| Only on this surface, gated (decision, watch, blocked:user, blocked:push) | 154 | 797 |
| Only on this surface, untagged | 251 | 9 |

   - Totals: 1,385 queue rows (of 3,567) have no library twin; 1,935 library rows (of 4,117) have no queue twin.
   - Three computations agree on these totals: byte-exact awk in both directions, `comm` under `LC_ALL=C`, and `comm` under the default locale.

   - The 1,129 library-only dispatchable rows sit under untriaged headings (663), dated or incident headings (288), other (91) and `## Prioritized` (87).
   - Tag agreement on the 2,182 shared titles: 2,028 agree; 150 queue rows are untagged while their library twin is ready-tagged; four further single-row disagreements.
   - Known-value check: the parser's ready count 2,471 and untagged count 404 against the flow script's 2,452 and 434.
   - Spot check, 5 random rows each way, 40-character fixed-string fragment: 4 of 5 queue-only rows and 3 of 5 library-only rows leave no trace in the other surface.
6. **Gate blind spot found.** The title regex in `duplicate_check` and `now_block_check` (`scripts/check-todo-system.sh:318`, `:421`) is `\*\*[^*]+\*\*`; a bold title that contains a `*` does not match at all. 35 queue and 31 library rows carry such a title at `775ebb3` (example: `TODO_LIST.md:1051`, `Stop flm/guard /tmp/z6* probe leftovers`). For those rows `duplicate_check` falls back to whole-line comparison and `now_block_check` omits them from its open-title map. No NOW bullet is affected today (the gate output carries no NOW WARN).
7. **Planning pre-read.** Plan v6 (`docs/planning/2026-11-25_00-06_SUPERB-backlog-masterplan-v6.md`, tombstone EXECUTING since 2026-11-25) and the block ruling pack were read before the proposal was made. The proposal maps to the existing decision row `docs/todo/pipeline.md:1243` and to v6 T27/M131.
8. **CI run classified.** Run 47044181847 (`nix-check.yml`, commit `775ebb3`) fails in "Evaluate flake (no build)" at 05:40:42Z with `git@github.com: Permission denied (publickey)`: the private-input auth class. The workflow has been red since 2026-07-29 (probe). Not related to this work.
9. **Scratch hygiene.** Seven polluted or stale intermediates from the buggy join attempts were moved to the trash (`q3.tsv`, `l3.tsv`, `qt.txt`, `lt.txt`, `both.txt`, `q_only.txt`, `l_only.txt`). The remaining files are the clean set.

## b) PARTIALLY DONE

1. **Single-source proposal** (design sketch only). Three rules (one store in `docs/todo/<domain>.md`, one id per row, `TODO_LIST.md` rendered from the store) and a four-step path (block ruling, make the store whole, backfill ids, render). Open: the pool parser is unread, so "the pool needs no change" is a design intent, not a fact; the tooling blast radius is not enumerated beyond the gate; the fleet-wide docs-health HARVEST procedure assumes the two-file model and would need an amendment. Effort to a real plan: M. Blocker: owner ruling (question 2).
2. **Gate v2 evidence.** Three legs are identified for the existing row "check-todo-system.sh v2: DONE-state pairing + stale-tag checks" (`TODO_LIST.md:1242`, `docs/todo/pipeline.md:251`): item-level pairing, tag agreement between twins, the title regex fix. Not implemented. Effort: M.
3. **Corrections to the chat answer.** Named in section d; this report is the corrected surface. The chat message itself cannot be edited.
4. **Library structure.** Only the heading census was done. No per-library design, no decision which headings replace the untriaged sections.
5. **Harvest.** Two existing rows were annotated with this report's evidence (section "Harvest log"). Twelve near-term follow-ups and nine tail items have no row and were not minted: this session closed zero rows, so its intake budget is zero.

## c) NOT STARTED

- Reading `tq harvest`: accepted row grammar, selection order, untagged handling.
- The single-source plan file under `docs/planning/`.
- The prune dry-run for the 369 `[x]` rows.
- Any verify-first sweep; zero rows closed.
- Re-running the title join at the current HEAD.
- `docs/todo` heading redesign, ROADMAP and CHANGELOG touches: none.

## d) TOTALLY FUCKED UP

Session-level (this report's author):

| # | What | Severity | Root cause | Mitigation |
| --- | --- | --- | --- | --- |
| D1 | Six bugs in the analysis pipelines. The first join reported zero unpaired queue rows in both regions; a later script dumped about 160 lines of unparsed rows; two scripts used wrong field indexes or file names; one printed 2,803 blank lines | Medium: five wasted tool calls, and a wrong number was one cross-check away from the answer | Found after the fact for the first: awk creates an array element on reference, so `index(libopen[t], link)` made the next `t in libopen` true for every row. The others: sed `[^*]+` failing on titles with `*`, field-index slips, a missing comma in `printf` | The independent `comm` method contradicted the first result before it was reported; the final numbers come from the clean run only. Fix forward in section e |
| D2 | Two imprecise statements in the chat answer | Low | Labels written from memory of the output | "1,139 `[ready]` library rows" is 1,047 ready plus 82 blocked:deploy. The library heading shares were computed on 4,117 parsed rows but presented against 4,237 open rows. Corrected here |
| D3 | Two unverified assertions in the chat answer | Medium: an owner acting on them would hit a wall | Asserted from design intent instead of a read | "The pool needs no change": the parser was not read. "Prune needs no plan": the dry-run was not run, v6's errata lists prune-script hardening as NO EVIDENCE, and `TODO_LIST.md:2075` is an open row about the script's blind WARN count. Both retracted |
| D4 | Seven polluted scratch files sat reusable in `~/.cache/todo-structure/` for about four hours | Low | No cleanup between attempts | Trashed; the clean set remains |
| D5 | No HEAD or boot pin when the analysis started; the rev was taken from tool output afterwards | Low | Skipped the pin step | This report pins both revs |
| D6 | The chat answer's join digits were off by up to ten rows (2,172 against 2,182 shared; 987 against 980; 1,139 against 1,129; 1,395 against 1,385) | Low: direction and size of the finding unchanged, the digits wrong | The class census read `both.txt`, a membership file left by an earlier attempt, instead of the `both` the clean run had written | Every join number in this report was recomputed from the clean parser output by three agreeing methods; the chat answer is superseded |

System-level (noticed, measured at `775ebb3`):

| # | What | Severity | Root cause | Mitigation |
| --- | --- | --- | --- | --- |
| S1 | Queue and libraries disagree in both directions: 980 dispatchable queue rows without an entry, 1,129 dispatchable library rows without a queue row (1,935 rows in total) | High: dispatched agents work from a one-liner, and ready work is never dispatched | Two copies kept by hand; "edit both" is convention | None today. Section f, items 4 to 6 |
| S2 | The gate prints "OK: TODO queue/library structure clean" at exit 0 while carrying 133 drift WARNs, 111 unharvested reports and a ratchet WARN | High: green carries no information | Strict modes exist but are off by default; pairing is checked by report filename | Gate-hardness decision row is open; section f, items 7 and 18 |
| S3 | The queue file violates its own contract: 1,128 of 3,580 open rows are gated or untagged, and 366 (at `775ebb3`) to 369 (at `1a5c8e2`) are `[x]` | Medium | Nothing enforces the header's routing rules; the prune is a manual pass | Section f, items 4, 9, 10 |
| S4 | Dated harvest headings are back: 961 rows under four dated headings in the queue, 869 library rows under incident or dated headings, 2,366 under "untriaged" headings | Medium | Bulk harvests append under a new heading; the gate checks coverage, not placement | Open decision row `TODO_LIST.md:1399` (itself untagged in the queue); section f, items 11, 12, 15, 16 |
| S5 | The tag vocabulary is open: `[blocked:kanyunix]`, `[blocked:repro]`, `[verify-then-file]`, a `[decision→DECIDED …]` tag, 13 queue and 119 library rows without a bold title | Low to Medium | No closed vocabulary, no title check beyond one shape | Section f, items 10, 17 |
| S6 | Pool: 85 of 101 SystemNix tasks in the last 7 days were cancelled, 10 completed (probe) | Medium: dispatch capacity is mostly lost | Not investigated; an open row names a 30-minute context deadline | Section f, item 20 |
| S7 | The tq read model trails the journal by 21,202 facts (probe WARN); `tq stats` counters are empty | Low | Not investigated | Section f, item 29 |

## e) WHAT WE SHOULD IMPROVE

Process and design (not bugs):

1. **One store, derived views.** Every item written once in its library; the queue, the NOW block and the pairing counts derived from it. Impact: removes the two-file write amplification and the drift class. Fix: the proposal behind question 2.
2. **A gate whose green means something.** Pairing by item (title now, id later), a closed tag vocabulary, a title check that survives `*`, and a non-zero exit once a surface is clean and regresses. Impact: turns 244 WARN lines into a small number of real failures.
3. **One measurement command.** The split-brain table belongs in `scripts/backlog-flow.sh` as a standing leg with a fixture, not in a chat session's scratch directory.
4. **Analysis discipline** (self-applied): validate a pipeline against one known value before reading any output; print aggregates only after that check; use fixed-string matching for titles; keep each attempt's intermediates in its own directory or trash them at once; pin HEAD and boot before the first number.

Self-review, the twelve questions answered:

1. **What did you forget?** To read the pool parser before asserting compatibility; to run the prune dry-run before recommending it; to enumerate the tooling the proposal touches (gate, flow script, prune script, probe, pre-commit legs, docs-health skill, and the routed arrows in status reports that name queue rows by title; none of this is enumerated); to pin HEAD at the start; to check `docs/status/` for a parallel session before answering (done for this report: the four reports since 06:46 mention the queue only in their harvest lines); to clean the scratch directory between attempts.
2. **What is stupid that we do anyway?** Keeping two copies of every item by hand and maintaining three lints about the duplication (the decision row says so itself); a gate that says "clean" with 244 WARN lines; "untriaged" as a permanent section in all ten libraries; a ratchet that only warns while the queue sits above it; measuring pairing by report filename.
3. **What could you have done better?** The seven pipeline slips (six bugs plus one stale membership file); labels from memory; recommending actions whose tools I had not run.
4. **What could you still improve?** Everything in section f that has no row yet, starting with items 3, 7 and 8.
5. **Did you lie?** No deliberate lie. The chat answer presented two imprecise labels and two unverified assertions as fact (D2, D3); they are corrected here.
6. **How can we be less stupid?** Items 1 to 3 of this section.
7. **Ghost systems** (exist, not wired): the gate's strict modes (`CHECK_TODO_PAIRING`, `CHECK_TODO_HARVEST`, `CHECK_TODO_RATCHET`) are off by default; `scripts/check-todo-bulk.sh` binds only hook-run commits while the auto-commit daemon commits with `--no-verify` (per AGENTS.md; not re-verified here); the queue header's routing rules have no enforcement; the flow script's same-title pairing exists only for the block; `## Prioritized` sections hold 343 rows and nothing reads them; the docs-gates battery the docs-health skill prescribes is not wired in this repo (no hit in `.githooks/pre-commit`, `flake/parts`, `scripts`; whether that is intended is not verified).
8. **Scope creep?** The first answer grew from a question into a four-step migration path. Useful as decision material, but ahead of its own verification.
9. **Did we remove something useful?** No. Only this session's own polluted scratch files were trashed.
10. **Split brains created?** None by this session in the repo. Pre-existing and noticed: the queue↔library twin (by design), two tag parsers that disagree by about 20 rows (flow script against a positional parse), and this report against the earlier chat answer, which it supersedes.
11. **Tests?** No code changed, so no test run applies. The analysis had no selftest; a `--pairing` leg with a fixture in `backlog-flow.sh` would make the number re-derivable.
12. **Inherited claims re-verified?** The gate, flow and join numbers were run fresh. The ruling pack's "27 of 27 batches from lines 152–601" and v6's figures are inherited and labelled so. The CI failure class was re-read from the run log.

## f) Next tasks

Ranked by impact. "Coverage" names the open row or plan task that already holds the item (grep-verified at `1a5c8e2`); "none" means no open row matched the search phrase. Items after 20 are ROADMAP fuel unless ruled.

| # | Task | Impact | Effort | Category | Coverage |
| --- | --- | --- | --- | --- | --- |
| 1 | Rule on the 2026-11-07 block: keep, re-park library-only, or re-park and stamp | Critical | owner | Decision | `[decision]` row `docs/todo/pipeline.md:1242`; ruling pack (recommends stamp); v6 T03/T04 |
| 2 | Rule on the single-source decision row with this report's join numbers | High | owner | Decision | `docs/todo/pipeline.md:1243` (annotated); v6 T27/M131 |
| 3 | Read `tq harvest`: accepted row grammar, selection order, untagged handling; write the three answers into row `pipeline.md:1243` | High | S | Documentation | none |
| 4 | Enforce the queue's ready-only contract: move the 649 gated and the untagged queue rows to library-only (scripted, dry-run, manifest) | High | M | Cleanup | none (v6 T04 covers the 428 block rows among them) |
| 5 | Make the store whole: file or close the 980 dispatchable queue-only rows in their libraries | High | L | Cleanup | related: entry-pairing rows |
| 6 | Triage the 1,047 library-only ready rows and 82 blocked-deploy rows: queue, retag or close (663 sit under untriaged headings) | High | L | Cleanup | v6 lanes T15 to T23 touch them as library rows; no row carries this framing |
| 7 | Gate v2: item-level pairing, tag agreement between twins, title regex that survives `*` | High | M | Quality | `[ready]` `TODO_LIST.md:1242` and `docs/todo/pipeline.md:251` (annotated) |
| 8 | `scripts/backlog-flow.sh --pairing`: the split-brain table as a standing leg with a fixture | High | S | Quality | related: flow-script row |
| 9 | Prune the 369 `[x]` rows with `scripts/prune-done-todos.sh`, after its WARN-A blind spot is fixed | Medium | S | Cleanup | `TODO_LIST.md:2075` and four related rows |
| 10 | Tag the untagged queue rows (150 have a ready library twin); close the tag vocabulary in the gate | Medium | M | Quality | none |
| 11 | Decide the dated tail sections with the measured counts (961 rows under four dated headings) | Medium | owner | Decision | `TODO_LIST.md:1399` |
| 12 | Dissolve `## Libraries` and `### network / router` (2,688 rows) into domain sections or the store | Medium | M | Cleanup | none |
| 13 | Stable row ids: id placement against the pool grammar, a mint helper, a backfill | Medium | L | Feature | related: `docs/todo/upstream.md` row on a stable item ID across re-enqueues (pool task identity) |
| 14 | Write the single-source plan: one store, one id, one view; tooling blast radius; migration steps | Medium | M | Documentation | gated on item 2 |
| 15 | Retire `## Backlog (untriaged harvest)` in all ten libraries (2,366 rows) for Prioritized plus Open and tags | Medium | M | Cleanup | none |
| 16 | File the 869 library rows under incident or dated headings under the domain that owns the fix | Medium | M | Cleanup | none |
| 17 | Restore titles for the 13 queue and 119 library rows without a bold title (malformed markers at `TODO_LIST.md:1141`, `:2955`, `:300`) | Medium | S | Quality | related: stray-continuation guard row |
| 18 | Ratchet: lower the cap to the real count after items 4 and 5, then run it strict | Medium | S | Quality | gate-hardness decision row |
| 19 | Annotate the 112 unharvested §f reports without minting rows | Medium | L | Documentation | NOW bullet; existing sweep row |
| 20 | Classify the 85 pool cancellations of the last 7 days | Medium | M | Bug | existing row on the 30-minute context deadline |
| 21 | v6 T25 retro: the +7-day re-measure was due 2026-12-02; run flow and probe, write the errata | Medium | S | Process | plan task; no row found |
| 22 | Verify and close the open row "scripts/backlog-flow.sh: one command for the inflow and drain tables" (the script ran rc 0 twice today) | Low | S | Cleanup | that row |
| 23 | Reconcile the two tag parsers (ready 2,452 against 2,471; untagged 434 against 404) | Low | S | Quality | none |
| 24 | Bank the awk create-on-reference trap in the AGENTS.md quote-scrutiny bullet | Low | S | Documentation | none |
| 25 | Move the library index table from its place after about 1,260 queue rows (`TODO_LIST.md:1263` at `599d597`) to the top of the file | Low | S | Documentation | none |
| 26 | Gate summary line: print the WARN counts, or exit non-zero above a threshold | Low | S | Quality | none |
| 27 | `## Prioritized` sections: make them the pool's second tier or delete them | Low | M | Decision | none |
| 28 | Re-rank the NOW block once items 1 and 2 are ruled | Low | S | Process | n/a |
| 29 | tq read-model lag of 21,202 facts: find the cause or record it as accepted | Low | M | Bug | not checked |
| 30 | Decide whether to wire the docs-gates battery or record the local gate as its equivalent | Low | S | Decision | not checked |
| 31 | Re-run the title join after items 4 to 6 and record before and after | Low | S | Documentation | none |

## g) Questions

1. **The block ruling** (v6 T03): keep the 1,493 open rows of the 2026-11-07 block in the queue, re-park them library-only, or re-park and stamp them? Tried: read the ruling pack and v6; the pack recommends stamp; the decision row `docs/todo/pipeline.md:1242` is still open and the ruling is owner-owned.
2. **The queue as a generated view**: do you want `TODO_LIST.md` to become a file only a script writes (hand edits rejected by the gate), and should that proposal move ahead of the sweep lanes (v6 T16 to T24) instead of waiting in the tail as T27/M131? Tried: measured what the two-file model costs (section a, item 5); I cannot decide your appetite for a machine-written queue or its rank.
3. **What a ready tag in a library means** once the block is ruled: "dispatchable, the queue must carry it" (then 1,047 rows are contract violations to verify and queue) or "open, not queued" (then the queue contract in AGENTS.md needs that exception)? Tried: AGENTS.md says the queue holds every agent-actionable ready item; v6 T15 says annotate instead of rowing; the two readings conflict, and 87 of the rows sit under `## Prioritized`.

## Evidence: how to reproduce

- Flow and gate at a rev: `bash scripts/backlog-flow.sh` (prints the open-row table, the block share and the gate counts).
- Gate alone: `bash scripts/check-todo-system.sh`.
- The join at `775ebb3`: check out that rev, then for each surface print `tag<TAB>title<TAB>line` for every `- [ ]` row (title = text between the first `**` and the next `**`), `sort -u` both title columns, and `comm` them. Do not use `[^*]+` as the title body: 66 titles contain a `*`.
- Recompute every class count from the final parser output with byte-exact tests or `LC_ALL=C comm`. A membership file left by an earlier attempt gave this session its wrong digits (D6).
- Scratch: `~/.cache/todo-structure/` holds `q.tsv`, `l.tsv`, `qt`, `lt`, `both`, `qonly`, `lonly`, `classes.tsv`, `gate.txt`, `flow.txt`, `flow-1032.txt`.

## Harvest log

Self-harvest at authoring time, under the intake rule (at most 3 new queue rows per session and at least as many closed; this session closed zero, so its budget is zero).

- **Annotated, not minted:** `docs/todo/pipeline.md:1243` (single-source decision row) and the paired rows `TODO_LIST.md:1242` + `docs/todo/pipeline.md:251` (gate v2) now cite this report with the measured numbers.
- **Already covered by an open row or plan task:** items 1, 2, 7, 9, 11, 13, 19, 20, 21, 22.
- **Deliberately NOT HARVESTED** (no row minted) because of the zero intake budget: items 3, 4, 5, 6, 8, 10, 12, 14, 15, 16, 17, 18, 23 to 31. They are to be minted by a session with budget, or on owner instruction. Items 4, 5, 12, 14 and 18 wait on the rulings in questions 1 and 2.
- **ROADMAP fuel** unless ruled: items 23 to 31.

## Post-write verification

- Edited rows: `TODO_LIST.md:1242` and `docs/todo/pipeline.md:251`, `:1243` each remain one physical line with one appended UPDATE clause; the edits changed no line count (`TODO_LIST.md` 4,122 lines, `docs/todo/pipeline.md` 1,285).
- Formatter: `nix fmt -- <this file>` printed "formatted 1 files (0 changed)". The two row files were deliberately not passed to it: a reformat of a shared 1.6 MB file is not this session's call.
- Commits: no manual commit and no amend (harness contract). The auto-commit daemon landed the first version of this report as `6b6e875` at 10:53 (it still carried the pre-correction join digits of D6), the corrected version as `25fe9e3` at 11:02, and the three row annotations as `599d597` at 11:11. `6b6e875` also carries another session's four-line change to a different status report.
- Gate after the edits (`bash scripts/check-todo-system.sh`, HEAD `599d597`): rc 0; ratchet WARN unchanged (3,580 against 3,555); drift WARNs unchanged at 133, so the new citation in the queue row is matched by its library twin; unharvested 113, the earlier set plus two reports of other sessions (`2026-12-03_07-19_…`, `2026-12-03_10-43_…`); this report is not listed, because it carries this harvest log and is cited by three rows.
- One more slip while verifying: a typed `${PIPESTATUS[0]}` in the tool shell (documented in AGENTS.md as unsupported); the formatter's own output line is the evidence used above.
