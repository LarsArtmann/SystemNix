# Takeout re-review: the two remaining accounts, metadata first

**Status:** PROPOSED, partly executed (2026-12-20). The agent-side tooling of §7 is in tree
(§10); everything that needs a decision of §6 (D1 to D8) is open, and no earlier decision
is changed until the owner answers §6.
**Created:** 2026-12-19 14:05 CET. **HEAD at authoring:** `c6094599a`.
**EXECUTED (partial; agent session, 2026-12-20 14:35 CET, HEAD `763922d51`):** the agent-side
steps of §7 are done and listed in §10; the remaining steps wait on the owner's decisions
(§6), not on an executor.
**Reviews and proposes amendments to:**
[2026-11-11 Google Takeout retirement pipeline](./2026-11-11_09-30_google-takeout-retirement-pipeline.md)
(gates G1 to G7, decisions D1 to D4) and the
[2026-11-13 multi-account fleet plan](./2026-11-13_multi-account-takeout-fleet-plan.md)
(modes, source matrix, G2.5 to G6). It supersedes nothing on its own.
**Owner request (2026-12-19):** re-review extracting the two Google accounts that are not
extracted yet, `lartyhd@gmail.com` and `racedriver8k@gmail.com`, and ingesting the data into
the self-hosted apps (Immich, Paperless-ngx, and the rest) with proper metadata.

---

## 1. Summary

1. **The Photos path works and now has numbers behind it.** The first real import
   (`lars@helpless.ai`, 2026-11-15) was audited today by content checksum: all 1,754 distinct
   media files are in Immich, every asset carries the sidecar's taken time to the second, and
   1,741 of 1,742 located photos carry the sidecar's coordinates (§3).
2. **Four things the first import left open** (§3.2): every RAW and JPEG pair sits unstacked
   (870 pairs), the import also swallowed 238 images from the Drive product folder,
   description, favorite, archived and people were never exercised, and the pipeline has no
   gate that compares metadata values.
3. **Drive through Takeout is the weak path.** The Takeout Drive folder carries names, paths
   and modification times and nothing else: this export has no per-file metadata at all (§4.2).
   The Drive API carries creation time, description, owner, permissions, starred state and
   shared-with-me, and the tool for it (`services.google-sync`, rclone) has been built and
   dormant since 2026-08-18.
4. **Recommendation:** flip the 2026-11-11 decision "Drive via Takeout only" to "Drive via the
   live mirror", for both accounts. Takeout then carries Photos and the small products, the
   owner's download shrinks from 23 parts to about 9 for `racedriver8k`, and Drive keeps its
   metadata (§5).
5. **What has to happen first is one owner session:** the OAuth go-live of `google-sync`
   (§6, D3). Everything else in §5 waits on it or on the export request.

## 2. Where things stand (verified 2026-12-19)

