# Status: project-owned SigNoz dashboards classified, three issues filed; ai-meter audited green and its retired-premise docs corrected

**Session:** 2026-12-07 ~10:05 → 11:21 CET (Monday)
**HEAD at finish:** SystemNix `2e52b3496`; ai-meter `494f302`
**Repos touched:** `LarsArtmann/SystemNix` (issue + one todo row), `LarsArtmann/browser-history` (issue + draft), `LarsArtmann/dnsblockd` (issue + draft), `LarsArtmann/ai-meter` (verification + 8 doc/code-comment fixes, committed there)
**Filed this session:** [browser-history#30](https://github.com/LarsArtmann/browser-history/issues/30), [dnsblockd#59](https://github.com/LarsArtmann/dnsblockd/issues/59), [SystemNix#151](https://github.com/LarsArtmann/SystemNix/issues/151)

## The three asks, in order

1. "All these dashboards (that are for MY, LarsArtmann, projects) SHOULD BE move to there projects! File GitHub Issues!"
2. "none?" — after seeing ai-meter had no issue.
3. "just make sure ai-meter is fixed and perfect!"

The first was a classification + filing task, the second exposed that I had explained instead of acting on ai-meter, the third turned ai-meter into the real work.

---

## What I forgot / what I could have done better / what I could still improve

**Forgotten**

- I never **probed the live state**: no `http://127.0.0.1:8108/metrics` read for `ai_meter_window_*`, no SigNoz API read of the 11 live dashboards. The "three panels behind" line in #151 is inferred from the tree + provisioner logic, not measured.
- I did not **link #151 into ai-meter's own cutover row** (`TODO_LIST.md`, "Switch SystemNix to this module"); ai-meter now has the issue number nowhere.
- I did not update **SystemNix `docs/services/ai-meter.md`** (line 96 still calls `modules/nixos/services/dashboards/ai-meter.json` "the template"), though the authoritative template now lives upstream.
- I did not check whether **`signoz-query-lint` would still gate** the ai-meter document after the cutover (it lints the local template dir, not the rendered store file).
- I did not run the **full `buildflow` gate** — two steps + `nix flake check`, not the 72-step plan.
- I did not add the new doc as a CHANGELOG entry in ai-meter when I documented `lib.signoz.dashboardTemplate` (only the premise-rot sweep got one).

**Could have done better**

- Asked one question before filing about what counts as a "project" dashboard. The 3-vs-8 split was my call, and the user's "none?" shows it did not match expectation.
- Acted on ai-meter in the first place, or explicitly said "no issue needed because X, the remaining work is #151" as a _choice_, not a footnote.
- Verified live before writing "behind" into a filed issue.
- Inserted the SystemNix todo row with `sed` at a line number while a second session was editing the same file (it held, verified after; line-anchored insert would be robust).
- Given the ai-meter doc sweep one meaningful commit; the daemon swept it into four heuristic commits, which is this repo's norm but not a message a future reader can search.

**Still improvable**

- Everything in §c below is improving-able work; the two that matter most are the ai-meter cutover and the lint's permanent home.

---

## a) FULLY DONE

**Classification of all 11 dashboards** in `modules/nixos/services/dashboards/`, by metric prefix and panel query (evidence, not names):

| Dashboard                 | Panels | Producer                                                                                     | Verdict                                  |
| ------------------------- | ------ | -------------------------------------------------------------------------------------------- | ---------------------------------------- |
| `ai-meter.json`           | 55     | `ai_meter_*` — `LarsArtmann/ai-meter`                                                        | project-owned; upstream already ships 58 |
| `browser-history.json`    | 7      | `browser_history_users` (`api/metrics.go:27`), `http_request_duration_seconds`               | project-owned                            |
| `dns.json`                | 10     | `dnsblockd_dns_*` (`internal/server/telemetry.go:124,188,193,268,760,826,832,840,1071,1079`) | project-owned                            |
| `caddy.json`              | 8      | upstream Caddy (`caddy_http_*`)                                                              | third-party, stays                       |
| `gcp.json`                | 4      | googlecloudmonitoring receiver                                                               | infra, stays                             |
| `gpu.json`                | 5      | node_exporter amdgpu/hwmon                                                                   | host, stays                              |
| `overview.json`           | 17     | node_exporter + otelcol + textfile collectors                                                | host, stays                              |
| `pool-storage.json`       | 18     | `pool_*` from `pool-smart-metrics.nix` + btrfs/buildcache                                    | host, stays                              |
| `rpi3-dns.json`           | 8      | `rpi3_node_*` (the Pi)                                                                       | host, stays                              |
| `telemetry-coverage.json` | 8      | `signoz_*` self-metrics                                                                      | infra, stays                             |
| `traces.json`             | 6      | `traces_service_graph_*` (spanmetrics)                                                       | infra, stays                             |

**Issues filed and verified** (`gh issue view` each, all OPEN):

- browser-history#30 — ship the dashboard with the project, with the 7-panel inventory, the family `file:line`s, the ai-meter/go-appkit precedent, a 4-item checklist (template, `lib.signoz.dashboardTemplate`, family-drift check, how-to-read page), out-of-scope note (provisioning/UUID/gatus stay in SystemNix).
- dnsblockd#59 — same shape, 10-panel inventory, all 10 families cited by line.
- SystemNix#151 — the host-side cutover: the 3-vs-8 split, the live ai-meter drift (58 vs 55, the "Window (24h)" section), the duplicated `BreakdownCost` formula (198-line `_ai-meter-dashboard.nix` vs the project's renderer), and the 3-step checklist.
- Terse cross-link comments on #30 and #59 pointing at #151 ("Host side tracked in LarsArtmann/SystemNix#151.").

**Drafts** in each repo's `docs/drafts/`, each passing `check-draft --kind body-issue --ai-drafted` with 0 FAIL / 0 WARN; filed with `--body-file <real file>`, never a pipe.

**SystemNix tracking row**: `docs/todo/monitoring.md:459` — a `[watch]` row naming the three dashboards, the drift, the three issue numbers and the 8 that stay; `bash scripts/check-todo-system.sh` → `OK: TODO queue/library structure clean` (rc 0).

**ai-meter verified green, end to end** (this is the part "fixed and perfect" asked for):

- `nix flake check` → **all checks passed**, all nine realised and valid: `go-test` (vet + race), `gofmt`, `formatting`, `stack-drift`, `spend-promql`, `alert-promql`, `dashboard-families`, `module`, `vm` (`vm-test-run-ai-meter.drv` actually built on the final run).
- `buildflow -s golangci-lint` → 2 steps, 0 failed; `buildflow -s todo-check` → 1/1, 170 markdown files scanned.
- `dprint check` repo-wide → clean; `scripts/arrow-check.py` → 396 arrows, 0 unresolved, 0 too short; `scripts/stack-drift-check.sh` → every first-party require has a `STACK.md` row.
- **Dashboard document itself**: the 58-panel template evaluates `[]` against SystemNix's full SigNoz API lint (`lib/signoz-dashboard-lint.nix`, 486 lines — layout, orphan panels, unit ids, server-default keys, tile-title width, gap threshold); rendering with a real price table and with `costs = {}` both lint `[]`, leave no `@@` placeholder, and stay valid JSON; the renderer throws on a wrong placeholder count.
- **The three panels the host lacks are correct**: `ai_meter_window_requests{window="24h"}` / `ai_meter_window_tokens{window="24h"}` match `windowLabel = "24h"` (`internal/meter/window.go:20`) and the golden exposition in `window_test.go`; the Little's-law panel's `ai_meter_upstream_seconds_sum` family exists and is guarded by `dashboard-families`.

**ai-meter fixes committed** (daemon-swept in this repo's normal style; commits `4376a65`, `60bc46d`, `af119c9`, `8a9710d`):

- Retired-premise lies corrected in six live surfaces: `.gitignore:20`, `CONTRIBUTING.md:15`, `SECURITY.md:39`, `internal/meter/exporter.go:33` (the false `vendorHash = null` parenthetical), `AGENTS.md:19` ("the five gates" → "the gate set"), `TODO_LIST.md:475` (the false "an adoption replaces `vendorHash = null` with a hash" premise).
- `CHANGELOG.md`: removed a truncated orphan bullet (`- The SigNoz dashboard`) left by an earlier section split; added a `### Fixed` entry for the premise sweep.
- Documented the previously undocumented `lib.signoz.dashboardTemplate` (README + `FEATURES.md` row).
- Trashed two stray zero-byte `*.md.tmp` files in the repo root.

---

## b) PARTIALLY DONE

- **The migration itself is filed, not executed.** SystemNix still provisions the 55-panel local copy; the drift it is named for is still live until #151 lands.
- **ai-meter's own docs** describe the host ("SystemNix still carries its own copy until it switches…", `AGENTS.md:209-217`) but now name no issue number and no date for the switch.
- **"Three panels behind" is an inference** (tree 55 vs upstream 58, provisioner PUTs the rendered tree file, prior reports say live == files). Not probed against the live API this session.
- **The lint's reach is unchanged**: it lints SystemNix's local dir. After the cutover it will not see the moved file unless point 3 of §f is done.
- **`dashboardTemplate` documentation is one sentence** in README plus a parenthetical in FEATURES; it does not say which consumers it is for or that its queries are placeholders until rendered (it does say the placeholder fact — but only in that one sentence).
- **The ai-meter changes ride heuristic commits** ("chore: auto-commit N changed file(s)"), searchable only by path.
- **The full buildflow plan was not run**; only `golangci-lint` and `todo-check`.

---

## c) NOT STARTED

- SystemNix cutover to `inputs.ai-meter.lib.signoz.dashboard { costs = cfg.costs; }` and the deletion of `_ai-meter-dashboard.nix` + the local `ai-meter.json` (#151, blocked by a session editing `ai-meter.nix` and by the GitHub-rev lock).
- `inputs.ai-meter.lib.alerts` adoption in `_signoz-alerts.nix` (the four duplicated specs).
- Retirement of the 13 moved `aimeter` negative-test legs; the `tests/test-ai-meter.nix` slimming; the `flake.nix` input-comment rewrite; the `docs/todo/ai-stack.md` "moved" marks; `pkgs/ai-meter` leftovers.
- Any consumption for browser-history (#30) and dnsblockd (#59) — upstream work has not begun.
- Live verification: `:8108/metrics` for the window families; `/api/v5/query_range` for the three new panels; panel counts of the live dashboards.
- The lint-home decision (486 lines used by two repos) — an explicit owner row in ai-meter.
- Dashboard slug rename (`systemnix-ai-meter` → neutral) + id re-pin.
- `nix flake check` on `aarch64-linux` (owner row in ai-meter).
- Readiness (`READY=1`) stat panel and the `ai_meter_health_degrading` alert rule (feature rows).
- A premise-rot guard (grep gate) that would have caught the six lies without a session.

---

## d) TOTALLY FUCKED UP

Nothing was broken, no data lost, no tree left dirty (both repos clean at finish; ai-meter's concurrent-session commits are theirs, not mine). The honest near-misses:

1. **The ai-meter "none?" moment.** My first answer treated ai-meter correctly but buried it as a footnote, and the user read it as a missed deliverable. One sentence could have avoided the extra round trip.
2. **An unprobed claim in a filed issue** (#151, "three panels behind"). Well-supported by the tree and the provisioner's slug-PUT, but I did not measure it.
3. **A line-number `sed` insert** into `docs/todo/monitoring.md` while another session edited the file. The row landed correctly (line count 474→475, content verified), but the method is racy.
4. **The `owner=systemnix` tag** on a project-owned template is a signpost I almost "fixed" before checking; it is the provisioner's orphan-pass marker (`_signoz-scripts.nix:509`). Correctly left alone, worth writing down.

---

## e) WHAT WE SHOULD IMPROVE

**Method**

- Probe before asserting in a filing. "Behind" is a measurement, not a deduction.
- Confirm the ownership boundary with the owner before a fan-out of issues; the boundary is a policy statement, not a code fact.
- Never insert into a concurrently-edited file by line number; anchor on text or wait for quiescence.
- Run the repo's own full gate, not the pieces that are convenient.

**Architecture**

- A dashboard and its gate must move together. `lib/signoz-dashboard-lint.nix` is generic, used by two repos, and currently lives in one — decide its home before the cutover, or the moved file is ungated.
- The provisioner identifies dashboards by slug + `owner=systemnix`; ownership is currently ambiguous once the template lives upstream. Write down which side owns the tag and the slug.

**Hygiene**

- The retired stdlib premise survived in six live surfaces for four days after the owner retired it. A cheap "retired premise" grep gate in the quality plan would have caught it in one run.
- `.github/dependabot.yml` on a GitHub push-mirror opens PRs nobody reads; it should be removed or its purpose written down (not changed this session).

---

## f) 50 things to get done next

**The migration (SystemNix)**

1. Cut `services.ai-meter.dashboard` over to `inputs.ai-meter.lib.signoz.dashboard { costs = cfg.costs; }` and delete `_ai-meter-dashboard.nix` + `dashboards/ai-meter.json` (#151).
2. Drop the local-template fallback in `_signoz-alerts.nix:13-22` after the cutover.
3. Point `signoz-query-lint` at the RENDERED dashboard files (store paths) so the moved document stays gated.
4. Replace the four duplicated ai-meter alert specs with `inputs.ai-meter.lib.alerts`.
5. Retire the 13 moved `aimeter` negative-test legs; keep the six embeddings legs.
6. Slim `tests/test-ai-meter.nix` to a host-assembly leg.
7. Rewrite the `flake.nix` ai-meter input comment (still says "consumed for its `packages`").
8. Mark the ported rows in `docs/todo/ai-stack.md` as moved.
9. Drop any `pkgs/ai-meter` leftovers.
10. Update `docs/services/ai-meter.md:96` — name ai-meter as the template's home and #151 as the cutover.
11. Add the project-vs-host dashboard doctrine and the three issue numbers to `docs/agents/monitoring.md`.
12. Link #151 (with #30/#59) into ai-meter's "Switch SystemNix to this module" TODO row.
13. Consume browser-history's flake output when #30 lands; delete `browser-history.json`.
14. Same for dnsblockd when #59 lands; delete `dns.json`.
15. Add a guard that a project-owned dashboard file in the SystemNix dir names its upstream issue.
16. Decide and move the 486-line dashboard lint to its permanent home; consume it from both repos.
17. Probe the live SigNoz API for the 11 dashboards' panel counts; confirm or correct #151's "three panels behind".
18. Hand-PUT the 58-panel v6 to the pinned id (or wait for the deploy), read it back, compare `spec`.
19. Slug-rename decision (`systemnix-ai-meter` → neutral) + re-pin the id + viewer/gatus follow-through.
20. Fix the deaf post-deploy dashboards verdict (`compgen` missing from nixpkgs bash).
21. Add the readiness stat panel (needs a readiness metric first; the unit has no `Type=notify` today).
22. Add `ai_meter_health_degrading` as a metric + alert rule.
23. Re-derive `lib/signoz-unit-ids.txt` and re-measure the 1280/1500 px tile-title limits after the next SigNoz upgrade.
24. Record that `owner=systemnix` is the provisioner's orphan-pass marker, so nobody "fixes" it.
25. Add gatus coverage for any new dashboard id; keep the ai-meter dashboard check's `pat()` in step with the slug decision.

**ai-meter repo**

26. Run `nix flake check` on an `aarch64-linux` box and say in the README which systems are covered.
27. Remove or justify `.github/dependabot.yml` (weekly PRs on a mirror nobody reads; no Forgejo equivalent).
28. Port the SigNoz API/layout lint into ai-meter once the lint-home question is answered.
29. Add a rendered-document lint leg using a fixture price table (same check).
30. Validate the three new panels against the live engine (`POST /api/v5/query_range`) before the host PUTs them.
31. Confirm `ai_meter_window_{requests,tokens}{window="24h"}` on the live `:8108/metrics` (the test pins the exposition; the daemon was never read).
32. Add the `-expect-clients`/`-expect-models` daily host check (the `[ready]` row).
33. Add `scripts/arrow-check.py` to the buildflow step list (it is manual today).
34. Add a "retired premise" grep gate over live docs (would have caught all six this session).
35. Make `nix/checks/dashboard.nix` discover metric files instead of listing `familyFiles` by hand.
36. Decide the policy for dated review reports that still say "stdlib only" (`docs/review/libs/httputil.md:192`).
37. Give the premise-sweep work a searchable commit message if a future reader needs one (amend-forward is allowed here).

**Verification**

38. Run the FULL `buildflow` plan once and record the step count/exit.
39. Run `scripts/session-start-probe.sh` in SystemNix to record the CI/backlog state I started from (the start note already said 3 of the last 5 runs are not green).
40. Self-harvest this report's §f into `TODO_LIST.md` + the domain libraries at authoring time.
41. Verify the SystemNix todo gate again once the concurrent editors settle.
42. Confirm the browser-history/dnsblockd daemon commits carry the draft bodies (their `git status` was clean after the drafts).
43. Decide whether an ai-meter session report is owed in `ai-meter/docs/status/` for this work.
44. Confirm `formatting`/treefmt really excludes Markdown and document that dprint owns it (it does today).
45. Add a fleet census: which repos export a SigNoz dashboard, which services still ship theirs from SystemNix.

**Process**

46. Line-anchor todo insertions instead of `sed` line numbers.
47. Ask the ownership question BEFORE filing a fan-out of issues.
48. Keep issue bodies to measured facts; mark inferences as inferences.
49. Add a `signoz-dashboard-init` helper (template + renderer + check skeleton) so the next project starts complete.
50. Re-read #151/#30/#59 after the first cutover lands and close or re-scope them.

**Harvest:** the session's direct follow-ups are already tracked — SystemNix#151, browser-history#30, dnsblockd#59, and `docs/todo/monitoring.md:459`. The rest of §f is deliberately not harvested item-by-item into the queue: most are the cross-repo backlog those three issues own, or ai-meter's existing owner rows, and the queue is at its intake cap.

---

## g) Three questions I cannot answer myself

1. **Do the eight host dashboards stay in SystemNix?** I ruled `overview`, `gpu`, `caddy`, `gcp`, `pool-storage`, `rpi3-dns`, `telemetry-coverage` and `traces` as host/infra because no project repo emits their families. If you consider any of them a product surface (e.g. `caddy` for a config repo, `gcp` for the GCP IaC repos), say which — it changes the issue set.
2. **Where does the SigNoz dashboard lint live permanently?** It is 486 generic lines that both repos need, and ai-meter carries an owner row for exactly this. Options I can build: a shared repo output consumed by both, a copy in each project, or SystemNix lints the rendered documents forever. This decides whether the moved dashboard is gated.
3. **Live dashboard now or with the deploy?** The 58-panel ai-meter document can be hand-PUT to the pinned id today, or wait for the deploy that carries the #151 cutover. I cannot judge the deploy window, and another session is editing `ai-meter.nix`; the GitHub rev SystemNix locks also has to move first.

---

## Verification log (commands this session)

```
gh issue view 30/59/151 ................ OPEN, bodies verified
check-draft (3 bodies) ................. 0 FAIL, 0 WARN each
bash scripts/check-todo-system.sh ...... OK: structure clean (rc 0)
nix flake check (ai-meter) ............. all checks passed (9/9, vm built)
buildflow -s golangci-lint ............. 2 steps, 0 failed
buildflow -s todo-check ................ 1/1, 170 md files
dprint check (ai-meter, repo-wide) ..... clean
python3 scripts/arrow-check.py ......... 396 arrows, 0 unresolved
bash scripts/stack-drift-check.sh ...... OK
nix eval (SystemNix lint on ai-meter) .. template [] / priced [] / empty []
nix eval (renderer, real + empty costs) no "@@", JSON valid
```
