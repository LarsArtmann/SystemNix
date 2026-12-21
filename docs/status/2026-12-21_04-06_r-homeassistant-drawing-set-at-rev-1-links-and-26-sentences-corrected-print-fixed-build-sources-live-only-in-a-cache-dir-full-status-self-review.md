# The r/homeassistant drawing set is at revision 1: every link loads, 26 sentences are corrected and the whole set prints; the build sources exist only in a cache directory (full status and self-review, 2026-12-21 04:06)

**Scope.** This report describes one session's work: the task "study r/homeassistant and write down all interesting ideas into a fun, non-standard HTML report", its review after the owner asked "Is this report superb?", and what the session noticed on the way. It is written at 2026-12-21 04:06 CET on `3dd5458db` (`git rev-parse --short HEAD`, run before the file was written).

**Verified here, with the command or artifact:**

- The committed report `docs/research/2026-12-20_reddit-homeassistant-ideas.html` is byte-identical to the last build that passed the browser harness (`cmp`, 33 of 33 checks, `out/verify-repo-stdout.txt` in the evidence directory, run on the repo file at about 04:00).
- Every number in the idea prose (44 figures) matches a post score, a comment count or a comment score of its cited thread (a script over `posts.jsonl` and the 448 `tree-*.json` files, 03:3x).
- Every quoted line (10) is verbatim in its cited thread (`python3 audit.py`, 10 of 10).
- The idea data of the committed file differs from its first committed version `c94110f5e` in 25 ideas and in three fields only (`needs`, `note`, `what`); the stats and all other data are unchanged (a field-by-field diff, 04:10).
- A full print of the pre-revision build is 33 A4 pages; all 33 pages were looked at as two contact sheets (`pdf.mjs`, `pdftoppm`, 02:5x). The title block text changed afterwards; the print stylesheet did not.
- The todo gate and the research index were read by hand where nix could not run (see below).

**NOT verified here:**

- `checks.x86_64-linux.research-index` on the current tree: two runs timed out (rc 124 after 280 s and 240 s, `SQLite database is busy`), because other sessions hold the nix database under a load average of about 75. The check passed at landing time on 2026-12-20; its rule was replicated by hand at 03:5x (12 HTML files, 12 README rows, no difference). That is a reading of the rule, not the check.
- What the 114 idea texts say about their threads was checked for quotes, numbers and the sentences that were rewritten. The other sentences, and all of the room intros, the 11 general notes, the 12 demolition notes and the 10 classics, were not read word by word against the archive in this session.
- No browser other than Helium (Chromium 158) ran the report. No screen reader ran it. No person has read it.
- Whether `/home/lars/.cache` is part of any snapshot or backup set was not looked up; the report only says that the build sources are there.
- Nothing was deployed. Nothing of this session is in any store path.

## a) FULLY DONE

