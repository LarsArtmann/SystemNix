# AI-module review: a catalog entry that lied, a mint script that deserved `writeShellApplication`, and the path-coercion bug that was killing every eval

**Scope line.** This report covers ONE session: the review of `modules/nixos/services/ai-models.nix`,
`ai-stack.nix` and `ai-meter.nix` ("review all!") plus the two gate defects that review uncovered.
VERIFIED in this session, with the command named inline: evo-x2 toplevel eval (`nix eval --raw
.#nixosConfigurations.evo-x2.config.system.build.toplevel.drvPath` → `w4bfc9hp…-nixos-system-evo-x2-27.05.20261201.c555305.drv`),
the ai-meter VM test (`nix build .#checks.x86_64-linux.ai-meter-vm`, green twice: 43 s then 16 s cached),
the whole-tree eval walk (`nix flake check --no-build --all-systems` → "all checks passed!"), the three
doc/registry checks (`registry-matrix-drift`, `doc-counts`, `features-drift`), four trap-lints built
individually, `deadnix`/`statix`/`nix fmt` on every touched file, the realised mint script
(`/nix/store/5aivbypgagjccmzy4c4ngmq94104yy6w-ai-meter-keys-mint`, read line by line), the built
`gpu-python` wrapper (`/nix/store/pz9rfpdvx7akis1x697imqqs6kvi0is5-gpu-python`, run with zero args → rc 2),
the DEPLOYED mint script from `/nix/store/z0nrnxp…-unit-ai-meter-keys.service` (source for the 0700→0750 doc fix),
`llama-server --help` against the deployed binary (wrapper flags), the PyTorch allocator source
(`c10/cuda/CUDAAllocatorConfig.cpp:112`, `CUDAAllocatorConfig.h:211-221`) for `per_process_memory_fraction`,
and live DNS (`getent hosts ai-meter.home.lan` → 192.168.1.150).
NOT verified, and why: NOTHING IS DEPLOYED (no `nix run .#deploy` this session — every runtime claim below
about the new mint/catalog metadata is eval- and build-level only); `scripts/negative-test-lints.sh` was
not run after the `lint-static.nix` edit (no negative leg was added for it either); `checks.ai-meter-spend-promql`
was not built; the ai-stack wrappers `llama-server-rocm` and `llamacpp-server` were NOT built (only
`gpu-python` was); the `ai-stack` `options ? services.ai-models` fallback branch is UNEXERCISED (no host
imports `ai-stack` without `ai-models`, so only the `then` branch ever evaluates); and the two
un-masked lint findings were not baseline-tested before my edits, so "pre-existing" there is inference,
not measurement. Session start rev `8fc9dfd4a`; **report pinned to `c3a016aaa`** (the tree moved twice after
that sha while this report was being written — see "Post-report: the tree moved twice under me").

---

## a) FULLY DONE

### 1. `ai-models.nix` — derived paths are now un-lieable, tmpfiles cannot fall behind

| Change                                                                                                    | Why                                                                                                                                                                                                                                     |
| --------------------------------------------------------------------------------------------------------- | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| dropped `lib.mkEnableOption "…" // { default = false; }`                                                  | `mkEnableOption` already defaults to `false`; the `//` added nothing but a second place to read the default                                                                                                                             |
| `paths` gained **`readOnly = true`** (+ description)                                                      | `paths` is computed from `baseDir`. Before, a host could set `paths.gguf` somewhere the tmpfiles rules never created; nixpkgs enforces readOnly as "at most one definition", so any override now throws at eval instead of half-working |
| `workspaces` moved INTO `paths`, and `systemd.tmpfiles.rules` now derives from `lib.attrValues cfg.paths` | the old list repeated every path by hand: a new `paths` entry without a matching tmpfiles line was a silent split brain (the dir simply never existed). Now one source                                                                  |
| added `HF_HUB_CACHE`                                                                                      | the current canonical Hugging Face variable; `HUGGINGFACE_HUB_CACHE` (legacy alias) and `TRANSFORMERS_CACHE` (deprecated upstream) stay for older tools, same value                                                                     |

Proof: `nix eval --json .#nixosConfigurations.evo-x2.config.systemd.tmpfiles.rules`
(the rule set is unchanged for every pre-existing path, plus `workspaces` now sourced once).

