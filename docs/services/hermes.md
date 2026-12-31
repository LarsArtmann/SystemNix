# Hermes Agent Gateway

Discord bot / AI agent gateway (`hermes gateway run`) running as a systemd
service. Module: `modules/nixos/services/hermes.nix`; upstream flake input:
`hermes-agent` (NousResearch), pinned in `flake.nix`.

**Assessment 2026-12-21**: SystemNix stays on its custom `services.hermes`
module instead of importing `inputs.hermes-agent.nixosModules.hermes-agent`:
upstream hardcodes the `hermes-agent` unit/wantedBy, lacks the host's
boot-ordering edges, perms-heal/db-health/GitHub-verify units, pinned
UID/render group/lingering and sops wiring, and differs on
state-dir/container semantics. Revisit only with a designed bridge and
`tests/test-hermes.nix` updates.

- **User**: `hermes` (system user, uid 975, groups: `hermes`, `render` for GPU/TTS)
- **State**: `/home/hermes` (2770 hermes:hermes — only root and hermes can traverse)
- **Port**: none (connects OUT to Discord/platform APIs; no HTTP listener)
- **Monitoring**: Gatus via system-health unit-state metrics (no HTTP probe by design)

## Module Options

| Option                          | Default                          | Meaning                                                                                                          |
| ------------------------------- | -------------------------------- | ---------------------------------------------------------------------------------------------------------------- |
| `enable`                        | false                            | Install + start the gateway                                                                                      |
| `projectsDir`                   | `null`                           | Host directory bind-mounted READ-ONLY at `<stateDir>/workspace/projects`. `null` = no bind, no projects env vars |
| `user` / `group` / `stateDir`   | `hermes`/`hermes`/`/home/hermes` | Service identity                                                                                                 |
| `restartSec` / `timeoutStopSec` | `5` / `120`                      | Restart/stop pacing                                                                                              |

## Projects Access Model (the whole point)

The agent sees the primary user's code **read-only** and works on clones —
upstream's own worktree-isolation philosophy, enforced by the kernel:

1. `BindReadOnlyPaths = <projectsDir>:<stateDir>/workspace/projects` —
   MS_RDONLY bind set up by PID 1 as root (does NOT depend on traversing the
   0700 primary home, unlike the retired ACL grant).
2. `TERMINAL_CWD=<stateDir>/workspace` — terminal opens beside `./projects`.
   Explicit `terminal.cwd` in the runtime config.yaml WINS over this env
   (verified in upstream `gateway/run.py` + `cwd_placeholder.py`). Startup
   prints a cosmetic `TERMINAL_CWD found in .env` deprecation warning —
   **expected and harmless; do NOT "fix" it** by injecting config.yaml
   (runtime-owned, split-brain risk).
3. `HERMES_WRITE_SAFE_ROOT=<stateDir>` — upstream write_file/patch
   hard-block anything outside the state root before touching disk.
4. `GIT_CONFIG_GLOBAL=<store path>` — read-only gitconfig with
   `[safe] directory = <stateDir>/workspace/projects` + `…/*`: without it,
   git ≥2.35.2 refuses ALL ops on the bind's foreign-owned repos
   ("dubious ownership"). Side effect: `--global` git writes fail in agent
   sessions; identity must be set per-clone (documented in the workspace
   AGENTS.md delivered once by `hermes-workspace-doc` ExecStartPre).
5. `RequiresMountsFor=<projectsDir>` — fails loudly if the source vanishes.

**Workflow for the agent**: read `./projects/<repo>` directly (read-only git
works); `git clone ./projects/<repo> ./<repo>` to make changes; write scope
bounded to `/home/hermes`; never write into `./projects` (EROFS by design).

## ExecStartPre Chain (order matters)

1. `+hermes-acl-revoke` — converges away the retired `g:hermes` home-ACL
   grant (removed from primary home once; no-op afterwards). **Retirement
   TODO ≥2026-09-03**: delete after 2 clean weeks (`getfacl /home/lars |
   grep hermes` empty).
2. `+hermes-fix-permissions` — early-exits while `<stateDir>` is
   `hermes:hermes 2770`; on drift it chowns/chmods with
   `find <stateDir> -xdev -path '<stateDir>/workspace/projects' -prune -o …`
   and `|| true` per walk. **Never reintroduce `chown -R <stateDir>`**: the
   RO bind is inside the unit's mount namespace BEFORE ExecStartPre runs,
   so a recursive chown EROFS-es on every foreign file and crash-loops the
   unit into start-limit-hit (live incident 2026-08-20). Note `-xdev` alone
   is NOT sufficient — a same-filesystem bind (BTRFS subvol) shares st_dev;
   the `-prune` on the exact path is the real guard.
