# Crush Configuration (interactive AI sessions)

How the `crush` AI assistant is configured on evo-x2: providers, keys,
models, LSPs, and the verification workflow for changing any of it.

- **Config**: HM-managed `~/.config/crush/crushrc` (Bash, loaded at every
  crush start) — source: `github:LarsArtmann/crush-config` (PRIVATE) via
  `programs.crush-config` (module `homeManagerModules.crush`). SystemNix's
  `platforms/nixos/users/home.nix` only sets host-coupled values:
  `golangciLintLspCommand` (the HM wrapper) and the ai-meter `extraRc` block
  (the `qmd` MCP is project-scoped to CV since 2026-10-09).
  Provider/model/LSP changes happen in the crush-config repo → push →
  `nix flake update crush-config` (the old `--update-input` form is a
  silent no-op on this nix)
- **Secrets**: sops `platforms/nixos/secrets/crush.yaml` → `/run/secrets/<name>`
  (lars:users 0400), injected at load via the `crush_key` helper rendered by
  the module
- **Auth store**: `~/.local/share/crush/crush.json` — machine-owned; ONLY
  hyper's OAuth state lives there (self-rotating, by design). Never manage or
  symlink this file; never put static keys back into it
- **Catalog**: `~/.local/share/crush/providers.json` — auto-updated by crush;
  provider definitions (base_url, model lists) merge with config ("yours win");
  a config-declared model REPLACES the catalog entry of the same id whole, no
  field overlay (`configureProviders`, `internal/config/load.go`). A failed
  refresh falls back to this cache, and with no cache to the embedded catalog
  (v3.4.6 in crush v0.104.0)
- **Deleted on purpose**: user-level `~/.config/crush/crush.json` (2026-08-31).
  Do NOT recreate it by hand — config split-brain, and crush logs a merge
  warning when both exist. The one legitimate file is the module-GENERATED
  `~/.config/crush/crush.json` of the crush-config tree (the model
  re-declarations; locked 2026-12-02, deploy pending): an HM-owned store
  symlink, never hand-written

## Current Providers

