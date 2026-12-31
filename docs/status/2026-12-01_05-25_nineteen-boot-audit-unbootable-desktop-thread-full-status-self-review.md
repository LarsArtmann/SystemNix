# 2026-12-01 05:25 — Full status of the nineteen-boot audit / "unbootable Desktop" thread: what is done, what is not, what is fucked up, what is next. Then: waiting for instructions

**Scope.** VERIFIED in this report, with the command or artifact behind each claim, run between 05:20 and
05:25 CET on boot `d9dee340` unless a time is quoted: the 19 retained boots (`~/.cache/bootlogs/`,
`census.tsv`, every `bs<idx>-<id8>.*.log`; `journalctl --list-boots` = 19 entries); the live generator
wiring (`ls /run/systemd/generator/local-fs.target.requires/`); the live mount and unit state
(`systemctl show local-fs.target -p Requires --value`, `systemctl list-timers`, `systemctl show
root-prune-guard.timer`); the two toplevels' unit sets (`ls …/etc/systemd/system | grep -c .timer`,
162 vs 169); the Go cache on the QLC (`du -sh`, `df -h /`, `echo $GOCACHE`); the boot entries
(`sudo ls /boot/loader/entries/`); one pstore panic line (`sudo grep` on
`/var/lib/systemd/pstore/1796044285/001/`). Every test result quoted is a command run in this
session (unit test, negative harness ×2, VM test, three selftests, shellcheck, statix, deadnix, TODO
gate). Tree: `8ca99ace9` (`git rev-parse --short HEAD`, 05:24). The thread's own commit trail is the
daemon's heuristic range `ff680113d` .. `8ca99ace9` (04:28 → 05:24), every commit mixed with other
sessions' files.
NOT verified here, and why: no hardened generation was built or booted on the real machine (deploy
lane blocked upstream, see d.2); the `usb-storage` initrd change is unmeasured on the host (ships
with that deploy); the panic texts of seven of the eight long boots were not read (the subagents
have no sudo, and my own single grep over the first dmesg file of each pstore dir matched a panic
line only for boot -11; the other seven end classes rest on the next boot's reset-reason line, the
pstore directory timestamps, and for boot -13 on `vmcore-dmesg.txt`); who removed the symlinks
between 03:35 and 03:46 is in no journal; `pre-reboot-check` §14's BLOCK branch has no fixture run
(selftest table + live WARN path only); the deploy lane was not re-probed (taken from the 11-30
07:05 and 09:02 reports and `docs/todo/upstream.md`); CI state was not read (`gh` unusable in this
session, the session-start probe said so).

| done | partial | not started | fucked up |
| ---- | ------- | ----------- | --------- |
| 12   | 6       | 10          | 8         |

## a) Fully done (verified this session)

1. **Every retained boot read (19 of 19).** Exported once (`~/.cache/bootlogs/capture.sh`), census
   table (`census.tsv`: boot, generation, duration, kdump flag, targets reached), five read-only
   subagents did the line-level forensics. Per-boot table: `docs/status/2026-12-01_05-10_nine-emergency-boots-hm-symlink-vs-required-automount-nofail-hardening-status.md` §b.
2. **Root cause of the nine emergency boots (11-30 14:13 → 12-01 03:34) named and proven:** HM
   build-cache symlinks at the never-`nofail` go-cache automount paths of generations 1027–1036 →
   systemd refuses the automount (`Mount path … is not canonical (contains a symlink)`) →
   `local-fs.target` fails → `emergency.target`. DAS attached in three of the nine; irrelevant.
   Same chain as freeze #51 (2026-11-07).
3. **`nofail` is the default for every mount** — `lib/filesystems.nix` (`bootCritical = true` opts
   out for `/`, `/nix`, `/boot`; flag never leaks into `fileSystems`). Evidence:
   `nix eval --impure --file tests/test-mkFilesystem.nix` → "All 14 tests passed" (5 new). Commit
   `ff680113d`.
