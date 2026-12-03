# Contributing to SystemNix

Cross-platform Nix configuration managing macOS (nix-darwin) and NixOS via a single flake.

## Quick Start

```bash
nix flake check --no-build   # Syntax check before committing
nix eval .#nixosConfigurations.evo-x2.config.system.build.toplevel  # Quick eval
nix run .#deploy             # Apply config (auto-detects platform via deploy.sh)
nix fmt                      # Auto-format all Nix files
scripts/health-check.sh      # System health check
nix run .#pre-deploy-check   # Catch boot-breaking issues before switch
```

**Note:** SystemNix used a `justfile` in the past. It has been removed; use the Nix flake apps and scripts above instead.

## Architecture

```
SystemNix/
├── flake.nix                    # Entry point (flake-parts)
├── modules/nixos/services/     # 35 NixOS service modules (flake-parts, auto-discovered)
├── modules/nixos/desktop/      # 6 desktop-environment modules (flake-parts, auto-discovered)
├── pkgs/                        # Custom package derivations + dms-plugins/
├── overlays/                    # Shared + Linux-only overlays
├── lib/                         # 10 helper files (harden, ports, systemd defaults, ...)
├── platforms/
│   ├── common/                  # Shared config (~80%), imported by both platforms
│   ├── darwin/                  # macOS (nix-darwin, user: larsartmann)
│   └── nixos/                   # NixOS (user: lars)
├── scripts/                     # 36 operational scripts (shell + Python)
└── docs/                        # Architecture decisions, status reports, runbooks
```

## Code Style

### Nix

- **2-space indentation** (enforced by alejandra)
- **Unused parameters**: Use `_:` when a function takes no arguments (satisfies both deadnix and statix)
- **Legitimate inputs**: Keep `{inputs, ...}:` when the module actually uses `inputs` (e.g., hermes.nix, signoz.nix)
- **Module options**: Every `mkOption` must have a `description` field
- **No inline secrets**: Use sops-nix for all sensitive values

### Go (custom packages in `pkgs/`)

- **Tab indentation** (per .editorconfig)
- Follow standard Go conventions

### General

- **LF line endings**, UTF-8, final newline enforced
- **Python**: 4-space indent
- **Shell scripts**: `set -euo pipefail`, use `lib.sh` helpers. Lint with `scripts/shellcheck.sh <file>...` (locked-nixpkgs shellcheck; default bar = warning). Shellcheck is NOT on the interactive PATH — availability comes from the repo, never `$PATH` — and pre-commit only covers STAGED files (daemon commits skip the leg entirely). **Severity trap**: scripts packaged by flake apps (`writeShellApplication`) are linted by their builder at DEFAULT severity (style), so an info-level finding (e.g. SC1091 on an extracted lib source) blocks every deploy while the wrapper's warning bar stays green — lint any mkApp-packaged script with `scripts/shellcheck.sh --severity=style <file>` before trusting the edit (2026-10-04: the cv-oidc-gate extraction shipped `bash -n`-only and blocked the deploy build on SC1091, invisible at the warning bar)

## Pre-commit Hooks

Wired via `core.hooksPath = .githooks` — plain shell scripts, NOT the python
pre-commit framework. Every leg must pass before the commit lands; the fast
guards are milliseconds each. The hook scripts themselves are linted: the
staged-path shellcheck leg covers `.githooks/*`, and CI's shellcheck job
arbitrates `scripts/*.sh .githooks/*` at error level.

commit-msg (`.githooks/commit-msg`):

| Leg         | Purpose                                                   |
| ----------- | --------------------------------------------------------- |
| subject cap | Reject commit subjects > 72 chars (merge subjects exempt) |

pre-commit (`.githooks/pre-commit`) — fast guards, then staged-file linters:

| Leg                 | Purpose                                                                 |
| ------------------- | ----------------------------------------------------------------------- |
| tarball-nixpkgs     | flake.lock nixpkgs must stay `github`-type (registry rewrite guard)     |
| gatus-pat-lint      | No regex-only chars (`?`/`+`) in Gatus `pat()` patterns                 |
| templ-committed     | Tracked `.templ` needs a tracked `*_templ.go` sibling                   |
| nullglob-audit      | No unquoted command-vars in runCommand bodies (phantom-green class)     |
| textfile-tmp-audit  | Collectors use unique mktemp + CAP_FOWNER; no `/run/secrets-rendered`   |
| serviceconfig-merge | No shallow `//` on serviceConfig (selftesting)                          |
| push-protection     | No GitHub push-protection-shaped token literals                         |
| todo-system         | Queue rows need titles; library links resolve (selftesting)             |
| blob-scan guard     | Hooks/scripts must not scan AI-model blob trees                         |
| dangling-md guard   | Moved/deleted markdown leaves no live references                        |
| unknown-author      | Commit identity must resolve (no silent fallback)                       |
| gotoolchain guard   | No `GOTOOLCHAIN=auto` in .nix (selftested predicate)                    |
| nix-parse           | Staged .nix must parse (`nix-instantiate --parse`, sub-second per file) |
| gitleaks            | Secret scan over the STAGED TREE (CI owns full history)                 |
| trailing-whitespace | Strip trailing spaces on staged files                                   |
| deadnix             | Dead Nix code on staged files                                           |
| statix              | Nix antipatterns on staged files                                        |
| treefmt             | The repo formatter on staged .nix (CI arbitrates `nix fmt -- --ci`)     |
| shellcheck          | Staged `.sh` + `.githooks/*` at warning level                           |
| nix flake check     | Eval-only, all systems; docs-only staged diffs skip the leg             |

(ruff was removed 2026-10-15 with the zero-Python milestone — no staged `.py`
exists to lint; the lint-static.nix python3-usage guard covers a regression.)

Standing selftests (flake checks, run on every `nix flake check`):
`scripts/test-gotoolchain-guard.sh`, `scripts/test-precommit-shellcheck.sh`,
`scripts/test-precommit-nix-parse.sh`, `scripts/test-precommit-eval-skip.sh`,
`scripts/test-commit-msg-hook.sh`.

### Auto-fix Commands

```bash
nix fmt                              # Format all Nix files with alejandra
statix fix .                         # Auto-fix linting issues
deadnix --fail --no-lambda-pattern-names .  # Check for dead code
```

## Adding Any New `.nix` File

Create the file AND its `import` in one batch (2026-12-02). The auto-commit daemon sweeps an untracked `.nix` file within minutes, `pkgs/nix-import-lint` then fails the tree check (NIL001, an orphan file), and the pre-commit leg refuses every hand-made commit that carries one. A file that nothing may import carries an `intentional-orphan` declaration (`# nix-import-lint: intentional-orphan` with `reason:`, `lift:`, `since:`); see `pkgs/nix-import-lint/README.md`.

## Adding a New NixOS Service

Services are self-contained flake-parts modules in `modules/nixos/services/` (or `modules/nixos/desktop/` for desktop environment config):

