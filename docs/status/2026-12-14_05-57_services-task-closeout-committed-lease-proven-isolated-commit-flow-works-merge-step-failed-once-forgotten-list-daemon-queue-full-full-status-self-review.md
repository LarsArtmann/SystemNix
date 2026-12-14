# Services task close-out committed from its original session: lease proven, isolated commit flow works, its working-tree merge failed once; what I forgot and what stays open (2026-12-14 05:57)

**Session:** interactive `crush -y`, pid 3911144 (started 2026-12-13 22:14:19), the original session of queue task `000001a263f65075155433c5971d00000000` ("services", 5 items). This report covers its close-out run of 2026-12-14 01:31 to 03:08 and this status pass of 05:50 to 06:00. Tree at `c341185c8` while writing. The task's own report is [2026-12-12_16-18_task-000001a263f65075155433c5971d00000000.md](./tasks/2026-12-12_16-18_task-000001a263f65075155433c5971d00000000.md); its 50 follow-ups stay valid and are not repeated here.

**Verdict:** The close-out is DONE and in master (`52e7eee0b`, `259130970`): report complete, four rows corrected on both surfaces, runbook, CHANGELOG, two lessons in `AGENTS.md`. The item work is 3 of 5 done; the DNS failover drill is half done (fix live on evo-x2, the Pi not deployed) and one row is the owner's alone. This status adds what I forgot (d), what I did badly (d), what is still to improve (e) and 24 next things (f). None of the 24 is in the queue: see the harvest line under f.

## a) Fully done

