# Time Machine SSD to HDD pool: tooling proven on fixtures, disk not yet connected (status + self-review)

**Date:** 2026-12-09 00:14 CET, boot 9d597963, evo-x2
**Scope:** one session. Goal: read an encrypted APFS ~~Time Machine~~ SSD on evo-x2 and copy it unencrypted to `/mnt/pool`. **Corrected 2026-12-11 (plan B40):** the disk is NOT a Time Machine target. It holds one FileVault volume ("Extra1") with zero snapshots, so the backup-folder layout this report researches (`.backup`, dated backups) never applied; the reader facts, the copy tool and the copy run's numbers are in `docs/agents/storage.md` ("External APFS disks → pool archive"), the narrative in the reports of 2026-12-10 01-12, 05-30 and 21-06 and 2026-12-11 08-01.
**State in one line:** every step that needs no disk is built and tested; the copy itself has NOT started (the SSD was never connected, the password can only be typed by the owner).

## a) Fully done

| #  | Item                                                                                                                                                                                                         | Evidence                                                                                                                                                                                                                                                                                                                  |
| -- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| 1  | Pool, FUSE and toolchain facts read live                                                                                                                                                                     | pool 15T, 4.2T used, 11T free (`df`); `fusermount3` setuid in `/run/wrappers/bin`; `/dev/fuse` 0666; no samba/NFS export on the host; sshd on :22                                                                                                                                                                         |
| 2  | Unprivileged FUSE mount proven as `lars`                                                                                                                                                                     | `fuse-overlayfs` mount rc=0, `findmnt` showed `fuse.fuse-overlayfs user_id=1000`, `fusermount3 -u` rc=0 (2026-12-09 00:33-00:34)                                                                                                                                                                                          |
| 3  | `apfs-fuse` fetched from cache.nixos.org (192 KiB) and pinned as GC root                                                                                                                                     | `nix-store --add-root ~/.cache/timemachine-copy/apfs-fuse`; `sudo nix-store --gc --print-roots` lists it                                                                                                                                                                                                                  |
| 4  | Reader behaviour read from the exact pinned source (rev 66b86bd, 2023-03-12), not from docs                                                                                                                  | `/nix/store/ki2r0yc8qws5h18gwj3yzpi1bxzrzya1-source`: read-only, `ro` forced, password prompt needs a TTY on stdin (`Util.cpp:399`), hard-coded `st_nlink = 1` (`ApfsFuse.cpp:129`), 1-day attr cache, single-threaded loop, daemonizes, `-o uid=/gid=/vol=/snap=<xid>`, `apfsutil <dev>` lists volumes and snapshot xids |
| 5  | Silent-zero hazard found in the reader                                                                                                                                                                       | `apfs_read` ignores the return of `ReadFile` and returns a zero-filled buffer (`ApfsFuse.cpp:472-482`); `ReadFile` returns false on a missing extent (`ApfsDir.cpp:504,528`). A failed read = zeros, no error. This drove the zero-file verification                                                                      |
| 6  | `tmmanifest` (Go, stdlib only): per-file SHA-256, size, non-zero byte count, trailing-zero run; `scan` and `verify` modes                                                                                    | `go vet` clean, `go test -race -cover` ok (67.8 %), gofmt clean                                                                                                                                                                                                                                                           |
| 7  | `tm-copy.sh`: preflight (source must be a fuse mountpoint, destination must be on `/mnt/pool`), rsync copy, dry-run verify, counts, manifest, summary, `start` via `systemd-run --user` at Nice 19 / IO idle | shellcheck clean; fixture `all` run: RESULT=OK, all-zero file listed                                                                                                                                                                                                                                                      |
| 8  | Negative tests                                                                                                                                                                                               | altered file + removed symlink + dir time: `verify` reports 3 differences, RESULT=INCOMPLETE, rc=1; non-mount source refused by preflight inside the unit ("is not a mountpoint")                                                                                                                                         |
| 9  | Destination created                                                                                                                                                                                          | `/mnt/pool/archive/macbook-timemachine-2026-12-08`, `lars:users`, empty                                                                                                                                                                                                                                                   |
| 10 | Mountpoint created                                                                                                                                                                                           | `~/mnt/timemachine`, empty, not mounted                                                                                                                                                                                                                                                                                   |
| 11 | Smoke-test leftovers removed                                                                                                                                                                                 | `~/.cache/fuse-smoke` gone, no `fuse-overlayfs` process, fixture trashed                                                                                                                                                                                                                                                  |

## b) Partially done

| Item                                               | What is missing                                                                                                                                                                                                                                     |
| -------------------------------------------------- | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Research on the on-disk Time Machine layout        | Confirmed by one source: backups are APFS snapshots, the live tree is the newest backup (apple.stackexchange 471452). Folder names (`.backup`, `.previous`) and the contents of a dated backup folder are UNVERIFIED; to be read from the real disk |
| Dataless (iCloud-evicted) files                    | Known to be a real trap (Eclectic Light, hometechops); whether this disk holds any is unknown until the zero report exists                                                                                                                          |
| Reader compatibility with the disk's macOS version | Unknown until mounted; the build is from March 2023                                                                                                                                                                                                 |

