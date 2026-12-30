# Grimmory follow-up: OIDC avatar root cause, virtual-thread JVM deadlock fixed, Audiblesync library imported, 72/72 audiobook metadata and covers backfilled — full status a to g + self-review

**Report time:** 2026-12-30 15:55 CET · **HEAD at write:** `e39ef2a00` · **Host:** evo-x2 · **Live generation:** `jwbj6nxq7lw92sy7hzqf9c572ascwwmh-nixos-system-evo-x2-27.05.20261228.c4761e9`

## Scope

**Verified at report time (commands/artifacts):**

- `systemctl is-active grimmory.service grimmory-provision.service grimmory-provision.timer` → `active` / `active` / `active`.
- `curl -sS --max-time 5 http://127.0.0.1:8130/api/v1/healthcheck` → `UP`.
- MariaDB queries against `grimmory`: 2 libraries (`Kanyu Library` id 1, `Audible Library` id 2), 72 non-deleted books, 72 audiobooks, 72 books with `audiobook_cover_updated_on`, 72 books with author mappings; `book_metadata` enrichment counts: 72/72 titles, 86 authors, 95 author mappings, 72 narrators, 75 categories, 72 publish dates, 72 ASINs, 72 Audible ratings, 4 series entries.
- HTTP check over all 72 books: `/api/v1/media/book/{id}/audiobook-cover` and `/api/v1/media/book/{id}/audiobook-thumbnail` → 72/72 HTTP 200 JPEG (first bytes `FF D8`).
- `PUT /api/v1/books/1/metadata` sample check plus `GET /api/v1/books/1` confirmed enriched metadata shape (`title: Propaganda`, authors, narrator `Grover Gardner`, categories, `audibleRating: 4.1`, `audibleReviewCount: 37`, `audibleId: B0741DTNNT`, `audiobookCoverUpdatedOn` populated).
- Source archive safety check: sample m4b files remain `audible-sync:audible-sync` with original mtimes (`2026-11-11`, `2026-11-15`); no `grimmory` warnings/errors in the 15:45–15:50 journal window.
- `nix build --offline --no-link --print-out-paths '.#checks.x86_64-linux.grimmory'` → all 28 eval cases OK, including the new audio-library/provisioner assertions.
- `nix build --offline --no-link '.#nixosConfigurations.evo-x2.config.systemd.units."grimmory-provision.service".unit'` → provisioner unit builds (shellcheck via `writeShellApplication` passed).
- Rendered `grimmory.service` unit from the current tree contains both `Environment="SPRING_THREADS_VIRTUAL_ENABLED=false"` and `Environment="SERVER_TOMCAT_THREADS_MAX=200"`; the live process currently gets them through `/run/systemd/system/grimmory.service.d/override.conf`.
- Live thread dump evidence from earlier in this session: SIGQUIT at 14:42:49 showed all Tomcat virtual threads blocked on Spring Boot's nested-JAR `UrlNestedJarFile` monitor while `/api/v1/version`/classloading was in flight; healthcheck had returned HTTP 000.

**Not verified / not done (and why):**

- **Persistent NixOS switch of today’s module changes was not performed.** The live generation is still `jwbj6nxq…`; the module edits are committed at `e39ef2a00`, and the runtime drop-in is carrying the virtual-thread fix. The previous deploy process that had been stuck in `post-crash-calm-gate` exited by report time, but I did not start another deploy before writing this report (waiting for instructions).
- **Browser/UI rendering was not re-tested after metadata backfill.** All API and media checks passed, but no screenshot/Playwright/browser pass was run; cache behavior in the browser is therefore assumed.
- **Metadata persistence across a library rescan and across reboot was not tested.** The library is `watch=true` and `metadataSource=EMBEDDED`; whether a later rescan re-extracts filename metadata over the backfilled DB values remains an open risk.
- **The updated `grimmory-provision` script was not executed live after modification.** Its API payloads were exercised manually against the live service, and its unit builds; the new script itself will only run after a deploy.
- **Kanyu’s Pocket ID user/passkey and OPDS/native-client auth were not tested or created.**
- **Metadata fields absent from `library.json`** (description, language, publisher, seriesTotal) were not fetched from any external provider.
- **The metadata backfill script exists only at `/home/lars/.cache/grimmory-audible-metadata/sync.py`**, not in the repository, not under a timer, and not tested by the flake.
- **`scripts/docs-index-check.sh` does not exist in this working tree**, so the status-index check the skill asks for could not be run; `docs/status/README.md` also currently has no “Latest snapshot” marker and its newest entry is 2026-12-28, while the 2026-12-29/30 reports already present in `docs/status/` are unindexed (pre-existing drift, not created by this session).

