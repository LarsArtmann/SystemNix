# Journal status work: full status (2027-01-02 03:35)

Session: the owner's "review and fix all journal problems!" (2026-12-31 22:00 to
2027-01-02 03:35, with two idle gaps). Repositories: `journal`
(`/home/lars/projects/journal`) and SystemNix. Clocks read from `date`: the
first stretch ran to 01:55 on 2027-01-01, the session idled 02:24 to 18:36,
ran 18:40 to 21:14, idled 21:14 to 03:26, and wrote this from 03:26.
Pinned at 03:34: SystemNix `9bedfda29` (clean), journal `602313f47` (clean,
42 ahead of origin, nobody pushed), live generation `system-1110` (15:49,
journal `7d2c6775`), no deploy since.

The earlier report of this work is
[2027-01-01 01-00](./2027-01-01_01-00_journal-status-page-four-problems-fixed-in-books-and-tree-charts-2026-12-holding-qonto-mapped-out-of-scope-balances-read-model-note-push-lock-deploy-open-full-status-self-review.md)
(sections a to g). This file is the status the owner asked for at 03:26; it
reports what this session did and noticed and researches nothing new.

## a. Fully done

1. **The four Status page problems are live** (columns Balance and "Last sync
   day (UTC)", the verdict hint, the read-model note that tells the truth,
   balances named once): in journal `44387972` (pushed 01:16 on 2027-01-01),
   live since generation 1108 (02:43, the 02:19 deploy), read from the page
   over loopback at 19:12 (200, 21,484 bytes, every marker present, none of
   the old ones).
2. **Charts version 2026-12 and the holding's Qonto balance mapped** in
   the live books (`8342493570783497676` →
   `artmann-holding/de-frankfurt/BANK2-EUR`).
3. **The 19 synced balances outside the two entities are declared out of
   scope** in `~/books/journal.yaml` (19:05, the owner's ruling): 13 Wise and
   6 Qonto account ids, one reason per provider, no profile name. `doctor`
   healthy ("0 synced but unmapped … 19 declared out of scope"); units
   restarted 19:09; no `ingest.unmapped_balance` since; backup
   `journal.yaml.bak-2027-01-01`.
4. **The Bilanz test alignment** (`14778e7e`, pushed): the composite Bilanz
   test is green in `cmd/journal`.
5. **The §11 blocker is fixed at both ends.** templ tag pin
   (`lib/indexer-package.nix`, measured `sha256-4ARBfw…`); crush-daily's
   crossed `vendorHash.nix` corrected upstream (`2904cc7`, pushed 18:39 on
   the owner's word, proof build green) and floated (`crush-daily` node
   `2904cc73`, the only node that moved). The §11 leg alone passes at 21:12:
   "158 go-modules FOD(s) verified (53 by deriver identity, 1 re-verified by
   check-mode rebuild, 104 by prior receipt)". The committed tree evaluates
   from a frozen worktree at 03:33 (`9bedfda29`, rc 0).
6. **The link enrichment is built, tested and documented** in journal
   `master` (`44d0c800`, 21:07): `transfer_id` and `related_id` left the
   transaction content hash; a pinned fact that learns one appends
   `ingest.transaction_linked` (fill-only; a changed substance stays
   `ingest.transaction_mutated`); the `bank_facts` read model takes the event
   through the handler of the first sighting; `journal status` prints the
   declared-out-of-scope count. Green on the main tree: `internal/cqrs`
   7.6 s, `internal/server` 19.0 s, `internal/app` 11.3 s (749 of 750 specs,
   see d.8), the Bilanz, import, mesh, status and golden tests of
   `cmd/journal`. Law in `docs/conventions/kernel-laws.md`, two terms in
   `docs/DOMAIN_LANGUAGE.md`, a CHANGELOG block, the FEATURES row, the
   decision row ticked and two rows added in journal `TODO_LIST.md`.
7. **SystemNix records**: the 01-00 report with its section g (corrected at
   03:35), the runbook `docs/services/journal.md`, three rows closed and the
   decision row closed in `docs/todo/services.md`, one CHANGELOG entry
   (03:33), both reports in the `docs/status/README.md` index (03:41). Doc
   gates green at 03:41 (links, TODO gate, dprint on the files).

