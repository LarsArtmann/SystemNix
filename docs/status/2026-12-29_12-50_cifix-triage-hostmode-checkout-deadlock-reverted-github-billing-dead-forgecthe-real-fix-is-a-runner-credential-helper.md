# CI triage: the host-mode checkout deadlock — two pushes, a revert, and the real fix (a runner credential helper) designed but NOT landed

**Window:** 2026-12-29 12:10 → 12:50 CET. **Trigger:** the owner answered the 17:35 report's three questions: (1) "Triage and fix the workflows" (repo CI), (2) watch evo-x2 only (no broadwell alias), (3) NO ubuntu-22.04 ever ("bloated").

## a) FULLY DONE

1. **The single root cause of every CI failure, proven from the runner journal**: every queued job died at `actions/checkout` — `fatal: could not read Username for 'http://localhost:3000': terminal prompts disabled`, git exit 128, three retries, job failed. Host-mode (native exec) jobs get no credential plumbing for the internal forge URL. Nothing else ever ran (all 634 `[CI/]` journal lines were checkout retries).
2. **GitHub Actions is dead for the account** ("recent account payments have failed or your spending limit needs to be increased" — both pim-sync jobs "not started"). The forge runners are THE executor — which is exactly why the label fix mattered.
3. **Push mechanics established**: local repos' `origin` = the forge directly (`forgejo@evo-x2.home.lan:lars/<repo>`); pushes fire CI within seconds; the forge push-mirrors to GitHub (my commit appeared as a GH run within a minute); the hourly `forgejo-github-sync` reconciles github→forge for OTHER repos.
4. **Fix attempt 1 (token input)**: `with: token: ${{ secrets.GITHUB_TOKEN }}` on all 22 checkout steps across 5 workflow files (python transform, YAML-validated, committed, pushed ×4 repos). **It did not work** — the fetch still attempted no auth (Forgejo host mode doesn't wire the token into the action's fetch).
5. **Fix attempt 2 (remove checkout)**: removed all checkout steps with a rationale comment (the workspace looked pre-cloned at `/var/lib/forgejo-runner/evo-x2/.cache/act/<hash>/hostexecutor`). **Also wrong** — the next run proved the workspace is EMPTY (`Dependencies file is not found in .../hostexecutor` for go.mod/go.sum): host mode does NOT pre-clone; the checkout action was simultaneously the provisioner AND the breaker. Jobs then failed at setup-go/golangci on a source-less workspace.
6. **Clean revert**: both fix commits reverted per repo (`git revert HEAD` = the removal commit kept the harmless token commit... verified: the revert restores the original checkout lines; the token commit REMAINS as the newest-but-one commit — the net state is original workflows + a token line that is correct on real GitHub and inert on the forge). Pushed; the repos are back to their pre-session behavior (jobs queue→fail at checkout), nothing worse than the morning.
7. **The real fix, designed**: the runner unit gets a git credential helper — `LoadCredential=ciview-token:/var/lib/forgejo/ciview.token` on `forgejo-runner-evo\x2dx2.service` + `GIT_CONFIG_*` env registering a helper that reads `$CREDENTIALS_DIRECTORY/ciview-token` and answers `username=oauth2 / password=<token>` for `http://localhost:3000`. SystemNix-owned, fixes ALL repos at once, no per-repo churn, no secret on a command line, works with the restored checkout steps. NOT implemented — needs a SystemNix module edit + eval + deploy (see questions).

## b) PARTIALLY DONE

1. **The owner's directive "triage and fix" is half-done**: root cause proven, the fix designed, the repos left in their original state (nothing broken, nothing fixed). The workflows still die at checkout on every push.
2. **The go-compliance `build+test (hub)` run that reached `running`** was checkout-retry limbo, not progress.

## c) NOT STARTED