---

## a) FULLY DONE

1. **Owned the three owner follow-up questions and produced evidence for each.**
   - Profile picture: proved Pocket ID claim `picture` is received and stored in `grimmory.users.avatar_url` for `lars` (`https://auth.home.lan/api/users/88bec46e-57cd-41c3-b768-e1a9e00425fb/profile-picture.png`, HTTP 200, `image/png`, 105176 bytes), while Grimmory 3.7.0's `BookLoreUser` DTO has no avatar field and the frontend only renders letter monograms (`user.username.charAt(0)`). Root-caused as an upstream UI/DTO gap, not OIDC/scope/token failure.
   - Found **no GitHub Issue or PR**; located the existing feature-request Discussion `grimmory-tools#2508` (`https://github.com/orgs/grimmory-tools/discussions/2508`, 2026-09-02, “OIDC avatar support”); owner commented on it; recorded the link and finding in `docs/services/grimmory.md` and the prior status report.
   - Non-stop animation: proved with a live JVM thread dump that the backend was frozen, not looping CSS; fixed and verified live.
2. **Fixed the live JVM deadlock (virtual threads + nested-JAR classloading).**
   - Root cause: `SPRING_THREADS_VIRTUAL_ENABLED` was on by default from `application.yaml`, with Tomcat thread max 10 assuming virtual threads; concurrent post-OIDC requests deadlocked behind Spring Boot’s nested-JAR `UrlNestedJarFile` monitor and every API request hung.
   - Applied live: `/run/systemd/system/grimmory.service.d/override.conf` with `SPRING_THREADS_VIRTUAL_ENABLED=false` and `SERVER_TOMCAT_THREADS_MAX=200`; restarted `grimmory.service` at 14:47:14.
   - Verified after restart: `/api/v1/healthcheck` UP; `/api/v1/version` 200; local admin login 200; `/api/v1/libraries` 200; 30 parallel `/api/v1/version` requests answered; healthcheck stayed UP.
   - Persisted in module: `modules/nixos/services/grimmory.nix` environment entries added; `tests/test-grimmory.nix` asserts both values; `nix build .#checks.x86_64-linux.grimmory` green 28/28; rendered unit contains both env vars.
3. **Imported the Audiblesync archive into Grimmory without copying 33 GB of data.**
   - Added `Audible Library` (id 2) at `/mnt/pool/services/audible/books`, `AUDIOBOOK` only, `BOOK_PER_FILE`, `watch=true`, `metadataSource=EMBEDDED`; 72 `.m4b` files indexed (72/72).
   - Mapped `lars` to both `Kanyu Library` (id 1) and `Audible Library` (id 2); fixed the fact that `LibraryService.createLibrary` attaches users to the inverse JPA side and left `user_library_mapping` empty.
   - Updated `OIDC_AUTO_PROVISION_DETAILS.defaultLibraryIds` to `[1,2]`.
   - Extended `grimmory-provision` to create/ensure the audio library idempotently, map the admin to both libraries, and include both in OIDC defaults; extended eval tests.
   - Verified audiobook streaming: `/api/v1/audiobooks/1/stream` and `/api/v1/audiobooks/1/track/0/stream` return HTTP 206 `audio/mp4` with Range requests.
