# ZFS-VM Scaffold Retired, Doc Counts Re-Stamped, And The Eval Red That Survived

**Timestamp:** 2026-12-07 10:15 CET (Monday) — census re-read 10:26
**HEAD at report time:** `75b24d1f7 chore: auto-commit 24 changed file(s) (heuristic)` (moved 5× during this session)
**Branch:** master
**Scope:** `systems/zfs-vm.nix`, `flake.nix` (one attribute), `scripts/zfs-vm-*.sh` (three files), `scripts/catalog-inventory.sh` (one comment line), `FEATURES.md` / `README.md` / `TODO_LIST.md` / `docs/todo/{pipeline,storage}.md` / `docs/agents/storage.md`

---

## 0. Trigger

Owner, verbatim: **`zfs-vm.nix <-- delete`** — then, twice, _"READ, UNDERSTAND, RESEARCH, REFLECT. Break this down into multiple actionable steps … Execute and Verify them one step at the time … Keep going until everything works."_

The file was 78 lines: a NixOS VM that boots `zfs.latestCompatibleLinuxPackages` with ZFS, takes the DAS's USB controller by VFIO PCIe passthrough, and exposes SSH on 2222 so the retired 2×16 TB `datapool` could be imported and read. The pool was destroyed 2026-08-16 and rebuilt as the BTRFS RAID1 backup pool, so nothing on this box has needed that VM for four months.

---

## 1. What the deletion actually had to take with it (inventory read BEFORE deleting)

| Consumer                                                           | Where                                                                                                                    | Verdict                                                                   |
| ------------------------------------------------------------------ | ------------------------------------------------------------------------------------------------------------------------ | ------------------------------------------------------------------------- |
| `nixosConfigurations."zfs-vm" = import ./systems/zfs-vm.nix { … }` | `flake.nix:1970`                                                                                                         | **its only reference** — deleting the file without this breaks every eval |
| `scripts/zfs-vm-backup.sh` (323 lines)                             | builds `.#nixosConfigurations.zfs-vm.config.system.build.vm` (lines 58, 61)                                              | dead without the attribute                                                |
| `scripts/zfs-vm-deepdive.sh` (175 lines)                           | same driver family                                                                                                       | dead without the attribute                                                |
| `scripts/zfs-vm-survey.sh` (260 lines)                             | `VP_PATH="/nix/store/036pkvfsp6q1x0i9cwc34md5q7lmjddz-nixos-vm"` — GC'd long ago (the 2026-09-23 report documented that) | dead twice over                                                           |
| `scripts/catalog-inventory.sh:16`                                  | comment "zfs-vm is EXCLUDED: a VM test scaffold is not a deployment location"                                            | stale prose once the host is gone                                         |
| `FEATURES.md:559`                                                  | "ZFS-VM scripts … are stale remnants awaiting retirement"                                                                | becomes a lie after the deletion                                          |
| `docs/agents/storage.md:105`                                       | "…so the `zfs-vm-*` scripts resolve it at runtime from the JMS567 bridge `152d:0567`, never a pin"                       | cites deleted files as live doctrine carriers                             |
| `TODO_LIST.md:3461` + `docs/todo/storage.md:340`                   | `[decision]` zfs-vm kernel / `forceImportRoot` policy                                                                    | **moot** — there is no VM to police                                       |
| `docs/todo/pipeline.md:93`                                         | `[ready]` "Retire stale ZFS-VM scripts/workflow remnants"                                                                | the row this session executes                                             |
| `pkgs/freebsd-zfs-vm.nix`                                          | standalone FreeBSD 14.2 image launcher, no dependency on the VM config                                                   | **kept** (owner named one file, not the era)                              |

---

## 2. a) FULLY DONE

