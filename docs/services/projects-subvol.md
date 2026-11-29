# ~/projects Samsung Subvolume (Set B)

`/home/lars/projects` — 342 repos, ~55 GiB payload — on the Samsung 970 EVO
Plus (`tlc` fs, by-label; nvme enumeration flips across boots) as subvolume
`users/lars/projects`, mounted at the SAME path (path-invariant: every
consumer path, symlink, unit WorkingDirectory, and flake `git+file://` input
resolves unchanged). Plan of record:
`docs/planning/2026-10-28_projects-samsung-subvol-migration.md`.

- **Mount**: `platforms/nixos/system/snapshots.nix` (`projectsHomeMount`),
  plain fstab mount (NOT automount — activation writes under an unmounted
  mountpoint are the shadow-dir class), `subvol=users/lars/projects
  compress=zstd noatime nodiscard space_cache=v2 nofail`. Per-mount
  compress (btrfs compression is per-mount, NOT fs-wide) and DEFAULT commit
  (commit=300 is a QLC measure; the Samsung keeps 30s).
- **Host gate**: `projectsSubvolArmed = hostName == "evo-x2"` — the btrbk
  instance, collector, gate legs, and registry entry all key off it.
- **Backup**: `btrbk.instances."projects"` — local snapshots
  `/mnt/hot/.snapshots` (2d/3d), pool sends to
  `/mnt/pool/backups/projects-subvol` (`7d 14d 8w` bounded — ends the @-leg
  FOREVER-hoarding of projects churn), nightly 23:10 (root 23:00, data
  23:30, clean 23:50). First seed ~55 GiB over the DAS (24h
  TimeoutStartSec, ioTier.background, MemoryHigh 4G).
- **Provisioning parity**: declared in `disko/samsung-tlc.nix`
  (`/users/lars/projects`, `mountpoint = null`); created LIVE only by
  `scripts/migrate-projects-subvol.sh` (no runtime bootstrap units — banned
  class). Eval assertion cross-guards module↔disko drift.
