# Hydra for the fleet: research finished and the evaluation path is proven live, nothing is in the tree yet, the design waits on three rulings (full status + self-review)

**Date:** 2026-12-14 21:48 CET (`date` CLI). **Session window:** 05:47 to about 06:40 CET of work, report written at 21:48 after the owner's request.
**Task:** "Having my own Hydra (NixOS/hydra) integrated with all my projects and Forgejo and co would make a lot of sense. Ideas? Break it down, execute and verify one step at a time."
**Scope of this report:** only this session's own run (research, one live experiment, four subagent read-outs). Nothing else was researched.
**Tree state:** HEAD `c746588b5` at session start, `73b3ad9` at 06:34:49, `d7ca80f` at 21:48 (other sessions committed in between). `git status --short` is EMPTY at 21:48: **this session changed zero tracked or untracked files in the repository** (this report is its first and only file). No deploy, no commit, no push, no TODO row minted or closed.
**Owner instruction at report time:** "THEN WAIT FOR INSTRUCTIONS". Nothing further is started after this file.

## Verdict in five lines

1. Research is complete enough to build on: upstream Hydra (the pinned nixpkgs `0-unstable-2026-11-24`, source rev `e181b587a`) was read at source level, the repo-side integration contract is mapped, and four subagents returned file:line facts on Forgejo tokens, PostgreSQL/sops, nix host settings and the test harness.
2. The one technical risk that could have killed the whole design is **proven live on this host**: a plain Hydra jobset with a `git` input can evaluate a flake's `checks` (or `hydraJobs`) through one central expression, as long as the evaluator runs with `allow_unrestricted_eval = true`. With Hydra's default `restrict-eval` every flake that has an input fails.
3. Nothing is implemented. No module, no port, no registry entry, no token, no jobset, no test, no doc. That is the honest state.
4. The design has three forks that are the owner's call (fetch source, first-wave scope, cache/deploy timing). They are in section g.
5. The session's failure is one of pacing: about 55 minutes of reading produced nothing durable in the tree, and the owner had to prompt twice.

## a) Fully done (each line says how it was verified)