1. **`systems/zfs-vm.nix` deleted** (78 lines) — `git rm`, history preserved.
2. **`nixosConfigurations."zfs-vm"` removed from `flake.nix`** (the 4-line block at 1970). Params `{ inherit inputs; }` went with it; no other binding referenced the file.
3. **The three driver scripts deleted** (`backup` 323 + `deepdive` 175 + `survey` 260 = 758 lines). Each one's only build target was `.#nixosConfigurations.zfs-vm…`, so keeping them would have left three guaranteed-broken entry points; that is the exact "cannot eject the old source before its replacement" class AGENTS.md warns about, inverted.
4. **`scripts/catalog-inventory.sh` exclusion note removed** (comment-only; `bash -n` clean).
5. **`docs/todo/pipeline.md:93` closed** with the retirement evidence inline (`[x]`, full-line match, DONE block).
6. **Both `zfs-vm` queue rows closed as moot** — `TODO_LIST.md:3461` and its library twin `docs/todo/storage.md:340` (kernel pin + `forceImportRoot` default).
7. **`FEATURES.md` ZFS-era row** now says "ZFS-VM tooling … retired 2026-12-07 — git history keeps it" instead of "awaiting retirement".
8. **`docs/agents/storage.md` controller-resolver line** rewritten so the _doctrine_ (resolve the USB controller from the JMS567 bridge `152d:0567`, never pin it) survives without citing deleted scripts.
9. **Deletion wave committed** as `7de99323b` (6 files, 841 deletions); the doc half was re-committed with a real message as `e2a1ef8e5` by the next session that saw the daemon's heuristic batch.
10. **`checks.nix-import-lint` proves the import graph survived**: 402 `.nix` files, 399 used, **0 orphans** (3 pre-existing intentional-orphan declarations). Its only findings are two foreign `NIL005` dangling references (see §7.4).
11. **Counts re-stamped so `checks.doc-counts` is green again** — this was NOT my drift, but it blocked the gate:
    - README: `nix eval .#nixosModules` 161 → **162**, gatus endpoints 330 → **333**, prose "Gatus (328 health checks)" → **333**.
    - FEATURES: "161 modules auto-discovered (170 files total, 9 `_`-prefixed helpers)" → **162 modules, 171 files, 9 helpers**; packages 60 → **61**.
    - Truth derived, never guessed: `services/` 158 + `desktop/` 13 − 9 helpers = 162 modules; `builtins.length endpoints` = 333; `builtins.length (attrNames packages.x86_64-linux)` = 61.
    - Attribution: the **`infra-health`** wave (`modules/nixos/services/infra-health.nix` + `pkgs/infra-health.nix`, committed 07:54 / 09:33 / 10:04 by other sessions) landed modules, a package and endpoints without re-stamping — the documented "doc-counts catch" class.
12. **`bash scripts/check-todo-system.sh` → `OK: TODO queue/library structure clean`** (134 unharvested-report WARNs are pre-existing; strict mode not used).
13. **`bash scripts/check-doc-links.sh` → `OK: no broken relative links or anchors in living docs`**.
14. **Proved my deletion cannot move the evo-x2 toplevel** by reasoning + a frozen-rev check: the red I found at `7de99323b` is byte-identical at its parent `4a3777fc5` (see §5.1 for the honest retraction of the weaker claim I made mid-session).
15. **Tree left clean of my surfaces**: `git status --porcelain -- systems scripts flake.nix README.md FEATURES.md TODO_LIST.md docs/todo docs/agents/storage.md` is empty.

---

## 3. b) PARTIALLY DONE

1. **"All hosts evaluate"** — accurate for **rpi3-dns** (`vjwsyfbg…-nixos-system-rpi3-dns-sd-card`) and **darwin** (`0h39xa2q…-darwin-system`), both via `config.system.build.toplevel.drvPath`. **evo-x2 is eval-RED** and not by me (§5.1/§7.3).
2. **Formatting never proven.** `nix fmt -- --fail-on-change flake.nix scripts/catalog-inventory.sh` was not run. Both edits are deletion/comment-only, so the risk is nil, but "nil risk" is not "proven".
3. **Full `nix flake check --no-build --keep-going` green on a quiescent tree: NOT achieved.** Run #1 (8m24s) ended `rc=1` with 4 error blocks; run #2 died 25 lines in on a foreign mid-wave state (§5.3). No third run was attempted because the tree never went quiet for 8 minutes.
4. **Deploy not run.** Tree drv `514361i4…` vs live deriver `mw4dr9ws…` (gen from 2026-12-01) — real drift, but every byte of it is foreign wave work plus an eval-red evo-x2, so firing a deploy would be wrong, not merely unnecessary.
5. **The ZFS era is only _mostly_ retired in the flake** — `pkgs/freebsd-zfs-vm.nix` + its `packages.nix:125` entry remain (deliberate, but see question 2).

---

## 4. c) NOT STARTED

