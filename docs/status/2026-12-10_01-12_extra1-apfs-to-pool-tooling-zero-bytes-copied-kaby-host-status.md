# Extra1 APFS → HDD pool (tooling only, copy not started) + new `kaby` host: full status

**Date:** 2026-12-10 01:12 CET, boot `9d597963`, evo-x2
**Session span:** 2026-12-09 23:29 (2 TB USB disk attached) → 01:12
**State in one line:** the backup tooling is built and fixture-tested but has **two known correctness bugs**, the copy has **copied zero bytes**, and the new `kaby` host is eval- and build-green but carries none of the tools the owner expects (no crush) and no IP.

## a) Fully done

| # | Item | Evidence |
| - | ---- | -------- |
| 1 | Disk identified | `/dev/sde` = **Crucial P3 Plus 2 TB** (`CT2000P3PSSD8`, serial `[REDACTED 2026-12-11: serial removed from the public repo]`, FW `P9CR40D`) behind a **Realtek RTL9210B-CG** USB bridge; attached 2026-12-09 23:29 |
| 2 | Partition + volume layout read | GPT: `sde1` 200 MiB vfat "EFI" (**empty**, no loader) + `sde2` 1.8 TB APFS; APFS holds ONE volume **`Extra1`**, role "No specific role", **FileVault: yes**, **348.16 GB consumed**, **ZERO snapshots** (`apfsutil /dev/sde2`) |
| 3 | "It is not Time Machine" proven, not assumed | A TM target is APFS *with* snapshots; this volume has none. The 2026-12-09 00:14 report's premise was wrong, and its tooling was already gone from disk (`~/.cache/timemachine-copy/` absent) |
| 4 | Disk health | SMART PASSED, Critical Warning 0x00, **0 % used**, 423 power-on hours, 566 GB written, 0 media/data-integrity errors, 34/37 °C |
| 5 | Pool backup state answered | **NO backup exists.** `/mnt/pool/archive/macbook-timemachine-2026-12-08` was present but EMPTY; pool 15 T / 4.2 T used / **11 T free** |
| 6 | New host `kaby` wired end to end | `platforms/nixos/kaby/default.nix` (297 lines, options `kaby.desktop.enable`, `kaby.ai.*`), `platforms/nixos/kaby/hardware.nix` (labels `nixos-kaby`/`kaby-esp` + systemd-boot), `systems/kaby.nix` (profiles `system`/`iso`), `flake.nix` (+2 hosts), `flake/parts/apps.nix` (`kaby-iso`), `lib/ports.nix` (`llama-kaby = 8852`) |
| 7 | kaby documented | `docs/services/kaby.md` (146 lines), AGENTS.md host table + routing row, DOMAIN_LANGUAGE row, one `[decision]` row in `docs/todo/ai-stack.md` |
| 8 | Both kaby configs eval | `…kaby.config.system.build.toplevel.drvPath` rc=0, `…kaby-iso…isoImage.drvPath` rc=0, no evaluation warnings after the avahi/zfs/password fixes |
| 9 | **ISO built and inspected** | 1 699 577 856 B (1.6 GiB); loop-mounted read-only: `/etc/kaby-flake/{flake.nix,systems/kaby.nix}` present, `EFI/` + `isolinux/efi.img` (UEFI El Torito), `nix-store.squashfs` |
| 10 | Installed toplevel builds | `nixosConfigurations.kaby.config.system.build.toplevel` rc=0 |
| 11 | Desktop option built, not just evaluated | `nvidia-x11-580.196.07` + `nvidia-kernel-modules-580.196.07-6.18.67` built (last Pascal branch), greetd 0.10.3, tuigreet 0.11.2, niri portals |
| 12 | AI option built + unit inspected | `unit-llama-kaby.service` renders `llama-server --model … --host 0.0.0.0 --port 8852 --ctx-size 32768 --threads 4 --gpu-layers 0 --jinja`, DynamicUser + strict hardening |
| 13 | Lints green on the new code | `checks.nix-import-lint` reports 410 used / 3 intentional orphans / 0 orphans with **no kaby finding**; `deadnix` and `statix` rc=0; `nix fmt -- <paths>` canonical |
| 14 | `kaby-iso` app proven | `nix run .#kaby-iso` → `✓ image: /nix/store/zwgpw…-nixos-kaby.iso`, `result-kaby-iso/iso/nixos-kaby.iso` (36 min incl. rebuilds) |
| 15 | Mountpoint corrected | `~/mnt/extra1` created; `~/mnt/timemachine` **trashed**; the empty mislabelled pool dir `archive/macbook-timemachine-2026-12-08` removed with `rmdir` |
| 16 | Storage runbook section written | `docs/agents/storage.md` "External APFS disks → pool archive (macOS leftovers)" + index row: reader facts, ROOT/passphrase constraint, silent-zero hazard, plain-copy consequence |
| 17 | Copy script built | `~/.cache/kaby/extra1-copy.sh` (root; preflight, rsync, list compare, zero scan, optional checksum pass; PATH-independent after the first failure) |
| 18 | Script fixture-tested in 4 generations | symlink, spaces in names, empty file, all-zero file, mountpoint refusal, same-size tamper detection, 8 GiB sparse file, exclude behaviour, `--chown`/`--chmod` result |
| 19 | Reader constraint discovered | `apfs-fuse` **accepts a piped passphrase** (dummy attempt → clean "Wrong password!", nothing left mounted) — unattended mounting is possible; no TTY needed |
| 20 | Source tree measured (sizes, not blocks) | `root/` + empty `private-dir/`; `AI` 113.86 GB (34 898 files), `backups` 197.82 GB (336 117 files), `paid-engagements` 3.22 GB, `go-cache` 0.44 GB (3 302), **`docker` 8 193 GB in 11 files** (sparse), macOS bookkeeping dirs ~0 |
| 21 | Sparse trap found before it bit | 8.2 TB of `st_size` on a 348 GB volume = sparse disk images; a dense copy would have tried to write 8.2 TB into an 11 TB pool. Result: `--sparse` + `docker` excluded by default, and the sparse handling proven in a fixture (8.0 G apparent, 0 blocks on the pool) |
| 22 | Volume mounted and readable | user mounted it; `findmnt` shows `fuse ro,nosuid,nodev`; `sudo ls` works; `lars` cannot `cd` in (FUSE is root-only, `allow_other` off) |