| # | What | How verified |
| --- | --- | --- |
| a1 | Session start discipline: `scripts/session-start-probe.sh` run (exit 0), NOW block read, backlog read (3 of 8 GitHub workflows green; 3598 open rows, 2466 `[ready]`; pool budget 16 spent; 4 failed units) | probe output in this session |
| a2 | Planning-layer pre-read: no Hydra plan, proposal or brainstorm exists anywhere in the repo (`rg -il hydra` over the whole tree hits only the words "rehydration"/"hydrated", the cache.nixos.org jobset note, and a rejected third-party pin tool) | grep this session |
| a3 | Forgejo topology understood: every `LarsArtmann` repo and org repo is mirrored on `forgejo.home.lan` (about 470 mirrors), GitHub is the origin for all but three native repos (`eventcatalog-hub`, `domains`, `audiblesync`), the internal pull loop's worst-case content staleness is about 2 h, **no code in the repo creates Forgejo webhooks** | `docs/services/forgejo.md` lines 1-110, subagent grep |
| a4 | Forgejo token mechanism understood: tokens are minted by the Forgejo CLI as the `forgejo` user (`forgejo admin user generate-access-token --username lars --token-name <n> --scopes <s> --raw`), a second scoped token has a precedent (`hermes-agent`, scopes `write:repository,write:user`) | subagent, `modules/nixos/services/_forgejo-scripts.nix:2554-2603` and `:2422-2466` |
| a5 | Upstream Hydra architecture read at the pinned revision: Perl web app (`hydra-server`), Rust evaluator, Rust queue runner (dispatcher with a gRPC and a REST socket), Rust `hydra-builder` (connects to the queue runner and runs builds through the local nix daemon), `hydra-ws`, `hydra-notify`, plus `hydra-init`, `hydra-update-gc-roots`, `hydra-send-stats`, `hydra-check-space`, `hydra-compress-logs` | nixpkgs module `nixos/modules/services/continuous-integration/hydra/default.nix` (1522 lines) and `builder.nix` (322 lines) in `/nix/store/59pnz1gpkii5dk7yqicznp9b4rxcnp63-source`, both in `module-list.nix:552-553` |
| a6 | The nixpkgs module's side effects on the host are catalogued: default web port **3000** (Forgejo's port), queue runner REST default **8080** (SigNoz's port), gRPC default `[::1]:50051`, WebSocket default `[::1]:9283`; it sets `nix.settings.keep-outputs = true`, `keep-derivations = true`, adds `hydra-queue-runner` and `hydra-builder` to `trusted-users`, exports `HYDRA_DATABASE_URL`/`HYDRA_CONFIG`/`HYDRA_DATA` through `environment.variables`, puts Hydra on `environment.systemPackages`, adds a `pg_ident` map and one `pg_hba` line for role `hydra` | module source, option block and `config` block |
| a7 | PostgreSQL fit checked: the shared cluster lives in `modules/nixos/services/geometrikks.nix:565-589`, port 5432 (so Hydra's default local DB URL applies and `hydra-init` creates role + database + `pg_trgm` itself); nixpkgs renders extra `authentication`/`identMap` lines ABOVE its default rules, so the hydra lines do not displace peer auth for the other tenants | subagent + `postgresql.nix:686-703` of the pinned nixpkgs |
| a8 | Flake jobsets (`type: 1`, field `flake`) evaluate `flake.outputs.hydraJobs or flake.outputs.checks` via `nix-eval-jobs --flake`, store **no jobset inputs**, and are triggered by webhooks by matching the flake string against the push URL | `subprojects/hydra-evaluator/src/nix_eval_jobs.rs` and `evaluate.rs`, `Controller/Jobset.pm` `updateJobset` (inputs are written only `if ($type == 0)`) |
| a9 | Commit statuses to a Gitea-family forge need a type-0 jobset with a `git` input plus the string inputs `gitea_repo_name`, `gitea_repo_owner`, `gitea_status_repo`, optional `gitea_http_url`, and an `<gitea_authorization> owner = token </gitea_authorization>` block in `hydra.conf`; the plugin cannot work for flake jobsets | `Plugin/GiteaStatus.pm` (95 lines, read completely) + `nixos-tests/gitea.nix` |
| a10 | Push webhooks: `/api/push-github` (`X-Hub-Signature-256`) and `/api/push-gitea` (`X-Gitea-Signature`); they answer 401 when no secret is configured, and Gitea's `clone_url` minus `.git` is matched against `jobsets.flake` OR jobset input values | `Controller/API.pm:237-397` |
| a11 | Hydra has native OIDC (`<oidc><provider name> display_name, discovery_url, client_id, client_secret_file, role_claim, role_mapping`; callback `https://<hydra>/oidc-callback/<provider>`; `local_auth_enabled = 0` turns the password form off) | `subprojects/hydra-manual/src/oidc.md` (189 lines) |
| a12 | Evaluator knobs and defaults: `allow_unrestricted_eval` (false), `evaluator_workers` (1), `evaluator_max_memory_size` (4096 MiB), `max_concurrent_evals` (4), `eval_timeout` (3600 s), `allow_import_from_derivation` (false) | `subprojects/hydra-evaluator/src/config.rs` |
| a13 | Builder/queue knobs: `tokenPaths = null` disables gRPC authentication (unit test `no_token_paths_disables_auth`); builder `ioPsiThreshold` defaults to `null` (off), `cpuPsiThreshold` 75, `memPsiThreshold` 80, `load1Threshold` 8, `maxJobs` 4 | `hydra-queue-runner/src/config.rs`, `builder-module.nix` |
| a14 | **Live experiment (the load-bearing proof):** a Hydra-shaped `nix-eval-jobs 2.35.4` run over a type-0 expression `{ src, system }: (builtins.getFlake (builtins.unsafeDiscardStringContext src.outPath)).outputs.checks.${system}` with `src` = a store path made by `nix-prefetch-git` without `.git`. With `--option restrict-eval true` the plain job evaluates and the job that forces a locked flake input fails: `access to URI 'github:edolstra/flake-compat/…' is forbidden in restricted mode`. With `restrict-eval false` both jobs evaluate (rc 0, two `drvPath` lines) | run on this host, harness and outputs kept under `~/.cache/hydra-research/exp/` |
| a15 | Two smaller mechanics proven in the same experiment: in pure evaluation the expression itself must live in the store (a search-path entry outside the store is silently unusable: `file 'hydraExprs/jobs.nix' was not found in the Nix search path`), and `builtins.getFlake` on a context-carrying string dies with `the string '/nix/store/…' is not allowed to refer to a store path` | same harness, three runs |
| a16 | Upstream liveness: `NixOS/hydra` is not archived, 1613 stars, last push 2026-12-10, master `2485b9e7d` ("oidc-nbf") | `gh api` this session |
| a17 | Host facts collected for the design: `substituters` are cache.nixos.org + nix-community cachix, `build-max-jobs = 4`, `cores = 8`, sandbox on, `nix.gc --delete-older-than 7d` nightly with auto-GC thresholds `min-free = 5 GB` / `max-free = 30 GB`, `aarch64-linux` available through binfmt; the memory-emergency-guard's IO-PAUSE patterns already include `nix-daemon.service` and `session-`; `ioTier.build` is the "batch builds and CI" fragment; `late-applications.target` is the sanctioned carrier for readiness-gated units; every audit walks nixpkgs-generated units too (allowlists: `services.io-tier-coverage-audit.allow`, `services.stray-unit-audit.allowUnits`, `services.port-registry-audit.allowPorts`, `services.deploy-restart-audit.allowUnits`, ...) | subagent, file:line per item |
| a18 | Test and bookkeeping conventions mapped: `tests/default.nix` `makeTest` (`:19-28`), reference shape `tests/test-searxng.nix`, negative harness `eval_case <group> <name> <expect> <marker> <mutation>` (`scripts/negative-test-lints.sh:266-269`), runbook headings of `docs/services/parca.md`, FEATURES/README/CHANGELOG row shapes | subagent, file:line per item |
| a19 | Directive compliance: subagents ran on `zai` / `glm-5.3-flash` only (four agents, all returned, no provider failure, no switch, no gemini/hyper/huggingface) | this session's dispatch log |

## b) Partially done

| # | What is there | What is missing |
| --- | --- | --- |
| b1 | The design (section "Design on the table" below) with my recommendation per fork | It exists only in this report; there is no decision record under `docs/research/` or `docs/planning/`, and the owner has ruled on none of it |
| b2 | The evaluation harness (`run.sh`, `jobs.nix`, the two-commit fixture repo) under `~/.cache/hydra-research/exp/` | It is outside the tree, so the proof is not reproducible from a commit and not pinned by any check |
| b3 | Upstream sources for the pinned revision and for master under `~/.cache/hydra-research/{pinned,upstream}/`, tree listing `pinned-tree.txt` (1252 entries) | Not distilled into the runbook's "Traps" section |
| b4 | Hydra binaries fetched into the store from cache.nixos.org: `hydra`, `hydra-evaluator`, `hydra-queue-runner`, `hydra-builder` (all `0-unstable-2026-12-03`, 365 paths copied, closure 1.39 GB mostly shared) and `nix-eval-jobs-2.35.4` (closure 171 MB) | They were never used: the plan was a local trial, which needs root and was not attempted. They came from the SYSTEM registry's nixpkgs, which is newer than SystemNix's locked one (`0-unstable-2026-11-24`) |
| b5 | Facts gathered by subagents | Several are second-hand (I did not open `geometrikks.nix` beyond lines 555-600, `_forgejo-scripts.nix`, `nix-settings.nix`, `tests/`); each must be re-read at the line before code is written against it |

## c) Not started (the whole implementation; nothing of this exists in the tree)

1. `lib/ports.nix` entries for Hydra (web port and the queue runner's REST listener, or Unix sockets for the gRPC and WebSocket listeners).
2. `modules/nixos/services/hydra.nix`: the SystemNix layer over nixpkgs `services.hydra` + `services.hydra-builder` (enable, URL, loopback listeners, ports from the registry, evaluator/builder settings, sops wiring, the "neutralize module side effects" block).
3. Forgejo credentials for Hydra: a scoped token minted through the existing CLI mechanism, delivered to the `hydra` user as a file, never into a jobset input value.
4. The central job expression (store path) and `services.hydra-ci.jobsets = [ { owner, repo, branch, systems } ]` rendered into a jobset spec.
5. The provisioner (`hydra-provision`): admin user from a sops password, session login, PUT project + jobsets, create or refresh the Forgejo webhooks, idempotent on the second run, listed in `scripts/deploy.sh`'s provisioner loop.
6. OIDC: Pocket ID client through `services.integration.hydra.oidc`, the secret file handed to `hydra-server`, `mkOidcGate` on the unit.
7. Registry entry (`services.integration.hydra`), catalog entry, `platforms/common/dns-local.nix` local subdomain `hydra`, PapDashboard tile with a verified icon name, Gatus checks, SigNoz rule, textfile or scraped metrics.
8. Backup of the Hydra database (nightly `pg_dump`, miniflux pattern) and a decision about `/var/lib/hydra/build-logs`.
9. Hardening and audit allowlists with justification comments for every nixpkgs-generated unit (memory ceiling, CPU quota, `ioTier.build`, io-tier coverage, stray-unit audit, port registry).
10. Tests: `tests/test-hydra.nix` VM test (Hydra + builder + Forgejo + a git push; assert build, two commit statuses, webhook-triggered evaluation, OIDC config, provisioner idempotence) and negative legs (`CASES=hydra`).
11. Docs: runbook `docs/services/hydra.md`, `FEATURES.md` row, `README.md` row, `docs/DOMAIN_LANGUAGE.md` terms, `CHANGELOG.md` entry, `docs/agents/integration-registry.md` service matrix regenerated, a decision record under `docs/research/`.
12. Open facts still to verify (one command each, none run): the live `trusted-users` value; where `hydra-send-stats` reports to; the Forgejo v15 token scope that allows `POST /repos/{o}/{r}/statuses/{sha}`; that `pg_trgm` exists under the geometrikks extension list; whether the owner's flakes use import-from-derivation; whether Pocket ID's ID token carries `nbf`; whether a `hydra` icon exists in the pinned dashboard-icons pack (the pack copy in the store holds 45 files and none matched `hydra`); free ports for the listeners.
13. Deploy, live verification, close-out.
14. Report bookkeeping: this report is not registered in the "Live reports" table of `docs/status/README.md`; its follow-ups are not harvested into `TODO_LIST.md` / `docs/todo/services.md` (see the harvest statement at the end).

## d) What went wrong (blunt)

| # | Failure | Consequence | Correction |
| --- | --- | --- | --- |
| d1 | **Pacing.** I chose research-first for a design-heavy new service and kept reading for about 55 minutes (05:47 to 06:40) without landing one file in the tree. The owner had to say "do something!" | Zero durable output for a full hour; the only durable proof lives outside the repo | Land small and early: the decision record and the experiment harness belong in a commit within the first half hour, then grow them |
| d2 | I did the reading myself before fanning out. Four subagents returned the same kind of facts with file:line in about 15 minutes | Context spent on whole-file reads (the 1522-line module in four chunks, 60 giant TODO rows) | Dispatch the read fan-out first; read myself only what I will edit |
| d3 | Sloppy harness work: four tool calls lost to trivial bugs (captured `}` as the store path because `nix-prefetch-git` prints JSON unless `PRINT_PATH=1`; a `sed` that could not match a line with a continuation backslash; `jobs.nix` was never created because it sat behind an `&&` chain after a failing `ls`) | About 10 minutes | Check one output shape before chaining on it; never put file creation behind an uncertain `&&` |
| d4 | I typed `rm -f flake.lock`. The `rm-recursive-guard` hook blocked it | Nothing deleted | House rule: `trash`, or drop the flag. I knew this |
| d5 | I typed a broken command into the experiment repo: `nix flake lock --override-input nixpkgs github:NixOS/nixpkgs/rev\?` | It failed and changed nothing | Do not type a nix URL from memory mid-chain |
| d6 | **Store hygiene.** I fetched the whole Hydra closure (365 paths) for a trial that was never designed, on a box with a documented space and IO discipline. The experiment itself needed only `nix-eval-jobs` | About 1.4 GB of closure in the store, most of it shared paths; 3 extra gc-root links under `~/.cache/hydra-research/exp/gcroots-*` pinning one trivial derivation | Nothing to revert safely now (the paths are valid store content and the nightly GC owns them); the rule for next time: fetch a binary when the run that needs it is designed |
| d7 | **An absence claim with an incomplete capture almost went into the report.** The nix-host subagent reported "trusted-users is not set anywhere in the repo"; its grep covered `platforms/nixos` and `modules/nixos` only, not `platforms/common`, where the nix settings live | The claim would have been wrong in the same way the AGENTS.md pstore case was | The live value is listed as "to verify" (c12). Rule: quote the capture's scope with every "nowhere" |
| d8 | No re-pin of the live state until the report: HEAD moved twice during the session (other sessions) | Harmless this time | Re-pin at every close-out (done at 21:48) |
| d9 | Second-hand facts: five files I will edit were summarized by subagents, not read by me | Risk of writing against a misread line | Re-read each at the line before the first edit (b5) |

Not a failure, for the record: the session sat idle from about 06:40 to 21:4x because the owner's next message arrived then; no work happened in that gap.

## e) What we should improve

Process (mine):

1. **Land, then read more.** For a "would this make sense?" request the right first artifact is a one-page decision record in the tree, extended as facts arrive. This session kept everything in context and cache.
2. **Fan out reads first**, keep my own context for the code.
3. **Prove the risky assumption early** (done right: the `restrict-eval` experiment came before any design), but pin such a proof as a check the day it is made, not "later".
4. **Name the capture scope** of every absence claim, and prefer the live probe (`nix config show`, a rendered unit) over a grep of the tree.

Design (what the Hydra integration must get right, found this session):

5. **Jobset shape:** plain type-0 jobsets with ONE central expression beat flake jobsets here. Flake jobsets cannot post commit statuses (no inputs), and the expression makes onboarding zero-touch: a repo with a `checks` output is buildable as it is. The price is `allow_unrestricted_eval = true`, which is the same exposure flake jobsets have anyway (Hydra passes no `restrict-eval` for them): any evaluated `flake.nix` can read what the `hydra` user can read. On this box that is the owner's own repos plus a Forgejo read token. Worth a line in the runbook's Traps.
6. **Port collisions are real:** Hydra's web port equals Forgejo's (3000) and its REST listener equals SigNoz's (8080). Both must move, through `lib/ports.nix`; the gRPC and WebSocket listeners can stay off TCP entirely (both have `unixSocket` options), which also answers the "ocis binds the 9100-9304 band" note for the WebSocket default 9283.
7. **Module side effects need a deliberate block:** `hydra-send-stats` (an outbound stats unit; the upstream tests switch it off), the system-wide `environment.variables` export, `keep-outputs`/`keep-derivations` against a nightly GC with 5 GB/30 GB thresholds, the 5-minute `hydra-check-space` timer that runs `systemctl stop` from its own unit, `hydra-update-gc-roots` at "2,14:15" (stagger it like the backup doctrine), and two new trusted users of the nix daemon.
8. **Load:** this box freezes under IO storms and the deploy gates refuse for 60 minutes after every guard trip. Hydra's builder can stop scheduling under IO pressure (`ioPsiThreshold`, off by default: set it), its job count must fit `build-max-jobs = 4`, and the SystemNix jobset needs far more than the 4 GiB evaluator default and a long `eval_timeout`.
9. **Forgejo lag:** GitHub-origin repos reach Forgejo up to 2 h late, so a Forgejo-only Hydra sees commits late unless the mirror interval shrinks for CI repos or Hydra fetches GitHub directly (owner step: the pending read-only PAT).
10. **Secrets placement:** the Forgejo token must reach `git` as the `hydra` user through a credential file, never through the jobset input URL (inputs are stored in Hydra's database and shown in its UI). The webhook secret is mandatory (Hydra answers 401 without one).
11. **Audits will fire on day one:** every nixpkgs-generated Hydra unit is walked by io-tier coverage, stray-unit, timeout, port-registry and shape audits. Plan the allowlist lines with justifications in the same commit as the module.
12. **Proof order:** rendered-unit eval in a detached worktree, then the VM test against real Forgejo, then deploy. A render proves a file, not an effect (the Helium passkey lesson).

## Design on the table (recommendation per fork; nothing is ruled)

Base: Hydra on evo-x2, all components on one host (server, evaluator, queue runner, builder over the loopback gRPC socket), reachable as `hydra.home.lan` as a Layer 1 service (Hydra's own OIDC against Pocket ID, plain `reverse_proxy`), Forgejo as the single forge interface in wave 1. Builds land in the same `/nix/store` through the daemon, so a later deploy substitutes instead of building.

| Fork | Options | My recommendation | Why |
| --- | --- | --- | --- |
| D1 jobset shape | (a) plain jobset + central expression, unrestricted eval; (b) flake jobsets; (c) a `release.nix` per repo | (a) | (b) cannot post commit statuses (a8, a9); (c) touches every repo (push-gated for agents); (a) is proven live (a14) |
| D2 fetch source | (a) Forgejo mirrors only; (b) GitHub direct | (a) in wave 1, with a shorter mirror interval for CI repos; (b) in wave 2 | (a) needs no owner step (a4); GitHub direct needs the pending read-only PAT and a story for the `git+ssh://` inputs in `flake.lock` |
| D3 ports | TCP for everything, or Unix sockets where offered | two new loopback ports (web, queue REST) in `lib/ports.nix`; Unix sockets for gRPC and WebSocket | avoids 3000, 8080 and the 9100-9304 band (a6) |
| D4 credentials | token in the input URL, or a credential file for the `hydra` user | credential file | input values are stored and displayed by Hydra |
| D5 builder auth | loopback without a token, or a token file from sops | token file | cheap, and `tokenPaths = null` turns authentication off entirely (a13) |
| D6 what SystemNix builds | all `checks` (217 to 222, VM tests included), or a curated `hydraJobs` output | curated set: the host toplevels (evo-x2, kaby, broadwell, rpi3-dns) plus the lint checks | the full walk costs 20 GB RSS and up to 25 minutes here; `flake.nix` is parser-locked, so the curation must be designed carefully |
| D7 binary cache | CI only in wave 1, or Hydra as the fleet's cache from day one | CI only first | signing keys, substituters on five hosts and the existing cache story are a second project |
| D8 deploy timing | deploy in the same wave, or "in tree, deploy pending" | after the VM test is green, in a calm window | a new DB-backed service during storm weather is how the dnsblockd gate cascade sessions went |

## f) Next things (48, in order; "owner" marks a step I cannot do)

Wave 0: land what exists

1. Decision record `docs/research/2026-12-14_hydra-for-the-fleet-evaluation-path-and-design.md`: D1 to D8 with the experiment transcript (precedent: the Parca research file). Half an hour.
2. Pin the experiment as a pure-eval check (`hydra-eval-shape`: restricted fails on a flake with an input, unrestricted evaluates) so a nix bump that changes `restrict-eval` is noticed. One hour.
3. Verify the open facts of c12, one command each; write each result into the decision record.
4. Register this report in `docs/status/README.md` "Live reports".
5. After the rulings of section g: write the queue row(s) and the library entry (`docs/todo/services.md`) in one call; at most three rows, as many rows closed as minted.

Wave 1: module and integration (in tree)

6. `lib/ports.nix`: `hydra` (web, loopback) and the queue runner REST port, each with a comment naming its owner.
7. `modules/nixos/services/hydra.nix` (two-stage `flake.nixosModules.hydra`, option namespace `services.hydra-ci`): enable nixpkgs `services.hydra` and `services.hydra-builder`, `hydraURL`, `listenHost = "127.0.0.1"`, ports from the registry, `notificationSender`.
8. The side-effect block: `hydra-send-stats` off, `environment.variables` emptied, decision on `keep-outputs`/`keep-derivations`, `hydra-check-space` and `hydra-update-gc-roots` timers reviewed.
9. Evaluator settings: `allow_unrestricted_eval = true`, `evaluator_max_memory_size`, `max_concurrent_evals` 1 or 2, `eval_timeout`, `allow_import_from_derivation` per the owner's flakes.
10. Queue runner and builder settings: `ioPsiThreshold`, `maxJobs`, `load1Threshold`, `maxSilentTime`, `buildTimeout`, `maxLogSize`, `useSubstitutes`.
11. Sops file `platforms/nixos/secrets/hydra.yaml` (admin password, webhook secret, builder token) through the skill's stdin recipe; `sops-key-audit` green; templates owned by `hydra` with `restartUnits`.
12. Forgejo token for Hydra through the existing CLI mechanism (`hydra-<timestamp>`, verified scopes), delivered to the `hydra` user as a 0400 file (hermes-agent precedent).
13. Git credential file for the `hydra` user; the evaluator unit's sandbox reviewed so `git` can read it and nothing else can.
14. Central job expression in the store plus `services.hydra-ci.jobsets = [ { owner, repo, branch, systems } ]` rendered into a jobset spec (type 0, `git` input, the four `gitea_*` inputs, `checkinterval`, `keepnr`).
15. `hydra-provision` oneshot: `hydra-create-user` (admin, sops password), session login, PUT project and jobsets, create or refresh the Forgejo webhooks (`POST /repos/{owner}/{repo}/hooks`, type `gitea`, push events), idempotent; add it to `scripts/deploy.sh`'s provisioner list.
16. OIDC: `services.integration.hydra.oidc` (clientId `hydra`, callback `https://hydra.home.lan/oidc-callback/pocket-id`), secret handed to `hydra-server` through `LoadCredential`, `mkOidcGate` on the unit.
17. `platforms/common/dns-local.nix`: `hydra` in `localSubdomains` (rpi3-dns serves the same list).
18. Registry entry `services.integration.hydra`: subdomain, port, `vHost.layer = "plain"`, Gatus checks (UI 200; `POST /api/push-gitea` without signature answers 401 as a functional check; queue REST health), `monitored = true`, catalog entry.
19. Dashboard tile with an icon that exists in the pinned pack, or an `iconFile` (the store copy of the pack has no `hydra*` file: verify before choosing).
20. Caddy: plain vHost; check how the web app reaches the WebSocket server for live logs before choosing a socket type.
21. Metrics: `hydra-notify` Prometheus endpoint and the queue runner's metrics address into the collector; a "latest evaluation age" gauge; SigNoz rule for a dead evaluator or a stuck queue.
22. Backup: nightly `pg_dump hydra` onto the pool with retention and a registry `backup` entry; decide about build logs.
23. Hardening and allowlists: memory ceiling, CPU quota, `ioTier.build` on the Rust units; `io-tier-coverage`, `stray-unit` and `port-registry` entries with justification comments.
24. `platforms/nixos/system/configuration.nix`: enable with a staged comment block in the house style.
25. Runbook `docs/services/hydra.md` with the parca headings; Traps must carry: restricted eval, string context in `getFlake`, expression must be in the store, token never in an input value, the port collisions.
26. `FEATURES.md` row, `README.md` row, `docs/DOMAIN_LANGUAGE.md` terms (Hydra, Jobset, Builder, Central job expression), `CHANGELOG.md` entry.
27. Regenerate the service matrix (`nix build .#registry-matrix --print-out-paths`) so `registry-matrix-drift` stays green.

Wave 1: proof

28. `tests/test-hydra.nix`: Hydra + builder + Forgejo + a local git push; assert build success, exactly two commit statuses (pending, success), a webhook-triggered evaluation, the OIDC block in the rendered config, second provisioner run as a no-op.
29. Negative legs `CASES=hydra` in `scripts/negative-test-lints.sh`: web port left at 3000, OIDC behind a protected vHost, a world-readable token file, `hydra-send-stats` re-enabled; plus the comment-only control.
30. Rendered-unit eval of `nixosConfigurations.evo-x2` in a detached worktree; `nix flake check --no-build --all-systems` under `systemd-run --user`.
31. Prove `pg_trgm` under the geometrikks extension list in the VM test (the same `extensions` list as the host).

Wave 1: deploy and verify

32. Deploy through `nix run .#deploy` from the agent shell with the turn held open, or `scripts/deploy-when-quiescent.sh --fire`; wait for `deploy exited code=`.
33. Anchor checks: profile equals `/run/current-system`, boot entry names the running store path.
34. Live battery: `https://hydra.home.lan` 200; one real OIDC sign-in through Pocket ID (headless Helium screenshot method, since Pocket ID's `nbf` behaviour on the pinned Hydra is unproven); first evaluation and first build of one tiny jobset; the commit status on that rev in Forgejo; the webhook delivery in Forgejo's log; Gatus green; metrics visible.
35. Close-out report that answers the question the task asked (statuses in Forgejo, builds real), with every surface corrected together.
36. Trash the experiment gc roots under `~/.cache/hydra-research/exp/` once the check of item 2 exists.

Wave 2 (after wave 1 is live)

37. Owner: rule on the binary cache (signing key, substituters on evo-x2, kaby, broadwell, rpi3-dns, the Mac) versus keeping the current cache story.
38. Owner: the read-only GitHub PAT; then GitHub-direct fetching, `/api/push-github`, and GitHub commit statuses.
39. `aarch64-linux` builds (binfmt on evo-x2 is slow; the Pi has 885 MiB): decide whether the rpi3-dns toplevel is built at all.
40. Onboard the Go repos that SystemNix consumes (`lib/lars-packages.nix`), one wave of about ten, each with a first green build read from Hydra's own API.
41. `hydraJobs` curation for SystemNix once D6 is ruled.
42. Discord alert on a failed build (the owner's alert channel), through a notify plugin or a run command into the existing relay.
43. OpenTelemetry for the queue runner and notifier into SigNoz (`otel.*` sub-options, `signoz-coverage` registration).
44. `hydra-ad-hoc` (experimental nix daemon facade): evaluate for agent-side builds, or leave off.
45. GC policy after one week of data: `keepnr`, the gc-roots schedule, store growth against the nightly GC and the 5 GB/30 GB thresholds.
46. Mirror interval for CI repos: extend the existing reinterval converger so CI repos sync faster than the 2 h default.
47. Runbook additions after the first real failure: Verify by hand, Rollback (disable the module; the database stays), the trusted-user exposure.
48. Owner: the stray `result` symlink in the repo root (points at `…-display-telemetry`, created 12:55 by another session, not mine) poisons `vulnix` per AGENTS.md; trash it in its owning session.

## g) Three questions I cannot answer myself

1. **Where should Hydra read the code from?** Forgejo only (no step for you; GitHub-origin repos arrive up to 2 h late unless I shorten their mirror interval) or GitHub directly (immediate; needs the read-only PAT that is already an open row, and a decision on how the `git+ssh://git@github.com/…` inputs inside `flake.lock` files get read access)? And should commit statuses also go back to GitHub, or is Forgejo enough?
2. **What is the first wave, and what does SystemNix build?** Proposed: SystemNix (the host toplevels of evo-x2, kaby, broadwell, rpi3-dns plus the lint checks) and the Go repos SystemNix consumes. Should SystemNix build a curated `hydraJobs` set (needs a careful edit near the parser-locked `flake.nix`) or all 217 to 222 `checks`, VM tests included, on every push?
3. **Cache and timing.** Is Hydra a CI server only in wave 1, or the fleet's binary cache from day one (signing key, substituters on every host)? And do you want the deploy in the same wave once the VM test is green, or "in tree, deploy pending" until the box is calm?

## Harvest statement

The follow-ups above are **deliberately not harvested** into `TODO_LIST.md` or `docs/todo/services.md` at authoring time, for three reasons: the owner's instruction at report time was to write the report and then wait; the intake rule allows at most three new queue rows per session and only as many as the session closes (this session closed none); and every next step of wave 1 depends on the three rulings in section g, which makes them `[decision]`-gated, library-only items by the TODO system's own routing. Candidate rows, ready to paste once ruled:

- `Hydra: land the decision record and pin the restrict-eval experiment as a check` (`[ready]`, items 1 and 2, needs no ruling)
- `Hydra: build the module, the Forgejo token, the provisioner and the tests (wave 1)` (`[decision]` until g is answered, then `[ready]`)
- `Hydra: deploy and verify the first Forgejo commit status end to end` (`[blocked:deploy]` after the previous row)

`docs/status/README.md`'s "Live reports" table was not edited either (shared file, concurrent sessions, wait instruction); registering this report there is item 4.

## Evidence

- This report's tree state: `git rev-parse --short=7 HEAD` = `d7ca80f` and empty `git status --short` at 21:48 CET.
- Experiment harness, fixture repo and outputs: `~/.cache/hydra-research/exp/` (`run.sh`, `env.sh`, `expr/jobs.nix`, `repo/`, `build.out`, `build.err`).
- Upstream sources at the pinned revision and at master: `~/.cache/hydra-research/pinned/` and `~/.cache/hydra-research/upstream/`; tree listing `~/.cache/hydra-research/pinned-tree.txt`.
- Pinned nixpkgs module: `/nix/store/59pnz1gpkii5dk7yqicznp9b4rxcnp63-source/nixos/modules/services/continuous-integration/hydra/`.
- Experiment commands: `nix-eval-jobs` at `/nix/store/hjjzan43jl01m9x7vcqbnn8g612jlz4s-nix-eval-jobs-2.35.4/bin/nix-eval-jobs`, expression store path `/nix/store/gvdf0xapql9rfa5iwx7jsadvqzlfjm7i-expr`, source store path `/nix/store/y2fbdx5vsfxl5zr7bjs85ilm80i0b5ql-repo-f84c5e3` (fixture rev `f84c5e31`).
- Session start probe: 3 of 8 workflows green (`dns-blocklist-drift`, `hermes-bump`, `nixpkgs-compat`), 5 red, none of them a gate.

## Self-check against the house rules

- Every "verified" line above names its method (live run, source read, subagent with file:line); second-hand and unverified items are labelled.
- No secret value appears in this report; only secret file names and option names.
- "Happened" versus "can": the experiment shows one flake with one input evaluated once under `allow_unrestricted_eval`; it does not show that SystemNix's own flake evaluates that way (its `flake.lock` inputs use `git+ssh://` URLs that the `hydra` user cannot fetch yet).
- Revs are cited in short form; the full forms are recoverable with `git rev-parse`.