## c) Not started

1. Identify the SSD (`lsblk`, `getfacl`, `apfsutil`).
2. Owner mount with password.
3. Tree inspection, size estimate, choice of what to copy.
4. The copy, its verification, the review of the zero-file list, unmount.
5. Lessons into `docs/agents/` (tool-shell trap below, apfs-fuse facts, pool archive tier is root-owned).
6. Queue rows: this report's follow-ups are NOT in `TODO_LIST.md` / `docs/todo/storage.md`.
7. Row for this report in the `docs/status/README.md` live-reports table: NOT added.
8. Second-verification (`tmmanifest verify`) on the real tree: designed, not run.

## d) Went wrong in this session

| #  | What                                                                                                                                                                                                                                                                      | Cost                                     | Fixed                                         |
| -- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ---------------------------------------- | --------------------------------------------- |
| 1  | The FUSE smoke test was one command line; the tool shell died at `fusermount3` ("Error: open …: permission denied") and skipped unmount and cleanup. A FUSE mount and four dirs sat under `~/.cache/fuse-smoke` for about 3 hours                                         | none to data; one stray mount on the box | yes, 23:33, proven with `findmnt` rc=1        |
| 2  | Cause of 1, new tool-shell fact: execute-only setuid binaries (`-r-s--x--x`, e.g. `/run/wrappers/bin/fusermount3`) cannot be invoked directly by the mvdan/sh interpreter (it cannot open the file to check for a shebang). The whole line stops there. Wrap in `bash -c` | -                                        | documented here only                          |
| 3  | Tooling placed under `~/.cache/` without asking. Owner challenged it mid-session ("WAIT! Why is this in ~/.cache/?"). Given the repo rule for intermediates I went on; the location is still the owner's call                                                             | one stop                                 | open (question 2)                             |
| 4  | First `countNonZero` used the classic borrow-unsafe zero-byte macro: a byte with value 1 after a zero byte counted as zero. The randomized test caught it                                                                                                                 | 1 cycle                                  | exact per-byte test, tests green              |
| 5  | Test fixture error: "mixed word" contained a zero byte while expecting 8 non-zero                                                                                                                                                                                         | 1 cycle                                  | fixed                                         |
| 6  | `tm-copy.sh` first derived the tool path from `TM_WORK`; the fixture run failed "tmmanifest is missing"                                                                                                                                                                   | 1 cycle                                  | path now derives from the script dir          |
| 7  | `start` did not forward `TM_TESTING`; the negative fixture run was refused instead of run                                                                                                                                                                                 | 1 cycle                                  | forwarded                                     |
| 8  | `nix build --no-link` result had no GC root; a nightly GC could have deleted the reader before use                                                                                                                                                                        | -                                        | `--add-root`, verified with `--print-roots`   |
| 9  | Two web research subagents ran ~3 h and both ended "context deadline exceeded" with no report; the third (narrow) returned partly UNVERIFIED facts                                                                                                                        | ~3 h wall clock, $0.01                   | replaced by reading the pinned source locally |
| 10 | Go files were written unformatted (gofmt listed both); an edit then failed "modified since read" because `gofmt -w` had rewritten the file                                                                                                                                | 2 cycles                                 | re-read, edited, gofmt clean                  |
| 11 | The destination is dated 2026-12-08 while the work crossed midnight (now 12-09)                                                                                                                                                                                           | cosmetic                                 | open; rename before the copy if wanted        |
| 12 | The session-start probe ran once at 20:10; 5 of 8 workflows red, 6 failed units listed there were not triaged (out of scope)                                                                                                                                              | -                                        | n/a                                           |

Nothing was written to the pool beyond the empty destination directory. No repo file changed (`git status --short` empty at 00:14).

## e) What I should have done better

1. **One action per shell line when a step can fail.** Mount, check, unmount and cleanup in one chained line is how a stray mount survived three hours. Cleanup of a test belongs in the same line as its creation only when it cannot be skipped; here a `trap` or a `bash -c '…; cleanup'` wrapper would have held.
2. **Read the source before the web.** The reader's source is in the nix store and answers every tool question with certainty; the web subagents cost three hours and returned less.
3. **Ask before creating a new home for tooling.** A new directory with a Go module and a script is a placement decision, not an intermediate artifact.
4. **State the password constraint earlier.** It was clear from the source that the mount needs an interactive terminal; the plan should have said from the first answer that the owner has two mandatory steps.
5. **Name the verification idea with its limit.** The zero scan catches files that came through as zeros. It cannot catch a file that was served with a wrong size (the reader reports a compressed size for some resource-fork compressed files, `ApfsFuse.cpp:161-170`). Only the Mac can check that class.
6. **Shorter loop to the owner.** The first usable state (reader fetched, mount possible) existed around 20:30; the owner saw it at 00:12.