### 2. `ai-stack.nix` — honest names, single-sourced model root, a wrapper that cannot silently lie

| Change                                                                                                                              | Why                                                                                                                                                                                                                                                                                            |
| ----------------------------------------------------------------------------------------------------------------------------------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `libHelpers = import …` → `inherit (import ../../../lib/default.nix lib) rocm`; binding renamed `rocm` → `rocmSupport`              | matches `ai-models`/`ai-meter` style; the value is a ROCm _support bundle_ (HIP llama.cpp + env + loader path + device cgroup), not "ROCm"                                                                                                                                                     |
| `janModels` now reads `config.services.ai-models.paths.jan` when that module is present, with `/data/ai/models/jan` as the fallback | `llamacpp-server` hardcoded `/data/llamacpp-models/…`, which resolves ONLY because of a hand-made 2026-09-06 symlink (`/data/llamacpp-models -> /data/ai/models/jan/llamacpp/models`) that no module declares. Config no longer depends on out-of-band disk state; `baseDir` changes propagate |
| `gpu-python` with no arguments now prints `usage: gpu-python <command> [args...]` and exits 2                                       | `exec env VAR=… "$@"` with zero args printed the whole environment — a silent no-op that looked like it worked                                                                                                                                                                                 |

Proof: the wrapper was BUILT (`nix-store --realise …-gpu-python.drv`) — so `writeShellApplication`'s
shellcheck gate passed — and run: rc 2, usage on stderr.

### 3. `ai-meter.nix` — six fixes, one of them a metadata lie

| Change                                                                                                                                                     | Why                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                         |
| ---------------------------------------------------------------------------------------------------------------------------------------------------------- | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| dropped the redundant `mkEnableOption // { default = false; }`                                                                                             | as above                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                    |
| `dashboardFile = ../../../modules/nixos/services/dashboards/ai-meter.json` → `./dashboards/ai-meter.json`                                                  | same file, expressed through a repo-root round trip from inside `modules/nixos/services/`                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                   |
| `mintScript` converted `writeShellScript` → **`writeShellApplication`** with `runtimeInputs = [ pkgs.coreutils ]`, and `ExecStart = lib.getExe mintScript` | the script had a bare `set -eu` and depended on systemd's ambient PATH; now it gets `errexit`+`nounset`+`pipefail`, an explicit coreutils PATH, and shellcheck at build time. It also stops being the one `ExecStart` in the file that is not a `lib.getExe`                                                                                                                                                                                                                                                                                                                                                |
| daemon `ExecStart` uses `lib.escapeShellArgs [ "-config" cfg.configFile ]`                                                                                 | the config path is a rendered sops template path; quoting it is the difference between "works today" and "works if the path ever grows a space"                                                                                                                                                                                                                                                                                                                                                                                                                                                             |
| `price = lib.types.oneOf [ int float ]` → `lib.types.numbers.nonnegative`                                                                                  | a negative USD/1M-token row is nonsense; the type now says so                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                               |
| `pkgs.system` → `pkgs.stdenv.hostPlatform.system`                                                                                                          | `pkgs.system` is the deprecated alias and emitted `'system' has been renamed to/replaced by 'stdenv.hostPlatform.system'` on every eval of this module                                                                                                                                                                                                                                                                                                                                                                                                                                                      |
| **catalog entry corrected: `subdomain = null` → `"ai-meter"`, description no longer claims "no vHost"**                                                    | the module has served `ai-meter.home.lan` (static viewer embedding the SigNoz dashboard, Layer 2 protected) since the viewer landed; the catalog entry was written before that and never updated. Consequences of the lie: it kept `ai-meter` on the ADR-008 warning list ("integration subdomain(s) without catalog entries — they will vanish from derived DNS once `dns-local.nix` is deleted") and would have dropped `ai-meter.home.lan` from derived DNS the day the hand-list is deleted, while `platforms/common/dns-local.nix:48` and live DNS (`getent` → 192.168.1.150) both say the name exists |

Proof: `nix eval --json …config.warnings` — the ADR-008 list now starts at `catalog`, `ai-meter` is gone;
the mint script realised and read (`set -o errexit/nounset/pipefail`, `export PATH=…coreutils…`,
`chmod 0750 /run/ai-meter-keys/config`); `checks.ai-meter-vm` green (it asserts owner+mode of the key and
its ai-meter-owned mirror, auth enforcement, metrics families, span export, ledger replay, and a
byte-pinned default config render).