4. **Backfilled metadata and cover art for all 72 audiobooks from Audiblesync data.**
   - Read `/mnt/pool/services/audible/library/library.json` (86 entries) and joined by filename ASIN; unmatched split files handled via title match.
   - Updated all 72 books via `PUT /api/v1/books/{id}/metadata?replaceMode=REPLACE_WHEN_PROVIDED&mergeCategories=false`: titles, subtitles (where present), authors (86 authors / 95 mappings), narrators (72/72), categories (75 categories), publish dates (72/72), Audible rating/review counts (72/72), ASIN/audibleId (72/72), and series (4 books).
   - Uploaded 72 covers via `POST /api/v1/books/{id}/metadata/audiobook-cover/upload` using the readable full-size JPGs at `/mnt/pool/services/audible/downloads/<ASIN>_*.jpg` (not the custom-header `.cover` cache); 72/72 covers and audiobook thumbnails verified HTTP 200 JPEG.
   - Special cases handled: duplicate `Propaganda` files (`B0741DTNNT`) both enriched; three split `The Laws of Human Nature` files (`B07JK6KSFG`, `B07JK5WRBF`, `B07JJV64HN`) mapped to shared entry `1782835571` with `Teil 1/2/3` subtitles and the shared cover.
   - Verified source files untouched: still `audible-sync:audible-sync`, original mtimes; no Grimmory errors in the update window.
   - Updated `docs/services/grimmory.md` with the import, metadata, cover, and avatar facts; appended the follow-up record to `docs/status/2026-12-29_23-32_grimmory-pocket-id-oidc-status.md`.
5. **Earlier in this session: Pocket ID OIDC and the Grimmory deployment itself were completed and verified live.**
   - Fixed deploy blockers: `platforms/common/programs/taskwarrior.nix` (3.6.0 vendor Cargo.lock downgrade pairs) and `modules/nixos/services/media-atlas.nix` (`doCheck = false` for stale `docs/catalog/domain.d2`).
   - Deployed generation `jwbj6nxq…`; Grimmory `v3.7.0`; setup closed (`/api/v1/setup/status` `data:true`), health UP, Pocket ID client `grimmory` public PKCE, `grimmory-provision` created local admin and converged OIDC force-only settings, JVM truststore includes `dnsblockd-ca`; real browser login as `lars` succeeded at 14:36:08.
6. **Added durable tests for the new module surface.**
   - `tests/test-grimmory.nix` asserts env values (`SPRING_THREADS_VIRTUAL_ENABLED=false`, `SERVER_TOMCAT_THREADS_MAX=200`) and provisionscript strings for `/mnt/pool/services/audible/books`, `AUDIOBOOK`, and `assignedLibraries`; all 28 cases pass.
7. **Captured live verification artifacts without printing secrets.**
   - Admin password was used only inside pipelines/scripts; never printed; `sops`/credential values never echoed.

---

## b) PARTIALLY DONE

