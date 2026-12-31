# Five-task window, the done prompt repeated: re-verification of the window report of 2026-12-22 at HEAD, every landing green, band drift none recorded, one figure of the earlier report corrected (2026-12-22 21:58)

**Written:** 2026-12-22 21:58 CET (the clock, read in the command that took the lease before this file was placed). HEAD `ed3d7645b`.
**Provenance:** queue run `000001a29c4087f4bd73492c9fab00000000`, the done prompt of the five-task window, sent again after the report of that window was written and committed. This is a verification-only pass, as the dispatch's dedup rule asks.

**The earlier report (same window).** `docs/status/2026-12-22_07-40_done-prompt-five-task-window-pi-dns-failover-drill-pma-gatus-checks-overview-vhost-pin-two-review-finding-fixes-full-status-self-review.md`: skeleton `5fb9771c0` (07:47:16), filled on `50140facb` at 20:53, its close-out note `d7642fd23` (hook walk 21:30:57 to 21:34:24). The dedup check at 21:57 names that report for all five task ids of the window (`grep -rl` over `docs/status/README.md` and `docs/status/*.md`); the id of the drill is also named by `docs/status/2026-12-14_18-25_window-reverification-five-task-window-20261130-1212-report-of-00-42-requeued-by-slow-verify-gate-pi-dns-probe-deployed.md`, a report of another window.

## a) FULLY DONE

By citation, section a of the earlier report: the Overview vHost `/etc/hosts` pin live, the PMA and journald-staleness checks in tree with their row closed, the postfix bounce-metric row ticked with its open asks split into rows, the journald-staleness runbook corrected. Each landing was read again at HEAD `ed3d7645b` and on the host at 21:57:

| Landing                             | Read at 21:57                                                                | Verdict   |
| ----------------------------------- | ---------------------------------------------------------------------------- | --------- |
| The pin in the module               | `modules/nixos/services/overview.nix:139` at HEAD                            | green     |
| The pin on the host                 | `/etc/hosts` names `overview.home.lan` and `knowledge.home.lan`, four lines  | green     |
| The generation                      | running system `n9jpv9bd…` equals the newest profile link `system-1080-link` | green     |
| The five rows of the earlier report | each title once in `TODO_LIST.md`, in the working copy and at HEAD           | green     |
| The CHANGELOG words of the two pins | "live on evo-x2 since generation 1080, deployed at 17:24" twice at HEAD      | green     |
| The drill's row                     | still `[blocked:user]` on the owner                                          | unchanged |
| The commits with the footer         | `5fb9771c0` and `d7642fd23`                                                  | green     |

## b) PARTIALLY DONE

By citation, section b of the earlier report. Still open at 21:58: the three further reads of the row "Knowledge Graph hosts pin: read it live after the first deploy that carries it" (its library row still carries `[blocked:deploy]`, `docs/todo/services.md`), and the outcome of the parity watcher of 2026-12-14. Noticed in passing: the queue copy of that pin's read row no longer matches its blocked tag in `TODO_LIST.md` (0 rows against 1 in the library), so the two surfaces differ since another session's edit; not changed here, as this pass may only tick or append.

## c) NOT STARTED

By citation, section c of the earlier report. This pass appended no row and ticked none.

## d) TOTALLY FUCKED UP

By citation, section d of the earlier report (d1 to d7). One figure of d6 is corrected here:

- **Correction.** The earlier report counts three dispatches of the done prompt and "two paid dispatches"; this prompt has since arrived a fourth time (07:19, 14:15, 20:52, 21:56). The task record reads `attempts: 1` at 21:57, and each repeat landed in the same session, cut for length: so these were re-prompts of one claim after interruptions, not four claims. The cost is the session's, not four claims' worth; the count of prompts stands.

## e) WHAT WE SHOULD IMPROVE

1. **The repeat dispatch after a committed report** (the double dispatch the dedup rule asks to record). The third prompt committed the report with its footer at 21:34:24 (`d7642fd23`) and recorded its verdict in the file that prompt named; the fourth arrived at 21:56, and that verdict file is gone. Whether the queue read it and re-sent anyway, or lost it with the session's interruption, is not known to me. The existing rows own the class: "Done-prompt verdict-loss ordering" (`TODO_LIST.md:3841`) and "Done-signal semantics once the dedup preflight ships" (`TODO_LIST.md:1152`). No new row.
2. **A done prompt could recognise its own earlier report before it reads anything else.** The dedup rule sends a repeat to a verification-only pass only after the agent has grepped; naming the earlier report in the prompt (the queue knows the footer commits of the task) would make the repeat a two-minute run.
3. **The amend rule of the prompt** stays wrong for this repository (the earlier report, e2; queued as a row).

## f) Up to 50 next things

None new. The 22 of the earlier report stand; its five rows are at HEAD.

## g) Questions I cannot answer myself

None new. The three of the earlier report are queued as blocked rows.

## h) BAND DRIFT

Read fresh at 21:57: **none recorded.** `tq facts --after 0 --type task.reprioritized` prints `(0 facts)` for the whole journal; the control of the same command with `--type task.dead-lettered` prints 618 facts. No move of this window needs an explanation, and the journal holds no fact type that could record one (the earlier report, section h).

## Contradictions found

None between the earlier report and HEAD. One figure corrected (d, the count of claims); one wording: `d7642fd23` carries its author date 21:30:57, the start of its hook walk, and landed at 21:34:24.

## Harvest log

- **MINTED:** nothing. **TICKED:** nothing. `TODO_LIST.md` and the libraries were not edited by this pass.
- **Living docs:** `CHANGELOG.md`, `AGENTS.md`, `README.md`, `ROADMAP.md`, `FEATURES.md` not edited; no report archived.
- **Index:** one row for this report at the top of `docs/status/README.md`.

## Evidence

- The reads of 21:57 in one command: the dedup grep, `git show HEAD:modules/nixos/services/overview.nix`, `/etc/hosts`, `readlink /run/current-system` against the newest `system-N-link`, the five titles in the working copy and at HEAD, the CHANGELOG words at HEAD, `git log --grep` on the footer, `tq facts` twice, `tq show` of this task.
- No cache copy was made of that command's output; this file is the record.
