# Knowledge Graph on evo-x2: integration landed in tree, deploy NOT fired — status and self-review

**Session:** 2026-12-03 ~16:40 → 23:18 CET. **Report time:** 2026-12-03 23:18 CET.
**SystemNix HEAD at report:** `b725c6712` (tree clean). **knowledge-graph HEAD:** `df4071e`
(tree clean). **knowledge-graph lock rev in SystemNix:** `34e427cf` (see c.1).

**Ask:** "deploy knowledge-graph in SystemNix evo-x2". Owner decisions taken via
question tool: **static site + CLIs** (not CLI-only), content from the **locked
git rev** (not a timer over the live checkout).

**Headline:** everything is in tree, committed, and green on every eval-time
gate I can run without deploying. Nothing is live: `nix run .#deploy` was not
fired because the box sat in an IO storm the whole evening (io PSI some 63–80%,
load 99–151; the previous deploy took 6145 s).

---

## a) FULLY DONE (first-hand evidence in this session)

| #  | Item                                                                                                     | Where                                                                         | Evidence                                                                                                              |
| -- | -------------------------------------------------------------------------------------------------------- | ----------------------------------------------------------------------------- | --------------------------------------------------------------------------------------------------------------------- |
| 1  | Flake input `knowledge-graph` (master-tracking, never pinned)                                            | `flake.nix` inputs                                                            | lock node added via the worktree-canonicalize pattern (detached worktree, targeted update)                            |
| 2  | Infra follows `flake-parts` + `treefmt-nix`; `nixpkgs` deliberately NOT followed                         | `flake.nix` infra-follows group, `lib/lock-audit.nix` `deliberate`            | lock-audit green in every eval; lock diff was pure renumbering (no existing rev moved)                                |
| 3  | `dotgen` package builds through upstream's own pins, no consumer shim                                    | `inputs.knowledge-graph.packages.x86_64-linux.dotgen`                         | `nix-store --realise` rc 0 at rev `957f954` (later floats NOT re-proven by me, see c.1)                               |
| 4  | CLIs on PATH: `dotgen`, `search`, `linklint`, `commandlint`                                              | `lib/lars-packages.nix` (`knowledge-graph = flakePkg inputs.knowledge-graph`) | eval green; **not on the live system until deploy**                                                                   |
| 5  | Site package, hermetic                                                                                   | `pkgs/knowledge-graph-site.nix`                                               | see "Architecture as landed"; site `--realise --check` rc 0, cache FOD `--check` rc 0                                 |
| 6  | Service module: registry entry (Layer 2 protected static root), Gatus check, dashboard tile, catalog row | `modules/nixos/services/knowledge-graph.nix`                                  | evo-x2 toplevel eval rc 0 (twice)                                                                                     |
| 7  | Enabled on evo-x2                                                                                        | `platforms/nixos/system/configuration.nix`                                    | same eval                                                                                                             |
| 8  | DNS subdomain `knowledge`                                                                                | `platforms/common/dns-local.nix`                                              | registry DNS assertion green                                                                                          |
| 9  | Runbook                                                                                                  | `docs/services/knowledge-graph.md`                                            | `dprint check` rc 0                                                                                                   |
| 10 | Doc-counts re-stamped: 161 modules, 330 Gatus endpoints, 60 packages                                     | `README.md`, `FEATURES.md`                                                    | `checks.x86_64-linux.doc-counts` rc 0                                                                                 |
| 11 | Gates                                                                                                    | —                                                                             | `nix flake check --no-build` rc 0; `nix-import-lint` rc 0; `nix fmt -- --fail-on-change` on my 5 nix files: 0 changed |

### Architecture as landed

```
flake input (locked rev)
  ├─ packages.x86_64-linux.dotgen ──► PATH
  └─ src ──► pkgs/knowledge-graph-site.nix
       1. dotgen -format dot                       → artifacts/knowledge-graph.json
       2. bunDeps FOD      (bunDepsHash)           → node_modules tar (frozen observable/bun.lock)
       3. frameworkCache FOD (frameworkCacheHash)  → src/.observablehq/cache tar (ONE networked run)
       4. bun run build, OFFLINE, sandboxed        → dist/
     = /nix/store/<hash>-knowledge-graph-site ──► Caddy file_server, knowledge.home.lan (Layer 2)
```

Hashes: `bunDepsHash = sha256-+CWtLQvnoPvUcBiBegEC6qejX2ZXt13hTjV4x3rjKn4=`,
`frameworkCacheHash = sha256-oL5qZLaQDBTukpr+8C5mPF3TBAMzCPL1nAczIJvh09g=`
(both first-hand got-hashes at lock rev `650303c`).