- **Monitoring**: `projects_subvol_backup_fresh` (12h→**36h** threshold =
  nightly cadence + one missed slot; forgejo's 12h was 8h-cadence-scaled)
  via the `projects-subvol-backup-metrics` collector (5min timer,
  fail-closed), Gatus check on the `services.integration.projects-subvol`
  entry, per-prefix verify legs in `btrfs-verify-pool-backups` +
  `btrfs-verify-snapshots` (mount-unit gated, hermes pattern). The
  collector describes only COMPLETED receives: it requires the received
  subvolume's own `ro=true` flag, because `btrfs receive` writes into the
  final name and a partial one carries a fresh mtime and thousands of
  entries (2026-11-29 live: fresh=1 mid-stream). An in-flight receive is
  reported as `projects_subvol_backup_incomplete_receives`. Body:
  `scripts/subvol-backup-freshness.sh` (shared with the forgejo leg).
- **Catch-up**: each nightly leg (root/projects/pool) also has an hourly
  `btrbk-<instance>-catchup.timer` (00..22) whose first `ExecCondition`
  asks `btrbk-freshness` whether the current night is already served, so
  a refused night (IO storm, or a memory-guard trip inside 60 min) is
  retried instead of waiting 24 h. A FAILED nightly unit stands its
  catch-up down.
- **Writer gating**: every unit touching `~/projects` carries
  `RequiresMountsFor=/home/lars/projects` (fail loud, never shadow-write):
  projects-management-automation, pma-daemon-watchdog,
  project-discovery-daemon, tq-agent-pool, cv-server, nsfw-classifier,
  git-lag-metrics, bank-sync-qonto-stage, rust-cache-projects-links
  (symlink converger, deploy.sh provisioner list), hermes (self-gated on
  its `projectsDir`). Pinned by the `projectsWriters` eval assertion.

## btrbk receive/snapshot NAMING (verify at first seed)

Receive and snapshot names are btrbk basename-form `projects.<YYYYMMDDTHHMM>`
(nested-subvol precedent: `hot/forgejo` → `forgejo.<date>`). The collector
greps `^projects\..` and both verify legs match `projects.*`. **After the
first live seed, confirm the actual prefix** (`ls /mnt/pool/backups/projects-subvol`

- `ls /mnt/hot/.snapshots`) and update the three greps if btrbk chose
  differently — the plan deferred exactly this to first-seed observation.

## Migration runbook (owner windows)

```bash
# Phase C — prepare (no downtime, 2-4h throttled background, sudo):
sudo bash scripts/migrate-projects-subvol.sh prepare
#   gates: maintenance lock + PSI, refuses in the 22:50-00:15 btrbk window,
#   space asserts (Samsung+pool ≥ payload×1.5, QLC unalloc > 10G);
#   creates users/lars/projects via /mnt/hot, double-pass rsync -aHAXS
#   (sparse-aware; .gocache-disk/.golangci-disk/.gotmp ALWAYS excluded),
#   banded parity verify + git fsck spot-check on the subvol copy.
#   Re-runnable: subsequent runs do delta passes.

# Phase D — cutover (~30-60 min, all writers quiesced, owner present):
#   close interactive sessions/editors; agent stops writer units (explicit
#   PIDs via pgrep -af + scripts/redact-argv.sh; absolute
#   /run/current-system/sw/bin/kill — the mvdan/sh kill-builtin trap;
#   NEVER kill -0 liveness probes);
#   final delta rsync (writers stopped — converges to equality);
nix run .#deploy
#   §18 shadow-split-gate PASSES (subvol populated); fstab mounts OVER the
#   live old dir (QLC shadow intact beneath = rollback insurance); gated
#   units restart against the mount. NOTE: any deploy BEFORE prepare §18-
#   FAILs by design (exit 1) — that FAIL is the protection working.
#   Then: nix run .#pre-reboot-check + one controlled reboot (boot-time
#   mount + gating proof; verify mount + writers green within 2 min).

# Phase E — finalize (same day):
sudo bash scripts/migrate-projects-subvol.sh finalize
#   mount + write-probe verified, first btrbk-projects seed kicked
#   (--no-block; receipt = journalctl -u btrbk-projects exit summary).

# Phase F — after ≥7d burn-in + ≥5 green nightly sends:
#   STATUS 2026-11-14: burn-in SATISFIED — 10 green pool receives
#   (projects.20261028T1803 → projects.20261107T2310, 17d live). Since
#   2026-11-08 every 23:10 run is REFUSED by btrbk-admission on storm nights
#   (designed skip; admission band raised 20→80 by owner directive 2026-11-14,
#   commit 5013fd42c). Remaining sequence: (1) one quiet-window green run
#   (io PSI <80 ∧ guard trip-free — manual `sudo systemctl start
#   btrbk-projects`, the 23:10 timer, or the enrolled catch-up slot) so the
#   pool brackets a ≤24h state; (2) owner runs shadow-cleanup. Shadow: 132G at
#   /mnt/btrfs-root/@/home/lars/projects, frozen at pre-cutover state.
#   STATUS 2026-11-22 (95%-full diagnosis follow-up): the "one green run"
#   sequence above is NO LONGER SUFFICIENT — the Nov-16 green run pruned the
#   burn-in inventory pool-side (target_preserve_min 7d) down to 3 receives
#   (20261028T1803, 20261101T2310, 20261116T2310, live-counted), and every
#   send since is admission-starved (memory-guard IO trips ~every 10 min →
#   the 60-min trip-free window never opens; stability row, 2026-11-22
#   diagnosis §c), so the script's ≥5 soak gate REFUSES at 3/5 despite the
#   historically-satisfied burn-in — gate letter vs intent drifted apart.
#   Shadow re-verified frozen since 2026-10-29 14:38 (463-file post-cutover/
#   pre-reboot delta — nsfw-classifier nix, media-atlas/crm git fetch objects
#   — all superseded Samsung-side or re-packed; sampled, and the tar.zst
#   archive below is the net for anything unsampled). The script's own
#   IO-PSI≥80 gate also refuses during storms (live receipt 2026-11-22:
#   avg10=94.22%). Reclaim paths: (A) accumulate 2 more green sends (two calm
#   windows OR two calm nights — pool min-7d holds them) then shadow-cleanup;
#   (B) owner amends the soak gate to a burn-in-aware form (count ≥3 ∧ newest
#   ≤24h, or a state-record check under ~/.cache/projects-migration/). Either
#   way the run must share the calm window with the btrbk-root unlock — the
#   132G is pinned by the frozen Nov-16 @ parent and frees only after the
#   root chain rotates (@ 3d + rescue ~1-2d + commit=300 lag on top).
sudo bash scripts/migrate-projects-subvol.sh shadow-cleanup
#   refuses unless mount live + Samsung-served + ≥5 pool receives;
#   archives the QLC shadow to
#   /mnt/pool/backups/home-lars-projects/projects-shadow-final-<date>.tar.zst
#   (exact-count verified), deletes shadow contents through a /run
#   subvol=@ bind view, re-verifies empty via a fresh view.
```

## Rollback ladder

- **Before shadow-cleanup**: `sudo umount /home/lars/projects` + reboot =
  back on the QLC shadow (pre-cutover state; post-cutover writes live only
  on the subvol — reverse-delta rsync them or accept their loss).
- **After shadow-cleanup**: the pool archive (`projects-shadow-final-*.tar.zst`)
  is the last full pre-migration copy; btrbk receives cover post-migration
  state only.

## Operational semantics that changed

- `trash` inside `~/projects` → the Samsung subvol's `.Trash-1000`; big
  deletes pin subvol snapshots (2d/3d) + pool receives (14d/8w), not QLC `@`.
- `df /` no longer sees projects growth — the Samsung is the growth surface
  (btrfs-health composites cover it; weekly scrub now includes `/mnt/hot`
  — the whole tlc fs, ~400 GiB idle-priority read, storm-deferred).
- Space freed by the final shadow deletion lands as the `@` 3d pin +
  `.rescue` (~1-2d) windows expire — never instantly; never size success
  from post-run `df`.

## Traps encoded in the script (do not "fix" away)

- NO rsync `--reflink` (no such flag — twice-burned); `-S` sparse-aware.
- Subvol provisioning through `/mnt/hot` only — never a runtime unit
  (2026-09-20..29 bootstrap saga).
- Shadow deletes through an aux `subvol=@` bind view with a wrong-universe
  mountpoint refusal + verified archive BEFORE delete + fresh-view
  empty re-verify (family precedent: the verified archive IS the safety
  net — trashing 126G into root's `.Trash` would re-pin the freed extents).
- Root-partition derived via `findmnt` at runtime (nvme enumeration flips).
- State records under `~/.cache/projects-migration/` — never `/tmp`.
