# Deploy-wave preparation: crm unfree chain published, media-atlas floated, two real bugs fixed, deploy waiting on the trip gate — status 2026-12-06 12:20 (evo-x2)

Session began 2026-12-06 10:41 CET, continuing the 2026-12-05 unfree-crm session
(`docs/status/2026-12-06_07-48_deploy-chain-unfree-crm-fixed-published-lock-floated-keepgoing-one-media-atlas-root-full-status-self-review.md`).
Owner directive at session start: "get this all done", with the standing rule that
this session manages rather than types (subagents on `zai/glm-5.3-flash`, one item
per prompt, single commands run directly).

## §a. State on entry, verified rather than assumed

| Fact                     | Value                                                                                             | How read                                            |
| ------------------------ | ------------------------------------------------------------------------------------------------- | --------------------------------------------------- |
| HEAD                     | `9e19ff220` → `b6a064f19` → … → `76e342a8f` (moved 6× during the session, all daemon doc commits) | `git log --oneline`                                 |
| `flake.lock` crm         | `97e646f5` (the allowUnfree fix, pushed by the 2026-12-05 session)                                | `python3` over the lock                             |
| `flake.lock` media-atlas | `36dadcb` (floated by a parallel session at 10:20, daemon commit `cfb0fa272`)                     | same                                                |
| Running generation       | gen 1039, `vfysz5w17sznbkf7sn351pkbwvzwd3vz-nixos-system-evo-x2-27.05.20261129.e713fda`           | `readlink /run/current-system`                      |
| Running crm-server       | `kith-crm-cf27e793…` (predates the crm lock work)                                                 | `readlink -f /run/current-system/sw/bin/crm-server` |
| Running atlas            | API-key build `atlas-15d7cac` (hub not yet flipped to session login)                              | runbook + unit history                              |

The 07:48 report's "keep-going owed at HEAD" was already answered by a parallel
session: it built the toplevel green at `cfb0fa272` (10:25:21) and the artifact is
real, not just a log line: `/nix/store/svfxbx36l746kg9gyv8qgcpmca4v40wm-nixos-system-evo-x2-27.05.20261201.c555305`
exists in the store. That rev is HEAD~1 with a docs-only delta, so the claim held
for the tree at the time.

## §b. The battery dry-run: one failure, and it was not a defect

`nix run .#pre-deploy-check` 11:01:28 → 11:51:22 (50 min) at HEAD `48a1141`:

```
=== Summary: 149 passed, 8 warnings, 1 failed ===
❌ DEPLOY BLOCKED — fix failures above before deploying
```

The single failure was §11's own race detector, not a code fault:

```
✗ eval-relevant tree MUTATED during §11 (48a1141 → 52333f1) — the FOD verdict is void for the new tree; re-run §11
```

A parallel session landed `llama-chat.nix` (+8 lines, router mode), a new
`flake/parts/checks/integration-manifest.nix`, `tests/test-dns-blocker-render.nix`
and two script changes mid-battery. That is the documented deploy-vs-executor race,
and it is correct behaviour: the verdict genuinely was void.

Warnings carried forward (none blocking, all known): running nixpkgs (`e713fda`) ≠
pinned (`2786a2a7`), the known-benign `nix flake check --no-build` class, 16 failed
units, three ExecStart binaries "not built yet" at battery time, 18 GiB in the home
Trash (extents pinned through snapshots), and `check-contact-registry-drift.sh`
absent (degrade-WARN).

§19 passed outright, which is worth recording because it is the secret gate:
`sops-install-secrets -check-mode=sopsfile` green, live host key bound to its
`.sops.yaml` recipient (`age133ckftly…`), and all 44 repo sops files decrypt with
the live host key.

## §c. Two real bugs found and fixed (both ride this deploy)

**1. `rust-cache-gc` died before doing anything (found from its journal, fixed).**
The unit failed every run since 2026-12-06 05:15 with
`line 133: local: can only be used in a function`. The orphan sweep's pass 2
(`modules/nixos/services/rust-cache.nix`, previously line 580) is TOP-LEVEL script
code, not a function, and used `local -a art=(…)`. The sibling use at line 523 is
inside `sweep()` and is correct. Fix: drop `local` in pass 2 (a three-line comment
records why, because the trap is easy to reintroduce). Proven by parsing the module,
rendering `config.systemd.services.rust-cache-gc.script` through a full evo-x2 eval
and `bash -n`-ing it, then by a full toplevel build (system-units runs shellcheck on
unit scripts, so a build is the real gate, not a parse check).