1. Create `modules/nixos/services/<name>.nix` as a flake-parts module. The filename becomes the module name, so it must be unique across both `services/` and `desktop/`.
2. Import helpers via `import ../../../lib/default.nix lib` (required for standalone `nix flake check`).
3. Enable in `platforms/nixos/system/configuration.nix`.
4. Add a Caddy vHost in `modules/nixos/services/caddy.nix` if the service is web-facing.
5. Add a Gatus health check in `modules/nixos/services/gatus-config.nix`.
6. Add a Homepage tile in `modules/nixos/services/homepage.nix` if user-facing.
7. See `docs/agents/integration-registry.md` for the full service-adding checklist and non-obvious gotchas.
8. If the unit declares an `ExecStartPre`/`ExecStartPost` gate script, DRY-FIRE it before deploy: render via `nix eval --json .#nixosConfigurations.<host>.config.systemd.services.<unit>.serviceConfig.ExecStartPre`, de-escape (`$$`→`$`), execute standalone, assert pass and timeout behavior. Full procedure: [docs/agents/systemd.md](./agents/systemd.md) (2026-10-12 crm OIDC gate — two v1 defects, one deploy cycle wasted).

Module template:

```nix
_: {
  flake.nixosModules.my-service = {
    config,
    lib,
    pkgs,
    ...
  }:
  let
    inherit (import ../../../lib/default.nix lib) harden serviceDefaults onFailure ports;
    cfg = config.services.my-service;
  in
  {
    options.services.my-service = {
      enable = lib.mkEnableOption "My Service";
      port = lib.mkOption {
        type = lib.types.port;
        default = 8080;
        description = "Port for the service";
      };
    };

    config = lib.mkIf cfg.enable {
      systemd.services.my-service = {
        wantedBy = [ "multi-user.target" ];
        serviceConfig =
          harden {
            MemoryMax = "512M";
          }
          // serviceDefaults {}
          // {
            ExecStart = "${pkgs.my-service}/bin/my-service --port ${toString cfg.port}";
          };
      };
    };
  };
}
```

## Shared Configuration

Place cross-platform config in `platforms/common/`. Both platforms import `common/home-base.nix`, which pulls in program modules from `common/programs/`.

Platform differences use:

```nix
if pkgs.stdenv.isLinux then "..." else "..."
```

Only override in platform dirs for things that genuinely differ.

## Deploy-intent convention (concurrent agent loops)

Multiple agent sessions deploy the same box. Two same-day storms (2026-10-16)
made this a rule. Before ANY `nix run .#deploy`:

1. **Intent lock** — write `/tmp/systemnix-deploy-intent` containing
   `session-id + PID + ISO timestamp`, and check it first: if another
   live intent exists (mtime < 30 min, PID still running), WAIT — do not
   race the switch. Delete the file when the switch completes (boot or
   failure).
2. **Jitter** — sleep a random 0-90 s before starting the build. Two
   sessions passing step 1 in the same second must not enter the nix
   daemon together; scale the upper bound up (2-5 min) after any
   PSI-gate refusal within the last hour.
3. **Pressure gate** — `/proc/pressure/io` `some avg10 >= 60` = NOT a
   lull: defer and re-check later (the running nix shim hard-blocks at 80
   until the shim removal deploys). Deploying into an IO storm produces
   the 2026-10-16 signature: 58 s ClickHouse queries, phantom-metric
   pre-deploy failures, multi-hour build windows.
4. **Quiet-tree precondition** — `git status --short` must show no
   files you did not author, and `git log --since='10 minutes ago'`
   must be empty (a daemon commit mid-eval invalidates the §11 FOD
   preview's tree pin).

The tooling (intent-lock helper + jitter wrapper) is queued in
docs/todo/pipeline.md; until it lands, steps 1-4 are manual discipline.

## Concurrent-edit discipline (shared tree, 2026-10-17 tile-logos harvest)

The deploy-intent convention covers SWITCHES; these rules cover FILE EDITS,
where a half-landed change breaks every parallel session's eval. For the
PLAN-EXECUTION twin class (two instances of one conversation running the same
plan file), AGENTS.md Session Discipline "Plan-execution tombstone" +
`scripts/plan-marker.sh` cover it — write the EXECUTING marker before the
first edit of any `docs/planning/` plan:

1. **Declaration before consumer.** When a change spans "declare an option /
   field" + "use it" (e.g. the `icon` tile option and the module reading
   it), land the DECLARATION side first — one session's half-landed
   consumer-before-declaration edit broke a parallel session's
   `nix flake check` mid-run on 2026-10-17. If both halves are in one file,
   stage them as one edit; across files, edit the declaring file first.
2. **Capability-vs-data merge checklist.** When adopting or merging a
   module, check every VALUE the old config carried against the FEATURES the
   new one implements — a merge that carries the data but drops the feature
   is a bug with a paper trail (the 2026-09-18 homepage → PapDashboard merge
   shipped `icon` values with a "accepted but ignored" comment and left the
   dashboard monogram-only for a month). Before deleting a "we don't
   support X" comment, grep who still sets X.
3. **Never kill by broad pattern.** `pkill -f <substring>` matches the
   PRODUCTION unit's ExecStart too (2026-10-17: `pkill -f papdashboard-`
   targeted the live unit; it failed only because the unit is root-owned —
   a user-owned service would have died). Kill by explicit PID resolved
   from `ss -ltnp` / `pgrep -af`, and only after reading the full command
   line of what you are about to signal.
4. **Re-read before every edit.** The daemon and parallel sessions commit
   continuously; a file modified since your last read is a race signal, not
   a stale-cache annoyance. The edit tools enforce this — let them.