## b. Partially done

1. **The deploy.** The tree is ready (a.5) and nothing is switched: the
   18:22 and 01:12 attempts of other sessions died at "evo-x2 evaluation
   failed" on in-flight edits (the 01:12 log has no exit line and no holder),
   the 01:11 one was refused in 3 s, and the evening ran inside an I/O storm
   (io PSI some 25 to 63 %, `sda` 97 % busy, a guard trip at 20:49). The next
   deploy of anyone carries the lock and the pin.
2. **The link enrichment is not pushed, not deployed, and its first mesh
   cycle is unread**: the 28 facts still carry no transfer id in the books,
   and the mesh log still shows the rejections. Nobody can say yet how many
   enrichment events the first cycle writes (every fact pinned before
   `transfer_id` joined the wire on 2026-12-15 that has one now gets one).
3. **The 19 reasons are per provider, not per balance**: the owner asked for
   "each with its reason"; the file says which provider and the ruling, not
   which profile an account belongs to (question g.2).
4. **How the 02:19 and 11:58 deploys passed §11 with the crossed crush-daily
   hash is unexplained.** Both logs read "by prior receipt" or "by deriver
   identity" for it; the module path of that derivation is not valid now,
   and three builds in 17 hours measured the other hash.

## c. Not started

- Reading the first mesh cycle after the enrichment deploys (journal
  `TODO_LIST.md` carries the row).
- A `linked=` count in the "mesh envelope ingested" line (an enrichment is
  counted as a no-op today).
- `forceFetchGit` for the templ pin (GitHub tarballs are not byte-stable;
  the NAR-hash incident of 2026-12-26 is the same class).
- A crossed-hash guard in whatever wrote the templ source hash into
  crush-daily's `vendorHash.nix` at 17:42 on 2026-12-31.
- Printing the nix `error:` message in the pre-deploy eval leg (the 18:22
  and 01:12 logs carry the trace only).
- Whether the journal nix package should run `internal/app` in its build
  check (it runs `cmd/journal` only; the suite takes 9 s).
- Per-balance reasons in the live `out_of_scope` block (waits on g.2).

## d. What I forgot, what went wrong, what was fucked up

Nothing broke in production and no wrong byte was written anywhere: the one
live change (the 19) was backed up, validated by the live binary before the
restart, and read back. The mistakes were mine and cost time, not state.

1. **I burned about 2 h 28 min of CPU on a stormy box.** Two runs of the
   `internal/app` suite (18 min 30 s wall, 1 h 50 min CPU, 4.4 GB peak; then
   7 min 39 s wall, 37 min CPU) sat on a foreign spec that never returns (a.
   6, d.8) because I had set `-timeout 40m` for a suite that takes 9 s and
   watched the first run for a quarter of an hour before acting. The deploy
   gates were refusing for I/O pressure in those hours.
2. **I lost the first stack dump.** I killed the hung binary with SIGQUIT
   and my script had already truncated its per-package log for the next
   package; the dump had to be taken again from a verbose run.
3. **I read `journal status` from the wrong stream twice.** The command
   writes its output to stderr; two greps of an empty stdout file read as
   "no warning" until the byte count disagreed. The rule I broke is written
   in AGENTS.md: validate one known value through the pipeline first.
4. **A skip pattern that matched nothing.** `-ginkgo.skip="booking order"`
   named the property, not the spec text; one run of 4 minutes wasted.
5. **I printed 130 lines of `git worktree list`** without a filter, in a
   session that had just been cut for length.
6. **I forgot three close-out items at 21:14**: the SystemNix `[decision]` row
   for the enrichment stayed open, the SystemNix CHANGELOG had no entry for
   the day, and neither report stood in the `docs/status/README.md` index
   (the 01-00 one not since the night before). All three done by 03:41.