3. `+hermes-migrate-state` — SQLite integrity check + legacy state migration.
   The census is WAL-gated (runs only on the unclean-shutdown signal, a
   present `-wal`) and BOUNDED (60s, `HERMES_DB_CHECK_BUDGET`): a
   storm-timeout drops `state.db.integrity-pending` and STARTS the gateway
   anyway (sqlite recovers the wal on open) instead of burning the unit's
   3min start budget — the 2026-10-18 boot -1 class burned it twice
   (SIGKILLed mid-walk, gateway down ~8min on restart retries). The
   deferred census converges post-start via `hermes-db-health` (wants-pulled
   on every hermes start, After= the gateway, ioTier.maintenance, 15min
   budget): waits (bounded) for an IO-calm window, then a clean census
   clears the marker, a locked-window retry keeps it, and a malformed
   verdict backs the db up (`state.db.malformed-<ts>`) and restarts the
   gateway fresh — the same fail-closed-to-fresh contract the start-path
   census always had. Fixture-tested by `checks.hermes-migrate-fixture`
   (clean-skip / wal+ok / wal+timeout-deferral / malformed / marker
   convergence / legacy rsync legs + the db-health converger legs).
4. `hermes-merge-env` (as hermes) — strips deprecated keys from `.env`.
5. `hermes-lsp-bin-heal` (as hermes) — restores exec bits on
   `<stateDir>/lsp/bin/*` and `<stateDir>/lsp/node_modules/.bin/*`. The OLD
   perms walk used `chmod 0660` on all files, which stripped the execute
   bit from the agent's self-installed language servers
   (`PermissionError: .../lsp/bin/pyright-langserver` since 2026-08-16,
   agent lint tooling silently degraded). The walk is now exec-preserving
   (`u=rwX,g=rwX,o=`); this heals binaries stripped before that fix.
6. `hermes-workspace-doc` (projectsDir only) — version-marker install of
   `workspace/AGENTS.md` (see below).

## Workspace AGENTS.md versioning

Line 1 carries `<!-- systemnix-workspace-doc: vN -->`. Install semantics:
missing → install; older marker → deliberate upgrade (agent edits to the
old version are REPLACED); same/newer marker or agent-rewritten header →
untouched. So agent edits survive deploys within a version, and shipping a
new version (bump `workspaceDocVersion` in `hermes.nix`) is the sanctioned
way to update the doc. The script journals its decision on every start
(`hermes-workspace: …`) — that line is the smoke-check proof the mechanism
ran (the file itself is unreadable from lars: `<stateDir>` is 2770).

**v4 (2026-12-27; live since 2026-12-28 07:46)** adds one rule to
the doc: `NEVER start a llama-server yourself (no nohup, no script, no
unit)`. Embeddings (`llama-embeddings`, `http://127.0.0.1:8848/v1/embeddings`)
and reranking (`llama-reranker`, `http://127.0.0.1:8849/v1/rerank`) are
NixOS system units on this host, each under its own memory cap and restart
policy, and a server owned by hermes pages the owner through the Gatus
check "llama.cpp Rogue Servers". The story and the four cron scripts that
were rewritten for it: [llama-rag.md](./llama-rag.md), the bullets of
2026-12-27. Pinned by `tests/test-hermes.nix` (the v4 pins, and the v1 and
v3 upgrade legs). The live host went v3 to v4 at its first start after the
switch: `hermes-workspace: upgraded AGENTS.md v3 -> v4` at 07:46:38 on
2026-12-28. The first nightly job under the rewritten gate, that morning
at 05:40, reported `MNEMOSYNE REINDEX FAILED` after its 300 s and started
nothing.

## Private-repo credentials (read-only, permanent no-push)

User decision 2026-08-20 (**Q1 yes / Q3 read-only forever**): hermes gets a
read-only GitHub token for cloning private LarsArtmann repos over HTTPS.
No push credentials will ever be wired — revisit only with an explicit
policy change.

- **Secret**: sops `hermes-github-token.yaml` → `hermes_github_read_token`
  → rendered into `hermes-env` as `HERMES_GITHUB_READ_TOKEN`. Ships as a
  PLACEHOLDER; every consumer treats non-`github_pat_`/`ghp_`/`gho_`
  values as "no token" (completely inert).
- **Auth**: `hermes-git-credential` store script answers GitHub HTTPS
  queries from the env var (git credential-helper protocol), wired via
  `[credential "https://github.com"]` in the read-only `hermes-gitconfig`.
  The token is never written to any repo config or file git could persist.
- **Canary**: `hermes-github-verify.service` (boot + every deploy) does one
  `git ls-remote` against `services.hermes.githubPrivateVerifyUrl`
  (default: a known private repo). Skips cleanly while the token is a
  placeholder; fails the unit (Discord via onFailure) when a real token
  stops working — expired/revoked surfaces within one boot, not at the
  agent's first failed clone.

**Go-live (user, one command)**: create a fine-grained PAT
(github.com → Settings → Developer settings → Fine-grained tokens:
Contents: Read-only, scoped to the LarsArtmann private repos), then

```bash
SOPS_AGE_KEY=$(sudo cat /etc/ssh/ssh_host_ed25519_key | ssh-to-age -private-key) \
  sops --set '["github_read_token"] "github_pat_…"' \
  platforms/nixos/secrets/hermes-github-token.yaml
nix run .#deploy   # canary flips from skip to verified in the journal
```

## Ops

```bash
journalctl -u hermes -n 100 --no-pager     # gateway + ExecStartPre logs
pgrep -f 'gateway run'                     # gateway PID
grep workspace/projects /proc/<pid>/mountinfo   # verify the ro bind
```

