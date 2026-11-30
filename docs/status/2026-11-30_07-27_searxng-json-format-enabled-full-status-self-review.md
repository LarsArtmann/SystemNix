# SearXNG JSON format enabled: full status + self-review (2026-11-30)

**Scope.** One session, one task: the owner ruling "Enable json search formats for SearXNG" landed in-chat and closed the queued `[decision]` row (TODO_LIST:622, filed 2026-11-24, parked on tq ask `9194b4fa`). Work window ≈ 06:5x–07:27 CET. SystemNix HEAD moved `5add3236c` → `53f4d5b7d` under me (auto-commit daemon, batches detailed in the appendix). **The verdict in one line: the config layer is fully done and eval-proven; the LIVE layer is not — `/search?format=json` still answers 403 on the box until the next deploy.** A parallel session is active in this tree (wifi-failover + buildcache work; its status report landed untracked at 07:24) — its files were flagged, never touched or co-verified.

**Session evidence, artifact beside each claim** (all commands run 2026-11-30):

| # | Claim | Artifact |
| - | ----- | -------- |
| E1 | `search.formats = [ "html" "json" ]` renders on evo-x2 | `nix eval --json .#nixosConfigurations.evo-x2.config.services.searx.settings.search.formats` → `["html","json"]`, run twice: once on the pre-format bytes (06:5x) and once after `nix fmt` rewrote the list to its canonical multiline form (07:1x, job 012) |
| E2 | The module edit is formatter-canonical | `nix fmt -- --fail-on-change modules/nixos/services/searxng.nix` errored once ("unexpected changes detected": the pinned alejandra wants the 2-element list multiline), then rc=0 clean on re-run |
| E3 | The new smoke leg is syntactically + lint clean | `bash -n scripts/post-deploy-check.sh` → OK; standalone `shellcheck -S warning` → clean (run standalone because daemon commits bypass the staged-file pre-commit legs) |
| E4 | TODO gate passes on the closed rows | `scripts/check-todo-system.sh` → rc=0, "OK: TODO queue/library structure clean"; the 100 unharvested-§f WARNs are pre-existing parallel-session noise (WARN-only) |
| E5 | No stale live claim remains | `grep -rn 'formats = \[ "html" \]\|JSON API is disabled\|html-only hardening?'` over modules/ scripts/ docs/services/ docs/agents/ docs/todo/ docs/gotchas-archive.md TODO_LIST.md FEATURES.md README.md tests/ → only the closed library row quoting the historical question title |
| E6 | Lock context for the pending deploy | `flake.lock`: dnsblockd → `38e68025` (past the `1bdb26e9` build-break named in the 2026-11-29 CHANGELOG entry as blocking every deploy); whether that rev clears the break was NOT verified (build excluded from this session) |
| E7 | Daemon commit contents audited | `git show --stat` on `f81a2848d` (clean: 3 of my files), `aba7709a4` (MIXED: my 2 TODO files + foreign `flake.lock` float), `d656b26a6` (MIXED: my 3 files + foreign CHANGELOG/wifi-failover files) |

## a) FULLY DONE

