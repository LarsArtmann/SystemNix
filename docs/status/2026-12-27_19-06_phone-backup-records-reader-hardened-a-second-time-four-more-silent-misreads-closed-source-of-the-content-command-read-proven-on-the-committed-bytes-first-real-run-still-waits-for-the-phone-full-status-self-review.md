# The phone backup's records reader is hardened a second time and proven on the bytes in the tree: four more ways to a wrong or misread file are closed, the source of Android's `content` command answers the format questions, and the first real run still waits for a phone that does not answer adb (2026-12-27 19:06)

**Scope.** This report covers one interactive session's work on the request "I want to backup my moto edge 60 phone to the HDD Pool" and on the standing question "What can we do without rooting?", from 14:48 on 2026-12-25 to 13:03 on 2026-12-27, with two interruptions for length and long pauses between. It describes `ef4edaeb0` (the short `HEAD` read at report time). It is the second report of the task: the first (`docs/status/2026-12-21_03-46_phone-backup-tool-in-tree-proven-against-a-fake-adb-only-no-byte-copied-phone-never-attached-hdd-pool-sat-unmounted-4h37-after-the-20-11-reboot-full-status-self-review.md`, with its appendices of 2026-12-22, 2026-12-24 and 2026-12-25/26) holds the tool's birth, the first real copy and the records export; this one holds the second hardening of the records reader and what the session did wrong on the way. Only the phone backup was worked on. Nothing else in the repository was read beyond what the work touched, and nothing was deployed, committed by hand or pushed.

**Verified here, at the time named:**