## b) Partially done

| # | Item | What is missing |
| - | ---- | --------------- |
| 1 | `~/.cache/kaby/extra1-copy.sh` | **two known bugs** (see §d.4): children of excluded directories leak into the compare list, and `EXTRA1_EXCLUDES=` (empty) turns the filter regex into `^()`, which matches everything and empties the source list |
| 2 | The comparison leg | never run against a real 348 GB tree; its "✓ every source entry exists" line is only trusted for the happy-path fixtures |
| 3 | The checksum leg | proven in isolation to catch a same-size tamper (metadata-only rsync stayed silent), but never run on the real tree |
| 4 | `docs/agents/storage.md` wording | says "Fixture-proven 2026-12-10" about the script as a whole; that is true of the first fixture generation and NOT of the exclude/compare code as it stands now |
| 5 | kaby host | eval/build green, but **no crush**, no static IP, no `kaby.home.lan` record, no deploy wrapper, no monitoring, never installed, never booted |
| 6 | Owner questions answered in chat only | crush package choice and 192.168.1.152/kaby.home.lan were stated as intent, not implemented |

## c) Not started

1. **The copy itself** — `/mnt/pool/archive/extra1-2026-12-09` is EMPTY; `systemctl is-active extra1-copy` = inactive; zero bytes transferred.
2. Post-copy verification on real data; zero-file review; unmount (`sudo umount /home/lars/mnt/extra1`).
3. crush on kaby (package, config, provider keys).
4. Static IP 192.168.1.152/24 (NetworkManager keyfile profile) + gateway/DNS.
5. `kaby.home.lan` record on **both** resolvers (evo-x2 `dns-blocker-config.nix` and the rpi3 mirror) — a single DNS source of truth was designed (`dns-local.nix` host records) but not written.
6. `deploy-kaby` wrapper (the repo rule forbids raw `nixos-rebuild` for its own hosts).
7. kaby observability/registration: node_exporter, Gatus checks, PapDashboard tile, integration registry entry.
8. kaby secrets: sops recipient/age key, host SSH key registration.
9. Offsite Borg coverage decision for the 348 GB archive copy.
10. Docs four-leg hygiene for THIS report: `docs/status/README.md` table row, queue/library rows for the open items (deliberately deferred: "write the report, then wait").
11. Fixture cleanup: 4 dirs under `/var/tmp/extra1-fixture*`, one holding an 8 GiB sparse file.