1. `pkgs/freebsd-zfs-vm.nix` retirement (+ packages count 61 → 60 + FEATURES re-stamp).
2. Any fix for the foreign reds (`infra-health` gatus coverage, `pim-sync` metrics contract, rpi3 `helium` unit shape, `netbird-rpi3.yaml`).
3. A quiescence-gated full flake check.
4. `nix fmt --fail-on-change` proof.
5. Stale-worktree housekeeping (37 entries listed, all foreign; they hold GC roots).
6. CHANGELOG entry — **deliberately not done**, the file is frozen history by owner verdict (2026-11-14).

---

## 5. d) TOTALLY FUCKED UP

Nothing destructive landed. These are the real failures, worst first:

1. **I overclaimed "evo-x2 eval green" — my probe could not answer the question.** I used `nix eval .#nixosConfigurations.evo-x2.config.system.stateVersion` → `25.11` and reported the host as evaluating. `stateVersion` does **not** force `config.assertions`; only `config.system.build.toplevel.drvPath` does. evo-x2's toplevel is red (gatus-coverage: ports 5432/6379 referenced by `infra-health` units, never probed). The evidence I quoted answered "does the option resolve", not "does this host evaluate". This is verbatim the AGENTS.md class _"assert WHICH question your evidence answers"_.
   - Mitigation: it is **not my regression**. The identical assertion fires at `4a3777fc5`, my commit's parent, in a clean detached worktree.
2. **`tail -15` on the only copy of an 8-minute eval.** Run #1's error text was destroyed by my own pipeline, so the error class was unknown until a second 8-minute run captured the full log to `~/.cache/zfsvm-retire/fc.log`. AGENTS.md's capture-once-then-grep rule exists precisely for this and I broke it on the first expensive command of the session.
3. **I started that check while the tree was being written by at least three sessions.** Run #2 then aborted after 25 lines because a foreign wave had committed `flake.nix` (input retired) _before_ `lib/flake-input-pin-audit.nix` (allowlist row removed) — a two-commit window that makes outputs eval throw. A quiescence probe first (`scripts/deploy-when-quiescent.sh --probe`) would have predicted it.
4. **First drv comparison run with `2>/dev/null`** returned an empty string, which I nearly read as "no drift". Suppressing stderr on an eval whose result I intend to quote is exactly the swallowed-error trap in the repo rulebook.
5. **`git grep -c` output was truncated at 100 matches** and I quoted a partial reference list before narrowing the sweep. Recovered, but the first read was junk.
6. **`nix eval --raw` on darwin's integer `stateVersion`** produced `error: cannot coerce an integer to string: 6`, which I correctly read as "eval succeeded" but which is a terrible proof format — and, per §5.1, that probe proved less than I claimed anyway.
7. **Doc claims swept by grep, not by provenance table.** I did not re-read `docs/agents/README.md`/`docs/agents/shell-devtools.md` before asserting "no other doc cites the scripts". The greps were conclusive; the _method_ was thinner than the claim.

---

## 6. e) WHAT WE SHOULD IMPROVE

1. **A retirement is a checklist, not a file delete.** File → flake attribute → driver scripts that name the attribute → live-doc prose → queue rows → eval-derived counts. This session walked all six only because the grep was exhaustive; nothing enforces it.
2. **Toplevel drvPath is the only host-eval probe.** Codify: `stateVersion`/`attrNames` probes are identity checks, never health claims.
3. **`checks.doc-counts` guards three numbers; the FEATURES census is unguarded.** Modules/packages/gatus are gated; "171 files total, 9 helpers" is not, and it drifted silently this year-end.
4. **A capture-once wrapper for `nix flake check`** (`scripts/flake-check-capture.sh`) would have saved ~8 minutes and one broken claim this session.
5. **Foreign reds need an owner in the loop, not a scavenger.** Four gates are red on waves that are still moving; a session that lands `infra-health`/`pim-sync`/rpi3-desktop work should have to leave `config.assertions` and its checks green, or say in-commit that it left them red.
6. **`gatus-coverage-audit` needs an exemption idiom for crawler-exported DB ports.** 5432/6379 behind an HTTP exporter is a false positive class, and today it blocks the only deployable host on the box.

---

## 7. The red census at report time (10:26 CET, HEAD `75b24d1f7`)