- The two scripts on `master`: `scripts/phone-backup.sh`, SHA-256 `37a413600ae13c7c`, and `scripts/test-phone-backup.sh`, `0380d33cfd578af9` (the first sixteen), read at 18:59 on 2026-12-27 and equal to the blobs of `HEAD`; `bash -n` on both rc 0 after the last edit (about 03:30 on 2026-12-26).
- The suite on the host on those bytes: `bash scripts/test-phone-backup.sh` as the transient unit `phone-backup-suite-7.service`, 03:33:52 to 03:54:38 CET on 2026-12-26, `phone-backup selftest OK`, rc 0: 345 assertions in 36 cases, 37 mutation legs (each fails its case at the assertion that guard works for), the comment-only control green; log `~/.cache/phone-backup/suite-full-7.out`.
- The same suite in the nix sandbox, from a detached worktree at `82274be95` (the commit that carries both blobs): `nix build --no-link --print-out-paths .#checks.x86_64-linux.phone-backup-selftest`, 03:56:44 to 04:16:45, rc 0, `/nix/store/ll7mh6szv2yk5djhf8rh1033w7kyzywd-phone-backup-selftest` from `/nix/store/ra1y7gbr0ji8any3z3iw41zj86s9p92w-phone-backup-selftest.drv`; its source (`wiif33rzg7qlh5g0md4w7pv3fp5df9hb-nk2vxw0ppd2z725y10afv8249gsfs9q8-source`) holds the same two SHA-256 sums, read back from the store at 04:19.
- The shared tree evaluates the same check: `nix eval --raw .#checks.x86_64-linux.phone-backup-selftest.drvPath` rc 0 at about 04:10 on 2026-12-26, `/nix/store/bic2c80s08qxiyzgslan6b2jxli1sajc-phone-backup-selftest.drv`. Compared with the built one field by field (`nix derivation show`, both files under `~/.cache/phone-backup/`): args, builder, system and the input derivations are the same, the environment differs in the two lines that copy the scripts out of the source and in `out`; that derivation's source holds the same two sums.
- shellcheck 0.11.0 (`/run/current-system/sw/bin/shellcheck`, the default severities): no finding in either file (about 03:30 on 2026-12-26). With `-o all --severity=warning` one warning stays in the tool, `SC2154` on a variable a helper assigns by name; the first proven bytes carried it too.
- The app from the shared tree: `nix run .#phone-backup -- --help` rc 0 at about 04:55 on 2026-12-26; its text names `--no-records`.
- Three gates that read the edited documents: `scripts/check-todo-system.sh` rc 0, "OK: TODO queue/library structure clean" (04:52 on 2026-12-26, before the rows of this report); `nix eval --raw .#checks.x86_64-linux.features-drift.drvPath` rc 0 and `nix build --no-link --print-out-paths .#checks.x86_64-linux.doc-counts` rc 0 (about 04:58).
- The formatter (`dprint fmt --stdin md`), each file compared word for word with its formatted form before anything was written: `docs/agents/storage.md`, `docs/todo/pixel6.md`, `AGENTS.md`, `docs/DOMAIN_LANGUAGE.md` and the report of 2026-12-21 (after its new appendix was given its blank lines) differ in nothing. In `CHANGELOG.md` the bullet of this work is one the formatter leaves alone; the 276 lines it would change belong to other sessions.
- The source of the phone's `content` command, on which the reader's rules rest (`cmds/content/src/com/android/commands/content/Content.java` of AOSP): read by this session at 19:00 on 2026-12-27 from the aosp-mirror's `master` on GitHub, and on 2026-12-25 through a search agent's extraction of android.googlesource.com and of the same mirror, which it called byte-identical.
- The formatter pass over the two scripts between 17:57 and 18:20 on 2026-12-25 (the daemon's commit `eefc2024c`): `git diff 0fa1920c5 HEAD -- scripts/phone-backup.sh scripts/test-phone-backup.sh` read, and both versions of each file compared once whitespace was removed (different) and once whitespace and semicolons were removed (identical: the tool `2a647a827b2f35bb`, the suite `3489817d3ad8d3b5`, SHA-256 of the stripped streams).
- The phone: `adb devices -l` and `adb mdns services` both empty at 02:20:17 on 2026-12-26 and at 13:03:02 on 2026-12-27.

**NOT verified here:**

- Everything the records export does on a real phone. This session never read one answer of the real `content` command: the counts of 2026-12-22 were counts, and no sample of a row was kept. The suite proves the reader against a fake adb that was written to answer like the AOSP source; whether Motorola's build of Android 17 prints the same is open.
- That the suite is green at the `HEAD` this report describes: the proof is of commit `82274be95`. The two scripts' hashes were read again at 18:59 on 2026-12-27 and are the same; nothing was re-run.
- `nix flake check` in any form, the CI workflows (the red ones are no gate), and whether the daemon pushed anything. This session pushed nothing.
- The status index's cadence (`docs-gates cadence`): this report adds one to the live reports; the count was not read.
- `scripts/session-start-probe.sh`: not run by this session.
- Whether the formatter pass of 2026-12-25 came from a continuation of this session or from another session. The session's record holds no such step; the time (about 18:10, between its interruption and its restart) and the files (only the two scripts it was proving) point to a continuation. Not established.

## a) FULLY DONE

All of it is on `master`, committed by the auto-commit daemon; the proof of every item below is the suite and the build named in the scope.

- **A column behind a multi-line value is read (defect D).** The column vote counts the pairs on every line of a row (`record_vote_row`); before, it saw a row's first line only, so every column behind a value with a line break lost the vote and was never read. Case `records_vote`, leg "counting the pairs on every line of a row in the vote over the columns".
- **A line inside a value is not a row (defect E).** `record_keys` and `record_rows_in` take a line as a row only when it carries the next number; before, three lookalike lines in one value outweighed three real rows. Legs "counting as a row only a line that carries the next number, in the vote over the columns" and "... of the whole answer".
- **A whole answer the phone cut short is a table that changed, and the list says the numbers (defect F).** `record_provider`: fewer rows in the whole answer than in the ids answer makes the table one that is read again; its line says how many rows the whole answer held, and `record_end_section` names each column that held fewer rows than the table. A row that came while the table was read is kept as an id with empty values. Cases `records_whole_cut`, `records_changed`, `records_arrived`; one leg for each note.
- **An empty table is `empty` (defect G).** `record_no_result` reads the content command's `No result found.` as a table without a row; before, the reader took any text for a reason and said `unreadable`. Case `records_empty`, leg "reading the content command's line for a table without a row as an empty table".
- **The fake adb answers like the `content` command of AOSP**: `No result found.` for a table without a row, the provider's authority in the error text, exit code 0 for a refused column and an unknown table, `NULL` for a null value.
- **shellcheck names nothing in either script** (commit `82274be95`, 03:38:06 on 2026-12-26): `state="read"` for a word that is also a command, a dead reset of a counter removed, two `ls` counts replaced by `compgen -G`, a directive on each intended single-quoted string.
- **The two mutation legs the formatter pass broke match again** (commit `d83ec3d0d`, 02:35:25 on 2026-12-26): both were anchored on one-line forms the formatter split.
- **The documents say what is true now.** `docs/agents/storage.md` (the Records paragraph with what the source says; "Proven how" with 36 cases, 37 legs, 345 assertions), `docs/DOMAIN_LANGUAGE.md` (whole answer, ids answer, column batch, lookalike), the `CHANGELOG.md` bullet, the lesson in `AGENTS.md`, the comment of the flake check, the third appendix of the report of 2026-12-21, and the open row of `docs/todo/pixel6.md`.
- **The evidence stays and the scratch is gone**: the suite runs 1 to 7 and the sandbox builds 1 to 5 under `~/.cache/phone-backup/`, the frozen worktrees removed, the suite's own scratch trashed.

## b) PARTIALLY DONE

- **The records export without root.** What works: the reader, proven against the fake adb (above). What is open: the real phone, which is the only proof that matters: whether the other eight providers answer, whether every row of a table names the same columns, and whether the phone numbers its rows the same way twice. Blocker: the phone does not answer adb (`[blocked:user]`). Effort: S for the run once it is attached, M to read what it produced into the runbook.
- **The suite's likeness to the real phone.** The fake follows AOSP `main`; the phone runs Motorola's build of Android 17 with the security patch of 2026-11-01. No sample of a real answer exists to hold the fake against. Effort: S once the phone is attached (one answer kept per shape, counts and structure only).
- **The tool under the optional shellcheck checks.** One warning stays (`SC2154`, a variable a helper assigns by name); the app's build does not fail on it. Effort: S.

## c) NOT STARTED

- Reading the first real run's files against the open questions and writing the answers into the runbook: waits for that run.
- Any schedule for the phone backup: never asked for, and a decision (question 2).
- What only an app can export (the backups of Signal and WhatsApp): the library holds rows from before; this session did not touch them (question 3).
- The bytes of MMS attachments: not readable without root or an export by the telephony app; out by design.
- A shell formatter for `scripts/` in the repository's formatter: no decision, no work.
- A preflight of the mutation legs, and legs run in parallel: the idea of this session ((e) 3 and 4), not built.

## d) TOTALLY FUCKED UP

- **The tree carried a red flake check for about eight hours.** From `eefc2024c` (18:20:16 on 2026-12-25) to `d83ec3d0d` (02:35:25 on 2026-12-26) `checks.x86_64-linux.phone-backup-selftest` failed: two legs "changed nothing" (`~/.cache/phone-backup/suite-full-5.out`, rc 1 at 02:18:04; `check-3.out`, rc 1 at 02:19:09). Severity: no data and no host (a script check; the pre-commit hook does not build checks and the daemon commits past the hook); a hand-made commit that built it would have been refused. Root cause: a formatter pass over both scripts, a step this session's record does not hold, split two one-line forms two legs were anchored on. Mitigation: done, the legs follow the lines and the proof was repeated; the lesson is in `AGENTS.md`.
- **For a day the reader would have misread a real phone while its documentation said proven.** Defect G sat in the tree from 2026-12-24 to 17:22 on 2026-12-25: every empty table would have been listed as `unreadable`. Defect D sat as long: every column behind a multi-line value of a table would have been left out without a word. Root cause: the fake adb was written from what I assumed `content query` prints, and I read its source only on the second pass. Mitigation: both are fixed with a case and a leg each; nothing ran on the phone.
- **I nearly wrote "proven" over bytes that were not in the tree.** At the restart (01:35 on 2026-12-26) the summary in hand said a second generation was being proven; the tree held a third, reformatted one. Caught by reading the two hashes again before writing anything.
- **A damaged row in `docs/DOMAIN_LANGUAGE.md`, made by this session at about 03:47 on 2026-12-26.** An insertion by index put a new table row into the last cell of another row, and a row "Records" already existed, which the summary in hand did not know. Caught by the word-for-word compare with the formatter's output: dprint would have dropped the overflow cells without a word. Repaired before any commit (`HEAD` at 04:52 holds no damaged line).
- **Three proof cycles for one round of hardening.** The whole suite takes 17 to 22 minutes and the sandbox build 18 to 20; they ran at 16:48, 17:28, 01:57, 02:37 and 03:33 on the host with five sandbox builds beside. The lint cleanup came after the first proof and the formatter pass after the second. About two hours of suite and build time that one ordered pass (lint, format, then prove) would have spent once.
- **The session was interrupted twice for length** (after 17:57 on 2026-12-25 and again before 01:35 on 2026-12-26) and paused for hours between; each resume began with a summary that was already behind the tree.

## e) WHAT WE SHOULD IMPROVE

- **Read the source of what a parser reads before writing the parser, and write the fake from that source.** Impact: four defects (D to G) and a day of wrong documentation. Fix: a rule for the next reader of a foreign command (its source or a kept sample first), and a kept sample of every shape from the first real run, counts and structure only.
- **Prove once, in order: lint, format, then the suite and the build.** Impact: two of the three proof cycles. Fix: shellcheck with all severities, and the formatter's word-for-word compare, before the first whole run of a cycle.
- **The suite finds a leg that no longer matches only at the end of a 20-minute run.** Impact: a red check sat unnoticed for eight hours, and each false start costs 20 minutes. Fix: a preflight at the start of `run_mutations` that applies every leg's sed expression to the script before any case runs and fails at once, naming the leg. Effort S.
- **The legs run one after another, each rerunning a whole case.** Impact: 20 minutes on the host and in the sandbox. Fix: run them in parallel, each in its own work directory, four at a time: about 6 minutes. Effort M.
- **The repository names no shell formatter**, so a format pass by one session is a byte change no gate expects and no proof covers. Fix: a decision, then either shfmt in the pinned formatter for `scripts/*.sh` (the style the two scripts are in now) or a line that says none is wanted.
- **A resumed session trusts its summary at its peril.** Fix (in `AGENTS.md` since this session): read the files' hashes and the log since the proven revision first; and insert table rows as lines, never at an index inside a line.
- **A reader that must never misread holds no sample of the real thing.** Fix: at the first real run keep one answer per shape beside the run, values cut to counts, and make the fake's fixture from it.
- **The records on the pool are plain files**: SMS bodies, contacts and the calendar as text, readable by the owner's user and by any backup set that will cover the pool. No offsite set covers the pool today (the offsite Borg job backs up `/home/lars`, as the decision row in `docs/todo/pixel6.md` says; not re-read here). Fix: decide before an offsite set grows to cover the pool (question 3).

## f) Things to get done next

Thirteen real ones, ranked by impact; a longer list would be padding. Where each one lives is named, because this section is what the todo harvest reads.

1. **The first real run of the records export on the Motorola edge 60** (cable, or Wireless debugging on), `nix run .#phone-backup -- --apks`. Impact Critical, effort S, Bug class proof. Lives: the open row of `docs/todo/pixel6.md` "Export what the adb shell can read beyond files" (`[blocked:user]`).
2. **Compare `_meta/records.tsv` of that run with the counts of 2026-12-22** (2188, 355, 236, 909, 385). Critical, S, same row.
3. **Answer the open questions from that run's files and write them into the runbook, with one kept sample per shape.** High, M, Documentation. New row in `docs/todo/pixel6.md` (`[blocked:user]`), harvested with this report.
4. **Decide: the phone backup by hand only, or on a schedule when the phone is on the home LAN.** Medium, S, decision. New row in `docs/todo/pixel6.md` (`[decision]`), harvested.
5. **Decide: the plain-text records on the pool and offsite copies of them.** Medium, S, decision. New row in `docs/todo/pixel6.md` (`[decision]`), harvested.
6. **Decide: a shell formatter for `scripts/`, or none.** Medium, S, decision. New row in `docs/todo/pipeline.md` (`[decision]`), harvested.
7. **A preflight of every leg's sed expression in the suite, before the cases run.** High, S, Quality. Deliberately not harvested into the queue: see the note below.
8. **The legs of the suite in parallel.** Medium, M, Quality. Not harvested, same note.
9. **The one warning under the optional shellcheck checks** (`SC2154`): a directive or another way for `esc_into` to hand its value back. Low, S, Cleanup. Not harvested, same note.
10. **After the first run: the time the records phase takes on the phone** (SMS: 2188 rows, one query per column) against `--list-seconds` (900). Medium, S. Part of item 3.
11. **A way to read the TSVs on the desk** (the README of a run says what they hold; nothing opens them as a table yet). Low, M, Feature. ROADMAP fuel, not harvested.
12. **The bytes of MMS attachments**, which only the telephony app can export. Low, owner's hand. Not harvested.
13. **What only an app can export** (the backups of Signal and WhatsApp): rows exist in `docs/todo/pixel6.md`; they wait on question 3. Not harvested here.

**Harvest note.** Items 1 to 6 are library rows, because blocked work and decisions are not queue rows by the routing rules of `TODO_LIST.md`: items 1 and 2 were there, items 3 to 6 were added with this report (three to `docs/todo/pixel6.md`, one to `docs/todo/pipeline.md`). Items 7 to 13 are deliberately not harvested into the queue: the queue's intake rule asks a session to close as many rows as it mints, and this session closed none. They stay named here and in (e), and the todo gate was run after the four rows were added.

## g) Questions

1. **When will the phone answer adb, and by which way: the cable, or Wireless debugging?** I tried `adb devices -l` and `adb mdns services` on 2026-12-23, 24, 25, 26 and 27: all empty; and one bounded scan of the phone's ports on 2026-12-24 said Wireless debugging was off and no cable was plugged. Until it answers, every claim about the records export on the real phone stays open.
2. **Should the phone backup run only when you start it, or on a schedule whenever the phone is on the home LAN?** A timer that copies 4 GiB and reads the tables whenever the phone is reachable is easy to build; whether you want the pool and the phone used without you asking is not mine to decide.
3. **Is the plain-text records directory what you want on the pool: SMS bodies, contacts and the calendar as text, readable by your user and by every backup set that will cover the pool?** And do you want what only an app can export (the backups of Signal and WhatsApp, an authenticator's export) in this backup set?

WAITING FOR INSTRUCTIONS.
