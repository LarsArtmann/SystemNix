# Hermes through ai-meter: Anthropic Messages adapter built and in PR, SystemNix wiring waits on three owner answers

**Date:** 2026-12-06 18:19 CET
**Session:** 2026-12-06, resumed from the 05-02 report in the ai-meter worktree
**Scope:** `LarsArtmann/ai-meter` (worktree `~/.cache/ai-meter-anthropic/wt`, branch `feat/anthropic-messages`) and `docs/todo/ai-stack.md` in SystemNix

## a) Fully done

- **Anthropic Messages adapter** in ai-meter, commit `0269a57` on `feat/anthropic-messages` (26 files, +1373/-145, on top of `a64b29a` = `origin/master`).
  - `POST /v1/<upstream>/v1/messages` is metered and forwarded to `<base_url>/v1/messages`.
  - Prompt = `input_tokens` + `cache_creation_input_tokens` + `cache_read_input_tokens`; completion = `output_tokens`; read from a buffered answer or from `message_start` + `message_delta` in a stream.
  - A stream cut off before `message_delta` is an estimate (`usage_estimated`).
  - `auth_style: "x-api-key"` sends the upstream key in `x-api-key`; a client can identify with `X-Api-Key` too.
  - Files: `internal/meter/protocol.go`, `anthropic.go`, `anthropic_test.go` (new); `call.go`, `stream.go`, `usage.go`, `answer.go`, `response_meta.go`, `traces.go`, `forwarding.go`, `config.go`, `config_settle.go`, `ledger.go`, `proxy.go`, `nix/nixos-module.nix`, `README.md`, `FEATURES.md`, `CHANGELOG.md`, `AGENTS.md`, `docs/GOTCHAS.md`, `docs/DOMAIN_LANGUAGE.md`, `docs/NIXOS.md`.
- **Gates on that commit:**
  - `go test -race -count=1 ./...` green on a quiet tree (`cmd/ai-meter`, `internal/explain`, `internal/meter`).
  - nix checks build: `go-test`, `gofmt`, `module` render, `stack-drift`, `spend-promql` (`nix build --keep-going`, rc 0).
  - `buildflow -s golangci-lint` exits 0 with 38 warnings, all in files this change does not touch except one pre-existing line (`stream.go:246` appendAssign).
- **PR:** pushed with `git push -o topic=anthropic-messages origin HEAD:refs/for/master`; Forgejo answered "Visit the existing pull request: https://forgejo.home.lan/lars/ai-meter/pulls/1" and created `refs/pull/1/head`.
- **SystemNix:** `docs/todo/ai-stack.md` row "ai-meter: wire hermes through the proxy" retagged `[ready]` to `[decision]` with the state, the MiniMax wiring recipe and the GLM endpoint finding (in HEAD).
- **Lint fixes in my own code:** `applyUpstreamAuth` names `AuthStyleBearer` explicitly (exhaustive); `carriesText` complexity brought under 12 by extracting `anyChoiceCarriesText` and the `streamChoice` type.

## b) Partially done

- **Full buildflow gate:** never green end to end. Two failures, neither from this change: `ruff-check-fix` on `scripts/arrow-check.py:61` (F841, file untouched) and `nix-build` under `dev` mode's 49 s step deadline. The nix derivations build when run directly. The `vm` check was not built.
- **PR description:** AGit takes title and body from the commit message, so the PR carries the commit's paragraphs. A longer description failed (`push options must not have new line characters`) and was not retried in another form.
- **PR read-back:** not done. `GET /api/v1/repos/lars/ai-meter/pulls/1` returned 404 from this session; no Forgejo token or `tea` here. The PR is known only from the push output.
- **Doc rows in ai-meter:** `AGENTS.md` table row and contract 1 updated, `CHANGELOG.md` bullet added. Not re-read after buildflow's dprint pass.

## c) Not started

- SystemNix wiring for MiniMax: `minimax` upstream in `modules/nixos/services/ai-meter.nix`, MiniMax key copy into sops, `services.ai-meter.clients.hermes`, `MINIMAX_BASE_URL`, ordering on `hermes.service`.
- SystemNix wiring for GLM: `GLM_BASE_URL` on the proxy, hermes client, minted env file.
- `MINIMAX_BASE_URL` name verified in `hermes_cli/providers.py` (only `GLM_BASE_URL` was seen there, line 43).
- Rebase: not needed at push time (`origin/master` = `a64b29a`). The other session's uncommitted work in `~/projects/ai-meter` (moves auth functions to `proxy_auth.go`) is not committed; a conflict is likely when it lands.
- Merge of PR #1 and re-float of the `ai-meter` flake input in SystemNix.

## d) Went wrong

- **Full suite first run was untriaged:** `gotest-1.log` was produced while I was editing and with no baseline. On resume the two reds (`TestAdminMiddlewareKeepsMetricsBody`, `TestUpstreamHoldStopsAtTheAnswerSHeaders`) passed alone and in the full suite; no baseline run on `a64b29a` was ever made, so "timing under load" is the likely cause, not a proven one.
- **First buildflow run failed in nix-build** because the three new files were untracked and the nix source filter dropped them (`undefined: protocolOf`). Cost about 20 minutes.
- **buildflow's `--fix` rewrote two files outside this change** (`.gitignore` Python block, `config_summary_test.go` to `encoding/json/v2`). I restored both with `ALLOW_GIT_DESTRUCTIVE=1 git restore`; the diff of the Go file is saved at `~/.cache/ai-meter-anthropic/bf-jsonv2.patch`. The `.gitignore` block was not saved.
- **A scripted edit of `stream.go` mangled the file** (bad slice, unterminated string). Rewritten by hand; tests green after.
- **Two SystemNix edits failed before landing:** one hit a hook block on `git restore`, one asserted on a wrong line number, and the commit was refused for a long title. The auto-commit daemon then swept the row (`b6a064f19`, alongside `docs/todo/pipeline.md` and `upstream.md` from another session) under a heuristic message.
- **Earlier in the arc:** the first version of the cut-off-stream estimate marked every OpenAI stream estimated (caught by existing tests).
- **Open-session slip:** the first resume ran buildflow and the test suite back to back on a loaded box and spent 07:56 to 08:20 on nix-build timeouts.