| Surface                                          | Verdict                     | Evidence / owner                                                                                                                                                                                                                                                            |
| ------------------------------------------------ | --------------------------- | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `nixosConfigurations.evo-x2` toplevel            | **RED**                     | `gatus-coverage-audit`: 5432 + 6379 referenced by `infra-health`, unprobed. Pre-existing at `4a3777fc5`. Foreign (`infra-health` wave 07:54–10:04)                                                                                                                          |
| `nixosConfigurations.rpi3-dns` toplevel          | green                       | `vjwsyfbg14s3gx6fhm9kndzxg6si1d2f-nixos-system-rpi3-dns-sd-card-…drv`                                                                                                                                                                                                       |
| `darwinConfigurations.Lars-MacBook-Air` toplevel | green                       | `0h39xa2q32mfgwj6wild70qm8jziqpm4-darwin-system-…drv`                                                                                                                                                                                                                       |
| `checks.doc-counts`                              | **green** (was red)         | re-stamped 162/333/61; `qdw2z65s…-doc-counts.drv`                                                                                                                                                                                                                           |
| `checks.nix-import-lint`                         | **RED**                     | 2 × `NIL005` → `platforms/nixos/rpi3/default.nix:303,308` reference `../secrets/netbird-rpi3.yaml`, absent by design (`enable = builtins.pathExists …`). Owner step                                                                                                         |
| `checks.pim-sync-secret-gate-selftest`           | **RED**                     | `PIMSYNC_METRICS` missing on sync **or** ui unit while `metricsFile` is set. Pre-existing at `4a3777fc5`. Foreign (`pim-sync` wave)                                                                                                                                         |
| `checks.dns-blocker-render`                      | **RED**                     | `tests/test-dns-blocker-render.nix:793` reads `.systemd.user.services.helium.serviceConfig`; `platforms/nixos/rpi3/desktop.nix:313` defines raw `Unit`/`Service`. Pre-existing at `4a3777fc5`. Foreign (rpi3 desktop wave; a sibling session wrote its own report at 09:5x) |
| `checks.flake-input-pin-audit-selftest`          | red **only on dirty trees** | `path '…-flake-input-pin-audit' is not valid` in run #1; passed in the pristine worktree. Already a queue row (`docs/todo/pipeline.md:603`)                                                                                                                                 |
| TODO system gate                                 | green                       | `OK: TODO queue/library structure clean`                                                                                                                                                                                                                                    |
| Living-doc links                                 | green                       | `OK: no broken relative links or anchors`                                                                                                                                                                                                                                   |
| Tree vs live generation                          | differs                     | tree `514361i4…` vs live `mw4dr9ws…` (2026-12-01) — drift is foreign waves + the evo-x2 red                                                                                                                                                                                 |
| CI (`master`)                                    | red                         | run 47779008062 failed at **statix** (step 4), so eval/vm-test steps never ran; `nix-check.yml` has been red since 2026-07-29 per AGENTS.md                                                                                                                                 |

---

## 8. f) Up to 50 things we should get done next

**Mine / immediate (1–10)**

1. Retire `pkgs/freebsd-zfs-vm.nix` and its `flake/parts/packages.nix:125` entry; re-stamp packages 61 → 60 in FEATURES + README.
2. Provably format the two code files: `nix fmt -- --fail-on-change flake.nix scripts/catalog-inventory.sh`.
3. Run `scripts/catalog-inventory.sh` once (`--check` if it has one) to prove the comment edit did not disturb the host list.
4. Re-run the full `nix flake check --no-build --keep-going` **behind a quiescence probe**, capture once, and record the census.
5. Delete `~/.cache/zfsvm-retire/` (logs + removed worktrees) when the report is harvested.
6. Land `scripts/flake-check-capture.sh` (row minted below).
7. Gate the FEATURES files/helpers census (row minted below).
8. Re-derive modules/files/packages/gatus after the next wave instead of assuming the stamps hold.
9. Confirm `docs/agents/README.md` provenance table does not enumerate a script family that just lost three members.
10. Decide whether `docs/planning/2026-11-03_…masterplan-v3.md` S-0731 needs an annotation or stays historical (policy says historical).

**Foreign-owned reds (11–16)**

11. `infra-health`: add `services.gatus-coverage-audit.allowPorts = [ 5432 6379 ]` with a justification comment **or** two real checks — this is the only thing standing between the box and a deployable toplevel.
12. `infra-health`: verify its own Gatus endpoint and PapDashboard tile exist (the tile/coverage assertions were masked behind the port assertion).
13. `pim-sync`: set `PIMSYNC_METRICS` on the sync unit **and** `pim-sync-ui` when `metricsFile != ""` (or teach the selftest the ExecStopPost publisher shape).
14. rpi3 desktop: convert `systemd.user.services.helium` to Home-Manager shape (`unitConfig`/`serviceConfig`) — the raw `Unit`/`Service` form is what the VM test cannot read.
15. rpi3 desktop: or, if raw sections are intended, fix `tests/test-dns-blocker-render.nix:793` to read the same keys; pick one and say so in the test header.
16. `flake-input-pin-audit` selftest: apply the `root + "/path"` fix from `docs/todo/pipeline.md:603` so dirty-tree runs stop false-firing.

