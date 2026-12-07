# lib/lars-packages.nix comment burndown — 909 → 212 lines, provably code-identical

**Date:** 2026-12-07 10:27 CET
**Scope:** one file (`lib/lars-packages.nix`) plus two doc corrections it caused, plus read-only CI triage of the failing `nix-check` run I was warned about at session start.
**HEAD at authoring:** `93458803e` (12 commits ahead of `origin/master`, all unpushed; the daemon swept this session's work into `75b24d1f7` and `93458803e`).
**Not deployed, not pushed.** Nothing to deploy: every package's `drvPath` is unchanged.

---

## Verdict

The file lost 697 of its 909 lines (−77%) and kept every binding, every `vendorHash` literal and every present-tense fact. The shim doctrine now lives in exactly one place (the `flakePkgShim` doc comment) instead of being restated, contradicted and re-dated ~15 times per entry. Proof it is comment-only: comment-stripped source is byte-identical to the pre-cleanup file, and all 31 packages evaluate to the same store paths.

---

## §a Fully done

1. **Burndown.** `lib/lars-packages.nix` 909 → 212 lines. Removed: per-wave `RE-STALE / DROPPED / RE-ADDED` chains, `/tmp` and `~/.cache` probe-log paths, drv hashes of dead revs, six paragraphs of bootstrap-exception narrative. That history is in `git log -p lib/lars-packages.nix`, and this cleanup itself is recoverable the same way.
2. **Doctrine single-sourced.** `flakePkgShim` now carries the whole shim contract once: why a shim exists, first-hand-probe-at-the-locked-rev, the drop-safety test (`got == upstream bake`), the treadmill warning, the never-two-surfaces-with-two-values rule, the "a valid FOD path proves nothing — verify with `nix-store --realise --check`" trap, and the two re-stale drivers (follower input re-stales on OUR root pin move, non-follower on its own lock move — the distinction that once mis-diagnosed `invoices`).
3. **Fact preservation audit.** Every present-tense fact was re-homed rather than dropped: consumers (`packages.nix`, `base.nix`) and the `quick-go` pre-deploy batch in the header; twin surfaces for `journal`/`_journal-package.nix`, `tq`/`tq-agent-pool.nix`, `timesheets`; private repos (`journal`, `project-dependency-graph`); ports/vHosts/runbooks (`invoices` :8110, `journal` :8484, `timesheets` :8109); `doCheck = false` reasons (`timesheets`, `tq`); `todo-list-ai`'s restore condition; the `cqrs-lint` "`packages.default` is a no-op derivation" trap; `docs-gates`' no-FOD-by-contract claim; `templ`'s ADR-0004 rationale; `branchid-lint`'s input-name collision; `go-hotspot`'s unpushed upstream fix; `art-dupl`'s fork-pins-templ-generation fact.
4. **Verification battery** (all run in-session, commands in §Evidence): `nix-instantiate --parse` OK; comment-stripped diff vs the pre-cleanup file → `CODE IDENTICAL`; drvPath A/B over all 31 packages → identical; `nix fmt -- <file> --fail-on-change` → 0 changed; `statix check` and `deadnix` on the file → clean.
5. **Fixed the citation I orphaned.** `docs/agents/nix-flakes.md:85` said the cached-FOD trap "had sat in the tq shim's own comments since 2026-10-28" — I deleted those comments. The sentence now points at the doctrine block and keeps the historical fact.
6. **Fixed a memory defect I hit.** `AGENTS.md:189` documents `--fail-on-change` without saying the flag goes AFTER the paths; passed before `--` this nix rejects it. Clarified in place.
7. **CI triage of the run I was pointed at** (read-only, `47779008062`): `nix-check` fails at the statix leg on `modules/nixos/services/dns-blocker.nix:1652` and `flake/parts/checks/selftests.nix:1967` (`useless_parens`), and `vm-tests (boot)` + `vm-tests (mail-relay)` fail. Both classes already have owners: `TODO_LIST.md:1646` (owner-blocked on the private-input token for VM tests), `:1736` (statix warnings committed to HEAD), `:1151`, `:1102`.

## §b Partially done

1. **Cross-reference audit is name-level, not line-level.** ~8 service modules cite "class comment: lib/lars-packages.nix `flakePkgShim`". I verified the phrase still resolves to the doctrine block; I did not re-read each citation's surrounding claim.
2. **Commit provenance.** The work rode two heuristic daemon commits (`75b24d1f7` "auto-commit 24 changed file(s)", `93458803e` "3 changed file(s)"). I did not amend: `75b24d1f7` also contains another session's `legacy/` deletions and a status report, and amending would rewrite their commit under my message (the 2026-11-15 identity incident). So the repo's history for this change is a heuristic message plus this report.
3. **A/B proof currency.** The drvPath A/B ran before the two follow-up comment inserts (`art-dupl` note, the follower/non-follower bullet). The final file is proven only by the comment-stripped diff being identical to HEAD's code — true, but a second eval would be the stricter receipt.
4. **Darwin leg.** The file is cross-platform, but I only evaluated `x86_64-linux`. Code identity plus a platform-agnostic parse make a darwin surprise implausible, not impossible to have cared about.

## §c Not started

1. No full `nix flake check`, no toplevel keep-going build. Deliberate: the change is comment-only with a drvPath A/B, CI is red for unrelated reasons, and the box bans heavy evals under IO pressure.
2. No pre-commit-hook dry run (the daemon used `--no-verify`; I ran the file-scoped legs — statix, deadnix, alejandra — standalone instead).
3. No re-bloat guard (nothing stops the next agent from re-adding 600 lines of archaeology).
4. Not deployed — intentionally; a deploy would be a no-op switch.

## §d Totally fucked up / wrong turns

1. **Wasted an eval on broken Nix.** My first A/B command wrote a comma-separated list; Nix lists are whitespace-separated. One round trip gone.
2. **Wrongly concluded a tool limitation.** `nix fmt --fail-on-change -- <path>` failed, and I moved on saying "this nix rejects the flag" — then finished with a weaker format proof. The flag exists; it belongs after the paths, and `docs/agents/nix-flakes.md:225` says so. Root cause: the knowledge routing table sends nix work to that file and I didn't open it before declaring a limitation. Memory now corrected; the generalisable rule is "an unfamiliar tool rejection is a doc lookup, not a conclusion".
3. **I orphaned a doc sentence and found it only in self-review.** I audited the file's own facts obsessively but never grepped the repo for text citing the comments I was deleting. Fixed now; the class is real and will recur.
4. **My work is attributed to nobody.** Because of the daemon swarm, the 697-line deletion arrives in history as `chore: auto-commit 24 changed file(s)`. I judged an amend unsafe (foreign files in the same commit) rather than fast — but I also never warned about it in the moment; the first mention is this report.
5. **Near-miss on an unverified header claim.** I nearly wrote that the set feeds the `quick-go` batch on the strength of memory; I did read `flake/parts/packages.nix` and it is true, but the draft preceded the check. This file is eval-forced for every session, so an unverified claim in its header is expensive.

## §e What we should improve

- **Reference integrity on deletion.** Deleting a comment block is a rename for the docs. A cheap check (grep each doc for quoted phrases that no longer exist in `lib/`) would have caught §d.3 automatically.
- **The archaeology is not unique to this file.** `flake.nix`'s 927-line parser-locked input registry and at least seven service modules (`mr-sync.nix`, `projects-management-automation.nix`, `project-discovery-daemon.nix`, `tq-agent-pool.nix`, `_journal-package.nix`, `discordsync.nix`, `papdashboard.nix`) carry the same RE-STALE chains. If the owner likes this result, that is the largest remaining declutter win in the repo — and `flake.nix` needs the careful path (eval-forced, parser-locked).
- **A/B as a habit.** For comment-only edits to eval-forced files, "comment-stripped diff identical + drvPath A/B identical" is a 90-second receipt that replaces "trust me, it's comments". It deserves to be a script.
- **Stop restating decisions in comments at all.** The single biggest contributor to the old file was that each re-stale appended a paragraph instead of editing the existing one. A one-line rule in `docs/CONTRIBUTING.md` ("comments are present tense; waves belong in git history and the deploy log") would have prevented 700 lines.

## §f Up to 50 things to get done next

Harvest policy for this list: **deliberately not harvested into `TODO_LIST.md`** except where a row already exists (cited). Rationale: items 1–9 are follow-ups of a single-session refactor whose owner ruling (question 3 in §g) has not landed, and the queue's intake rule is "close at least as many rows as you mint". Rows that already own the CI items are cited so nothing is re-derived.

1. Same burndown for `modules/nixos/services/mr-sync.nix` (~60 lines of shim archaeology). [mine-proposed]
2. Same for `projects-management-automation.nix`. [mine-proposed]
3. Same for `project-discovery-daemon.nix`. [mine-proposed]
4. Same for `tq-agent-pool.nix`, keeping the twin-value warning. [mine-proposed]
5. Same for `_journal-package.nix`. [mine-proposed]
6. Same for `discordsync.nix` and `papdashboard.nix`. [mine-proposed]
7. `flake.nix` input registry: present-tense-only pass (parser-locked — needs the worktree discipline). [mine-proposed, high risk]
8. Add an orphaned-citation check (docs citing deleted comment text). [mine-proposed]
9. Add `scripts/ab-lars-packages.sh` wrapping the drvPath A/B. [mine-proposed]
10. Re-run the drvPath A/B on the final file for a stricter receipt. [mine, 1 min]
11. Line-level verify the ~8 "class comment" citations in service modules. [mine]
12. Evaluate the darwin config for the same change. [mine]
13. Write the comment-budget rule into `docs/CONTRIBUTING.md`. [mine-proposed]
14. Un-red `nix-check`: statix `useless_parens` at `dns-blocker.nix:1652` + `selftests.nix:1967`. → owned by `TODO_LIST.md:1736`/`:1646`
15. Un-red `vm-tests (boot)` and `vm-tests (mail-relay)`. → owned by `TODO_LIST.md:1646` (needs the private-input token from the owner)
16. Rewrite the two heuristic commit messages once the tree is quiescent. [blocked on §g Q2]
17. Trim `docs/agents/nix-flakes.md` the same way (it is the file every nix change is routed to, and it is now mostly dated history). [unowned, large]
18. Audit the other long-lived lib/ comments (e.g. `lib/flake-input-pin-audit.nix`, `lib/lock-audit.nix`) for the same bloat. [mine-proposed]
19. Confirm no service module duplicates a `vendorHash` value that this file now states differently (twin drift check). [mine]
20. Document the twin-surface table once (currently prose repeated in 4+ places). [mine-proposed]
21. Replace the four `~/projects/...` references in comments with repo-relative or doc pointers where they are the only location. [mine-proposed]
22. Check `docs/todo/pipeline.md`'s buildflow handoff row still matches the shim comment. [mine]
23. Verify `docs/todo/upstream.md`'s cqrs-lint cycle note is still accurate after the cleanup. [mine]
24. Confirm no report under `docs/status/` quotes the deleted comment text as a live source. [mine]
25. Decide whether shim spec/got history gets a permanent ledger (see §g Q1). [blocked on owner]
26. Add the "comments are present tense" line to the crush-config repo's `references/lessons.md` (cross-project class). [mine-proposed, separate repo]
27. Run `scripts/session-start-probe.sh` to record the CI/backlog baseline this report lacks. [mine]
28. Re-check whether `nix-check.yml`'s statix pin (already lock-derived) is what made these two findings visible only now. [mine]
29. Review `art-dupl`'s fork comment against the upstream repo state before the next lock move. [watch]
30. Consider deleting `docs/agents/nix-flakes.md`'s "Consumer-side shims" bullet duplication now that the file states the doctrine. [mine-proposed]
31. Sanity-check the file's header claim about `quick-go` after any change to `flake/parts/packages.nix`. [watch]
32. Keep `lib/lars-packages.nix` under a soft ceiling (say 260 lines) so a re-bloat is visible in review. [mine-proposed]

## §g Three questions I cannot answer myself

1. **Shim history.** The per-wave `specified X / got Y` trail is now only in git history and the deploy logs. Do you want it preserved in a `docs/shim-ledger.md` (auditable without `git log -p`), or is git enough?
2. **Commit provenance.** `75b24d1f7` and `93458803e` are heuristic daemon commits sharing my change with other sessions' files, all unpushed. Should I rewrite/reword them so this change carries a real message, or leave daemon messages alone as a matter of policy?
3. **Scope of the burndown.** Do items 1–7 in §f (the seven service-module twins and the `flake.nix` input registry) get the same treatment, or does this stop at `lib/`?

---

## Evidence

```text
$ wc -l lib/lars-packages.nix ~/.cache/lars-cleanup/old.nix
  212 lib/lars-packages.nix
  909 /home/lars/.cache/lars-cleanup/old.nix

$ nix-instantiate --parse lib/lars-packages.nix
PARSE OK

$ diff -u <(sed 's/#.*//' old.nix) <(sed 's/#.*//' lib/lars-packages.nix)   # comments stripped
CODE IDENTICAL

$ nix eval --impure --json --expr '…mapAttrs (n: p: p.drvPath) over the 31 package names…'
DRVPATHS IDENTICAL: 31 packages        # baseline vs post-edit, env jq -S + diff

$ nix fmt -- lib/lars-packages.nix --fail-on-change
formatted 0 files (0 changed)

$ statix check lib/lars-packages.nix ; deadnix lib/lars-packages.nix
(no findings, rc 0)

$ gh run view 47779008062 --repo LarsArtmann/SystemNix
X nix-check          → "Run statix linter" (useless_parens: dns-blocker.nix:1652, selftests.nix:1967)
X vm-tests (boot)
X vm-tests (mail-relay)
✓ shellcheck
```

Store paths are the receipt: same 31 `drvPath`s means no hash, no input, no override changed, which is the only thing a comment edit is allowed to do.