1. The credential-helper implementation in `modules/nixos/services/forgejo.nix` + `_forgejo-scripts.nix`, eval, guards, deploy.
2. Post-CI-fix repo-side failures (they WILL surface: pim-sync `vendor-hash` is a genuine hash mismatch; the gates/lint jobs will run real tooling for the first time).
3. A Forgejo upstream issue for the host-mode token plumbing (needs the verify-before-filing gate: reproduce against a scratch forge first).

## d) TOTALLY FUCKED UP

1. **I shipped a regression to four repos based on an unverified assumption.** "The runner pre-clones the workspace" was inferred from a directory name (`hostexecutor`) and the jobs' earlier step output — never proven by reading a file IN the workspace (it is 0700 DynamicUser — unreadable to me, which itself should have forced the assumption to be flagged). The removal push made every job fail on an empty workspace. Caught in one iteration (the `Dependencies file is not found` warning + the setup-go `go.mod does not exist` error), reverted within ten minutes — but the whole arc is two wasted pushes and re-runs on four repos.
2. **The token fix was fired without reading how act_runner injects credentials.** A source read of the checkout action/act_runner auth path would have predicted it (host mode = no env injection for the internal URL). Two iterations of guess-and-push on the owner's repos is below the bar; the second one at least produced the decisive evidence.
3. **I never re-read the current date mid-session** — my status report at "17:35" yesterday ran on a clock that had moved to 12:45 the NEXT day; the restart caught it.

## e) WHAT WE SHOULD IMPROVE

1. **Provisioning assumptions need a byte-level proof**: "the workspace has source" = list the workspace (or read one file), not infer from names.
2. **Executor-behavior questions get a source read before a push**: act_runner's host-mode env/credential handling is documented behavior; one read beats two pushes.
3. **Revert-first discipline worked** — the recovery was clean because each push was small and revertible; keep the push-iteration size at exactly one hypothesis.
4. **The token commit can stay**: correct on GitHub (when billing returns), inert on the forge.

## f) UP TO 50 THINGS NEXT (carried from the 17:35 report + this arc; the starred ones are NEW)

1. ★ Implement the runner credential helper (LoadCredential + git helper) in SystemNix; the one fix that unblocks all four repos at once.
2. ★ After it lands: re-run the four repos' CI and triage the NEXT layer of failures (real repo gates at last).
3. ★ Decide the pim-sync `vendor-hash` fix (repo-side nix hash) once CI can build.
4. pim-sync quality-gates' nix-installer-action will misbehave on the native host (nix already installed) — plan a `command -v nix` guard.
5. `setup-go` per-version caches will be slow/cold on the host executor — watch first real runs.
6. File the Forgejo host-mode token issue upstream (after a scratch-forge reproduction; verify-before-filing).
7. Confirm go-compliance dispatch (its tasks read came back empty yesterday).
8. broadwell stays opt-in (ruled — watch evo-x2 first).
9. ubuntu-22.04: NEVER alias (owner ruled "bloated"); the stale v13.2 registrations carrying that label strengthen the cleanup row.
   10-50: the carried list from `docs/status/2026-12-28_17-35_…` stands (Gatus scope check, screenshot proof, negative guard legs, stale registration deletion, sops provisioning, fork hygiene, docs, deploy machinery polish, tv-dashboard CI block idea).

## Questions I cannot answer myself

1. The credential helper needs a deploy of SystemNix (runner unit change). The box's CI storm is quiet right now — deploy immediately after eval, or hold for the next regular window?
2. The helper authenticates as `oauth2` + the long-lived `ciview.token` (read:repository,read:user,read:organization,read:admin). Acceptable for CI checkouts, or mint a dedicated `ci-checkout` token (read:repository only) instead of sharing the ciview one?
3. Once CI works, the repos' own gates will fail on real content (vendor-hash mismatch, lint findings). Fix the repo content too (owner's repos), or stop at "the executor works" and hand the list over?

**Verification chain:** journal evidence for every claim (checkout failures ×4 repos ×2 fix attempts; the empty-workspace warnings; GH billing annotation read via `gh run view`); all four reverts pushed and confirmed; no repo left modified beyond the inert token lines.
