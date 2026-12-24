# The deploy of 2026-12-22 22:16 and its aftermath: the poisoned lock repaired and every node of the lock proven against a cold fetch, the verifier the queue asked for since 2026-12-06 is in the tree, Hydra's evaluation jobset is red on its next known blocker; what was forgotten, what could be better, what is left (sections a to g)

**Written:** 2026-12-23 17:25 CET on `d6ed844c8` (`git rev-parse --short HEAD`, run at 17:22:51 and again at 17:25:28).

**Provenance:** one interactive session in a terminal (crush under fish over sshd; not a queue run, no lease taken). It began with the owner's request to deploy SystemNix to evo-x2 (fired 2026-12-22 22:16 from `256c745b3`), then worked the four failures the deploy battery had newly reported, then the lock defect behind the red Hydra jobset, then the verifier that the pipeline library had asked for since 2026-12-06. Two owner prompts: "keep going until everything works", then this one. The session was compacted twice and interrupted once. Nothing was committed, pushed or leased by this session: the auto-commit daemon committed its files.

## Scope line

**Verified in this session, each by the command or artifact named:**

- The system: `/run/current-system` and `/nix/var/nix/profiles/system` resolve to one store path (generation 1083), read 17:02 through `readlink -f` on both. The boot entry of 1083 only through the deploy log's own line `✓ Boot-entry anchored: the loader's preferred entry`.
- The deploy log of 1083 (`/var/log/systemnix-deploys/2026-12-23_12-52-53.log`): `deploy exited code=3 at 2026-12-23 13:30:44 after 2271s`, battery `PASS: 240  FAIL: 5  SKIP: 3  WARN: 18`.
- The lock: node `nix-email` at HEAD carries `sha256-c3hhFsKI7s71…` (read from `flake.lock` at 17:02); no commit has touched `flake.lock` since the repair `5d714bf9c` (`git log 5d714bf9c..HEAD -- flake.lock`, zero); `5d714bf9c` is an ancestor of `origin/master` (`git merge-base --is-ancestor`).
- Every node of the lock against a real cold fetch: 466 nodes, 464 through `scripts/verify-lock-float.sh --all` (log `verify-all.log` under `/home/lars/.cache/deploy-2026-12-22/`), the two it could not fetch from a unit re-fetched by hand from a shell with a key. Zero hash mismatches.
- The verifier's selftest: `bash scripts/test-verify-lock-float.sh` printed `14 pass, 0 fail` at 17:03 and earlier inside the build sandbox (`nix log` of the flake check `verify-lock-float-selftest`).
- Hydra: `select errormsg from jobsets where project = 'flakes' and name = 'systemnix-evaluates'` read at 17:04 and 17:20, and the three newest rows of `jobsetevals` for that jobset (ids 74, 71, 68). Hydra's database session runs on GMT; times below are CET.
- Failed units by `systemctl --failed` (17:02): `nix-build-cleanup.service`, `pim-sync.service`, `service-health-check.service`.
- `curl http://127.0.0.1:8848/health` answered 503 at 17:02 and again at 17:34 (a health path; it loads no model).
- The gates on the documents this session wrote: `bash scripts/check-todo-system.sh` rc 0 (11 WARN lines before and after), `bash scripts/check-doc-links.sh` rc 0, the pinned formatter on the four files with 0 changed, shfmt 0 and shellcheck 0 findings in the two scripts.

**Not verified, and why:**

- Hydra's other two SystemNix jobsets (`systemnix-hosts`, `systemnix-lint`): not read. This session followed one error, the one the evaluation jobset carried.
- Whether the jobset's current error still stands at the time of reading: the evaluator reuses an errored evaluation until a source input moves; the read is 17:04.
- The position of the Forgejo mirror: this session has no key for it (`git ls-remote` answered `Permission denied (publickey)`), and its database is not under a `forgejo` name.
- How the lock wave of 2026-12-22 produced a `narHash` that no fetch yields: not found (section d).
- The cause of the GPU stall and the cvagent scan's failure beyond one journal line each: the scan's own words were `AI extraction failed, falling back to rule-based` and `23 of 31 repository scans failed`; that the stall is the reason is an inference.
- The second stream of this session: known from file modification times (12:56:20) and from worktrees and scratch directories that disappeared; its process was not identified.
- The flake check after another session added a different check to the same file at 15:53: not rebuilt; the selftest itself was rerun on the host.
- Generation 1083's boot entry read from the ESP itself, and `paperless-exporter`'s missing original beyond its traceback.

## a) Fully done

