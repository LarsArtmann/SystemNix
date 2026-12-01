# 2026-12-01 05:10 — The Desktop was unbootable nine times because Home Manager symlinks sat at REQUIRED automount paths; hardened in tree (nofail default, eval audit, pre-reboot §14, VM proof), live still gen-1035. Status and self-review

**Scope.** The owner's ask (03:56 CET): "Check all boot logs from the last 20 times, I can't have symlink
files to external DAS for some build make my Desktop unbootable." This session read every retained boot
(19, the journal holds 19 not 20), found one root cause for every failed boot, and hardened the tree so
the class cannot take the Desktop down again. Session 03:56 → 05:10 CET, boot `d9dee340`, running
generation 1035 (profile 1036). Tree state: the auto-commit daemon carried this session's edits in
eleven heuristic commits `ff680113d` .. `c3ebfa36b` (04:28 → 05:03), each mixed with other sessions'
files; none was amended on purpose (HEAD identity plus foreign files in the same commit).

## a) The answer

**The symlinks are the trigger, the DAS is innocent, and the Desktop is bootable again right now only
because the symlinks are gone.**

- Nine of the 19 retained boots (2026-11-30 14:13:55 → 2026-12-01 03:34:57) ended in **emergency mode**:
  no `multi-user.target`, no `graphical.target`, no SDDM, no sshd. Every one shows the same three
  journal lines, 0.1–2.3 ms after `Mounted /home/lars/.cache.`:
  `home-lars-.cache-go\x2dbuild.automount: Mount path /home/lars/.cache/go-build is not canonical (contains a symlink).`
  → `Failed with result 'resources'.` → `Dependency failed for Local File Systems.` →
  `local-fs.target: Triggering OnFailure= dependencies.` → `emergency.service`.
- Mechanism: those automounts (and four more cache automounts) were `noauto,x-systemd.automount`
  **without `nofail`**, so systemd-fstab-generator wired them as `Requires=local-fs.target`
  (`/run/systemd/generator/local-fs.target.requires/`), while the DAS mounts (`/mnt/pool`,
  `/mnt/buildcache`, `/mnt/rust-cache`, all `nofail`) sit in `local-fs.target.wants/`. One refusing
  automount therefore failed `local-fs.target`, whose `OnFailure=emergency.target` tears the boot down.
- The symlinks were **Home Manager's build-cache links into `/mnt/buildcache`** (`~/.cache/go-build`,
  `go-mod`, `golangci-lint`), placed on 2026-11-29 at 15:34–15:35 by an out-of-band `sudo` script
  (`~/.cache/systemnix-go-cache-return/swap-to-buildcache.sh`, "one-time live cutover", not in the
  repo) that stopped the automounts and planted the links while the running generation (1035) and
  every generation since 1027 still declared the mounts. The first reboot afterwards, 22 h later, was
  the first of the nine.
- **The DAS was attached in three of the nine boots** (11-30 14:13, 14:27, and late at 14:21): all
  three `/mnt/*` filesystems mounted and the boot still went to emergency mode. The enclosure plays no
  part in this chain; it only looked guilty because six of the nine boots were tried with it powered
  off.
- The current boot (03:54:16) got past `local-fs.target` only because the three paths are plain
  directories again (who removed the links between 03:35 and 03:46 is in no journal). The running
  generation still carries the seven Required automounts: **one symlink at any of them before the next
  reboot is emergency mode again.**

## b) All 19 retained boots