| Fact                                                                                                                                                                                                                                                                                              | Evidence (command, 2026-12-19)                                                                                                         |
| ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | -------------------------------------------------------------------------------------------------------------------------------------- |
| `racedriver8k`: 0 of 23 parts on disk. The 2026-11-10 export (880 GB) expired 2026-11-18 03:13 and was never re-requested; the registry row still says the clicks are outstanding                                                                                                                 | `bash scripts/takeout-status.sh`; `scripts/takeout-accounts.tsv` row 1                                                                 |
| The `racedriver8k` staging root still holds the 2026-11-11 session credentials: `cookies.json` (2,273 B), `cookies.txt` (21,163 B, Google-only browser jar), `urls.txt`, `urls.body`, `download-all.html` (23 links, no script)                                                                   | `ls -la /mnt/pool/archive/google-takeout/racedriver8k-2026-11-10`                                                                      |
| `lars@helpless.ai`: G2 green 2026-11-14, 2,004 assets imported 2026-11-15, ledger 6,582 rows / 19.41 GB, G4 (Drive to OpenCloud) and G5 (documents to Paperless) never ran, the 17.9 GB extract is still on disk                                                                                  | `bash scripts/takeout-status.sh`; `ls` of the staging root                                                                             |
| `lartyhd@gmail.com` is in no Takeout or Drive-sync context. The tree knows it as the pim-sync `personal` account, an InboxClean address and the gcloud account                                                                                                                                    | `rg -n lartyhd` (hits: `scripts/pim-sync-consent.sh:60`, `docs/services/pim-sync.md:77`, `modules/nixos/services/inboxclean.nix:436`)  |
| `services.google-sync` and `services.drive-paperless` are dormant: `google-sync.enable = false`, the rclone OAuth token is still the sops placeholder, and no account e-mail is recorded for the remotes `gdrive` (about 1.9 TB My Drive), `gdrive-shared`, `gwork`                               | `platforms/nixos/system/configuration.nix:1165`; `modules/nixos/services/google-sync.nix:186-204`                                      |
| OpenCloud is a pilot (`opencloud-production 7.2.4`) and has never received a Drive tree                                                                                                                                                                                                           | `docs/services/opencloud.md:1-8`                                                                                                       |
| Paperless-ngx 3.3.1: 7,195 documents. Consuming works (625 `consume_file` successes in the last 24 h). 98 `bulk_update` tasks failed today between 01:08 and 06:09 with `dial tcp 127.0.0.1:8848: connect: connection refused` while the embeddings server was down; it listens again since 09:28 | `sudo -u postgres psql -d paperless` over `documents_document` and `documents_paperlesstask`; `journalctl -u llama-embeddings.service` |
| Immich 3.4.3: 18,384 assets, 0 stacks. The `takeout-import (nix-managed)` key has 16 permissions: no `asset.delete`, `stack.create` yes                                                                                                                                                           | `/api/server/version`; `psql -d immich` over `api_key`, `asset`, `stack`                                                               |
| Offsite Borg includes `/mnt/pool/services/{immich,paperless}` and `/mnt/pool/backups`, not `/mnt/pool/archive`; the StorageBox is 1 TB                                                                                                                                                            | `docs/services/offsite-borg.md:9,28`                                                                                                   |
| `immich-go` 0.32.0 (the pinned version) is the latest upstream release (2026-06-25)                                                                                                                                                                                                               | `gh api repos/simulot/immich-go/releases`; `pkgs/by-name/im/immich-go` in the locked nixpkgs                                           |
| Pool: 10 TB free of 15 TB                                                                                                                                                                                                                                                                         | `df -h /mnt/pool`                                                                                                                      |

Both earlier plans still carry an `EXECUTING` tombstone from sessions that ended in November.
Nobody is executing them.

## 3. What the first import proved about metadata (new evidence)

### 3.1 Method

Join every media file of the real extract
(`/mnt/pool/archive/google-takeout/lars-helpless-ai-2026-11-13/extracted/Takeout/Google Photos`)
to an Immich asset by SHA-1 of the file bytes (Immich stores it as the asset `checksum`), then
compare the sidecar's values with the asset fields the API returns (`fileCreatedAt`,
`exifInfo.dateTimeOriginal`, `exifInfo.latitude` and `longitude`, `exifInfo.description`,
`isFavorite`, `isArchived`). Read-only: one API key with `asset.read`, no writes. The probe is
`~/.cache/takeout-rereview/audit_checksum.py` with its output in `audit-checksum.txt` (cache,
not in the tree).

### 3.2 Results

| Field                                                                   | Sidecars that carry it     | Agree with Immich                  | Verdict                                       |
| ----------------------------------------------------------------------- | -------------------------- | ---------------------------------- | --------------------------------------------- |
| Taken time (`photoTakenTime`) against `fileCreatedAt`                   | 1,754 of 1,754             | 1,754, each to the second          | preserved                                     |
| Same time against `exifInfo.dateTimeOriginal`                           | 1,754                      | 1,754                              | Immich's own extraction did not move it       |
| Coordinates (`geoDataExif`, else `geoData`)                             | 1,742                      | 1,741 (1 asset has none in Immich) | preserved; the one miss is unidentified       |
| Completeness: distinct media of the extract found in Immich by checksum | 1,754 (15.31 GB)           | 1,754, 0 missing                   | complete                                      |
| Album                                                                   | 1 album ("All", 887 files) | present with 888 assets            | recorded 2026-11-15 through the live API      |
| Description, favorite, archived, people                                 | 0, 0, 0, 0                 | not comparable                     | still unproven: this account has none of them |