**2. `monitor365-pool-copy` EACCES was a tmpfiles-semantics bug, not a permissions
accident.** The unit runs as `monitor365-server`; the destination parent
`/mnt/pool/services/monitor365` is live `0700 monitor365:monitor365`, so the unit
cannot even traverse it, and `cp` reported the failure against the DESTINATION path
(`cannot stat '<dest>': Permission denied`), which reads like a source problem and
is not one. The module's `d … 0711 monitor365 monitor365` rule never fixed it
because `d` only modes a directory it CREATES, and the upstream agent's
`ExecStartPre = mkdir -p` (with `UMask=0077`) had already created this one 0700:
every tmpfiles run since 2026-10-27 has been a no-op. Fix: add a `z` rule for the
same path (`z` re-modes a path that EXISTS; `Z` would recurse and is deliberately
not used), and correct the comment that claimed the `d` rule was doing the job.
Verified at eval that both lines render
(`d … 0711 …` and `z … 0711 …` in `config.systemd.tmpfiles.rules`); the runtime
proof (that systemd-tmpfiles does not dedupe the `z` away against the `d`) is
post-deploy, with `sudo systemd-tmpfiles --create` + `stat` and then a forced copy
unit run.

## §d. Diagnoses that needed no code change

- **`crm-alarm-memory-budget` alarms every 10 min on a stale binary.** The deployed
  unit still compares a raw cumulative `pswpin + pswpout` against 10 000 pages
  ("355921 swap pages since start"); HEAD has carried a normalized
  `swap_rate >= 1000 pages/s` predicate (and `PEAK_PER_LEDGER = 3.0`) since
  `111dab36c` (2026-12-04). Live budget verdict is GREEN: `memory.high` 8.00 G
  (80 % of the 10 G max), `need` 3.59 G, `memory.high events 0`, `NRestarts=0`, and
  the measured rate is ~1 page/s over the uptime, ~3 000× under the threshold. The
  deploy is the fix; the alarm's own "raise MemoryMax" advice was wrong.
- **17 failed units at census, 0 blanket-reset artifacts.** All 17
  `StateChangeTimestamp`s are distinct (23:30 → 10:46), so the list is genuine
  accumulated failure, not a `reset-failed` sweep. 15 are chronic; 2 are new
  (`bank-sync-paperless` rejecting 3 old Wise statements at the Paperless API, and
  `rust-cache-gc`, fixed in §c). Notable chronic ones worth their own rows:
  `borgbackup-job-hetzner` never ran (no StorageBox SSH key in
  `borg-offsite-key-check`), `nix-optimise` dies on a dangling store path, and
  `forgejo-restore-drill`/`inboxclean-backup`/`cvagent-scan` all hit
  `TimeoutStartSec`. Census: `docs/status/2026-12-06_11-00_failed-units-census-pre-deploy.md`.
- **The red CI run is auth, not breakage.** Run 47532735262 (`Go deps audit`) fails
  in `scripts/audit-go-deps.sh:83-88` on `nix eval of input outPaths failed`; the
  JSON is evaluable locally (111 input outPaths), and the sibling `nix flake check`
  run exposes the real error: GitHub returns 404 for
  `LarsArtmann/go-structure-linter/tarball/3c9cace…` because
  `NIX_GITHUB_RO_TOKEN` cannot read the owner's private repos. 8 of the last 10
  runs are red, and every green one is a workflow that touches no private input.
- **Row 1306 (`deploy exited code=0` on a refused battery): two hypotheses dead.**
  The EXIT trap's `return "$code"` does not rewrite the status (tested: `exit 7`
  through the same trap shape yields 7), and bash does not run an EXIT trap in
  `$( … )` command substitutions or `( … )` subshells (both tested live). The
  anomaly stays open with those two eliminated.

## §e. Build proofs at the final tree

| Rev                                      | Command                                        | Result                      |
| ---------------------------------------- | ---------------------------------------------- | --------------------------- |
| `9abd65838` (frozen worktree)            | `nix build --no-link --keep-going .#…toplevel` | rc 0, 11:55:07, `prrm0vv1…` |
| `9abd65838` (main tree)                  | same                                           | rc 0, 11:55:27, `xwkx5dlw…` |
| `76e342a8f` (main tree, + both §c fixes) | same                                           | rc 0, 12:15:38, `8cis6q28…` |

`nix fmt -- <changed .nix files>` reports 0 changed on every pass.

## §f. What this deploy carries (one wave, unavoidable)

Any deploy from a green tree ships all of it, because the host config is one
closure:

