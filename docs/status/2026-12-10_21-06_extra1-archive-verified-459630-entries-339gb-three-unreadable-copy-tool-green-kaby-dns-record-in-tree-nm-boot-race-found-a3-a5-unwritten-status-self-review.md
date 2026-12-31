# Extra1 archive verified, copy tool green, kaby DNS record in tree: a NetworkManager boot race found before the static profile was written — full status and self-review

**Created:** 2026-12-10 21:06 CET
**Plan:** `docs/planning/2026-12-10_02-55_SUPERB-extra1-backup-completion-and-kaby-first-class-host.md` (12 tasks A1-A12, 50 steps B01-B50; tombstone `EXECUTING`)
**Thread:** third report of one session (02:55 to 21:06). The session was cut once for length and resumed at 19:41 from a handoff summary. The two earlier reports have no README addendum of their own: `2026-12-10_01-12_extra1-apfs-to-pool-tooling-zero-bytes-copied-kaby-host-status.md` and `2026-12-10_05-30_extra1-copy-54-percent-three-files-vanished-run-ends-before-its-verdicts-copy-selftest-red-in-head-kaby-a3-a5-unstarted-status.md`. This report supersedes both in facts.
**Order that produced it:** the owner asked for a full status, then "WAIT FOR INSTRUCTIONS". Nothing was implemented after that order; this report, its README addendum and its harvest rows are the only writes.

## Scope: what this report verified, and what it did not

**Pinned commit:** HEAD `dc4aeb993` (`git rev-parse --short HEAD`, 20:36; working tree clean at report time; 1 commit ahead of `origin/master` at 20:45, the daemon pushes).

**Verified in the last segment (19:41 to 21:00, each a fresh command):**

- The end of verification run 2: `sudo -n grep -a '^\[[0-9][0-9]:…' ~/.cache/kaby/extra1-copy-20261210-183516-2127983.log | tail` read at 19:41 (verdict lines quoted below), and the unit's exit status in the journal: `extra1-verify-2.service: Main process exited, code=exited, status=2`, 19:04:46.
- The copy selftest at HEAD: `bash scripts/test-extra1-copy.sh` → rc 0, **131 ok / 0 FAIL / 9 mutation legs** (`~/.cache/kaby/selftest-status-20261210.out`, 20:40).
- `nix build --no-link --print-out-paths .#checks.x86_64-linux.extra1-copy-selftest` → built in the sandbox, `/nix/store/5j6wf6i2hrbl4kc4zzc5gdbha07szjpf-extra1-copy-selftest` (drv `x4n8wshw…`, 20:41).
- Four toplevel evals with the kaby DNS record in tree, all OK: `kaby` 36 s (`jwjgpnhcf…`), `kaby-iso` 61 s (`7mj3kc0v7…`), `rpi3-dns` 26 s (`5gcs2yw7c…`), `evo-x2` 130 s (`w129z7pry…`), log `~/.cache/kaby/status/evals-20261210.log` (20:39 to 20:44).
- `dig +short kaby.home.lan @192.168.1.53` → `192.168.1.150`; `@192.168.1.151` → `192.168.1.150` (20:40): the record is **not deployed**.
- The APFS disk is still mounted: `/dev/sde2 /home/lars/mnt/extra1 fuse ro`, apfs-fuse pid 1290758 (20:40).
- The archive exists: `/mnt/pool/archive/extra1-2026-12-09/` holds `root/` and `private-dir/`; pool `15T` total, `4.4T` used, `11T` free (20:40).
- Run 2's list files: `zero-20261210-183516-2127983.txt` 20 lines, `walk-errors-20261210-183516-2127983.txt` 6 lines (3 paths), `list-diff-20261210-183516-2127983.txt` 0 bytes, `nonbmp-20261210-183516-2127983.txt` 3,664 bytes and NUL-separated (15 names).
- The script that produced run 2 (`extra1-verify-20261210-1835.sh`, sha256 `8e6eefbb…`) differs from the tree's `scripts/extra1-apfs-copy.sh` (sha256 `c8b0bcf7…`) in **12 diff lines, the checksum-verdict block only**.
- Source reads in pinned nixpkgs `f13cc22` and in NetworkManager 1.56.0's man page, cited by file and line below.