## d) Totally fucked up / went wrong

| # | What | Cost | Fixed? |
| - | ---- | ---- | ------ |
| 1 | **The copy was never started.** `systemd-run` got no `PATH`, so the script died `date: command not found` (127) after 20 s; I then spent the next cycles polishing the script instead of relaunching it | ~25 min of zero transfer on the one thing the owner asked for | PATH export added to the script; **the relaunch is still owed** |
| 2 | First mount command used the previous session's path `~/mnt/timemachine` for a disk that is not Time Machine | owner challenge; a wrong premise would have survived in docs | renamed to `~/mnt/extra1`, old dir trashed, storage.md corrected |
| 3 | Script v1 excluded-directory regex was built with a sed bracket expression (`[.[\*…]` reads as a collating symbol) → the exclude list was silently mangled | one fixture cycle | rewritten to a `${rel//./\\.}` expansion |
| 4 | Script v3 compare leg: (a) the trailing `(/\|$)` applies to the whole alternation, so `root/docker/Docker.raw` and `root/go-cache/x` leak into the source list (source 9 vs dest 7 in the fixture); (b) `EXTRA1_EXCLUDES=` → `read -a` yields an empty array → regex `^()`, which filters EVERY row (source list read 0 for an 11-entry fixture) | not yet caught by a gate; would have produced a **false "lists differ"** or, worse, a false-clean compare on the real tree | **NOT fixed** |
| 5 | kaby shipped without crush and with 4 packages total | owner had to ask "does it have crush?"; the "too minimal" worry is justified | **NOT fixed** |
| 6 | storage.md claimed fixture-proof of behaviour that had not been re-proven after the code changed | documentation overstates the evidence (the 2026-12-09 lesson "a claim of the form tool X rejects Y needs an actual run" applies to my own doc) | **NOT fixed** |
| 7 | I inherited the "Time Machine" frame from the 2026-12-09 report instead of probing `apfsutil` first | one wrong premise propagated into a mount path, a destination name and a doc section | fixed after the fact |
| 8 | `du -sh` through apfs-fuse reports **0** for every file (`st_blocks = 0`), so my first size probe was worthless | one wasted command; risk of a "0 GB" conclusion | worked around with `find -printf '%s'` sums |
| 9 | I handed over a TTY-dependent owner step before testing whether a piped passphrase works | one round trip with the owner | 30 s of probing now proves piping works |
| 10 | `/var/tmp` fixture dirs left behind (incl. a sparse 8 GiB file) | disk noise on a box with a history of space incidents | **NOT fixed** |

## e) What I forgot, what I could have done better, what could still improve

**Forgotten**
- Relaunching the copy after the PATH fix. The single most important action of the session was never re-fired.
- crush (and any usable toolset) on a host explicitly meant to be operated by the owner.
- The IP, twice promised, never implemented.
- Fixture cleanup and `docs/status/README.md` registration.
- An unmount instruction proven to work (`umount` vs `fusermount -u` for a root-mounted FUSE fs).
- Checking whether `.Trashes`/`.fseventsd` hold anything worth restoring before excluding them (they measured ~0, but that was luck).

**Could have done better**
- **Start the long job first, perfect the tool later.** I inverted it: 40 minutes of script polish while zero bytes moved.
- **Probe the primitive before designing the workflow**: `apfsutil` (30 s) would have killed the Time Machine premise at 23:35; a piped-passphrase test (30 s) would have removed an owner round trip.
- **Do the arithmetic at plan time**: comparing `st_size` sums against the volume's 348 GB consumed would have surfaced the 8.2 TB sparse images before any copy attempt.
- **Write fixture cases that break the code, not ones that please it.** The happy-path fixture passed while two real bugs (children of excluded dirs, empty exclude list) sat behind it.
- **Report evidence honestly in docs**: "proven" only for the exact code path that ran.
- **Answer the small question immediately** (IP) instead of deferring it behind the big one.