- Deploys restart the unit; the gateway drains up to 60s with active agent
  sessions, then exits 75 (`RestartForceExitStatus=75` forces the restart —
  an expected, designed `TEMPFAIL` in the journal, not an error).
  `deploy.sh` WARNs when the last 10 min show agent activity before
  switching. Chromium CDP children get SIGKILLed on every restart
  (`KillMode=mixed`) — expected, noisy, harmless.
- Agent scratch: `write_file`/`patch` only work under `/home/hermes`
  (`HERMES_WRITE_SAFE_ROOT`) — /tmp paths are denied. The workspace doc v2
  teaches using `./scratch/`; a `/tmp/...` denial in the journal is the
  agent learning that, not a bug.
- `MemoryMax=24G` / `CPUQuota=400%`: ordinary RAM and CPU for the gateway
  and the processes it spawns (browser, language servers, tools). An
  earlier note here named PyTorch and ROCm mappings; the closure carries
  neither (365 store paths scanned 2026-12-20, onnxruntime only). The values
  were re-read over 30 days (2026-11-26 to 12-26, SigNoz
  `system_service_memory_bytes` and `system_service_cpu_percent` of the
  system-health collector) and stand: the unit held 16 GB or more for one
  episode of 3 h 45 m on 2026-12-02 and peaked at 17.0 GiB (18.2 GB; p99
  9.9 GB, median 1.85 GB) against a cap of 24 GiB, with no `memory.events`
  `high` or `max` count in the whole window, so the throttle line
  (`MemoryHigh`, 19.2 GiB) was never reached. CPU sat at 390 percent or
  more for 2 minutes and at 300 percent or more for 14 minutes of the 30
  days (p99 203, median 3.9): four cores carry every burst but those two
  minutes. A lower cap would throttle or kill the December 2 class of run,
  and a higher quota buys two minutes a month. Read such peaks from the
  30-day series, never from one cgroup since its last start (a fresh start
  reads 2.5 GiB).
- Startup deps: `network-online`, `sops-nix`, `dnsblockd` (upstream does
  networked startup). Secrets: sops template `hermes-env` → EnvironmentFile.
- Known-benign journal noise: `TERMINAL_CWD … deprecated` (see above);
  `check_fn … returned False` tool-registry lines (optional tools without
  their extras installed); Discord slash-command sync 429 retries.

### Mnemosyne's two servers are NixOS units (2026-12-27)

Until 2026-12-27 the cron pre-script of `mnemosyne-reindex` started its
own `llama-server` as `hermes` whenever the NixOS pair did not answer, and
two more scripts existed only to respawn them. Owner decision: NixOS serves
embeddings and reranking (`llama-embeddings` on `:8848`, `llama-reranker`
on `:8849`), hermes starts none. The module side, the detector and the
story: [llama-rag.md](./llama-rag.md), the bullets of 2026-12-27. The four
files were replaced by hand on that day, each old one kept beside it:

| File under `/home/hermes/`                       | Before                                              | Now                                                                                                           |
| ------------------------------------------------ | --------------------------------------------------- | ------------------------------------------------------------------------------------------------------------- |
| `scripts/mnemosyne_reindex.sh` (cron 05:40)      | waited, then spawned its own bge-m3 and reranker    | waits up to 300 s for real work from both units, then exits 1 with `MNEMOSYNE REINDEX FAILED`; starts nothing |
| `scripts/eval_regression.py` (cron Monday 06:15) | walked to clones on 8850 to 8856, restarted `:8848` | probes both units first and stops with `MNEMOSYNE EVAL SKIPPED`; a timed-out eval retries once, nothing else  |
| `scripts/restart-llama-server.sh`                | killed and respawned a hermes-owned server          | probes both units with a real request and reports; exit 1 when one fails                                      |
| `scripts/respawn_8849_once.sh`                   | respawned the reranker on `:8849`                   | retired: prints why and exits 1                                                                               |