| boot | first → last journal line | gen | enclosure | outcome |
| --- | --- | --- | --- | --- |
| -18 | 11-23 08:02:52 → 21:12:17 (13 h) | ? | yes | booted (multi-user reached); ended by a cut (next boot is a clean start) |
| -17 | 11-23 21:13:15 → 11-24 20:44:18 (23.5 h) | 1027 | yes | booted; clean reboot |
| -16 | 11-24 20:46:44 → 11-25 08:57:47 (12.2 h) | 1027 | yes | booted; clean reboot |
| -15 | 11-25 08:58:54 → 11:05:51 (2.1 h) | 1029 | yes | booted; clean reboot |
| -14 | 11-25 11:06:51 → 11-28 10:43:28 (2 d 23.6 h) | 1029 | yes | booted; freeze (next boot is the kdump capture boot) |
| -13 | 11-28 10:46:06 → 11-29 14:16:34 (27.5 h) | 1033 | yes | booted; freeze #6x, kdump captured |
| -12 | 11-29 14:16:47 → 14:17:10 (23 s) | 1033 | yes | kdump capture boot (`elfcorehdr=` on the kernel command line) |
| -11 | 11-29 14:17:49 → 11-30 14:11:24 (23.9 h) | 1035 | yes | booted; the go-cache symlinks were planted at 15:34 inside this boot; clean reboot |
| -10 | 11-30 14:13:55 → 14:14:15 (20 s) | 1036 | **yes** | **EMERGENCY**; reset by hand |
| -9 | 11-30 14:21:53 → 14:22:11 (18 s) | 1036 | **yes, +15.3 s** (both cache SSDs missed their 2 s device timeout) | **EMERGENCY**; reset |
| -8 | 11-30 14:27:03 → 14:27:15 (12 s) | 1034 | **yes** | **EMERGENCY**; reset |
| -7 | 11-30 14:29:58 → 14:40:04 (10 min) | 1036 | no | **EMERGENCY** 9.5 min, then a clean shutdown started |
| -6 | 12-01 03:07:04 → 03:08:39 (95 s) | 1035 | no | **EMERGENCY** (95 s = the pool's 90 s device timeout); reset |
| -5 | 12-01 03:21:42 → 03:21:53 (11 s) | 1035 | no | **EMERGENCY**; reset |
| -4 | 12-01 03:28:34 → 03:30:09 (95 s) | 1035 | no | **EMERGENCY**; reset |
| -3 | 12-01 03:32:04 → 03:33:39 (95 s) | 1032 (kernel 7.3.5) | no | **EMERGENCY**; reset |
| -2 | 12-01 03:34:46 → 03:34:57 (11 s) | unnumbered `yxpz58…` (same fstab) | no | **EMERGENCY**; reset |
| -1 | 12-01 03:46:24 → 03:53:31 (7 min) | 1035 | plugged in at +102 s | booted, graphical session up, `home-manager-lars.service` failed 3× (autofs gate, see §d); clean reboot by the owner at 03:51:56 |
| 0 | 12-01 03:54:16 → now | 1035 | yes (+0.4 s) | booted; SDDM at +11 s; `multi-user.target`/`graphical.target` reached at 04:49:04, held 54.7 min by `post-crash-calm-gate` (see §g) |

What a user at the console saw in the nine: no plymouth, `loglevel=7`, so the whole kernel + PID 1
flood including `Dependency failed for Local File Systems`, then the maintenance prompt
(`emergency.service` is `Type=idle`, its `-plymouth --wait quit` line fires 5 s after the
`OnFailure` trigger: "Unable to locate executable 'plymouth': No such file or directory"). The 11–20 s
boots are that state cut short by the reset button; nothing logs after the shell starts.

The journal export, the census and every grep this report quotes are reproducible from
`~/.cache/bootlogs/` (`capture.sh`, `census.sh`, `sig.sh`, `bs<idx>-<id8>.*.log`, `census.tsv`).

## c) Why it happened: the timeline

| when | what | evidence |
| --- | --- | --- |
| 2026-11-05 22:11 | `99af6e0d4`: Go caches moved to Samsung subvols, automounted at `~/.cache/go-{build,mod,golangci-lint}`, `noauto,x-systemd.automount`, no `nofail` (the other hot-user-caches automounts never had it either) | gen-1027 … 1036 `/etc/fstab` lines 15–17 (one shared fstab object `sg2ps7ysa…`) |
| 2026-11-07 00:53:22 | freeze #51: an activation restarted a start-limit-dead `home-lars-.cache-go\x2dmod.automount` → the same `local-fs.target` → emergency teardown, owner power cut. The stability row born from it called the entry "nofail" — it never was | docs/status/2026-11-07_01-25_freeze-51-… §a |
| 2026-11-29 13:57 | gen-1035 built from `802f1adc6` (still with the three automounts) | `/nix/var/nix/profiles/system-1035-link` |
| 2026-11-29 15:14 | `b770f0e66`: `home.nix` re-adds the three `mkOutOfStoreSymlink` lines into `/mnt/buildcache` | `git show --stat b770f0e66` |
| 2026-11-29 15:18 | `4496290ba`: the three mounts removed from `hot-user-caches.nix` (HEAD consistent from here) | `git show 4496290ba -- modules/nixos/services/hot-user-caches.nix` |
| 2026-11-29 15:34:33 + 15:35:50 | `sudo … swap-to-buildcache.sh` ×2: automounts stopped, subvols unmounted, symlinks planted — under the running gen-1035 whose fstab still declares the mounts. **This is the moment the box became unbootable** | `journalctl -b 854ac6dc… _COMM=sudo`; the script still exists (mtime 15:35) |
| 2026-11-29 23:51 → 00:10 | deploy from a frozen worktree at `cc8f1f1db` (pre-removal) → gen-1036, activation exit 4, anchored by deploy.sh's self-repair; its `daemon-reload` canonicalized the three fstab paths through the symlinks (`mnt-buildcache-go\x2dbuild.automount` "to mount over is not empty"), the 2026-09-20 exit-4 shape; at boot the generator refuses instead | `/var/log/systemnix-deploys/2026-11-29_23-51-40.log` L30, L340, L438–448; journal 00:00:10 |
| 2026-11-30 00:35, 07:24, 08:59, 10:00 | four deploys from HEAD: build failure (dnsblockd) and three battery refusals (`doc-counts` 327 ≠ 328); no HM activation, no generation. None placed or removed the links | the four deploy logs |
| 2026-11-30 14:13 → 12-01 03:34 | nine emergency boots on five different generations (1034, 1035, 1036, 1032, unnumbered): all share the fstab, so the boot menu could not help | §b |
| 2026-12-01 03:46 | the paths are directories again (not logged); boot -1 passes `local-fs.target` | `bs-1-4ce0d1da.full.log` L1571–1573 |

## d) What else the 19 boots showed (fixed or queued)

1. **Boot-time Home Manager activation fails when the cache SSD is not yet mounted** (boot -1,
   `home-manager-lars.service` failed 3× → `start-limit-hit`): the `migrate-buildcache-fallback-caches`
   block gated on `mountpoint -q /mnt/buildcache`, which an **armed autofs** satisfies with the disk
   absent; the first `mkdir -p` then died on the autofs trigger (`mkdir: cannot create directory
   '/mnt/buildcache': No such device`, `bs-1` L2820, L3793). Fixed: the block now reads the top-most
   fstype from `/proc/self/mountinfo` (`autofs` = not mounted; a text read never triggers the
   automount). Dry-fired against the live mount table (`ext4`, `btrfs`, absent → false) and against a
   fixture with the ext4 line removed (`autofs` → false).
2. **The two cache SSDs are lost for a whole boot when udev coldplug is slow.** `x-systemd.device-timeout=2s`
   starts when the first consumer pulls the mount (+5.6 … +7.9 s), but `usb-storage` is an on-demand
   module that bound at +5.6 … +12.5 s (once +84.5 s, boot -13): boot -9 (11-30 14:21) and boot -13
   lost both SSDs. Fixed at the root of the assumption ("USB enumeration happens before the automount
   trigger"): `usb-storage` and `uas` are now in `boot.initrd.availableKernelModules`, so the disks
   exist before PID 1 starts them. The 2 s stays (a dead enclosure must not stall every lookup).
3. **The Samsung go-cache subvols are deleted** (`/mnt/hot/users/lars/cache/` holds only `nix`), so
   every access to `~/.cache/go-*` in generations ≤1036 fails the mount (`fsconfig() failed: No such
   file or directory`, `bs0` L4514) and the three automount units sit in `mount-start-limit-hit`.
   Harmless for the boot, fixed by the first generation built from HEAD.
4. **Nothing else in the boot chain depends on the DAS** (subagent audit of 1029 live units): 98 units
   carry `RequiresMountsFor=` on a DAS path, none a direct `Requires=`/`BindsTo=`; all degrade. Kernel,
   initrd, `/`, `/nix`, both ESPs are NVMe; swap is zram only; 16 home-directory symlinks point into
   `/mnt/*` (14 Rust `target/` links, activitywatch, two wine drives), none read at boot.
5. With the pool absent, `multi-user.target` and `graphical.target` are delayed by the pool's default
   90 s device timeout (18 `*-backup-dir` oneshots and services with `RequiresMountsFor=/mnt/pool`
   sit before them). SDDM is not delayed (it is `After=systemd-user-sessions.service`, started at +11 s
   in boot 0). Not changed: see §g.

## e) What is done (all verified in this session)

| layer | change | proof |
| --- | --- | --- |
| `lib/filesystems.nix` | `mkFilesystem` adds `nofail` unless `bootCritical = true`; the flag never leaks into `fileSystems` | `tests/test-mkFilesystem.nix` 14/14 (5 new) |
| `hardware-configuration.nix` | `/`, `/nix`, `/boot` marked `bootCritical = true`; `usb-storage`, `uas` in the initrd | parse + toplevel eval |
| `snapshots.nix` | `nofail` on `@cache-home` (`~/.cache`) and `/mnt/btrfs-root` (the last plain non-nofail automounts) | negative leg `mountnofail/nofail-dropped` |
| `modules/nixos/services/mount-boot-safety-audit.nix` (new, auto-imported) | eval-time assertion: every non-boot-critical `fileSystems` entry carries `nofail`, or is `noauto` **without** `x-systemd.automount` | 3 negative legs + comment control green; `zfs-vm` and `rpi3-dns` carry 0 failing assertions |
| `home.nix` | eval-time assertion: no `fileSystems` path equals or sits below an HM buildcache symlink (the 10 paths of `buildcacheSymlinkPaths`) | negative leg `hmsymlinkmount/go-build-mount-readded` + control |
| `home.nix` | activation block gated on the real filesystem instead of `mountpoint -q` | §d.1 |
| `scripts/pre-deploy-check.sh` | §4 now requires `nofail` (`noauto` alone no longer passes); §4a warns when the RUNNING generation still Requires non-nofail mounts or a symlink sits on one (never fails: a deploy is the way out) | dry-fired against the live fstab: 7 Required, 0 symlinks |
| `scripts/pre-reboot-check.sh` | new §14: reads the fstab of the generation the reboot boots; a symlink at a Required mount point **BLOCKS**, at a boot-optional one warns; lists Required mounts as a warning; pure verdict function with 10 selftest cases | `selftest` green; live run: 19 passed, 7 warnings, 0 failed (the 7 Required mounts named) |
| `tests/test-hot-user-caches.nix` | was red at step 4 since 2026-11-29 (plain `fileSystems` entries never reach a VM once `virtualisation.fileSystems` is non-empty; two more latent bugs: `FS_TYPE` column, `TimeoutStartUSec` on a mount unit). Now registers the module's own entries, and adds: wiring (`nofail` ⇒ Wanted, not Required), a real reboot with a symlink planted at a cache mount point must reach `multi-user.target`, and a `bare` control node proving the same entry without `nofail` IS Required | `nix build .#checks.x86_64-linux.hot-user-caches` rc=0 (66 s) |
| docs | `AGENTS.md` critical rule; `docs/agents/systemd.md` (the `Requires=local-fs.target` bullet, the 2026-09-20 bullet updated); `docs/agents/storage.md` (generations note + the cutover-script rule) | this report |

Negative harness: `CASES=mountnofail,hmsymlinkmount bash scripts/negative-test-lints.sh` → 6 passed, 0
failed (first run 04:31/04:44, repeated on the formatted tree at 05:0x).

## f) Live state now, and what the owner must know

- **Running generation 1035 is one symlink away from emergency mode.** Seven mount points are still
  `Requires=local-fs.target`: `/home/lars/.cache`, `/home/lars/.cache/nix`, `/home/lars/tmp`,
  `/home/lars/.cache/go-build`, `go-mod`, `golangci-lint`, `/mnt/btrfs-root`. None is a symlink now.
- The hardened generation cannot go live yet: the deploy lane is blocked upstream (dnsblockd
  `templ redeclared`, media-atlas tests; docs/todo/upstream.md). The 11-30 morning deploys were refused
  by the battery (`doc-counts` 327 ≠ 328). This session did not attempt a deploy on purpose.
- Until then: **before any planned reboot run `nix run .#pre-reboot-check`** — §14 now blocks on
  exactly this state. Never put a symlink (or anything) at the seven paths by hand; the one-time script
  `~/.cache/systemnix-go-cache-return/swap-to-buildcache.sh` should not be run again (not touched here:
  another session's artifact).
- Booting with the DAS powered off is fine on its own (boots -1 and 0 did); it costs the pool-backed
  services and, in boot 0, 55 minutes of `multi-user.target` behind the calm gate (§g).
- Boot counting: gen-1036's entry carries `+0-3` (tries exhausted by the 14:13/14:21/14:29 boots), so
  the loader falls back to gen-1035. Both have the same fstab; the menu cannot help.

## g) Open questions for the owner

1. **`post-crash-calm-gate` holds `multi-user.target` (and with it `graphical.target`) for up to 60
   minutes after any memory-emergency-guard trip.** In boot 0 the gate refused 217 probes and admitted
   at 04:49:04, 54.7 min after boot (SDDM was up at +11 s regardless). Whether that hold should keep
   gating the whole target or only the cold-reader fleet is a stability-policy decision; analysis in
   §h once the subagent report is in.
2. Should emergency mode keep sshd reachable (carry-over row, `docs/todo/stability.md`)?
3. The pool's 90 s device timeout delays `multi-user.target` by 90 s whenever the DAS is off; a lower
   value (or `x-systemd.automount`) is a tuning decision, not taken here.

## h) Self-review

**Mistakes of mine, corrected in session**

- I first read the 11-30 14:21 boot as "enclosure absent" from a `head -45`-truncated USB grep; the
  subagent's line-numbered read found `usb 8-1` at +15.3 s. The correction matters: the DAS is
  attached in three of the nine emergency boots.
- My first capture script died on a fractional epoch (`$(( ))` on `1795417372.808400`), and my first
  census read tab-separated fields with an empty column shifted (`read` collapses IFS whitespace); both
  fixed before any number in this report was taken.
- The first VM-test rewrite evaluated the module with `_module.check = false`, which silently drops
  the module's `fileSystems` output (undeclared option); rewritten with bare `options.` declarations.
- The first dry-fire of the new activation gate sourced a truncated function file and printed five
  FALSEs that were `command not found`, not verdicts; redone with correct line numbers.
- Two pre-existing bugs in the VM test (`FS_TYPE`, `TimeoutStartUSec`) only surfaced once step 4
  passed; fixed in the same file.

**What was not verified**

- No hardened generation was built or booted on the real machine (deploy lane blocked). The VM test
  proves the mechanism on the pinned systemd 262.2, the negative legs prove the audits fire; the live
  proof is the deploy verify listed on the `docs/todo/storage.md` row.
- Who replaced the symlinks with directories between 03:35 and 03:46 is not in any journal.
- The `usb-storage` initrd change is not measured on the host yet (the initrd ships with the next
  generation); the +5.6 … +84.5 s numbers are from the 19 exported boots.

## i) Harvest log (§f, at authoring time)

HARVESTED:

- ticked (queue + library): "VM-reproduce + document the automount→local-fs.target→emergency dependency
  chain; decide blast-radius hardening (sshd-preserving emergency)" (TODO_LIST.md + docs/todo/stability.md,
  the two titles had drifted; both ticked), "VM-reproduce the automount-local-fs-emergency chain"
  (TODO_LIST.md + docs/todo/stability.md), "Eval-time guard for the mountPoint-vs-HM-symlink class"
  (docs/todo/storage.md, library-only).
- new library rows: docs/todo/storage.md `[blocked:push]` "Deploy the nofail-hardened generation and
  retire generations 1027-1036 (their fstab still `Requires=` seven non-boot-critical automounts, three
  of them the dead go-cache ones)" with the deploy-verify commands; docs/todo/stability.md `[decision]`
  "Should emergency mode keep sshd reachable?" (the carry-over of the ticked row's parenthetical).
- deliberately not harvested: the pool device-timeout tuning (a number the owner picks, §g.3) and the
  calm-gate question (§g.1) until the design read is in; both stay in this report's §g.
- `TODO_LIST.md` gained no queue row: both new rows are blocked/decision rows, library-only by the
  routing rules. `scripts/check-todo-system.sh` rc=0 after the edits.