**Verified earlier in this session and NOT re-run in the last segment** (from the session's own records; each names its artifact):

- The copy unit's end (07:41:06) and rsync's statistics block, from the unit's journal.
- Verification run 1 (16:38:59 to 18:27:13), including the 78.5-minute checksum pass, from its log `~/.cache/kaby/extra1-copy-20261210-163859-817981.log`.
- The root cause of the 1,081 `(95)` messages (rsync 3.5.2 source, `flist.c:1225`), the name-variant probe of the 3 unreadable entries, the `shellcheck` and `nix fmt` passes, and the `apfs-copy` app build. The `apfs-copy` build predates the last script edit, so that path is stale evidence.

**NOT verified here, and why:**

- **Nothing was checked on the Mac.** Whether the 20 all-zero files are empty on the source or are failed reads through apfs-fuse is undecidable from this box (blocked: owner hands).
- **The 3 unreadable entries are not in the archive** and no read-only workaround exists from Linux (blocked: owner hands, see d1).
- **The tree's checksum-verdict wording never ran against the real volume.** It is covered by fixtures only; run 2 skipped the checksum pass, and run 1 used an older script.
- **The new pin in `tests/test-cloud-domain.nix` was not executed.** I did not locate the check attribute that runs `tests/default.nix` before the order to report came; only the four toplevel evals are green.
- **Nothing of kaby A3 to A5 exists.** No toolset, no static profile, no deploy wrapper was written. The design of the static profile changed today (section d7) and is unproven: no VM boot, no `nmcli` run.
- **192.168.1.152 is free now, not reserved.** The router's DHCP pool is unknown to me; a ping and the ARP table said "unused" at 05:xx.
- **The offsite Borg interplay is quoted, not re-verified.** The 9 h 55 min run and its stop come from the 18:55 report's README addendum written by the session that owns that work.
- **Deployed state was not read.** No evo-x2 or rpi3-dns generation was switched by this session; everything kaby-related in this report is in tree only.
- `shellcheck` and `nix fmt` were not re-run at HEAD `dc4aeb993` after the daemon's last reformat. The selftest and the sandbox build are the fresh gates; the linters are a day-old reading.

## The outcome in one table

| Question                             | Answer                                                                            | Evidence                                                                      |
| ------------------------------------ | --------------------------------------------------------------------------------- | ----------------------------------------------------------------------------- |
| Did the copy finish?                 | Yes, 07:41:06, rsync exit 23 (3 files vanished)                                   | unit journal, read 07:4x                                                      |
| How much landed?                     | 459,630 entries, 339 GB, in 4:49:28 at 19.5 MB/s                                  | rsync statistics block                                                        |
| Is every readable entry on the pool? | Yes: source 459,630 = destination 459,630, by path and size, symlinks by target   | run 2, 18:37:16, `✓ every source entry exists on the pool with the same size` |
| Is the content identical?            | 0 differences in a full checksum pass over everything rsync could read (78.5 min) | run 1, difference list 0 bytes                                                |
| What is missing?                     | 3 entries the reader cannot resolve (0.0007 % of the entries)                     | run 2 walk-error verdict, list file                                           |
| What is suspicious?                  | 20 all-zero files, all build scratch by name, unchecked on the Mac                | run 2, `zero-20261210-183516-2127983.txt`                                     |
| Is the disk unmounted?               | No. Still mounted, FUSE process alive                                             | `findmnt`, `pgrep`, 20:40                                                     |
| Is the tool in the repo?             | Yes: script, selftest (131 ok), flake check, app                                  | fresh runs at HEAD                                                            |
| Is `kaby.home.lan` live?             | No. In tree, eval-green on 4 hosts, both resolvers still answer 192.168.1.150     | evals 20:39 to 20:44; `dig` 20:40                                             |

Against the plan's own definition of "done" (§1.2, six criteria): **2 met** (copy finished with its verdict; path + size equal), **1 partly** (zero report explained by name, not confirmed on the Mac), **3 open** (the checksum pass prints "not complete", not `✓`; the disk is mounted; the numbers are not in the runbook).

## a) FULLY DONE

1. **The Extra1 copy ran to its end and was verified twice** (A1, B01 to B04, B06, B12 of the plan's read steps).
   - Evidence: copy unit `extra1-copy.service` 02:51:36 to 07:41:06; run 1 log `extra1-copy-20261210-163859-817981.log`; run 2 log `extra1-copy-20261210-183516-2127983.log` and journal exit status 2.
   - rsync statistics: 459,631 files listed (380,756 regular, 77,794 directories, 1,081 symlinks), 459,630 created, total size 339 GB, literal data 339 GB, elapsed 4:49:28, 19.5 MB/s.
   - Run 1's checksum pass (17:08:39 to 18:27:13, `--checksum --dry-run --itemize-changes`, content only): difference list **empty**, rsync exit 24 for the 3 unreadable entries.
   - Run 1's "2162 rows differ" was a false alarm: apfs-fuse reports symlink size 0, btrfs reports the target's length. Run 2 compares symlinks by target and prints the `✓`.
   - Archive: `/mnt/pool/archive/extra1-2026-12-09/`, plain files, `lars:users`.
   - Excluded by design: `root/docker` (11 sparse Docker Desktop images, 8.2 TB logical), `root/go-cache` (0.44 GB), macOS bookkeeping directories. The owner ruling on `root/docker` is open (question 1).

2. **The 1,081 `(95)` messages are explained to the source line** (A2 side finding).
   - apfs-fuse reports symlink mode 0755; a Linux symlink is always 0777 and cannot be chmod'ed (btrfs answers EOPNOTSUPP, 95). rsync's sender never applies `--chmod` to symlinks (`flist.c:1225`); the receiver chmods when the modes differ and `do_chmod` returns the error under `preserve_perms`.
   - Decision: keep `-a`, so a real chmod failure stays visible, and classify the symlink-mode messages as a known class (pinned by the `messages` case and a mutation leg).

3. **The copy tool is in the repo and green at HEAD** (A2, B08 to B12).
   - `scripts/extra1-apfs-copy.sh` (about 455 lines): exit contract 0 clean / 1 stopped / 2 "on the pool, a human must look"; one list file per verdict (`progress-`, `rsync-messages-`, `nonbmp-`, `list-diff-`, `zero-`, `walk-errors-`, `verify-<run>.txt`); non-BMP name preflight; symlinks compared by target; a walk-error verdict (the blind spot that hid the 3 entries); checksum pass that is never `✓` unless rsync exited 0; `EXTRA1_FIXTURE`, `EXTRA1_OWNER`, `EXTRA1_VERIFY_ONLY`, `EXTRA1_VERIFY`.
   - `scripts/test-extra1-copy.sh`: 15 cases (`names zero_report probe_window sparse default_excludes empty_excludes custom_excludes refuses checksum verify_cutoff lists partial walk_errors nonbmp messages`), 9 mutation legs plus a comment-only control; the mutation legs run only while every case is green.
   - Fresh at `dc4aeb993`: selftest rc 0, 131 ok, 0 FAIL, 9 mutations; `checks.x86_64-linux.extra1-copy-selftest` builds green in the nix sandbox.
   - `flake/parts/checks/selftests.nix` (the check) and `flake/parts/apps.nix` (app `apfs-copy`) are wired.
   - Earlier in the session: `shellcheck -x` clean on both scripts; `nix fmt -- … --fail-on-change` clean; the app derivation built. Not re-run at HEAD (see scope).

4. **The kaby DNS record is in tree and evaluates on all four hosts** (A4 DNS half, B19 to B21, eval part of B23).
   - `platforms/common/dns-local.nix:89`: `hostRecords.kaby = "192.168.1.152"` (single source).
   - `platforms/nixos/system/dns-blocker-config.nix:121`: host record merged last into evo-x2's local records and a dnsblockd device entry for kaby.
   - `platforms/nixos/rpi3/default.nix:270`: the same merge on the failover peer.
   - `tests/test-cloud-domain.nix:111`: a pin that `kaby.home.lan` answers kaby's address and that no host is also a subdomain (written, not executed).
   - Fresh evals at 20:39 to 20:44: `kaby`, `kaby-iso`, `rpi3-dns`, `evo-x2` toplevels all OK.

5. **Plan hygiene**: the plan carries its `EXECUTING` tombstone; the 05:30 report exists; this report, its README addendum and its harvest rows are written.

## b) PARTIALLY DONE

1. **A1, the backup round: copy and verification done, close-out open.** Open: the Mac check of the 20 all-zero files; the rescue of the 3 unreadable entries; the unmount (B36); the numbers in `docs/agents/storage.md` (B07). Blocker: two of the four need the owner's hands (the Mac, and the word to unmount). Effort S for B07 and B36.
2. **A2, the tool: code done, docs and cutover open.** Open: the runbook bullet "Copy it unencrypted" (`docs/agents/storage.md:123`) still describes the old ad-hoc copy; B13 (`~/.cache/kaby/extra1-copy.sh` is still the old script, a split brain with the repo script); the linters at HEAD. Blocker: none. Effort S.
3. **A4, kaby network: DNS half done, machine half not written.** `kaby.home.lan` is not deployed (both resolvers answer the wildcard 192.168.1.150; B24 deferred on purpose: an evo-x2 deploy restarts dnsblockd, and kaby is not installed). The static profile on kaby (`ensureProfiles`), `kaby.lanAddress`, `kaby.staticAddress.enable`, the `systems/kaby.nix` flag and the nameservers are designed and unwritten, and the design changed today. Blocker: none for the code; the owner ruling §G.2 for the crush shape (defaults chosen). Effort M.
4. **A8, unmount: not done, safe to do now.** The disk has not been needed mounted since run 2 ended at 19:04:46. Blocker: I was ordered to report and wait. Effort S.
5. **A9, docs hygiene: this report only.** Open: README rows for the 01:12 and 05:30 reports (both have none, fresh grep), the harvest of their §f, the inline annotation of the 2026-12-09 00:14 report ("not a Time Machine volume, zero snapshots"), a plan addendum, `docs/services/kaby.md` and the AGENTS.md host row (both still say kaby has no `home.lan` record). Effort S to M.
6. **B50, git: tree clean, commit hygiene absent.** 106 commits since 02:50, every one a `chore: auto-commit N changed file(s) (heuristic)` daemon commit; none carries the verdicts B12 asked for. The tree is 1 commit ahead of origin. Not my commit to reshape without an order.

## c) NOT STARTED

| Task             | What is planned                                                                      | Why not                                                                                                                            | Still wanted?                                                     |
| ---------------- | ------------------------------------------------------------------------------------ | ---------------------------------------------------------------------------------------------------------------------------------- | ----------------------------------------------------------------- |
| A3 (B15 to B18)  | kaby toolset, `pkgs.crush` 0.104.0, fish for `lars`, "no config, no keys" documented | Designed twice, never written: the copy's verdicts and the FUSE slowness took the day                                              | Yes, the owner's own complaint ("bit worried you go too minimal") |
| A5 (B25 to B27)  | `scripts/kaby-deploy.sh` in the rpi3 shape, app `deploy-kaby`                        | Behind A4                                                                                                                          | Yes                                                               |
| A6 (B28 to B31)  | Fresh ISO, partition, install, first boot                                            | Needs the machine and a desk                                                                                                       | Yes                                                               |
| A7 (B32 to B35)  | node_exporter, Gatus checks, dashboard tile, registry entry                          | Behind A6                                                                                                                          | Yes                                                               |
| A10 (B41, B42)   | `nix-import-lint` NIL005 and `doc-counts`                                            | Not triaged by this session. The 18:55 report already names the NIL005 cause (a sops file rpi3 references that is not in the tree) | Yes, unrelated to this thread                                     |
| A11 (B43 to B45) | AI soak of the IQ2_XS quant on hardware                                              | Behind A6                                                                                                                          | Yes                                                               |
| A12 (B46, B47)   | Offsite Borg coverage of the archive copy                                            | §G.3 unanswered; also waits on the Borg excludes deploy                                                                            | Owner decision                                                    |
| B48              | The new traps in AGENTS.md                                                           | Listed in this report's appendix, not moved                                                                                        | Yes                                                               |
| B49              | Trash the scratch artifacts                                                          | Nothing trashed yet; list in the appendix                                                                                          | Yes                                                               |

## d) TOTALLY FUCKED UP, broken or harmful

1. **Three entries of the backup were not copied, and Linux cannot copy them.** Severity: high for completeness, small in count.
   - What: two files of a Notes export (one without extension, one `.md`) under `root/backups/2026-03-31-downloads-or-bin/Export-68d651f0-…/`, and one PicList image `pexels-viktorya-sergeeva-…-14267199.jpg` under `root/backups/2026-04-05/archived/PicList/pics/`. Every path is in `~/.cache/kaby/walk-errors-20261210-183516-2127983.txt`.
   - Root cause: the volume lists them (readdir) but every lstat answers ENOENT. All three carry an emoji from Unicode 12 or later (🪙 U+1FA99, 🫂 U+1FAC2); the 12 other non-BMP names that copied fine carry none. Each name has exactly one normalization form and lookup by it fails, so this is not an NFC/NFD problem. apfs-fuse is `0-unstable-2023-03-12`.
   - Mitigation: none from this box. On the Mac: rename or copy the three files, plug the disk back in, rerun `sudo bash scripts/extra1-apfs-copy.sh`. It resumes (rsync) and re-verifies.
2. **Twenty all-zero files sit on the pool, "explained" by name only.** Severity: unknown until checked; they are Gradle `last-build.bin` files and Go fixtures such as `only-null.toml`, `invalid-gzip.tgz`, `huffman-null-max.in`, which are plausibly zero on the source too. The trap stands: the reader returns zeros on a failed read and says nothing. Until the owner opens them on the Mac, this is a suspicion, not a clearance. List: `~/.cache/kaby/zero-20261210-183516-2127983.txt`.
3. **The checksum pass can never print `✓` while the 3 entries are unreadable.** rsync exits 24 for them, so the tool says "not complete" over an empty difference list. That is the truthful verdict; the plan's "done" criterion 4 is unmeetable as worded until the Mac-side rescue happens.
4. **My mount point fed the offsite Borg run.** Per the 18:55 report's README addendum: the 06:30 fire ran 9 h 55 min, spent hours on the 8 TiB sparse Docker image behind `~/mnt/extra1` (this thread's mount), then uploaded that disk's models at about 2 MB/s; 63.3 GB reached the box (77.4 GB of 1 TB used); it was stopped by hand at 16:25:37. The other session's fix (excludes for `/home/lars/tmp` and `/home/lars/mnt` plus a mount audit) is in tree and not deployed. **The disk is still mounted at 20:40, so the hazard is still present if that timer is released.** Root cause on my side: I mounted an ad-hoc disk under a path the Borg job backs up, and never asked who else reads under `/home/lars`.
5. **The copy unit itself ended as "failed".** rsync 23 (3 vanished files) made the old script print `✗ rsync failed`, so `extra1-copy.service` is failed with status 1 in the journal although 459,630 entries landed. Anyone reading unit state alone reads "failed".
6. **`kaby.home.lan` in tree, the resolvers not deployed: a record that is not true yet.** If kaby were installed tonight it would be reachable by that name at the wrong machine (192.168.1.150 is evo-x2). Mitigation: `kaby.local` (mDNS) and the address; the runbook must say so until the deploy.
7. **A boot race in the planned static profile, found before writing it (the useful failure of the day).**
   - The plan (B22) and my own earlier design put the static address in `networking.networkmanager.ensureProfiles`. NixOS writes those profiles to `/run/NetworkManager/system-connections/<id>.nmconnection` **after** `NetworkManager.service` has started, then runs `nmcli connection reload` (`nixos/modules/services/networking/networkmanager.nix:654-676`).
   - In the gap, NetworkManager with no profile auto-creates "Wired connection N" (DHCP) and activates it. The declarative profile then arrives second and may never own the device: the box would come up on a DHCP address after a reboot, which defeats the purpose of A4.
   - Upstream's own test sets `networking.networkmanager.settings.main.no-auto-default = "*"` with the comment "this is needed so NM doesn't generate 'Wired Connection' profiles and instead uses the default one" (`nixos/tests/networking/networkmanager.nix:56-58`). The option is documented in NetworkManager.conf(5) 1.56.0 (lines 154 to 176).
   - Not known: whether NetworkManager auto-activates a profile that arrives through `reload`. So the design also needs an explicit activation (`nmcli connection up kaby-lan` after the reload) and a VM test that boots, asserts, reboots and asserts again.
   - The plan's verification (B23 eval, B24 dig after deploy) cannot see this class at all.
8. **The tree script's newest block has never met the real volume** (12 diff lines, checksum verdict wording). Fixture-only.
9. **Not fucked up, for the record:** no data was lost, nothing was deleted, no deployed service was touched, no secret was written.

## e) WHAT WE SHOULD IMPROVE

Process and design, not bugs:

1. **Ad-hoc mounts never under a backed-up path.** Impact: a 10-hour backup run and 63 GB of quota. Fix: mount guest disks under a declared, root-owned `/mnt/<name>` (or `/run/media`), and deploy the Borg excludes that are already in tree.
2. **Write the runbook when the measurement lands, not "at the end".** The copy ended 07:41; the numbers are still not in `storage.md` 13 hours later. Fix: B07-sized doc writes are part of the task that produced the number, never a tail item.
3. **Self-harvest at authoring time, every report.** Two reports of this thread (01:12, 05:30) have no README addendum and no harvest. Fix: this report carries both; the rule already exists in AGENTS.md.
4. **Handoff summaries must carry two hashes.** "Final script sha `8e6eefbb…`" was already stale at handoff (tree: `c8b0bcf7…`). Fix: "sha that produced the evidence" next to "sha in tree", always.
5. **Ask "what runs in the gap?" for anything a post-start unit applies.** The `ensureProfiles` race was invisible until I went back to the nixpkgs source and upstream's test. Fix: a design step for every "declarative, applied after the daemon starts" mechanism, and a boot-level test before a physical install.
6. **List files must be readable by a human at a desk.** `nonbmp-<run>.txt` is NUL-separated (0 newlines, 15 names). Fix: write it newline-separated like the other lists, or name it `.nul` and say so in the log line.
7. **One session is too long for three tracks.** 18 hours of wall time, one interruption for length, and the kaby track ended with zero lines written after two full designs. Fix: one track per session, a report at the end of each.
8. **Tool output is redacted on the way to the model.** The log line reads "Basic Multilingual Plane" on disk (2 matches) and arrived as "Basic REDACTED Plane". Fix: when a displayed word looks wrong, read the on-disk file before quoting the line.
9. **Plan verification for network configuration is too weak.** An eval and a `dig` cannot prove an address survives a reboot. Fix: a VM test in the plan for every "deterministic address" claim.

## Self-review

**What did I forget?**

1. That other jobs read under `/home/lars` (d4).
2. The runbook numbers at 07:41 (B07), the README rows, the harvest.
3. B13: the old script still lives in `~/.cache/kaby`, a split brain I promised to kill.
4. To close the disk at ~19:05 as I told the owner; the session was cut, and the mount outlived its purpose by two hours so far.
5. To check that the partitioning tools the install runbook uses (`parted`, `mkfs.vfat`, `mkfs.btrfs`) are on the minimal ISO. The ISO is built from the same module; if they are not there, install step 3 fails at the desk. Unverified, queued in f.
6. The new pin in `tests/test-cloud-domain.nix` is written and never run.
7. Scratch files with private paths (`vanished-paths.txt`, the two frozen verify copies, experiment directories) are still in `~/.cache/kaby`.
8. One follow-up of the 05:30 report (its f.30, the Pi's root-run `crush-update-providers` timer) was missing from this table until its harvest log was written: the handoff summary that carried this session across the interruption had dropped it.

**What could I have done better?**

- Ordered the day by what blocks the owner: the unmount and B07 were 15 minutes and are still open; the kaby research was an hour and produced a finding but no code.
- Re-run the checksum pass with the final script on the real volume (about 80 minutes of mostly idle time) instead of leaving the newest block fixture-only.
- Trusted the plan's `ensureProfiles` design less, and sooner: I found the race only while re-deriving the design for this segment.
- Reported at natural boundaries (07:41 copy end, 19:05 verification end) instead of running one 18-hour session.

**What could I still improve?** Section f is the list. The three with the best ratio: unmount the disk, write the storage runbook, land the kaby static profile with `no-auto-default` and the VM test.

**Did I lie?** No knowingly false claim. Two imprecisions to correct: the handoff's "final script sha `8e6eefbb…`" (the tree is `c8b0bcf7…`), and "verification run 2 (final script)" (the tree script changed after the frozen copy was taken).

**Ghost systems** (a capability in the repo that nothing uses): none created. Pending-deploy, not ghosts: the kaby DNS record (resolvers not switched), the `cloud-domain` pin (not run). Worth asking the other way round: the `apfs-copy` app exists and the only volume it was built for is already copied; its value is the next APFS disk, so the runbook must point at it.

**Split brains** (one concept, two definitions):

1. `~/.cache/kaby/extra1-copy.sh` (old copy script) and `scripts/extra1-apfs-copy.sh`.
2. Two frozen verify copies under `~/.cache/kaby` and the tree script.
3. `docs/services/kaby.md` and the AGENTS.md host row say "no `home.lan` record"; `dns-local.nix` has one.
4. `docs/agents/storage.md:123` describes the old copy; the repo tool has a different contract.
5. The plan says "NM keyfile profile … dns"; the design now puts the resolvers in `networking.nameservers` (registered by `resolvconf -m 1 -a static`, `network-interfaces.nix:1867-1879`). The plan needs the addendum.

**Scope creep**: the VM test for kaby's address and a toolset of about 28 packages (plan: 15 to 20). Both defensible, both should be the owner's call; neither is written.

**Did we remove something useful?** No.

**Tests**: the copy tool is well covered (15 cases, 9 mutation legs that each fail their case, a control, a sandbox check). kaby has no boot-level test and its new DNS pin has not run. The `apfs-copy` app binary was built once, never executed end to end.

**Inherited claims re-verified**: the Borg numbers are quoted from the owning session's report, not re-verified. The rsync and apfs-fuse causes were verified against source in the earlier segment. The NM mechanism was verified against source today.

## f) Up to 50 things to do next (ranked by impact)

**Tracked where:** "plan" = the plan's task table (stay there while it is `EXECUTING`, deliberately not minted as queue rows: a second surface would dispatch a second agent onto work in flight). "Row" = harvested by this report.

| #  | Task                                                                                                                                                                                                                                    | Impact            | Effort   | Category      | Tracked                                                                                                                                                                        |
| -- | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ----------------- | -------- | ------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ |
| 1  | Unmount the Extra1 disk (`sudo umount /home/lars/mnt/extra1`), prove `pgrep -af apfs-fuse` empty; removes the Borg hazard today                                                                                                         | High              | S        | Cleanup       | plan B36 (waits on the owner's word)                                                                                                                                           |
| 2  | Owner: check the 20 all-zero files on the Mac against `zero-20261210-183516-2127983.txt`                                                                                                                                                | High              | S        | Verification  | row (library, blocked:user)                                                                                                                                                    |
| 3  | Owner: rename or copy the 3 unreadable files on the Mac, replug, rerun `sudo bash scripts/extra1-apfs-copy.sh`                                                                                                                          | High              | S        | Verification  | row (library, blocked:user)                                                                                                                                                    |
| 4  | Ruling: `root/docker` (11 sparse images, 8.2 TB logical) and `root/go-cache` in the archive or not                                                                                                                                      | High              | decision | Decision      | row (library, decision)                                                                                                                                                        |
| 5  | Write the copy's numbers and the tool's contract into `docs/agents/storage.md` (B07, rewrite of the line-123 bullet)                                                                                                                    | High              | S        | Documentation | plan B07                                                                                                                                                                       |
| 6  | kaby static profile: `kaby.lanAddress` (read-only, from `hostRecords`), `kaby.staticAddress.enable`, `ensureProfiles` **plus** `settings.main.no-auto-default = "*"` **plus** an explicit activation, resolvers from `networking.local` | High              | M        | Feature       | plan B22 + row (queue)                                                                                                                                                         |
| 7  | VM test `tests/test-kaby-network`: boot, assert address, single profile, `/etc/resolv.conf`; reboot; assert again                                                                                                                       | High              | M        | Quality       | row (queue, same row as 6)                                                                                                                                                     |
| 8  | `systems/kaby.nix`: `kaby.staticAddress.enable = !isIso`; eval that the ISO profile has no profile and stays on DHCP                                                                                                                    | High              | S        | Feature       | plan B22                                                                                                                                                                       |
| 9  | kaby toolset, `pkgs.crush`, fish for `lars`, "no config, no keys" in the runbook (B15 to B17)                                                                                                                                           | High              | M        | Feature       | plan A3                                                                                                                                                                        |
| 10 | `scripts/kaby-deploy.sh` and app `deploy-kaby` (rpi3 shape, no dnsblockd probes), shellcheck, refusal smoke tests                                                                                                                       | Medium            | M        | Feature       | plan A5                                                                                                                                                                        |
| 11 | Run the new `cloud-domain` pin: find the check attribute and build it                                                                                                                                                                   | Medium            | S        | Quality       | plan B23                                                                                                                                                                       |
| 12 | Rerun the checksum pass with the tree script once the 3 files are rescued; it must end `✓`                                                                                                                                              | Medium            | 80 min   | Verification  | plan B06                                                                                                                                                                       |
| 13 | Deploy evo-x2 and rpi3-dns so `kaby.home.lan` goes live, then `dig` against both (B24); needs a window, dnsblockd restarts                                                                                                              | Medium            | M        | Deploy        | plan B24                                                                                                                                                                       |
| 14 | `docs/services/kaby.md`: identity facts, deploy, open items                                                                                                                                                                             | Medium            | S        | Documentation | plan A9                                                                                                                                                                        |
| 15 | AGENTS.md: host row for kaby and the new traps (appendix)                                                                                                                                                                               | Medium            | S        | Documentation | plan B48                                                                                                                                                                       |
| 16 | B13: turn `~/.cache/kaby/extra1-copy.sh` into a pointer to the repo script                                                                                                                                                              | Medium            | S        | Cleanup       | plan B13                                                                                                                                                                       |
| 17 | Check that `parted`, `dosfstools`, `btrfs-progs` are on the minimal ISO; add them to the ISO profile if not                                                                                                                             | Medium            | S        | Bug (latent)  | row (not minted: plan B28 covers the ISO rebuild)                                                                                                                              |
| 18 | `nonbmp-<run>.txt`: newline-separated or renamed `.nul`, with a selftest leg                                                                                                                                                            | Low               | S        | Quality       | plan A2 follow-up                                                                                                                                                              |
| 19 | Plan addendum: A1 outcome, B24 deferred, the `no-auto-default` correction to B22                                                                                                                                                        | Medium            | S        | Documentation | plan A9                                                                                                                                                                        |
| 20 | Ruling: does the archive copy join offsite Borg (after the excludes deploy); APFS disk kept or wiped                                                                                                                                    | Medium            | decision | Decision      | row (library, decision)                                                                                                                                                        |
| 21 | A10: triage `nix-import-lint` NIL005 (rpi3 sops file) and `doc-counts`                                                                                                                                                                  | Medium            | S        | Bug           | plan A10                                                                                                                                                                       |
| 22 | Annotate the 2026-12-09 00:14 report inline: "not a Time Machine volume, zero snapshots"                                                                                                                                                | Low               | S        | Documentation | plan B40                                                                                                                                                                       |
| 23 | Trash the scratch artifacts (appendix list) and verify with `trash-list`                                                                                                                                                                | Low               | S        | Cleanup       | plan B49                                                                                                                                                                       |
| 24 | Re-run `shellcheck` and `nix fmt --fail-on-change` at the final HEAD for both copy scripts                                                                                                                                              | Low               | S        | Quality       | plan A2 tail                                                                                                                                                                   |
| 25 | Host-record uniqueness invariant (two hosts, one address) in `tests/test-cloud-domain.nix`                                                                                                                                              | Low               | S        | Quality       | not harvested (do it with item 11)                                                                                                                                             |
| 26 | Build a fresh ISO after A3 and A4; verify `/etc/kaby-flake`                                                                                                                                                                             | Medium            | M        | Build         | plan B28                                                                                                                                                                       |
| 27 | Install kaby, first boot: `kaby.local`, the address, SSH as `lars` and `root`, `passwd lars`                                                                                                                                            | Critical for kaby | L        | Install       | plan B29 to B31                                                                                                                                                                |
| 28 | kaby observability: node_exporter, Gatus checks, dashboard tile, registry entry                                                                                                                                                         | Medium            | L        | Feature       | plan A7                                                                                                                                                                        |
| 29 | crush on kaby: first-run behaviour with an empty HOME (does it create its XDG directories?)                                                                                                                                             | Low               | S        | Quality       | plan A3 tail                                                                                                                                                                   |
| 30 | AI soak of the IQ2_XS quant on real hardware; close or re-open the CUDA/Vulkan row                                                                                                                                                      | Medium            | M        | Measure       | plan A11                                                                                                                                                                       |
| 31 | A manifest mode for the copy tool: re-verify the archive later without the disk                                                                                                                                                         | Medium            | M        | Feature       | plan §2.4                                                                                                                                                                      |
| 32 | Throughput note for the runbook: 19.5 MB/s through USB bridge and FUSE, 339 GB in 4:49:28                                                                                                                                               | Low               | S        | Documentation | part of item 5                                                                                                                                                                 |
| 33 | A repo rule: ad-hoc mounts go under `/mnt`, never under a backed-up path                                                                                                                                                                | Medium            | S        | Documentation | not harvested (one line in AGENTS.md with item 15)                                                                                                                             |
| 34 | The Pi's root-run `crush-update-providers` timer (rpi3 runs a root-owned timer that downloads crush provider catalogs): keep, drop or run as a user, recorded in `docs/todo/services.md`                                                | Low               | S        | Documentation | NOT HARVESTED on purpose: the queue's ratchet cap is exceeded (3582 open rows against 3555, +27 with this report's row), so one row was minted; carry it into the next harvest |

**Harvest:** minted **1 queue row** (item 6 + 7, `docs/todo/services.md`, title quoted there) and **4 library-only rows** in `docs/todo/storage.md` (items 2, 3, 4, 20). Closed by this session: 0. The ratchet is disclosed, not hidden: the row is the correction of a task in flight and is executed next. Items marked "plan" stay in the plan's table. NOT HARVESTED on purpose: items 17, 25, 33, 34 (reasons in the rows). A harvest log with the state of every §f item was appended to the 01:12 report (50 items) and to the 05:30 report (36 items). Gate after the edits: `bash scripts/check-todo-system.sh` rc 0, `OK: TODO queue/library structure clean`; its WARNs are the pre-existing ones (ratchet +27, 132 pairing drifts, unharvested reports of other sessions).

## g) Three questions I cannot answer myself

1. **`root/docker` and `root/go-cache` on the Extra1 disk: in the archive or out?** The 11 Docker Desktop images claim 8.2 TB logical on a 348 GB volume (sparse); whether they are rebuildable is yours to say. I excluded both by design and cannot tell data from cache.
2. **kaby: is `192.168.1.152` safe to own, and how much crush parity do you want?** I probed the address unused today, but I cannot see the router's DHCP pool or its static leases. And the plan's §G.2: plain `pkgs.crush` 0.104.0 with no config and no keys (my default), or evo-x2 parity (NUR, Home Manager, `crush-config`, sops, which needs an age recipient for kaby)?
3. **The disk and the offsite copy: unmount now, and what is its fate?** The disk has not been needed mounted since 19:04. May I unmount it first thing (recommended, it removes the Borg hazard)? After the Mac-side check: does the 339 GB archive join offsite Borg, and does the APFS disk stay as a second copy or get wiped?

## Appendix A: traps found in this thread (B48 material)

1. rsync exit 23 and 24 are partial-transfer codes; the copied entries are fine, the messages name what is not.
2. apfs-fuse reports symlink size 0 and mode 0755, `st_blocks = 0` (`du` is useless), and returns zeros on a failed read without a message.
3. Names with an emoji from Unicode 12 or later: listed by readdir, ENOENT from lstat, in neither file list. Only a dedicated walk-error verdict catches the class.
4. A bare `(` is literal in a grep BRE; `\(95\)` is a group.
5. The old copy log is a `\r` stream: `tr '\r' '\n'` and `cut` before displaying.
6. `systemd-run` units inherit almost no PATH; a script must export its own.
7. Sparse APFS files report full logical size; a dense copy would fill the pool.
8. NixOS `ensureProfiles` lands after NetworkManager starts; set `no-auto-default = "*"` or the box boots on "Wired connection N".
9. Man pages escape hyphens (`no\-auto\-default`); a plain grep misses them.
10. The model sees redacted tool output ("Multilingual" arrived as "REDACTED"); read the file on disk before quoting.
11. A handoff's "final sha" is a claim about a past moment; diff it against the tree before relying on it.
12. This nixpkgs' VM harness uses one SLIRP stack per VM (`-netdev user,id=user.0`); the old vlan-based `primaryIPAddress` is gone, so a VM test with a fixed address needs its SSH path worked out first.

## Appendix B: scratch artifacts still to trash (B49)

Under `~/.cache/kaby/`: `exp-chmod/`, `exp-fuse/`, `exp-nonbmp.*/`, `rsync-src/`, `selftest-debug/`, `re-test.sh`, `re-test.txt`, `check-links.sh`, `chmod-err-paths.txt`, `name-variants.txt`, `probe-name-variants.sh`, `probe-name-variants.out`, `vanished-paths.txt` (private paths), the frozen copies `extra1-verify-20261210-1638.sh` and `extra1-verify-20261210-1835.sh`, `extra1-copy-log-split.txt` (private), `NM.conf.5`, `status/`; under `/tmp`: `extra1-copy-selftest.*` and `exp-*` work directories. The logs and list files of both runs stay: they are the archive's evidence.

## Appendix C: the task table, item by item

**A tasks:** A1 partly (copy and verification done; Mac check, unmount, runbook open). A2 partly (code, selftest, check and app green; runbook and pointer open). A3 not started (designed). A4 partly (DNS record in tree, 4 evals green, not deployed; machine half unwritten, design corrected). A5 not started. A6 not started (physical). A7 not started. A8 partly (unmount and numbers open). A9 partly (this report only). A10 not started. A11 not started. A12 not started (owner decision).

**B steps:** B01 to B04 done. B05 partly (list file written, runbook not). B06 read: "not complete" over an empty difference list. B07 not written. B08 to B12 done (B12's "verdict in the commit message" impossible under daemon commits). B13 not done. B14 decided by default (§G.2 open). B15 to B18 not started. B19 to B21 done. B22 not written, design corrected. B23 partly (evals green, DNS test not run). B24 deferred. B25 to B27 not started. B28 to B31 not started (physical). B32 to B35 not started. B36 not done. B37 owner decision. B38 this report only. B39 this report only. B40 not done. B41, B42 not started. B43 to B45 not started. B46, B47 owner decision. B48 not moved into AGENTS.md. B49 not started. B50 tree clean, nothing to reshape without an order.

## Owner rulings (2026-12-11 00:45)

Answers to §g, given through the question tool. Recorded in the plan file (header and §9) and in `docs/todo/storage.md`.

| §g  | Answer                                                                                                                         | Where it lands                                                                                                     |
| --- | ------------------------------------------------------------------------------------------------------------------------------ | ------------------------------------------------------------------------------------------------------------------ |
| 1   | `root/docker` and `root/go-cache`: not part of the backup.                                                                     | The storage.md row is ticked `[x]`; both stay excluded, and the kaby wipe discards them.                           |
| 2   | `192.168.1.152` is kaby's address ("sounds fine").                                                                             | The pin in `platforms/common/dns-local.nix` and the static profile stay as designed.                               |
| 2   | kaby's crush: evo-x2 parity (NUR + Home Manager + `crush-config` + sops).                                                      | B17 takes the parity branch.                                                                                       |
| 3   | Offsite Borg: "No for now. But as soon as I make it bigger for sure yes." (the offsite pool has 1 TB in total).                | A12 waits on the enlarged pool: library row "Extra1 archive: join offsite Borg once the offsite pool is enlarged". |
| 3   | The APFS disk: "We need to deal with the 3 files and then Wipe it so we can use it for/as the kaby nixos boot and root drive." | The rescue of the 3 unreadable entries is the gate before the kaby install.                                        |
| new | Unmount: yes, now.                                                                                                             | Done 2026-12-11 00:45 (below).                                                                                     |

**Unmount (A8, B36):** `sudo -n umount /home/lars/mnt/extra1` rc 0; `findmnt /home/lars/mnt/extra1` rc 1; `lsblk` shows no mountpoint on `/dev/sde`; apfs-fuse (pid 1290758) exited by itself within 3 seconds of the unmount, `pgrep -af apfs-fuse` prints nothing.

**What was read off the disk right before the unmount (its last read by this box):** `lsblk`: 1.8T disk, model `CT2000P3PSSD8`, serial `[REDACTED 2026-12-11: serial removed from the public repo]`, transport usb; `sde1` 200M vfat `EFI`; `sde2` 1.8T apfs. `apfsutil /dev/sde2`: one volume, `Extra1 (Case-insensitive)`, 348,162,383,872 bytes consumed, FileVault yes, no snapshots. The volume root holds `private-dir` and `root`, the same two entries as the archive root. So nothing else lives on the disk: the archive covers the whole volume except the two excluded trees and the 3 unreadable entries (the 20 all-zero files are on the pool with their content still unproven).