The backups are the same names with `.bak-20261227`. `embed.env` and
`rerank.env` still name the two NixOS ports. `MNEMO_GATE_SECONDS`,
`MNEMO_OLLAMA` and `MNEMO_RERANK` override the gate for a test; the
journal tag is `mnemosyne-reindex`. A dead unit is the owner's to fix, so
while the two units are down (the compute wedge of this boot, the
`[decision]` row in [docs/todo/ai-stack.md](../todo/ai-stack.md) "Embeddings
until the reboot") the nightly job reports that failure and the weekly eval
reports a skip, every time, instead of working around it.

Verified on 2026-12-27, each script run as `hermes` from a bounded unit:
the gate passed against a working pair at once and in 20 s against a
reranker that came up 12 s late, and failed on a closed port and on a
listener that does not rerank (`listening=y working=n`); the eval preflight
skipped with both units down and entered the evals against a working pair.
That first real run found a `KeyError` on an unset `MNEMO_RERANK` that the
parse check had not, so run a replacement through the cron runner's door
(`sudo systemd-run --wait -p User=hermes -p RuntimeMaxSec=90 python3
/home/hermes/scripts/eval_regression.py`, then `journalctl -u <unit>`), not
only from a shell.

## Dedicated subvolume (@home-hermes, 2026-09-15)

`/home/hermes` is a toplevel BTRFS subvolume (`@home-hermes`), plain-mounted
via `snapshots.nix` (declared only while `services.hermes.enable` — never the
`@cache-home` automount style: tmpfiles rules under `/home/hermes` + automount
is the shadow-dir class). `hermes.service` carries
`RequiresMountsFor = [/home/hermes]`, so a missing mount fails loudly instead
of running against a shadowed home.

**Why:** inside `@`, hermes churn rode every nightly btrbk-root send with
`target_preserve_min=all` — every byte the agent ever deleted was hoarded on
the HDD pool forever, and `@` rollbacks always reverted hermes state. The
subvol gets its own btrbk entry: local snapshots inherit `@`'s 2d/3d-1w;
pool receives go to the same `/mnt/pool/backups/root` dir but with BOUNDED
retention (`target_preserve_min=7d`, `target_preserve=14d 4w`).
`btrfs-verify-pool-backups` and `btrfs-verify-snapshots` check the
`@home-hermes` prefix whenever the host mounts the subvol.

**Migration runbook** (sudo, quiet window outside 23:00–00:45;
plan: `docs/planning/2026-09-15_19-59_HERMES-HOME-SUBVOLUME-MIGRATION.md`).
Measured live 2026-09-16: the state is **92.3 GB / 948,341 files** (workspace
git clones dominate) — every state-wide operation (copies, perms walks,
backups) is hours-scale under IO load, minutes-scale when quiet. The first
full pool send is a ~92 GB transfer on the DAS USB link:

```bash
sudo bash scripts/migrate-hermes-subvol.sh prepare   # REFUSES while io PSI some avg10 >=20% (storm gate); wipes partial staging; idle-IO 2-phase rsync with live progress
nix run .#deploy                                      # activates home-hermes.mount, restarts hermes
sudo systemctl start btrbk-root.service              # seeds the first full pool send
sudo bash scripts/migrate-hermes-subvol.sh status    # verify mount + snapshots + receives
# ...days later, after settling:
sudo bash scripts/migrate-hermes-subvol.sh finalize  # gated: mount live + hermes active + snapshot exists; trashes /home/hermes.old
```

Deploy-before-prepare is safe but loud: mount fails `nofail`, hermes fails
into OnFailure alerting. Space from the old dir frees as `@` snapshots expire
(3d/1w). Old hermes history stays in the pre-migration pool receives forever.

## Landmine History

- **ACL grant death (pre-2026-08-20)**: original access used
  `setfacl -m g:hermes:r-x /home/lars`. Any later `chmod` on an ACL'd
  directory rewrites the ACL mask and silently disables every named entry
  (`mask::---` observed). Lesson: never grant service access via home-dir
  ACLs — bind mounts don't rot. Full narrative: `docs/gotchas-archive.md`.
- **D1 chown-vs-bind crash-loop (2026-08-20)**: shipped with the feature —
  `chown -R` in ExecStartPre vs the RO bind inside the pre-start mount
  namespace. Fixed with prune+xdev+tolerant walks; regression-tested in
  `tests/test-hermes.nix`.
- **D2 dubious ownership (2026-08-20)**: git refused all ops on the bind
  until `GIT_CONFIG_GLOBAL` shipped the safe.directory allow-list.
- **LSP exec-bit strip (2026-08-16→20, found 2026-08-20)**: the perms walk's
  `chmod 0660` stripped every executable under `<stateDir>` — the agent's
  self-installed pyright/bash-language-server died with `PermissionError`
  for four days. Fixed by exec-preserving chmod (`u=rwX,g=rwX,o=`) plus a
  heal for already-stripped binaries; regression-tested in the VM test.
- **RestrictSUIDSGID no-op'd the dirs walk + the 770 .ssh underconverge
  (2026-11-29, VM-proven)**: `harden{}`'s default `RestrictSUIDSGID=true`
  seccomp-blocks any chmod whose REQUESTED mode carries a setuid/setgid
  bit — so the walk's `chmod 2770` on every state dir EPERM'd silently
  under `|| true` (probe-proven in the VM), and once a dir's mode drifted
  it could never re-converge → the heal path ran on every start forever.
  The `.ssh` converge had its own order bug: `chmod 0700` on a
  STILL-SETGID dir fails EPERM in this sandbox even with CAP_FSETID
  (CapEff `0x1b` proven), and the then-following `chmod g-s` stripped only
  the setgid bit, leaving 770 group-writable (the exact OpenSSH-breaking
  mode the converge exists to prevent). Fixes: `RestrictSUIDSGID =
  mkForce false` on `hermes-perms-heal` (its JOB is setting setgid bits),
  and `converge_ssh` now strips setgid BEFORE the numeric chmod.
  Regression-pinned by the 6b Case A `stat %a == 700` assert (was failing
  at 770); the guard-drift probe line now names the drifted axis
  (stray entry or root stat) on every heal-path run.

## Bump cadence & pin policy (decision 2026-11-24, closes the 08-21 §f.2/§f.23/§f.26 row)

- **Pin policy** (supersedes the 2026-08-21 owner-gated question "track main vs
  `?ref=` release tags"): track upstream `main` via a FLOATING lock; never pin
  release tags. The break classes (2026-10-02 IFD eval, 2026-10-07 TS1484
  buildPhase, 2026-11-09/12 nested patchelf eval) are rev-specific, not
  tag-boundary-specific, so tags buy nothing — instead the response to a broken
  tip is an INCIDENT-DRIVEN lock rev-pin of the last proven rev with a documented
  LIFT condition in the flake.nix hermes-agent comment (precedents: e76fb95
  2026-10-07, 0329638c 2026-10-25, 21ae0e12 2026-11-12 — all three lifted
  again, the last one on 2026-12-10). Forward moves are
  proof-gated: bump → `nix build
  .#nixosConfigurations.evo-x2.config.system.build.toplevel --keep-going`
  green → only then deploy. NEVER blanket-update over a broken tip (the
  daemon/owner blanket updates caused all three incidents).
- **Cadence**: weekly automated EVAL probe (`.github/workflows/hermes-bump.yml`,
  Mondays 05:00 UTC) moves the input to upstream main and evals the whole
  flake — the eval leg of a pin's LIFT condition. A `lift-candidate` verdict
  raises a `hermes-pin-lift` issue naming the candidate rev; the toplevel
  proof still happens at the forward move (CI is deliberately eval-only — the
  TS1484 class is build-phase and only the proof gate catches it). No
  scheduled bump-and-deploy: the FOD-heavy toplevel makes CI builds
  impractical and the deploy-window forward-move is the proven safe shape.
  DELIBERATELY not a `nix flake update hermes-agent` workflow: against the URL
  rev-pin that command is a silent no-op (the dead-early-warning trap
  nixpkgs-compat.yml documents). **DEAF from birth until 2026-12-10:** both
  runs (2026-11-30, 2026-12-07) died 20 s in, before any eval —
  `nix flake lock --override-input` alone leaves the URL pin behind, and the
  eval-time pin audit rejects the split ("flake.nix pins rev … but the
  root-referenced lock node is at …"); `continue-on-error` turned that into
  a green workflow with no issue, which reads exactly like "pin still
  needed". Since 2026-12-10 the probe rewrites the declared pin together with
  the lock and reports a VERDICT in the step summary: `unpinned` (nothing to
  probe), `lift-candidate`, `still-blocked` (hermes eval error at the tip),
  `blind` (CI cannot fetch the private `git+ssh` inputs — the read-only PAT
  and the deploy keys are the owner step); an unrecognized failure exits
  non-zero. Read the verdict, never the workflow's green. The fix is replayed
  locally against a stub nix (5 of 5 verdicts); its first real CI run is
  owed after the push.
- **v0.21.0 release-notes re-read (§f.26): DONE 2026-09-12.** The curated
  v0.21.0 behavior changes were read against our wiring during the lock-forward
  analysis of `79445a496` (this doc's "Restart-safe cron dispatch" section —
  the `systemd-run --user --scope` cron wrap + the three SystemNix fixes:
  declarative linger, pinned uid 975 + XDG_RUNTIME_DIR, `/bin/true` tmpfiles;
  verdict "nothing server-relevant" for the remainder). The env-bridge commit
  `31561e37` (TERMINAL_CWD/write-path watch) was blessed as an ancestor at the
  2026-11-12 re-pin. Three further bump windows since v0.21.0 each carried a
  notes-equivalent review in the flake.nix hermes comment trail.
- **2026-12-10 forward move, 21ae0e12 → 770108ef, pin LIFTED; v1.0.0
  release-notes re-read DONE (in tree, deploy pending; evidence:
  [the session report](../status/2026-12-10_21-38_pin-trace-answered-hermes-agent-lifted-qmd-v2.9.0-two-pins-stay-probe-was-deaf-fixed-proven-once-in-cache-worktree-not-ported-full-status-self-review.md)):**
  the weekly probe could not signal it (it was deaf, see Cadence); the lift
  was found and proven by hand in a frozen worktree — eval leg, keep-going
  toplevel proof rc=0 with hermes-agent realized (venv, webapp, tui, pm
  chain) and `checks.x86_64-linux.hermes` green. Upstream's
  `nix/pm-packages.nix` (the patchelfFixed pair behind the 2026-11-12
  re-pin) is byte-identical between the two revs. ONE consumer fix: the
  `dingtalk` extra left upstream and was dropped from
  `extraDependencyGroups` (without it every evo-x2 eval throws). Read from
  the v0.23.1–v0.23.6 and v1.0.0 notes and the 770108ef source, against this
  wiring:
  - SIGTERM keeps its immediate-stop meaning (`gateway/restart_when_idle.py`),
    so a deploy's unit restart behaves as before. `ExecReload` (SIGUSR1) now
    means "restart when idle" and keeps serving meanwhile.
  - Cron children DEGRADE by default when no user scope can be created
    (plain subprocesses, one warning; `cron.require_restart_safe_scope`
    defaults to false) where v0.21 failed closed. Our linger +
    `XDG_RUNTIME_DIR` wiring still delivers the scope (VM test). Upstream's
    probe now execs `/bin/sh -c 'exit 0'`, no longer `/bin/true`.
  - Foreground `terminal` commands of the supervised gateway get their own
    transient user scope too (no memory cap; unwrapped with a one-time
    warning when the scope is unavailable). Cron/kanban/background workers
    keep a `MemoryMax` bound of 4 GiB on this host (min of the unit's 24G and
    upstream's cap).
  - A turn hermes starts itself (cron, webhook, Kanban wake) refuses merges,
    releases, GitHub API writes and pushes to `main`/`master`
    (`approvals.unattended_mode` defaults to deny). Attended Discord turns
    are not affected. A cron job that pushed to a Forgejo `main` is refused
    from this version on — upstream design, not a defect here.
  - Default catalog plugins install themselves at start (the Mobile
    connector on every profile): the state subvolume grows on first start.
  - Foreground commands are no longer cut at 420 s without output;
    subagents have no step cap unless `delegation.max_iterations` is set;
    `prompt_caching.cache_ttl` defaults to `auto`.
  - Storage sits behind one interface (SQLite backend). A rollback to the
    pre-1.0 generation AFTER this version has started against the live
    `state.db` is UNPROVEN: roll back with a pre-upgrade copy of the state
    subvolume, never the binary alone.
    After the deploy read `hermes --version` for `upstream 770108ef` (or a
    later rev once the lock floats).

## Related

- Workspace rules: `<stateDir>/workspace/AGENTS.md` (delivered once)
- VM test: `tests/test-hermes.nix` (`nix build .#checks.x86_64-linux.hermes`)
- Post-deploy smoke: hermes section in `scripts/post-deploy-check.sh`
- Upstream patch note (RESOLVED 2026-08-21): upstream ships
  `registration_lifecycle.py` in py-modules since v0.20.1 — the
  downstream extraction/PYTHONPATH override was deleted from
  `hermes.nix` after verifying the import inside the sealed venv.

---

## Agent Notes (migrated from AGENTS.md 2026-10-01)

Knowledge below moved verbatim from the root AGENTS.md restructure — it is the authoritative deep context for this service.

### Hermes

**v0.21.0 DEPLOYED LIVE 2026-09-05** (`hermes --version` confirms, no update nag; the deploy rode the 2026-09-05 ecosystem-repair wave — see the Private Go Repos section). The 2026-09-04 deploy blocker (sops `browser_history_agent_db_token` declared but absent) was resolved by the parallel session's oneshot route (db_token declaration REMOVED from sops.nix; agent provisioning via the provision oneshot) + the `sops-key-audit.nix` eval-time guard now catching the class at flake-check time.

Active pip extras (15, all verified present in upstream `pyproject.toml` at `770108ef`, 2026-12-10): `messaging`, `anthropic`, `azure-identity`, `bedrock`, `daytona`, `edge-tts`, `exa`, `fal`, `feishu`, `firecrawl`, `matrix`, `modal`, `parallel-web`, `tts-premium`, `voice`. `hindsight` was dropped 2026-09-23 (upstream `73c598e319`), `honcho` 2026-10-02 (upstream `7e53b3ef`, "remove bundled honcho provider; install from the plugin catalog") and `dingtalk` 2026-12-10 (upstream v1.0.0 moved it to a Hermes Labs plugin; `google-meet` and `wecom` left in the same window and `matrix-e2ee` arrived, none enabled here): these clients are resolved by the catalog plugin installer via their `plugin.yaml` — consumers that pre-installed the extra must stop naming it. LESSON: an upstream extra removal breaks EVERY evo-x2 eval at `nix flake update` time with `Extra/group name '<extra>' does not match either extra or dependency group` — diff hermes.nix's `extraDependencyGroups` against the new rev's `[project.optional-dependencies]` first. Upstream ships 41 more groups at 770108ef that we do NOT enable (acp, computer-use, cron, google, google-chat, matrix-e2ee, mcp, mistral, nemo-relay, otlp, pty, slack, sms, teams, termux, termux-all, uvloop, vercel, vertex, vision, wake, web, youtube, …) — integration-preference territory, review on demand. Do NOT add blindly. (The `supermemory` extra was itself dropped upstream `7b510cae`, 2026-10-02.)

**Projects access (read-only bind mount):** `services.hermes.projectsDir` (evo-x2: `/home/${primaryUser}/projects`) exposes the projects tree to the agent at `${stateDir}/workspace/projects` via `BindReadOnlyPaths` — kernel-enforced read-only, set up by PID 1 as root, so it does NOT depend on traversing the 0700 primary home. `TERMINAL_CWD=${stateDir}/workspace` lands the terminal tool beside `./projects` (an explicit `terminal.cwd` in runtime config.yaml overrides — intended precedence. Since v0.20.4 / upstream commit `31561e37` there is NO startup deprecation warning anymore: the warning now reads the `.env` FILE, and process-env `TERMINAL_CWD` — our systemd env bridge — is explicitly "legitimate" upstream; still do NOT inject config.yaml, which is runtime-owned and would split-brain). `HERMES_WRITE_SAFE_ROOT=${stateDir}` confines upstream `write_file`/`patch` to the state root (cron jobs/skills stay writable). `GIT_CONFIG_GLOBAL` points at a read-only store gitconfig with `[safe] directory = <stateDir>/workspace/projects` (+ `/*`) — without it git ≥2.35.2 refuses ALL ops on the foreign-owned bind repos ("dubious ownership"); side effect: `--global` git writes fail in agent sessions, identity is per-clone (documented in the workspace `AGENTS.md`, delivered once by the `hermes-workspace-doc` ExecStartPre — once-only `install`, so agent edits survive deploys). The agent makes changes by cloning into its writable workspace (upstream's worktree-isolation pattern) — it can NEVER edit lars' checkouts in place. Private 0700 dirs inside projects stay unreadable (only world-readable content is visible). **Why not home-dir ACLs:** the old `g:hermes:r-x` grant on the primary home died silently — any later `chmod` on an ACL'd dir rewrites the ACL _mask_, disabling every named entry while `getfacl` still shows the grant (observed live: `mask::---`), and setfacl's mask recalc would have re-enabled `group::r-x` for ALL `users` members. The `hermes-acl-revoke` ExecStartPre converges the stale grant away; hermes was dropped from the `users` group (projects read rides world-perms through the bind).

**Never `chown -R ${stateDir}` in hermes ExecStartPre (2026-08-20 live incident):** the RO bind is inside the unit's mount namespace BEFORE ExecStartPre runs — a recursive chown/chmod walk EROFS-es on every foreign file and crash-loops the unit into start-limit-hit (hermes was down 09:18→09:35 from exactly this). The fix-permissions script must keep `find <stateDir> -xdev -path '<stateDir>/workspace/projects' -prune -o …` with `|| true` per walk. `-xdev` ALONE is NOT sufficient — a same-filesystem bind (both paths in the `@` BTRFS subvol) shares st_dev; the `-prune` on the exact path is the real guard. Regression-tested in `tests/test-hermes.nix`.

**Restart-safe cron dispatch needs the user-manager bus (fixed 2026-09-12, the 1,302-error outage):** hermes v0.21.0 wraps EVERY cron fire in `systemd-run --user --scope` (upstream `tools/process_registry.py`, fail-closed BY DESIGN — falling back would let a gateway restart kill in-flight jobs; `_HERMES_GATEWAY=1` is set unconditionally by `gateway/run.py` and `INVOCATION_ID` is set for any systemd service, so the scope path is UNAVOIDABLE for a supervised gateway). As a SYSTEM service three things were missing and every cron job failed `Restart-safe cron worker dispatch failed: ... unavailable` from 2026-09-05 to 09-11: (1) no user manager for the hermes user → declarative `users.users.hermes.linger = true` + `after/wants user@975.service` (the pre-existing IMPERATIVE linger file — `loginctl enable-linger`, live since bring-up but owned by no module — is replaced; `users.manageLingering` defaults true and only touches DECLARED users, so lars' imperative linger is untouched); (2) **sd-bus never GUESSES the user bus socket** — a system service gets no XDG_RUNTIME_DIR, so the service needs `XDG_RUNTIME_DIR=/run/user/<uid>`, which requires a PINNED uid (`uid = 975`, matches live, eval-time computable — the "`uid` is null at eval" gotcha is exactly why the pin exists; a conflicting pin fails eval loudly); (3) **NixOS has NO `/bin/true`** and the upstream scope-availability probe execs `/bin/true` LITERALLY — tmpfiles `L+ /bin/true` → coreutils. All three verified empirically BEFORE landing (probe rc=0 with env + user manager inside the hardened sandbox incl. ProtectControlGroups — `systemd-run --scope` needs no writable cgroup mount; rc=1 without XDG_RUNTIME_DIR; rc=1 with /bin/true missing even with a working bus — the exec path is validated BEFORE the bus connect, which had masked cause #2 during the original 09-05 diagnosis). VM test §9 runs the EXACT probe + a no-env negative control. Probe failures cache for 60s (`_SYSTEMD_SCOPE_FAILURE_TTL_SECONDS`), so the ordering is belt, not load-bearing. The scoped worker lands in `user@975.slice` OUTSIDE the hermes.service cgroup — that IS the restart-safety (gateway restarts no longer kill in-flight cron jobs); worker MemoryMax = min(gateway cgroup limit, half RAM, 4G cap). **Lock rev `79445a496` identified (2026-09-12):** `fix(desktop): macOS parent-death watchdog…` (#103172, 2026-09-04) — ~20 commits past verified `d3630f85`, all desktop/dashboard UI churn + one Azure-gateway fix; nothing server-relevant, journal clean of new ERROR classes. The Discord 429 slash-command sync noise is GONE since ~09-08 (journal 429s after that date are zai/minimax LLM Token-Plan limits, not Discord). **2026-12-10 (770108ef):** the module is now `gateway/systemd_scope.py`, its probe execs `/bin/sh -c 'exit 0'` (NixOS has no `/bin/true`, upstream #105365), and the default is no longer fail-closed: without a user scope, cron children run as plain subprocesses after one warning unless `cron.require_restart_safe_scope: true`. The three wiring pieces stay — they are what makes the scope path work, now for foreground `terminal` commands as well (the forward-move bullet under Bump cadence).

**Monitoring:** hermes has NO HTTP endpoint by design — Gatus watches `system_service_state_failed` / `system_service_start_limit_hit` / `system_service_memory_over_threshold` / `system_service_restart_churn` from system-health (`hermes` in `monitoredServices`; the churn metric catches slow restart chains under the 3-in-2min crash-loop radar, e.g. exit-75 drain loops). Deploy smoke (`scripts/post-deploy-check.sh`): gateway-PID mountinfo shows the `ro` bind + the deployed unit carries `GIT_CONFIG_GLOBAL` with a parsing safe.directory + the workspace-doc ExecStartPre journaled this boot (the file itself is unreadable from lars — `<stateDir>` is 2770). deploy.sh WARNs when agent activity ran in the last 10 min. VM test: `tests/test-hermes.nix`. Runbook: `docs/services/hermes.md`.

**Perms walk is exec-PRESERVING (2026-08-20):** `chmod 0660` on `-type f` in the perms walk stripped execute bits from the agent's self-installed LSP binaries (`<stateDir>/lsp/bin/*` — `PermissionError` on spawn since 2026-08-16, silently degraded agent linting). The walk uses `chmod u=rwX,g=rwX,o=` (X = exec only where some class already has it) + `hermes-lsp-bin-heal` ExecStartPre restores stripped lsp/bin binaries; both regression-tested in the VM test. General rule: never blanket-`chmod 06xx` a tree that contains executables. **`~/.ssh` is PRUNED from the walk and converged owner-only on every restart (2026-08-21):** the same `g=rwX` made agent-created `~/.ssh/config` 0660 group-writable → OpenSSH refuses it ("Bad owner or permissions", live agent git-over-ssh failures). `converge_ssh` in the fix-permissions script heals it even on the fast-path early-exit; regression-tested in the VM test (6b).

**Private-repo creds (user decision 2026-08-20: Q1 yes read-only PAT / Q3 permanently no-push):** sops `hermes-github-token.yaml` → `HERMES_GITHUB_READ_TOKEN` in `hermes-env`. Ships as PLACEHOLDER — the `hermes-git-credential` store helper only answers GitHub HTTPS queries when the token matches `github_pat_|ghp_|gho_` (inert otherwise, public-repo clones unaffected; the token is never persisted anywhere git could write it out). `hermes-github-verify.service` (boot + deploy, DNS-gated) ls-remotes one private repo — skip-cleanly on placeholder, unit-fails (Discord) when a real token stops working. Go-live (user): fine-grained PAT Contents:Read-only + `sops --set` into the file — exact block in `docs/services/hermes.md`. Workspace layout decision: DEFER (stays on `@`, revisit trigger in docs/todo/services.md). **Forgejo WRITE exception (owner decision 2026-09-23, supersedes no-push FOR FORGEJO ONLY — GitHub stays read-only forever): `forgejo-hermes-token` now mints a `write:repository` token for `hermes-agent` (scope-marker file `hermes-agent.token.scope` next to the staged token forces regeneration on scope changes — the old read-only token stays cryptographically valid, so the missing marker IS the upgrade signal) and runs a per-repo collaborator sweep granting `write` on EVERY lars-owned forgejo repo (`GET /user/repos?type=owner` paginated + `PUT /repos/{o}/{r}/collaborators/hermes-agent`; converger — new repos pick up the grant on next boot/deploy; listing failure = systemic exit 1, 100%-grant-failure = systemic, partial = WARN per github-auto-assign doctrine; org-owned repos deliberately out of scope; mirror repos reject pushes at the forgejo level so the grant is inert there). Repo-level deletion stays STRUCTURALLY impossible (`DELETE /repos/{owner}/{repo}` needs OWNER/ADMIN on the repo; a write-role collaborator never has it) — but in-repo branch/tag/file deletion + force-push ARE possible (branch protection rules are the lever if that ever needs limiting). `hermes-git-credential` answers the forgejo host too (reads `/run/hermes-forgejo-token`, emits `username=hermes-agent`; missing/malformed = no credential → anonymous fallback), and the workspace AGENTS.md bumped v2→v3 teaching `git remote add forgejo https://forgejo.<domain>/lars/<repo>.git` + push, never-delete/force-push.

**Workspace AGENTS.md is VERSION-marker installed:** line 1 `<!-- systemnix-workspace-doc: vN -->`; missing → install, older marker → upgrade (replaces agent edits — the sanctioned update path is bumping `workspaceDocVersion`), same/newer/agent-rewritten header → untouched. The installer journals its decision every start (that line is the smoke-check proof). v2 teaches: scratch files go in the workspace (`write_file` is denied outside `/home/hermes`, INCLUDING `/tmp`), private-repo clones work via the credential helper, never push.

**`registration_lifecycle` patch DELETED (2026-08-21; drift class GONE upstream since v0.21.0):** upstream shipped the module in a static `[tool.setuptools]` py-modules list v0.20.1-v0.20.x; since v0.21.0 there is NO static list anymore — `setup.py`'s `_root_py_modules()` derives every root-level `*.py` (registration_lifecycle.py included) from the source tree at build time, with an upstream comment "Do not add the list back". Verified importable from the sealed uv2nix venv (`hermes-agent-env` site-packages) at `d3630f85`. The historical downstream patch (extract → `runCommand` → `wrapProgram --suffix PYTHONPATH`) was a second source of truth and is gone from `hermes.nix`. If a future bump ever reintroduces `ModuleNotFoundError` for a root module, check `setup.py` first — the symptom class is now upstream build-config changes, not our packaging.