5. **Docs-file ownership (content-pin discipline; specimens 2026-10-18 d4 +
   the 05-23 report's own §e.4).** Prose docs are the clobber class: a
   parallel session rewriting a doc from its stale copy silently deletes
   your edits. Before editing a doc: `git log -1 --format='%h %cr' -- <file>`
   - re-read the live file (never work from a remembered copy). After
     editing, BEFORE the commit window closes: `grep -c '<inserted marker>'
   <file>` — count 0 means clobbered. Recovery: re-apply ATOMICALLY (one
     python/sed pass asserting the marker lands exactly once), then commit
     immediately — never leave an edited doc uncommitted across another
     session's doc sweep.
6. **A negative test runs as ONE atomic command, and a resumed session
   re-pins every repo it touches** (2026-12-03, GLM-5.4 record session).
   A neuter-eval-restore cycle written as separate tool calls leaves the
   shared tree carrying the neutered state whenever a call is interrupted
   (auto-background, a context reset): put copy, mutate, evaluate, restore
   and the restore PROOF (`cmp` with the pre-edit copy) in one shell
   command with `trap ... EXIT` doing the restore. After any pause, before
   the next write: `git rev-parse --short HEAD` + `git status --short` in
   EVERY repo on the path (here and upstream inputs), `git log` since your
   last pin, and re-read each target file - the pause cost this session a
   stale premise twice in one repo (HEAD moved 5f11290 -> 348c6d7 -> 9bfa060
   -> 3c3e842 while the work sat in a detached worktree, and two doc
   rewrites had to be 3-way merged).

## Verification

```bash
nix flake check --no-build                      # Fast syntax-only check (forces ALL assertions)
nix fmt --no-update-lock-file -- --ci           # Formatting gate (never plain `nix fmt` — re-locks inputs)
nix build .#checks.x86_64-linux.<test-name> --no-link --print-out-paths  # Build+run ONE negative test
nix run .#pre-deploy-check     # Pre-deploy validation
nix run .#post-deploy-check    # Post-deploy smoke test
scripts/health-check.sh        # System health check
scripts/verify-deployment.sh   # Deployment readiness validator
```

### Verification conventions (2026-09-15, window-closeout harvest)

**Deploy verdicts: read them from the source, never from memory (2026-09-28, SUPERB F14.3).** Every deploy's outcome lives in exactly two places: `journalctl -t systemnix-deploy-tail` (tagged lines, fastest) and `/var/log/systemnix-deploys/<timestamp>.log` (world-readable full log). Exit-code semantics: **0** = clean switch + smoke green; **3** = post-deploy smoke regression (`grep -E '❌|FAIL' <log>` names the legs); **12** = PRE-deploy pressure-gate refusal (the switch never ran — check `journalctl -u memory-emergency-guard` for the trip window before re-trying; a refused deploy is not a code regression). The smoke's per-service verdict contract is documented in `scripts/post-deploy-check.sh` (e.g. Browser History `/health` 503 = agent-freshness decay = WARN, not FAIL; FastFlowLM unreachable while the guard holds the socket down = FAIL by design until O2 policy lands).

**Store-GC eviction trap (2026-09-28 23:30, live):** a store GC evicted nested input source trees, and `nix flake check`/pre-commit/deploy now fail with `error: path '…-…-source' is not valid` — a DIFFERENT path per run (observed: the nixpkgs source behind the go build-support import, and the hermes `…-python-source` IFD output). This is NOT a code regression. `nix flake prefetch github:NixOS/nixpkgs/<locked-rev>` repairs the direct fetch but NOT the double-hash nested-input wrappers; the documented repair is re-locking the affected inputs with `--refresh` — which BUMPS floating inputs (nixpkgs is on `nixos-unstable`), so it is a dependency decision for the repo owner, not a mechanical fix. Whoever runs the next deploy: expect this error class first; name this note instead of re-diagnosing.

**The 3-step probe — every "verified" claim names its depth.** A claim that something works is one of exactly three levels; record which steps ran and never skip silently:

1. **Code exists** — the fix/config is present in the tracked tree.
2. **Regression test executed** — the check/VM test was BUILT AND RUN against the change in this session (a passing eval-cache hit on an unchanged store path is NOT execution — a negative-test derivation always has the same store path; hand-probe new cases via `extendModules` once).
3. **Deployed-generation parity** — the DEPLOYED system actually carries the change (`readlink /run/current-system`, `grep` the rendered unit/config, the live metric).

Write "VM-tested" only for step 2, "deployed + verified live" only for step 3. The 2026-09-15 Zone 6 closeout needed all three re-proven because the original run claimed step 2 from a parallel session's build without fresh evidence.

**`nix flake check` does NOT evaluate host configs (2026-11-09; the discovery premise — the lock-float gate — was retired 2026-11-11, which makes the property MORE load-bearing, not less).** `nix flake check --no-build` evaluates `checks` (and their eval-guard surface) — it does NOT evaluate `nixosConfigurations.evo-x2`. With the lock-float gate gone there is NO eval path that inspects lock state at all: a green `flake check` says nothing about whether a freshly-floated lock evals or builds. After ANY float, prove the hosts you deploy: `nix eval --raw .#nixosConfigurations.evo-x2.config.system.build.toplevel.drvPath` for eval, then the deploy's own toplevel build. Do not treat a green `flake check` as corroboration — it structurally cannot show this class.

**Float diagnosis is a lock git-log diff, not a lock reading (2026-11-09; registry-diff wording retired with the gate 2026-11-11).** "The lock drifted" is not a finding — the finding is WHICH inputs moved, WHO moved them (`git log -p flake.lock`; there is no registry to cross-check since the 2026-11-11 retirement), and whether the moved revs BUILD — nothing forces that anymore, so build a floated rev before building a deploy on it. An unproven float surfaces on the FIRST FOD that breaks (2026-11-09 22:xx live: cv at 2a8ec62 carries an upstream templ vendor pin with a placeholder `sha256-AAAA…`); fix upstream-first or revert the input's lock rev. Never "help" a parallel session's mid-float by reverting it under them — flag it and let the session finish.

**Git-state claims carry the verification transcript at write time.** Any status-report/commit-message/TODO claim about git state (ancestry, reachability, rewrite landing, "rebase done") MUST include the commands AND their output from the same session — e.g. `git merge-base --is-ancestor <new> HEAD && echo OK`, `git log --all --grep=<text>`, `git for-each-ref | grep <old-sha>`. The 2026-09-14 "rewrite landed" claim (false) cost a full reviewer loop because it asserted an exit code instead of transcript evidence. Re-run all three checks after ANY later rebase onto origin history — an unpushed rewrite lineage is silently abandoned by rebasing.

**Cite REACHABLE SHAs; annotate dangling ones.** Cite `message + date + short-rev` where possible, and verify reachability before citing: `git merge-base --is-ancestor <sha> HEAD`. If you must cite a dangling SHA (pre-rewrite work), annotate the citation with its reachable counterpart (found via reflog: `git reflog | grep <subject-fragment>`) at first discovery, not at review time. Unpushed work on this box rewrites frequently (auto-commit daemon + rebases) — a bare dangling SHA in a task description forces every verification session to redo the archaeology.

**Re-dispatch verification protocol (2026-09-25, task-queue harvest).** When a dispatched queue item arrives already done (re-fire class — the queue re-fired 4 task IDs 7 times in the 2026-09-23/24 window), do NOT blindly redo and do NOT blindly skip. Execute five steps and record the outcome in the run's report:

**Pre-implement daemon-commit probe (2026-10-19 clause, the af13f5aa3/902911b94 twin cases).** Before implementing anything, intersect `git log --since 1 day --name-only` with the batch's expected files — an implementation that pre-landed via a heuristic daemon commit reframes the dispatch as verify+close from minute one. Probe order: (1) footer grep (step 1 below), (2) tree state (`git status --short`), (3) the daemon-commit name-only scan; only then implement whatever the intersection leaves genuinely missing.

1. **Verify footers + queue-surface closure** — the landed work's commits exist under the exact `Task-Queue-ID:` footer (`git log --format=%B`), and BOTH queue surfaces (`TODO_LIST.md` one-liner + the `docs/todo/<domain>.md` library entry) are `[x]` with no drift between them (house rule: the pair moves together).
2. **Spot-check ONE load-bearing claim of the landed work live** — re-run a command, re-read a file, re-verify a chain, independently of the prior run's report. Bookkeeping checks (footers, `[x]` marks) are not execution; without this step a MISDIAGNOSIS-class verdict ships unverified. A verification probe that cannot fail loudly is not a probe — never stderr-suppress one (`2>/dev/null`) and make its success condition explicit (2026-09-27 clause, after a re-fire ran `git log -1 <foreign-repo> 2>/dev/null`, produced nothing, and moved on). **A NO-OP close carries the same live-verify duty (2026-10-09 clause): "nothing to do" is still a claim about the world — probe the watched metric/state live before writing it; history evidence alone (commit grep) cannot see post-landing drift.** The 2026-10-09 no-op nearly closed on `git log` only until a live `df /data` re-check confirmed the figures, and the 13th /data fire caught +76G drift the bookkeeping would have stamped "no drift". **Claims about LIVE/HOST state demand a probe OF that state (2026-10-10 clause)** — "deploy-gated", "service running", "symlink resolved", "timer fired" are host facts: prove them with `ls`/`findmnt`/`readlink`/`busctl`/journal reads, never from tree inference — a tree re-read is evidence about the REPO. (The 2026-10-10 npm re-fire asserted "still deploy-gated" from inference while the 01:51 deploy train had activated HM hours prior.) **Mount-state claims demand a kernel mount-table probe (2026-10-08 clause):** a subvol-mounted path (the hot-tier shadow-split class) is re-provable agent-side WITHOUT root via `findmnt -o TARGET,SOURCE,FSTYPE,FSROOT <path>` or a `/proc/self/mounts` grep for the subvol fsroot — an `ls`/`stat` on a 0700 service dir EPERMs and proves nothing; the bak-subvol re-fire carried its mount claim forward from a prior fire instead of re-proving it (pipeline row: mount-state probe).
3. **Sweep the Source report's §f for un-landed follow-ups** — a `[x]` mark covers only the item's own scope, never the Source report's follow-up obligations. The 2026-09-25 00-39 re-fire found 5 un-landed follow-ups behind a closed `[x]`; under the self-harvest convention (AGENTS.md "TODO System" Rules) a clean sweep is the expected state, and a dirty one is itself a finding — harvest it at authoring time, do not just report it. The verification record STATES the sweep's scope — item-derived obligations vs full-table (2026-09-27 clause; the 08-21 re-fire stated its item-scope boundary ad hoc — the next auditor must not re-litigate it). **Adversarial cross-check (2026-10-02 clause, added after fire-3's 2 misses and fire-4's 3 misses were each caught only by the NEXT fire's luck):** explicitly DIFF the PRIOR fire's own §f list against what that fire actually harvested (its report's §f items vs the queue/library entries citing that report) — a fire that self-harvests incompletely still writes a "§f sweep CLEAN" claim, and only the explicit diff catches the gap by construction instead of by luck.
4. **Land SOMETHING footer-bearing** — a verification-only dispatch still commits with the `Task-Queue-ID:` footer (a `docs/status/` report, or re-run evidence appended to the touched doc), so the dispatch is attributable in `git log` and the queue's footer-based completion derivation sees it. Bake the footer into the commit command itself (`git commit -m "$(cat <<'EOF' … Task-Queue-ID: <id> … EOF
)"` heredoc form), never as a follow-up `-m` you might forget — fire #4's first commit omitted the footer and was only caught by post-commit grep + amend (2026-10-08 clause). A daemon-swept landing carries NO footer by construction (heuristic commits bypass the author): a footer-owed dispatch whose work rode a daemon commit must land its OWN footer-bearing evidence commit (report or doc edit) — the queue derivation greps footers, and a footer-invisible fire re-fires.
5. **Re-stamp stale BLOCKED reasons** — if the re-dispatch finds the item's BLOCKED reason describing a state the tree has since moved past (deploy landed, gate re-verified, file replaced), update the reason text on BOTH queue surfaces in the same pass — the 2026-09-30 11:39 run found the boot-mirror row's BLOCKED reason describing pre-landing state a full day after the deploy landed.

Steps 2-3 separate a useful re-fire from dead queue churn. If every step is clean, the original run's verdict STANDS — record "verified, verdict unchanged" instead of re-deriving it. Cross-project variant (the protocol generalizes beyond this repo): crush-config `references/lessons.md`.

**Retire in the diagnosing session (2026-10-08 clause).** A re-dispatch that verifies "impossible for ANY agent session" (sudo-only remainder, owner-only ceremony, harness-owned surface) retires the item THERE — retag non-harvestable (`[blocked:user]` etc.) on both queue surfaces in that same pass. NEVER queue a `[ready]` row to perform the retirement later: the retirement row itself sits behind the harvest gate, and fires #4–#5 of the tmp-reclaim item dispatched anyway, after the diagnosis had already named the queue bug. Diagnosis IS the retirement authority.

**Partially-landed branch (2026-10-08 clause).** When the prior dispatch landed only PART of the item, do NOT tick — leave the row unchecked with a BLOCKED note citing the landed evidence and the outstanding gate; a bare tick on a half-landed item is a false completion claim. The tick lands only when the remaining gate clears (deploy lands, owner acts, calm window arrives) — re-dispatch at that point is a fast verify-and-tick, not a redo.

Foreign-repo landings annotate closure narratives as SOURCE-LEVEL delivery (2026-09-27 clause): work landed in a consumed repo (crush-config, library repos) is delivered when committed THERE — the installed copy (read-only nix-store symlinks rendered by HM activation) rides the next input bump + owner deploy. Never write "ships to every host" for a source-only landing: re-fire-2 proved the gap live (lesson source-landed crush-config `8fbc677` while the SystemNix lock still pinned `031c7c48`; the installed `~/.config/crush/references/lessons.md` had zero `re-dispatch` matches).

**Status-report filenames are MEASURED, never guessed (2026-09-27 clause, fire-3 harvest).** Derive the filename timestamp by running `date +%Y-%m-%d_%H-%M` immediately before creating the file — never reconstruct it from context or memory (fire-3 shipped `2026-09-27_09-12_…` while its commit landed 08:56:06, a 16-minute lie in the timestamped audit trail). Before creating ANY `docs/status/` report, list the existing reports for the task ID first (`ls docs/status/ | grep 'task-<ID>'`): the write tool silently overwrites, so a same-name report from a parallel session would be clobbered with zero warning. On a collision, bump the minutes — never overwrite. Convention, not tooling — a guard script was considered and deliberately skipped as overkill.

**Verify-gate triage runbook (2026-09-28, task-queue harvest).** A verify failure landing across MULTIPLE unrelated tasks is a gate problem, not a task problem — probe in order, and only suspect the dispatched work after every environmental step is clean:

1. **`/run/binfmt` exists** — `ls /run/binfmt`; if missing, every sandboxed nix build dies `getting attributes of path "/run/binfmt"` (the 2026-09-24 boot-cycle class). Heal: `sudo systemd-tmpfiles --create --remove --exclude-prefix=/dev && bash scripts/heal-breadcrumb.sh "/run/binfmt restored via systemd-tmpfiles"` (breadcrumb per the convention below), and probe whether the DURABLE fix has landed (boot ordering + `boot.binfmt.preferStaticEmulators`) before retrying — a boot-ephemeral heal re-dies at the next reboot.
2. **Clean-HEAD flake check** — re-run the failing gate at a clean worktree of pre-change HEAD (`git worktree add /tmp/baseline <pre-change-rev>`) to separate PRE-EXISTING (gate-dead, not the task's fault) from INTRODUCED (counts against the task).
3. **nix-daemon restart** — the daemon's in-memory fetch cache can serve STALE source trees for an already-locked rev (`sudo systemctl restart nix-daemon`; the stale-fetch class).
4. **IO pressure vs the verify budget** — the queue's verify gate budget is ~30 min (measured 2026-09-25); a cold eval cache under an IO storm exceeds it. Check `node_psi_io_some_avg60` / disk busy and retry from a warm cache when pressure drains. Note gate-slow classification is deadline-killed-with-progress (exit 0, evaluation advancing) — retry, not task failure.

Only if all four probe clean does the failure count as INTRODUCED (the only shape that burns task attempts — see the classification row in `docs/todo/pipeline.md`).

**Heal-attribution breadcrumb convention (2026-09-28, task queue).** Any MANUAL system heal — `systemd-tmpfiles --create`, a `nix-daemon` restart, a manual socket/service start, any other hand-run recovery — leaves ONE breadcrumb so forensics can attribute the recovery: `bash scripts/heal-breadcrumb.sh "<what was healed> <how>"` (one `logger -t systemnix-heal` journal line + one stamp in `~/.local/state/systemnix-heals.log`; works unprivileged; never put secret VALUES in the text). Deploys already breadcrumb implicitly (profile trail + deploy.sh journal lines) and module-managed heals are journaled by their own units — this covers only the hand-run gap. Probe: `journalctl -t systemnix-heal`. Motivation: the 2026-09-25 05:32 `/run/binfmt` heal was verified real but its actor was UNKNOWABLE (owner manual heal vs parallel session vs nix-daemon-restart side effect), hanging two task attempts and the gate-row annotations on an unattributed recovery.

**Agent-safe verification verbs for deployed-state claims (2026-09-29 harvest).** `systemctl` is sandbox-blocked for agent sessions — these four probes are the proven replacements, so each verification run stops re-deriving them: (1) read the DEPLOYED unit text via its `/etc/systemd/system/<unit>` symlink (a store-path read carrying the rendered unit); (2) grep the store script the unit actually executes for the change's feature marker; (3) `nix eval` the rendered option from the consuming config (proves wiring, not liveness); (4) read the collector's textfile `.prom` for the metric series AND its mtime — node_exporter serves a frozen textfile forever, so a dead collector looks green without the mtime check. Root-gated reads (0700 dirs) stay sudo-gated; the monitoring-evidence-standard decision (docs/todo/pipeline.md) owns whether the bar rises to live-series reads.

**Verification probes must be truncation-safe and display-faithful (2026-10-01 clause, false-sweep class).** A sweep whose EMPTY result becomes a verdict must never run under `head`/`tail` — count first (`… | wc -l`), then review the full output (the help-slicer sweep declared "clean" twice off a `head -20` that truncated at exactly the match count). Same for output-rewriting flags: `rg -r` is `--replace`, not recursive — `rg -rn "pattern"` silently substitutes "n" for every match in the displayed output and can disguise real hits as benign lines (the same sweep's first probe did exactly that). Same for EXIT-CODE capture across a pipe: `cmd | tail -5; echo rc=$?` reports TAIL's rc, not cmd's — capture `$?` on the un-piped command or use `PIPESTATUS` (the 2026-10-05 parity re-fire recorded `nix build`/`flake check` "rc=0" verdicts that actually measured `tail`; both re-run faithful, both green — caught only by the next report's self-review). If a probe rewrites, truncates, suppresses what it matches, or swallows its exit code through a pipe, its verdict is void — re-run faithful. Exit 137 is the same class (named 2026-11-26, owed since the 2026-10-05 fire): a probe the OOM killer or a `kill -9` ends has neither passed nor failed — its output stops wherever the kill found it and its status is the kill, not the check. Read 137 as "killed", rerun with headroom before it becomes a verdict (a flake check died rc=137 mid-eval on 2026-10-05 and passed on a plain retry at 72G available).

**DONE-note era-annotation (2026-09-29 storage.md class).** When a closure note quotes a figure a later item corrected, append the supersession AT the quote — `(superseded: <what changed, where>, see <pointer>)` — instead of silently editing the note. A skimming reader must not re-cite a stale figure that reads as current doctrine.

**Daemon-race commit policy (12+ live races, 2026-09-12 → 2026-09-27; amend-content-loss class added 2026-10-04).** The auto-commit daemon sweeps staged files MID-EDIT and MID-HOOK (the hook can report all-green on an index the daemon already committed — git then finds "nothing to commit"). Policy: (1) commit immediately after the last edit, foreground, PATHSPEC-scoped (`git commit -m … -- <paths>`) — this narrows the window, it does not close it; (2) PATHSPEC excludes foreign staged files but cannot re-attach sibling paths the daemon already swept — after EVERY multi-file landing run `git show --stat HEAD` and verify BOTH exclusivity (nothing foreign) and completeness (all your paths); (3) when the daemon swept your work, prefer LAND-ON-TOP (plain retry on the daemon's HEAD; fails cheaper) over amend-under-daemon; amend only after a `git show --stat` exclusivity check proves the daemon commit carries exactly your files, and expect the ref-lock forensics pass when the amend itself races (`cannot lock ref 'HEAD'` — re-check `git log -1`, then re-amend); (4) only a daemon-side honor-file/lock fully closes the class (upstream go-taskqueue/PMA track it). (5) a hook-ABORTED pathspec commit leaves its `git add`ed paths STAGED in the shared index — retry at once or unstage them (`git restore --staged <paths>`), because the next committer's `commit -a`/`add -A` sweeps them into a foreign commit (2026-11-22 live: the summit-planner UMask edit rode `1f1517f8e` after a transient hook battery failure; its message described the passenger accurately by luck, not by design). Runbooks that say "in ONE commit" carry the explicit carve-out (jan.md repair recipe, step 3). (6) Session-vs-session lock shapes (2026-11-03 live class): a foreign session's in-flight edit failing YOUR audit is TRANSIENT — poll `.git/index.lock` existence plus the foreign PID's liveness and retry the commit on quiescence, never abandon it; the lock can be held 5–7+ min while a foreign hook battery runs, so use a single-command poll-then-commit (one shell line: poll for index.lock, then commit immediately when it clears) so the retry cannot be daemon-swept mid-window. (7) The hook-emitted "fix with: git commit --amend" hint is WRONG after a commit-msg REJECTION — nothing landed, so amending would rewrite the PREVIOUS (often daemon) commit; re-run the pathspec commit instead. <!-- format:allow -->
(5) **NEVER `git commit --amend -- <paths>` into a DAEMON commit — it silently DESTROYS the daemon commit's non-pathspec content (lived twice 2026-10-04, both recovered by re-typing).** The daemon commits working-tree content WITHOUT staging it, so the index does NOT contain the daemon commit's files; an amend rebuilds the commit tree from INDEX + pathspec, discarding every daemon-committed path outside your pathspec (the `--amend` output even shows a SMALLER file count than the commit it replaced — that is the tell). The AGENTS.md "amend the daemon's unpushed HEAD" guidance only applies when the daemon commit's staged set is EXACTLY yours (`git show --stat` proof) AND you amend WITHOUT pathspec; when in doubt, land-on-top. (6) **The daemon can also `git add` foreign files into the index between YOUR `git add` and YOUR `git commit`** (2026-10-04: a plain `git commit` produced a commit carrying a third session's freshly staged 101-line report under the agent's own descriptive message — message/content mismatch). Guard: immediately before `git commit`, run `git diff --cached --numstat` and abort if the staged set is not exactly yours; after landing, `git show --stat HEAD` and check the message/content PAIR, not just the file list. (7) **The check-then-amend window is itself racy — bound it by HEAD age (2026-10-23 clause, the kernel-fix session's footer-fragmentation near-miss)**: `git show --stat` proves exclusivity only AT THE MOMENT IT RUNS; the daemon sweeps every ~10 min and can land files between your check and your amend. If HEAD is younger than ~2 minutes OR shows ANY foreign file, skip amend entirely — `git reset --mixed HEAD~1` (unstages, keeps worktree) + a fresh PATHSPEC commit is the safe rewrite; and treat ANY `index.lock`/`cannot lock ref` during the rewrite as ABORT-and-land-on-top (the daemon is mid-operation; retrying the rewrite extends the race window you are trying to close). (8) **Empty/footer-only commits are pathspec-safe BY CONSTRUCTION for shared-tree no-op records (2026-10-11 clause)**: when the deliverable is the record itself (a bookkeeping-only fire's footer evidence, a marker commit) and parallel sessions hold dirty state, `git commit --allow-empty -m …` cannot sweep foreign files — an empty commit has no tree delta to race. Prefer it over committing through a dirty index when nothing content-bearing is owed (the 17th /data fire landed its footer evidence this way while TODO_LIST/services.md were mid-edit elsewhere); when content IS owed, the pathspec commit remains the tool (clause 1).

**Post-amend lint-heal commands (2026-09-30 clause; the `382ab696` empty-staged-amend class; invocation pinned 2026-10-04).** A message-only amend runs the hook on whatever is staged — often NOTHING, so gitleaks passes vacuously and the flake leg skips, and the amended HEAD carries unverified bytes. After ANY amend, re-run the skipped legs STANDALONE against the amended tree: `bash scripts/fmt-cached.sh <touched files>` (formatter), `nix flake check --no-build` (whenever `.nix` surfaces were touched — the commit subject says which), and a gitleaks pass over the amended HEAD — the VERIFIED invocation is `nix run nixpkgs#gitleaks -- detect --log-opts="HEAD~1..HEAD"` (system gitleaks 8.30.1: `detect --log-opts="HEAD~1..HEAD"` scans 1 commit clean; adding `-s` fatals — `stat dev: no such file or directory`, since `-s` takes a source-dir path and collides with git-log mode — so NEVER combine them; each session previously re-derived this the hard way) — before declaring the amend done.

**Daemon-swept lint legs — the standalone re-run table (2026-09-28 heal-breadcrumb class, extended to `.nix` 2026-10-12 after the wave8 + `a4ab0f82` storage-history races).** The pre-commit lint legs are keyed on STAGED paths, so whenever the daemon commits your file FIRST — amend, land-on-top, or plain re-commit — the legs see "No staged \<glob\> files" and silently skip, and the landed bytes ride unverified (heal-breadcrumb.sh shipped this way 2026-09-28, proven clean only by luck at review). This is broader than the amend-only clause above: ANY commit whose files the daemon already swept owes a standalone re-run of the skipped legs, per file type: `.sh` → `nix shell nixpkgs#shellcheck --command shellcheck --severity=warning <files>` (hook-parity flags); `.nix` → `deadnix <files>` + `statix check -o errfmt <file>` PER FILE (statix takes a single target — a multi-file invocation dies with "unexpected argument") + `bash scripts/fmt-cached.sh <files>` (a 0-changed formatter pass is NOT proof the linters ran); python → ruff (leg removed 2026-10-15 at zero Python — nothing to re-run). The eval leg stays covered by `nix flake check --no-build`. Proven-clean precedent re-runs: 2026-10-12 `a4ab0f82` (shellcheck on scripts/deploy.sh; deadnix + statix on modules/nixos/services/storage-collector.nix — all green) and the 2026-10-12 wave8 `.nix` files (deadnix/statix/alejandra, all green).

**Soft-reset split — the exclusivity-FAIL repair (proven live 2026-09-30).** Third daemon-race case: the daemon's heuristic commit carries YOUR files + FOREIGN files and the tree is clean — amend is forbidden by the exclusivity check and land-on-top has nothing to commit. Repair: `git reset --soft HEAD~1` (sanctioned — soft keeps index+worktree), then TWO pathspec commits: yours first with its footer, the foreign files standalone byte-identical; prove zero content loss with an empty `git diff <pre-split-batch> HEAD`. Companion rule: split-out commits must NEVER cite the pre-split batch SHA in their message (the reset dangles it) — cite the operation, not the SHA.

**Producer inventory before enforcement (2026-09-28 commit-msg class).** Before shipping ANY commit gate, enumerate the non-human commit PRODUCERS (auto-commit daemons, bots, merge/revert drivers, codegen) and either exempt them with evidence or fix them upstream FIRST — the 72-char subject hook shipped without checking that the PMA daemon (its largest automated subject) runs hooks and can exceed the limit on long branch names.

**Daemon-swept history is PUBLIC history — never plan a squash over pushed heuristic commits (2026-10-17 PapDashboard rule).** The daemon's `chore: auto-commit N file(s) (heuristic)` commits carry real authorship information only in their diffs (the author line is shared). Once pushed, they are ordinary public history: a follow-up squash/rebase of the wave would rewrite ~dozens of co-mingled commits (multiple sessions' work rides each sweep) with no per-session boundary to reconstruct — the rewrite risk is unbounded and the attribution loss is permanent. If the messages bother you, note the rule instead: heuristic subjects are the daemon's own genre, the diffs are the record, and the accompanying session status report is the narrative index. This is why the 2026-10-17 PapDashboard icon wave (8 heuristic commits pushed) shipped AS heuristic commits.

## Report & queue conventions

**§f self-audit at report time (2026-09-28 convention, two live fires).** Before finishing any §a–§g status report, audit your own §f: every item marked direct-follow-up MUST already have a queue/library surface or an explicit "deliberately not harvested because X" note in the report. A `[x]` queue mark covers only the item's own scope, never the Source report's follow-up obligations.

**Report self-consistency gate (2026-09-30 clause).** Cross-check every §f "next" item against the §a done-rows before emitting: a report that ships §f pending work its own §a already verified done has failed its self-critique (the 00-42 class — caught one review round later).

**Ban bare `TODO_LIST:<line>` cites (2026-09-30 convention; 14 sites converted, proven).** Line numbers rot on every queue restructure (one cite moved 152→154→107 across one finding's lifecycle). Cite the row TITLE plus the row's `**Source:**` anchor instead — title cites survive append/prune/renumber.

**60-second same-class sibling sweep (2026-09-30 habit clause).** After fixing a finding, grep the touched report's family (sibling reports, sibling rows) for the same pattern BEFORE moving on; report siblings, fix on sight when trivial. The 01-15 fix run skipped the one-grep sweep and the next review round-trip landed on the same class.

**DONE-stamped items carry the completing task's Task-Queue-ID (queue convention).** A `[x] … DONE <date>` note names the task ID (or "non-queue session" + the landing commit) so verifying sessions skip daemon-commit archaeology.

**Verify the footer commit LANDED before emitting TQ_RESULT (closeout convention).** The 06:10-class failure: the closeout's commit died (index lock) and only the daemon's footer-less sweep carried the report — check `git log -1 --grep Task-Queue-ID` (or your marker-commit) post-commit, before the task result is emitted.

**Queue-footer discipline: each run's FIRST commit carries its Task-Queue-ID footer** — heuristic daemon commits cannot carry it, so a run that lets the daemon sweep first silently loses its queue↔git cross-reference (backfill works but leaves the audit hole).

**DR-runbook provenance checklist (backup-conventions clause, 2026-09-23 class).** Any "what the backup contains" claim in a DR/restore runbook must be DERIVED from the rendered-path × archive-path intersection (sops template → tmpfs `/run/secrets` rendered path vs the `backup.nix` archive paths), never recalled from memory — and the phrase "rides in the archive" is BANNED for sops/tmpfs state (the false provenance sentence in `49677fd3` cost one review round).

**Fleet-incident rule (the /run/binfmt saga, 2026-09-25).** A gate failing for ALL agents/sessions is an ENVIRONMENT incident, not N task failures: triage the shared cause first (missing `/run/binfmt`, store-GC eviction, nix-daemon stale cache, IO storm) before touching any individual task — and record the bypass decision per attempt if a documented bypass is taken.

**Ceiling-aware re-lock waves (2026-10-14 bank-sync re-float class).** Before and after any wave that moves LarsArtmann flake inputs, grep `docs/todo/*` + `docs/services/*` for ceiling rows naming those inputs (e.g. bank-sync `67dd64526`) and diff the moved lock revs against them — a wave that crosses a documented ceiling re-creates its incident (the Oct-13 wave re-broke bank-sync ~9 hours after its rollback, and the crash-loop exit-4-unanchored the next deploy).

## Eval-Time Guards (audit modules)

Most documented incident classes are ENFORCED at eval time — `nix flake check`
fails with a fix-it message instead of letting the bug reach a host. Current
guards (all in `modules/nixos/services/`, all with negative tests in `tests/`):

| Guard                                                                                                                                  | Catches                                                                                                                             | Escape hatch                              |
| -------------------------------------------------------------------------------------------------------------------------------------- | ----------------------------------------------------------------------------------------------------------------------------------- | ----------------------------------------- |
| `systemd-shape-audit`                                                                                                                  | oneshot+invalid Restart; timer+Restart race; PathExists path units; `$HOME` in user-unit Exec lines                                 | `allowTimerRestart`                       |
| `port-registry-audit`                                                                                                                  | port literals in unit Exec*/Environment outside `lib/ports.nix`                                                                     | `allowPorts`                              |
| `mount-gating-audit`                                                                                                                   | ReadWritePaths under /mnt/ without RequiresMountsFor/ConditionPathIsMountPoint (226/NAMESPACE + shadow-dir contamination)           | `allowUnits`                              |
| `gatus-coverage-audit`                                                                                                                 | in-use registered ports never probed by gatus; loopback gatus URLs with unregistered ports                                          | `allowPorts`                              |
| `deploy-restart-audit`                                                                                                                 | converger oneshots (*-storage-dir/-provision/-setup/…) and oneshot+RemainAfterExit+restartTriggers missing from `scripts/deploy.sh` | `allowUnits` (upstream defaults built in) |
| `gate-timeout-audit`                                                                                                                   | gate units without the TimeoutStartSec floor                                                                                        | —                                         |
| `otel-endpoint-audit`                                                                                                                  | OTLP endpoint contract violations                                                                                                   | `expectations`                            |
| `sops-key-audit`                                                                                                                       | sops secrets declared but absent from encrypted files                                                                               | —                                         |
| `dynamic-user-audit`                                                                                                                   | DynamicUser services owning sops secrets directly                                                                                   | —                                         |
| `timeout-audit` / `start-limit-audit` / `udev-block-letter-audit` / `session-boot-audit` / `chown-vs-bind-audit` / `tmp-cleaner-audit` | see module headers                                                                                                                  | various                                   |

Plus the `harden {}` lifecycle-key THROW in `lib/systemd.nix`, and static
scanners: `scripts/audit-serviceconfig-merge.sh` (pre-commit + CI),
`audit-shell-nullglob.sh`, `audit-textfile-tmp.sh`, `check-templ-committed.sh`.
Flake-level gates (not service modules): `lib/lock-audit.nix` (infra-follows
regrowth) and `lib/flake-input-pin-audit.nix` (hardcoded version pins in
flake input URLs — rev/tag path pins, `?rev=`, tag `?ref=`; deliberate pins
live in its `allowlist`, are traced on every eval, and a stale row fails
eval once the pin is lifted).

### Adding a new guard

1. **Probe the live config FIRST** — write the probe as `/tmp/probe-*.nix`
   (NEVER repo root: the auto-commit daemon picks up untracked files) and run
   `nix eval --impure --json --expr 'builtins.fromJSON (import /tmp/probe-*.nix)'`
   against `builtins.getFlake (toString /home/lars/projects/SystemNix)`. Size
   the false-positive risk before writing the assertion.
2. **Module shape** — a bare attrset (NOT a lambda), auto-discovered by
   filename into `flake.nixosModules.<name>` and imported into every NixOS
   host: `{ flake.nixosModules.<name> = { config, lib, ... }: { options… ; config.assertions = […]; }; }`.
   Assert with a message that names offenders AND the fix, including the
   escape-hatch option.
3. **Negative test** — `tests/test-<name>.nix` following
   `test-mount-gating-audit.nix`: `nixosSystem` with the audit module +
   fixtures, filter `!a.assertion && hasPrefix "<guard>:" a.message` (minimal
   evals carry 2 unrelated base assertion failures), list cases, pass/fail
   derivation. Wire it into `tests/default.nix`.
4. **`git add` every new file IMMEDIATELY** — flakes see only tracked files;
   an untracked module fails every evo-x2 eval with "attribute missing".
5. **Verify**: `nix flake check --no-build`, build the check derivation,
   `nix fmt --no-update-lock-file -- --ci`, and HAND-PROBE one new case via
   `extendModules` on evo-x2 — a passing negative-test derivation always has
   the same store path (pass/fail is chosen at eval), so an identical output
   path cannot distinguish "new cases pass" from "stale eval cache". The
   full `extendModules`/`mkOverride 50` probe recipe (the `content`-not-`value`
   trap, beating a plain `enable = false`) lives at `docs/agents/desktop.md`
   ("extendModules probe overrides").
   **Which negative-probe pattern does your guard support?** A guard asserting
   via INLINE `deepSeq` inside the check attr (offsite-borg-positive-render,
   disko-samsung-tlc shape) is only probeable by REPLICATING the assert
   against a drifted `extendModules` render — that proves the render is read,
   NOT that the committed guard executes on drift. Guards whose logic is
   extracted into a shared pure lib function are directly probe-drivable
   (call the function on drifted input). Pick the shape deliberately; new
   guard authors used to rediscover this per incident.
6. **Set justified allowlists ADJACENT to the offending definition site**
   (e.g. `fastflowlm.nix` sets its own `gatus-coverage-audit.allowPorts`),
   with a comment explaining WHY — not centrally.

## Key Patterns to Know

### Infinite Recursion Avoidance

Never wrap config in `lib.mkIf config.services.<nixpkg-option>.enable` AND set attributes under `services.<nixpkg-option>` inside the same `mkIf`. Create a separate custom option instead.

### Systemd Hardening

Use the shared `lib/systemd.nix` harden function for consistent security. Lifecycle keys (`Exec*`, `Type`, `RemainAfterExit`, `Restart`) inside `harden {}`/`hardenUser {}` THROW at eval — merge them via `lib.mkMerge`, never `//` (shallow merge discards `mkDefault`/`mkForce` priority; rejected by `scripts/audit-serviceconfig-merge.sh`):

```nix
serviceConfig =
  lib.mkMerge [
    (harden {
      PrivateTmp = true;
      MemoryMax = "512M";
    })
    (serviceDefaults {})
  ];
```

### Secrets

All secrets managed via sops-nix with age encryption. See `modules/nixos/services/sops.nix` and `docs/agents/secrets.md` for the Sops + Age workflow.

### Native OIDC vs Forward-Auth

SystemNix has two SSO layers:

- **Layer 1 — Native OIDC**: Apps integrate directly with Pocket ID (Forgejo, Immich, Gatus). Caddy uses plain `reverse_proxy`.
- **Layer 2 — oauth2-proxy forward-auth**: Apps without native auth; Caddy uses `protectedVHost`.

Never put a native-OIDC service behind `protectedVHost` — it causes a double-auth redirect loop. See `docs/agents/sso-dns.md` for the full SSO architecture.

## Documentation

When you learn something non-obvious, update the relevant doc immediately:

- `AGENTS.md` — AI assistant guide, conventions, gotchas
- `FEATURES.md` — Feature inventory and status
- `ROADMAP.md` — Long-term direction
- `TODO_LIST.md` — Dispatch queue: agent-actionable open work (one-liners linking into the domain libraries)
- `docs/todo/*.md` — Domain libraries: every open item (incl. blocked/watch/decision), tagged by lifecycle — see AGENTS.md → "TODO System"
- `docs/adr/` or `docs/architecture/` — Architecture decisions

File ownership follows the global crush-config AGENTS.md "Project Documentation Files" table (AGENTS.md = need-to-know core; domain depth in `docs/agents/*.md`; per-service state in `docs/services/*.md`).

---

## Agent Notes (migrated from AGENTS.md 2026-10-01)

Knowledge below moved verbatim from the root AGENTS.md restructure — it is the authoritative deep context for this service.

### Big self-contained HTML reports (house pattern, decided + owner-ratified 2026-09-21)

- **Single file, zero dependencies — inline the JS.** Planning/status HTML artifacts follow the html-report-kit doctrine (self-contained, no CDN, no external fonts). When a JS library is required (mermaid), INLINE it — ~3.6 MB for mermaid v11.17.2 — so the artifact renders fully offline. Never CDN-with-fallback. Canonical bundle kept OUT of the repo at `~/.local/state/systemnix/mermaid-v11.17.2.min.js` (the shipped artifact itself is the in-repo carrier; `/tmp` copies die to the tmp cleaner).
- **One artifact per TOPIC — supersede, don't accumulate.** Each such file costs one multi-MB blob per git revision (history already carries a 7.9 MB inflated blob from the 2026-09-20 formatter incident). When a new visualization replaces an old one, add an in-file SUPERSEDED banner linking the successor (see `2026-08-31_samsung-disk-layout-visualization.html`), never keep two "current" pages.
- **Treat the inline bundle as GENERATED content — never format these files.** A prettier-family formatter inflated the 3.6 MB disk-layout page to 7.8 MB TWICE on 2026-09-20 (15:43-16:08, riding parallel-session daemon commits; no user-shell or PATH formatter involved, nvim carries no prettier). If the bundle must be replaced, splice it in with a script, then **verify with `bash scripts/verify-html-diagrams.sh <file>`** (headless render: SVG count, error-bombs, anchors) — the gate also catches the not-self-contained/CDN regression. **ENFORCED since 2026-09-21: `nix fmt` excludes `docs/**/*.html` repo-wide** — the `formatter` output (in `flake/parts/formatter.nix` since the 2026-10-09 split) wraps treefmt-full-flake's wrapper with a regenerated config (the upstream wrapper bakes its `--config-file` store path, so the config text is extracted from the wrapper, string-patched to prepend the exclude to the GLOBAL excludes list, and re-served; formatter programs/versions stay byte-identical). Nix gotchas in that override: `builtins.match` STRIPS store-path context — re-add it with `/. + path` or the file is missing in the build sandbox; and a text-extraction break (wrapper no longer carries `--config-file`) fails LOUDLY at eval by design. Recurrence signature if the exclude is ever lost: daemon commits oscillating a docs HTML between ~3.6 MB and ~7.8 MB (+/-200k-line diffs).