1. **crm `97e646f5`** — `kith-crm-97e646f5…` replaces `kith-crm-cf27e793…`; this is
   the first buildable crm since the unfree licence regression at `bd1c8c4`, and it
   carries the `DeriveDeployment` compile fix from `20ca839f`.
2. **media-atlas `36dadcb`** — the hub flips from the retired API-key build to the
   session login. **Owner action, first come first served: open
   `https://map.home.lan` immediately after the switch and register the passkey**
   (registration is open, one account slot), then delete
   `/var/lib/media-atlas/hub-api-key`. Anonymous `/api/assets` must answer 401.
3. **llama-chat router mode + the parallel session's integration-manifest checks** —
   landed in tree by another session, documented there as not yet deployed.
4. **§c's two bug fixes** — `rust-cache-gc` runs at all again; `monitor365-pool-copy`
   can cross its state dir.
5. **PMA** — the read-only-GOCACHE fix (`6e69c1551`, `f0020a01c`, `f9eaf2f5c`) is in
   this closure, so the daemon should resume committing Go repos; prove it with
   `journalctl -q -u projects-management-automation.service --since -2h | rg 'project=/home/lars/projects/(crm|go-)'`.

## §g. Why the deploy had to wait

The guard tripped at 12:11:09 (io PSI some avg60 32-53 %, disk busy > 90 %, a
`usb-storage` task in D state — the freeze-#68 shape), and `deploy.sh`'s
trip-recency gate refuses any deploy inside 60 minutes of a trip with exit 12 unless
`DEPLOY_FORCE_PRESSURE=2` is set. That token is not used: freeze #40 is the recorded
cost of forcing into a trip-recent window (io avg60 98.9 %, activation hung, WDT
death 9 minutes later). The battery run itself contributed to the 12:11 trip, which
is the honest cost of dry-running a 50-minute battery outside the deploy.

Earliest compliant window: 13:11. Verification after the switch:

- `deploy exited code=` must not be 0 on a refusal;
- `readlink /run/current-system` == newest `system-<n>-link` by NUMBER;
- the log carries `✓ Boot-entry anchored` (or the repaired form);
- `systemctl show crm-server -p ExecStart` names `kith-crm-97e646f5…`;
- `systemctl show media-atlas -p ExecStart` names `atlas-36dadcb`, and
  `post-deploy-check`'s media-atlas auth gate leg reports the closed gate
  (anonymous `/` 200 with the `MediaAtlas` marker, anonymous `/api/assets` 401);
- `stat -c %a /mnt/pool/services/monitor365` == 711, then a forced
  `monitor365-pool-copy` run exits 0;
- `crm-alarm-memory-budget` stops alarming (normalized predicate now deployed);
- a PMA `committed` line for a Go repo.

## §h. Follow-ups: harvested by reference, none minted

Every follow-up below already has a row; this report adds pointers rather than new
queue lines (intake control: no new rows without closing one):

- **HARVESTED** — `nix-optimise`'s vanishing store path: `docs/todo/pipeline.md`
  "nix-optimise exits 1 when a source store path vanishes mid-run" (watch, repeated
  2026-11-29; the fix is tolerate-or-order, still owed).
- **HARVESTED** — `crm-server`'s live 1 GiB cap (this deploy raises it to the in-tree
  `MemoryMax = "10G"`): `docs/todo/stability.md` §17 sweep row's crm clause, and the
  NOW bullet "Deploy the crm-server memory-budget fix and start the unit with live
  verification".
- **HARVESTED** — offsite backups have never run (missing StorageBox key):
  `docs/todo/storage.md` "Offsite Borg: replace the unloadable borg_ssh_key secret —
  zero archives since the 2026-11-16 go-live" (owner holds the key material; it is
  already a NOW bullet).
- **HARVESTED** — `rust-cache-gc` as a whole (its fixture suite also covers the sweep
  legs): `docs/todo/storage.md` "Fixture-test rust-cache-link-projects +
  rust-cache-gc v2 as flake checks". The `local` bug fixed in §c is a new instance of
  the reason that row exists (the legs had never been executed end to end).
- **HARVESTED** — `deploy exited code=0` on a refusal: `docs/todo/pipeline.md` row for
  it, whose `docs-when-quiescent` classification risk is unchanged; §d adds two
  eliminated hypotheses.
- **Deliberately NOT harvested (idea, not an ask):** a "which unit's check body is
  stale on the host" drift signal would have surfaced the crm alarm two days early.
  It needs an owner decision on shape (a textfile metric carrying each check script's
  store path, versus a `restartTriggers`-style self-report), so it belongs in a
  discussion, not the dispatch queue.