What the same audit exposed:

- **RAW and JPEG pairs are not stacked.** The library is 868 `*.COVER.jpg` and 870 RAW
  components (`*.RAW-*`, `*.ORIGINAL.*`) beside 11 plain files, 4 videos and 1 motion photo.
  All 1,738 components were imported as separate assets and the `stack` table has 0 rows. The
  wrapper passes no `--manage-raw-jpeg`, so every shot shows twice in the timeline.
- **The import ran over whole Takeout zips, Drive included.** 2,004 uploads against 1,754
  distinct Photos media: the record attributes 238 of them to images in the Drive product
  folder. For a 543 GB Drive that is an uncontrolled import into the photo library.
- **22 "quality upgrade" conflicts kept both versions**, because the key has no `asset.delete`
  (recorded 2026-11-15, unchanged).
- **No gate compares values.** G3 counts uploads; the comparison above had never been made.

### 3.3 What this means for the next two accounts

The method is sound and can be a gate: a checksum join is cheap (15.3 GB hashed in 3 minutes
on the pool) and answers completeness and fidelity in one pass. Proposed as gate G3.5 in §5.3.

## 4. What Takeout actually carries (measured on the real export)

### 4.1 Google Photos

- One `*.supplemental-metadata*.json` per media file: 2,641 sidecars for 2,641 media, none
  unpaired. The key sets are `title`, `description`, `photoTakenTime`, `creationTime`,
  `geoData`, `geoDataExif`, `url`, `googlePhotosOrigin`, `imageViews`, `appSource`.
- The format also has `favorited`, `archived`, `trashed`, `people` and album data, and
  `immich-go` maps all of them (date, GPS, description, the three flags, `People/<name>` tags,
  albums): verified in `adapters/googlePhotos/json.go` of simulot/immich-go (main, 2026-12-19).
  This account carries none of the flags, which is why §3.2 could not test them.
- Folders: `Photos from <year>` and one folder per album. Pixel multi-component shots arrive as
  separate files (`-01.COVER.jpg`, `-02.ORIGINAL.dng`), which `immich-go` stacks only on request
  (`--manage-raw-jpeg`, `--manage-heic-jpeg`, `--manage-burst`).
- Reported for the export, by a search of Google's help pages and community threads on
  2026-12-19 (summarized fetch, not a raw read of the pages): archived items are included;
  edited photos come as the original and a `-edited` copy; items shared by a partner are
  included only if saved to the library.
- **Not in the export:** the trash; the Locked Folder (Google's transfer documentation lists
  Locked Folder content as not transferred, "move the items out before you transfer them",
  support.google.com/photos/answer/9666875; community reports say the same of the download
  archive); album order; album descriptions; comments and likes; edit history. **Action for
  both accounts: move Locked Folder items out and restore anything wanted from the trash
  before the export is requested.**

### 4.2 Google Drive

- 1,300 files, 1.53 GB: 737 pdf, 191 jpg, 84 docx, 50 xlsx, 45 png, 19 zip, and 123 files
  without an extension, all JSON text (121 exports of AI Studio prompts, 2 NotebookLM graphs).
- **Modification times survive.** 1,296 of 1,300 files carry a date before the export day
  (2 from 2021, 54 from 2022, 94 from 2023, 910 from 2024, 96 from 2025, 144 from 2026). The
  pipeline plan's recorded risk "Drive file mtimes are LOST (zip export-time)" is wrong for
  this export. Not verified: the time zone of a zip entry (zip times have no zone).
- **No per-file metadata.** Three `.json` files exist and none describes a file. There is no
  creation time, description, owner, permission, starred state, comment or revision. Native
  documents arrive as `docx`, `xlsx`, `pptx`.
- Shared-with-me is absent by construction (recorded 2026-11-11).

### 4.3 The Drive API, for comparison

