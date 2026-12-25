# The failure toast says why, the deploy battery names a stale tree, and SigNoz watches the hook watch for not running: three changes proven and in the tree, none live, because every deploy of the day stopped at a gate, a stale hash or an upstream test; full status and self-review

**Scope.** This report covers the stretch of the session on the television's dashboard and hook watch from 2026-12-24 04:20 to 16:40 CET, after its checkpoint: the failure toast (why a unit failed, with the cause redacted), the battery's line about the distance of the tree it deploys, four stale `vendorHash` repairs, an alert for a scheduled job that stops running, and eight attempts to deploy them. It does not cover the work of the parallel sessions whose commits the daemon swept together with these (the deploy logs name their attempts where they met the same gates).

**Verified here, at report time or with the time named:**

- Tree `0f5220c36` at 16:39, no pending edit of this session (`git status --short` on its five files: empty).
- Live: profile `system-1087-link`, `/run/current-system` `dxdas2121dq…`, switched at 02:17 by another session's deploy of `b259bd302`. Its toast script is this session's second pass, the hollow one: `/nix/store/952hcnaq3g3mgpgm0bqi303jw4w87vnx-notify-failure/bin/notify-failure`, 5483 bytes, `REDACT_PROGRAM=""` and none of the lines of the fourth pass (`grep -c 'line\[NR\] = '`: 0). On the live host a failure toast names the unit and its state and withholds the cause.
- The fourth pass is in the tree since `efd841417` (04:00): fixture `scripts/test-notify-failure-cause.sh` 47 checks, 0 failed on master; derivation, VM test and the five host evaluations green in the worktree build of 03:31 to 03:44; the host dry runs of evo-x2's built script read the cause of `pim-sync.service` and `service-health-check.service` (the checkpoint before this stretch).
- `scripts/test-pre-deploy-tree-distance.sh`: `pre-deploy-tree-distance selftest: 15 checks passed`, rc 0 on master (05:22); `checks.x86_64-linux.pre-deploy-tree-distance-selftest` built green in the sandbox from the worktree (05:11, `/nix/store/zby0b8v45fghxgqyqfknwl4f5xfapgyg`); committed in `0e99ae667` (05:24). Read in three real batteries: `this tree is 1 commit(s) behind master, and its commit is 0 h old` (05:29), `this tree is 23 commit(s) behind master, and its commit is 1 h old` (14:38), `on the branch master — nothing to compare` (another session's deploy of 08:03).
- Section 11 of the battery alone, on master `22287c35f` after the first three repairs: `vendorHash valid — 1 go-modules FOD(s) realised … + 148 go-modules FOD(s) of the closure verified (60 by deriver identity, 3 re-verified by check-mode rebuild, 85 by prior receipt)` (06:05, `/var/log/systemnix-deploys/` is not written for this mode; the output is `~/.cache/lg-monitor/tv/dashboard-stop/fod-s11.out`).
- The battery of 14:38 on `6b461ebe4`: `=== Summary: 157 passed, 42 warnings, 0 failed ===` (`deploy11.out`), then `nh os switch` died building `/nix/store/asaa8y9cmrc7k1nhr01d4jvv57kn6mg2-atlas-984d751.drv`.
- That derivation's log (`nix log`): `--- FAIL: TestCatalogArtifactsCurrent … ../../docs/catalog/domain.d2 is stale: regenerate with go test ./internal/catalog/ -update`. The same test fails in the checkout `~/projects/media-atlas` at its tip `984d751` (go1.27.4, 15:21). After `go test ./internal/catalog/ -run TestCatalogArtifactsCurrent -update -count=1`: `docs/catalog/domain.d2` two lines longer, `ok github.com/larsartmann/media-atlas/internal/catalog`; that repository's daemon committed it as `30b2ecc` (one commit, not pushed; `git log @{u}..HEAD` empty before it).
- The freshness rule: evo-x2 evaluates with it (15:31, `/nix/store/1q9vv460ldlarnfqhy49bhwaw5k5h39w-nixos-system-evo-x2-27.05.20261216.23bf328.drv`); `promtool test rules` (Prometheus 3.16.0, `/nix/store/n95jn68h5g49dvxh0n0f5qniv3n5vf1h-prometheus-3.16.0-cli`) on the rule as the tree renders it: `SUCCESS`, rc 0, five cases; with the plain `and` of the first version put back: rc 1, both absent cases fail (`~/.cache/lg-monitor/tv/dashboard-stop/promtool/`).
- The live exporter (node-exporter on the port the manifest names, read at 08:5x): `node_systemd_timer_last_trigger_seconds{name="television-hook.timer"} 1.79809795112595e+09` and `node_boot_time_seconds 1.797793895e+09` among 191 timer stamps; a generic failed-units rule exists (`node_systemd_unit_state{state="failed"} == 1`).
- Deploy attempts of this session, all from `/var/log/systemnix-deploys/` or the named output: 05:29 exit 1 (battery: three stale FODs), 06:08 exit 12 (I/O pressure 44 % with the disk at 102 %), 06:18 exit 12 (24 %, my own evaluation seconds before), 09:22 exit 12 (30 %, the same), 09:30 exit 12 (guard trip 826 s before), 13:31 exit 12 (guard trip 112 s before), 14:29 exit 1 (my loop's PATH), 14:37 exit 1 (battery green, build died on the upstream test).

## a) FULLY DONE (in the tree, proven; nothing of it live)

### The failure toast says why, with the cause redacted (fourth pass; in the tree since `efd841417`)

What stands: the cause of a unit's last run, read from the unit's journal since its last start and cut at the exit line, passed through the host's redaction program, in the toast; the redaction program reaches evo-x2, kaby and broadwell (the module argument binding, the hosts' `specialArgs`, an assertion on every host); a line in the journal when the program is missing; keywords that find a cause line (`abort`, `enospc`, `no space`, `out of memory`, `invalid_grant` by the shape of the text, and more). Proof: 47 fixture checks with six mutation legs, the built derivation with the right `REDACT_PROGRAM`, a VM test on the real route, the harness group `toastcause` 3 of 3, dry runs of the built script on the host. The documents: `docs/agents/monitoring.md` "The failure toast (`notify-failure@`)", a lesson in `AGENTS.md`, the CHANGELOG entry (still "deploy pending", which is true).

What is not done: the live proof. The running generation carries the second pass, whose program is empty.

### The battery names a stale tree (committed in `0e99ae667`)

Step 1c prints `tree distance: this tree is N commit(s) behind master, and its commit is X h old`; a tree on a branch, or a copy that is no git work tree, says so. The line never blocks. It warns when the tree is behind and its commit is 8 hours old or more, or its date cannot be read (the queue row asked for a day; the tree of 2026-12-22 that motivated it was 10 hours old). Proven: 15 fixture checks (five shapes of tree, the wiring, three planted defects), the sandbox derivation, three real batteries. Another session built the other half of the same row in the same night, the refusal of a tree older than the running generation (`scripts/lib/rollback-gate.sh`), and closed the row and its library twin naming this library.

### Four stale hashes repaired (routine, the tool's own batch)

`scripts/fod-hash-diff.sh <deploy log> --apply` on the three of 05:29 (`journal-263b7146…-go-modules`: `lib/lars-packages.nix` and `modules/nixos/services/_journal-package.nix`, the same package at the same revision on two surfaces; `signoz-otel-collector-f4de913-go-modules`; `cv-94472fc-go-modules`) and on the one of 08:03 (`cv-be794ef-go-modules`, after a lock wave moved the input again). Every site was read before the write; all four files parse; section 11 re-verified the three by a check-mode rebuild.

### SigNoz watches the hook watch for not running (in the tree since 16:1x)

The rule `Television Hook Watch Stale (>30min without a run)` reads `node_systemd_timer_last_trigger_seconds` of `television-hook.timer`, three of its ten-minute interval, and the missing stamp 30 minutes after a boot. No collector of our own: the exporter ships that metric already (probed before anything was built). The absent leg matches `on()`: `absent()` yields the timer's name as its only label and the boot time carries `instance` and `job`, so a plain `and` never pairs them. Five `promtool` cases on the rendered rule; the first version fails two of them. Runbook: `docs/services/lg-tv.md` "The hook watch". Not covered: a job whose every run is skipped by a condition, because its timer still fires.

## b) PARTIALLY DONE

- **The deploy.** Eight attempts, none switched. The first six were refused or blocked by things the gates are right to refuse (a storm, a guard trip inside the hour, three stale hashes); the seventh died on a defect of my own loop; the eighth passed every gate and the whole battery and died building the system, on a test of another repository.
- **The blocker now (not this session's to remove).** `inputs.media-atlas` was floated on 2026-12-23 to `984d751`, the tip of `LarsArtmann/media-atlas`. That tip's own test `TestCatalogArtifactsCurrent` fails there too: the committed `docs/catalog/domain.d2` is two lines behind its generator, so the Nix build of `atlas-984d751` fails in its check phase and no toplevel of evo-x2 that includes it can be built. The live generation runs the service at `c9aa8a0`. The remedy is the one the test names; it is applied in the checkout and committed there (`30b2ecc`). What is left needs a push, which an agent does not make: push `media-atlas`, float the input in SystemNix (`nix flake update media-atlas`, the modern form; `--update-input` is a silent no-op on this nix), then the deploy. Queued `[blocked:push]` in `docs/todo/upstream.md`.

## c) NOT STARTED

- The live proof of the toast: a dry run of the live script (`NOTIFY_FAILURE_DRY_RUN=1 <live script> pim-sync.service`) and a real toast from a transient failing oneshot; the CHANGELOG entry from "deploy pending" to live.
- An apply-path test of the hook watch against a fake set (waits for the other session's changes to the hook to settle).

## d) TOTALLY FUCKED UP (this session's own)

1. **A deploy killed by my own wrapper (14:29).** The patient loop exported a PATH without `/run/wrappers/bin`, so the deploy's first `sudo` resolved to the store binary without the setuid bit and the run died in 13 seconds, after both gates had been passed for the first time in hours. The trap was in this session's own rules; the wrapper did not carry it.
2. **Self-inflicted refusals.** Four attempts started the deploy seconds after evaluating a freshly cut worktree, and the entry sample read that evaluation's I/O (24 % and 30 % where the box had read 2 % to 11 % a minute before). Two more were refused because a guard trip was inside the hour, a fact one `cat` of `last-trip` names before any attempt. Both checks are in the loop now (`~/.cache/lg-monitor/tv/dashboard-stop/deploy-patient.sh`), which belongs in the tree as a script the next session can run.
3. **A watcher that could not read the pressure.** The first waiters cut field two of every line of `/proc/pressure/io` and compared a two-line string as a number; their readings were garbage and the first "calm" was believed. The deploy gate then measured the truth. Read the `some` line with `head -n 1`, and test a parser against a known value before a loop trusts it.
4. **A rule whose second leg could never fire.** The first query paired `absent(...)` with the boot time through a plain `and`. Found by reading the query against the engine's matching rules, not by a failing test: no test existed until `promtool` was looked for. A query is code: it gets a test with cases before it is ported.
5. **A lock diff against the wrong day.** The first commit on the atlas module was read as today's 18:10 (it is an earlier day's), a tree "before it" was chosen for a deploy, and a diff of two locks a day apart printed four hundred nodes before the clock in the output was read.
6. **A patch checked and not applied.** The first port of the battery left its patch at `git apply --check`; the fixture test caught it on master within a minute ("the battery does not source lib/tree-distance-gate.sh").
7. **A scratch worktree that would not move.** Two files marked intent-to-add cannot be stashed; the switch was refused and the tree stayed on an old commit for some steps.
8. **Hours between steps.** The session was interrupted six times in this stretch ("got too long"); each resume re-read the state, and the deploys of the calm windows of 06:15 and 09:2x went by between turns.

## e) WHAT WE SHOULD IMPROVE

- **The stale-hash treadmill of the CV shim.** `modules/nixos/services/cv.nix` carries a `vendorHash` for a package whose source floats with every lock wave; it was stale twice in one day here (the fifth and sixth time since 2026-10-27 by the tree's own notes). The hash belongs where the source is, or the shim's drop condition (in the comment above it) needs a date.
- **A deploy entry that reads its own footprint.** The pressure gate samples once at entry; an evaluation that just ended counts. Warming the tree and waiting for the average to settle belongs in the deploy script, not in each operator's memory.
- **A doc pin that fails a release build.** Upstream `media-atlas` compares a committed diagram with its generator in `go test ./...`, so one un-regenerated doc stops every consumer's build. A pin like that belongs to the repository's own check, with the regeneration in the same commit, or the Nix package should skip it by name.

## f) Things to get done next (ranked)

1. **[owner] Push `media-atlas` (`30b2ecc` is one commit ahead of origin).** Then: float the input, section 11, the deploy from a fresh worktree at master. Until then no toplevel of evo-x2 builds.
2. **After the switch:** the live dry run and the transient failing oneshot for the toast; the CHANGELOG entry of the toast to live; `docs/agents/monitoring.md` if the live text differs.
3. **The apply-path VM test** of the hook watch against a fake set.
4. **A quiet-window deploy script in the tree** (the loop of this session, reviewed): `scripts/deploy-when-calm.sh`.

**Harvest of this section:** item 1 is the `[blocked:push]` row in `docs/todo/upstream.md` (not agent-actionable, so not in the queue). Items 2 and 3 stay with this session: the task continues and they are its next steps. Item 4 is deliberately not harvested, because the queue's intake rule asks a session to close as many rows as it mints and this session closed none; the script that would become the row is `~/.cache/lg-monitor/tv/dashboard-stop/deploy-patient.sh` (the two checks a refused attempt taught: the wrapper directory on PATH, and the hour after the guard's last trip).

## g) Questions I can not answer myself

1. Should SystemNix bridge the upstream test until the push, by skipping `TestCatalogArtifactsCurrent` in its Nix build (a stopgap in another session's module, with a lift condition), or should every deploy wait for the push? This session chose to wait and prepared the upstream fix instead.
2. The toast's keywords name causes by the shape of their text (`invalid_grant`, `enospc`, …). Is the list what the owner wants to see in a toast at three in the morning, or should it stop at the first line of the unit's own text?
3. The freshness rule covers one timer. Which other scheduled jobs of this host are watched by nothing but their failures (candidates: the collectors under `_signoz-metrics.nix`, the backup timers)? That is an inventory the owner's Gatus pages answer better than this session can.