- **Rides this deploy, row follows only if the proof fails:** the `z` tmpfiles rule
  for `/mnt/pool/services/monitor365` (§c.2) is verified at eval; its runtime proof is
  the post-deploy `stat` plus one forced copy run. No row is minted while the proof is
  the next thing this session does.
- 18 GiB in `/home/lars/.local/share/Trash` pins extents through every snapshot;
  emptying it is owner-side and already a battery WARN.
- The red CI workflows share one root: the CI token cannot read the owner's private
  flake inputs. Until `NIX_GITHUB_RO_TOKEN` is provisioned, CI is not a gate (plan v6
  T02, already a NOW bullet).

## §i. The deploy ran: gen 1040, rc 0, both anchors, 29 minutes

A fire-check belt ran before the switch (trip age >= 3600 s, no live deploy holder)
and the deploy started 13:28:10 at HEAD `c0115286f`, finishing 13:57:25 with
`deploy rc=0`. It re-triggered the trip gate once more on the way in (12:27:47), so
the scheduled 13:28 start was the first compliant window; the earlier 12:11 trip was
caused by the dry-run battery itself (see §b), which is the cost of dry-running a
50-minute gate outside the deploy.

Structure of the run: battery 13:28 → ~13:33 (fast this time: the FOD set was already
realised and receipted by the 11:01 dry run, so §11 was minutes, not 50), build
seconds (the toplevel was pre-built at 13:13:55), switch ~13:36, boot-entry anchor
`✓` at line 595, provisioner restarts and `dnsblockd` reload, post-deploy smoke
finishing 13:57.

## §j. Post-deploy verification (each read from the live unit, not from the tree)

| Claim                      | Command                                                                             | Result                                                                                                    |
| -------------------------- | ----------------------------------------------------------------------------------- | --------------------------------------------------------------------------------------------------------- |
| profile anchored           | `readlink /nix/var/nix/profiles/system-1040-link` vs `readlink /run/current-system` | both `8rm2iz9f6barji8338k0rqv5xkwxh7dd-nixos-system-evo-x2-27.05.20261201.c555305`                        |
| boot entry anchored        | deploy log line 595                                                                 | `✓ Boot-entry anchored: the loader's preferred entry boots the running system`                            |
| crm at the fixed rev       | `systemctl show crm-server -p ExecStart`                                            | `kith-crm-97e646f5bf03e37a82be178458a8cc8798a19064`                                                       |
| crm memory cap raised      | `systemctl show crm-server -p MemoryMax`                                            | `10737418240` (10 GiB; was 1 GiB live)                                                                    |
| media-atlas flipped        | `systemctl show media-atlas -p ExecStart`                                           | `…-atlas-36dadcb/bin/atlas serve --auth-public-url https://map.home.lan --auth-max-users 1`               |
| atlas auth gate CLOSED     | probe lib against `https://map.home.lan`                                            | page 200 with the `MediaAtlas` marker, anonymous `/api/assets` 401                                        |
| `z` tmpfiles rule works    | `stat -c %a /mnt/pool/services/monitor365`                                          | `711` (was `700`)                                                                                         |
| pool copy unblocked        | `sudo systemctl start monitor365-pool-copy`                                         | `Result=success`, `ExecMainStatus=0`, 7.35 GB copied, "off-NVMe leg fresh"                                |
| rust-cache-gc fix deployed | `bash -n` + grep on the live `ExecStart` script                                     | only the two in-function `local`s remain                                                                  |
| crm alarm fixed live       | `journalctl -u crm-alarm-memory-budget` 14:03:11                                    | `PASS memory budget: … need 4.31G (3.0x ledger) … swap pages 0 (0.0 pages/s)`                             |
| PMA Go-commit hold gone    | `journalctl -u projects-management-automation`                                      | `committed via heuristic fallback project=/home/lars/projects/nsfw-classifier hash=ee066da3…` at 14:07:31 |

**Owner action still outstanding, in order:** register the passkey on
`https://map.home.lan` (one account slot, open registration), then delete
`/var/lib/media-atlas/hub-api-key`.

## §k. Regression this deploy exposed: llama-chat router mode starves its own socket

The deploy's own smoke caught it (four FAILs), and it is a real user-facing break,
not smoke noise:

```
FAIL llama-chat router - /v1/models unreachable on the manifest port
FAIL llama.home.lan → 502 (auth gateway BROKEN - check oauth2-proxy)
```

