# NixCon talk read against SystemNix: the HTML report is landed, indexed and verified; two of my counts were wrong on the first pass, and one format run of mine truncated an AGENTS.md table row for 34 minutes before I repaired it (full status + self-review)

**Date:** 2026-12-15 02:47 CET (`date` CLI). **Session window:** 2026-12-14 05:46:56 to 07:43:25 CET for the first run (start and end read from the session store; the run ended on the model provider's five-hour usage limit), resumed 12:58 to 13:25 and 21:47 to about 21:58 (compacted once on the way), report written at 02:47 after the owner's request.
**Task:** "`https://www.youtube.com/watch?v=-pKTCe5vv08` seems interesting, how could we apply these ideas to this project? Write a .html report!`", then twice: "READ, UNDERSTAND, RESEARCH, REFLECT. Break this down into multiple actionable steps. Execute and Verify them one step at a time. Repeat until done."
**Scope of this report:** only this session's own run: the research, the report, its index row, the two `AGENTS.md` lessons, and the damage my format step did and its repair. Nothing else was researched; other sessions' work is mentioned only where it crossed mine.
**Tree state:** HEAD `107f476c2` at report time. `git status --short` is EMPTY at 02:47; this report is the session's only uncommitted file. The session made no commit itself: every commit below is the auto-commit daemon's, and each carries only files named here.
**Owner instruction at report time:** "THEN WAIT FOR INSTRUCTIONS". Nothing further is started after this file.

**Verified here (command, when, result):**
- Report file in the tree and unchanged since placement: `git log -- <report>` shows one commit `bb80f3f`; `wc -c` 78,889 bytes; `cmp` against my final splice said identical at 21:5x on 2026-12-14.
- Report mechanics at splice time: `splice-report.sh --lint-report` rc 0; `check-report-citations.sh` 47 citations found, 42 unique, 42 resolved, 0 failed; an `html.parser` walk gave 0 tag mismatches, 0 duplicate ids, 0 dangling anchors, 0 inline styles or handlers.
- Rendering: 9 screenshots of the full page at 1400 px (headless Helium, throwaway profile, trashed afterwards), each viewed.
- Index gate: `nix build .#checks.x86_64-linux.research-index --no-link --print-out-paths` rc 0 at 12:15:31 to 12:15:44 and again rc 0 at about 21:55 on 2026-12-14.
- Formatting: `dprint check docs/research/README.md` rc 0 (re-read 21:5x). `dprint check AGENTS.md` rc 20 at 21:5x, and a format run on a copy under `~/.cache/` changed 6 lines (71 to 77) and lost 0 non-filler words.
- `AGENTS.md` integrity: a word-multiset diff against `ecc77c1` (the commit before my first edit) lists 0 non-filler words lost; the Pre-deploy row equals the original once `\|` is read as a pipe.
- Pipe trap reproduced: a three-column scratch table; `dprint fmt` on the raw form went from 51 to 49 words, on the escaped form stayed at 51.
- Live Pocket ID: `pgrep -af pocket-id` through `scripts/redact-argv.sh` names the running binary `pocket-id-2.19.3` (02:4x).
- Session facts read back from `.crush/crush.db` (read-only, time-windowed, then attributed by `session_id`): the 429 at 05:57:53, the search subagent's failed fetches at 05:56:39, and the fact that none of the provider-limit errors in that window belongs to the subagent (one is this session's own end at 07:43:25).
- `scripts/session-start-probe.sh` at 02:44, exit 0: 4 of 8 workflows green; 3597 open rows (2469 ready), net +12 in 7 days; the 2026-11-07 block 1480 open (41.1 %); pool budget spent today 0; pool tasks last 7 days 63 (53 cancelled, 5 completed, 3 dead, 2 pending); 4 failed units (`activitywatch-data-to-pool`, `ha-speech-rehearsal`, `pim-sync`, `service-health-check`); one probe WARN (the `tq` read model trails the journal by 25,981 facts).

