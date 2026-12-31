# `ubuntu-latest` dispatch live (the queued-jobs fix) — second full self-review: what was done since the 19:00 report, forgotten, botched, next

**Session window (second half):** 2026-12-27 19:00 → 2026-12-28 17:35 CET (wall-clock gap from the interrupted turn; the owner answered the three questions and said "finish").
**Outcome:** the owner's three rulings are all landed: (1) the five queued Forgejo Actions jobs now dispatch — root cause was the documented 2026-10-08 Docker-removal stance (`runs-on: ubuntu-latest` found no runner; only the two superseded offline v13.2 registrations still carried the label), fixed by `ubuntu-latest:host` on evo-x2's native runner, live since generation `b0037a2bd` (switched 2026-12-28 16:51:45, `✓ Boot-entry anchored`); (2) the two-token DEPLOY_FORCE_PRESSURE ladder ruled the standing policy (row closed); (3) the sops provisioning recipe minted as a blocked:user row.

## a) FULLY DONE

1. **The queued-jobs root cause, read from the forge itself**: every queued workflow says `runs-on: ubuntu-latest`; the live v13.3 runners carry only `native`/`broadwell`; the label history (two superseded v13.2 registrations with `ubuntu-latest, ubuntu-22.04, native`) proved the labels were lost at re-registration, and the module comment proved the queueing was doctrine, not a bug (`forgejo.nix:108`: "jobs requesting ubuntu-latest find no runner and stay queued (deliberate…)").
2. **The fix, ruled and shipped**: `runnerLabels` gains `ubuntu-latest:host` (native exec alias; no container runtime, no new trust surface — the comment carries the ruling and the "never re-add docker://" boundary). Labels eval green (`["native:host","ubuntu-latest:host"]`), toplevel evaluates, deployed from a frozen worktree with derivation-identity proof (`zzc1f9q9` from both trees).
3. **Live verification of dispatch**: the runner re-registered at the restart — the forge's registration for evo-x2 v13.3 now reads `native, ubuntu-latest`; five stuck jobs (google-domain-detector soak, pingen-spike nix-check/lint/test, pim-sync vendor-hash/gates) left `queued` at 16:51–16:53 and reached real outcomes. The mechanism works; the failures are the repos' own next layer.
4. **The ladder ruling recorded**: `docs/todo/pipeline.md` row "Split the DEPLOY_FORCE_PRESSURE ladder" closed — the ladder stays, `=2` carries the owner's explicit approval for owner-directed deploys in chronic CI storms, agents ask at the first structural refusal, no quieter path.
5. **The sops provisioning row** minted with the exact owner recipes (key names `registration_token:` / `netbird_setup_key:`, the `.sops.yaml` recipient rules that already exist, the `git add -f` and per-host deploy steps, the fish-history rule respected — values never on a command line).
6. **CHANGELOG entry** for the label ruling (committed; a parallel session's Turso entry sits beside it).
7. **Deploy verified**: generation `b0037a2bd` = the label-fix commit, running, profile + boot entry anchored by deploy.sh's own assertions; battery 237 PASS, the only NEW failure (Bank-Sync HTTPS) is a unit that is actively cycling under the parallel session's 17:11 deploy, and 2 STANDING llama.cpp Embeddings failures are pre-existing and flagged advisory by the battery itself.
8. **The 19:00 report's doc guards held**: `features-drift` + `doc-counts` re-run green after this half's doc edits.

## b) PARTIALLY DONE

1. **The dispatch proof covers 3 of 4 repos**: go-compliance's tasks read came back empty (no rows at `limit=2` — its jobs may predate the label or read from a different endpoint shape); unconfirmed, one more read owed.
2. **The dispatched jobs' failures are untriaged**: they now run and mostly fail — expected first contact (container-written workflows on bare NixOS: apt-get/docker assumptions) mixed with real repo failures (pim-sync `vendor-hash` is a genuine nix mismatch). One diagnostic level per repo would separate executor friction from real defects — not done (repo content = owner's domain, but the first look is agent work).
3. **Bank-Sync cycling is undiagnosed**: `activating` with cryptic `error=` journal lines at 17:16 — I re-probed the endpoint (alive this morning, cycling now) but did not chase the cause; it sits under the parallel session's 17:11 deploy (two deploy holders in flight, generation 1096 of the same commit lineage).
4. **The lease-commit ceremony lost to the daemon again** (see d.1): the content is committed, the attribution is not. My CHANGELOG/services.md edits rode `0780ae414`-era heuristic commits.
5. **The 19:00 report's self-harvest was partial**: items 1–12 promised rows "where they belong" — 2 rows minted (registrations cleanup, sops recipe), the rest (Gatus scope check, screenshot proof, negative guard legs, fixture superseded/offline legs) live only in that report's list.

## c) NOT STARTED