1. **The deploy.** Fired 2026-12-22 22:16 from `256c745b3`; evo-x2 switched to generation 1081 with running system, profile and boot entry in agreement. Two later deploys by other sessions followed (1082 at 01:03, 1083 at 13:16).
2. **The Crush wire capture, one of the four new battery failures.** Cause: the script graded every request a model id sent, so the session title request (a tool-less request without reasoning fields, sent through the small slot) was read as a failed main turn. A parallel session landed the fix in crush-config (`83af75d`, `10386c1`); this session refined the grading to one request per slot (`1a7aa60`, `998a9ba`, `docs/testing.md`). Proven by the battery's exact command three times and by the wire table (24 of 24 rows on the host, 17 before). The four commits are on origin (none unpushed at 17:02), and the check passes in the battery of the 12:52 deploy.
3. **Two of the four were transient.** The monitor365 API and UI and the llama-chat router failed during a storm-time activation and answered 200 on the re-probe.
4. **The lock defect behind the red Hydra jobset: diagnosed, repaired, proven.**
   - What: the lock wave `e09ea0012` (2026-12-22 08:21:01) moved node `nix-email` to rev `63ba366a` and recorded `sha256-H/NO6VwnKoW…`; three independent fetches of that rev give `sha256-c3hhFsKI7s71…`.
   - Effect: every evaluation that fetched cold died with `NAR hash mismatch in input 'github:LarsArtmann/nix-email/…'`. Hydra's `flakes:systemnix-evaluates` red since 2026-12-22 23:13; `catalog-inventory-sync.service` failed every hour from 09:00 to 06:00 (22 runs) and passed at 06:57, the first run after the repair; and once the wave's own store path had been collected, every fresh evaluation of the shared tree failed too.
   - Repair: the one hash line, written by nix in a detached worktree under a cold cache, applied to the main tree at 06:49:42; the daemon committed it at 06:51 as `5d714bf9c` (one file); it is on origin since the 12:29 push.
   - Proof: the single input fetches cold with an empty cache (rc 0 at 06:52:31); the evo-x2 toplevel derivation evaluates from a clean worktree with the repair (rc 0 in 3 min 38 s, 07:09:49) and failed in 83 s without it (04:47).
   - No generation is affected: the running system's closure holds no source path of that input; it acts at evaluation time only.
5. **The verifier, the row of 2026-12-06.** `scripts/verify-lock-float.sh` (mode 755): lists the nodes a float changed between two lock files and has nix verify each recorded hash against a real fetch, in an empty private store with an empty fetcher cache, so no warm path can hide a mismatch. `scripts/test-verify-lock-float.sh`: 14 legs with a real nix and no network, green on the host and in the build sandbox. Wired as the flake check `verify-lock-float-selftest`.
6. **The whole lock.** 466 nodes, all agree with a fresh fetch (the two `ssh://` nodes by hand). The wave commit itself, through the tool: 86 nodes, 85 pass, `nix-email` the one failure.
7. **Documentation, written by the second stream at 12:56:20 and read line by line by this one:** the float procedure in `docs/agents/nix-flakes.md` (line 28), a trap in `docs/services/hydra.md` (line 144), the CHANGELOG entry (line 9), the ticked row and one new `[blocked:push]` row in `docs/todo/pipeline.md` (lines 1327 and 1328; line numbers read at 17:34). Committed by the daemon at 14:20 (`a196894e3`, `bf853b87e`) with its heuristic message.
8. **The failed units classified** (7 at 04:29, 3 at 17:02), and the session's worktrees (ten) and scratch directories removed.

## b) Partially done

1. **Hydra's evaluation jobset.** The poisoned lock is repaired and proven, and the jobset is still red. Its evaluation of 2026-12-23 14:46 CET (id 74) gets past `nix-email` and fails on `collector-utils_2`: `Failed to open archive (… unable to download 'https://github.com/LarsArtmann/collector-utils/archive/18f52c81….tar.gz': HTTP error 404 … Not Found)`. That is the trap the runbook has carried since 2026-12-21 (`docs/services/hydra.md`, line 144): a private `github:` input, fetched as a tarball by an evaluator that holds no GitHub token, where that source path is not valid in its store. No row tracked it; the open Hydra row in `docs/todo/services.md` ("Hydra's three SystemNix jobsets fail every evaluation within a second"; its line moves, 1501 at 19:55) now says so.
2. **Prevention of the next poisoned hash.** The tool exists and is proven on the real wave; nothing runs it. The daemon's wave commits its lock without a cold fetch, in another repository (the `[blocked:push]` row).
3. **The cvagent scan.** Classified from its journal as consistent with the GPU stall (its AI extraction fails, then 23 of 31 scans fail, the "systemic" verdict at 06:16). It is one of the five fails that make every deploy exit 3. Not proven, not fixed.
4. **Commit messages.** The repair `5d714bf9c` and the verifier's commits carry `chore: auto-commit … (heuristic)`; the reason lives in the documents only. This session commits nothing by the owner's rule.