Built-site content check at `650303c` (store path
`g2w6zdj4p8v239a4613lzg8ngld02nwf-knowledge-graph-site`): index `<title>Knowledge
Graph</title>`; both subpages rendered with their own titles; `SyntaxError`
count 0 in all three pages; payload 103 nodes / 61 edges; 0 `/nix/store`
references in the output; 820K.

### All work is committed

By the auto-commit daemon in heuristic batches (no hand-made commit was made):
`9e92ecc93` (input), `60d6225ee` (module + first package version, batched with a
foreign summit-planner change), `4ad92c4bb`, `42d3607a1`, `131dc2364`,
`f5de26ba9`, `d46ed0633` (catalog row, runbook, doc-counts), later sweeps up to
`b725c6712`. The commit messages of those batches do not describe this work.

---

## b) PARTIALLY DONE

1. **Site package at the CURRENT lock rev.** I proved the package at `650303c`.
   The daemon's lock waves have since floated the input to `34e427cf`. The site
   derivation rebuilds offline from the caches when only the corpus/pages
   change, but I did not rebuild or re-verify it at `34e427cf`, and did not
   re-prove the `dotgen` go-modules FOD at that rev either.
2. **Deploy.** Preconditions were read (sudo works in this session, no flock
   holder, last deploy log closed with `code=0`), but the deploy was not
   started: io PSI some 74–80%, load 99–151 all evening.
3. **Post-deploy verification** — not started by definition (depends on 2).

---

## c) NOT STARTED

1. `nix run .#deploy` (house path: `bash scripts/deploy-when-quiescent.sh --fire`).
2. Post-deploy battery: generation-number anchor check, boot-entry anchor,
   `curl https://knowledge.home.lan/` title, Gatus `Knowledge Graph` green,
   `dotgen -h` on PATH in a new shell.
3. CI auth: read-only deploy key `@REPO knowledge-graph` in
   `NIX_DEPLOY_KEYS_BUNDLE_2` (owner step, secrets).
4. `scripts/post-deploy-check.sh` leg for the static root.
5. `docs/services/caddy.md` static-vHost table row for `knowledge`.
6. Any test for the new module (no VM test, no eval selftest; architecture-catalog has one).
7. knowledge-graph side: `AGENTS.md` deployment note, `FEATURES.md` row.
8. CHANGELOG entries in either repo.
9. TODO harvest of this report's §e follow-ups into `TODO_LIST.md` +
   `docs/todo/services.md` (house rule; deliberately not done before the owner reads this).
10. Upstream pinning of the registry-resolved imports (see e.3).

---

## d) WHAT I GOT WRONG (screwed up, honestly)

1. **I broke every evo-x2 eval for other sessions for a window of time.** Two
   sloppy scripted edits (a `sed` debug expansion and a python index splice)
   duplicated and corrupted `pkgs/knowledge-graph-site.nix`. The daemon swept
   the broken intermediate into `60d6225ee`. Because the module imports that
   file, `services.knowledge-graph.enable = true` made every evo-x2 eval fail
   on a syntax error until I rewrote the file. On a shared tree with parallel
   sessions, that is exactly the "eval-FORCED file is a fleet-wide fuse" trap
   in AGENTS.md. I should have developed the package in a scratch copy and
   ported it atomically, and never edited a tracked file with `sed` while
   iterating. Window: roughly 17:57 → 18:05 (file mtime to clean rewrite).
2. **First design was wrong and cost hours.** The site build initially went to
   the npm registry directly: four builds, four different hashes, plus
   `EAI_AGAIN` failures. I found this only because I ran `--realise --check`
   instead of trusting the got-hash. The fix (two FOD caches + offline site) is
   the right design, but I should have known Framework resolves bare imports
   over the network before writing the first derivation.
3. **Forgot `git add` for the new module file** before the first eval → "option
   does not exist" (the documented tracked-files trap).
4. **Miscounted with `wc -l`** (330 names → 329 newlines) and stamped Gatus 329,
   then had to correct to 330. Along the way I briefly blamed a parallel
   session's "transient tree" for a number that was my own measurement error.
5. **Typed `rm -rf` once** (blocked by the deletion guard, nothing deleted) —
   against the house `trash` rule.
6. Noise: one nonsense `nix eval .#inputs...` command; a first `question` tool
   call rejected for a missing type; several debug builds run while the box was
   already under heavy load.
7. The daemon's heuristic commit messages carry this work without describing
   it (`chore: auto-commit N changed file(s)`); I did not amend them into
   descriptive commits (house rule says to amend unpushed HEAD, but on a tree
   with 5+ sessions and batched foreign content I judged an amend unsafe and
   left it).

Not mine, noticed and left alone: knowledge-graph's working tree carried
uncommitted `package.json`/`bun.lock`/`flake.lock` changes and an untracked
status report from another session (16:42–16:47); SystemNix had concurrent
pim-sync, summit-planner and kdump work by other sessions.

---

## e) WHAT TO IMPROVE