4. **Eval-time audit** `modules/nixos/services/mount-boot-safety-audit.nix` (non-boot-critical mount
   without `nofail`, or `noauto` + `x-systemd.automount` without it, throws at eval).
   Evidence: `CASES=mountnofail,hmsymlinkmount bash scripts/negative-test-lints.sh` → 6 passed, 0
   failed, twice (04:44 and 05:1x, after the formatter); `zfs-vm` and `rpi3-dns` eval → 0 failing
   assertions. Commits `c1d96aacd`, `c3ebfa36b`.
5. **Eval-time collision guard** in `platforms/nixos/users/home.nix`: no `fileSystems` path equals or
   sits below an HM buildcache symlink. Evidence: negative leg `hmsymlinkmount/go-build-mount-readded`.
6. **Boot-time HM activation no longer dies on an armed autofs** (`home.nix`, mountinfo fstype gate).
   Evidence: rendered snippet `bash -n` OK; dry-fire on the live mount table (`ext4`/`btrfs` → true,
   absent → false) and on a fixture with the ext4 line removed (`autofs` → false).
7. **`scripts/pre-deploy-check.sh` §4 requires `nofail`** (the `noauto` hole that passed generations
   1034–1036 is closed) and **§4a** warns about the RUNNING generation. Evidence: dry-fire against the
   live fstab → 7 Required, 0 symlinks. Commits `d9a37067e`, `1d3907d05`.
8. **`scripts/pre-reboot-check.sh` §14** blocks a planned reboot on a symlink at a Required mount
   point of the generation the reboot boots. Evidence: `selftest` → "mount-point-verdict selftest OK
   (10 verdict cases)"; live run 04:5x → "19 passed, 7 warnings, 0 failed", the seven Required
   mounts named. Commits `9cff17b32`, `7b269622b`, `c3ebfa36b`.
9. **`hot-user-caches` VM test green** (was red since 2026-11-29; three latent test bugs fixed):
   symlink planted at a cache mount point, real reboot, `multi-user.target` reached in 47 s; a
   `bare` control node proves the same entry without `nofail` is `Requires=`. Evidence:
   `nix build -L --no-link .#checks.x86_64-linux.hot-user-caches` → rc=0, "test script finished in
   66.31s".
10. **`usb-storage` + `uas` in the initrd** (`hardware-configuration.nix`) so the DAS disks exist
    before their 2 s device timeout starts. Evidence: toplevel eval green in the harness copies
    (not measured on the host).
11. **Docs and rows:** `AGENTS.md` critical rule, `docs/agents/systemd.md` bullet (+ the 2026-09-20
    bullet updated), `docs/agents/storage.md` (generations note + the cutover-script rule), the
    05:10 report; 3 rows ticked on 5 surfaces (`scripts/tick-todo-rows.sh --apply`), 3 library rows
    added, `scripts/check-todo-system.sh` → rc=0. Commits `bb0b1dd50` and later.
12. **Lints:** `nix shell nixpkgs#shellcheck --command shellcheck --severity=warning` on the three
    edited scripts → rc=0; `nix build .#checks.x86_64-linux.statix .#checks.x86_64-linux.deadnix`
    → rc=0; `nix fmt -- <12 files>` applied (7 reformatted, semantics unchanged, re-verified).

## b) Partially done

1. **The hardening is in tree, not live.** Works now: every item in (a). Open: the deploy and its
   three verify commands (`systemctl show local-fs.target -p Requires --value` lists no
   `*.automount`; `nix run .#pre-reboot-check` §14 prints 0 REQUIRED mounts;
   `ls /run/systemd/generator/local-fs.target.requires/` = `-.mount boot.mount nix.mount`).
   Blocker: the evo-x2 toplevel does not build from HEAD (dnsblockd `templ redeclared`, media-atlas
   tests; `docs/todo/upstream.md`). Effort: M once unblocked. Row: `docs/todo/storage.md`
   `[blocked:push]` "Deploy the nofail-hardened generation and retire generations 1027-1036".
2. **`usb-storage` in the initrd:** in tree; unmeasured on the host. Finishes with the same deploy.
3. **Audit completeness:** 19/19 boots classified; 1 of 8 long-boot end classes proven from a dump
   (boot -13, `vmcore-dmesg.txt`), 1 from a pstore panic line (boot -11, read here:
   `Kernel panic - not syncing: hung_task: blocked tasks`), 6 from the next boot's reset-reason
   line + pstore timestamps. Effort to close: S with sudo (read the remaining pstore dmesg files).
