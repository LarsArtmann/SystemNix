# TODO — Pixel6

Pixel 6 recovery → media-archive project (extraction DONE; remaining: XML pulls, FLAC/Navidrome, whisper transcription, Immich ingestion, call analytics). **DEVICE DECOMMISSIONED 2026-10-01 (owner: phone broke, no longer used)** — all remaining items work on the EXTRACTED archive and stay valid; nothing new can ever be pulled from the device.

Domain LIBRARY of the [TODO system](../../TODO_LIST.md) — every open item for this domain, any lifecycle. The dispatch QUEUE of agent-actionable (`[ready]`) items is `TODO_LIST.md`; the tq pool harvests only the queue.

House rules (enforced by convention, see AGENTS.md → "TODO System"): file an item under the domain that owns the FIX, not the symptom it mentions; one item = one ask + `**Source:**` pointer — verification narratives go to the status report, never the item; `[x]` rows are pruned to `CHANGELOG.md` at every pass; NO system-state narratives here (AGENTS.md and `docs/services/*` runbooks own state).

Tag legend: `[ready]` agent-actionable · `[blocked:user]` needs sudo/browser/external console/owner hands · `[blocked:push]` needs an upstream push/tag (agents implement, never push) · `[blocked:deploy]` waits on a deploy · `[watch]` time-gated verification · `[decision]` owner question.

## Prioritized

- [ ] [ready] **Udev rule for Google USB vendor 18d1 (adb access)** — durable fix for the expiring per-node ACLs; single blocker for every phone-side pull. Also add `pkgs.android-tools` to system packages
- [ ] [blocked:user] **User: install "SMS Backup & Restore" → export SMS/call logs/contacts XML** (resolves the 428 anonymous-number WAVs)
- [ ] [blocked:user] **User: WhatsApp "Back up now" → re-pull fresh msgstore**
- [ ] [ready] **Enrich `universal-call-recorder/index.csv` with call-log contact names** (depends on the XML pull)
- [ ] [ready] **SHA256SUMS for Signal + WhatsApp + Cube ACR sets** (only UCR WAVs have a manifest)
- [ ] [ready] **Full ffprobe sweep over all 591 UCR WAVs** (5 spot-checked only) — feeds the WAV→FLAC mirror integrity
- [ ] [ready] **Add `backups/pixel6` to btrbk-pool snapshot set + backup-coordination freshness**
- [ ] [blocked:user] **Manual `btrfs scrub` on the pool** (~66 GB of new data since last scrub)
- [ ] [decision] **`SIGNAL_RECOVERY_KEY.txt` placement decision (USER)** — plaintext beside the encrypted backup; password manager + delete recommended
- [x] [ready] **Recover `/tmp/pixel6-*.sh` transfer scripts into `scripts/`** (or reconstruct from the status reports) — done 2026-12-19: reconstructed from the 2026-08-20 report as `scripts/phone-backup.sh` (app `phone-backup`, selftest check, runbook `docs/agents/storage.md` "Phones -> pool"); the /tmp scripts themselves were gone
- [ ] [ready] **WAV→FLAC mirror of UCR archive** (54 GB → ~18 GB; tag during conversion)
- [ ] [ready] **Navidrome audio-archive server (DECIDED over Jellyfin)** — plan: FLAC conversion + tags (mandatory, Navidrome is tags-only) → `modules/nixos/services/navidrome.nix` (port registry, harden + ioTier.background, pool MusicFolder + RequiresMountsFor, `protectedVHost "music"`, homepage tile, Gatus login-body check) → clients (Tempo/Symfonium, Feishin). Later: whisper transcripts → custom tags → search over what was said
- [ ] [ready] **Whisper transcription batch (GPU) over the 591 calls** — feeds RAG (`:8848`/`:8849` already run) + full-text search
- [ ] [ready] **Call analytics + prefix decode** (0/1/3/5 = direction?)
- [ ] [ready] **Immich ingestion of DCIM + WhatsApp media**
- [ ] [ready] **Human-friendly renamed mirror tree** (hardlink mirror, no extra space)
- [ ] [watch] **Phone care while primary** (95% full, ≥50% charge)
- [ ] [ready] **Pool README day-2 update** (signal key, pending XMLs, Navidrome/FLAC plans)

## Backlog (untriaged harvest)

