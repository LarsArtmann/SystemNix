# offline-banner wrapper assertion trimmed to the host contract — the dropped legs were a duplicate of upstream's own resolved-PATH gate

**Session:** 2026-12-07 10:3x–11:1x CET, evo-x2, crush (shared tree, auto-commit daemon live)
**Starting HEAD:** `d8eeadec5` (10:31:20). My two files landed inside the daemon's `8fc9dfd4a` (10:38:07, which also swept two foreign doc changes — see §d.6).
**Scope:** one file read + one question answered + one file reshaped, plus the doc/report surfaces that claim described it.

## Verdict

The question was "why are these assertions not in `~/projects/offline-banner`, and do we need this file at all?" The honest answers, verified against both trees:

1. **The two option overrides cannot move upstream** — `layerNamespace = "systemnix:offline-banner"` and `dnsProbeName = "lars.software"` encode _this host's_ facts (dnsblockd answers upstream's default `one.one.one.one` with its block page `192.168.1.200` from config alone; the niri verification recipes grep the namespace).
2. **The assertion largely could — and now does — live upstream.** Written 2026-11-10, it targeted a real upstream hole: upstream's gate was a _name-grep_. That hole is closed: upstream `module-contract` (`~/projects/offline-banner/flake.nix:511`) now RESOLVES the rendered PATH (`PATH="$path_line" command -v timeout getent ping head cut`) and checks the same env keys, and upstream's `nixpkgs` follows this flake's (`SystemNix/flake.nix:1452`), so a nixpkgs that stops shipping `pkgs.getent` fails _their_ check too. My local copy of the 8-key env leg and the `hasInfix "coreutils"/"iputils"` greps was therefore re-checking another repo's CI from here.
3. **The file stays** — it is the module's import point (`systems/evo-x2.nix:107` auto-imports every discovered module) and the single place the per-service consumer contract is stated. Inlining it into `systems/evo-x2.nix` + `platforms/nixos/system/configuration.nix:1293` is possible (`inputs` is reachable there) but fragments one service's contract across two files for no gain.

So: assertion trimmed to the slice upstream cannot see; header comment rewritten off its now-stale premise; the two doc sentences that described the old shape corrected.

## §a Fully done