4. **Who removed the symlinks (03:35 → 03:46):** unknown. Not provable from the journal (no sudo,
   HM, tmpfiles or chown line in the window); the directories' birth times prove only that they
   were gone by 03:46:30.
5. **§14's BLOCK branch** is proven by the verdict table and by the live WARN path only. No fixture
   drives the script to exit 1. Effort: S/M. Queued (f.9).
6. **"sshd-preserving emergency"** (the parenthetical of the ticked stability row): carried over as
   a `[decision]` row, not implemented.

## c) Not started (all waiting on a decision or the deploy)

1. Calm-gate placement (`multi-user.target` vs `late-applications.target`) — owner decision, row in
   `docs/todo/stability.md`.
2. Getting off generation 1035 before the next storm (re-arm gen-1036's boot entry vs wait for the
   deploy) — owner decision, §g.
3. Emergency mode with sshd reachable — decision row.
4. Pool device timeout (90 s stall of `multi-user.target` whenever the DAS is off) — decision row,
   new in this report.
5. Deleting `~/.cache/systemnix-go-cache-return/swap-to-buildcache.sh` — another session's
   artifact; blocked:user row, new in this report.
6. §14 BLOCK-path fixture leg — queued, new.
7. Eval assertion pinning `usb-storage` in the initrd while the DAS automounts keep their 2 s
   timeout — queued, new.
8. The 77 s journal blackout of boot `56ba232e` (11-28 10:46:13 → 10:47:29) — queued, new.
9. Journal retention ≥ 20 boots (19 retained, 6.9 G) — not queued; Low, named in (e).
10. The orphan boot entry of the unnumbered generation `yxpz58…` (no profile, no gcroot, same
    fstab) — not queued; benign until its store path is collected, `pre-reboot-check` §3 audits all
    entries.

## d) Totally fucked up

1. **The machine is back on generation 1035, the freeze-#67 regression generation.** Boot counting
   abandoned gen-1036 after its three emergency boots (`nixos-d7d33254…+0-3.conf`, tries exhausted)
   and the loader fell back to 1035. Live proof: all four `btrfs-scrub@*.timer` read
   `Persistent=yes` (gen-1036 pins `false`), and **seven timers are missing on the running system**:
   `btrbk-pool-clean`, `btrfs-verify-pool-backups`, `btrfs-verify-snapshots`, `pool-metrics`,
   `projects-subvol-backup-metrics`, `root-prune-guard`, `rust-cache-projects-links` (162 vs 169
   timer units; `systemctl show root-prune-guard.timer` → `LoadState=not-found`). Severity: High.
   Since 03:46 today nothing verifies the backups, prunes the pool tier, emits pool metrics or guards
   the root disk; the scrub catch-up stampede (the hung-task panic of 11-29) is possible again after
   a missed Monday slot. Mitigation: none applied. Acute stampede risk is low today (last run
   11-30 00:00:01, next 12-07), the missing timers are the acute part. Root cause: gen-1036's three
   failed boots were the symlink collision, not gen-1036.
2. **The deploy lane is blocked upstream** (since 11-30 06:04 per the 07:05 report; three battery
   refusals on 11-30 morning besides). Severity: blocks every fix in tree, including this one.
   Root cause: dnsblockd `templ redeclared` at the locked rev, media-atlas test failures (unpushed
   local fixes). Mitigation: none in this repo (owner repos are never pinned).
3. **The QLC root is collecting Go caches again.** `~/.cache/go-build` 17 G (125,151 files, 111,399
   newer than 04:00), `go-mod` 1.8 G, `golangci-lint` 283 M, all on `@cache-home` (Lexar QLC);
   `/` 491 G → 501 G between 04:00 and 05:24 (72 → 73 %). Root cause: generation 1035's session env
   is `GOCACHE=/home/lars/.cache/go-build GOMODCACHE=/home/lars/.cache/go-mod` (verified in this
   shell), and those paths stopped being Samsung subvols when the subvols were deleted, so every Go
   build of every session lands on the root disk (the 2026-08-16 "re-contaminate the NVMe" class).
   Severity: High at this rate (a full root is the 2026-10-01 freeze class), and the usual guard,
   `root-prune-guard.timer`, is one of the seven missing timers. Mitigation: none that is safe under
   generation 1035 — a symlink at that path is exactly the emergency-mode trigger; the deploy fixes
   it (HEAD: `/mnt/buildcache/*`). Not touched here.