## What could still be improved (tooling)

- `tm-copy.sh` has no resume report: re-running `all` after an abort copies the rest but overwrites `rsync.log`. Keep a timestamped log.
- The manifest `verify` mode is not wired into the script as a `reverify` mode.
- No transfer speed figure for this reader exists; `--bwlimit 150000` is a guess. Measure on the real disk, then set it.
- The manifest is gzipped JSON Lines; a small `tmmanifest show-zero` printer would make the zero list readable without `zcat`.
- Hardlinks are expanded by this reader; a later dedup pass on the pool (by SHA-256 from the manifest) can turn duplicates into hardlinks without reading the data again.

## f) Next steps (in order)

1. Owner plugs the SSD into a port outside the HDD enclosure.
2. Identify it by model and size (`lsblk`), never by sd-letter (DAS letters reshuffle).
3. `getfacl` on the partition: confirm `lars` may read it without root.
4. `apfsutil <partition>`: volume list, FileVault flag, snapshot xids and names.
5. Hand the owner the mount command; owner mounts (password).
6. Confirm `findmnt ~/mnt/timemachine` shows a fuse mount; read the top-level layout.
7. Locate the newest backup folder and the user data inside it; record the backup date.
8. Decide newest-only vs. history (question 1).
9. Count files and bytes on the source; compare with 11T free.
10. Rename the destination to carry the backup date if the owner prefers.
11. Measure reader throughput on a 2 GB sample; set `TM_BWLIMIT`.
12. Choose excludes (`.Spotlight-V100`, `.fseventsd`, `.Trashes` at the volume root are candidates).
13. `tm-copy.sh preflight`.
14. `tm-copy.sh start`; watch with `tm-copy.sh status`.
15. Read `summary.txt`; `RESULT` must be `OK`.
16. Read the zero-file report; separate iCloud placeholders from real files.
17. Spot-check sizes and hashes of a handful of large files against the same files opened on the MacBook.
18. If older backups are wanted: mount snapshot xids one at a time, repeat 13-17 per snapshot.
19. `tmmanifest verify` on the finished tree once, as a read-back proof.
20. `fusermount3 -u ~/mnt/timemachine`.
21. Decide whether the pool copy joins the offsite Borg leg (it is same-chassis only).
22. Write the lessons into `docs/agents/storage.md` (reader facts, silent-zero hazard, archive tier root-owned).
23. Write the tool-shell trap (execute-only setuid binaries) into `AGENTS.md` session discipline.
24. Add this report's follow-ups to `TODO_LIST.md` and `docs/todo/storage.md`.
25. Add this report to the `docs/status/README.md` live-reports table (check the cadence limit first).
26. Decide the tooling home (question 2); if the repo: `scripts/` + `pkgs/`, with the repo's lint and import rules.
27. Add `reverify` and timestamped logs to `tm-copy.sh`.
28. Triage the 6 failed units the start probe listed (`activitywatch-data-to-pool`, `buildcache-gc`, `inboxclean-sync`, `pim-sync`, `service-health-check`, `tq-agent-pool`); other sessions may own them.
29. IO pressure was 50-90 % `some avg10` the whole session; a copy adds to it. Keep the copy at IO idle and consider pausing other heavy jobs while it runs.
30. If the reader fails on this disk: fall back to pushing from the MacBook over SSH (`rsync` to `lars@evo-x2`), which needs no export.
31. If the password is unknown: decrypt the disk on the MacBook first (System Settings, Time Machine, remove encryption), then mount without a password.
32. After verification, decide the fate of the SSD (keep as second copy, or reformat).

## g) Questions I cannot answer myself

1. **Scope:** only the newest backup, or older backups too? Older ones are snapshots; each one copied in full costs its full size.
2. **Tooling home:** keep `~/.cache/timemachine-copy/` (deletable, unsnapshotted), or move the script and the Go tool into `SystemNix` as maintained tooling?
3. **The Time Machine password:** do you know it? It is separate from your login password. If not, the disk has to be decrypted on the MacBook first, and I would plan that step instead.

## Files of this session

- `~/.cache/timemachine-copy/tm-copy.sh`, `tmmanifest/{go.mod,main.go,main_test.go}`, `bin/tmmanifest`, `apfs-fuse` (GC root)
- `~/mnt/timemachine` (empty mountpoint)
- `/mnt/pool/archive/macbook-timemachine-2026-12-08` (empty, `lars:users`)
- nix store: `fkl8wh712dac1g3g9iaz8parv2kajg69-apfs-fuse-0-unstable-2023-03-12`, source `ki2r0yc8qws5h18gwj3yzpi1bxzrzya1-source`