`rclone` (1.76.0, the version in the store) lists for every Drive file: `btime` (creation time,
1 ms), `mtime`, `content-type`, `description`, `folder-color-rgb`, `owner` (with
`--drive-metadata-owner read`), `permissions` (a JSON dump, with
`--drive-metadata-permissions read`), `starred`, `viewed-by-me`, `copy-requires-writer-permission`,
`writers-can-share`, and labels. `rclone lsjson -M` returns them per file. Verified in the
rclone drive documentation (fetched 2026-12-19) and `rclone lsjson --help` of the stored binary.
Not covered by rclone: comments and revision history.

## 5. Recommendation

**Principle:** Takeout for what only Takeout can give (the Photos library with its sidecars);
the Drive API for Drive, files and metadata together; the Takeout Drive folder is not requested.

### 5.1 Per account

| Account                  | Mode today                                                             | Proposed                                                | Drive                                                                                             | Photos                                                |
| ------------------------ | ---------------------------------------------------------------------- | ------------------------------------------------------- | ------------------------------------------------------------------------------------------------- | ----------------------------------------------------- |
| `racedriver8k@gmail.com` | `retire` in the registry; owner directive 2026-11-13: no deletion soon | extract and ingest now; deletion stays a later decision | rclone mirror (543 GB in the expired export) plus a metadata snapshot                             | Takeout (336 GB in the expired export), about 7 parts |
| `lartyhd@gmail.com`      | not registered                                                         | `keep`                                                  | rclone mirror; probably the `gdrive` remote (about 1.9 TB, an inference) plus a metadata snapshot | Takeout, size unknown                                 |

### 5.2 Drive: bring `services.google-sync` live and add a metadata snapshot

The module already does the mirror (mtimes to the millisecond, shared-with-me as its own
remote, native documents as PDF through `--drive-export-formats pdf`, 30-day grace on remote
deletions). Three additions:

1. **One remote per account.** `gdrive`, `gdrive-shared`, `gwork` carry no account e-mail;
   `racedriver8k` needs its own remote. Name them by account.
2. **A metadata snapshot per remote:** `rclone lsjson -R -M --drive-metadata-permissions read --drive-metadata-owner read <remote>:` written to the pool beside the mirror. It is the retirement-grade metadata record (§4.3), and it is the inventory that tells, before anything is uploaded, how many documents Drive holds.
3. **Own OAuth client, published "In production".** Already in the go-live checklist; now also because rclone's shared `client_id` "is being retired and will stop working during 2026" (rclone drive documentation).

Still not preserved by any path here: comments and revision history of native documents.
If that matters for a retiring account, it needs a small Drive API tool (`comments.list`,
`revisions.list` per file); not proposed now.

### 5.3 Photos: amend the import, add a metadata gate