7. **I wrote two facts from inference that the filesystem states plainly**,
   and they stood for six hours in three files: "generation 1108 at 12:18"
   (1108 was written at 02:43 by the 02:19 deploy; the 11:58 deploy wrote
   1109 at 12:06) and "14 deploys attempted" (12). Corrected at 03:35 in the
   01-00 report, the todo row and the changelog. The lesson is the one in
   AGENTS.md: generation facts come from `/nix/var/nix/profiles`, never from
   a deploy's exit time.
8. **The subagent died on its first generation** (`Usage limit reached for
   5 hour`, 02:24) and I stopped dispatching, as the rule says; it had left
   four half-edited files in its worktree, discarded with the worktree. The
   kernel change waited 16 hours for me. A foreign spec (not this session's)
   hangs the whole `internal/app` suite since 19:10: the booking-order
   property of `results_currency_test.go` runs into its timeout with and
   without my change; row in journal `TODO_LIST.md`.
9. **Two idle gaps after the owner's answers** (16 h and 6 h). The evening's
   chain (push, float, deploy) was approved at 01:55 and ran at 18:39.

## e. What we should improve

- **Script a conditional approval end to end.** "Push only if the proof
  passes" was a three-step chain (read rc, commit, push, float) that needed
  no judgment after the proof; in one unit it would have run at 02:00.
- **Test timeouts by the suite's known duration.** A 9-second suite gets the
  default 10 minutes, and a run that passes 555 specs in 7 s and then stalls
  is killed at the first minute, not the eighteenth.
- **One log file per command, never truncated under a dump.** And a hang is
  read from stacks (`SIGQUIT` into a file that is not reused).
- **A close-out checklist per repository**: report, queue rows and library
  rows (in each repository that has them), changelog, runbook. I ran it for
  journal and half for SystemNix.
- **Generation and attempt counts from the filesystem**: `ls -l
  /nix/var/nix/profiles/`, `ls /var/log/systemnix-deploys/`.
- **Manager mode with an exhausted pool**: do the item myself at once when
  the first dispatch dies; the 16-hour wait was the cost of not deciding
  that.
- **The journal CLI prints `status` to stderr** (and blocks on the
  read-after-write catch-up for over a minute under load). Either is worth a
  decision in the journal repository.
- **The pre-deploy eval leg hides the nix message**: two deploys of the night
  failed at "evaluation failed" with the trace but not the `error:` text.
- **The box**: io PSI 25 to 63 % all evening and night, with my runs among
  the causes. A deploy needs a window nobody can buy under that.

## f. Up to 50 things to do next

Order is my recommendation; "owner" marks a decision only the owner can make.

1. owner: word on pushing journal `master` (42 commits, other sessions'
   among them) so the link enrichment can deploy.
2. Push journal `master`; float SystemNix's `journal` node in a detached
   worktree; evaluate the toplevel there.
3. Deploy evo-x2 from a frozen worktree in a calm window (carries the
   crush-daily float, the templ pin and the journal float).
4. After the deploy read §11's line in the deploy log (FODs verified, none
   realised) and the crush-daily units' first start.
5. Read the first mesh cycle after the enrichment: 28 streams with one
   `ingest.transaction_linked` each, no `ingest.transaction_mutated`, the
   `bank_facts` rows with their transfer id (journal `TODO_LIST.md`).
6. Count the enrichment events of that first cycle and record whether the
   catch-up wait held (every fact pinned before 2026-12-15 with a transfer
   id now gets one).
7. Read "documents: … keyed not linked" before and after (1149 at 18:52) and
   say what the enrichment moved.
8. owner: the session that owns `results_currency_test.go` bounds the
   booking-order property (gopter parameters, or a shrink limit) so a failing
   case reports instead of spinning; until then no full run of
   `internal/app` finishes.