**NOT verified here:**
- Whether live Pocket ID holds clients no module declares: needs the static API key, which an agent shell cannot read.
- Whether the Forgejo CLI accepts the OAuth2 secret from an environment variable or stdin at the pinned version.
- Whether a real Pocket ID starts inside `runNixOSTest` without network.
- Whether a plain switch re-runs an active oneshot whose restart triggers changed (the repo's audit header and the upstream activation code read differently).
- BuildFlow as a whole: `buildflow --build-mode dev` returned 69 on a tool timeout, 13 steps skipped. Only three single steps ran: `lychee` rc 0, `md-go-validator` rc 0, `dprint-format` rc 69 with 448 unformatted files tree-wide (pre-existing).
- `nix flake check` was not run for this change (docs and one memory file only); the hook skips that walk for `docs/` paths anyway (section e).
- Why the search subagent could not return the captions: I wrote a cause into `AGENTS.md` on 2026-12-14 that I could not prove, and removed it again at 02:45 (section d).
- How the search subagent's run ended: its last stored message is at 06:15:12; I hold no record of its exit reason.

## Verdict in five lines

1. The deliverable is complete and in the tree: `docs/research/2026-12-14_the-state-nixos-wont-manage-applicability.html`, indexed in `docs/research/README.md`, every citation resolved, rendered and read page by page.
2. The answer to the owner's question: take the idea, not the dependency. This repo already has the talk's readiness gates, file-only secrets and loud failed converges. What it lacks is a record of what Nix declared, so nothing in it can revoke. Three steps need no new dependency: a managed set per provisioner with a two-run-confirm prune, a per-provisioner pin of the API version it was verified against, and a first-boot VM test with a real Pocket ID. The Forgejo pairing of `declarative-runtime` is a VM trial for when a trigger fires.
3. Two of my counts were wrong on the first pass (48 units, 17 OIDC entries) and were recomputed to 49 and 16 before the report was placed; the appendix carries the commands.
4. One step of mine damaged the repo's main memory file: `dprint fmt AGENTS.md` cut the last 635 characters off the Pre-deploy row of the Prevention Layers table at 12:32, the daemon committed it, and I found it half an hour later by a word-level diff and repaired it at 13:06. Nothing else was lost.
5. Nothing of the report's proposals is started or queued. That is the owner's decision.

## a) Fully done (each line says how it was verified)

| # | What | How verified |
| --- | --- | --- |
| a1 | Research: talk transcript (auto-captions via the store's `yt-dlp`), the `declarative-runtime` repository at its main branch, five Terraform providers, the pinned nixpkgs provider list, and this repo's provisioners read at source level | sources kept under `~/.cache/video-report/-pKTCe5vv08/` (`transcript-stamped.txt`, `dr-README.md`, `dr/`, `prov/`, `meta.json`) |
| a2 | HTML report written in five parts, spliced into the html-report-kit editorial template, 9 sections, 7 tables, 5 findings, 5 steps, about 4,400 words | commit `bb80f3f`, 2,132 lines |
| a3 | Report mechanics: template lint, 42 of 42 citations resolved, tag balance, anchors, no inline style or script | lint rc 0 and citation checker at splice time; `html.parser` walk, 0 findings |
| a4 | Rendering checked in a real browser, every section down to the footer | 9 screenshots viewed (kept in `~/.cache/video-report/-pKTCe5vv08/shot/`) |
| a5 | Counts in the report recomputed with the appendix commands: 49 units in the deploy loop, 16 OIDC registry entries in 16 modules, 22 of 163 service modules with curl and a oneshot, 50 `LoadCredential` bindings in 21 files | commands in the report's appendix A, run 11:55 to 12:00 on 2026-12-14 |
| a6 | Index row in `docs/research/README.md`, table formatted, both in place before any gate ran | `bb80f3f` (row), `d8faf15` (format); `dprint check` rc 0 |
| a7 | The `research-index` flake check builds | rc 0 twice, 13 s each |
| a8 | Two lessons written into `AGENTS.md`: the research-report workflow, and how to pull a YouTube transcript | `7e94bac`, then `f367d7c`, `387dc10`, `107f476` |
| a9 | The truncated Pre-deploy row restored with the pipe escaped, and the trap recorded with its reproduction | `f367d7c`; word diff against `ecc77c1` loses 0 non-filler words |
| a10 | The Pocket ID version of the deployed generation, one of the research report's "not verified" items | running binary `pocket-id-2.19.3`, read 02:4x; so the first-party provider 3.x is not for this host yet |

## b) Partially done

| # | What works now | What remains open | Blocker | Effort |
| --- | --- | --- | --- | --- |
| b1 | The research report names its own unverified items; one of them is closed by a10 above | Three stay open: undeclared live Pocket ID clients, the Forgejo CLI secret source, a real Pocket ID inside `runNixOSTest` | the first needs the API key (owner-run); the other two were not attempted | S, S, L |
| b2 | My part of `AGENTS.md` is formatted and formatter-stable (a format run on a copy changes no word) | Lines 71 to 77, the architecture tree another session edited, fail `dprint check`; formatting them is content-neutral today | not my hunk; the owning session may still be on it | S |
| b3 | Three single BuildFlow steps ran on the tree: `lychee` rc 0, `md-go-validator` rc 0 | The whole-pipeline run stopped on `nix-flake-update` (tool `nix` killed after 1m22.9s), 13 steps skipped | tool timeout under load, not this change | S to re-run |
| b4 | Session-start probe run at 02:44 with its numbers in the scope line | It was not run, or its run left no trace, at the session start on 2026-12-14 | process miss, section e | none |

## c) Not started

- Every proposal of the report: the managed set with prune, the convergence class parameter, the `verifiedAgainst` pin, the first-boot VM test, the Forgejo VM trial, the watch item. Why: the research report is reference only, as the 2026-10-28 NFS assessment was, and the owner decides what is queued. Priority is the owner's call (question 1).
- No TODO row minted, none closed. See the harvest log at the end.

## d) Totally fucked up

**d1. I truncated a row of `AGENTS.md`, and it sat in HEAD for 34 minutes.**
- What: `dprint fmt AGENTS.md` at 12:32 realigned 35 table rows and cut the last 635 characters off the Pre-deploy row of the Prevention Layers table, the text from the open-row `grep -q` pipeline through the section 16 and section 19 gate descriptions. Committed by the daemon as `4580214`.
- Severity: no service affected, but it was silent data loss in the file every session reads first. Any session reading that row between 12:32:15 and 13:06:33 missed three gate descriptions.
- Root cause: the row carried a pipe inside a code span. In a markdown table that pipe ends the cell; the formatter treated the rest as an overflow column and dropped it. Reproduced on a scratch table (51 words to 49).
- My part in it: I judged the format run by a line count and by the first 30 lines of the `dprint check` output, which cut off before that table. A word-level diff, run half an hour later while auditing "table-only" changes, showed the loss.
- Mitigation: repaired in `f367d7c` with the pipe written as `\|`; proven equal to the original; the trap and the rule (format a copy, compare word multisets, never line counts) are in `AGENTS.md`.

**d2. Two counts were wrong on the first pass.** 48 provisioner units (the last loop token ends in a semicolon and did not match my pattern; it is 49) and 17 OIDC client declarations in 15 modules (two of the hits were consumer settings and one entry was written as an expression; it is 16 entries in 16 modules). Both caught by my own recount before placement. A grep count had been taken for a classified count, twice in one report.

**d3. An inference stood in `AGENTS.md` as a fact for 14 hours 19 minutes.** The transcript bullet said the search subagent's tool "loses bodies over 50 KB". That was my explanation of its failure, not an observation. Reading the session store again at 02:3x showed its fetches failing on name resolution and a 403, and no record of a size limit. Corrected in `107f476`.

**d4. The sanctioned format path lost the race against the auto-commit daemon.** I staged the README and ran `buildflow -s dprint-format --fix --staged-only`; the daemon had already committed the unaligned row (`bb80f3f`, 12:03:19), so the step had nothing staged to format. The README was unformatted in HEAD for 10 minutes, then formatted by `dprint fmt` on that one file (`d8faf15`).

**d5. The caption detour, and a wrong attribution that stood in the first draft of this report.** `fetch` on the watch URL returned an empty body. The background search subagent's own fetches failed on name resolution and a 403 (05:56:39), and it never returned captions (its last stored message is 06:15:12). The working path was one call to a `yt-dlp` that is in the store but not on PATH (05:56), then the `en-orig` captions; a second language, `en`, was refused with HTTP 429 at 05:57:53. My first draft of this section blamed three provider-limit errors in the session store on that subagent; the session ids show that all three belong to other sessions. One limit error is mine: the main session's first run ended on the five-hour usage limit at 07:43:25 (reset named as 17:46:20 by the error). The first draft was on disk for under ten minutes.

## e) What we should improve

| # | What is suboptimal | Impact | Suggested fix |
| --- | --- | --- | --- |
| e1 | The repo's main memory file is a markdown file with wide tables, and the formatter deletes table content when a cell holds a raw pipe inside backticks. Nothing warns before a format run | silent loss in the most-read file (d1) | a small pre-format check that lists table rows with an unescaped pipe inside a code span, wired as a leg before every `dprint` run on `AGENTS.md`, `README.md` and `TODO_LIST.md`; escape those pipes as `\|` |
| e2 | `checks.research-index` reads `docs/research` at evaluation (`flake/parts/checks/research-index.nix` lines 30 to 31, throws at 61), but `scripts/lib/eval-relevant-paths.sh` has no `docs` entry and the hook's skip uses that array (`.githooks/pre-commit` lines 553 to 555) | a hand-made commit that adds a report without its index row skips the one walk that would catch it | decide: add `docs/research` to the shared array (cost: the deploy heat-check then treats a new report as a hot tree for 5 minutes), or give the hook its own short list (question 2) |
| e3 | The auto-commit daemon commits within about 60 seconds and bypasses hooks, so every mistake is in HEAD within a minute and no gate sees it | d1 and d4 | format on a copy and compare words BEFORE a file is written to the tree; never stage first and format after |
| e4 | My counting: grep counts taken as classified counts | two wrong numbers in a report that would have shipped | for every count in a report, list the hits and classify them once; put the command and the exclusions in the appendix |
| e5 | My reading of tool output: `head` on a diff, line counts on a format run | hid d1 | read a formatter's or a checker's whole diff, or compare word multisets |
| e6 | Writing a cause into memory before it was proved | d3 | every sentence added to `AGENTS.md` cites what was seen, or says "not established" |
| e7 | Session length: one compaction and one cut-off as too long, with the truncation discovered only after the resume | the report was placed at 12:03 and the memory edits ran to 13:21 | stop after the deliverable; record lessons in a short second pass; checkpoint counts and evidence paths under `~/.cache/` before a long splice |

## f) Things to get done next

Ranked by impact, then effort. There are 22 real items here; padding the list to 50 would add noise, not work. Items 1 to 12 come from the report's own proposals, 13 to 17 from what this session noticed in the tree, 18 to 22 from its process.

| # | Task | Impact | Effort | Category |
| --- | --- | --- | --- | --- |
| 1 | Owner decides whether the report's apply-now steps are queued, and in which order (my recommendation: item 4 first, in report mode) | Critical | S | Decision |
| 2 | Managed set per provisioner for `pocket-id-provision`: a file of declared client ids, written after every successful converge, pruned only when an id is undeclared on two consecutive runs; start with a report mode that lists and revokes nothing | High | M | Feature |
| 3 | Convergence class as a parameter of `services.pocket-id-config.provision` (additive, create-only), so a rule is declared once and not written into each script | High | S | Feature |
| 4 | `verifiedAgainst` per provisioner: one option naming the service version its routes were read against, one evaluation warning when the pinned package has moved past it; SigNoz and Pocket ID first | High | M | Feature |
| 5 | First-boot VM test with the upstream Pocket ID module, the provisioner and one consumer; the `oauth2-proxy` test has been disabled since 2026-08-02 | High | L | Quality |
| 6 | Read whether the Forgejo CLI takes the OAuth2 secret from an environment variable or stdin at the pinned version; if it does, drop `--secret` from the argument vector of `forgejo-oidc-setup` | Medium | S then M | Bug |
| 7 | One VM test to settle whether a plain switch re-runs an active oneshot whose restart triggers changed (the audit header and the upstream activation code read differently) | Medium | M | Quality |
| 8 | Extend the managed set to `forgejo-oidc-setup` once the VM test of item 5 passes | Medium | M | Feature |
| 9 | Trial: the `declarative-runtime` Forgejo pairing in a VM, on its trigger (the canonical repository list outgrows a hand list, a second host needs the same repositories) | Medium | L | Feature |
| 10 | Watch item: Pocket ID v3 in the pinned nixpkgs and on the host, then the first-party provider 3.x (the host runs 2.19.3 today) | Medium | S | Documentation |
| 11 | Owner-run: count the live Pocket ID clients that no module declares, with the static key | Medium | S | Decision input |
| 12 | Read the `research-index` legs in `scripts/negative-test-lints.sh` and confirm they still cover a row without a file and a file without a row | Medium | S | Quality |
| 13 | Decide the eval-relevance of `docs/research` for the hook (e2): shared array or a hook-only list | High | S | Decision |
| 14 | Add the pre-format pipe check of e1 and escape the one remaining raw pipe family in table cells across `AGENTS.md`, `README.md`, `TODO_LIST.md` | High | S | Quality |
| 15 | Format lines 71 to 77 of `AGENTS.md` (another session's architecture-tree edit), on a proven content-neutral copy | Low | S | Cleanup |
| 16 | Give the "report plus index row" path a format step that runs before the file reaches the tree, or a path-scoped BuildFlow format mode (d4) | Medium | M | Quality |
| 17 | Tree-wide `dprint-format` is red with 448 files; owner decides on one whole-tree format in a quiet window or accepts it | Low | L | Decision |
| 18 | Run `scripts/session-start-probe.sh` at the start of every session and quote its numbers in the session's report (I did not) | Low | S | Process |
| 19 | Before dispatching a search subagent for a transcript, try the direct tool first (the store's `yt-dlp` solved in one step what the subagent never returned) | Low | S | Process |
| 20 | Add the live Pocket ID version (2.19.3) to the research report's "not verified" list as a dated appendix note, without rewriting the report | Low | S | Documentation |
| 21 | Re-run `buildflow --build-mode dev` once the box is calm, to replace the 69 of this session with a verdict | Low | S | Quality |
| 22 | Trash `~/.cache/video-report/-pKTCe5vv08/` after the owner has read the report (transcript, sources and nine screenshots) | Low | S | Cleanup |

## g) Questions I can not answer myself

1. **Intake.** Should items 2 to 5 of section f become TODO rows now, and which one first? I did not mint them: the research report is reference only by precedent, you asked me to wait, and the queue's own rule caps a session at three new rows while asking it to close as many. My recommendation is item 2 in report mode, because it is the one gap the talk names that nothing in this repo covers.
2. **Design.** For e2, should `docs/research` join the shared eval-relevance list (a hand commit that adds a report then runs the 17 to 25 minute flake walk, and a new report counts as a hot tree for the deploy watcher for five minutes), or should the hook get its own short list that the deploy watcher does not read? I can build either; the trade-off is yours.
3. **Access.** Can you run one command with the static Pocket ID key and paste only the count of clients, so item 11 stops being "not verified"? From the host, as a user who may read the key file: read the key into a shell variable, call the client list route of the admin API with it, and count the ids. I can not read that key from an agent shell, and no module in the tree lists what the instance holds today.

## Self-review (twelve questions, this session only)

1. **What did you forget?** The session-start probe at the start (b4). That a `head` cuts a diff (d1). To classify grep hits before counting them (d2). To prove a cause before writing it into memory (d3). That the daemon commits within a minute (d4).
2. **What is something that's stupid that we do anyway?** The most-read file in the repo is hand-edited by parallel sessions and formatted by a tool that drops table content on one unescaped pipe, with no check in front of it (e1). And the daemon commits every mistake into HEAD inside a minute, past every gate (e3).
3. **What could you have done better?** Formatted on a copy first and compared word multisets; read the whole `dprint check` diff; staged nothing before the format step; stopped after the report was placed and written the memory bullets in a short, separate pass.
4. **What could you still improve?** Items 14 and 13 of section f close the two gaps that let d1 happen and let an unindexed report through the hook. Both are small.
5. **Did you lie to you?** Not on purpose. Three statements were false while they stood: the first-pass counts (never published; corrected before placement), the "50 KB" cause (in `AGENTS.md` from `7e94bac` to `107f476`), and the first draft of d5, which blamed other sessions' provider limits on my subagent until I attributed the errors by session id. All three are corrected and named above.
6. **How can we be less stupid?** A mechanical check in front of the formatter (item 14), and a rule I now follow: a formatter's diff is read as words, never as lines.
7. **Ghost systems?** One, small: `checks.research-index` is a real gate that the commit path does not reach for a `docs/research`-only commit, because the hook's skip list does not know the directory (e2). Wiring it is item 13.
8. **Scope creep?** Yes, in one place: formatting the whole of `AGENTS.md` after adding two bullets. The bullets were in order under the memory rules; the format run was the step that cost.
9. **Did we remove something that was actually useful?** For 34 minutes, yes (d1). Restored and proven. Nothing else removed: the README's format run lost no word (checked against the commit before it).
10. **Split brains?** None created. One observed: the eval-relevance list and what the checks really read have drifted apart for one directory (e2).
11. **Tests?** No test was written. The test this session points at is a VM test for the restart-trigger question (item 7) and the first-boot test (item 5); for the trap, a fixture with a piped code span in front of the formatter (item 14).
12. **Did I re-verify inherited claims?** I re-read my own `AGENTS.md` sentences against the session store: the 429 held (05:57:53), the size-limit cause did not (d3, corrected in place). The research report's citations were all resolved by command before placement; its three open items are listed in the scope line.

## Harvest log

**NOT HARVESTED.** Section f carries 22 items and none was minted into `TODO_LIST.md` or a domain library, for three reasons: the owner's instruction at report time is to wait; the research report is reference only by the precedent of the 2026-10-28 NFS assessment, and its proposals need the owner's ruling (question 1); and the queue's intake rule allows three new rows a session. If the ruling is "queue them", items 2 to 5 route to `docs/todo/services.md` (items 2, 3, 8), `docs/todo/pipeline.md` (items 4 to 7, 12 to 14, 16), `docs/todo/ai-stack.md` is not touched, and items 10 and 17 are `[watch]` and `[decision]` rows, which the queue does not hold. Item 11 needs the owner.

## Evidence

- Report: `docs/research/2026-12-14_the-state-nixos-wont-manage-applicability.html` (commit `bb80f3f`).
- Index: `docs/research/README.md`, first row of "Integration & architecture studies" (`bb80f3f`, `d8faf15`).
- Memory: `AGENTS.md`, two bullets after the formatter bullet in Session Discipline (`7e94bac`, `f367d7c`, `387dc10`, `107f476`).
- Scratch, kept: `~/.cache/video-report/-pKTCe5vv08/` (`transcript-stamped.txt`, `meta.json`, `cap.en-orig.json3`, `dr-README.md`, `dr/`, `prov/`, `shot/`, `pipe/raw.md` and `pipe/esc.md`, `probe.out`).
- Session store reads: `.crush/crush.db`, table `messages`, column `parts`, `created_at` in seconds.