| # | Work | Evidence |
| - | ---- | -------- |
| 1 | Task report completed: twelve body placeholders filled, verdict corrected to 3 of 5, self-review d1 to d14, "What I forgot" closed, e) 12 items, f) 50 follow-ups (first four in the queue), g) 3 questions, verification table, Appendix 2 with the first session's own readings | `52e7eee0b` (02:45:07), 255 insertions and 83 deletions over 7 files |
| 2 | Four rows corrected on both surfaces (`TODO_LIST.md` and the domain library): drill row with the three failover windows; DNS probe deploy row (verify command, "about 10 s", evo-x2's half done); amend-aware row (the false clause replaced); decision row "DNS failover on a planned dnsblockd restart" | `52e7eee0b` |
| 3 | Runbook `docs/services/rpi3-dns.md`: role paragraph, live state block (read 2026-12-13 22:24), behaviour paragraph with the three windows, corrected "Verify after a deploy" block, drill bullet | `52e7eee0b` |
| 4 | CHANGELOG: the failover entry reads "live on evo-x2 since 2026-12-13, deploy pending on rpi3-dns" with the three windows; the window closeout's entry got the earlier cycles and the Pi's state | `52e7eee0b` |
| 5 | `AGENTS.md`: the "4 to 7 minutes" walk figure annotated twice; new bullet in "Multi-agent write discipline" on the daemon-pause lease, its deadman, and (since the second commit) the worktree form with the exact `git merge-file` step | `52e7eee0b`, `259130970` |
| 6 | Daemon-pause lease proven live: marker for 100 s (2026-12-13 23:00:28 to 23:02:10), no batch and HEAD unchanged; one second after removal the held batch ran (`dba9c5514`, another session's files) | session journal, `~/.cache/kg-battery/close2/first-session-evidence.md` |
| 7 | Rehearsal of the commit in a clean worktree; the hook refused the first attempt (a broken anchor my runbook edit had caused) and passed the second | rehearsal logs in the scratch directory |
| 8 | Both commits went through the pre-commit hook with the task footer as the last line | `git log -1 --format=%b` on both; hook line "All validation checks passed!" |
| 9 | The second commit used the corrected flow (merge step by `git merge-file`) and ran unattended | `real-run3.out` |
| 10 | Nothing left behind: no `.tq` marker, no deadman timer, no worktree of mine; re-checked 03:07 and 05:51 | `ls -d .tq`, `systemctl --user list-timers`, `git worktree list` |
| 11 | Queue verdict written: `/tmp/tq-verdict-3636199999.json`, 660 bytes, rc 0, status `partial`, 50 next items (03:08) | the file; its reader, the dispatcher of 2026-12-12, is dead |

## b) Partially done

- **Item 2, the failover drill.** The probe fix is live on evo-x2 since 2026-12-13 00:10:26 (0 defect lines since, 3 `failed (exited with status 9)` at the deploy windows). Not deployed on rpi3-dns (still `rpi3-dns-sd-card-27.05.20261201.c555305`, no `keepalived_script` user, `track script chk_dns not found` in its log). Not measured: what a LAN client got from `.53` inside the three windows.
- **Coexistence with the window closeout.** I waited for its commit `f93cc0373` (01:44:55) and built on top. Two citations in its appendix of my report (a `task.failed … agent closeout cancelled` line and a `task.completed` line) I could not find in the journal; they stand unverified.
- **Lease and isolated commit flow.** Both work and are written down, but as prose in `AGENTS.md` and as scratch scripts under `~/.cache/kg-battery/close2/`. Nothing reusable is in the repo.
- **Task report header.** It says the close-out finished at 02:44; the second commit followed at 03:04 and is named in an appendix bullet, not in the header.
- **README addendum for the task report.** Missing for my two commits (the window closeout's addendum of 00:42 covers five tasks in one paragraph). This status adds one that names both.

## c) Not started

- Deploy of the probe fix to the Pi; the parity leg of the drill; the CI deploy key for `knowledge-graph` (owner's step, question 3).
- The 46 follow-ups of the task report that are not in the queue (its items 5 to 50).
- The remaining "4-7min" line in `docs/agents/nix-flakes.md` (task report item 27); the file carried another session's lines during my run and I did not touch it.
- A read-through of the committed task report by a fresh reader (I reviewed the dry version; the committed one differs in three rows).
- Worktree hygiene: 80 worktrees are registered on this repo (`git worktree list`, 06:00).
- A glossary entry for "daemon-pause lease" (`docs/DOMAIN_LANGUAGE.md` uses the term nowhere; `AGENTS.md` does).
- The dispatch contract in the CV repo does not yet say that SystemNix honours the lease.

## d) What went wrong, what I forgot, what I could have done better

### d1) TOTALLY FUCKED UP (what went wrong, with its cost)

| # | What | Cost | State |
| - | ---- | ---- | ----- |
| 1 | The working-tree step of the first flow was never rehearsed (the dry run stopped before it) and was wrong in its design: it re-ran the edit script on the shared tree, whose anchors no longer exist once HEAD carries the edits. From the commit (02:45:07) to about 02:50 the four shared files (`TODO_LIST.md` is not among them; `CHANGELOG.md`, `AGENTS.md`, `docs/todo/services.md`, `docs/todo/pipeline.md`) lacked their just-committed hunks in the working tree. A whole-file commit by any session in those five minutes would have reverted mine | about 5 minutes of exposure; 15 minutes of hand repair | Repaired by `git merge-file` (three clean; one false conflict on adjacent rows in `services.md`). Method changed, recorded in `AGENTS.md` and the report (`259130970`), and the corrected step then ran unattended |
| 2 | My runbook edit left one code fence without its partner. Two content reviews of the dry diff missed it; the hook's link check caught it in the rehearsal (`BROKEN-ANCHOR: docs/agents/secrets.md -> ../services/rpi3-dns.md#secrets`), because the stray fence had hidden the `## Secrets` heading | one rehearsal round, 12 minutes | Fixed before anything landed; a fence-parity check was added to the editor |
| 3 | I typed `rm -rf dry`. The house rule is `trash`, never `rm` | nothing deleted (a hook blocks `rm -r`, `-R`, `-f` in every Crush session); one lost round | Rule broken, outcome harmless |
| 4 | `${PIPESTATUS[0]}` in the tool shell again; it expands empty there (written in `AGENTS.md` since November) | one lost round | Used a redirect and `$?` afterwards |
| 5 | Four anchor texts typed from memory of the file instead of copied from it failed one after another (report header, verdict block, behaviour paragraph, g section), plus two section mix-ups (a sub-item placed in the wrong file's section; Appendix 2 defined after its first use) | six rounds, about 40 minutes (01:47 to 02:26) | Nothing was written by any failed run: the editor is all-or-nothing |
| 6 | The first design needed clean shared files; I spent about 40 minutes on that and on the lease before choosing the worktree flow, which needs neither clean files nor a quiet tree for the commit itself | about 40 minutes | Superseded by the flow that worked |
| 7 | On 2026-12-13 at about 23:00 I planned to append to the task report while the window closeout session was rewriting it. I was saved by the anchored editor refusing the changed header, not by a check for another writer | none in files; a collision was possible | From 01:31 I waited for its commit instead |
| 8 | Script slips in my own tools: a path typed `~/cache`, a backtick join, three heredoc quoting errors, an edit that dropped a definition line | about six rounds | Each caught by a compile check or an anchor before any write |
| 9 | No `docs/status/README.md` addendum for the task report | one missing pointer | Added with this status |
| 10 | The task report header carries a finish time that the second commit outran | a stale sentence | Open (f 10) |
| 11 | The queue closed this task on 2026-12-14 16:45 on the strength of a footerless placeholder draft the daemon had committed (`ec0b77ee1`; journal: `done preflight: closeout report already exists (docs/status)`). A draft closed a task | a paid close-out that the queue never asked for | Root cause is in the queue's preflight (e 2) |

Correction of the date in row 11: the journal line is of 2026-12-12 16:45:48.

### d2) What I forgot

1. The house rule on `rm`, the `PIPESTATUS` trap and "rehearse the last step": three rules that are written down and that I broke in one run.
2. To rehearse the step that touches the shared tree. A dry run that skips it proves nothing about it.
3. To check for structural damage in an edit (fence parity), not only for its content.
4. To look for another writer (file mtime, uncommitted changes, a session naming the task id) before planning a write to a shared file.
5. To read the hook's legs before designing a commit: its whitespace leg re-stages every staged file whole (`.githooks/pre-commit` 322 to 330), which is what makes a partially staged file unsafe.
6. The README addendum and the glossary term.
7. To re-read the committed report as a whole after the second commit.

### d3) What I could have done better

1. Start from the worktree flow: it is the one that is independent of what other sessions do to the shared files.
2. Copy anchors from the file (print the line, paste it) and never from memory.
3. Put structural checks into the editor from its first version: fence parity per file, column count per table row, no placeholder left.
4. Rehearse on a throwaway branch through the last step, including the merge back.
5. Keep report headers free of finish times, or name every commit in them.
6. Write the verdict file at the end of the first turn, not after the third resume.

### d4) What I could still improve (my own practice for the next close-out)

1. A checklist of five lines before any shared-tree write: other writers? staged set? hook legs? lease needed? how does the working tree get the commit afterwards?
2. One editor for report and rows, with its checks, written before the first anchor: six failed dry runs were all anchor errors.
3. Say the unverified part first: the two citations I could not find should have led my 03:08 summary, not sat in its middle.
4. Close the loop in the same turn: addendum, glossary, header, read-through.
5. Keep the turn short enough to finish: this run needed 100 minutes for a documentation commit; the task needed four turns over two days.

## e) WHAT WE SHOULD IMPROVE (the system, most value first)

1. **A queue task must not close on a draft.** The done preflight of the queue accepted a footerless placeholder report as "closeout report already exists". It should refuse a report that still carries placeholders, or require a completion line, and it should not count a daemon commit as an agent's close-out. Owner: the queue (`go-taskqueue` preflight). Found by this task; the twin close-out it caused (window closeout plus the original session) cost a second paid run.
2. **A close-out tombstone.** Plans have one (`scripts/plan-marker.sh`); reports do not. A `CLOSED` or `EXECUTING` line with session and time in the report header, checked by the window closeout's preflight, would have shown that the original session was alive and going to finish.
3. **The hook's whitespace leg widens the staged set.** `sed -i … ; git add "$f"` on every staged file turns a partial stage into a whole-file stage, so a session cannot commit its hunks of a shared file while another session has pending lines in it. The leg should trim only in the index (or refuse when a staged file also has unstaged changes). Owner: `.githooks/pre-commit`.
4. **An isolated-commit helper in the repo.** Both flows are proven now (`52e7eee0b`, `259130970`): detached worktree, edits applied there, the hook run there, master moved by compare-and-swap, the shared tree brought in line by `git merge-file`. It exists only as scratch scripts and one `AGENTS.md` bullet. A script with a selftest would make it the default instead of a rediscovery.
5. **A lease helper for this repo.** CV has `scripts/tq-commit.sh`; SystemNix has prose. The marker `.tq/daemon-pause` also shows up as an untracked directory: it belongs in `.gitignore`.
6. **The daemon's batch queue is full for this repo for hours, and nothing says so outside its journal.** `WARN batch queue full, will retry on next stale sweep` for `project=/home/lars/projects/SystemNix` from 01:18:11 until at least 05:58:13, with four sweeps landing in between (03:37:21 with 156 events and 79 files in one batch, 03:43:50, 04:28:21, 05:55:44). A full queue deserves a metric and an alert; one heuristic commit of 244 files is not a healthy sweep. Noticed in passing; not diagnosed.
7. **A stuck or refused commit path has no first stop.** Deploy attempts have `/var/log/systemnix-deploys/`; a commit refused by the hook leaves only the terminal. A one-line commit log (time, paths, hook verdict) would make "why is my change not in HEAD" a lookup.
8. **Markdown structure is checked only by accident.** The link check found my stray fence because the edited file was a link target. Fence parity and table shape belong in the docs gate for every edited report.
9. **The walk figure lives in two files.** `AGENTS.md` now carries the 2026-12-12 measurement (complete walk at most 24 minutes); `docs/agents/nix-flakes.md` still says "4-7min" in one place beside its own re-measurement.
10. **Reports that grow by appendices read as two reports.** The task report now has two appendices by two sessions and a corrected verdict in its body. A close-out by a second session should go into its own file with a pointer, not into the first session's file.

## f) Up to 50 things to get done next

**NOT HARVESTED, deliberately:** none of the 24 items below is a queue or library row. Reasons: the intake control in the queue header (at most 3 new rows a session, close as many as you mint; this session minted 4 and closed 2 on 2026-12-12), and the owner's instruction to report and then wait. The task report's own 50 follow-ups (its f section) are not repeated; where an item here replaces one of them the number is given.

1. [ready] Isolated-commit helper in the repo (worktree, hook, compare-and-swap move of master, merge-file step), built from the two scratch scripts, with a selftest on a scratch repository. Replaces nothing; owner surface `scripts/`, a pointer in `AGENTS.md`.
2. [ready] Lease helper for this repo (marker with token, deadman timer, lift on exit) and `.tq/` in `.gitignore`; one paragraph in `docs/CONTRIBUTING.md` "Daemon-race commit policy" pointing at the `AGENTS.md` bullet. That section's present text was not read in this session.
3. [ready] Hook: the whitespace leg keeps the staged set (e 3); negative leg: a partially staged file stays partially staged.
4. [decision] Queue preflight refuses placeholder reports and daemon commits as close-outs (e 1).
5. [decision] Close-out tombstone line in report headers and a check in the window closeout's preflight (e 2).
6. [ready] Metric and alert for the daemon's full batch queue (e 6): a line count of `batch queue full` per repo in the last hour.
7. [blocked:user] Deploy the probe fix to rpi3-dns (question 1); then the Pi's half of the verify command from the row.
8. [blocked:user] Parity leg of the drill: a LAN client's answers from `.53` inside a failover window (question 2).
9. [ready] Check the two queue-journal citations in the window closeout's appendix of the task report against the queue's own journal; correct whichever is wrong.
10. [ready] Task report header: remove the finish time or name both commits.
11. [ready] The remaining "4-7min" line in `docs/agents/nix-flakes.md` (task report item 27).
12. [ready] Glossary entries in `docs/DOMAIN_LANGUAGE.md`: daemon-pause lease, isolated commit, window closeout.
13. [ready] Decide the scratch under `~/.cache/kg-battery/close2/`: promote the two flow scripts into item 1, then trash the rest (`trash`, never `rm`).
14. [ready] Worktree hygiene: 80 registered worktrees; list them with their age, remove the stale ones (their owners' sessions first).
15. [ready] Read-through of the committed task report by a fresh session for coherence (facts are verified; the whole text was never read by a second reader).
16. [ready] Commit log for hook-refused commits (e 7).
17. [decision] Fence parity and table shape for every edited report in the docs gate (e 8).
18. [decision] House rule for second-session close-outs: a new file with a pointer, never an appendix in the first session's report (e 10).
19. [ready] Re-read the TODO gate after the daemon's sweeps of today: 3,598 open rows against the ratchet cap of 3,555 (+43) and 132 queue/library drifts at 05:58, the same two numbers as at 02:38; the gate's ratchet and pairing decisions are still open (older rows).
20. [ready] Three reports of 2026-12-12 and 2026-12-13 are flagged UNHARVESTED by the gate (159 lines in total, most of them old): `2026-12-12_02-05_pink-ribbon-cursor…`, `2026-12-12_05-00_vision-review-daemon…`, `2026-12-13_06-22_deploy-gate-unopenable…`. Their authors' sessions own them.
21. [blocked:user] CI deploy key for `knowledge-graph`: now, or with the private-input key of plan task T00 (question 3).
22. [watch] The queue verdict of this task (file of 03:08) has no reader; whether the queue ever takes it is open.
23. [ready] Carry the lease convention into the CV dispatch contract (other repository): SystemNix now documents it.
24. [ready] Shorten the `AGENTS.md` lease bullet once item 1 exists: a script name and two sentences instead of the step list.

## g) Questions I can not answer myself

1. **May an agent session deploy rpi3-dns (`nix run .#deploy-rpi3`) to bring the DNS probe fix to the Pi?** That deploy carries everything in tree for the Pi since its running system of 2026-12-01, the staged labwc desktop with Helium included. It is a production change on a second host, so it is yours to allow or to make.
2. **How should the parity leg of the drill be measured: wait for a natural failover window at the next evo-x2 deploy, or give agents a root path on evo-x2 to restart dnsblockd on purpose?** A planned restart moves `.53` to the Pi for 18 to 43 seconds (the decision row of the window closeout asks the same thing from the other side: accept, tolerate, or make the restart fast).
3. **The CI deploy key for `knowledge-graph`: create it now, or bundle it with the private-input key of plan task T00?** Both are yours alone; the workflows stay red on fetch until then.

## Verification

| Check | Result |
| ----- | ------ |
| Both close-out commits carry the footer as their last line | `git log -1 --format=%b 52e7eee0b`, `259130970`: `Task-Queue-ID: 000001a263f65075155433c5971d00000000` (03:07) |
| My edits survived the daemon's sweeps | 05:51: six marker strings (one per file) found in HEAD with `git show HEAD:<file> \| grep -F`; the seven files clean against HEAD |
| Hook verdicts | "All validation checks passed!" for both commits (`commit-*.log` in the scratch directory) |
| TODO gate, read-only, 05:58:44, before this report existed | rc 0; `open queue rows 3598 exceed the ratchet cap 3555 (+43)`; `132 queue/library entry drift(s)`; 159 UNHARVESTED lines, none naming the task report |
| Lease lifted | no `.tq` directory at 03:07, 05:51 and 05:57 |
| Tree at 05:57 | HEAD `c341185c8`; 0 staged; 2 modified files of other sessions (`CHANGELOG.md`, `docs/todo/services.md`) and 1 untracked report of another session (05:49, Home Assistant) |
| Daemon | `batch queue full` for this repo from 01:18:11 to at least 05:58:13; sweeps landed 03:37:21 (`1f12ac09c`, 244 files, `--no-verify` heuristic), 03:43:50, 04:28:21, 05:55:44 |

**Not proven:** what a LAN client received from `.53` inside the three windows; the two queue-journal citations named under b; why the daemon's batch queue is full; whether the 244-file sweep changed any row the task report cites (the gate's two counts did not move between 02:38 and 05:58).

**Correction of my 03:08 summary:** it said the daemon was "not committing anything here". That held from 01:40 to 03:04; the daemon swept at 03:37, 03:43, 04:28 and 05:55 while still logging the full queue every minute.

**How this report is committed:** not by me. The request was to write it and wait, so it is left to the auto-commit daemon, which is committing again (the four sweeps above).

**Scratch of this run:** `~/.cache/kg-battery/close2/` (`apply.py`, `apply2.py`, `closeout2.sh`, `closeout3.sh`, the message files, the run, rehearsal, commit and gate logs, `first-session-evidence.md`, `gate-status-055844.log`). The two apply scripts have consumed their anchors and must not run with `--write` again.

## Git attribution

| Commit | Time | Author | Content |
| ------ | ---- | ------ | ------- |
| `52e7eee0b` | 2026-12-14 02:45:07 | this session, through the hook | the close-out (7 files) |
| `259130970` | 2026-12-14 03:04:43 | this session, through the hook | the failed step and its fix (2 files) |
| `f93cc0373` | 2026-12-14 01:44:55 | window closeout session | five tasks; the appendix and the decision row in my report |
| `1f12ac09c` | 2026-12-14 03:37:21 | auto-commit daemon | 244 files; among them other sessions' pending lines of four files I had committed at 02:45 |
| `412913b5c`, `c746588b5`, `c341185c8` | 03:43, 04:28, 05:55 | auto-commit daemon | one file each |