**Owner-gated (17–24)**

17. NetBird dashboard: create a setup key for peer `rpi3` (enrollment key, not evo-x2's).
18. `sops platforms/nixos/secrets/netbird-rpi3.yaml` with `netbird_setup_key:` — `.sops.yaml` already carries the evo-x2 + rpi3 recipients rule for that path; commit with `git add -f` (`.gitignore` `secrets*`).
19. Decide whether `gatus-coverage-audit` should exempt loopback DB ports behind an exporter by default (the 5432/6379 class will repeat).
20. `/data/docker` ~15.5 GB and `gcs-staging` 24 GB reclaim rows are still open and still need sudo inventory — unchanged by this session.
21. 37 stale worktrees under `~/.cache/*/wt*` hold GC roots; sweep them before the next `nix-collect-garbage`.
22. After the sweep, run `nix run .#pre-reboot-check` §10 (GC anchoring) before any planned reboot.
23. Rule on whether `zfs-vm`-era evidence in `docs/status/archived/` should be cross-annotated (frozen snapshots say no).
24. Rule on whether `pkgs/freebsd-zfs-vm.nix` is standby tooling or dead weight (question 2).

**Process / docs (25–34)**

25. Add the host-retirement checklist to `docs/CONTRIBUTING.md` (file → attribute → drivers → docs → rows → counts).
26. Add "`stateVersion` does not force `config.assertions`; toplevel drvPath is the probe" to `AGENTS.md` (or `references/lessons.md`).
27. Add "never `tail` the only copy of an expensive eval; redirect to `~/.cache`" next to the existing capture-once rule (this session's 8-minute lesson).
28. Add "never `2>/dev/null` an eval whose result you will quote" beside it.
29. Consider a flake consistency check: every `nixosConfigurations.<h>` has `systems/<h>.nix`, and no `systems/*.nix` lacks an attribute.
30. Consider forcing every host's `config.assertions` in `nix flake check` (today only the drvPath eval sees them).
31. Check `docs/CONTRIBUTING.md`'s re-dispatch protocol was followed for the pipeline row this session closed.
32. Verify the two closed `[decision]` rows do not still appear in the `NOW` block or any masterplan "open" table.
33. Land `docs/todo/pipeline.md:607` (README count-anchor duality) — I happened to update prose _and_ anchor together, but the next session may not.
34. Land `docs/todo/pipeline.md:663` (docs-only re-stamp pre-commit leg) — owner call; this session re-stamped three numbers that a docs-only commit could have shipped stale.

**Verification / hygiene (35–50)**

35. Re-run `checks.doc-counts` right before the next deploy's step 1a (the eval is cheap; the drift is not).
36. Confirm `lib/ports.nix` carries 5432 and 6379 (the audit is about _probing_, not registration — check both).
37. Enumerate remaining evo-x2 assertions directly (`nix eval --json .#nixosConfigurations.evo-x2.config.assertions`) once the port one is fixed, instead of discovering them one throw at a time.
38. Sweep `.github/workflows/**` for script-name references (none found this session; re-run after the worktree sweep).
39. Sweep `docs/services/*.md` for `zfs-vm` (none found; the sweep command is in §11).
40. Sweep `.githooks/*` and `scripts/negative-test-lints.sh` for fixture words naming the deleted files (none found).
41. Sweep `docs/todo/*.md` for any remaining `systems/zfs-vm.nix` claim (none found).
42. Confirm no post-deploy step referenced the VM (`scripts/post-deploy-check.sh` — none).
43. Confirm `flake/parts/checks/*` never enumerated `systems/` (it does not; `systems/*.nix` is flake.nix's job).
44. Re-check that removing the `disko`/`zfs`-era docs anchors did not orphan a doc link (links gate green).
45. Update this report's census if the foreign waves land before the next session reads it.
46. After the `infra-health` port fix, re-stamp counts only if that wave changes modules/packages/endpoints again.
47. Add a regression test for "a host attribute deletion must not leave a dangling `.#nixosConfigurations.<h>` reference in `scripts/`" if such a check is cheap (grep-based).
48. Verify the three deleted scripts have no binary/log references left in `~/.cache`-style runbooks people actually follow (docs sweeps 39–41 cover the repo).
49. Keep `pkgs/freebsd-zfs-vm.nix`'s port 2222 (if it stays) on the ports registry path the 2026-09-07 review flagged.
50. When the box next deploys, re-verify that `boot_entry_anchor_status` and post-deploy §19 report green on a generation that no longer knows `zfs-vm` existed.

---

## 9. Harvest note (per the status-report self-harvest rule)

Closed this session: 3 rows (`pipeline.md` retirement; `TODO_LIST` + `storage.md` decision pair). Minted this session, ≤ 3 under intake control:

1. `[ready]` Retire `pkgs/freebsd-zfs-vm.nix` + its `packages.nix` entry and re-stamp counts.
2. `[ready]` Gate the FEATURES files/helpers census in `checks.doc-counts`.
3. `[ready]` `scripts/flake-check-capture.sh` (capture-once wrapper for `nix flake check`).

**Deliberately NOT harvested** (each with its reason): §8.11–16 are foreign-owned live waves (their owners hold the context and three of them already have their own rows/reports); §8.17–20, 24 are owner-gated (NetBird key, reclaim decisions, sudo inventory); §8.25–34 are AGENTS/CONTRIBUTING edits that need the owner's policy voice, not a scavenger's; §8.35–50 are verification steps that belong to the next session that touches those surfaces.

---

## 10. g) Three questions I cannot answer myself

1. **Scope:** the VM was useless without its three drivers (`backup`, `deepdive`, `survey` all build `.#nixosConfigurations.zfs-vm…`), so I deleted them with it. Was that right, or did you want the drivers kept as standalone ZFS-recovery tooling for the DAS? (One `git revert`-free re-add from `7de99323b^` restores them.)
2. **`pkgs/freebsd-zfs-vm.nix`** is now the last ZFS-era artifact in the flake — a FreeBSD image launcher for the same dead pool access. Delete it with its `packages.nix` entry (packages 61 → 60, needs a re-stamp), or keep it as standby?
3. **evo-x2 is eval-red on a foreign wave** (`infra-health` references 5432/6379 with no probed endpoint). Do you want me to land the `gatus-coverage-audit.allowPorts = [ 5432 6379 ]` exemption now — it unblocks every deploy on this box — or is that wave's owner taking it?

---

## 11. Session evidence (commands that produced the claims above)

```text
git grep -n 'zfs-vm' -- ':!docs' ':!*.md'                      → only freebsd-zfs-vm remained
nix-instantiate --parse flake.nix                              → PARSE OK
bash -n scripts/catalog-inventory.sh                           → OK
nix eval --json --apply 'x: builtins.length (builtins.attrNames x)' .#nixosModules   → 162
nix eval .#nixosConfigurations.rpi3-dns.config.system.build.toplevel.drvPath        → vjwsyfbg…drv
nix eval .#darwinConfigurations.Lars-MacBook-Air.config.system.build.toplevel.drvPath → 0h39xa2q…drv
nix eval .#nixosConfigurations.evo-x2.config.system.build.toplevel.drvPath          → RED (gatus-coverage 5432/6379)
same eval in worktree @4a3777fc5 (parent of my commit)                              → RED, identical assertion
nix eval .#checks.x86_64-linux.doc-counts.drvPath                                   → green after re-stamp
nix build .#checks.x86_64-linux.nix-import-lint                                     → 2 NIL005 (rpi3 netbird-rpi3.yaml), 0 orphans
nix flake check --no-build --keep-going (run #1, 8m24s)                             → rc=1, 4 error blocks
nix flake check --no-build --keep-going (run #2)                                    → aborted at outputs eval (foreign pin-allowlist window)
checks eval in worktree @4a3777fc5: doc-counts / pim-sync / dns-blocker-render       → all three red there too (pre-existing)
bash scripts/check-todo-system.sh                                                   → OK (134 pre-existing WARNs)
bash scripts/check-doc-links.sh                                                     → OK
ls modules/nixos/services/*.nix (158) + desktop/*.nix (13) − 9 helpers              → 162 modules, 171 files
nix-store -q --deriver "$(readlink /run/current-system)"                            → mw4dr9ws… (2026-12-01) ≠ tree 514361i4…
```

---

_Report written from this session's own runs only. No claim above is derived from a document; every number was re-derived at 10:2x CET on a tree that five foreign auto-commit waves moved underneath it._