- **Scope the import to the Google Photos product.** Extract `Takeout/Google Photos/*` with
  `scripts/takeout-extract.sh` (member-scoped, as the fleet plan's G4 already does for Drive)
  and feed the extracted folder, so Drive images do not ride along. Drive images stay a
  decision of `drive-paperless` (`ingestImages`), where they belong.
- **Stack the components:** `--manage-raw-jpeg=StackCoverJPG` (JPEG as the cover, RAW one click
  away), and the same for HEIC and bursts. The key already has `stack.create`.
- **Upgrade conflicts:** keep "no delete by the importer", but stack the 22 known pairs and
  any new ones in one supervised pass after the import, instead of leaving them side by side.
- **Sample audit before the bulk import:** after the dry run, upload a slice that contains
  descriptions, favorites and archived items and run the checksum audit on it. Those four
  fields have never been exercised (§3.2).
- **Gate G3.5 (new): the checksum audit of §3 as a script**, run after every import: every
  distinct media file found in Immich, every asset's taken time equal to its sidecar,
  coordinates compared, counts written into the verification report. A bash and `jq` shape
  fits the repo (no Python): `sha1sum` over the extract, paged `/api/search/metadata`, one
  `join`.
- **Backlog for the already imported account:** 870 unstacked pairs and 22 conflict pairs in
  Immich today.

### 5.4 Documents: what Paperless gets, and what should change

Today `services.drive-paperless` sends, per document: the file, `title` (file name without
extension, cut at 128 characters), `created` (the file's modification time as a UTC date),
`correspondent` ("Google Drive (private)" for every file of the private mirror), and the tags
`google-drive` plus one per remote. Paperless then OCRs, stores under
`{{created_year}}/{{correspondent}}/{{title}}`, and rejects byte-identical uploads
(`modules/nixos/services/drive-paperless.nix:213-222`, `docs/services/paperless.md:124,132`).
That works from the mirror, whose files carry real modification times. It would also work from
a Takeout extract (§4.2), with less to give it.

For "proper metadata" in Paperless:

| Field         | Today                                   | Proposed                                                                                                                                          |
| ------------- | --------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------- |
| `created`     | modification date                       | a date found in the file name, else the Drive creation time (`btime` from the snapshot), else the modification date                               |
| Tags          | `google-drive`, one per remote          | `google-drive`, the account, the first folder level (structure survives the flat archive)                                                         |
| Correspondent | "Google Drive (private)" for everything | none by default; the account only if two accounts must be told apart in one correspondent list                                                    |
| Original path | lost                                    | a custom field `original_path` (or a tag), so a document can be found by where it lived                                                           |
| Native docs   | PDF (rclone export)                     | unchanged; the Takeout `docx` route is not used                                                                                                   |
| Not documents | skipped silently                        | extension-less JSON blobs, zip, images and video stay out (today `.json` is dropped without a journal line; acceptable, but say so in the report) |

Preconditions before a bulk import: the document count from the metadata snapshot (unknown for
both accounts today), the embeddings server healthy (`bulk_update` is a hard consumer of it,
§2), and the batch rate: 200 per hour is 2,400 documents a day.

### 5.5 The owner's download step

- With Drive out of the Takeout, `racedriver8k` is about 9 parts instead of 23 (7 for Photos,
  2 for the rest, at 50 GB each).
- `download-all.html` has no script; the owner clicks every part. A "Download all" button that
  clicks the links in sequence turns 23 clicks into one click and one browser permission. A
  small change in `scripts/takeout-intake.sh`; the re-auth prompt stays the owner's.
- Delivery method "Add to Drive" exists and Google documents no size ceiling for it, but
  the archive "will count toward your storage" (support.google.com/photos/answer/3024190,
  summarized fetch 2026-12-19). Where the quota has room it would put the zips where the
  rclone mirror already pulls: no browser download at all. Links expire in about 7 days and
  each archive can be downloaded 5 times (same page).
- One probe worth one command once the OAuth token exists: whether the Drive API still shows
  the "Google Photos" folder to third-party clients after 2025-03-31. If it does, it would
  relieve the download step only (no albums, no sidecars), never replace Takeout.

### 5.6 The other products

| Takeout product                                                   | Destination                    | State                                                                                                      |
| ----------------------------------------------------------------- | ------------------------------ | ---------------------------------------------------------------------------------------------------------- |
| Gmail                                                             | mailbox archive on the pool    | `lartyhd@gmail.com` is already synced by InboxClean; `racedriver8k` mail exists only in the mbox           |
| Contacts, Calendar                                                | cold archive                   | pim-sync covers `personal` and `work` only; a third account needs an owner mapping                         |
| Google Fit                                                        | Home Assistant health series   | one `[blocked:user]` row in `docs/todo/services.md`: Takeout `Daily activity metrics.csv` to openScale CSV |
| Keep                                                              | Paperless (HTML notes) or cold | owner decision                                                                                             |
| Chrome, My Activity, YouTube, Maps, Tasks, Play, Location History | cold archive in the zips       | no app; verified complete by G2                                                                            |
| everything else                                                   | cold archive in the zips       | as in both plans                                                                                           |

### 5.7 Backup posture

The zips and the extracts under `/mnt/pool/archive` are on the pool only: offsite Borg does not
include that path and its 1 TB StorageBox could not hold 880 GB of zips beside the rest. While
both accounts stay alive, Google is the offsite copy. Before any account is deleted, the
archive needs either a larger box or a signed single-site acceptance (fleet plan §4b, unchanged).

## 6. Decisions for the owner

| #  | Decision                                                                                                                                                       | Recommendation                                                       |
| -- | -------------------------------------------------------------------------------------------------------------------------------------------------------------- | -------------------------------------------------------------------- |
| D1 | Modes: is `racedriver8k` still `retire` (one export, zips kept forever, deletion later), and `lartyhd` `keep`?                                                 | extract and ingest both now; `lartyhd` = `keep`; deletion stays open |
| D2 | Drive via the live mirror instead of Takeout, for both accounts (changes D1 of 2026-11-11)                                                                     | yes                                                                  |
| D3 | The OAuth go-live of `google-sync`: GCP client, `rclone authorize` per account, sops fill, deploy. Reuse the `pim-sync-prod-larsartmann` project or a new one? | now; it gates D2, §5.4 and the inventory                             |
| D4 | Photos import policy: scope to the Photos product; stack RAW under JPEG; stack the conflict pairs; Drive images stay out of the photo import                   | yes to all four                                                      |
| D5 | Paperless: all document types from the mirror (D4 of 2026-11-11 stands), plus the metadata table in §5.4                                                       | yes; the count from the metadata snapshot gates the run              |
| D6 | OpenCloud: ingest the mirror now, or leave it a pilot until it is production?                                                                                  | later; the mirror tree with its snapshot is the file archive for now |
| D7 | Shred the stale `racedriver8k` session files (two cookie jars, `urls.txt`, `urls.body`, `download-all.html`)                                                   | yes; the sessions died with the export on 2026-11-18                 |
| D8 | Export shape: all products minus Google Drive, `.zip`, 50 GB parts, one-time for `racedriver8k`, the 2-monthly schedule for `lartyhd`                          | yes; minus Gmail too for `lartyhd` (InboxClean has it)               |

## 7. Sequence once the decisions are in

1. Agent: D7; a registry row for `lartyhd@gmail.com`; retire the hardcoded
   `~/.cache/takeout-probe/rename-loop.sh`; clear the two `EXECUTING` tombstones.
2. Owner: D3, the five go-live steps in `docs/services/google-sync.md`. Then the mirror seeds
   (about 1.9 TB and 543 GB) and the metadata snapshots run unattended.
3. Owner: request both exports (D8); save the exports page; click the parts.
4. Agent, per account: G2 (`takeout-verify.sh`), G2.5, G3 with the sample audit, the full
   import, G3.5; then G5 over the mirror; G6.
5. OpenCloud when D6 says so.

## 8. Verification status

| Claim                                                                                                                                                                                   | Status                                                                                                    | Source                                                                                                            |
| --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | --------------------------------------------------------------------------------------------------------- | ----------------------------------------------------------------------------------------------------------------- |
| 1,754 of 1,754 distinct media in Immich; dates, GPS as in §3.2                                                                                                                          | verified live 2026-12-19                                                                                  | `~/.cache/takeout-rereview/audit-checksum.txt`                                                                    |
| Gate G3.5 exists and passes on the helpless.ai import: 1,755 of 1,755 files of the Photos product joined by content, no time, place, description or favorite difference                 | verified live 2026-12-19 23:12 by `scripts/takeout-audit-immich.sh` (23 selftest legs)                    | `logs/audit-immich-20261219T231234.txt` and the G3.5 addendum of that staging's `verification-report.md`          |
| The one file without a media extension is a motion photo video (137,875 bytes, `ftypisom`) with no sidecar of its own; an earlier ad hoc audit had paired it with its sibling's sidecar | verified live 2026-12-19 by naming the asset and reading the extract                                      | `~/.cache/takeout-rereview/audit-checksum-dbg.txt`                                                                |
| On Immich 3.4.3 the main search listing already contains archived assets, and the archive listing returns them again                                                                    | verified live 2026-12-19 by a listing probe (1,400 of 1,400 ids)                                          | `~/.cache/takeout-rereview/probe-listings.counts`                                                                 |
| Stacking flag values of `immich-go` (`--manage-raw-jpeg`, `--manage-heic-jpeg`, `--manage-burst`) and their `Keep*` meaning                                                             | read 2026-12-19 in the documentation; never run on a real import                                          | `docs/commands/upload.md`, `docs/best-practices.md` of immich-go                                                  |
| Sidecar key sets; 2,641 sidecars for 2,641 media                                                                                                                                        | verified live 2026-12-19                                                                                  | `~/.cache/takeout-rereview/structure.txt`                                                                         |
| Drive extract: 1,296 of 1,300 mtimes before the export day; no per-file metadata                                                                                                        | verified live 2026-12-19                                                                                  | `find -printf '%TY'` over the extract; `structure2.txt`                                                           |
| `immich-go` flag list and JSON mapping                                                                                                                                                  | verified 2026-12-19 in docs and source at main                                                            | `docs/commands/upload.md`, `docs/technical.md`, `adapters/googlePhotos/json.go`                                   |
| `immich-go` 0.32.0 is the latest release                                                                                                                                                | verified 2026-12-19                                                                                       | `gh api repos/simulot/immich-go/releases`                                                                         |
| rclone drive metadata keys; `lsjson -M`                                                                                                                                                 | verified 2026-12-19                                                                                       | rclone drive documentation (fetched); `rclone lsjson --help` of the 1.76.0 binary                                 |
| `immich-go` on whole zips imported 238 Drive images                                                                                                                                     | recorded 2026-11-15 and consistent with the audit                                                         | `docs/status/2026-11-15_15-17_coverjpg-forensics-drive-photos-already-in-immich-staging-freshened-ci-verdicts.md` |
| Locked Folder and trash are not in a Takeout; archived items are; "Add to Drive" has no documented size limit                                                                           | reported 2026-12-19 by a search fetch of support.google.com (answers 9666875 and 3024190), not a raw read | re-read the two pages before an export is requested                                                               |
| Drive API "Google Photos" folder after 2025-03-31                                                                                                                                       | unverified                                                                                                | one `rclone lsd` after D3                                                                                         |
| `gdrive` (about 1.9 TB) is `lartyhd`'s Drive                                                                                                                                            | inference                                                                                                 | owner confirmation                                                                                                |

## 9. Rows these decisions would change

Nothing in the queue was edited by the review itself; the execution of section 10 ticked the row
"Takeout ingest-photos fixture legs into CI" and added one blocked row for the decisions. Once the
owner decides, these follow:
`TODO_LIST.md` rows 519 (the 23 clicks "today"), 521 (name the remaining accounts: now named),
3892, 3895; `docs/todo/services.md` rows 148, 149, 152, 153, 160; the `racedriver8k` row of
`scripts/takeout-accounts.tsv` (status and note); the "Decisions" section of the 2026-11-11
pipeline (D1) and the source matrix of the fleet plan (Drive via the mirror for the retire
account as well).

## 10. What was executed after the review (2026-12-19, agent, before the decisions)

The owner's order to execute covered the agent-side tooling. Nothing that waits on a
decision of section 6 was done.

| Step                                                                                                                                                                                                               | State                                                                                                                      | Evidence                                                                                    |
| ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ | -------------------------------------------------------------------------------------------------------------------------- | ------------------------------------------------------------------------------------------- |
| Gate G3.5 as a script: content join of the Photos product against Immich, sidecar compare, 23 selftest legs in the flake check                                                                                     | done                                                                                                                       | `scripts/takeout-audit-immich.sh`; `nix build .#checks.x86_64-linux.takeout-selftests` rc 0 |
| G3.5 run on the helpless.ai import                                                                                                                                                                                 | PASS (1,755 of 1,755 files joined, no difference)                                                                          | the G3.5 addendum of that staging's `verification-report.md`                                |
| Ingest wrapper: the Photos product tree is the default feed (whole zips opt-in), three explicit stacking values, `Keep*` refused, the content audit runs after a clean upload; 53 selftest legs in the flake check | done in the tree; not yet run on a real import (the first run on a fresh export is the test of the test)                   | `scripts/takeout-ingest-photos.sh`                                                          |
| Owner download page: `render-page` in `scripts/takeout-download.sh` (one link per part in page order, mode 0600); 14 selftest legs in the flake check                                                              | done in the tree; the button's behaviour against Google's download endpoint is unproven, the single links are the fallback | `scripts/takeout-download.sh`                                                               |
| D7 (shred the racedriver8k session files), the `lartyhd` registry row, retiring the hardcoded rename loop, the two `EXECUTING` tombstones                                                                          | NOT done: each waits on a decision of section 6                                                                            | section 7, step 1                                                                           |