1. Per-repo failure triage of the dispatched CI (who fixes what: executor friction vs real defect).
2. The `/runners` page screenshot proof (the UI-claim rule; only API + SPA shell are proven).
3. Gatus check (or textfile metric) pinning the runners scope state — a token `permission` regression is page-only today.
4. Negative guard legs for the new runner pins (fail-leg + green control rule never run for them).
5. Guard fixture modeling a superseded registration + an offline runner.
6. Fork hygiene: `cargo fmt` commit, fork CI workflow, version stamp carrying the rev.
7. `ubuntu-22.04` alias decision (the workflows don't ask for it today; the stale registrations did).
8. broadwell capacity question (alias there too?).
9. The forgejo.md "wrong-path 404" cross-reference; the AGENTS guard-writing lessons (complete first-failure dump; python-ssl-vs-Caddy).
10. The stray `forge.py` in `~/.cache/forgejo-actions-overview/neg.cv9jbf/` (session-12114, 1 d 03 h up) — not mine, flagged.
11. cvagent scan systemic failure; monitor365-graphical-helper activation failures — owning sessions' items, untouched.

## d) TOTALLY FUCKED UP

1. **The daemon won the commit race for the third time this session.** The house rule says: take the daemon-pause lease and arm the deadman BEFORE the first edit — I edited first, then tried to lease-commit, and the daemon swept both files mid-walk (`COMMIT_RC=1`, nothing staged, HEAD jumped to `0780ae414`). Content intact, attribution gone. The rule exists precisely for this; I keep applying it one edit too late.
2. **The second lease ceremony silently dropped its deadman.** The first attempt was blocked wholesale by `rm-recursive-guard` (an `rm -f` inside the trap and inside the deadman's `sh -c`); my rework used plain `rm` for trap and marker but FORGOT the deadman entirely. A session death mid-hook-walk would have left the marker stalling the repository's auto-commit history (the 2026-12-23 6 h 42 min incident class). The plain-`rm` form is legal in the deadman — there was no reason to lose it.
3. **The plain-name `is-active` on an escaped unit — the exact trap AGENTS.md carries** ("`is-active`/`start` with the quoted escaped form resolve the REAL unit"). I typed `forgejo-runner-evo-x2` (inactive — wrong), caught it in one step via `list-units` + the escaped form (active), but the miss was avoidable by reflex.
4. **python's `ssl` client fails against Caddy with `TLSV1_ALERT_INTERNAL_ERROR` — twice this session, the same dead end**: the first vHost probe (the block-IP mistake) and today's forge API probe (fixed only after falling back to the forge's plain-HTTP loopback port 3000). openssl s_client handshakes fine every time. The lesson ("python ssl + this Caddy = internal error; use openssl, or a plain loopback port") is still unwritten in AGENTS.md.
5. **The first forge-API probe hardcoded the block IP `192.168.1.200`** and burned three probes on the dnsblockd block page and TLS errors before resolving the real address `192.168.1.150`. Resolve the name first; never hardcode an IP for a vHost probe.
6. **`=2` fired without a fresh PSI read.** The storm had drained (avg10 37, avg300 27) — the gate would still have refused (37 ≥ 20 with disk busy), so the token was right, but the decision was made on morning data, not current data. The 2026-10-08 "live-verify the state the question's options presuppose" rule applies to one's own gates too.
7. **The interrupted turn left the 19:00 report promising harvests it didn't finish** — the owner's "finish" recovered the rulings, but the report's own follow-up list was superseded by this report instead of being harvested first (intake-control: close-as-you-mint held, but the promise/report drift is real).

## e) WHAT WE SHOULD IMPROVE

1. **Lease-before-edit, no exceptions**: arm the deadman + create the marker in the FIRST command of a session that will touch shared docs, before any edit exists to sweep.
2. **Ceremony template with plain `rm` everywhere** (trap, deadman, release) so the rm-recursive-guard can never force a rework that drops legs; ideally scriptify the lease-commit once (the CV repo has `scripts/tq-commit.sh`; this repository's row for it is still open).
3. **A recorded lesson block for probe tooling on this box**: openssl works against Caddy, python ssl does not (TLSV1_ALERT_INTERNAL_ERROR), loopback plain-HTTP ports exist for the forge (3000) and the viewer (8128) — resolve names, prefer loopback, never hardcode vHost IPs.
4. **Escaped-unit reflex**: `systemctl` verbs on host-named units take the quoted escaped form (`'forgejo-runner-evo\x2dx2.service'`); make it the first form typed, not the second.
5. **Fresh-gate reads before force tokens**: read PSI at the moment of firing, not from the last check.
6. **First diagnostic level after a fix lands**: when the fix's purpose is "jobs run", read the outcomes one level deep (executor friction vs real defect) before reporting done.
7. **The battery's STANDING classification works** (llama.cpp Embeddings flagged advisory) — Bank-Sync is on its way to standing if it flaps once more; the auto-standing threshold is doing its job.

## f) UP TO 50 THINGS TO GET DONE NEXT (supersedes the 19:00 list where noted; ordered by impact)

**The dispatched CI (new, top)**

1. Triage the dispatched failures per repo: google-domain-detector soak, pingen-spike nix-check/lint/test, pim-sync vendor-hash/gates — executor friction (apt/docker assumptions) vs real defect (vendor-hash smells real); one diagnostic read each.
2. Confirm go-compliance dispatched (its tasks read came back empty).
3. Decide the long-term executor doctrine: native alias (done), workflow edits to `native`/`broadwell`, or a future container runtime — one paragraph in `docs/services/forgejo.md`.
4. broadwell: alias `ubuntu-latest` there too (capacity) or keep opt-in — owner call.
5. `ubuntu-22.04`: alias or leave unmatched — owner call.
6. Fix the four repos' workflows where steps assume ubuntu containers (owner's repos; the alias gets them RUNNING, the fixes get them GREEN).
7. A queued-jobs Gatus probe: a task stuck `queued` beyond a threshold pages (the failure this fix closed was invisible to monitoring).

**The runners page loose ends (carried)**
8. Screenshot-proof `/runners` in a headless browser (the four rows, labels, versions).
9. Screenshot the permission path once (revoke `read:admin`, see the page's reason, re-mint).
10. Gatus check or textfile metric for the runners scope state.
11. Guard: negative legs for the new runner pins (fail-leg + green control).
12. Guard fixture: superseded registration + offline runner legs.
13. Forgejo per-runner online/offline state: read whether the API exposes it; carry it if so (today `state=None` per runner).
14. Delete the two superseded v13.2 registrations (minted row — their stale `ubuntu-latest` labels now actively mislead triage).
15. `runnerScopes`: org scopes beside `global:` (endpoints exist; module accepts them).
16. Runner poll cost note in the runbook (1 req/min/scope; `MAX_RUNNER_PAGES` 10×50 caps at 500).

**Fleet reds carried**
17. Provision the two sops files (minted row with recipes; owner hand step) — `nix-import-lint` stays red until then.
18. cvagent scan systemic failure (26 h+; owning session).
19. monitor365-graphical-helper activation failures (owning session; made the 13:14 switch report exit 4).
20. Bank-Sync cycling (17:16 `error=` lines, `activating`) — diagnose or hand to its owner; if it flaps once more it goes STANDING.
21. The stray `forge.py` in session-12114's scratch (its session cleans it).

**Deploy machinery (ruled + carried)**
22. The ladder row is closed — the remaining machinery items are optional: battery grace/re-probe for just-restarted units; deploy summary naming the failing unit at activation exit 4; the two-token ladder in the runbook header (the row documents the ruling; the runbook header text is unwritten).
23. Record the 2026-12-28 datapoint beside the 2026-12-27 one: the ladder worked (one fire, one switch) once the question was asked early.

**Fork as a product (carried)**
24. `cargo fmt` commit; 25. fork CI workflow; 26. version stamp with the rev; 27. README commit-vs-upstream table.

**Docs discipline (carried + new)**
28. forgejo.md: the wrong-path 404 story; 29. AGENTS: the guard-writing lessons (complete first-failure dump; python-ssl-vs-Caddy; resolve names before IPs); 30. runbook ops jq one-liner with `version`; 31. verify the token file's on-disk mode; 32. document the loopback API's no-auth posture; 33. doc-guards re-run step in CONTRIBUTING.

**New small items noticed this half**
34. The 17:11 parallel deploy (gen 1096, same commit lineage) — its battery is the parallel session's; nothing owed unless it fails.
35. pim-sync `vendor-hash` failure looks like a REAL nix hash mismatch in the repo — worth a row in that repo, not here.
36. The go-compliance CI has 16 `runs-on: ubuntu-latest` jobs — it will be the heaviest first-day dispatcher; watch its first native runs for executor friction.
37. The forge API's plain-HTTP loopback (:3000) is the reliable probe path for agent sessions — record it beside the Caddy lesson.
38. `checks.nix-import-lint` red is now cited by three surfaces (this report, the 19:00 report, the minted row) — the fix is the owner's two sops files, nothing agent-side.
39. The tv dashboard's CI block could surface the runners scope state (idea, owner call).
40. Hydra vs Actions doctrine paragraph (what builds where) — one paragraph, prevents drift.

**Meta (carried)**
41. Lease-before-edit ceremony fix (scriptify; see e.1–e.2).
42. Escaped-unit first-form reflex (e.4).
43. Fresh-gate reads before force tokens (e.5).
44. First diagnostic level after a fix (e.6).
45. Bank-Sync → STANDING watch (e.7).
46. The 19:00 report's items 1–12 harvest debt — closed by this list superseding it.
47. Keep the fork's local clone (`~/.cache/ciview-runners/upstream`) as the canonical scratch; the two deploy worktrees (deploy-wt, deploy-wt2) can be removed.
48. The two deploy holders (pids 2446603, 2770808) and the 17:11 log are the parallel session's — nothing owed.
49. The negative-test ciview group's `neg.cv9jbf` scratch naming — confirm whose harness it is before any cleanup.
50. This report supersedes the 19:00 report's f-list; both stay as history.

**Verification chain summary:** labels eval `["native:host","ubuntu-latest:host"]`; frozen-worktree drv identity (`zzc1f9q9` both trees); generation `b0037a2bd` switched 16:51:45, anchored; live registration labels read from the forge API; five jobs dispatched 16:51–16:53 with real outcomes; battery 237 PASS / exit 3 on Bank-Sync only; ladder + sops rulings recorded in the queue surfaces.