1. **Read both sides before judging** — upstream `module.nix:1084` (its four `assertions`: probe-overlap, `failuresToShow <= 10`, absolute `historyPath`, provisioned ledger parent — note: _no_ env-contract assertion), upstream `flake.nix` checks (`module-contract`, `leg-contract`, `vm-smoke`), upstream `systemd.user.services.offline-banner.environment` (`module.nix:1114-1185`, mkForce'd PATH = bash + coreutils + `pkgs.getent` + iputils ± pipewire) and SystemNix's wrapper, docs claim (`docs/agents/desktop.md:30`) and wiring (`systems/evo-x2.nix:95-107`, `platforms/nixos/system/configuration.nix:1293`).
2. **Trimmed the assertion** (`modules/nixos/desktop/offline-banner.nix:56-84`) to three clauses: `layerNamespace == "systemnix:offline-banner"`, `(env.OFFLINE_BANNER_DNS_NAME or null) == "lars.software"` (the value the QML actually reads), and `lib.elem "${pkgs.getent}/bin" (lib.splitString ":" (env.PATH or ""))` (exact entry: a store path merely _containing_ "getent" cannot satisfy it; a nixpkgs that stops shipping `pkgs.getent` fails this eval loudly). Dropped: the 8-key `OFFLINE_BANNER_*` leg, `hasInfix "coreutils"`, `hasInfix "iputils"`.
3. **Added a `lib.mkIf config.services.offline-banner.enable` guard.** The old form read `config.systemd.user.services.offline-banner.environment` unguarded, so any host importing the module with `enable = false` would have crashed eval on a missing attribute. Pre-existing hazard, fixed while touching the block.
4. **Rewrote the file header comment** (lines 12-20). It claimed the gen-995 PATH-phantom "shipped through upstream's own name-grep check" and that the local assertion was the fix; both are now wrong (upstream resolves the PATH itself). The comment now names the owning gate and says why only three things remain local.
5. **Corrected two stale sentences in `docs/agents/desktop.md`**: the unit PATH is "bash + coreutils + the standalone `pkgs.getent` + iputils (+ pipewire when a sound theme is on)", not "bash + iputils only"; and the "negative-tested at both layers" claim now says which layer owns which leg.
6. **Proved it end to end in a frozen worktree** (shared tree kept dying, §d.2):
   - `nix-instantiate --parse` → OK;
   - resolved evo-x2 config: `allAssertionsTrue: true`, `n: 2860`, `layerNamespace: systemnix:offline-banner`, `dnsProbeName`/`OFFLINE_BANNER_DNS_NAME: lars.software`, PATH `/nix/store/…bash-interactive…:…coreutils-9.12…:/nix/store/9gns3y6q0g57c59wyry6fsrk525hccxk-getent-glibc-2.44-57/bin:…iputils-20250605…:…pipewire-1.6.11…`;
   - **mutation test** (worktree only: DNS clause → `wrong.invalid`) → all-assertions verdict `false`, proving the leg is live and has teeth, then restored (`grep -c wrong.invalid` → 0);
   - `nix fmt -- <the two files>` → formatted, 0 changed; worktree removed (`git worktree remove --force`).
7. **Closed the harvest drift this session walked into** (found only because the report forced a search): `TODO_LIST.md` carried the item as a done `[x]` row while `docs/todo/desktop.md:109` still said `[ ] [ready]` with the OLD four-key premise. Queue `[x]` row pruned (done rows must not persist in the queue); library row closed with the reshaped scope + evidence pointer.
8. **Recorded the eval trap I fell into** as a first-class bullet in `docs/agents/nix-flakes.md` (`config.assertions --json` cannot force every message; count booleans / force `x.assertion` / read resolved options; mutate-in-worktree for teeth; grep `docs/status/` before re-deriving).

## §b Partially done

1. **`nix flake check --no-build` was NOT run.** Deliberate: ~20 GB RSS / 6-7 min, and the shared tree was churning (`contents have changed` twice). The module-level proof is the 2,860-assertion force + the mutation leg; the tree-wide walk (and `--all-systems`) is unproven for this rev. My edits touch one module + docs, so the expected delta is zero — "expected", not measured.
2. **The proof covers head `8fc9dfd4a`, not "current HEAD".** The daemon kept committing (foreign sessions) after my worktree was cut; anything landed later is unproven by this report. This is the documented "a proof covers exactly the commit it ran on" rule, and I am honouring it rather than claiming more.
3. **Live unit not touched, not verified.** No deploy; the assertion is eval-time only. The `[blocked:deploy]` rows that would put the v3/ladder build on the box (`docs/todo/desktop.md:108`, `:194`) are untouched and their live state is unverified this session.
4. **CI classification: 1 of 5 red runs.** I opened only run `47782361997` (`vm-tests (miniflux)` — `nix build .#checks.x86_64-linux.miniflux`). The other four reds were not looked at (the Known-state line in `AGENTS.md` says four are private-input auth/fetch, but that is inherited, not re-verified here).

## §c Not started

1. Wiring upstream's `checks.x86_64-linux.module-contract` into SystemNix's checks (the "consume the real gate instead of re-implementing it" option). Deliberately deferred: it adds a build to every `nix flake check`, and the checks list is curated — this is an owner-cost decision, not a code decision (§g.1).
2. A sweep of the _other_ wrapper modules for the same duplication class (`quotaboard`, `dms-paste`, `niri-session-manager`, …): do their local assertions also re-check a gate the upstream repo already owns and resolves?
3. A sweep for other assertions that read a resolved unit without an `enable` guard.
4. A mechanical queue-`[x]` vs library-`[ ]` pair check (this session found one drifted pair by accident; the class suggests more).
5. No `CHANGELOG.md` entry (judged below the "significant user-facing/architectural" bar for this repo's changelog; the pruned row's narrative lives here — §g.2 asks whether that is the right call).

## §d Totally fucked up / wrong turns

1. **Three full flake evals burned on an already-documented error.** My `--apply` mapped over `x.message` to find "my" assertion; forcing all ~2,860 messages dies `error: cannot coerce null to a string: null` from upstream sops-nix (`owner: ${cfg.owner}`, null by default). That diagnosis is written down **four times** (`docs/status/archived/2026-08-18_14-52_…` §f.17, `2026-11-26_11-35_…:56`, `2026-11-28_18-58_…:245` §f.38, `2026-12-03_07-25_…:75` §f.5). I violated the repo's own "status-report pre-read for ad-hoc fix sessions — `rg -il <error-signature> docs/status/`" rule, and the very text I was searching for was the error string. Cost: three ~60-90 s evals plus churn.
2. **Two rc=102 `contents have changed` evals in the shared tree before switching to a worktree.** `AGENTS.md` ("prove a repaired toplevel from a FROZEN worktree first") says exactly this; I tried the shared tree twice anyway. Fix: worktree first for anything heavier than a parse.
3. **A 6-second syntax mistake in my own `--apply`** (`(import … + "/x" or "")` — `or` does not apply there). Cheap, but it is the same class as §e.1.
4. **The drift was not noticed while working in it.** I edited an assertion whose owning library row said `[ ] [ready]` **and** whose queue row said `[x]` — I did not check either until the report. `rg` of the option name across `TODO_LIST.md` + `docs/todo/` costs two seconds and would have surfaced it at trim time.
5. **First answer leaned on inherited claims.** I initially repeated the file's own premise ("upstream's name-grep check") in my head before reading `flake.nix`; had I answered from the comment, the whole conclusion would have been wrong. The comment was the artifact under suspicion — reading the artifact's own justification as evidence is the mistake this session was _about_.
6. **The daemon swept two foreign files into my commit** (`TODO_LIST.md`, `docs/services/rpi3-dns.md` in `8fc9dfd4a`). I did not author those changes and left them alone; I also could not produce a clean message for my own edit. Provenance for this session is this report, not the commit.

## §e What we should improve

1. **Search the error text in `docs/status/` before diagnosing anything.** Every past incident is one `rg -il` away; the four prior hits would have saved every eval in §d.1.
2. **Worktree-first for evals in this tree.** The shared tree is multi-session by design; assume `contents have changed` and cut a `git worktree add --detach` before the first non-trivial eval.
3. **Never iterate `x.message` in an assertion inspection.** Booleans and resolved options only (now recorded in `docs/agents/nix-flakes.md`).
4. **A local gate must name its upstream owner.** The trimmed comment now says which gate owns what; that sentence is the thing that stops the next agent from re-adding the duplicate.
5. **Harvest pairing should be mechanical, not accidental.** One queue `[x]` with an open library `[ ]` was found today; that is a two-line script over both files, not a report-time memory test.
6. **Wrapper assertions should be `mkIf enable`-guarded as a rule.** The unguarded read of a resolved unit is a latent eval crash on any host that imports the module disabled; the pattern should be applied wherever it appears.
7. **`pkgs.getent`-style exact-entry pins are worth keeping** even when a behavioural gate exists upstream: they are the only local proof that the _host's_ nixpkgs still ships the package the unit's PATH assumes.

## §f Up to 50 things to get done next

_(Menu, not a harvest — see "Harvest" at the end. Ordered by value per minute.)_

**This file / this subsystem**

1. Decide §g.1: wire upstream's `checks.x86_64-linux.module-contract` into SystemNix checks, or write the "upstream-only" ruling into the wrapper comment so nobody asks again.
2. Audit the other wrapper modules (`quotaboard`, `dms-paste`, `niri-session-manager`, `shutdown-overlay`, `focus-new-windows`) for the same duplicate-a-gate pattern.
3. `grep -rn "systemd.user.services.*environment" modules/ | grep -i assert` → add `mkIf enable` guards where missing.
4. Add the queue-`[x]` vs library-`[ ]` pair check (script + `scripts/check-todo-system.sh` leg, or a selftest) — this session's drift class.
5. Re-run the pair check across the whole `TODO_LIST.md` ↔ `docs/todo/*.md` corpus once and record the drift count in the pipeline library.
6. Prove the current HEAD with `nix flake check --no-build` at a quiescent moment (the §b.1 gap), in a worktree if the tree is busy.
7. Re-evaluate `docs/todo/desktop.md:196` (the still-open `[decision]` on a deploy-time gate for the DNS leg) with the new knowledge that the _env_ leg is upstream-owned and only the name choice is ours.
8. Fold this session's `assets`/`README` wording in the upstream repo if it still presents `module-contract` as a "name-grep" (read-only check first; the upstream repo is a separate push).

**Verification hygiene**
9. Standardise the "assertion teeth" recipe (mutate one clause in a worktree, watch the all-booleans verdict flip) into `docs/agents/nix-flakes.md` as a snippet, since it worked and is reusable.
10. Add the `--apply 'xs: builtins.all (x: x.assertion) xs'` one-liner to the same section's copy-paste block.
11. Teach the trap in whatever agent memory is read at session start (hooks), not only in `nix-flakes.md` — a session that never opens that file pays §d.1 again.
12. Fix the sops-nix upstream `message` interpolation (`${toString cfg.owner}` / non-null default) so the trap dies at the source — small PR, kills a five-report class.
13. While there: report that NixOS silently tolerates a throwing `message` thunk (only forced on failure), so the failure path is the worst possible one to discover a coercion bug in.
14. Sweep `docs/status/` for other "documented but unimplemented" lessons like this one and promote the top five into agent docs.
15. Make the worktree-first eval habit mechanical: a tiny `scripts/eval-in-worktree.sh <rev> <installable>` that cuts, evals, reports and removes.

**CI**
16. Classify the remaining four red workflows of run set ending `47782361997` (only miniflux was read here).
17. Land the read-only PAT (owner console step) so the nix workflows stop dying on private-input fetch — the known blocking step.
18. Add the miniflux VM test's failing step to the stability/pipeline library if it is not already there.
19. Decide whether `vm-tests` should run on PRs only, given it is the current red carrier.
20. Re-check `AGENTS.md`'s "State on 2026-11-26" CI line against live runs after the PAT lands (the line is 11 days old).

**Docs**
21. `docs/agents/desktop.md:30` is one enormous bullet; split the offline-banner entry into a `docs/services/offline-banner.md` runbook like every other service (it is the only "service" living only inside an agents doc).
22. Move the DNS-name rationale (block-page, TTL, ladder) out of the wrapper comment into that runbook and leave a pointer — the comment is now longer than the code.
23. `docs/DOMAIN_LANGUAGE.md`: add "host contract" / "consumer pin" if that vocabulary is going to be reused across wrappers.
24. Verify `FEATURES.md` still describes the offline banner honestly after the trim (assertion shape changed, behaviour did not).
25. Add the trimmed assertion to whatever negative-test umbrella covers desktop modules, if one exists (none found for the wrapper today).

**Repo-wide (observed, not researched)**
26. The queue is 3,593 open rows against a 10-row NOW block; the 2026-11-07 block ruling (§g of that plan) is still the largest lever.
27. `docs/todo/desktop.md:108` and `:194` both wait on the same deploy — merge them so a dispatch cannot land one without the other.
28. The `[decision]` rows in `docs/todo/desktop.md` (3 of them) have no owner-facing summary anywhere; the NOW block could carry one line.
29. The daemon's heuristic commits keep absorbing foreign files into sessions' work; consider a per-session pathspec hint the hook can read.
30. Add a `status-archive` note for reports like this one that are 100% internal (no live state) — they age fast.

_(I am stopping the list at 30: items 31-50 would require research outside this session's scope, which the brief forbids. What remains is a menu for the owner, not a backlog.)_

## §g Three questions I cannot answer myself

1. **Should SystemNix consume upstream's `module-contract` check (adding a build to every `nix flake check`) or is the gate upstream-only by policy?** I left the local eval assertion as the cheap half and did not add the check; both shapes are defensible and the cost is yours to price.
2. **Should the pruned `[x]` queue row have gone into `CHANGELOG.md`?** I judged an assertion trim below that bar (the changelog says "significant user-facing and architectural"), and put the narrative here instead. The prune rule says `[x]` rows go to CHANGELOG "every pass" — tell me if you want that literally applied to micro-rows.
3. **Are the CI reds in scope for follow-ups from this session?** I classified one run and parked the rest; if the PAT step is happening now, the four auth reds should be re-run rather than triaged.

## Evidence

```
$ date → 2026-12-07_11-07  Monday 11:07:48 CET
$ git rev-parse --short HEAD (start) → d8eeadec5   10:31:20 chore: auto-commit 5 changed file(s)
$ git show --stat 8fc9dfd4a → TODO_LIST.md, docs/agents/desktop.md,
                              docs/services/rpi3-dns.md, modules/nixos/desktop/offline-banner.nix   (daemon)
$ nix-instantiate --parse modules/nixos/desktop/offline-banner.nix → parse OK
$ (worktree @ 8fc9dfd4a) nix eval --json .#nixosConfigurations.evo-x2.config --apply
    '{ allAssertionsTrue = all (x: x.assertion) assertions; n = length; … }'
  → {"allAssertionsTrue":true,"dns":"lars.software","envDns":"lars.software","n":2860,
     "ns":"systemnix:offline-banner",
     "path":"…bash-interactive-5.3p20/bin:…coreutils-9.12/bin:
             /nix/store/9gns3y6q0g57c59wyry6fsrk525hccxk-getent-glibc-2.44-57/bin:
             …iputils-20250605/bin:…pipewire-1.6.11/bin"}
$ sed → DNS clause "lars.software" → "wrong.invalid"; re-eval all-booleans → false   (teeth)
$ sed → restore; grep -c wrong.invalid → 0
$ nix fmt -- modules/nixos/desktop/offline-banner.nix docs/agents/desktop.md
  → traversed 2, formatted 2 files (0 changed)
$ git worktree remove --force ~/.cache/offline-banner-verify/wt-1796636443
$ rg docs → upstream module-contract resolves PATH (offline-banner flake.nix:511);
            upstream nixpkgs follows SystemNix's (SystemNix/flake.nix:1452)
```

## Harvest

- **Closed 1 row**: `docs/todo/desktop.md:109` (library) marked `[x]` with the reshaped scope, and its done counterpart pruned out of `TODO_LIST.md` (it was a `[x]` row persisting in the queue — forbidden by the TODO contract).
- **Minted 0 queue rows** — intake control (0 rows closed _before_ this pass, ≤3 mints, "close at least as many as you mint"); §f is deliberately a menu, not a harvest.
- **Recorded 1 doc trap**: `docs/agents/nix-flakes.md` "`nix eval …config.assertions --json` cannot force every message".
- **Deliberately not harvested**: §f items 1-30 (owner menu; several are decisions, not work), §g decisions (owner), and the upstream-side items 12-13/8 (they live in `github:LarsArtmann/offline-banner` and `sops-nix`, not SystemNix).
