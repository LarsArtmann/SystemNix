# Status 2026-12-07 11:58: llama fix continuation, fleet lock-wave repair, deploy blocked by three upstream red tips (full status, self-review, next tasks)

> Continuation of `docs/status/2026-12-07_10-20_llama-chat-broken-in-crush-two-stacked-causes-embeddings-were-gpu-not-cpu-old-build-retired-status.md` (§h, §h.1 were appended there during this run). This file is the full a)–g) report the owner asked for at 11:57.

## §0. What this session set out to do

Finish the two owner questions from earlier the same day: _why do the embedding models look CPU / old llama-server_, and _why does llama-chat not work in Crush_ — i.e. land the already-diagnosed fixes, truth up the docs and TODO surfaces, and drive the deploy that makes the host stop exhibiting the symptom. The instruction was READ → UNDERSTAND → RESEARCH → REFLECT → break into steps → execute and verify one step at a time, then keep going until it all works.

The llama fixes themselves were authored in the earlier session; this run did the delivery, the hardening, the fleet-repair fallout, and the deploy attempt.

---

## §a. FULLY DONE (verified this run)

1. **Docs truth-up** (all committed):
   - `AGENTS.md` — router is "live since generation 1041" (was "in tree, NOT deployed"); added the llama-rag pin-retirement paragraph; llama-vlm flip described as in-tree/deploy-pending.
   - `docs/services/llama-rag.md` — new 2026-12-07 bullet (pin retired, HIP build `cmga42jb…-1.1.0`, `--gpu-layers all --load-mode none`, `accelerator` option, soak); the 2026-09-14 pin bullet marked `RETIRED 2026-12-07`.
   - `docs/services/llama-chat.md` — head now describes the primary-keyed cold test + 180 s-then-proceed; the stderr bullet says the fix is in tree/deploy pending; a new bullet names "llama-chat does not work in Crush" with the two stacked causes and the reproducible `socat …,stderr` A/B.
   - `docs/agents/nix-flakes.md:64` — `nixpkgs-llama-rag` removed from the scoped-nixpkgs allowlist sentence.
2. **TODO truth-up** (all committed): `docs/todo/ai-stack.md` row 145 → `[x]` DONE with evidence; row 180 updated (switch + input drop done, real-unit watch owed, corrected `llama-embeddings` typo); row 166 gained the second cause (gate keying/proceed). `TODO_LIST.md` NOW bullet updated; the dead `[watch]` queue row removed (queue rows must not persist as `[x]`).
3. **Latent trip-gate bug fixed + fixtures** (committed):
   - `pkgs/psi-wait-gate.nix` `trip_blocks` and `scripts/deploy.sh` `deploy_trip_recency_gate` both parsed `last-trip` with `tr -d '[:space:]'`, which glues a multi-line file (`1796620147\n1796620217`, seen live 2026-12-07) into one 20-digit future epoch → negative age → "a trip just happened" → permanent block of every gated wait AND every deploy. Both now take the **MAX numeric epoch**. Shellcheck clean.
   - `psi-wait-gate selftest` gained legs 12/13 (all-aged multi-line admits; newest-fresh multi-line holds), `EXPECT=13`; `scripts/test-deploy-pipeline.sh` gained the matching pair (105 assertions hold); `flake/parts/checks/selftests.nix` comment updated. `nix build .#checks.x86_64-linux.psi-wait-gate-selftest` green.
4. **Fleet lock-wave repair** (committed; `scripts/fod-hash-diff.sh <keep-going log> --apply` + hand shims, all got-hashes first-hand):
   - 10 stale `vendorHash` literals: browser-history-agent/server, discordsync, meta, papdashboard, journal (2 surfaces), golangci-lint-auto-configure, inboxclean, erraudit, buildflow.
   - 3 `overrideAttrs` shims re-added: `projects-management-automation` (module + `lib/lars-packages.nix` twin, same value), `go-humanize-linter`, and `quotaboard` (upstream `nix/vendorHash.nix` regressed to `lib.fakeHash`; shimmed at `services.quotaboard.package` with `lib.mkForce`).
   - Template false-positive from the script (`templates/go-flake-parts/flake.nix` placeholder) reverted immediately.
   - Final keep-going enumeration: **0 hash mismatches**; only three upstream roots remain (see §c).