1. **The report, revision 1, is committed.** `docs/research/2026-12-20_reddit-homeassistant-ideas.html`: a self-contained drawing set (cover, key plan, twelve room schedules, legend, notes, demolition notes, takeoff, existing conditions, classics) over 31,355 archived posts and 448 threads; 114 ideas (60 new to this home, 42 building on something here, 9 already here, 3 marked as a limit). First committed in `c94110f5e` (2026-12-20 18:53), revision 1 in `2a4f7f183` (2026-12-21 03:55). Evidence: 33 of 33 harness checks on the committed file.
2. **Archive links repaired.** The lookup needs the `t3_` prefix; without it every archive link of the first version landed on an empty search. Proven by loading `t3_1y2veuk` and `t3_1x0ze77` in a real browser; pinned by the harness check `links well formed`.
3. **Twenty-six sentences corrected after a review against the sources.** Sixteen redlines about this home said what the repo does not say (a pulse in the health series, a bathroom sensor, a phone calendar, a pet, a local model in this report's making); three figures were comment scores printed as post scores; four superlatives could not be held ("the year's most agreed automation", "the most upvoted conversion story", "the most upvoted cautionary tale", "the most built living room automation"); one sentence traced to nothing ("a 2021 classic on a framed Kindle"); one hardware sentence named a "Steamer" where the thread says Steam. One spelling error (`dimnable`, twice) fixed. Evidence: the diff against `c94110f5e` names 25 changed ideas.
4. **Accessibility and layout repairs.** Tertiary text in light mode darkened to 4.5:1 or more; the dark-mode "crowd favourite" highlighter made visible; a skip link as the first focusable element; the junk cells of the takeoff stats replaced by eight whole ones; the timeline no longer prints a linked title it just restated; the "existing conditions" sheet shows one button per idea instead of shared chips; content no longer scrolls visibly above the sticky toolbar; every sheet sits inside one `main`. All pinned by harness checks (contrast light and dark, skip link order, eight cells, main scope).
5. **Keyboard operation proven with real key events.** Enter on a focused idea opens its dialog with the right title, Escape closes it, and the focus returns to the idea (harness check added at 04:0x; the first run failed because the harness sent the key wrongly, not the page).
6. **Print repaired.** The key plan drawing prints on its own page; the skip link no longer prints on every page; headings stay with their text; every back sheet starts on a new page. The set-only print stays at two pages.
7. **Two lost ideas recovered.** A rewrite of the idea files dropped two (114 became 112); they were restored from the committed build's embedded data, and the builder now refuses a count it does not expect (`EXPECTED_IDEAS` in `build.py`). The loss never reached the repo: the repo file was not rebuilt between the drop and the recovery.
8. **Records written.** README row for the report (`c94110f5e`); two lesson bullets in `AGENTS.md` (`86ff0a1ad`, `21c4b1d55`); one line in `CHANGELOG.md` (`2a4f7f183`); this report and its index entry.
9. **Cleanup.** The throwaway browser profile is trashed and purged; no headless browser names it (`pgrep -f 'homeassistant-ideas/[p]rofile'`, 0).

## b) PARTIALLY DONE

1. **Verification depth.** Quotes, numbers and the rewritten sentences are proven; the rest of the prose is not read word by word against the archive. Remaining: about 100 idea texts, 12 room intros, 11 general notes, 12 demolition notes, 10 classics. Effort: L. No blocker; the archive is on disk.
2. **Durability of the build sources.** `build.py`, `src/` (template, stylesheet, script, four idea files) and the harness live in `/home/lars/.cache/homeassistant-ideas/` only (252 MB with the 448 comment trees; a copy of the final sources in `out/src-backup-final/` on the same disk). The repo holds the built page, from which the idea text can be recovered but not the build. Effort to finish: S once the owner says where (question 1).
3. **Print proof of revision 1.** The 33-page PDF was made before the title block changed; the stylesheet for print is the same. Regenerating and looking once more: S.
4. **The research index check.** Passed at landing; not re-proven on the current tree (nix database busy). Re-run in a quiet window: S.
5. **Self-review scope.** The `brutal-self-review` skill prescribes a review of the whole repository; only its questions were applied to this one artifact. A repo-wide review was not started and was not asked for by this task.

## c) NOT STARTED

1. **Building any idea.** The report adopts nothing by itself. Which idea comes first is the owner's choice (question 3).
2. **A convention for research sources.** No report under `docs/research/` ships its sources; whether one should is undecided.
3. **A second browser engine and a screen reader.** `closedby="any"` (click outside closes the dialog) and `light-dark()` are Chromium-tested only; in another engine the dialog would still close with Escape, which was not tried.
4. **A refresh of the report.** The README names three triggers (the year turning, a Zigbee or Thread coordinator arriving, an idea from the schedule being built); nothing watches them.
5. **A commit with a message of its own.** Every commit of this session is the daemon's `chore: auto-commit N changed file(s) (heuristic)`. The harness forbids commits without an explicit request, and `AGENTS.md` asks for amending such commits; the session followed the harness (question 2).
6. **Queue rows for the follow-ups.** None were minted: the intake rule asks a session to close as many rows as it mints, and this session closed none. The follow-ups are library rows and this report (see the harvest note).

## d) TOTALLY FUCKED UP

All of it is repaired in the committed tree; it is listed because it was published first and corrected afterwards.

1. **Every archive link was broken in the first version, for about seven hours** (`c94110f5e` 18:53 to the repair in `660d28c98` 01:56). Root cause: the link template dropped the `t3_` prefix, and the harness compared each href with the same wrong template. Severity: a reader following any "archive" link landed on an empty search; the thread links themselves worked. Lesson recorded in `AGENTS.md`.
2. **Sixteen statements about this home were wrong in the committed first version** (from `c94110f5e` at 18:53 until the rebuild in `660d28c98` at 01:56), among them that a sensor reads the bathroom, that the health series carries sleep and pulse, and that a phone calendar is connected. Severity: low (no secret, nothing configured from it), but they were false facts about the owner's house in a public repository. Root cause: redlines written from memory of the domain glossary instead of from the runbooks.
3. **One sentence about the report's own making was false:** "This report was made the same way, with the local and the remote models taking turns." No local model took part. Corrected in `660d28c98`.
4. **Two ideas were lost for about a quarter of an hour** in the working sources (never in the repo). Root cause: a rewrite that rebuilt each data file from a filtered list of the whole set, after a field had been edited in memory only. Caught by a harness literal, not by the builder; the builder has its own guard now.
5. **The whole-document print had never been looked at** before the review: page 2 was empty (the drawing was hidden), the skip link printed on every page, two headings were cut in two. Root cause: the print check printed only the chosen set.
6. **The harness had pinned defects as correct:** it expected nine stat cells because the page rendered nine (one was junk), and it was satisfied by hrefs built from the same template it should have doubted. Found by the earlier part of this session (`86ff0a1ad`).

Not this session's, noticed and left alone: an orphan headless Chromium (pid 178956, started 2026-12-20 20:18, cwd this repository, listening on a loopback port) belongs to no script of this session and was not stopped; the nix database was busy for the whole hour (load about 75), which is why the index check could not run; `TODO_LIST.md` counts 3,610 open lines by `^- \[ \]`, above the ratchet cap of 3,555 in `scripts/check-todo-system.sh`, and carries at least one `[x]` row (line 4205) that the contract says must not persist.

## e) WHAT WE SHOULD IMPROVE

1. **Prove a link by loading it.** A harness that derives the expected href from the same template as the page proves nothing. Impact: 260 broken links shipped for seven hours. Fix (done for this report): one real navigation per link template.
2. **Edit data in place, one file at a time, and pin the count.** Impact: two ideas lost silently. Fix (done): no cross-file rebuilds; the builder fails on an unexpected count.
3. **Grep the runbook before any sentence about the host.** Impact: 16 false statements published. Fix (done for this report): the rewording; a standing rule is in `AGENTS.md`.
4. **Match every number in prose against posts and comments, and say which it counts.** Impact: three figures mislabelled, one claim unsourced. The check exists as a throwaway script in the evidence directory; it could become a small reusable checker for generated reports.
5. **Review generated pages as a whole PDF, not as screenshots of chosen sections.** One contact sheet showed three defects in a minute. Next step: fold the PDF step into the harness (page count, drawing visible, no fixed element in print).
6. **A place for the sources of a generated report.** Today the repo keeps the artifact and the cache keeps the build; the next revision starts from a decompile. Needs the owner's decision (question 1).
7. **Two engine families for a page that uses this year's platform features.** A second browser run would tell whether `closedby` and `light-dark()` degrade as intended.
8. **Commit attribution for daemon-driven sessions.** Reports, lessons and changelog lines of this session are all in heuristic commits; `AGENTS.md` and the harness rule disagree, and every session pays for it (question 2).

## f) Next things (23, ranked by impact)

| #  | Task                                                                                                                                                                        | Impact | Effort | Category      |
| -- | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ------ | ------ | ------------- |
| 1  | Decide where the build sources of the r/homeassistant report live and put them there (`build.py`, `src/`, the harness; no comment trees)                                    | High   | S      | Documentation |
| 2  | Read the remaining prose of the report against the archive word by word: about 100 idea texts, 12 room intros, 11 general notes, 12 demolition notes, 10 classics           | High   | L      | Quality       |
| 3  | Decide whether the first idea is built from the schedule, and which one                                                                                                     | High   | S      | Decision      |
| 4  | Build 110.8 "on is not On": a test that fails the Home Assistant config gate on a quoted state word                                                                         | Medium | S      | Bug           |
| 5  | Build 110.16 "Ask the human before the logs": name every automation for the person it will interrupt                                                                        | Medium | S      | Feature       |
| 6  | Build 110.11 "Boring sensors first": the list for this house (rack leak, kitchen leak, freezer temperature) as a schedule row in the runbook                                | Medium | S      | Documentation |
| 7  | Build 102.6 "Motion lights only where they earn their keep": the rule for the first light (hallway and storage before living room)                                          | Medium | S      | Feature       |
| 8  | Build 112.10 "The silly ones, on purpose": one deliberate joke automation on the speaker                                                                                    | Low    | S      | Feature       |
| 9  | Regenerate the revision 1 PDF and look at the contact sheet once                                                                                                            | Medium | S      | Quality       |
| 10 | Fold the PDF print check into the harness (page count, drawing visible, nothing fixed in print)                                                                             | Medium | M      | Quality       |
| 11 | Run the harness once in a second browser engine                                                                                                                             | Medium | M      | Quality       |
| 12 | Run the report once through a screen reader and write down what breaks                                                                                                      | Medium | M      | Quality       |
| 13 | Re-run `checks.x86_64-linux.research-index` in a quiet nix window                                                                                                           | Medium | S      | Quality       |
| 14 | Make the number check of this session a small reusable checker for generated reports                                                                                        | Low    | M      | Quality       |
| 15 | Rule on commit messages for daemon-driven sessions (question 2)                                                                                                             | Medium | S      | Decision      |
| 16 | Stop the orphan headless Chromium (pid 178956) by pid after reading who started it, and trash its profile                                                                   | Medium | S      | Cleanup       |
| 17 | Give the research index check a path that survives a busy nix database (a longer timeout or a quiescent window)                                                             | Low    | S      | Pipeline      |
| 18 | Refresh the report when one of the README's three triggers fires                                                                                                            | Low    | M      | Documentation |
| 19 | Prune the `[x]` row at `TODO_LIST.md` line 4205 to the changelog, as the contract asks                                                                                      | Low    | S      | Cleanup       |
| 20 | Bring the queue back under its ratchet cap (3,610 open lines by a plain grep against 3,555)                                                                                 | Medium | L      | Cleanup       |
| 21 | Decide whether the drawing-set form is reused for another source (question 3)                                                                                               | Low    | S      | Decision      |
| 22 | Find out whether `/home/lars/.cache` is in a snapshot or backup set, and write the answer next to the evidence-directory rule in `AGENTS.md`                                | Low    | S      | Documentation |
| 23 | Move the long report-specific detail of the two new `AGENTS.md` bullets into `docs/agents/` if the context-tax decision (pipeline library, "AGENTS.md context tax") says so | Low    | M      | Documentation |

The seven build items (4 to 8 and their kin) are the ideas of the schedule that need nothing bought and take an afternoon; their marks are the report's.

## g) Questions

1. **Where should the build sources of this report live?** I looked for a convention: none of the twelve reports under `docs/research/` ships sources, and I found no rule for or against `.py` and `.js` files outside `scripts/`. The repository is public; the sources hold the curated text (already public inside the report) and no comment trees. Options: a `src/` directory beside the report, a private repository, or nowhere (the report alone is kept). Until you answer, the sources stay in the cache directory.
2. **Whose rule wins on commits: the harness or `AGENTS.md`?** The harness forbids a commit without an explicit request; `AGENTS.md` asks to amend the daemon's heuristic commit into a proper message. This session followed the harness, so the report, two lessons and a changelog line sit in `chore: auto-commit` commits. Shall I amend on request in future, or do you accept heuristic history for agent sessions?
3. **Is the drawing-set form what you wanted, and should it be reused?** The report is a reading set with a redline per idea, not a top-ten list. If the form works for you, the same build can draw another source (a subreddit, a mailing list, a year of issues); if not, the next report should be shaped differently, and I would like to know which part missed.

## Harvest note

Section (f) was harvested at authoring time as the TODO contract asks, with one deliberate exception. No queue row was minted: the queue's intake rule asks a session to close as many rows as it mints, and this session closed none. Four library rows carry the owner-gated items (`docs/todo/pipeline.md`: the sources, the commit ruling, the depth of verification; `docs/todo/services.md`: the first idea to build). Items 9 to 20 are agent work that the next session with a closed row to spend may mint from this table; they are deliberately not in the queue for that reason. Item 3 and question 3 are the same decision and have one row.

## Corrections after writing (2026-12-21, 05:55 CET)

Appended, the original text above left as it was written.

1. **Section (d), the "orphan headless Chromium", is wrong, and item 16 of section (f) is void.** The process (pid 178956) runs as the user `hermes` inside a Hermes worker job's scope (`/user.slice/user-975.slice/user@975.service/app.slice/hermes-worker-cron-…-exec-….scope`, read from `/proc/178956/cgroup`) with its own profile directory; it is a service's browser that starts with its unit, not a leftover. Its debugging port is 9322 on loopback, not 39041. Nothing was stopped.
2. **The owner lives in an apartment with no garden (owner, 2026-12-21 05:04).** The report's garden sheet is corrected in revision 2: nine redlines rewritten, the sheet's header says the room is not here, the only-new filter leaves the garden out, the count of ideas that build on something here reads 40 instead of 42 beside a count of the nine that wait. The harness grew to 34 checks (34 of 34 on the committed build).
3. **Section (b) 3 and item 13:** the 33-page PDF of revision 2 was printed and looked at as two contact sheets. Three pages carry a single item or a line each (the tail of a sheet); a print-quality item for the plan, not a defect of the content.
4. **Section (b) 4 and item 13:** `checks.x86_64-linux.research-index` passed at 05:44 on the tree with revision 2 (`nix build --no-link .#checks.x86_64-linux.research-index`, rc 0, in a quieter minute at load 12).
5. **Section (b) 2 and item 22:** `/home/lars/.cache` is the `@cache-home` subvolume: outside every snapshot (`platforms/nixos/system/snapshots.nix`, `cacheSubvolumes`) and excluded from the offsite Borg job (`platforms/nixos/system/backup.nix`), so the evidence directory had no second copy. The build sources (244 KB) now have one under `~/.local/state/research-sources/2026-12-20_reddit-homeassistant-ideas/` on the root subvolume; where they finally live is still question 1.
6. **Item 19 is larger than written:** `TODO_LIST.md` holds 432 `[x]` rows by `grep -c -E '^- \[x\]'`, not one.

Plan for what follows (2026-12-21 07:14): `docs/planning/2026-12-21_07-14_SUPERB-homeassistant-ideas-truth-for-an-apartment-first-build-and-proof-pareto-plan.md` (21 tasks, 126 steps, with the errata of section 6 above).