| # | Item | Where | Evidence |
| - | ---- | ----- | -------- |
| A1 | The format flip itself: `formats = [ "html" "json" ]` with a dated owner-ruling comment (why: agent consumption via `/search?format=json`; external stays SSO-gated, JSON is LAN-readable) | `modules/nixos/services/searxng.nix:120-126` | E1 — `["html","json"]` on the evo-x2 render, both pre- and post-format |
| A2 | Formatter canonicality of the edit | same file | E2 — pinned treefmt accepts it; the rewrite it made (multiline list) accepted |
| A3 | Post-deploy smoke now owns the new contract: JSON leg added beside the HTML leg (`format=json` must answer a body containing `"results"`; 403 = html-only revert), stale "JSON API is disabled by design" comment replaced, file-then-grep pattern kept (SIGPIPE-trap doctrine), `PORT_SEARXNG` reused from the manifest loader (no new port literal) | `scripts/post-deploy-check.sh:862-880` | E3 — bash -n + standalone shellcheck clean |
| A4 | Runbook states the new posture in all three places (key-settings line, the former "Blocks JSON API (403)" trap bullet, the 2026-11-24 streaming close-out) with the resolution date + ruling + consumers | `docs/services/searxng.md` | grep E5; text reviewed in diff |
| A5 | Gotchas-archive row rewritten: the html-only hardening kept as HISTORY (2026-07-28 → 2026-11-29), mechanism kept (any unlisted format 403s), new posture + consumers stated | `docs/gotchas-archive.md` (SearXNG row) | E5 |
| A6 | FEATURES row: JSON API noted; ALSO cured the row's internal self-contradiction ("POST→GET method switch" vs "POST-only search (privacy)" — stale since the 2026-08 GET switch), fix-on-sight permission | `FEATURES.md` (SearXNG row) | E5 + diff |
| A7 | README services table: "POST-only" → "JSON API for agents" | `README.md:121` | E5 |
| A8 | Decision row CLOSED on BOTH surfaces: TODO_LIST one-liner ticked with DONE summary; the matching library row **did not exist** (2026-11-24 authoring queued only the one-liner) and is created closed, explicitly recording the drift closure — "queue one-liners and their library entries must not drift" satisfied | `TODO_LIST.md` (ex-622) + `docs/todo/services.md:100` | E4 + E5 |
| A9 | TODO gate green on the new rows | `scripts/check-todo-system.sh` | E4 — rc=0 |
| A10 | CHANGELOG entry in house style (dated, "owner ruling, in tree, deploy pending" marker, consumer + smoke-leg consequences stated) — initially forgotten, added at close-out | `CHANGELOG.md` top bullet | diff vs `53f4d5b7d` |
| A11 | Daemon-commit audit under the multi-agent discipline: three commits carried my 8 files; two are mixed batches; foreign co-passengers flagged to the user, never co-verified or reverted | appendix | E7 |

## b) PARTIALLY DONE

| # | Item | Done | Missing |
| - | ---- | ---- | ------- |
| B1 | **The task as the user experiences it** — "enable json search formats" | Config layer: flip, comment, docs, queue (A1–A8) | LIVE layer: the box still runs the html-only generation; `format=json` still 403s until a deploy carries `restartTriggers`' restart. Everything else in this report orbits this gap |
| B2 | Eval proof of the flip | Both evals green (E1) | The FIRST eval ran before the formatter rewrote the list; the gap was closed by the second eval only at close-out. A future session editing the file again must re-eval after any `nix fmt` rewrite — recorded in (e) |
| B3 | The new smoke leg's own verification | Syntax + lint (E3) | No functional selftest: the leg has never executed against a live 200 NOR against a live 403. It also inherits the queued "SearXNG smoke leg must diagnose the lie condition" class (`docs/todo/services.md` 1105) — a zero-results engine night answers `"results":[]` and passes (by design: the leg gates the FORMAT, not engine health), but that choice is undocumented in the leg's comment |
| B4 | Deploy-feasibility context for the pending go-live | Lock rev checked (E6: dnsblockd `38e68025`, past the named build-break `1bdb26e9`) | Whether the break is actually cleared at that rev needs a build/FOD probe — not done (out of session scope) |

## c) NOT STARTED