### 4. Two gate defects found and fixed

**4a. The eval-blocking path-coercion bug (`flake/parts/checks/lint-static.nix`).** Four lints filtered
path lists with `lib.hasSuffix ".nix"` applied to path VALUES. `hasSuffix` coerces its argument to a
string, and coercing a path is add-to-store — so a file whose _name_ the store cannot represent makes the
whole eval die. Today's commit `340f2dabd` (10:15, another session) added
`platforms/darwin/assets/sublime-text/Default (OSX).sublime-keymap`, and from that moment
`nix flake check` aborted for EVERY session with
`path '…-Default (OSX).sublime-keymap' is not a valid store path: name … contains illegal character ' '`.
Fixed by matching on `builtins.baseNameOf` (which does not copy) through one `nameHasSuffix` helper, at all
four sites (`gatus-pattern-lint`, `with-pkgs-lint`, `dead-guard-lint`, `journal-glob-lint`).
Proof: `nix flake check --no-build --all-systems` → **all checks passed**; `with-pkgs-lint` and
`gatus-pattern-lint` build green individually.

**4b. `docs/agents/integration-registry.md` was already stale before I touched it.** The generated matrix
carried `ai-meter | — | 8107` (my fix makes it `ai-meter | ai-meter | 8107`) but ALSO two rows that were
stale from an earlier session: a missing `knowledge-graph` row and `media-atlas` checks `4 → 5`. That means
`checks.registry-matrix-drift` had been RED since the knowledge-graph commit (`60d6225ee`, 2026-12-03) and
nobody saw it. Regenerated with the sanctioned command (`nix build .#registry-matrix --print-out-paths`),
spliced between the sentinels, re-checked byte-exact after `nix fmt`.

### 5. Doc correction proven against the deployed unit

`docs/services/ai-meter.md:51` said the daemon-mirror directory is `0700`. The DEPLOYED script says
`chmod 0750 /run/ai-meter-keys/config` (read out of `/nix/store/z0nrnxp…-unit-ai-meter-keys.service` →
`/nix/store/1in0y0gr…-ai-meter-keys-mint:12`). 0700 root:ai-meter would make the daemon's own group unable
to traverse, i.e. the exact start-loop the two-copy mint was built to end. Corrected to `0750 root:ai-meter`
with that reason inline.

### 6. `tests/test-ai-meter.nix` `pkgs.system` → `pkgs.stdenv.hostPlatform.system`

The module-side deprecation warning is gone; this was the remaining instance in the ai-meter surface
(VM rebuild green, warning count 0).

---

## b) PARTIALLY DONE

1. **`dead-guard-lint` is un-blocked but still RED** on 6 findings in five files I do not own:
   `modules/nixos/services/_forgejo-scripts.nix:1238,1243,1464`,
   `memory-emergency-guard.nix:1199`, `monitor365.nix:1139`, `platforms/nixos/users/home.nix:748`.
   Before my fix that check could not even EVALUATE (it walks `platforms/`), so nobody has seen these
   since 10:15; whether they are older than that is inference, not measurement.