9. Add `linked=` to the "mesh envelope ingested" line (compare the read-model
   row's link pair before and after the dispatch).
10. Decide whether the journal nix package runs `internal/app` in its check.
11. owner: reason per balance for the 19 (g.2); write them into
    `~/books/journal.yaml` and read `doctor` again.
12. owner: the balances still blind (g.1): technologies' Wise
    `50739256`, and the two Qonto balances.
13. Follow the "sync degraded" stamp on six Wise balances to bank-sync's
    backfill error (row in `docs/todo/upstream.md`).
14. `forceFetchGit` for the templ pin in `lib/indexer-package.nix` (decision;
    the tarball of the tag changed once).
15. Find what wrote the templ source hash into crush-daily's
    `vendorHash.nix` at 17:42 on 2026-12-31 and refuse a crossed literal
    (the same measured hash written into two files of one log).
16. Explain how the 02:19 and 11:58 deploys passed §11 with the crossed hash
    (b.4): read the gate's receipt store for that derivation hash.
17. Explain why crush-daily's module tree and the old templ source hashed
    alike (`sha256-NxeVJQ…`): two unrelated trees cannot; one of the two
    pins was crossed for longer than a day.
18. Print the nix `error:` text in the pre-deploy eval leg.
19. A deploy log without an exit line and without a holder should say so at
    the next read (`deploy-when-quiescent.sh --probe`): the 01:12 log.
20. owner: whether `journal status` belongs on stdout.
21. `journal status` under load: no wait on catch-up when nothing was
    written, or a `--no-wait`.
22. Archive the 01-00 report and this one per the archive ritual when the
    items above have landed (manifest row, live-remainder banner).
23. Prune the done rows of `docs/todo/services.md` into the CHANGELOG at the
    next pass (four closed by this session).
24. Remove this session's scratch under `~/.cache/journal-review/` once the
    deploy and the first cycle are read (logs, ids, the crush-daily clone).
25. The stale detached worktrees under `~/.cache` (about 130 listed, many of
    dead sessions; seven under `/tmp`): owner decides a sweep.
26. Keep the declared balances' coverage in `doctor`: it warns the day a
    declared balance stops syncing; name who reads that warning.
27. The three technologies' Qonto/Wise blind rows on the Status page carry
    the hint; check the hint text says what to do for a frozen history.
28. The 3,993 parked exceptions and 1,196 entries without a receipt the
    status showed at 18:52 are the close work of other sessions; nothing of
    this session's.
29. After the first enrichment cycle, decide whether `RelatedID` enrichment
    ever fires on the live books (Wise card transactions); if never, say so
    in the law.
30. Add the enrichment to the journal runbook in SystemNix
    (`docs/services/journal.md`) once it is live: what the mesh log shows.
31. A fixture test of the mesh consumer with an envelope whose second
    delivery carries a transfer id (the app specs cover the command; the
    consumer path has none).
32. `EvidenceForFact` after enrichment on the live books: one receipt keyed
    by a transfer id that was "keyed not linked" before.
33. A receipt in `journal doctor` for streams holding a linked event without
    a recorded one (impossible through the command path; a restore could).
34. owner: whether the first-cycle burst should be throttled (the mesh
    consumer's envelope size vs thousands of events).
35. The CLI's `out of scope` line is in `master`: read it on the live binary
    after the deploy.
36. `docs/conventions/close-gates.md`: say whether a declared balance's
    blind state can hold a close (it cannot today; write it down).
37. Run `file-size-check` on the journal tree after the other session's
    splits: my files are 125 to 231 lines.
38. Re-run `dprint check` on `FEATURES.md` after the next row lands (the
    column moved by one word).
39. The report of 01-00 grew a section about 18 hours later: next time a
    new report (a report is a snapshot; the gates count age).
40. Tell the pool (tq) nothing: no task of this session is in its queue; the
    rows are the owner's and the next session's.

## g. Questions I cannot answer myself

1. Three mapped balances still read "blind: statements never synced" on the
   live page: technologies' Wise `50739256` (its USD and PLN prove through
   2026-12-30) and the two Qonto balances. Is the Wise one waiting on an
   approval of yours, and are the Qonto histories meant to stay out of the
   books (frozen history) or to be synced?
2. The 19 `out_of_scope` reasons name the provider and your ruling. Do you
   want each entry to say which profile its account belongs to (the file is
   yours, so names may stand there), and if so, which ids belong together?
3. Journal `master` is 42 commits ahead of origin, 11 of them this session's.
   May I push it (the other sessions' commits included), float SystemNix's
   lock to it and deploy evo-x2 in the next calm window?

Waiting for instructions.
