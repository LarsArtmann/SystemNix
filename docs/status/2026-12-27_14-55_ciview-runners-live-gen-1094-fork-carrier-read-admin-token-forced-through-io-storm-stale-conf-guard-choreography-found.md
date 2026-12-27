# CI View runners page live (generation 1094): fork carrier, `read:admin` token, and the guard choreography its own diagnosis exposed

**Scope:** the `/runners` page of `ciview.home.lan` said "No runners configured" since its first day. Root causes were all upstream (no `[[runners]]` rendered; `validate_runners` refused a non-github scope; the collector dispatched runner scopes through a github-only map; the Forgejo provider's `list_runners` was a stub). Owner ruled 2026-12-27: stand the fork up as the carrier. All four fixed in fork `github:LarsArtmann/ciview` (`main` = upstream `cc63323c18ed` + 4 commits, tip `83270eb`), `pkgs/ciview.nix` fetches the fork, the two in-tree patch files retired as its first two commits, 40 tests in the package build.

## What is live (generation 1094, switched 2026-12-27 13:14)

- `services.ciview.runnerScopes` (default `[ "global:" ]`) rendered as `[[runners]]`, read every `runnerInterval` (1m) through `GET /api/v1/admin/actions/runners`; org/repo scopes have their own endpoints.
- The mint regenerated at the switch — the old scope marker lacked `read:admin`, the want-string matched, the token was re-minted (journal 13:14:45), and the next unit run read "still valid" THROUGH the admin probe (13:26:26). The reuse-probe design did its job on the first live token change.
- `/api/overview` on the host: `runners[0] = {"scope":"global:","state":"healthy","n":4}` — **four registrations of two machines**: broadwell v13.3, evo-x2 v13.3, plus two superseded evo-x2 v13.2 registrations (Forgejo keeps one row per `forgejo-runner register` call). The docs initially said "two runners"; corrected today in CHANGELOG/FEATURES/DOMAIN_LANGUAGE/runbook (live-count rule: read the host, not the fixture).
- `/runners` serves the CI View SPA (200); the page renders from the API above. Forge load: exactly 1 admin-runner request per minute (7 in 7 minutes of journal).
- The deploy: refused 15 times over ~2.5 h by the I/O pressure gate (Hydra CI builds + parallel lint daemons; io PSI avg300 ≈ 82% for hours; the 4-minute stability windows kept closing before each fire). Owner ruled "force": `DEPLOY_FORCE_PRESSURE=1` passed the pressure gate, the guard trip-recency gate demanded the second token (`=2`, freeze-#40 doctrine), and `=2` carried it. Pre-deploy battery 156/0 green; the post-switch battery exited 3 on four "NEW" failures, all re-probed stale or pre-existing: monitor365 API/UI (:3001 answered on re-probe; the unit had just restarted), Bank-Sync (active on re-probe), cvagent scan (26 h systemic, predates the deploy). The activation exit 4 was `monitor365-graphical-helper.service` (the parallel session's domain, pre-existing class). Boot + profile anchored by deploy.sh's recovery (`✓ Boot-entry anchored`, profile system-1094 = running system).

## Found on the way: the guard's own choreography, not the product

The new end-to-end guard leg failed in the sandbox while three probe derivations could not reproduce it. Root cause: leg 3 runs the rendering script with the token MOVED AWAY, and the script checks the token BEFORE it renders anything — so the configuration on disk still named leg 2's (killed) forge when leg 4 started the real binary. Signature: `ss -ltnn` showed the live forge on one port, the app's strace showed `connect()` EINPROGRESS to a port NO listener held (the conf's `base_url` named a dead stand-in port). Leg 4 now restarts the stand-in and re-renders before the app starts (what the production unit does at every start — the production shape cannot hit this). Runbook trap written in `docs/services/ciview.md`.

## Follow-ups harvested

- **[minted] Stale runner registrations** — the two superseded evo-x2 v13.2 registrations show beside the live ones; deletion is a forge-admin hand step (`docs/todo/services.md`, `[blocked:user]`).
- **Flagged, not minted (owning sessions' in-flight defect):** three NIL005 dangling references keep `checks.x86_64-linux.nix-import-lint` red fleet-wide — `platforms/nixos/broadwell/forgejo-runner.nix:70` (`forgejo-runner-broadwell.yaml`) and `platforms/nixos/rpi3/default.nix:363,368` (`netbird-rpi3.yaml` + sibling); the sops files exist nowhere on disk (committed 2026-12-20/25 by daemon commits, targets never `git add -f`ed).
- **Deliberately not harvested:** the fork's commits fail modern `cargo fmt --check` (older rustfmt wrote them); the nix build gates no fmt — accepted, recorded here and in the runbook. The cvagent scan systemic failure predates this session (26 h) and belongs to its owner.

## Verification chain (what proves what)

- Fork: 40 tests run in the sandbox build (`nix log` of the drv); 3 new runner tests in `tests/forgejo_runners.rs`; go-fixture cases 106/107/108/113 flipped and green.
- Guards: `ciview-units` + `ciview-config-script` green on the tree, the end-to-end leg reads the scope healthy with the busy mapping through the real binary on the rendered configuration.
- Host: generation 1094 = commit `1a8f47f18` (frozen-worktree deploy; derivation-identity proof vs the shared tree before firing), service + token unit active, scope healthy ×4, page 200, forge 1 req/min.
- Decision row `docs/todo/upstream.md` row 14 closed (RULED, tip, evidence).