- [ ] [blocked:user] **Motorola: import dnsblockd CA + enroll** **Source:** docs/status/2026-09-30_05-42 §f.24
- [ ] [blocked:user] **Phone mobile-data E2E test (dash + full SSO)** **Source:** docs/status/2026-09-30_05-42 §f.25
- [ ] [blocked:user] **signal-backups pipeline dead since 09-05 (root cause phone-side writer)** **Source:** docs/status/2026-09-29_22-43 §f.16
- [ ] [blocked:user] **Phone-side NetBird DNS integrity (Private DNS bypass + always-on)** — check/disable Android Private DNS (DoT) and always-on adblock VPN that defeat the DNS push; set NetBird always-on **Source:** docs/status/2026-10-23_18-09_dnsblockd-via-netbird-phone-dns-session.md §f.4 + §f.27
- [ ] [blocked:user] **Phone VPN-DNS roaming E2E test** — cellular: gc.home.lan, dnsblock.larsartmann.cloud, blocked ad domain, example.com via dnsblockd (needs the dashboard group first) **Source:** docs/status/2026-10-23_18-09_dnsblockd-via-netbird-phone-dns-session.md §f.5
- [x] [blocked:user] **Motorola edge 60: the first real run of `nix run .#phone-backup` (inventory, then the copy)** — done 2026-12-21: the inventory at 14:28 (3332 files, 4.1 GiB, 163 units, 58 s), the copy in two runs (14:39: stopped after 1746 files when the phone answered nothing once; 16:09 to 17:01, resumed: `CLEAN`, 3331 files on the phone and 3331 on the pool in `/mnt/pool/backups/motorola-edge-60/2026-12-21/files`, three of them compared with the phone by SHA-256 and mtime). The phone taught four things, each fixed and pinned the same day: `/sdcard` is a symlink there and `find` follows it only with a trailing slash (the first inventory printed "the phone lists nothing under /sdcard"); one empty answer of adb is not a phone that left (asked again for 30 s, `--return-seconds`, and the batch that met it is pulled once more); a phone on the cable and on Wi-Fi is listed twice (one hardware serial, the cable's transport is used); the README of a resumed run now is the file and the earlier one goes to `_meta/README-before-<run>.md`.; the next morning (2026-12-22, 08:04) the plain `nix run .#phone-backup` made `2026-12-22/` in 3 min 54 s: 3320 files, 3252 hard links to the day before, 68 copied, and every file equal to the phone's own SHA-256 **Source:** docs/status/2026-12-21_03-46_phone-backup-tool-in-tree-proven-against-a-fake-adb-only-no-byte-copied-phone-never-attached-hdd-pool-sat-unmounted-4h37-after-the-20-11-reboot-full-status-self-review.md, follow-up f.1 and its appendix
- [ ] [decision] **Phone copies on the pool: a second copy beyond the pool's RAID1, or none?** — the runs of a phone land under `/mnt/pool/backups/<name>/<date>/` (`pixel6` since 2026-08-20, `motorola-edge-60` from its first run); `pixel6` is left out of the restic app-dumps repository by the note of 2026-09-22, and the offsite Borg job backs up `/home/lars`, not the pool. A photo therefore exists on the phone and on the pool until one of the two fails. **Source:** docs/status/2026-12-21_02-07 §f
- [ ] [blocked:user] **Export what the adb shell can read beyond files: contacts, SMS, MMS text, call log and calendar into the run directory** — built 2026-12-24, in tree: a run reads 13 providers and the three settings lists into `records/` of the run directory (`--no-records` reads none), every column on its own and joined by the table's ids, proven against a fake adb that answers like the `content` command of Android (eleven cases and fourteen mutation legs; the command's source was read on 2026-12-25, and a second reading of the rules that day closed four more ways to a wrong or misread file). Open: the first real run on the Motorola edge 60, which was not reachable over adb on 2026-12-23, 24, 25 nor 26; it is checked against the counts read on 2026-12-22 (2188 SMS, 355 MMS, 236 calls, 909 contacts, 385 calendar events; counts only, no content read). The MMS attachment files stay out. **Source:** docs/status/2026-12-21_03-46_phone-backup-tool-in-tree-proven-against-a-fake-adb-only-no-byte-copied-phone-never-attached-hdd-pool-sat-unmounted-4h37-after-the-20-11-reboot-full-status-self-review.md (appendix) + docs/agents/storage.md "Phones -> pool (adb)", "Records"