1. **Module test.** Add an eval-level selftest (module renders one registry
   entry with a store-path root, no port, no unit) plus a small VM test that
   fetches `https://knowledge.<domain>/` through the LAN bypass, like
   `tests/test-architecture-catalog.nix`.
2. **Post-deploy leg** in `scripts/post-deploy-check.sh` (root readable by
   caddy, title present) and a `docs/services/caddy.md` static-root row.
3. **Pin the floating imports upstream.** Framework resolves `htl@latest` and
   the bare `d3` imports on floating ranges, so `frameworkCacheHash` breaks the
   next time any of them publishes. Declaring the packages with exact versions
   in knowledge-graph's `observable/package.json` (and replacing
   `npm:htl@latest`) turns the cache into a lockfile-keyed artifact.
4. **Make the dotgen rev proof repeatable:** a `passthru`/check that builds
   `dotgen` through its pins so a lock float that re-stales the vendorHash is
   caught by `nix flake check`, not by the deploy.
5. **CI key** so CI can fetch the private input.
6. **README count line** is a single ~10k-character line; the doc-counts gate
   works, but the stamp is nearly unreviewable (pre-existing, not introduced here).
7. Upstream memory: knowledge-graph's `AGENTS.md` should record the deployment
   shape (SystemNix input, `knowledge.home.lan`, the two-cache build) so the next
   session there knows its output is served.

---

## f) NEXT (ordered)

1. Owner decision on firing the deploy (question 1).
2. Rebuild + `--check` the site and `dotgen` at lock rev `34e427cf` (b.1).
3. `bash scripts/deploy-when-quiescent.sh --probe-eval`, then `--fire` in a quiet window.
4. Post-deploy battery (c.2), including the boot-entry anchor line in the deploy log.
5. CI deploy key for `knowledge-graph` in bundle 2 (owner or owner-approved).
6. Eval selftest + VM test for the module (e.1).
7. `post-deploy-check.sh` leg (e.2).
8. `caddy.md` static-root row (e.2).
9. Pin npm ranges upstream in knowledge-graph (e.3), then refresh `frameworkCacheHash` once.
10. Add a flake check that realises `dotgen` through its pins (e.4).
11. knowledge-graph `AGENTS.md` + `FEATURES.md` deployment notes (e.7, c.7).
12. CHANGELOG entries in both repos (c.8).
13. Harvest this report's open items into `TODO_LIST.md` + `docs/todo/services.md` (c.9).
14. After the first real float: confirm `bunDepsHash`/`frameworkCacheHash` do
    not churn when only JSON-LD corpus files change (expected: no churn).
15. Watch the first Gatus results for `Knowledge Graph` (title pat) after deploy.
16. Decide whether `search` deserves a surface (it is on PATH only).
17. Consider `go clean -modcache`-style hygiene: none needed; the build is sandboxed.

---

## g) QUESTIONS I CANNOT ANSWER MYSELF

1. **Deploy:** should I arm `bash scripts/deploy-when-quiescent.sh --fire` and
   let it wait for a quiet window (it polls a clean+cold tree; deploy.sh owns
   the PSI gates), or will you run the deploy yourself?
2. **CI key:** generating a read-only deploy key for `LarsArtmann/knowledge-graph`
   and appending it to `NIX_DEPLOY_KEYS_BUNDLE_2` means decrypting and rewriting a
   sops-archived secret. Do you want me to do that, or do you handle it?
3. **Upstream import pinning (e.3):** it changes knowledge-graph's
   `observable/package.json` and page imports. Do it now as part of this wave,
   or leave the floating ranges and refresh the cache hash when it breaks?

---

WAITING FOR INSTRUCTIONS. Nothing further will be started from this session.

## f) UPDATE 2026-12-04 09:20 CET

- Site rebuilt and `nix-store --realise --check` rc 0 at lock rev `df4071e` (title marker 1, 0 `SyntaxError`, 0 `/nix/store` refs, 820K, payload 103 nodes / 61 edges).
- Deploy NOT fired through: `scripts/deploy-when-quiescent.sh --fire` reached `nix run .#deploy` 13 times between 02:20 and 08:52; every one exited rc=12 at deploy.sh's pressure entry gates (guard trip inside 60 min, or IO PSI 24–96% with disk busy ~100%). No override token was used. Top IO consumer: `tq agent-pool` (837 GB cumulative), then parallel agent sessions.
- Done since the report: post-deploy leg (`scripts/post-deploy-check.sh` §15b), `docs/services/caddy.md` static-root row, CHANGELOG entries in both repos, knowledge-graph `AGENTS.md` + `FEATURES.md` deployment notes, TODO harvest (4 items, `TODO_LIST.md` + `docs/todo/services.md`).
- Still open: the deploy battery, module tests, CI key, upstream import pinning.