1. **Persistent deployment of the latest module changes is partial.** The live service has the deadlock fix via the `/run/systemd/system/grimmory.service.d/override.conf` drop-in; the committed module change is in `modules/nixos/services/grimmory.nix`/`tests/test-grimmory.nix` at HEAD `e39ef2a00`, but the active NixOS generation is still `jwbj6nxq…`. A future deploy must switch the generation; the drop-in should be removed after that switch and persistence re-verified.
2. **Provisioner code is ready but not live-tested as a script.** The new `grimmory-provision` unit built and its assertions pass; equivalent API calls were executed manually against the live service, but `grimmory-provision.service` on the live generation still runs the old script. The old script would set `OIDC_AUTO_PROVISION_DETAILS.defaultLibraryIds` back to `[1]` on its next run (boot timer / deploy), dropping `Audible Library` from Kanyu’s future auto-provision defaults until a deploy.
3. **Metadata enrichment is a one-time live backfill, not an automated or versioned workflow.** `/home/lars/.cache/grimmory-audible-metadata/sync.py` is untracked, untested, and not scheduled; new Audiblesync books (weekly archive additions) will initially appear with filename titles and no covers until the script is rerun or replaced by a NixOS unit/timer.
4. **Metadata completeness is partial.** Grimmory has title, subtitle, authors, narrator, categories, publish date, Audible rating/review count, ASIN/audibleId, series name/number where present, and audiobook covers. It does **not** have descriptions, publisher, language, page count, series total, or generic `rating` (the API updater ignores generic `rating`; `audible_rating` is populated instead). Audiblesync’s `library.json` has no description/publisher/language fields.
5. **The admin/library mapping issue is fixed live but not root-caused upstream in code.** `LibraryService.createLibrary` adds the user to the inverse `LibraryEntity.users` side (`mappedBy = "libraries"`), so `user_library_mapping` remained empty after initial library creation. The live mapping is now set via `PUT /api/v1/users/1`, and the new provisioner script does the same; there is no patch/upstream report or regression test for the original JPA mapping bug.
6. **The avatar gap is documented and linked, not fixed.** No upstream issue exists; only Discussion #2508 exists, with the owner’s comment. A UI/DTO change or upstream PR is not started.
7. **Ebook side of “(Audio)Books” is empty.** `Kanyu Library` has 0 books; no ebook import or metadata path exists yet. The metadata work only covers the Audible Library.
8. **Browser-level verification is partial.** API and media endpoint checks passed, but no browser zero-cache/refresh test was performed after metadata/covers; the UI could still show stale cached responses until refresh/cache-bust.
9. **Status/docs index is partial.** `docs/services/grimmory.md` and the prior status report were updated; this new report is being indexed manually. The repository’s newer 2026-12-29/30 reports are not in `docs/status/README.md`, and the skill’s `scripts/docs-index-check.sh` is absent.
10. **Test coverage for metadata sync is absent.** There is no test that exercises ASIN parsing, `Propaganda` duplicate handling, the Laws-of-Human-Nature title fallback, cover selection, or API idempotence.

---

## c) NOT STARTED

1. Run `nix run .#deploy` (or owner-approved equivalent) to make today’s module changes live in a new generation.
2. Remove `/run/systemd/system/grimmory.service.d/override.conf` after the deploy and verify `systemctl show`, `/proc/<pid>/environ`, and the rendered unit still have the virtual-thread env.
3. Verify `grimmory-provision.service` executes the new script end-to-end on boot/deploy and converges both libraries and `defaultLibraryIds=[1,2]` idempotently.
4. Add a tracked, versioned, idempotent Audiblesync→Grimmory metadata/cover sync tool and decide whether it runs after `audible-sync` weekly job, on a timer, or manually.
5. Add tests for metadata sync mapping and cover upload; include a VM/integration test or a local mock-run test.
6. Add metadata fields not present in Audiblesync data (description, publisher, language) — either fetch from Grimmory’s Audible/Google providers over WAN or accept the gap.
7. Verify metadata survives a library refresh/rescan and service restart/reboot; if not, add merge logic/pin behavior.
8. Deduplicate `Propaganda` (two `.m4b` files currently create two books with the same ASIN) or document that duplicate as intentional.
9. Decide whether split `The Laws of Human Nature` files should keep their own ASINs or be merged into one multi-file book; current metadata uses shared entry `1782835571` with `Teil 1/2/3` subtitles.
10. Clean up generic `rating` semantics: decide whether to populate `rating` from Audible rating or keep only `audibleRating`.
11. Browser smoke test (desktop + iPad) of library grid, book details, covers, narrator/author/category filters, and audio playback after metadata refresh.
12. Create Kanyu’s Pocket ID user/passkey and verify first Grimmory auto-provisioned login/permissions/libraries.
13. Configure and test OPDS/native reader credentials under `OIDC_FORCE_ONLY_MODE=true`.
14. Seed and verify ebooks in `Kanyu Library` (0 currently), including metadata/covers/OPDS access if desired.
15. Update the old status report’s open items and `TODO_LIST.md`/`ROADMAP.md` with the next steps from this report (docs-health HARVEST).
16. Fix `docs/status/README.md` indexing drift for 2026-12-29/30 reports and establish a working index checker (or restore `scripts/docs-index-check.sh`).
17. Decide whether to file an upstream Grimmory bug about the `LibraryService.createLibrary` inverse-side user mapping (the library creation leaves admin mapping empty until user update).
18. Decide whether to report/implement generic avatar support upstream beyond Discussion #2508.
19. Reconcile earlier deploy-blocker workarounds (`taskwarrior` Cargo.lock pin and `media-atlas` `doCheck=false`) with upstream or add tracking notes.
20. Investigate why the previous deploy remained stuck in `post-crash-calm-gate` for ~50 minutes and whether the 60-minute max wait should be tuned; not part of the Grimmory feature but it delayed persistent deployment.
21. Remove stale temporary files from this session (`/tmp/b1cover.jpg`, `/tmp/grimmory-threaddump.txt`, `/tmp/health.json`, `/tmp/ver.json`, etc.) and decide where the sync script belongs long-term.
22. Add a `ReadOnlyPaths` or equivalent defense-in-depth assertion for `/mnt/pool/services/audible` in the Grimmory unit if desired (currently read-only is enforced by filesystem ownership/modes, and untouched mtimes were verified).
23. Decide whether covers should be copied into Grimmory state/database or remain API-stored; document cover lifecycle on metadata refresh/regeneration.
24. Ensure future `grimmory-provision` logic does not automatically duplicate/overwrite user-curated metadata; add a lock/opt-out policy for metadata sync.