4. **`multi-user.target` is about an hour late on every boot.** `post-crash-calm-gate.service`
   (`WantedBy=multi-user.target`, 60-min trip window) refuses on every boot that follows a guard
   storm, and every boot in the window did: 1 h 00 m … 1 h 07 m in the six long boots, 54 m 48 s in
   boot 0. SDDM is up at 16–26 s regardless; what waits is `graphical.target`,
   `late-applications.target`, `boot-metrics-emit`, `xfs_scrub_all`, `llama-embeddings`. Severity:
   Medium (no user-visible outage; `is-system-running` = `starting` for an hour). Root cause: the
   gate's placement, documented nowhere. Mitigation: `systemctl stop post-crash-calm-gate` releases
   the targets at once. Decision row queued.
5. **The freeze series continues:** 8 of 8 long boots in the window died inside an I/O-PSI storm
   (guard `still active … max disk busy 100.0%`, last trip 1–4 min before the journal stops) →
   kernel panic or hard hang; the one kdump capture (boot -12) saved `vmcore-dmesg.txt` only and ran
   the normal fleet on one CPU. Severity: Critical for the box, outside this thread's fix. Existing
   rows own it (`docs/todo/stability.md`, kdump rows).
6. **The nine emergency boots themselves:** an out-of-band `sudo` cutover script (11-29 15:34)
   under a generation that still declared the mounts; a pre-deploy "mount safety" check that
   accepted `noauto` since it was written; a 2026-11-07 stability row that described the entry as
   "nofail" for 24 days. All three addressed in tree now; the live generation is still the fragile
   one (b.1).
7. **`hot-user-caches` VM test was red for two days** (since the 2026-11-29 test change) and
   nothing gated on it (CI red, in-tree tests do not gate deploys). Fixed here (a.9); the structural
   gap stays (e.8).
8. **This session's own errors:** six wrong readings corrected in session (listed in the 05:10
   report §h: the "enclosure absent" misread, "clean reboot" end classes, two harness bugs, a
   truncated dry-fire, a `_module.check = false` that silently dropped the module output), and
   14+ heuristic daemon commits carrying the work with no attributable message (not amended: HEAD
   identity and foreign files in each).

## e) What we should improve (system, not effort)