## c) Not started

- A repair for the `collector-utils_2` fetch on Hydra (section f, first item).
- Reading the errors of `systemnix-hosts` and `systemnix-lint`.
- The GPU stall itself: its row is `docs/todo/ai-stack.md` line 239, `[blocked:user]` (reboot evo-x2, or reset the iGPU by hand at the console, to clear the compute wedge that began on 2026-12-22 around 07:00); the commit `8d7d34af8` of 22:07 touched that file for a watch row about the price table, not for this one. Embeddings answered 503 at every read of this session; when that began was not read.
- `pim-sync`: the OAuth consent expired; the owner signs in.
- `paperless-exporter`: one original missing on disk under the paperless media directory (fails once nightly at 01:31); a data question.
- `nix-build-cleanup` and `inboxclean-sync` (the latter known since 11-28; not failed at 17:02): not read.
- Floating the SystemNix input `crush-config`: not needed for the battery (it reads the local checkout) and not done.

## d) TOTALLY FUCKED UP

1. **A lock with a hash no fetch yields sat in the shared tree for 22 hours, the fourth of its class.** Warm machines kept building from the path the wave had fetched; three deploys passed on it; every cold fetcher failed. The row asking for exactly this verifier was 17 days old.
2. **My order of work was wrong.** The one-line repair was proven by 03:34 (a worktree with the repair evaluated; the tree without it failed at 04:47), and I ported it at 06:49:42, after about two and a half hours spent on which commit the wrong hash belonged to. From the moment the wave's path was collected until 06:49 no session could evaluate the shared tree from a fresh fetch. The forensics found nothing. Port first, forensics after.
3. **I edited the verifier while the 466-node run was still reading it.** bash reads a script by offset; the run's tail died on `syntax error near unexpected token '('` (exit 2) and printed no summary. The 466 verdicts stand (the loop had been parsed); the exit code does not. The rule was in `AGENTS.md`.
4. **The script was created with mode 644.** The daemon committed it so; a later commit carries 755 (`git ls-files -s`: `100755` for both scripts).
5. **One overclaim in my message of 13:35, corrected here.** I wrote that Hydra's jobset error "is cleared". What I had read was an empty field at one moment; the next evaluation (14:46) left the jobset red on the next blocker. An empty read is not a verdict; the read to quote is the one after the next evaluation.
6. **A second stream of the same session worked in the same tree.** It wrote the four documents at 12:56:20 and removed my worktrees and scratch directories while this stream was out of its context, from about 08:25 to 12:55. I caught it three minutes after its writes, before writing the same documents a second time. Two instances spent one budget on one plan.
7. **Small wasted calls:** `nix eval --arg` applied to `--expr` does not apply arguments (nix 2.35.6); `nix derivation show` returned null; three Hydra queries on guessed columns; a psql `to_char` with `:MI`; an anchor comparison through `readlink` without `-f`, which printed `NO` for an anchored system.
8. **Every deploy now exits 3** until the GPU stall is decided: embeddings (two checks), the CPU sanity check, the cvagent scan, and Hydra's stored error are the five fails of the 12:52 battery. That held for that battery: a deploy of another session at 18:12:01 ended with exit 0 (postscript).

## e) What we should improve

1. **The daemon's lock wave** (projects-management-automation): fetch fresh, then run `scripts/verify-lock-float.sh` on its own commit before it commits the lock. The lesson of 2026-11-27 is in that repository's notes and the wave did not act on it.
2. **Hydra and private inputs:** decide the route once (a read-only GitHub token for the evaluator, or nested private inputs spelled to the Forgejo mirror). The same class stopped the jobset on 2026-12-21 and again today.
3. **The verifier:** a `--only <node>` filter for re-checking a few nodes, and a documented way to run it where an ssh identity exists (the lock spells no ssh address itself; this machine rewrites its git addresses to ssh, and a transient unit holds no key).
4. **Order of work for an evaluation-breaking defect:** repair as soon as one proof exists, forensics afterwards. A line for `AGENTS.md`, if the owner wants it.
5. **Two streams of one session:** before writing a document this session planned, read who else is writing it (file modification times within the last minutes, a status report of the same hour). The plan marker rule covers plan files only.
6. **Hydra's database clock:** its session is GMT; every time read from it moves one hour when written as CET. Worth one line in the runbook.
7. **The owner's commit rule** costs the history its reasons: repairs of this kind land as `chore: auto-commit … (heuristic)`. A short message file the daemon reads would keep the why in `git log` without an agent commit.

## Self-review: the three questions

**What did I forget?** The rule about editing a running script; the executable bit on a new script; that the repair outranked the forensics; that a report under `docs/status/` was due before the session ended (it is this one); to read the other two Hydra jobsets while I was in that database; that a queue run's staged files in `docs/status/README.md` and `docs/todo/services.md` are not mine to re-stage.

**What could I have done better?** Ported the repair at 03:40 instead of 06:49; run the 466-node run from a copy of the script; written the Hydra finding as "empty at this read"; asked the three questions of section g hours earlier, when the stall and the Hydra route first appeared.

**What can I still improve?** The verifier's filter and its unit mode; the runbook line on Hydra's clock; the annotation of the Hydra row; nothing else in this session's scope.

**Did I lie?** No. One claim was premature (d, item 5) and is corrected above; the documents the second stream wrote claim no Hydra success and stand as written.

**Ghost system:** the verifier is wired into the documentation and the flake check, and nothing in the pipeline calls it. Until the wave or Hydra runs it, it is a capability on a shelf. It should be integrated (e, item 1); its value was shown on the real wave, where it names the one wrong node of 86.

**Split brain:** the lock said one hash and the store served another content for three weeks of warm builds; the verifier is the instrument that reads both. In the documents, the incident is told in four places by convention (changelog, procedure, runbook, library row) and they agree.

**Removed something useful?** No. Nine worktrees and the scratch directories of this session are gone; 24 MB of logs stay under `/home/lars/.cache/deploy-2026-12-22/`.

**Scope creep?** The verifier was a queued row and the repair's natural companion; the Hydra follow-up is the same error followed one step further. No other scope was taken.

**Tests:** the verifier has 14 legs with a real nix and no network, in the flake check. Not tested: the two ssh-fetched nodes from a unit (the tool names that limit itself).

**Inherited claims:** the four documents were re-read against the commands they cite, not against their sources again: the wave commit's node count (86), the 466 nodes, the 22 inventory runs. Each matched this session's own logs.

## f) What to get done next

Twelve items, ranked; the list is not padded to fifty. Rows: "row" means a library row exists or was written with this report.

1. **Hydra: repair the `collector-utils_2` fetch** (token for the evaluator, or the input spelled to the mirror). Row: the open Hydra row in `docs/todo/services.md`, annotated today. Question 1.
2. **Decide the GPU stall** (embeddings, the brain's units, the cvagent scan, `service-health-check`, and with them the exit 3 of every deploy). Row: `docs/todo/ai-stack.md` line 239, `[blocked:user]`. Question 2.
3. **The daemon's lock wave: fetch fresh, run the verifier, then commit.** Row: `docs/todo/pipeline.md` line 1327, `[blocked:push]`.
4. **Read the errors of `systemnix-hosts` and `systemnix-lint`** (the same database, two more jobsets). Row: the Hydra row covers all three.
5. **`pim-sync`: sign in again.** Rows exist in four libraries.
6. **`paperless-exporter`: restore the missing original or forget the document.** Rows: `docs/todo/services.md`, `docs/todo/storage.md`.
7. **`verify-lock-float.sh --only <node>`, and a run under an identity that can fetch `ssh://`.** No row; small.
8. **One runbook line: Hydra's database session is GMT.** No row; one line.
9. **How the wave computed a `narHash` no fetch yields** (four occurrences since 11-27). Part of item 3's row.
10. **A commit message for `5d714bf9c`** (amend-forward by a hand that may commit, or the daemon's message file of e, item 7). Owner's choice.
11. **`nix-build-cleanup`** fails before its main step on every run. No row written; not read.
12. **Whether the second stream of this session is expected.** Question 3.

Harvest record: item 3 is a row since 12:56; item 1 is an annotation on an existing row, written with this report; items 2, 5 and 6 name rows that exist; items 7, 8, 11 and 12 are deliberately not harvested (7 and 8 are below a row's size until someone takes them, 11 is unread, 12 is a question). No queue row minted: the queue is at its cap and none of these is `[ready]` for an agent today except 4 and 7.

## g) Questions I cannot answer myself

1. **Hydra's private inputs:** should the evaluator get a read-only GitHub token (yours to mint), or should the nested private inputs be spelled to the Forgejo mirror in the lock (I can do that; it changes node types for every consumer)? The runbook names both routes and picks neither.
2. **The GPU stall:** embeddings answers 503 (every read of this session, the last at 17:34) and the brain's two units sat above 100 % of one core at this session's reads. Is a reboot or a GPU reset wanted now (it ends every session on the box), or should the box keep running as it is until a quieter hour?
3. **The second stream of this session** is identified in the postscript: another resumed copy of this conversation, alive at 20:00:04. What I cannot decide: when a session is interrupted for length and resumed, is the copy that was interrupted meant to keep running beside the resumed one? If not, one of the two has to yield, and neither can tell which. Tell me which one yields, and whether the tooling should stop the other.

## Corrections after the first commit

The daemon committed the first version of this file and its index entry before a verification read of 17:34 was carried into it. That read (file modes, commit times, document line numbers, the journal of the inventory sync, the lock, embeddings) changed seven statements of the first version, at 19:55: the runbook's line (143, now 144), the library's rows (one line named, now two), the ssh wording (the lock spells no ssh address; the rewriting is this machine's), the start of the embeddings failure ("since 01:30", a time no read of this session backs; removed), the duration of the cold probe ("2 s", not read; removed), the name of the replaced transcript file, and one test claim that was not this session's to make (removed). A lesson for the next report: numbers written from a compacted summary are re-read before they are written down.

## Postscript, 20:10 CET, after three more interruptions

The session was interrupted three more times for its length after 17:25; each resume began with the same request. What was read between 19:59 and 20:08, on `c52c0c665`:

- **The second stream, identified.** The daemon committed this file and its index entry at 18:00:44 (`c353bb0f1`, `01b69d5d1`). At 20:00:04 the file changed under this stream a second time, and the change was the seven corrections this stream had planned after its own read of 17:34 (the section above), worded by another hand: a second resumed copy of this conversation was alive at 20:00:04 and ran the same plan. The annotation of the Hydra row in `docs/todo/services.md` ("Hydra's three SystemNix jobsets fail every evaluation within a second") is in place; this stream did not write it. From 20:03 this stream wrote this postscript, the citation of the stall's row (section c, section f, Evidence) and the pointer in d, item 8, nothing else.
- **Host.** No reboot (up since 2026-12-20 20:11); the running system and the profile agree; newest generation `system-1085`. A deploy of another session that started at 18:12:01 ended `deploy exited code=0`; its battery lines were not read.
- **Failed units (4):** `crm-alarm-projection-lag.service`, `inboxclean-sync.service`, `pim-sync.service`, `service-health-check.service`. `nix-build-cleanup` is no longer among them; `crm-alarm-projection-lag` is new to this session and was not read.
- **`llama-embeddings`** answered 503 at 17:34 and at 19:59.
- **Hydra `flakes:systemnix-evaluates`:** newest evaluation 78 at 17:14 CET; the end of its error text is the same `collector-utils_2` 404. Nothing in section b changes.
- **The lock.** The next wave, `227c4f233` (20:02:31, four lines, one changed hash), is the first since the repair. Through the verifier, from the wave's parent lock to the committed lock, with a cold cache, at 20:08: 1 node to verify, 1 pass, 0 fail (`verify-wave-2008.log`). So the recommendation of e, item 1 was carried out by hand within six minutes of the wave; the wave itself still fetches the way it did.
- **Corrected in this pass.** `8d7d34af8` is not the stall's row (above). And a sentence of this stream's own, at 17:39, said a parallel report on this session had been written; the index entry it saw was this stream's own. The resume messages themselves are the likely origin of the second stream: this is a reading of the mechanism, not a proof.

## Evidence

- Logs and the two lock files compared: `/home/lars/.cache/deploy-2026-12-22/` (`verify-all.log` with the 466 verdicts, `ev-final.*`, `ev-wt-head.err`, `lockfix.patch`, `two.from.lock`, `nixfetch/`).
- Commits: `e09ea0012` (the wave), `5d714bf9c` (the repair), `a196894e3` and `bf853b87e` (the documents), `227c4f233` (the next lock wave, 20:02:31, sound through the verifier).
- The verifier's run on that wave: `verify-wave-2008.log` under the same directory, with `lock.before-wave` beside it.
- The replaced stretch of this session: `.crush/compaction/9af3c9d2-2d9c-49af-ab06-9df82b9613ef/1798043165-e12d4ca75e54.txt`.