---

## d) TOTALLY FUCKED UP!

1. **I forgot the metadata and cover import when I first imported Audiblesync.** I treated “library scanned 72/72” as done while every title was a filename (`B0C1HN64W5_Same_as_Ever_…`), authors/categories/narrators were empty, and no covers existed. The owner had to ask “How about the fucking metadata for the (Audio)Books?” before I fixed it. That is the biggest miss of this session.
2. **The one-off metadata fix is not in the repository.** The working sync script lives under `/home/lars/.cache/grimmory-audible-metadata/sync.py`, with hardcoded paths, sudo mysql, and an admin-password read; it is not tracked, reviewed, tested, scheduled, or discoverable. A cache cleanup or new session loses it. That is a ghost operational procedure.
3. **Persistent configuration is still not live while the live fix rides a runtime drop-in.** `/run/systemd/system/grimmory.service.d/override.conf` is non-declarative and disappears on reboot; the live NixOS generation is still old. If the machine reboots before a successful deploy, the virtual-thread deadlock returns and the old provisioner timer can overwrite `defaultLibraryIds` to `[1]`. This is dangerous operational debt.
4. **The old live provisioner can undo part of the OIDC fix on its next run.** The deployed generation’s `grimmory-provision` script still builds `defaultLibraryIds:[$library]` (only library 1); my live settings update to `[1,2]` is only in the DB. Until the new generation lands, next boot/deploy runs the old script and removes `Audible Library` from auto-provision defaults.
5. **I should have fixed `user_library_mapping` and `defaultLibraryIds` in the same initial provisioning edit, not after discovering empty mapping.** The initial library creation left `lars` with `assignedLibraries: []`; the JPA inverse-side behavior was the cause, and it was only discovered after checking `/api/v1/users/me`.
6. **I did not verify metadata survives rescan or reboot.** A `watch=true` EMBEDDED library can rescan; I did not test whether filename-derived metadata overwrites the backfill, nor did I test a restart after backfill.
7. **I did not test the UI after backfill.** Every API/media check is green, but I did not open a browser/screenshot to confirm cards show titles/covers, the browser cache is refreshed, or the audiobook player/detail views consume the fields as expected.
8. **Metadata precision is imperfect.** `rating` is NULL while `audibleRating` is populated; descriptions/publisher/language are missing; the Laws-of-Human-Nature fallback is heuristic by title similarity (mapping three files to `1782835571`); `Propaganda` remains a duplicate book; authors with comma-separated introductory credits are naively split on comma; the sync script’s title fallback is not logged as an explicit fallback decision in the database.
9. **The previous deployment blockage was tolerated for ~50 minutes before the report.** The live fix worked through a drop-in while the real generation stayed stale; I did not push a clean persistent switch after the blocking deploy exited, because I stopped to report (and the owner asked to wait for instructions).
10. **Status/report housekeeping was already drifting around us.** The 2026-12-29/30 reports in `docs/status/` are absent from `docs/status/README.md`, there is no “Latest snapshot” marker, and `scripts/docs-index-check.sh` does not exist. I did not repair that drift beyond adding this report’s row.
11. **Auto-commit daemon fragmented the work into heuristic commits** (`chore: auto-commit N changed file(s) (heuristic)`), so there is no single coherent commit for the Grimmory import/metadata/deadlock work. The session did not hand-commit because the harness forbids committing unless the owner says commit.
12. **The `grimmory-provision` script changes are only statically validated.** I never ran the updated script itself against a fresh/mock API after modifying it.