1. **Run the §14 predicate at the end of every deploy** (deploy.sh post-switch: symlink at a
   Required mount point of the NEW generation's fstab → fail the smoke). Catches the class at
   deploy time instead of reboot time. Impact: removes the "fixed in tree, fragile until reboot"
   window. Effort S.
2. **Surface the running generation's fragility at session start:** add to
   `scripts/session-start-probe.sh` one line — Required non-boot-critical mounts of the running
   fstab and whether any carries a symlink (the §14 predicate, read-only). Impact: every agent
   session sees "this box is one symlink from emergency" before touching `~/.cache`. Effort S.
3. **Pre-read root-only evidence before dispatching subagents** (`/boot/loader/entries`, pstore):
   two of five subagents reported "Permission denied" on exactly those paths; the parent has sudo.
   Impact: closes audit gaps like the seven unread panic texts without a second round. Effort S.
4. **Per-boot census columns in the repo's boot tooling:** generation, enclosure seen, end class,
   time to `multi-user.target`, Required-mount count — folded into the existing boot-census row
   (TODO_LIST.md → stability.md) rather than a new tool.
5. **Every pre-deploy check that accepts alternative spellings ("nofail|noauto") needs a negative
   fixture per spelling.** The hole lived since the check was written and passed three broken
   generations. Impact: the same class can hide in any `A|B` predicate. Effort M (inventory first).
6. **Commit attribution under the daemon:** 14+ heuristic commits in one session, each mixed with
   other sessions' files, so no amend was legitimate. A deterministic path needs either a per-change
   pathspec commit permission for agents or a daemon that groups by file ownership. Impact: every
   "who changed this and why" question on today's history is unanswerable from `git log`.
7. **Journal retention:** 19 boots (6.9 G) — a "last 20 boots" audit was one boot short. Effort S
   (`SystemMaxUse`), decision on disk budget.
8. **VM tests do not gate deploys while CI is red:** the `hot-user-caches` test was red for two days
   under `nix flake check`. Run the VM tests of the modules a deploy touches inside the pre-deploy
   battery (or a scheduled full check on a quiet box). Effort M/L.

## f) Top next tasks (ranked by impact; "row" = where it lives after the harvest in §h)

| #  | Task                                                                                                                                                                               | Impact   | Effort | Category      | Row                                                                                                                                          |
| -- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | -------- | ------ | ------------- | -------------------------------------------------------------------------------------------------------------------------------------------- |
| 1  | Get off generation 1035: deploy the hardened generation (or re-arm gen-1036's boot entry as a stopgap, §g) — seven timers missing, scrub regression live, QLC collecting Go caches | Critical | M      | Bug           | storage.md `[blocked:push]` "Deploy the nofail-hardened generation…" (extended) + stability.md `[decision]` "Get off generation 1035…" (new) |
| 2  | Unblock the deploy lane: push the dnsblockd `templ` fix and the media-atlas test fix (owner repos)                                                                                 | Critical | L      | Bug           | existing `docs/todo/upstream.md` rows                                                                                                        |
| 3  | Decide the calm-gate placement (`late-applications.target` recommended)                                                                                                            | High     | M      | Design        | stability.md `[decision]` (05:10 harvest)                                                                                                    |
| 4  | Halt the QLC Go-cache regrowth once the deploy lands: verify `GOCACHE=/mnt/buildcache/go-build` in a fresh login and prune `~/.cache/go-build` (17 G)                              | High     | S      | Cleanup       | folded into row 1                                                                                                                            |
| 5  | Keep the root disk safe meanwhile: no manual symlink at `~/.cache/go-*`, `nix run .#pre-reboot-check` before any reboot                                                            | High     | S      | Process       | AGENTS.md rule (done)                                                                                                                        |
| 6  | Fix kdump so a cut produces a `vmcore`, not only `vmcore-dmesg.txt`                                                                                                                | High     | L      | Bug           | existing stability.md kdump rows                                                                                                             |
| 7  | dnsblockd `server_init` (~286 s) stops gating `multi-user.target`                                                                                                                  | High     | L      | Performance   | existing services.md `[watch]` rows                                                                                                          |
| 8  | The freeze series itself (8 of 8 long boots died in IO storms)                                                                                                                     | Critical | L      | Bug           | existing stability.md rows                                                                                                                   |
| 9  | §14 BLOCK-path fixture leg (symlink at a Required mount point → exit 1)                                                                                                            | Medium   | S      | Quality       | stability.md, queued (new)                                                                                                                   |
| 10 | Eval assertion: `usb-storage` in the initrd while the DAS automounts keep `x-systemd.device-timeout=2s` (+ negative leg)                                                           | Medium   | S      | Quality       | stability.md, queued (new)                                                                                                                   |
| 11 | Investigate the 77 s journal blackout of boot `56ba232e` (greeter at +102 s)                                                                                                       | Medium   | M      | Bug           | stability.md, queued (new)                                                                                                                   |
| 12 | Decide: emergency mode keeps sshd reachable                                                                                                                                        | Medium   | S      | Feature       | stability.md `[decision]` (05:10 harvest)                                                                                                    |
| 13 | Decide: pool device timeout 90 s → lower / automount / keep                                                                                                                        | Medium   | S      | Design        | storage.md `[decision]` (new)                                                                                                                |
| 14 | Delete `~/.cache/systemnix-go-cache-return/swap-to-buildcache.sh`                                                                                                                  | Medium   | S      | Cleanup       | storage.md `[blocked:user]` (new)                                                                                                            |
| 15 | §14 predicate at the end of deploy.sh (e.1)                                                                                                                                        | Medium   | S      | Quality       | e-section, not harvested (design note; fold into row 1 after the deploy)                                                                     |
| 16 | Session-start probe line for Required mounts / symlinked mount points (e.2)                                                                                                        | Medium   | S      | Quality       | e-section, not harvested (same fold)                                                                                                         |
| 17 | Pre-deploy `A\|B` predicate inventory + negative fixtures (e.5)                                                                                                                    | Medium   | M      | Quality       | e-section, not harvested (pipeline owner question)                                                                                           |
| 18 | VM tests of touched modules inside the pre-deploy battery (e.8)                                                                                                                    | Medium   | L      | Quality       | e-section, not harvested (pipeline owner question)                                                                                           |
| 19 | Journal retention ≥ 20 boots (e.7)                                                                                                                                                 | Low      | S      | Quality       | not harvested (disk-budget decision)                                                                                                         |
| 20 | Read the remaining pstore panic texts of boots -18/-17/-16/-15/-14 (closes b.3)                                                                                                    | Low      | S      | Documentation | folded into the audit report (§h note)                                                                                                       |
| 21 | Per-boot census columns in `boot-evidence-pull.sh` (e.4)                                                                                                                           | Low      | S      | Quality       | existing stability.md "Boot-census template…" row (extended)                                                                                 |
| 22 | Orphan boot entry `yxpz58…`: verify `pre-reboot-check` §3 flags it once its store path is collected                                                                                | Low      | S      | Cleanup       | not harvested (benign)                                                                                                                       |

## g) Top question I cannot answer myself

**Do you want me to re-arm generation 1036's boot entry now, or leave the machine on 1035 until the
deploy lane clears?**

What I know: 1036 carries the freeze-#67 fix and the seven timers 1035 lacks; both generations share
the fstab, so 1036 is exactly as symlink-sensitive as 1035; 1036 ran from 11-30 00:01 to 14:11
without a boot defect (its end was the guard-storm panic); it was abandoned only because its first
three boots hit the symlink collision. What I tried: `sudo ls /boot/loader/entries/` (the entry is
`nixos-d7d33254…+0-3.conf`, tries exhausted; `preferred` already names the plain file),
`systemctl show systemd-bless-boot.service` (Result=success this boot, so a re-armed entry would be
blessed after one good boot), `bootctl --help` (no `set-tries` verb listed on 262.2). What I did not
do: rename the entry on the ESPs or re-run `switch-to-configuration boot` — a boot-chain change by
hand, with the 2026-10-14 and 2026-11-25 anchor incidents in mind, is yours to order. The re-arm is
S; the alternative (wait) costs the seven missing timers and the QLC growth rate in d.3 for as long
as the lane stays blocked.

## h) Harvest log (§f, at authoring time)

HARVESTED:

- extended (library + queue twin, same title): "Boot-census template: add a whole-boot SIGSEGV/panic
  count line to boot-evidence-pull.sh output" / "Boot-census line in boot-evidence-pull.sh" with the
  per-boot columns (generation, enclosure, end class, time to multi-user, Required mounts).
- extended (library): "Deploy the nofail-hardened generation and retire generations 1027-1036…" with
  the gen-1035 facts (seven missing timers, scrub `Persistent=yes`, QLC Go-cache regrowth).
- new queue rows + library twins (3, the session's full allowance; 3 queue rows were ticked earlier):
  "Pre-reboot-check §14 BLOCK-path fixture: a symlink at a Required mount point of the next
  generation must exit 1", "Eval-pin `usb-storage` in the initrd while the DAS automounts keep
  `x-systemd.device-timeout=2s`", "Investigate the 77 s journal blackout of boot 56ba232e
  (2026-11-28)".
- new library-only rows: stability.md `[decision]` "Get off generation 1035 before the next storm:
  re-arm gen-1036's boot entry or wait for the deploy"; storage.md `[decision]` "Pool device
  timeout: the 90 s default delays multi-user.target and graphical.target by 90 s whenever the DAS
  is off"; storage.md `[blocked:user]` "Delete
  `~/.cache/systemnix-go-cache-return/swap-to-buildcache.sh`".
- deliberately not harvested: f.15–f.19 and f.22 (design notes and a disk-budget decision; they
  fold into row 1 or need an owner call), f.20 (a reading task for the next audit pass).