**Still improvable**
- The copy script should own its own unit file (a repo script or a systemd unit), not a hand-typed `systemd-run` line — that is exactly where the PATH bug came from.
- `EXTRA1_EXCLUDES` semantics need a real contract: empty = copy everything, unset = defaults, and a `--excludes-file` for long lists.
- The zero scan is a heuristic on the **destination**; the only real check of the FAILED-READ class remains opening the file on the Mac.
- Nothing measures `apfs-fuse` throughput yet, so `EXTRA1_BWLIMIT` is still a guess.

## f) Up to 50 things to do next (ordered)

1. Fix the compare-regex bug: per-entry `(/|$)` only, no outer suffix.
2. Fix the empty-`EXTRA1_EXCLUDES` case (skip `grep` entirely when the list is empty; do not build `^()`).
3. Re-run the fixture suite including: children of an excluded dir, empty exclude list, a 2-level excluded dir, and a name with a `+`/space.
4. Relaunch the real copy as a transient unit with `EXTRA1_VERIFY=1` and watch the first 2 minutes.
5. Confirm the first real transfer moves data (`du --apparent-size` on the destination after 5 min).
6. After the copy: read the list-compare verdict; if it differs, diff the two lists before deleting anything.
7. Read the zero-file report; for each hit, check the file on the Mac (only the Mac can distinguish a failed read from a genuinely empty file).
8. Read the checksum-pass verdict file (`~/.cache/kaby/verify-*.txt`).
9. Record the source volume's per-top-level-dir sizes in the runbook so a future copy can be sized before it starts.
10. Decide the APFS disk's fate (second copy vs wipe) and write it down.
11. Unmount cleanly (`sudo umount /home/lars/mnt/extra1`) and prove no stray FUSE process remains.
12. Decide whether `root/docker` (8.2 TB sparse) stays excluded, and if not, copy it with `--sparse` in a separate run.
13. Decide whether `.Trashes`/`.fseventsd` should be copied after all.
14. Add crush to kaby and a real toolset (ripgrep, fd, jq, rsync, tmux, less, unzip, smartmontools, nvme-cli, lm_sensors, pciutils/usbutils, ncdu, lsof).
15. Decide crush's package source (nixpkgs 0.104.0 vs NUR, which evo-x2/rpi3 use) and wire provider config/keys.
16. Add Home Manager to kaby if crush is to get the `crush-config` input and sops-backed keys.
17. Set the static IP (NetworkManager keyfile profile, 192.168.1.152/24, gw .1, DNS .53).
18. Add a single-source host-record map (`dns-local.nix`) and publish `kaby.home.lan` on evo-x2 **and** the rpi3 mirror.
19. Prove the record from both resolvers (`dig kaby.home.lan @192.168.1.53` and `@192.168.1.151`).
20. Write `scripts/kaby-deploy.sh` + app (rpi3 wrapper shape, `KABY_TARGET` override).
21. Install kaby from the ISO and record the first boot in `docs/services/kaby.md`.
22. Prove the desktop posture on real hardware (nvidia 580 + Pascal, greetd login, niri session) or record that only the build is proven.
23. Soak the AI posture on the real box with the IQ2_XS quant; measure decode tok/s and RSS.
24. Decide CUDA-6.1 vs Vulkan for the GTX 1080 (already a `[decision]` row) or close it as "not worth it".
25. Add kaby to monitoring (node_exporter + LAN-scoped firewall accept like the Pi).
26. Add Gatus checks for kaby (SSH/endpoint/freshness), respecting the endpoint-count doc stamp.
27. Add a PapDashboard tile for kaby and keep the tile-coverage assertion happy.
28. Add kaby to the integration registry/manifest if it exposes anything but SSH.
29. Decide offsite Borg coverage for the 348 GB archive copy (BX11 1 TB budget).
30. Fix `docs/agents/storage.md` to state EXACTLY what is proven vs unproven about the copy script.
31. Register this report in `docs/status/README.md` (check the 15-report cadence limit).
32. Harvest §f into `docs/todo/storage.md` (copy/verification) and `docs/todo/services.md` (kaby host work).
33. Clean up `/var/tmp/extra1-fixture*` (trash, not rm) and verify the sparse file is gone.
34. Make the copy script a first-class artifact (repo `scripts/` + app, or a home-manager-installed tool) instead of `~/.cache`.
35. Add a `--dry-run` mode to the copy script that prints the plan (source size, exclude size, destination free space).
36. Measure `apfs-fuse` read throughput on the real volume and set a justified `EXTRA1_BWLIMIT`.
37. Add a resume report to the script (timestamped log + "copied X of Y" from a re-run dry pass).
38. Add a manifest mode (per-file SHA-256 + non-zero byte count on the SOURCE) for durable future verification.
39. Verify the kaby ISO on real hardware (UEFI boot, squashfs stage2, `/etc/kaby-flake` usable offline for nixos-install's evaluation).
40. Confirm the ISO's install recipe end to end (`parted` labels → `nixos-install --flake /etc/kaby-flake#kaby`).
41. Decide whether kaby should be UEFI/systemd-boot only or also carry a GRUB fallback for a CSM board.
42. Add an eval-time guard that `kaby.ai.model` exists AND is a `.gguf` (extension check) so a wrong file cannot pass.
43. Add a `systemd` unit file (not a hand-typed `systemd-run`) for the pool copies, with IOWeight/Nice documented.
44. Check the two unrelated red checks I ran into: `nix-import-lint` NIL005 on `platforms/nixos/rpi3/default.nix:346/351` (dangling `secrets/netbird-rpi3.yaml`) and `doc-counts` (README gatus 343 vs eval 344).
45. Note in AGENTS.md that `apfs-fuse` reports `st_blocks = 0` (so `du` is useless and `find -printf '%s'` is the size tool).
46. Note in AGENTS.md that `systemd-run --unit` units inherit almost no PATH (this session's failure).
47. Re-check the daemon commit `b033f52df` (my 9 kaby files + 3 foreign `scripts/*` files) and decide whether a pathspec split is possible retroactively (it is not — record it).
48. Add `kaby-iso` to the docs' app inventory if one exists, and re-derive any doc count that mentions app counts.
49. Confirm the `kaby` host's sops story before it holds any secret (age key as recipient, or explicitly no secrets on that host).
50. Re-read the 2026-12-09 00:14 report and annotate its wrong premise inline (docs-health ANNOTATE rule), citing this report.

## g) Questions I cannot answer myself

1. **`root/docker` on the source disk — 11 files, 8.2 TB of logical size, 348 GB actually on the volume (sparse Docker Desktop images).** I excluded it by default. Should it be copied anyway with `--sparse` (a second run, safe, but big in transfer terms and only useful if you want old images/VM state back), or is "rebuildable → leave it out" correct?
2. **kaby's shape going forward:** is `192.168.1.152` + `kaby.home.lan` (both resolvers) right, and for crush do you want the plain nixpkgs package (0.104.0, no config) or full parity with evo-x2 (NUR package + Home Manager + the `crush-config` input + sops-backed API keys — that needs an age recipient/host key for kaby)?
3. **After the copy verifies:** does the ~348 GB archive copy join the offsite Borg leg (BX11 is a 1 TB budget, first fire is tonight 06:30), and does the APFS disk stay as a second copy or get wiped?

## Files and artifacts of this session

- New: `platforms/nixos/kaby/default.nix`, `platforms/nixos/kaby/hardware.nix`, `systems/kaby.nix`, `docs/services/kaby.md`
- Edited: `flake.nix`, `flake/parts/apps.nix` (`kaby-iso`), `lib/ports.nix` (`llama-kaby`), `AGENTS.md`, `docs/DOMAIN_LANGUAGE.md`, `docs/todo/ai-stack.md`, `docs/agents/storage.md`
- Tooling: `~/.cache/kaby/extra1-copy.sh` (+ logs `extra1-copy-*.log`, `iso-build.log`, `desktop-build.log`, `ai-build.log`, `lints.log`)
- Build artifacts: `result-kaby-iso/iso/nixos-kaby.iso` (1.6 GiB)
- Trashed: `~/mnt/timemachine`; `rmdir`'d: `/mnt/pool/archive/macbook-timemachine-2026-12-08`
- Untouched by design: the mounted source volume (read-only), `~/.cache/timemachine-copy` (already absent)

## Harvest log (2026-12-10 21:25, appended by the thread's third session; the body above is unchanged)

Where every §f item of this report is tracked. Row names refer to the rows the third report minted (`2026-12-10_21-06_extra1-archive-verified-459630-entries-339gb-three-unreadable-copy-tool-green-kaby-dns-record-in-tree-nm-boot-race-found-a3-a5-unwritten-status-self-review.md`); "plan" is `docs/planning/2026-12-10_02-55_SUPERB-extra1-backup-completion-and-kaby-first-class-host.md`.

| Items | State | Tracked where |
| ----- | ----- | ------------- |
| 1, 2, 3 | DONE 2026-12-10: the tool compares lists by path and size (no regex), skips the exclude filter when the list is empty, 15 fixture cases | `scripts/extra1-apfs-copy.sh`, `scripts/test-extra1-copy.sh` |
| 4, 5 | DONE: the copy ran as `extra1-copy.service` 02:51:36 to 07:41:06, 339 GB | third report §a1 |
| 6 | DONE: source 459,630 = destination 459,630 | third report §a1 |
| 7 | OPEN, owner hands | row "Extra1 archive: check the 20 all-zero files on the Mac" (`docs/todo/storage.md`) |
| 8 | READ: empty difference list, rsync exit 24; a `✓` waits for the rescue of the 3 entries | plan B06 |
| 9 | OPEN | plan B07 (runbook numbers) |
| 10 | OPEN, owner decision | row "Extra1 archive: does the 339 GB pool copy join offsite Borg" (`docs/todo/storage.md`) |
| 11 | OPEN: the disk is still mounted | plan B36 |
| 12 | OPEN, owner decision | row "Extra1 archive: are `root/docker` … part of the backup or not" (`docs/todo/storage.md`) |
| 13 | OPEN, small: `.Trashes` / `.fseventsd` stay excluded by design; one sentence in the runbook | plan B07 |
| 14, 15, 16 | OPEN | plan A3 (B15 to B17) |
| 17 | OPEN, design corrected (`no-auto-default`) | plan B22 + queue row "kaby static address: stop NetworkManager's default wired profile" (`docs/todo/services.md`) |
| 18 | DONE in tree, not deployed | third report §a4 |
| 19 | OPEN, deferred to the next evo-x2 and rpi3-dns deploy | plan B24 |
| 20 | OPEN | plan A5 |
| 21, 22, 23, 24 | OPEN (24 already has a `[decision]` row in `docs/todo/ai-stack.md`) | plan A6, A11 |
| 25, 26, 27, 28 | OPEN | plan A7 |
| 29 | OPEN, owner decision | same row as item 10 |
| 30 | OPEN | plan B07 |
| 31 | DONE: one addendum in `docs/status/README.md` covers all three reports of the thread | third report |
| 32 | DONE: this log, the harvest log in the 05:30 report, and the third report's rows | — |
| 33 | OPEN | plan B49 |
| 34 | DONE: script, selftest, flake check, app `apfs-copy` | third report §a3 |
| 35, 37, 38, 42, 43 | NOT HARVESTED on purpose: enhancements to a tool that may change again after its first real rerun (`--dry-run` plan mode, a resume report, a manifest mode, a `.gguf` extension guard for `kaby.ai.model`, a unit file for pool copies). 38 is plan §2.4. A later harvest picks up the rest | this row |
| 36 | CLOSED by measurement: 19.5 MB/s through the USB bridge and FUSE, no rate limit set | third report §a1 |
| 39, 40, 41 | OPEN (41 is the owner's call at install time: CSM board or not) | plan A6 (B28 to B31) |
| 44 | OPEN | plan A10 |
| 45, 46 | OPEN: written in the third report's appendix A, not yet in AGENTS.md | plan B48 |
| 47 | CLOSED: the plan's non-goals record that a retroactive split is impossible | plan §7 |
| 48 | OPEN: the app inventory must now count `kaby-iso`, `apfs-copy` and the planned `deploy-kaby` | plan A9 |
| 49 | OPEN, owner question | third report §g2 |
| 50 | OPEN | plan B40 |