---

## e) WHAT WE SHOULD IMPROVE! / What I could have done better / What I could still improve

1. **Import books with metadata and covers atomically from the start.** An import that leaves raw filename titles and zero authors is not “imported”; the acceptance check must include title/authors/narrator/cover counts before calling it done.
2. **Store every operational procedure in the repo, not in `~/.cache`.** The Audiblesync→Grimmory sync needs a tracked script, a documented mapping table, tests, and a NixOS unit/timer (or a documented manual command), with secrets supplied via credential files rather than a shell `sudo cat`.
3. **Prefer declarative deployment over runtime drop-ins.** A live fix carried only by `/run/systemd/...` is not durable; the next deploy should land the module change, remove the drop-in, and verify the generation/env/health post-switch.
4. **Make provisioner convergence idempotent and regression-tested against a mock API.** Test the exact `grimmory-provision` script’s requests: audio library creation, admin mapping, auto-provision `[1,2]`, and no duplicate settings updates; test a re-run with existing rows too.
5. **Define metadata precedence explicitly.** Audiblesync `library.json` is the source for Audible metadata; document exactly how filename ASIN wins, what happens for unmatched/title-matched entries, how duplicates/split books are handled, and whether a rescan or provider refresh may overwrite it.
6. **Add descriptions/publisher/language via a deliberate provider policy, not silently accept blanks.** Decide whether to fetch from Grimmory’s configured metadata providers (Audible/Google/Hardcover) over WAN, or record the absence as intentional for LAN-only operation.
7. **Split/duplicate handling should be explicit and visible.** Document `The Laws of Human Nature` as 3 files sharing one metadata entry, and either merge/delete duplicate `Propaganda` or mark it.
8. **Verify user-visible behavior, not just APIs.** A browser smoke check (library grid, covers, metadata detail, filters, audio playback) should close every import/UI change.
9. **Test persistence behavior.** After backfill, trigger a safe rescan/restart in isolation and prove metadata/covers survive; if `watch=true` rescans overwrite values, pin/merge or adjust settings.
10. **Do not let the old provisioner run after settings are changed.** Either deploy before any reboot or explicitly disable/avoid the old timer until the new script is live; record the risks in the report/runbook.
11. **Keep source archive write-protection explicit.** Even though filesystem ownership worked (mtimes unchanged), adding a systemd `ReadOnlyPaths`/assertion around `/mnt/pool/services/audible` would make the safety invariant machine-checked rather than accidental.
12. **Reduce shell/script fragility.** The sync script used Python/urllib/curl/sudo/mysql with hardcoded paths and no dry-run mode; make it idempotent, deterministic, logged, and testable with `--dry-run`.
13. **Keep report/index hygiene current.** Add the report row, fix the unindexed 2026-12-29/30 entries or report the missing checker, and avoid leaving docs half-updated while relying on the auto-commit daemon.
14. **Track open upstream items.** Discussion #2508 for avatars, the upstream `LibraryService.createLibrary` mapping bug, and the two deploy-blocker workarounds (`taskwarrior`, `media-atlas`) need explicit TODO/ROADMAP rows or upstream reports.
15. **Be careful in final status claims.** State clearly what is live in the running generation vs what is only in the DB vs what is only committed in git; this session’s split between runtime drop-in, live DB state, and un-deployed module edits is exactly the kind of state a status report must surface.

---

## f) Up to 50 things we should get done next