Diagnosis, all read from the live units: `llama-chat.service` runs the new
`atlas`-wave router build listening on `127.0.0.1:8851` and answers `/v1/models`
itself (200, both presets `"status":{"value":"unloaded"}`). The public socket
`llama-chat.socket` (8850, `Accept=yes`) hands each connection to a
`llama-chat@<conn>.service` bridge, and the bridge now sits in `psi-wait-gate`
(`--psi-max 30`) BEFORE it dials, because router mode moved the storm guard into the
request path. The socket's `MaxConnections = 4` was sized for bridges that dial and
exit immediately ("beyond that, connections queue in the backlog, never refused" —
false in this posture). Live at 14:04: `MaxConnections=4`, `NConnections=4`,
`RefusedConnections` climbing, io PSI some avg10 85.94 % / avg60 80.88 %, and a
client gets `curl: (56) Recv failure: Connection reset by peer` immediately instead
of queueing. A manual run of the same bridge binary shows the intended behaviour
(`WAIT: llama-chat-request — IO PSI some avg10=89.97% >= 30% … queued clients keep
waiting`), so the bridge is fine; the socket is the failure surface.

Fix landed in tree and proven (`nix build` rc 0, 14:07:35):
`MaxConnections = 64` with a comment that corrects the false premise. **Not
deployed** — it rides the next switch. Still owed (and the reason a row was minted):
the gate threshold. On this box io PSI `some avg10` sits above 30 % for most of a
working day, so every read-only request (`/v1/models`, `/health`, which can never
spawn a 23.4 GB load) queues behind a gate meant for model-spawning calls. Either
raise `--psi-max` or make the gate endpoint-aware; that is the ADR-010 author's call,
not a silent retune.

Other smoke FAILs, triaged and not mine: `bank-sync` (:8097 unreachable, `/metrics`
unreachable, sync errors, `banksync.home.lan` 502, and its `bank-sync-readiness-gate`
ExecStartPost exit 1 at 13:39) is the chronic bank-sync failure tracked in its own
runbook; `pim-sync` exit 1 at 13:39:40 is the known revoked Google token; the two CV
render legs are marked `STORM-SUSPECT` by the smoke itself at io avg60 78 %; and
`tq-agent-pool` was in `stop-sigterm` (33 tracked agents draining under its 45-minute
stop timeout) when read at 14:09, i.e. a graceful drain, not a crash.

## §l. Self-review

The battery dry-run was the right call and still cost a full trip window: it both
found the §11 tree-mutation race and caused the 12:11 trip that pushed the deploy an
hour. Dry-running a 50-minute gate outside the deploy is only worth it when the gate
is likely to fail; next time, check whether a parallel session is committing first.

Two fixes (rust-cache-gc, monitor365 `z`) and one mitigation (MaxConnections) came out
of reading journals the smoke did not mention, which is where the value was: the
`local`-outside-function bug had killed that unit for 9 hours and the EACCES had been
"fixed" by a no-op tmpfiles rule since 2026-10-27.

Not done, deliberately: no `DEPLOY_FORCE_PRESSURE` token, no live drop-in hack for the
llama socket (the permanent fix is in tree and a `/run` override would have masked it
while leaving the same 502, because a queued request still times out in caddy), no
retune of `--psi-max` without the author's call, and no row minted for items that
already had one (§h).

## §m. AMENDMENT (2026-12-06 18:34): §k's root cause was wrong

§k called the 502 a `MaxConnections = 4` saturation caused by a `psi-wait-gate` holding
four bridges under io PSI > 30 %. The 18:34 re-test contradicts the causal claim: with io
PSI `some avg10` 20.79 (below the 30 % threshold), `llama-chat.service` listening on
127.0.0.1:8851 and the socket at `NConnections=0`, two probes were enough to take
`NConnections` back to 4 and every request still failed instantly
(`curl: (56) Recv failure: Connection reset by peer`, `llama.home.lan` 502). The latched
bridges are `SubState=running`, `ExecMainStatus=0`, and produce ZERO journal output,
while the same binary run by hand prints
`WAIT: llama-chat-request — IO PSI some avg10=89.97% >= 30% … queued clients keep waiting`.
So saturation is a symptom and the delta is unit-side (the two dependencies the router
gate added: `curl` and `psi-wait-gate`), not pressure and not the connection ceiling.

`MaxConnections = 64` (committed `ce51202bf`, builds rc 0) stays as a correctness fix for
the "beyond that, connections queue in the backlog, never refused" comment it disproves,
but it is explicitly NOT the fix for the outage; the outage needs the gate split-test and
the endpoint-aware gate. Full correction and the 50-item follow-up list:
`docs/status/2026-12-06_18-34_deploy-gen1040-outcome-llama-router-socket-outage-self-review-status.md`
§d.1 and §f.