| Provider      | Key source              | Notes                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                  |
| ------------- | ----------------------- | -------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `synthetic`   | sops `crush-daily.yaml` | injected since 2026-08-18                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                              |
| `zai`         | sops `crush.yaml`       | `glm-5.4` (flagship; in charm's catalog since catwalk #794, 2026-12-01, delivered by the provider cache because crush v0.104.0 still embeds v3.4.6 without it) + `glm-5.3-flash` (catalog model, part of the embedded catalog). crush-config re-declares both, which REPLACES the catalog entry of the same id: deployed = rc `model add` with GLM-5.4 toggleable and without effort levels; the `crush.json` record in tree keeps the catalog's reasoning and changes only the working window (see [Default Models](#default-models)) |
| `gemini`      | sops `crush.yaml`       |                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                        |
| `minimax`     | sops `crush.yaml`       | **DISABLED** 2026-08-31: Token Plan exhausted (2056). `providers.minimax.disabled = true` in the crush-config repo; key stays rendered. Re-enable = flip the flag                                                                                                                                                                                                                                                                                                                                                                      |
| `kimi-coding` | sops `crush.yaml`       | **REMOVED** 2026-10-27 (owner: do not use anymore): sops key + ai-meter upstream + extraRc repoint dropped; crush-config provider declaration removal pending push + lock bump (renders keyless until then)                                                                                                                                                                                                                                                                                                                            |
| `llamacpp`    | none (local)            | `:8899`, ad-hoc llama-server; models auto-discovered                                                                                                                                                                                                                                                                                                                                                                                                                                                                                   |
| `hyper`       | auth store (OAuth)      | stays store-owned: tokens self-rotate hourly                                                                                                                                                                                                                                                                                                                                                                                                                                                                                           |

## Default Models

Two slots resolve in this order: rc statement > picker-persisted store state >
catalog default. The rc statements are therefore the only durable pins.

| Slot    | Scope            | Model                                            | Why                                                                                                                                                                                                                                   |
| ------- | ---------------- | ------------------------------------------------ | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `small` | host (all repos) | `zai/glm-4.7-flash`                              | Summarization/compaction only; cheap, non-thinking, inside the ai-meter. Pinned in `platforms/nixos/users/home.nix` (`extraRc`, meter-guarded)                                                                                        |
| `large` | per repo         | SystemNix: `zai/glm-5.4 --think` @ `max`         | The repo every incident-minted fix task targets — flagship tier. Repo-owned line in `.crushrc` (kept out of the tq managed block; see below). `max` is the model's top catalog level                                                  |
| `large` | per repo         | CV + go-taskqueue: `zai/glm-5.3-flash` @ `xhigh` | Backlog harvesting — cheap tier; pinned by the `.crushrc` tq-bootstrap managed block (`tq bootstrap --model …`), which re-renders on every deploy. On the wire: thinking ENABLED, effort max (the catalog's default level; see below) |

**Thinking and effort are decided by the slot line and the model's reasoning
levels, never by the `model add` declaration** (wire-captured 2026-11-25,
crush v0.102.0, mock endpoint; eleven rows in crush-config `docs/testing.md`
"Wire capture"; the glm-5.4 catalog-record rows 2026-12-02, v0.104.0):

| Model                   | Slot  | Slot flags                                   | Thinking | Effort                           |
| ----------------------- | ----- | -------------------------------------------- | -------- | -------------------------------- |
| glm-5.4, rc declaration | large | none                                         | disabled | absent                           |
| glm-5.4, rc declaration | large | `--think`                                    | enabled  | absent (the model has no levels) |
| glm-5.4, catalog record | large | none, or `--think`                           | enabled  | max                              |
| glm-5.4, catalog record | large | `--reasoning-effort low` / `high`            | enabled  | low / high                       |
| glm-5.4, catalog record | large | `--reasoning-effort xhigh` (not one of them) | enabled  | max (falls back to the default)  |
| glm-5.3-flash           | large | none, or `--think`                           | enabled  | max                              |
| glm-5.3-flash           | large | `--reasoning-effort low`                     | enabled  | low                              |
| glm-4.7-flash           | small | none, or `--think`                           | absent   | absent                           |

- In tree vs deployed for GLM-5.4: the DEPLOYED declaration is still the
  rc one (toggleable, no levels; `~/.config/crush/crush.json` does not exist
  on evo-x2, read 2026-12-03), so outside a repo with a slot line (the
  picker's default large slot `zai/glm-5.4`, no flags) a request goes out
  `thinking: disabled`. crush-config since 2026-12-03 declares every z.ai
  model at min(catalog window, 400K) as its catalog record, GLM-5.4
  included (thinking always, levels low/high/max, default max, priced 1.4 /
  4.4 / cache_hit 0.26): after that lock floats and deploys, the same
  no-flag slot sends enabled + max and the repo line's `--think` is
  redundant. The deploy-wave row in `docs/todo/services.md` carries the
  probe.
- A model WITHOUT reasoning levels (glm-5.4 under the deployed rc
  declaration) thinks only where the slot line says `--think`; `model add
  ... --thinking always` is parsed and never applied, and the legacy
  `--can-reason true` even overwrites an earlier `--thinking` value
  (`internal/shellconfig/model.go`).
- glm-5.4's CATALOG record (catwalk #794: thinking always, levels low/high/
  max, default max) has no off switch: every slot shape sends thinking
  enabled, `--reasoning-effort low` and `high` pick a level, and any other
  value goes out as `max`. That is why the repo line says `max`: `xhigh` was
  never a level of this model, it only read as one while the declaration had
  none.
- A slot is never rejected, and that cuts both ways. An effort the model
  does not have is replaced by its default, and a slot whose model is UNKNOWN
  to the catalog in effect falls back silently to z.ai's catalog default
  (`glm-5.2`): reproduced 2026-12-02 by blocking the catalog fetch in an
  isolated load, where the embedded v3.4.6 catalog has no glm-5.4 and the same
  slot line that sends glm-5.4 with the cache sent glm-5.2. Assert which
  entity served a request, never that the load passed.
- A model WITH reasoning levels (glm-5.3-flash, from charm's catalog) always
  sends thinking enabled; the slot's `--reasoning-effort` picks the level
  (default max). So the pool line `@ xhigh` above sends effort MAX and
  thinking ON: `xhigh` is not a level of that model.
- A request built from the SMALL slot carries neither field, with or without
  `--think`: the small-slot pin is non-thinking by construction.

Consequence for the tq managed block: its template renders only
`model large <model> --reasoning-effort <effort>`, so a block-written
SystemNix line would drop `--think` on every deploy. SystemNix therefore owns
its slot line OUTSIDE the managed block (the block is appended at EOF, so
earlier statements never win, and `stripManagedBlock` leaves outside content
untouched), and the SystemNix bootstrap invocation carries no `--model` — which
makes `tq doctor`'s crush-pin check WARN "managed block pins no
--reasoning-effort" for SystemNix (accepted; upstream `--think`/extra-slot-flags
row in `docs/todo/upstream.md`).

The repo state is live for any session started in the checkout immediately
(crush reads `.crushrc` at session start). The HOST side needs the deploy: the
deployed `tq-bootstrap` unit still carries the old `--model` args and would
line at its next run until the generation with the
trimmed ExecStart is switched in. (Before 2026-11-25 that block-written
flash line sent thinking OFF: every hand declaration of glm-5.3-flash lacked
reasoning levels. crush-config no longer declares the model, which is why
the same line now sends thinking on.)

## Adding a Provider Key

1. Encrypt it (public key only, NO sudo needed). Stage in RAM to avoid
   `.sops.yaml` path-rule mismatches:
   ```bash
   T=$(mktemp -p /dev/shm); cd /dev/shm
   echo 'newkey_api_key: "VALUE"' > "$T"; chmod 600 "$T"
   sops -e --age age133ckftlye8snhzga95fnl4np7npjry90qr3g84ya0kddctecx5hsx9uyh6 -i "$T"
   sops -d "$T" >> /dev/null  # (on a host with the private key) verify
   ```
   then merge the key into `platforms/nixos/secrets/crush.yaml` with
   `sops --set '["newkey_api_key"] "VALUE"' …` (needs the age PRIVATE key,
   i.e. a sudo session), or regenerate the file the public-key way.
2. Declare it in `modules/nixos/services/sops.nix` (the `crush.yaml`
   `mkSecrets` block): add `"newkey_api_key"` to the name list.
3. Declare the provider in the crush-config repo
   (`/home/lars/projects/crush-config`, `modules/home-manager/crush.nix`):
   `providers.<name>.apiKeyFile = "<name>_api_key";` in the module's
   defaults — then push and `nix flake update crush-config`.
4. Test WITHOUT a deploy: `bash scripts/crush-rc-test.sh` (loads the rc in an
   isolated `XDG_CONFIG_HOME`; `EXTRA='…'` appends a candidate line;
   `--probe` + `PROBE_MODEL=provider/model` fires one real completion).
5. Deploy (`nix run .#deploy`), then run `bash scripts/crush-rc-test.sh
   --expect-live <provider>` and restart crush sessions — config loads ONLY
   at session start. Do not check `crush models` by eye for a catalog
   provider: it lists the models of a disabled provider exactly like an
   enabled one.

## Rotating a Key

`sops --set '["zai_api_key"] "NEW"' platforms/nixos/secrets/crush.yaml`
(sudo/age private key), then redeploy. Rotation — not relocation — is what
makes old plaintext residue in session DBs inert.

## Verification Suite for ANY crushrc Change

1. `bash scripts/crush-rc-test.sh` — load-safety (a bad statement aborts the
   ENTIRE config load: all providers/LSPs/MCPs vanish)
2. `crush models | diff` before/after — WHICH entities exist; a deleted
   config source may own entities nothing else provides (the 2026-08-31
   glm-5.3-flash lesson)
3. `bash scripts/crush-rc-test.sh --probe` + `PROBE_MODEL=provider/model` —
   one real completion through the key (auth + model both proven)
4. `crush models` asserts model IDENTITY in any smoke run — never trust a
   reply without knowing which provider/model served it (silent fallback to a
   pricier default is a real, observed failure mode)
5. For a project `.crushrc` (e.g. SystemNix's):
   `EXTRA="$(cat .crushrc)" bash scripts/crush-rc-test.sh --expect-model zai/glm-5.4`
   — proves the candidate rc loads next to the global one and that the model
   is listable. Since catwalk #794 the catalog lists glm-5.4 too, so this no
   longer proves the declaration; which model and effort a request really
   carries is step 6. The managed block is
   re-rendered by `tq bootstrap`, so edit
   `modules/nixos/services/tq-agent-pool.nix` (and its test) for block-level
   changes; SystemNix's slot line lives outside the block on purpose.
6. Thinking is only provable from the WIRE, not from config text: run a probe
   with `--debug` (`XDG_CONFIG_HOME=$(mktemp -d)`, copy the global rc, append
   `.crushrc`) and read `.crush/logs/crush.log` for the POST body — assert
   `"thinking": {"type": "enabled"}` next to `"model": "glm-5.4"` against
   `/v1/zai/chat/completions` (the exact check that caught the 2026-11-24/25
   disabled-thinking regression).

## Gotchas

- The flake input is `github:`-type for a PRIVATE repo — works locally
  (user gh token in `~/.config/nix/nix.conf` access-tokens) but CI needs
  `NIX_GITHUB_RO_TOKEN` (same pending fix as the other private `github:`
  lock nodes) — until then CI stays dark for this input
- `nix flake update crush-config` is a NO-OP while the repo's default branch
  ref (`?ref=master`) hasn't moved: push first, re-lock, then read the `rev`
  back from `flake.lock` before building (`--update-input`, the deprecated
  form, never moves the entry at all)
- `model add` carries reasoning levels since crush v1.0.0 (`--thinking
  always|never|toggleable`, `--reasoning-effort`, repeatable
  `--reasoning-level`, `--can-reason`; source:
  `internal/shellconfig/model.go`). Up to v0.104.0 it had no level flag and
  tier lists came from the catalog or crush's default handling.
  `--reasoning-effort` is an unvalidated string
  (`xhigh` works, the usage text's `low|medium|high` is aspirational)
- `discover_models` has NO unconditional default (corrected 2026-12-06): for a
  CUSTOM provider, discovery runs when its model list is EMPTY, and an explicit
  value overrides that (crush `internal/config/discovery.go`,
  `wanted := len(pc.Models) == 0`; the inline probe is capped at 3 s). The
  `default=true` in crush's own JSON-schema description and Go doc tag is
  wrong for a provider that declares models — see the queued upstream PR in
  `docs/todo/services.md`. Consequence here: the ad-hoc `llamacpp` provider
  (:8899) declares nothing, so it discovers whatever that launcher serves; the
  `llama-chat` provider declares its model AND sets `--discover-models false`,
  because a discovery probe would start a 23.4 GB cold load and abandon it at
  the 3 s cap. `llama-chat-thinking` (2026-12-13) is the same two statements
  for the thinking lens
- Thinking on the local brain is a second model entry, not a flag
  (2026-12-13): `llama-chat-thinking/<alias>` beside the plain
  `llama-chat/<alias>`. crush v1.0.0 puts `reasoning_effort` on the wire only
  for a model record that declares reasoning levels, and its llamacpp code
  path never reads `--think` (wire-captured: the flag changed nothing on the
  level-less record). On llama-chat that field alone is an HTTP 500, so the
  lens's provider carries `--extra-body
  '{"chat_template_kwargs":{"enable_thinking":true}}'`. Lines, pins and the
  request table: `docs/services/llama-chat.md` "Thinking"
- Session DBs (`~/.{config,local/share}/crush/.crush/crush.db`) snapshot
  provider configs per session: store-era keys sit there until rotation;
  crushrc-injected keys are never snapshotted
- `crush_key` skips absent secrets AND `PLACEHOLDER*` values — a provider
  with a placeholder ships inert, not broken

## Session DBs live on the Samsung hot disk (2026-09-15; first migration ran 2026-09-18)

`services.crush-hot-db` relocates each `~/projects/**/.crush/` dir to `/mnt/hot/crush/<relative path>`
(Samsung TLC) and leaves a symlink. NESTED checkouts are covered too (`archived/<repo>`,
`games/<repo>`, … — bounded `find -maxdepth 3`, names map relatively, parent dirs are created;
the 2026-09-16 review fix for the 35 nested dirs the original top-level-only glob missed).
The `crush-hot-db-migrate` unit is TIMER-PULLED (OnBootSec=2min boot convergence + daily
04:10 Persistent timer + every deploy via deploy.sh's explicit restart block — the 2026-10-06
boot-speed restructure; a boot-gated unit delayed the login screen).

**DELEGATED to the nixos-modules collection (2026-11-12, W3b):** the migrate engine lives
at `modules/hot-dir-migrate/` in [github:LarsArtmann/nixos-modules](https://github.com/LarsArtmann/nixos-modules)
(SystemNix locks it; `modules/nixos/services/crush-hot-db.nix` is the fleet layer: the historical
unit name, projectsDir/owner facts, `CRUSH_HOT_DB_DRY_RUN`). The delegation carried the
**2026-11-12 live-defect fix**: under host yama `ptrace_scope=1`, reading foreign
`/proc/<pid>/fd` symlink targets requires `CAP_SYS_PTRACE` even for root — the historical
3-cap set silently blinded the per-project liveness guard (live sessions were relocated,
e.g. monitor365-ui-sdk 2026-11-12 21:48); the unit now carries the cap, and the collection's
contract check + `cap-stripped` negative leg pin it. DBG forensics lines (`scanning … pid`,
`readlink FAILED`) stay in the script — they are what exposed the blindness.

**First migration: RAN 2026-09-18** (started 15:41 inside the freeze-#6 recovery window,
interrupted ~2/3 by the crash, converged across reboots — `~/projects/.crush →
/mnt/hot/crush/projects-root` exists since 16:09 that day). Live state 2026-09-21:
279 symlinks, `/mnt/hot/crush` = 45 GiB, `PRAGMA integrity_check` OK on a migrated DB.
One straggler (`legal-cases/.crush`, untouched since Sep 8) sat unmigrated for 13 days —
root cause: the old blanket `pgrep -x crush` skip made EVERY run self-skip while any session
was live (16-21 always are on this box). Fixed by the per-project guard below.

**Guard semantics (LIVE on the deployed 2026-09-22 generation, verified 2026-09-29):**
a project is skipped iff a `comm=crush` process holds an fd or its cwd under THAT project's
`.crush` (post-migration sessions hold fds on `/mnt/hot` targets and never match — their dirs
are already symlinks); DBs written <10 min are left one more cycle; per-dir `mv` failures
exit non-zero → OnFailure (Discord) + system-health `extraMonitoredServices` paging; a
depth-4 `.crush` (below the discovery cap) logs a WARN; `CRUSH_HOT_DB_DRY_RUN=1` rehearses
a run without moving anything (e.g. `systemctl set-environment CRUSH_HOT_DB_DRY_RUN=1`).

**Expected journal lines while sessions are live (all benign — the run still converges
everything not held open):**

```text
skip <project>: live crush session holds it open
skip <project>: crush.db written in the last 10 minutes
crush-hot-db-migrate: N project(s) relocated
WARN: .crush deeper than discovery depth 3 (stays on the OS disk): <path>
```

(the summary line prefix changed `crush-hot-db:` → `crush-hot-db-migrate:` with the 2026-11-12
collection delegation — it now carries the unit name; pre-delegation journal greps for the old
prefix stop at the generation boundary)

The legacy whole-run line `skip: crush session(s) active (N) — next run converges` belongs
to the pre-2026-09-21 blanket guard and no longer appears on the deployed 2026-09-22+
generation (the deployed script carries only the per-project skip lines above).

Verify after deploy:
`find ~/projects -mindepth 1 -maxdepth 3 -type d -name .crush | wc -l` (expect 0 real dirs;
a fresh project's QLC-root `.crush` is converged by the next run) and io PSI avg60 vs the
pre-move baseline.

**Measured follow-through (2026-09-29, full evidence + ledger:
`docs/status/2026-09-29_00-45_crush-db-baseline-followthrough-io-psi-zone6-verdict.md`):**
the crush attribution is gone — pre-migration storm windows had crush session scopes moving
~630 MB/min (5 of the top-10 cgroup movers, worst single crush process 50 GB cumulative,
#3 on the box); post-migration windows show crush sessions at ~9 MB/min (≈70× down, absent
from the top-10) while the current storm drivers are clickhouse, nix-daemon builds, and the
guard's btrfs-scrub stop/re-arm churn. Zone 6 still trips 22–130/day and still cycles flm —
the residual drivers are NOT crush. Two real `.crush` dirs remain: `go-daemon` (legit
live-session skip, self-converges) and `legal-cases` (blocked by a root-owned EMPTY target
`/mnt/hot/crush/legal-cases` from the interrupted first run — heal: `sudo rmdir` that empty
dir, the next run converges it). NOTE: the review-fix batch (per-project guard, depth WARN,
DRY_RUN, OnFailure) is LIVE on the deployed 2026-09-22 generation — verified 2026-09-29
(deployed migrate script greps + `crush-hot-db-migrate` present in BOTH the rendered
`services.system-health.extraMonitoredServices` and the DEPLOYED system-health collector).

Runbook/source: the collection module (`hot-dir-migrate`) + the fleet layer
`modules/nixos/services/crush-hot-db.nix`; see the `services.hot-db` Phase-2 plan
(`docs/planning/archived/2026-09-14_13-27_SAMSUNG-PHASE2-HOT-DB-NATIVE-PARETO-PLAN.md`) for the long-term home.

## crush-debug (error-to-agent launcher, 2026-09-29)

`Mod+Ctrl+D` (or `crush-debug` in any terminal) turns a system error into a crush session.
Picker = failed system units + failed user units + the active sev1 alert (`/run/systemnix/sev1/alert`),
fzf preview shows status + journal. On selection the script bundles evidence to
`~/.local/state/crush-debug/<ts>-<unit>/evidence.txt`, then runs a headless `crush run` fix pass in
`~/projects/SystemNix` (model + autonomy from the repo `.crushrc` tq block) and opens the SAME session
interactively with `crush --continue` when the pass ends — review, ask follow-ups, or let it continue.

- Flags: `crush-debug <unit>` (skip picker), `--review` (no auto pass, prompt printed for pasting),
  `--yolo` (auto-accept everything), `-` (pipe extra evidence via stdin, e.g.
  `journalctl -u x -n 500 | crush-debug -`).
- The seeded prompt forbids deploying: fixes land in the flake, you run `nix run .#deploy` after review.
- Sessions inherit SystemNix's `.crushrc` (glm-5.4 `--think` @ max: thinking comes from the SLOT line under the deployed declaration; redundant once crush-config's catalog-verbatim GLM-5.4 record is deployed; bash/edit allowlisted) — the auto pass
  needs no yolo.
- Evidence dirs may contain log secrets (flm echoes request bodies to journald); user-only perms,
  newest 20 kept.
- Source: `platforms/nixos/desktop/crush-debug.nix`; known gap: Gatus-red-but-active checks are not
  picker sources yet (root-only sqlite) — docs/todo/desktop.md.

---

## Agent Notes (migrated from AGENTS.md 2026-10-01)

Knowledge below moved verbatim from the root AGENTS.md restructure — it is the authoritative deep context for this service.

### Crush Session DBs on the Samsung hot disk (`services.crush-hot-db`, 2026-09-15)

Per-project `~/projects/**/.crush/` session DBs (2-5 GB + WALs each) were the 2026-09-14 boot IO storm's main sustained driver (QLC-root seeky SQLite; guard Zone 6 cycled flm). New module `modules/nixos/services/crush-hot-db.nix`: `/mnt/hot` mounts the Samsung TLC toplevel (`by-label/tlc`, `subvolid=5`, `nofail` — hardware-configuration.nix) and `crush-hot-db-migrate` (ENABLED via `wantedBy = multi-user.target` so deploy.sh's is-enabled-gated provisioner loop actually restarts it — a static unit silently skips that gate, the dnsblockd-bridge trap class; runs at boot + daily 04:10 timer + every deploy) moves each project's `.crush/` dir to `/mnt/hot/crush/<relative path>` leaving a symlink — discovery is a bounded `find -mindepth 1 -maxdepth 3 -type d -name .crush -prune` so NESTED checkouts are covered too (`archived/<repo>`, `games/<repo>` → `/mnt/hot/crush/archived/<repo>`; 2026-09-16 review fix for the 35 nested dirs the original top-level glob missed; the unit also declares `path` explicitly — flock is NOT on the default unit PATH (procps was dropped together with the pgrep guard, 2026-09-21)). Guards (module ≥ 2026-09-21, LIVE on the deployed 2026-09-22 generation — verified 2026-09-29: deployed script carries all four fixes and `crush-hot-db-migrate` sits in the rendered AND deployed system-health `extraMonitoredServices`): PER-PROJECT live-writer skip — a project is skipped iff a `comm=crush` process holds an fd/cwd under ITS `.crush` (the old blanket `pgrep -x crush` skip starved convergence: 16-21 sessions are ALWAYS live on this box, so `legal-cases/.crush` sat unmigrated 13 days after the freeze-interrupted first run; post-migration sessions hold fds on /mnt/hot targets and correctly never match); DBs written <10 min left one cycle; flock single-flight; idempotent; per-dir mv failures exit non-zero → OnFailure (Discord) + system-health `extraMonitoredServices` (wired behind an `optionalAttrs (options ? services.system-health)` guard — the module is standalone-imported in its VM test, so the attrpath must never appear there); depth-4 `.crush` WARN tripwire; `CRUSH_HOT_DB_DRY_RUN=1` rehearsal. nofail mount degrades to "crush recreates fresh dirs" — never a dead boot. **INTERIM mechanism**: fold into the ratified `services.hot-db` Phase-2 module — do not run both; the fold is still pending and is a separate queue item. DEPLOYED 2026-09-16 20:57 (generation `bbb931a8`, module carries all four review fixes + the green `tests/test-crush-hot-db.nix`); **FIRST MIGRATION RAN 2026-09-18** (started 15:41 inside the freeze-#6 recovery window, interrupted ~2/3 by the crash, converged across reboots — `~/projects/.crush → /mnt/hot/crush/projects-root` since 16:09 that day): 279 symlinks live, `/mnt/hot/crush` = 45 GiB, `PRAGMA integrity_check` OK on a migrated DB (2026-09-21). Expected journal lines + runbook: `docs/services/crush.md`.

### crush-debug (error-to-agent launcher, Mod+Ctrl+D, 2026-09-29)

**Module:** `platforms/nixos/desktop/crush-debug.nix` (HM module, `programs.systemnix-crush-debug`, default on, imported by `home.nix` next to niri-wrapped) — one keybind turns a system error into a crush agent session: `Mod+Ctrl+D` opens a FLOATING ghostty (existing `app-id = "^floating$"` window rule) running the `crush-debug` picker over failed SYSTEM units, failed USER units, and the active sev1 alert file. Selection bundles evidence (`systemctl status`, `systemctl cat`, 300-line journal tail; for sev1: the alert file + guard journal) into `~/.local/state/crush-debug/<ts>-<unit>/evidence.txt`, then runs a HEADLESS `crush run` fix pass in `~/projects/SystemNix` and reopens THAT session interactively via `crush --continue`. Direct invocation: `crush-debug <unit>` (scope auto-detected), `--review` (no auto pass), `--yolo` (full auto-accept), `-` (capture piped stdin as evidence). Runbook: `docs/services/crush.md` "crush-debug".

- **Prompt contract**: the agent fixes the Nix CONFIG in the flake (never hand-patches the live system), reads AGENTS.md first, verifies with `nix flake check --no-build`, and must NOT deploy (`nix run .#deploy` stays human-owned — the prompt forbids it; .crushrc-permitted bash makes this a soft guard, the user watches the run). Sev1 entries name the owning modules (sev1-escalation.nix + memory-emergency-guard.nix).
- **Why no `--yolo` by default**: SystemNix's `.crushrc` tq-managed block already allowlists the fix toolset (`bash edit write fetch ...`); the auto pass runs unattended for exactly those tools while anything unusual still prompts.
- **Interactive `crush` IGNORES positional prompts** (source-verified `internal/cmd/root.go` — args never reach the TUI) — that is WHY the seeded prompt rides `crush run` and follow-up rides `crush --continue`. Do not "simplify" to `crush "<prompt>"`.
- **Evidence bundles can contain secrets** (journald carries flm request bodies) — they are user-only under `~/.local/state/crush-debug/`, same trust domain as crush session DBs; pruned to the newest 20 bundles on each run (find+trash).
- **Error surface v1 is failed-units + sev1 ONLY**: Gatus-red-but-active incidents (the majority incident class in this file) are NOT picker sources — gatus.sqlite is root-only and the API is OIDC-gated. Root-side dump file or token'd API read is the queued follow-up (docs/todo/desktop.md).