1. [P0] Run `nix run .#deploy` for the committed Grimmory module changes once gates permit; record exit code and new generation.
2. [P0] After deploy, verify `grimmory.service` unit env contains `SPRING_THREADS_VIRTUAL_ENABLED=false` and `SERVER_TOMCAT_THREADS_MAX=200` without the runtime drop-in.
3. [P0] Remove `/run/systemd/system/grimmory.service.d/override.conf` after the new generation is active, then restart-verify health/login/30 parallel requests.
4. [P0] Run/verify the new `grimmory-provision.service` on the new generation; confirm `OIDC_AUTO_PROVISION_DETAILS.defaultLibraryIds == [1,2]` and admin mapped to libraries 1 and 2.
5. [P0] Confirm the old deployed provisioner cannot run before the new generation and revert `defaultLibraryIds` to `[1]` (reboot/deploy ordering check).
6. [P0] Move `grimmory-audible-metadata` sync from `/home/lars/.cache/.../sync.py` into a tracked repository script or NixOS module.
7. [P0] Add a `--dry-run` and idempotence guard to the metadata sync script; do not rewrite unchanged metadata/emit duplicate covers repeatedly.
8. [P0] Add a test/mock run for the metadata sync script: ASIN parse, duplicate `Propaganda`, Laws split fallback, cover selection, API failures.
9. [P1] Decide and implement automatic sync trigger: after weekly `audible-sync`, a systemd timer, or manual runbook; document the cadence.
10. [P1] Test a Grimmory library rescan and restart after backfill; confirm titles/authors/narrators/covers persist; fix precedence if overwritten.
11. [P1] Add a browser smoke test of the Audible Library: covers visible, metadata panels populated, filters for author/narrator/category, audio playback works.
12. [P1] Decide whether to populate generic `book_metadata.rating` from Audiblesync rating in addition to `audibleRating`; update sync/tests accordingly.
13. [P1] Add Audible description/publisher/language enrichment via Grimmory providers or explicitly document that LAN-only mode leaves those fields empty.
14. [P1] Deduplicate or document the two `Propaganda` books sharing ASIN `B0741DTNNT`.
15. [P1] Decide whether the three `The Laws of Human Nature` files should remain three books (with Teil subtitles) or be merged into one multi-file audiobook.
16. [P1] Handle multi-author strings more carefully (`Mark Crispin Miller - introduction`, `… - foreword`, translator credits); normalize or preserve as intended.
17. [P1] Add a `ReadOnlyPaths` guard/assertion for `/mnt/pool/services/audible` in `grimmory.service` and test the unit still starts.
18. [P1] Verify Kanyu’s Pocket ID account path: create her Pocket ID user/passkey, log in, confirm auto-provision with both libraries and tested permissions.
19. [P1] Verify OPDS and native readers under force-only OIDC; create OPDS user credentials if needed.
20. [P1] Verify the profile-picture Discussion #2508 tracking note and decide whether to file/upstream a PR or bug for avatar DTO/frontend support.
21. [P1] Report or patch upstream the `LibraryService.createLibrary` inverse-side mapping bug that leaves `user_library_mapping` empty.
22. [P2] Fix `docs/status/README.md` indexing for 2026-12-29/30 reports; add this report’s block; investigate missing `scripts/docs-index-check.sh`.
23. [P2] Harvest this report’s next steps into `TODO_LIST.md` / `TODO_ROADMAP`/`docs/todo/services.md` per docs-health HARVEST.
24. [P2] Rerun `nix flake check --no-build` / relevant checks after the final module edits and record HEAD/eval state.
25. [P2] Add a regression test for `grimmory-provision` JSON payloads (audio library fields, admin mapping, OIDC settings).
26. [P2] Add a small CLI/runbook to rescan the Audible Library and report processed/total/covers counts.
27. [P2] Add a metadata coverage check (SQL/API query) to detect future Audiobooks with blank narrator/author/category/cover after scans.
28. [P2] Verify cover uploads survive cover regeneration calls; document whether Grimmory regenerates from embedded art and would remove uploaded covers.
29. [P2] Seed DRM-free ebooks into `Kanyu Library` / BookDrop or confirm the library is intentionally empty for now.
30. [P2] Document that Audiblesync `library.json` has 86 entries while 72 m4b files are indexed (14 entries without files); decide whether the missing 14 should be downloaded/imported.
31. [P2] Verify whether 86 downloadable `.jpg` covers and 86 `.cover` cache files correspond to all library entries; document the downloads-vs-cache source used.
32. [P2] Check the archive `/mnt/pool/services/audible/downloads` retention: metadata sync depends on jpg files existing there; add fallback to `.cover` cache (currently implemented but untested live because downloads covered all 72).
33. [P2] Clean temporary files from this session (`/tmp/b1cover.jpg`, `/tmp/grimmory-threaddump.txt`, `/tmp/health.json`, `/tmp/ver.json`, `/tmp/t.bin`, etc.).
34. [P2] Confirm no stray runtime systemd drop-ins remain after deploy work; keep a checklist item for `/run/systemd/system/grimmory.service.d`.
35. [P2] Review why deploy `post-crash-calm-gate` waited its 60-minute cap; decide whether to shorten or alert earlier.
36. [P2] Add explicit cleanup/documentation for earlier deploy blockers (`taskwarrior` vendor Cargo.lock and `media-atlas` `doCheck=false`) and upstream tracking notes.
37. [P3] Improve the admin-users/libraries API error handling in the sync script; distinguish 401/403/404/500 with actionable messages.
38. [P3] Store metadata sync evidence/logs under `~/.cache/grimmory-audible-metadata/` (or better under systemd journal) with counts and failed IDs.
39. [P3] Verify all 72 categories/authors display correctly in the UI and consider normalizing German/English genre names.
40. [P3] Consider fetching missing book descriptions only on demand (not bulk WAN) if metadata provider config is available; document tradeoff.
41. [P3] Add a small monitoring check for `grimmory` health and maybe library book counts to catch future library/import regressions.
42. [P3] Ensure `metadata_update` audit/log noise is acceptable across 72 API calls and later syncs.
43. [P3] Confirm cover content types/sizes are reasonable after upload; `/api/v1/media/book/1/audiobook-cover` returned 114206 bytes JPEG.
44. [P3] Verify book cards use `audiobookCoverUpdatedOn` (confirmed code path) and that browser cache-busting params refresh after upload.
45. [P3] Check OPDS covers/metadata exposure for Audiobooks once OPDS enabled.
46. [P3] Decide whether to remove or keep `/home/lars/.cache/grimmory-audible-metadata/sync.py` after moving it into repo; avoid two copies splitting.
47. [P3] Re-run the 30-parallel-request stress check after the definitive deploy (today’s check was on the runtime drop-in generation).
48. [P3] Verify the JVM thread dump after the new deploy shows platform Tomcat threads and no `UrlNestedJarFile` deadlock under login bursts.
49. [P3] Confirm `Kanyu Library` and `Audible Library` names/paths/permissions in `/api/v1/libraries` after deploy remain exactly as expected.
50. [P3] Update `README`/service docs after all final deploy steps and note the live generation + verification timestamp.

---

## g) Questions I cannot figure out myself (up to 3)

1. **Deploy now?** The previous blocking deploy exited and the memory-guard window may be clearing; should I run `nix run .#deploy` to make the committed module changes live now (and may I use `DEPLOY_FORCE_PRESSURE` only if the guard refuses), or do you want me to leave the temporary systemd drop-in in place and wait for your explicit deploy?
2. **Metadata sync automation:** Do you want the Audiblesync→Grimmory metadata/cover sync to run automatically as a NixOS timer/unit (for example after the weekly `audible-sync` job or nightly), or should it stay a manual runbook/script on demand?
3. **Metadata depth:** For the audiobooks, should we keep the Audiblesync-only metadata (no descriptions/publisher/language), or do you want me to fetch those missing fields via Grimmory’s configured Audible/Google/metadata providers (which needs WAN access and may overwrite/merge provider fields)?

---

**Waiting for instructions.**