5. **Local `infra-health` test compile bug fixed** (committed): `pkgs/infra-health/internal/probe/probe_test.go` had `_ = t.Cleanup(func(){…})` (invalid Go: `t.Cleanup` returns no value) at two sites; `.#infra-health` now builds green.
6. **Pre-deploy live symptom capture** (byte-for-byte, proves the fix is still needed): `:8850` returns `OK: llama-chat-request — admitted after 1 check(s), 0s (IO PSI some avg10=1.19% < 30%)\nHTTP/1.1 200 OK…`; `llama-embeddings` still runs `sj4rpa8y…-llama-cpp-0.3.0` with no `--gpu-layers`.
7. **Reporting artifacts**: §h + §h.1 appended to the 10-20 report; one `[blocked:user]` row minted at the end of `docs/todo/pipeline.md` naming the three upstream tips, the local repair, and the exact upstream remedies.
8. **Hygiene**: `nix fmt -- … --fail-on-change` clean on all 5 touched `.nix` files; `gofmt -l` clean; `scripts/check-todo-system.sh` → "OK: TODO queue/library structure clean"; deploy worktree removed, no stray `result` symlink.

---

## §b. PARTIALLY DONE

1. **The `last-trip` hardening is 2 of 4 readers.** I fixed `psi-wait-gate` and `deploy.sh`, but TWO more readers of the same file still have the fragile parse:
   - `scripts/nix-admission-gate.sh:69` — `last_trip=$(cat …)` then `[ "$last_trip" -gt 0 ] 2>/dev/null`; a multi-line value makes `-gt` error → treated as "no recent trip" → **fail-open**.
   - `modules/nixos/services/memory-emergency-guard.nix:568-575` — same `cat`, same `-gt` → `last_trip_age=-1` → the socket-restore gating mis-reads.
     These are the same input file and the same class; I did not touch them (see §d.1 for why it was left).
2. **The deploy** — every local blocker cleared, but the toplevel cannot build because three upstream tips are red at their locked revs (§c). So the host still exhibits both symptoms.
3. **fastflowlm `StandardError = "journal"`** — the line is in tree (I added it earlier), but there is no render pin for it: `tests/test-fastflowlm-idle.nix` SKIPs when fastflowlm is disabled (it is, on evo-x2), and no standalone dummy-config test pins the template. Latent, unpinned.
4. **The 10-20 report's three §g questions** (deploy authority, `proceed`-after-180 s policy, `bonsai` catalogue entry) remain unanswered by the owner.

---

## §c. NOT STARTED

1. **Deploy** (blocked, §c.1 below is the why) and therefore **all live verifications**: raw `GET /v1/models` on `:8850` header check, `journalctl -u 'llama-chat@*'` verdict lines, ai-meter `POST /v1/llama-chat/chat/completions` 200, a real Crush turn; and the llama-rag watch (functional `/v1/embeddings` 1024-dim, `llama_rag_leaks_present 0`, ≥15 min CPU deltas ≈ 0, reranker inactive).
2. **Fix the three upstream red tips** (owner/upstream — out of agent scope):
   - `browser-history` — `api/dashboard.go` mid-refactor struct, its `type TokenUsage struct {` line replaced by a comment; **still red at the newest commit `d7da94b`** (I read the file via `gh api contents`).
   - `cv` — go.mod/go.sum drift (`go mod tidy inside the vendor FOD changed committed go.sum`); locked `9dbdad6`, newer `58c7ae3` exists.
   - `media-atlas` — `internal/cli` test suite HANGS 600 s (watermill event loops idle); locked rev == upstream tip `cec668d`; the previous deploy ran `atlas-36dadcb` where checkPhase passed in 1m17s.