| # | Item | Why it exists |
| - | ---- | ------------- |
| C1 | The deploy + its full ritual (quiescence probe → gates → anchor discipline incl. boot-entry anchor → post-deploy battery with the new JSON leg green) | The ask is only half-true until this runs |
| C2 | Consumer wiring: the decision row's stated consumers (hermes web-search / MCP wrappers over `/search?format=json`) — none wired; which consumer comes first is an owner pick | The ruling enabled the SURFACE, not the consumers |
| C3 | VM-test leg pinning the new contract (`tests/test-searxng.nix` asserting `format=json` answers 200 in the VM — the inverted form of archived follow-up #37 "write a test that verifies JSON API is blocked") | Nothing machine-checks the format besides the deploy smoke |
| C4 | tq ask `9194b4fa` disposition (parked 2026-11-29 asking the owner this same question) | Owner-side surface; the ruling answered it in-chat but the parked ask is not mine to close |
| C5 | A curl example of the JSON API in the runbook for future consumer authors | Cosmetic polish identified while rewriting the runbook |

## d) TOTALLY FUCKED UP

**No catastrophe.** Nothing broke, nothing deployed, no secret touched, no foreign work damaged, both evals green, every doc surface consistent. The honest dents, worst first:

| # | Dent | Severity | Disposition |
| - | ---- | -------- | ----------- |
| D1 | **Claim-vs-bytes gap**: I reported "eval-verified" to the user BEFORE the formatter rewrote the list; at that moment the claim covered bytes that no longer existed. The rewrite is semantically neutral and the re-eval (07:1x) closed the gap, but for ~15 min the headline claim outran its evidence | Medium | Healed in-session (E1, second run); lesson in (e) E2 |
| D2 | **Incomplete daemon-commit sweep on first pass**: I audited only the newest commit (`d656b26a6`) when I flagged mixed batches; the older `aba7709a4` also carried a foreign `flake.lock` float and I called my TODO commit clean until the close-out audit | Medium | Found + flagged in close-out (E7); a lock float riding my commit is exactly the deploy-race class AGENTS.md warns about |
| D3 | **CHANGELOG duty forgotten**: house style (visible in the file's own top bullets) gives every service-facing wave a dated entry; I wrote none until the close-out | Low-Medium | Added (A10) |
| D4 | **Smoke leg landed untested** (B3) — the repo has burned itself repeatedly on unverified gates (§15's SIGPIPE-died gate ran DEAF 45 days); shipping a new gate leg without even a fixture run repeats that shape at small scale | Low-Medium | Named in C3/B3; not self-fixed in-session |
| D5 | **My work is buried in heuristic daemon commits, two of them mixed with foreign files** — history attribution for this wave is poor (the 2026-11-15 identity-rule hazard), and repair by amend-forward is now messy because mixed batches must not absorb each other | Low-Medium | Left as-is: no commit without explicit instruction (standing rule); owner can `git reset --soft` + pathspec-recommit if wanted |
| D6 | **README/FEATURES "POST-only" staleness survived 4+ months** and I found it by accident during the sweep, not by reading the target docs before editing | Low | Fixed on sight (A6/A7); process note (e) E5 |

## e) WHAT WE SHOULD IMPROVE (process, from this session's misses)

1. **Probe the live baseline BEFORE editing** — a 5-second `format=json` probe at session start would have anchored "403 today" in evidence instead of quoting the 2026-11-24 report for the current state. "Never assert a service capability from a doc claim alone" applies to the STARTING state, not just the ending one.
2. **Re-run the eval after EVERY formatter rewrite** — a formatter changing bytes after the proof invalidates the proof's exact surface; the re-eval belongs in the same breath as `nix fmt`, not in the close-out.
3. **Audit every daemon commit's `--stat` as it lands during the session**, not only the last one — mixed batches with a floating `flake.lock` are deploy-race material and need flagging the minute they land.
4. **Fixture-test new gate legs before landing them** — the negative-test-harness pattern exists precisely so a gate's first live failure isn't its first run.
5. **Check CHANGELOG head at task start** for whether the change class carries a doc duty (entry) — same pre-read discipline as the runbook/integration-registry routing.
6. **Cross-reference TODO rows by title, not line number** — my library row cites "TODO_LIST:622", which rots on the next queue edit.
7. **Read the runbook AND the consumer docs (FEATURES/README) before a config flip** — the POST-only contradiction sat in two surfaces I only met by grepping for stale claims at the end.

## f) WHAT TO GET DONE NEXT (prioritized; session-scoped, no fleet research)

**Deploy path — the headline:**
1. Verify the dnsblockd build-break is actually cleared at lock `38e68025` (FOD probe / build of the dnsblockd drv) — gates EVERYTHING below.
2. Deploy the accumulated wave (my JSON flip + geometrikks restart policy + scrub alerting + runner-cache trim + tracking FULL + btrbk catch-up + crm budget + several 11-29 fixes — the tree is carrying ~10 deploy-pending waves per the CHANGELOG head).
3. Post-deploy: anchor discipline (profile + boot-entry, exit-4 class), then the battery with the JSON leg expected green.
4. Refresh `~/.local/state/systemnix/smoke-fail-baseline.txt` from a quiet post-deploy run so the new JSON leg's pre-deploy FAILs don't mask real regressions (the 2026-10-15 baseline-contamination class).
5. Live probe to close B1: `format=json` on loopback answers 200 with a `results` key (and record the verdict in the runbook's close-out line).

**Verification hardening (closes B3/C3):**
6. VM-test leg in `tests/test-searxng.nix`: `format=json` → 200 + parseable JSON in the VM (pins the contract against future html-only reverts).
7. Fixture/selftest for the smoke leg (mock 200-with-`"results"`, 403-HTML, empty-body; mutation: drop the format param → leg must fail).
8. Document the `"results":[]`-passes choice in the leg's comment (format gate ≠ engine-health gate) and reconcile with open row "SearXNG smoke leg must diagnose the lie condition".
9. Sweep the `producer | grep -q` survey row for any NEW legs of that class I added (mine is file-then-grep, clean — but the survey's remaining 106 pipes are still open).

**Consumers (C2) — after the owner picks (g1):**
10. Wire hermes web-search to `/search?format=json` (hermes module + runbook).
11. Or/and an MCP wrapper path for agent sessions.
12. Add the runbook curl example (C5) regardless.

**SearXNG pre-existing debt I touched adjacent to (all open rows, in my path this session):**
13. tq ask `9194b4fa` disposition (C4).
14. "SearXNG engines zero-results under gateway capture — allowlist engine domains or wait for rpi3" (the JSON API inherits it: a zero-result answer is engine-side, not format-side).
15. rpi3 (.151) down row — the resolver failover that starves SearXNG engines.
16. ClearURLs boot-time fetch non-fatal row (exit-1 ×5 start-limit class).
17. Engine-init verify after storm boots (settle window for the smoke).
18. baidu-images engine post-allow check (c3 in the 2026-11-26 report).
19. Late-applications co-import for `test-searxng.nix` (the VM test's target is ABSENT in the VM — same trap that left hermes red 4 weeks; this ALSO blocks item 6 until fixed: do it first).
20. The "Full self-capture: flip evo-x2 resolver to dnsblockd-first" decision row (trades SearXNG engines).

**Session-observed hygiene:**
21. Decide amend-forward vs leave for the three heuristic commits (D5; owner call — see g3).
22. The runbook's doubled section headers (`## SearXNG (Privacy Metasearch)` + `## SearXNG`, migrate-verbatim artifact) — merge into one.
23. Convert line-number TODO cross-refs to title refs (my row + the general rot class).
24. The 100 unharvested-§f reports (gate WARN, E4) — a harvest wave; includes the parallel session's two 11-29/11-30 reports.
25. Post-deploy smoke coverage idea noticed at FastFlowLM (874-880): its "sole functional gate" comment pattern is what my JSON leg now mimics — consider the same for other format-gated services (none today).

**Deliberately NOT harvested into TODO_LIST/docs/todo at authoring time** (per the status-report self-harvest rule, recorded here instead): items 1–12 and 19–22 above — the owner's instruction for this session was "report, then WAIT", the intake ratchet wants close ≥ mint (this session closed 1 decision row and minted 1 library row, already balanced), and which consumers to wire is an owner pick (g1). On instruction, items land as rows before any work starts.

## g) QUESTIONS (I cannot answer these myself)

1. **Consumers — wire now, and which first?** The ruling named "hermes web-search / MCP wrappers" as candidates. Do you want hermes wired to `/search?format=json` in the next wave, an agent-side MCP wrapper, both, or neither for now (surface enabled but idle)?
2. **Deploy this wave now, or hold?** The tree carries ~10 deploy-pending waves plus my flip; the lock moved past the dnsblockd build-break rev (`1bdb26e9` → `38e68025`) but that is unverified. Do I run the gated deploy loop for the whole wave (it deploys much more than SearXNG), or hold until you call the next natural wave?
3. **The three heuristic commits + the mixed batches** — leave them as the daemon wrote them (attribution suffers; the foreign `flake.lock` float in `aba7709a4` and wifi-failover files in `d656b26a6` stay co-passengers), or do you want a `git reset --soft` + pathspec recommit split so my wave is cleanly attributed? (I don't commit without your word.)

## Appendix: commit/tree state at report time (07:27)

- HEAD `53f4d5b7d`; my 8 files landed in three daemon batches: `f81a2848d` (FEATURES.md, gotchas-archive.md, post-deploy-check.sh — clean), `aba7709a4` (TODO_LIST.md, docs/todo/services.md + FOREIGN `flake.lock` float), `d656b26a6` (searxng.nix, README.md, docs/todo/services.md-adjacent + FOREIGN CHANGELOG/wifi-failover files).
- Dirty at write time: `CHANGELOG.md` (my A10 entry, uncommitted) + this report (untracked).
- Parallel session live in-tree (wifi-failover + buildcache; its own status report untracked at 07:24). Its work was neither touched nor verified by this session.