2. **`journal-glob-lint` un-blocked, still RED** on `modules/nixos/services/buildcache.nix:913` — and that
   hit is a FALSE POSITIVE: the glob sits inside a Gatus `alert` _string_ ("Read: journalctl -u
   'forgejo-runner-evo\*cache-trim.service'"), i.e. operator prose, not an executed query. The lint cannot
   express "prose" and `# journal-glob-ok` cannot live inside a Nix string.
3. **CI triage: diagnosed, not fixed.** Run `47782361997` (5/5 red) has two distinct causes: (i) the private
   `git+ssh` flake inputs fail to fetch in four jobs (`Failed to fetch git repository
   'ssh://git@github.com/LarsArtmann/Code-To-CV-Agent'`) — the owner secret/PAT work (plan v6 T02); (ii)
   `nix-check`'s "Check Nix formatting" step failed with treefmt reporting
   `ERRO file has changed path=modules/nixos/services/dns-blocker.nix prev_size=122247 … current_size=122259`
   and then `unexpected changes detected, --fail-on-change`. That file is being edited LIVE by another
   session in this repo, and no workflow step writes it — the mechanism is unexplained (see §c/§f).
4. **The `pkgs.system` deprecation sweep is 2 of 3 done.** The live instance left is
   `modules/nixos/services/knowledge-graph.nix:45` (another session's new module), which is why
   `'system' has been renamed` still appears when packages are evaluated.
5. **CHANGELOG: no entry.** This repo writes per-change CHANGELOG entries; this session's corrections live
   only in heuristic daemon commits (`2fbef1813`, `21a9a1bb1`, `4ba5746b7`, `283228337`, `26c64304e`,
   `d29290931`, `c3a016aaa`) plus this report.
6. **The recommendations are recommendations.** `ai-meter`'s upstream list stays `let`-bound (hosts can
   only add `quotaProvider`), and the 969-line module was not split.
7. **Harvest: deliberately not done** — see the disposition section at the end.

---

## c) NOT STARTED

1. A **catalog↔integration cross-check** (same service, `subdomain` must agree). That gate would have caught
   the ai-meter lie automatically; today only human review does. The existing cross-check tests only
   "integration subdomain has SOME catalog entry", not "the two agree".
2. **Negative-test legs** for the two new invariants: (i) `ai-models.paths` override must throw; (ii) the
   path-coercion class must fail a fixture tree with a space-named file. `scripts/negative-test-lints.sh`
   was not run at all after the `lint-static.nix` edit.
3. **Single-sourcing the model roots**: `llama-rag.nix:417` still defaults to the literal
   `/data/ai/models/gguf`, `fastflowlm.nix` to its own literal — both are `ai-models.paths` values by
   another name (ROADMAP already lists them as `/data` touchpoints).
4. **Runbooks**: there is no `docs/services/ai-models.md` and no `docs/services/ai-stack.md`; the paths/env
   contract (`HF_HOME`, `LLAMA_MODEL_PATH`, `gpu-python`, `llama-server-rocm`) exists only in comments and
   AGENTS prose.
5. **Deploy.** Nothing is live. The corrected catalog entry, the `writeShellApplication` mint, the escaped
   `ExecStart`, the `price` type and the `gpu-python` guard all take effect only at the next
   `nix run .#deploy` (and the mint only for new boots unless the unit restarts).
6. **Building the other two ai-stack wrappers** (`llama-server-rocm`, `llamacpp-server`) to prove their
   shellcheck gates too — only `gpu-python` was realised.
7. `checks.ai-meter-spend-promql` not built (the module's cost table is untouched, but the check reads
   `services.ai-meter` out of evo-x2 and is cheap insurance).
8. `docs/status/README.md` addendum for the PREVIOUS session's report was already being written by another
   session when this report landed — see the note in the addendum I appended.
9. `/data/llamacpp-models` symlink not removed (config no longer needs it; the ROADMAP row covers
   absorbing the whole third model root, and removing a symlink on a live host is a runtime act).

---

## d) TOTALLY FUCKED UP

Nothing was broken and left broken. Five things I got wrong, owned:

1. **I claimed the deprecation warning was "gone" on the strength of one eval path.** It is gone from the
   toplevel eval, but `knowledge-graph.nix:45` still emits it whenever packages are evaluated. The claim
   was true of the command I ran and false as a general statement — the "assert WHICH question your
   evidence answers" rule, violated in miniature.
2. **I wrote multi-step artifacts to `/tmp`** (`/tmp/ai-stack.pre.nix`, `/tmp/m.before`,
   `/tmp/torch-alloc-cfg.*`, `/tmp/vm.log`, `/tmp/committed*.md`) — `/tmp` is volatile on this box and the
   AGENTS rule says `~/.cache/<topic>/`. Nothing was lost (nothing depended on them), but the discipline is
   documented precisely because a mid-session wipe has cost days of work here before.
3. **I did not baseline the gate before editing.** The two lint findings I un-masked cannot be proved
   pre-existing by me; a 30-second `nix build` of `dead-guard-lint`/`journal-glob-lint` at session start
   would have made that attribution measurable instead of inferential.
4. **I killed a running `nix flake check` (job 039) to make room for an edit** — the right call for the
   race, the wrong order: the edit belonged FIRST, then one check. ~1 minute of all-systems eval wasted.
5. **I edited `ai-models.nix` before reading the module's _declared_ metadata as well as its code.** The
   catalog lie in `ai-meter` was found late and by accident (an eval warning I happened to read), not by a
   checklist step "compare registry entries against the vHost the module actually serves".

---

## e) WHAT WE SHOULD IMPROVE

1. **Review the declarations, not just the code.** A service module states facts in five places:
   `services.integration`, `services.catalog`, the Gatus checks, the runbook, and FEATURES. A module review
   that only reads Nix logic misses exactly the class this session found (a vHost that the catalog denied).
2. **Gate the agreement instead of remembering it.** Catalog↔integration `subdomain` equality, checks↔ports
   coverage, runbook existence — each is a two-line eval assertion and each has already drifted once.
3. **Treat path coercion as hostile in eval-time code.** `lib.hasSuffix`/`toString`/`toJSON` on a path is
   add-to-store. The tree-wide eval fuse this creates is catastrophic (every session, every flake check) and
   was triggered by nothing more exotic than a filename with a space. A lint for "suffix/equality test on a
   path value inside a filter" would be cheap; at minimum the class belongs in
   `docs/agents/nix-flakes.md` gotchas.
4. **Worktree-first verification while other sessions commit.** HEAD moved 7 times during this session;
   every "green at HEAD" claim needs the sha beside it (this report does that) and a detached worktree is
   the cheaper way to get stable evals.
5. **Do not let a single early CI step hide fourteen later ones.** `nix-check` fails at formatting and
   therefore never builds the trap-lints whose finding sets are the ones rotting. Either build the lints
   before the format check or split them into their own job.
6. **`mkEnableOption // { default = false; }` is still in the tree** (two files besides the ones fixed
   here). It reads as "the default is special here" when it is not; a deadnix-style sweep would remove it.
7. **The lint/build split is a trap for the owner of a new module**: `nix flake check --no-build` runs
   `config.assertions`, but a `runCommand` check's FINDINGS only appear when the check is BUILT. Pre-commit
   therefore cannot see the 7 findings above; that is by design (speed) and should be written down next to
   the check list.

---

## f) Up to 50 things to get done next (impact-ordered; ROADMAP fuel beyond the first group)

**Blocking / correctness**

1. Fix the 6 `dead-guard-lint` findings at the named lines, or exempt each with `# dead-guard-ok` after
   reading the site (`_forgejo-scripts.nix:1238,1243,1464`, `memory-emergency-guard.nix:1199`,
   `monitor365.nix:1139`, `home.nix:748`).
2. Resolve `journal-glob-lint` at `buildcache.nix:913`: reword the Gatus alert prose into a form the lint
   accepts, or teach the lint to skip `alert = "…"` strings.
3. `knowledge-graph.nix:45`: `pkgs.system` → `pkgs.stdenv.hostPlatform.system` (last live deprecation
   warning).
4. Deploy the wave and then verify it live: mint unit re-runs with the `writeShellApplication` script,
   `/run/ai-meter-keys/config` is `0750 root:ai-meter`, `:8107/health` 200, `:8108/metrics` exposes
   `ai_meter_requests_total`, `https://ai-meter.home.lan/` still 200 with the pinned dashboard id.
5. Build `llama-server-rocm` and `llamacpp-server` (the two ai-stack wrappers whose shellcheck gates were
   never executed) and run `llamacpp-server --help`-style smoke.
6. Build `checks.ai-meter-spend-promql` on this tree (dashboard formula vs Go formula equivalence).
7. Run `scripts/negative-test-lints.sh` in full after the `lint-static.nix` change.

**Gates that should exist (each would have caught this session's findings automatically)**

8. Catalog↔integration `subdomain` equality warning (then assertion) in `catalog.nix`.
9. Eval case: overriding `services.ai-models.paths.<x>` must throw (negative-test group).
10. Negative leg for the path-coercion class: a fixture file with a space in its name must not kill a
    path-walking lint.
11. Assert `ai-meter` client names are filesystem-safe (they become `/run/ai-meter-keys/<name>`).
12. Assert every `services.catalog` entry whose service has a registry vHost names that subdomain.
13. Consider asserting `checks.registry-matrix-drift` is built in CI BEFORE the formatting step.

**Single source of truth for the AI tree**

14. `llama-rag.nix:417` `modelDir` default → `config.services.ai-models.paths.gguf` (guarded fallback).
15. `fastflowlm.nix` model dir default → `config.services.ai-models.paths.fastflowlm`.
16. `llama-chat.nix` model root default → `ai-models.paths.jan` (its `…/jan/llamacpp` tree).
17. Decide whether `ai-models` should own a `paths.llamacpp` (Jan's `llamacpp/models`) so `ai-stack`'s
    wrapper stops composing `jan + /llamacpp/models` by hand.
18. Remove the `/data/llamacpp-models` symlink once (14)-(17) land, and grep docs for the old path
    (`docs/services/llama-chat.md`, `platforms/nixos/users/home.nix:714` already describe the move).

**ai-meter module quality**

19. Convert the `let`-bound `upstreams` list into options (identity + base URL + auth style per upstream),
    keeping the admission/quota fields where they are.
20. Split `ai-meter.nix` (969 lines) into options / systemd / registry parts if the repo wants the ~300-line
    guidance applied to services at all.
21. Reconcile the client list in `docs/services/ai-meter.md` with the six clients the evo-x2 mint actually
    emits (`browser-history`, `crush`, `cv-coaching`, `cv-tailor`, `cvagent`, `inboxclean`).
22. Decide the fate of `TRANSFORMERS_CACHE` (transformers v5 ignores it): keep with a dated note or drop.
23. Port the `price` type + `writeShellApplication` mint back to the ai-meter repo's own NixOS module so the
    two copies stay aligned (or record the divergence deliberately).

**Docs / process**

24. `docs/services/ai-models.md`: the directory tree, the env vars, which service consumes which path.
25. `docs/services/ai-stack.md` (or fold into `llama-chat.md`): `gpu-python`, `llama-server-rocm`,
    `llamacpp-server`, memlock limits, and the `HSA_*` session env rationale.
26. CHANGELOG entry for this session (module corrections + the eval-crash fix + the stale matrix).
27. `docs/agents/nix-flakes.md`: add the path-coercion gotcha with the exact error text.
28. Add "compare registry/catalog/runbook claims against the module's actual vHost" to the module-review
    checklist in `docs/CONTRIBUTING.md`.
29. A sweep for `mkEnableOption … // { default = false; }` across `modules/` and `platforms/`.
30. Note in the check list that `runCommand` findings are invisible to `flake check --no-build`.

**CI**

31. Fix the private-input fetch class (owner: PAT / deploy-key bundle, plan v6 T02) — the actual reason 4/5
    jobs are red.
32. Investigate the CI treefmt "file has changed" on `dns-blocker.nix` (12 bytes, 48 s into the job, no
    workflow step writes files). Possible leads: a concurrent runner artifact, `.gitattributes` filter, or
    `deadnix --fail` on a tree that statix/nix rewrote.
33. Reorder `nix-check` so the trap-lint BUILDS run before (or independently of) the formatting step.
34. Add `checks.with-pkgs-lint`/`dead-guard-lint`/`journal-glob-lint` to the pre-commit eval-only path only
    if they can be made cheap (they are greps over ~4.8k files).

**Cleanup / opportunistic**

35. `ai-models` tmpfiles: `workspaces` mode `0755` — confirm that is intended for notebooks holding data.
36. `ai-stack` `loginLimits` for domain `*`: consider narrowing to the primary user + AI service users.
37. Measure `pkgs.jupyter`'s closure (`nix path-info -S`) against its actual use.
38. `ai-meter` `assertions`: add one that `cfg.costs` keys are non-empty (a blank model id prices nothing
    and looks like a bug).
39. `ai-meter` viewer page: no CSP/`sandbox` attribute on the iframe — check whether `frameAncestors` alone
    is the intended posture.
40. Re-read the AI-page TODO row that names the `:8899` holder now that `llamacpp-server`'s model path
    changed (docs/page accuracy).

---

## g) Three questions I cannot answer myself

1. **`dead-guard-lint`'s 6 findings: deliberate degradation or real bug?** Each site is
   `VAR=$(cmd)` without `|| true` followed by a `[ -z "$VAR" ]` guard, i.e. a degraded path that cannot run
   under `errexit`. I can add `|| true` (behaviour change in four other sessions' live modules) or
   `# dead-guard-ok` (a claim that the degradation is intentional). The intent is per-site knowledge I do
   not have.
2. **`journal-glob-lint` vs Gatus alert prose** (`buildcache.nix:913`): reword the operator-facing alert so
   the lint stays strict, or teach the lint to ignore `alert = "…"` bodies (silencing a class that might one
   day contain a real executed glob)?
3. **Should `services.ai-meter.upstreams` become host-owned options?** It buys a reusable module and costs a
   ~200-line refactor of a file whose value is largely the evidence comments inline, plus a fresh VM proof.
   I will not do that refactor on a guess.

---

## Harvest disposition (AGENTS §"Status reports must self-harvest")

§f lists 40 items; harvesting all of them would trip the bulk guard (`scripts/check-todo-bulk.sh`, > 50 open
rows) and violate the queue header's "close at least as many rows as you mint / at most 3 new rows a
session" rule — and I had no verified-closeable rows to spend. **Deliberately not harvested**, because the
user asked for this report and then to wait for instructions. When a harvest pass runs, the first three
rows to mint are, in order: (1) the `dead-guard-lint` 6 findings → `docs/todo/services.md`;
(2) `journal-glob-lint` / `buildcache.nix:913` → `docs/todo/pipeline.md`; (3) the catalog↔integration
subdomain equality gate → `docs/todo/services.md` (the ADR-008 migration row is its natural neighbour).

---

## Post-report: the tree moved twice under me (both foreign, both recorded here)

The green `nix flake check --no-build --all-systems` belongs to `c3a016aaa`. Minutes after it, while this
report was being written, the doc checks were re-run and the picture changed twice — neither change is mine,
both matter to anyone reading the "green" claim:

1. **A transient fleet-wide eval break (11:2x).** `doc-counts`, `research-index` and `features-drift` all
   failed with `error: undefined variable 'or' at modules/nixos/desktop/pastebot-parity-audit.nix:171:36`
   — the line was `(manifest or { }).trigger or null`, where `or` is only legal inside an attribute
   selection's default. A re-read of the file a minute later showed it already corrected on disk
   (`if manifest == null then null else manifest.trigger or null`, still UNCOMMITTED), so this was a
   mid-edit race on an eval-forced file — the documented "fleet-wide fuse" class: while that line was on
   disk, no session could evaluate anything. `research-index` and `features-drift` pass again.
2. **`doc-counts` is RED and stays red** with `doc-counts: FEATURES packages asserts 61, eval truth is 62 —
   re-derive with the README-embedded commands and re-stamp the doc`. A package was added by another
   session between this session's earlier green `doc-counts` (~10:52) and now; the FEATURES count was not
   re-stamped. Not fixed here: the owning session is mid-add, and stamping a number that is still moving is
   how the 55-vs-131 class starts.

Both belong to the session that owns those files; they are listed here rather than silently repaired,
because the alternative (me editing an actively-edited desktop module and a doc count to make my own gate
look green) is exactly the drift-silencing this repo's doctrine forbids.

---

## Appendix: artifacts and commands this report rests on

```
start rev                     8fc9dfd4a
report rev                    c3a016aaa
evo-x2 toplevel drv           /nix/store/w4bfc9hp5airssnn6arijrgy2xd395nf-nixos-system-evo-x2-27.05.20261201.c555305.drv
evo-x2 mint (new)             /nix/store/5aivbypgagjccmzy4c4ngmq94104yy6w-ai-meter-keys-mint  (built: nix-store --realise of its .drv)
mint (deployed, old)          /nix/store/1in0y0gr1n3dhjhxm4k3p7qw1xnqakiz-ai-meter-keys-mint  (via /nix/store/z0nrnxp…-unit-ai-meter-keys.service)
gpu-python (built + run)      /nix/store/pz9rfpdvx7akis1x697imqqs6kvi0is5-gpu-python  → zero args: rc 2, usage on stderr
registry matrix (generated)   /nix/store/c261wrkgf927xjcd7s9wlb27qnxyrl4r-registry-matrix.md  (byte-exact after splice + fmt)
VM test                       checks.x86_64-linux.ai-meter-vm — green ×2 (43 s cold-ish, 16 s cached)
whole-tree eval               nix flake check --no-build --all-systems → "all checks passed!"
heavy-eval log                /tmp/vm.log (volatile — see §d.2)
```
