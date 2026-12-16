# Hydra for the fleet: evaluation path proven live, design decisions, and what was measured

**Date:** 2026-12-15. **Status:** research record behind `modules/nixos/services/hydra.nix` (runbook: [../services/hydra.md](../services/hydra.md)).
**Question:** does a self-hosted Hydra (NixOS/hydra) integrate with this host's repositories and its Forgejo, and how must its jobsets be shaped for that?

## Verdict

Yes. Hydra (nixpkgs `hydra` `0-unstable-2026-11-24`, source rev `e181b587a`) runs on one host with a local builder, signs in through Pocket ID, accepts Forgejo push webhooks and posts commit statuses back. The jobset shape that makes this work without touching any repository is a plain jobset with a central expression and an unrestricted evaluator.

## What was proven live on this host

Harness: `~/.cache/hydra-research/exp/` (`run.sh`, `expr/jobs.nix`, a two-commit fixture repo whose flake has one locked input). It runs `nix-eval-jobs 2.35.4` exactly as Hydra's evaluator does for a plain jobset.

| Run | Setting                                                                             | Result                                                                                                                                                |
| --- | ----------------------------------------------------------------------------------- | ----------------------------------------------------------------------------------------------------------------------------------------------------- |
| 1   | `--option restrict-eval true` (Hydra's default), expression outside the store       | `file 'hydraExprs/jobs.nix' was not found in the Nix search path`                                                                                     |
| 2   | same, expression in the store                                                       | the plain job evaluates; the job that forces the locked input fails: `access to URI 'github:edolstra/flake-compat/…' is forbidden in restricted mode` |
| 3   | `restrict-eval false`, `builtins.getFlake src.outPath` on a context-carrying string | `the string '/nix/store/…' is not allowed to refer to a store path`                                                                                   |
| 4   | `restrict-eval false`, `unsafeDiscardStringContext`                                 | both jobs evaluate, rc 0, two `drvPath` lines                                                                                                         |
| 5   | `git+ssh://git@github.com/…` input with `url.insteadOf` in `GIT_CONFIG_GLOBAL`      | `fatal: repository 'https://forgejo.home.lan/edolstra/flake-compat/' not found`: nix runs the git CLI, the rewrite applies                            |
| 6   | `github:`-typed locked input, store path valid, broken proxy                        | resolves without network                                                                                                                              |
| 7   | git-typed locked input, store path valid, broken proxy                              | still fetches (`fatal: remote error:`): git-type inputs always need their remote                                                                      |

Reading: every real flake has inputs, so Hydra's `restrict-eval` is unusable here and the evaluator runs with `allow_unrestricted_eval = true` (the exposure flake jobsets have anyway). The expression must be a store path, and the fetched source is a store path without `.git`, hence the context-free string. Flake-lock inputs of git type can be redirected to the Forgejo mirrors with `insteadOf`; `github:`-typed inputs cannot.

## Decisions

| Fork                    | Decision                                                                 | Reason                                                                                                                                                             |
| ----------------------- | ------------------------------------------------------------------------ | ------------------------------------------------------------------------------------------------------------------------------------------------------------------ |
| Jobset shape            | plain jobset (type 0) + one central expression                           | flake jobsets store no inputs, so no commit statuses; a per-repository `release.nix` would touch every repository                                                  |
| Fetch source            | Forgejo mirrors (read-only token)                                        | needs no owner step; GitHub-origin repositories arrive with the mirror sync                                                                                        |
| Listeners               | web `8121`, queue REST `8122`, gRPC `50051`, all loopback; websocket off | upstream's 3000 is Forgejo's, 8080 is SigNoz's, 9198 is bound on this host                                                                                         |
| Credentials             | files for the `hydra` user, never jobset input values                    | inputs are stored and displayed by Hydra                                                                                                                           |
| OIDC                    | native, Layer 1, with `require_nbf = 0` and the carry-patch              | Pocket ID's ID tokens carry no `nbf` (fosite fork, `claims_id_token.go`); the pinned Hydra requires it; upstream fixed it in NixOS/hydra#2118 after the pinned rev |
| Builder gates           | `load1Threshold` out of the way, `ioPsiThreshold = 60`                   | the host idles above a load average of 100                                                                                                                         |
| Scope of the first wave | two SystemNix jobsets (lint checks; the toplevels of kaby and broadwell) | cheap proofs of the whole chain; evo-x2's toplevel is the heaviest evaluation on this host and waits                                                               |

## Open after this record

- A read-only GitHub token for Hydra's `github:`-typed inputs that are private or absent from the store.
- The binary cache question (signing key, substituters on every host).
- Mirror lag for CI repositories (shorter `mirror_interval`, or GitHub-direct fetching).
- A websocket listener for live logs behind the vHost.

## Traps met on the way

- `nix-prefetch-git` prints JSON unless `PRINT_PATH=1`; the store path is under `path`.
- The agent shell's `sed`/`grep` builtins are not the GNU tools here: one `sed -i` reported success through a following `grep -c` while the line was unchanged; `env sed` and `env grep` behave as expected.
- In the nixpkgs queue-runner module `settings` keys are camelCase (Rust `rename_all = "camelCase"`).