## e) What to improve

- `git add` new files before any nix or buildflow run in a worktree.
- Make a baseline full-suite run on the base commit before editing, and never run the suite while editing.
- Check whether a Forgejo token exists for API reads before pushing an AGit PR, so the description and the read-back are possible.
- Read buildflow's `--fix` diff before keeping it; its managed `.gitignore` and modernize steps touch unrelated files.
- `docs/todo/ai-stack.md` row is now very long (one physical line, about 3,500 characters); the state belongs in this report and the row should carry ask + blocker + Source only.

## f) Next

1. Owner answers the three questions below.
2. Merge ai-meter PR #1 on Forgejo.
3. Re-float the `ai-meter` input in SystemNix (`nix flake update ai-meter`; read the lock rev back).
4. Add `minimax` upstream to `modules/nixos/services/ai-meter.nix` with `auth_style = "x-api-key"`.
5. Copy the MiniMax key into sops under the name the new upstream reads (owner pastes; never on a command line).
6. Verify the MiniMax base URL env var name in `hermes_cli/providers.py` in the deployed store path.
7. Add `services.ai-meter.clients.hermes` (`user = "hermes"`, `envKey` = the provider key var).
8. Add the `*_BASE_URL` values to the hermes unit environment and the minted env file to `EnvironmentFile`.
9. Add `ai-meter.service` to `hermes.service` `after`/`wants` (wants, not requires).
10. Reconcile `/home/hermes/.env` with the unit environment (the `hermes-merge-env` start hook edits it).
11. If the owner wants pay-as-you-go GLM: declare a second `zai` upstream in ai-meter and re-float again.
12. Decide the GLM endpoint question (coding plan vs pay-as-you-go).
13. Deploy SystemNix, then smoke: a hermes call shows up in the ai-meter ledger under client `hermes` and the right upstream.
14. Add the MiniMax model prices to `services.ai-meter.costs` (no invented prices; unpriced meters at $0 until then).
15. Check the SigNoz ai-meter dashboard shows the new upstream and the Messages protocol.
16. Read PR #1 back on Forgejo (title, description, CI result under `.forgejo/workflows/ci.yml`).
17. Resolve the other ai-meter session's `proxy_auth.go` move against this branch's `proxy.go` hunks if it lands first.
18. Verify `message_delta.usage.output_tokens` is cumulative against the Anthropic API docs (the adapter assumes it and takes the larger count).
19. Decide whether cache-creation tokens need a premium price field (today counted as plain input).
20. Decide whether `errorOf` should read Anthropic's `error.type` (today only `error.code`; changing it moves `upstream_code` for existing upstreams).
21. Run the nix `vm` check for ai-meter on this branch.
22. Fix `scripts/arrow-check.py:61` (unused `row_texts_stripped`) so a full buildflow run can go green; decide whether it is this repo's or the other session's.
23. Run a full `buildflow` with a raised `--max-time` on a quiet box once 22 is fixed.
24. Re-read the ai-meter `AGENTS.md` and `CHANGELOG.md` hunks after dprint.
25. Give the PR a proper description (amend the commit body if AGit does not allow a multi-line description another way).
26. Shorten the `docs/todo/ai-stack.md` row to ask + blocker + Source.
27. Harvest this report's direct follow-ups into `docs/todo/ai-stack.md` (rows 4 to 15 above belong to the existing row; 17 to 25 are ai-meter-side).
28. Delete the worktree and branch after the merge (`git worktree remove`).
29. Keep the 2026-12-06 05-02 report in the worktree out of the PR branch, or move it to `docs/status/` in ai-meter if that is where it belongs (it is untracked there today).
30. Check whether `TODO_LIST.md` needs a queue twin for the `[decision]` row (today there is none; the closed umbrella row at line 1694 still names hermes wiring).

## g) Questions

1. **GLM endpoint:** hermes' default is the pay-as-you-go `https://api.z.ai/api/paas/v4`; the proxy's `zai` upstream is the Coding Plan URL. Route hermes through the coding plan, or declare a second pay-as-you-go upstream?
2. **`/home/hermes/.env`:** which key names does it hold (`GLM_BASE_URL`, `MINIMAX_BASE_URL`, `GLM_API_KEY`, `MINIMAX_API_KEY`)? It is owner-only and beats the unit environment.
3. **MiniMax upstream:** which base URL should the `minimax` upstream use (must not end in `/v1`), and will you paste the MiniMax key into sops yourself?

## Self-harvest

- Direct follow-ups are listed in f. The SystemNix-side items (4 to 15) live in the retagged row at `docs/todo/ai-stack.md:46`. ai-meter-side items (17 to 25) are deliberately not harvested into SystemNix: they belong in ai-meter's `TODO_LIST.md`, which this branch does not edit. Item 30 is open.