3. **Negative-test-lints group** for the two new pins (llama-chat gate policy grep, llama-vlm/stdout stderr) — the pins exist and are red-proofed by hand, not by a mutation harness group.
4. **The deploy.sh `--keep-going` / dry-run count leg** (existing pipeline row) — a plain `nh os switch` still stops at the first failing derivation; today's enumeration needed a separate keep-going run.
5. **A lock-float narHash verifier** (existing pipeline row) — last night's wave and the media-atlas poisoned-narHash precedent make this the highest-leverage gate that does not exist.

---

## §d. TOTALLY FUCKED UP

1. **I deliberately stopped short on the remaining `last-trip` readers** (§b.1). The honest reason: the owner's instruction at 11:57 was "just report … THEN WAIT FOR INSTRUCTIONS", and I had already made a large cross-cutting repair. But the _engineering_ call was wrong by the repo's own "fix issues on sight" rule: `nix-admission-gate.sh` is a **fail-open** variant of the exact bug I just fixed, and the guard's own reader is wrong the same way. It should have been fixed in the same wave with the same MAX-epoch helper. This is the single worst thing in this report.
2. **Two wasted rc=102 shared-tree builds (~3 min) before switching to a frozen worktree.** I knew the tree was shared and active; I should have gone straight to `git worktree add --detach` (the repo's own documented pattern).
3. **`fod-hash-diff --apply` wrote into `templates/go-flake-parts/flake.nix`** (a placeholder has to stay a placeholder) and I had to revert it. The script found the _first_ literal match; for a `sha256-AAAA…` (== `lib.fakeHash`) I should have excluded the template before applying, not after.
4. **I checked upstream tips only AFTER two full keep-going builds (~16 min).** `gh api …/commits/master` and one `gh api contents` read would have shown browser-history red and atlas == tip up front, and I would have reported the blocker instead of spending the builds. The builds _were_ needed to enumerate the FODs, but the upstream red-ness was checkable first.
5. **A malformed `/tmp/my-tripfix.patch`** (0 bytes, because the daemon had already committed my files) cost a step; I should have checked `git status` before assuming my changes were uncommitted.
6. **I rewrote `TODO_LIST.md` with a python whole-file rewrite** to delete one queue row. It worked, but under the shared-tree/daemon race a whole-file rewrite is exactly the clobber risk the AGENTS rules warn about; a targeted `edit` would have been safer.
7. **I trusted the earlier session's llama-rag soak** on `cmga42jb…-1.1.0` rather than re-running it this run. Defensible (same box, same build, documented PASS), but the "prove it yourself" bar was not met for the exact artifact this deploy would ship.
8. **I did not run `nix flake check` (statix/deadnix/) on the edited `.nix` files** — only `nix fmt --fail-on-change`. There is a pre-existing `dead-guard-lint` red at HEAD from another session, so a full check would not be clean anyway, but I did not even run the scoped lints.

---

## §e. WHAT WE SHOULD IMPROVE

1. **One `last-trip` reader, used everywhere.** Four readers with three different parse behaviours is the root cause; a small shared shell helper (`scripts/lib/last-trip.sh`: `last_trip_epoch()` → MAX numeric token or empty) consumed by `deploy.sh`, `psi-wait-gate`, `nix-admission-gate.sh`, and the guard would make the class impossible.
2. **A fail-open/fail-closed label on every gate.** The trip gate is fail-closed in deploy, but fail-open in `nix-admission-gate.sh`; that asymmetry is undocumented and dangerous. Gates should state their direction in a header comment and be tested for it.
3. **Check upstream red-ness before a long enumeration.** A tiny `scripts/probe-upstream-tips.sh <inputs…>` (gh commit + a per-repo "is HEAD red" hint) would have saved ~16 min and told the owner the truth immediately.
4. **A lock-wave detector in the pre-commit/daemon path.** The daemon commits lock waves `--no-verify`; nobody enumerates the stale FODs until a deploy or a manual keep-going. A post-commit hook that runs the §11 enumeration when `flake.lock` changed would stop the "silent fleet undeployable" state.
5. **Distinguish "upstream test hang" from "code defect" in shims.** `doCheck = false` is the established sandbox-suite precedent, but it is also the easiest way to hide a real regression; the shim should carry the _measured_ reason (test name + timeout) so a later reader can re-probe.
6. **`fod-hash-diff --apply` should refuse `lib.fakeHash` / template sites by default**, or print an explicit "this literal is a placeholder — override, do not paste" and skip.
7. **A single "toplevel build blob" helper** (worktree + keep-going + calm-window + log path) instead of the ad-hoc `~/.cache/lc-deploy/*` this session improvised.

---

## §f. Up to 50 things to get done next (priority order)

1. Fix `scripts/nix-admission-gate.sh` last-trip parse (MAX epoch) + a fixture leg in `scripts/test-nix-admission-gate.sh`.
2. Fix `memory-emergency-guard.nix` last-trip read (MAX epoch) — the guard's own socket-restore gating.
3. Extract `scripts/lib/last-trip.sh` and route all four readers through it.
4. Get `browser-history` HEAD green upstream (finish the dashboard.go refactor), then re-float the input.
5. In `cv`: `go mod tidy`, commit go.mod+go.sum together, then re-float and re-verify.
6. In `media-atlas`: fix or skip the `internal/cli` test that hangs 600 s at `cec668d`; re-float if a newer revival lands.
7. Re-run `nix build …toplevel --keep-going` until green, then `nix run .#deploy` (or `scripts/deploy-when-quiescent.sh --fire`).
8. Deploy and run the four llama-chat live verifications.
9. Post-deploy llama-rag watch (functional embeddings, leaks 0, CPU deltas ≈ 0, reranker inactive).
10. Pull `~/projects/*` clones forward so the next lock wave's FOD repairs are not needed at all.
11. Add a `scripts/probe-upstream-tips.sh` and wire it into the deploy pre-checks.
12. Add a post-commit/daemon lock-wave FOD enumeration hook.
13. Add the negative-test-lints group for the llama-chat gate policy pin.
14. Add a render pin for `fastflowlm@` `StandardError` (dummy-config test like llama-vlm's).
15. Add the `deploy.sh --keep-going` leg (existing pipeline row) + fixture.
16. Add `scripts/verify-lock-float.sh` (narHash vs prefetch) + selftest (existing pipeline row).
17. Make `fod-hash-diff.sh` skip placeholder/template sites by default.
18. Re-add a `quotaboard` vendorHash note in `docs/todo/pipeline.md` to drop the shim when upstream bakes it.
19. Watch `docs/todo/ai-stack.md` row 180's post-deploy verification and close it after the deploy.
20. Close `docs/todo/ai-stack.md` row 166 after a deploy shows no stale `llama-chat@` failures.
21. Answer the owner's three §g questions and fold the answers into the modules.
22. Consider `services.llama-chat.router.models.bonsai` soak row → either soak it or drop it (owner).
23. Add a `llama-embeddings` post-deploy functional probe (already in Gatus; add to post-deploy-check if missing).
24. Re-run `scripts/llama-rag-soak.sh` on the exact deployed HIP build once, and record the number.
25. Decide `doCheck = false` policy for input packages generally (a documented list).
26. Make `atlas` test-hang reproducible/false and document the verdict in `docs/services/media-atlas.md`.
27. Add `nix flake check` statix/deadnix to the session's finish checklist memory.
28. Fix the pre-existing `dead-guard-lint` red at HEAD (another session's six dead guards) — or confirm it is fixed.
29. Audit other `tr -d '[:space:]'` readers of state files for the same multi-line bug.
30. Audit other `_ = f()` invalid-Go patterns (a `gofmt`+`go vet` leg in the package check).
31. Add `pkgs/infra-health` to a test-running check so the regression cannot return silently.
32. Consider a shared `mkHostInputShim` helper to consolidate the growing `overrideAttrs` shim set.
33. Measure and document how often the lock wave re-stales hashes (a frequency table) to justify the hook (item 12).
34. Add `ai-meter` llama-chat route doctest (`POST` returns 200) to `scripts/post-deploy-check.sh`.
35. Add a Crush provider smoke (`crush models` shows llama-chat) to post-deploy.
36. Update `docs/agents/nix-flakes.md` with the "check upstream red-ness before a long build" lesson.
37. Update `docs/agents/stability.md` with the trip-gate MAX-epoch rule once items 1-3 land.
38. Record the `socat …,stderr` A/B technique in `docs/agents/` (it is a reusable bridge-debug primitive).
39. Re-verify the `llama-chat.socket` `MaxConnections=64` is live after the deploy.
40. Re-verify the router `/health`, `/props`, `/metrics` exemptions post-deploy (no model load on a probe).
41. Check `mem_info_gtt_used` returns to baseline after an idle unload.
42. Confirm no `llama-chat@`/`llama-vlm-cap@` failed-bridge pile post-deploy.
43. Confirm the `bonsai` eviction behaviour with `--models-max 1` under a real request.
44. Add a dashboard/gatus signal for "bridge verdict lines" (observability of the gate).
45. Archive the 10-20 and 11-58 reports to `docs/status/archived/` once the deploy lands (live-remainder banner + manifest row + removal from `docs/status/README.md`).
46. Harvest this report's §f into the domain libraries (deliberately batched pending deploy).
47. Re-run `scripts/backlog-flow.sh` after the harvest to keep the queue honest.
48. Trim `~/.cache/lc-deploy/` logs once the deploy is done (they are large and ephemeral).
49. Add a `systemnix-lint`/`nix-hash-fix`-style canonical shim writer so PMA-style "never by hand" shims are tool-authored.
50. Write a short runbook: "deploy blocked by an upstream red tip — what to check, in what order".

---

## §g. Three questions I cannot answer myself

1. **Who owns finishing the three upstream repos?** `browser-history` is mid-refactor and red at its newest commit; `cv` needs a `go mod tidy` commit; `media-atlas` needs its `internal/cli` test un-hung. Do you want me to (a) hand you the exact file/line and stop, (b) attempt a float-forward for `cv` only and prove it, or (c) wait until you have pushed the fixes and then I re-float + build + deploy? (I cannot push to those repos, and pinning them is forbidden by doctrine.)
2. **Is the media-atlas `doCheck = false` shim acceptable for a 600 s test hang at the tip, or must the test itself be fixed upstream?** The sandbox-suite precedent exists (`timesheets`, `tq-agent-pool`, `visionreviewd`), but this looks like a genuine deadlock, not an environment limitation — masking it would hide a real regression in the hub you depend on.
3. **Do you want the remaining two `last-trip` readers (`nix-admission-gate.sh`, `memory-emergency-guard.nix`) fixed now?** Per "fix on sight" they should have been in this wave; I stopped because you said to report and wait. It is a small, self-contained change with fixtures if you want it.

---

## Appendix: evidence paths and commands (this run)

- Live `:8850` capture: `bash -c 'exec 3<>/dev/tcp/127.0.0.1/8850; printf "GET /health HTTP/1.0\r\nHost: 127.0.0.1\r\nConnection: close\r\n\r\n" >&3; head -c 400 <&3' | od -c`
- FOD enumeration / repair: `~/.cache/lc-deploy/build{3,4,5}.log`, `scripts/fod-hash-diff.sh <log> --apply`
- Upstream tip checks: `gh api repos/LarsArtmann/{browser-history,cv,media-atlas}/commits/master`; `gh api 'repos/LarsArtmann/browser-history/contents/api/dashboard.go?ref=d7da94b' --jq .content | base64 -d`
- Checks/tests: `nix build .#checks.x86_64-linux.psi-wait-gate-selftest .#checks.x86_64-linux.llama-chat-accelerator .#checks.x86_64-linux.llama-vlm-accelerator`; `bash scripts/test-deploy-pipeline.sh` (105 assertions); `shellcheck -x scripts/deploy.sh`; `nix fmt -- … --fail-on-change`; `gofmt -l`
- Prior report with the appended §h/§h.1: `docs/status/2026-12-07_10-20_llama-chat-broken-in-crush-two-stacked-causes-embeddings-were-gpu-not-cpu-old-build-retired-status.md`
- Deploy-blocker library row: tail of `docs/todo/pipeline.md`
