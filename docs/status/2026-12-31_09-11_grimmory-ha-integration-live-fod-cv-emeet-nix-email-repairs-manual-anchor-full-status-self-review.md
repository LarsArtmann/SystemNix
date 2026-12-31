# Grimmory → Home Assistant integration live; FOD/CV/emeet/nix-email repairs; manual anchor restore (full status self-review)

Date: 2026-12-31 09:11 CET
Host: evo-x2
Commit: current HEAD `13cf0fd1d`; Grimmory work auto-committed across `aa1525ea6`, `1a90a6244`, `159042a59`; worktree deploy used a pre-commit snapshot plus the nix-email NAR-hash relock.
Owner approval: `DEPLOY_FORCE_PRESSURE=2` was explicitly approved this session for this deploy.

## Summary

`https://github.com/Martreides/ha-grimmory` (v1.1.0, GPL-3.0) is packaged, wired into `services.home-assistant`, seeded into the live Home Assistant instance, and verified from live state: the Grimmory service is active on `127.0.0.1:8130`, the Home Assistant service is active, the `grimmory` config entry exists and was seeded from the local admin account, 14 Grimmory entities are registered, and the recorder holds real values (`sensor.grimmory_book_count = 87`, `sensor.grimmory_reading_book_count = 1`, `sensor.grimmory_last_read_book = The Rape of the Mind`, `binary_sensor.grimmory_kobo_sync_enabled = off`). The live system includes `/nix/store/24npm…-python3.14-Martreides-grimmory-1.1.0` and `/nix/store/1s0y…-home-assistant-grimmory-entry.py`.

The deploy path was not clean. Several unrelated in-flight breakages blocked the first deploy attempts (emeet-pixyd flake output, CV template compile order, multiple stale FOD hashes, a signoz pnpm hash, a stale nix-email NAR hash, and a journal test timeout under the IO storm/guard). The deploy job itself was killed mid-post-switch after activation (`rc=143`, one earlier attempt ended `deploy UNFINISHED code=70`). Concurrent sessions also switched the host after us; at 09:02 the live `/run/current-system` was `nk1cn3…` while the profile pointed at `rbfris…` and the preferred boot entry was an old generation. I repaired the anchor by setting the profile and boot entry to the running `nk1cn3…` generation (now `system-1103-link`), restarted `boot-mirror-sync` (OK, 50 entries, 347M mirrored), and verified the preferred entry's `init=` equals the running system.

## Work state

### a) FULLY DONE

- Studied `Martreides/ha-grimmory`: its 10 integration modules, config-entry fields (`host`, `username`, `token`, `refresh_token`, `library_id`, `progress_source`), REST login endpoint `/api/v1/auth/login`, and entity surface.
- Added `pkgs/home-assistant-grimmory.nix` with `buildHomeAssistantComponent`, owner `Martreides`, repo `ha-grimmory`, version `1.1.0`, tag `v${finalAttrs.version}`, fixed hash `sha256-ZDAgiSU3BtmUFtjr0Jry34pm5NjfFUY4j0F9biHiqbo=`, license `gpl3Only`.
- Wired `modules/nixos/services/home-assistant.nix`:
  - conditional `customComponents` inclusion when `services.grimmory.enable` is on;
  - `grimmoryEnabled`, `grimmoryUrl` (`http://127.0.0.1:8130`), `grimmoryAdminPasswordPath` (the sops secret path only, never its value), `grimmoryEntryEnabled`, admin username `lars`, title `Grimmory`;
  - stdlib-only Python seeding script `home-assistant-grimmory-entry.py` as a root `ExecStartPre` (`+` prefix), so the entry is written before Home Assistant reads `.storage`, without stopping Home Assistant;
  - internal option `services.home-assistant.grimmoryEntryScript`;
  - assertions for: Grimmory component present when Grimmory is enabled, sops secret present when Grimmory is enabled, and the Home Assistant unit carrying the root seeding `ExecStartPre` line.
- Seeding script behavior: creates an empty `.storage/core.config_entries` store if missing; is idempotent when a `grimmory` entry with `unique_id == host` exists; logs in with the local admin credentials; retries unreachable/5xx for a bounded `--wait` (default 60 s); exits 0 without logging in when the password is absent/placeholder; exits 1 on an unreadable/corrupt store or refused login; writes atomically with mode 0600 and owner matching the config directory; never prints password or tokens.
- Added `tests/fixtures/home-assistant-grimmory-entry-selftest.py` + `flake/parts/checks/selftests.nix` check `home-assistant-grimmory-selftest`. Built green: `/nix/store/7ax32gnif2vzjbpcrz1chnbs7mzcr7qd-home-assistant-grimmory-selftest`, 39 PASS (manifest/files/config flow, fresh seed beside an existing `webostv` entry, 0600 permissions, idempotent second run logging in no more, unreachable/refused/503 cases, broken store untouched with rc 1, missing and placeholder password).
- Added `hagrimmory` + `hagrimmory-control` legs in `scripts/negative-test-lints.sh`; ran `CASES=hagrimmory,hagrimmory-control bash scripts/negative-test-lints.sh`: 5 passed, 0 failed.
- Documented in `docs/services/grimmory.md` (`## Home Assistant`) and `docs/services/home-assistant.md` header; dprint checks were clean.
- Verified on a scratch Home Assistant instance before deploy: config entry `loaded`, entities populated (`book_count`, reading/read counts, last read title, Kobo sync, buttons, update, image cover), all 10 integration modules importable. Scratch profiles holding tokens were trashed.
- Repaired deploy blockers found along the way:
  - upstream `emeet-pixyd` flake `outputs` destructuring lacked a `...` for the declared `home-manager` input; patched, committed `9b9ff49`, pushed upstream, updated `flake.lock`;
  - CV lock at `af9f4fe` failed `go test`/compile because commit `14454bb53` changed `PersonHeader` and generated `pdf.templ` update `2e27721ef` was a commit later; pushed `2e27721ef67d397194a8be772e87c329299d8b26` to CV `origin/master` and updated `flake.lock`;
  - stale FOD hashes repaired via `scripts/fod-hash-diff.sh --apply` from first-hand `got:` values: `buildflow`, `cv`, `journal` (two sites), `library-policy`, `branching-flow`, `go-humanize-linter`, `tracking-papers-web`, `tracking-papers`;
  - `bank-sync` consumer shim re-added at both `modules/nixos/services/bank-sync.nix` and `systems/evo-x2.nix` with first-hand vendorHash `sha256-E9UkmprP+YTAss86m6f8IcglfXshL8lZ/7YrJ6sYL58=`;
  - `signoz-frontend` `pnpmDeps.hash` re-probed and stamped (new `@signozhq/noz-client 1.17.0`), `.#signoz-frontend` built green;
  - `nix-email` lock re-locked at the same rev `eaeb7fa8…` from stale narHash `sha256-0d0J6eRC…` to `sha256-plfI3jkJ7mILjNyVnoEAysf487D4ne3ryXHO++0EADI=`;
  - a direct toplevel build in the frozen worktree completed green after the journal test timeout (`journal-7e7ca3d7…`, FAIL 600.094s) had killed the deploy build.
- Deployed and verified live:
  - `/run/current-system` = `/nix/store/nk1cn3dq8n54yvb40wx51mlh5q0bcjd3-nixos-system-evo-x2-27.05.20261229.0a961f2`;
  - Grimmory integration package and entry script are in that closure; Home Assistant unit carries the seeding `ExecStartPre`;
  - `grimmory.service` active, port 8130 listening + HTTP 200;
  - journal line: `home-assistant-grimmory: the Grimmory config entry was seeded from the local admin account`;
  - `core.config_entries` has `domain=grimmory`, `title=Grimmory`, `source=user`, `unique_id=http://127.0.0.1:8130`, data keys host/username/token/refresh_token/library_id/progress_source (values not read/printed);
  - `core.entity_registry` has 14 Grimmory entities (sensors, binary_sensor, buttons, update, image);
  - recorder states read back real values;
  - Home Assistant service active on generation `nk1cn3…`.
- Restored deploy anchor at 09:02: `nix build --no-link --profile /nix/var/nix/profiles/system /run/current-system` created `system-1103-link` pointing at `nk1cn3…`; `switch-to-configuration boot` wrote preferred entry `nixos-2f99e641…`; `boot-mirror-sync` finished OK (50 entries, 347M mirrored); preferred entry's `init=` is `/nix/store/nk1cn3…/init`.

### b) PARTIALLY DONE

- **Deploy completion:** my deploy job was terminated mid-post-switch (`rc=143`; the 06:46 deploy log recorded `deploy UNFINISHED code=70` at 07:56 after the switch had already happened at 06:57). The full post-deploy battery and deploy.sh anchor tail did not complete under my process. A concurrent session then activated `nk1cn3…` at 08:01, which superseded our earlier system but kept the Grimmory work.
- **Anchor ownership:** my manual anchor at 09:02 points the profile at the running `nk1cn3…`, while generation `system-1102-link` was already the newer `rbfris…` from another session's failed deploy. No data was deleted and `rbfris…` remains in the store/generation history, but the next deploy/owner decision must confirm whether `rbfris…` had changes that still need to land.
- **Verification scope:** I verified state through systemd, journals, `.storage/core.config_entries`, entity registry and recorder SQL. I did not capture a live browser screenshot of the Home Assistant UI, did not make an authenticated REST/WebSocket read as Home Assistant, and did not run a controlled Home Assistant restart after seeding.
- **Documentation completeness:** runbook and module docs are done; no dedicated ADR (not needed for this integration) and no post-deploy battery section for Grimmory yet.
- **Test coverage:** fixture covers seeding failures/idempotency, negative legs cover component/entry-step/gating; there is no live post-deploy check asserting the config entry exists and `sensor.grimmory_book_count` is not unknown.

### c) NOT STARTED

- No permanent post-deploy check / battery section for Grimmory (service active, port 200, entry present/loaded, entity value present, journal clean).
- No VM/integration test that starts a real Home Assistant against a fake Grimmory and asserts the config entry becomes loaded through the real `ExecStartPre`.
- Did not investigate the root cause of `journal-7e7ca3d7…` timing out at 600 s during the deploy under the memory-emergency-guard/IO storm, beyond observing that a direct toplevel build passed.
- Did not investigate why `post-crash-calm-gate.service` failed with exit-code at 09:01:33 after its 60-minute max wait; the failed unit did not prevent `switch-to-configuration` from finishing.
- Did not run the complete `nix flake check` / `pre-reboot-check` after the manual anchor.
- Did not inspect `rbfris…` (gen 1102) against `nk1cn3…` (gen 1103) to identify differences from the concurrent session.
- Did not harvest follow-ups into `TODO_LIST.md` / `docs/todo/services.md`; deliberately deferred because the owner asked for a report and wait, and the shared queue is actively edited by other sessions. The follow-ups are listed in §f.
- Did not clean up temporary worktrees under `~/.cache/grimmory-deploy*` and `~/.cache/nemail-lock*`.
- Did not resolve the uncommitted foreign `M platforms/nixos/secrets/pim-sync.yaml` in the main tree; it is not from this session.

### d) TOTALLY FUCKED UP

- **No destructive action or data loss:** no `rm`, no `git reset --hard`, no `git checkout`, no manual activation outside the documented anchor repair, no secret printed. The only live mutation beyond deploy was `switch-to-configuration boot` + `boot-mirror-sync` restart for the anchor repair.
- **Deploy job lifecycle:** I let the deploy run as a long foreground/background shell job; it was killed at the session/tool boundary after the switch. I should have put the deploy (or at least the post-switch battery) in a transient unit with its own log, or split build from deploy, so activation and anchor repair could not be orphaned.
- **Frozen worktree/lock churn:** I built a toplevel in a frozen worktree that still had the stale `nix-email` NAR hash, then hit the NAR mismatch during pre-deploy eval. I also evaluated a newer worktree once and saw monitor365 rebuilds before switching back to the cached worktree. A cheap `nix eval`/lock check at worktree creation would have saved a cycle.
- **Anchor discovered late:** I discovered the profile/boot-entry mismatch only after the activation finished and concurrent deploys had failed. A reboot before 09:02 would have booted an old preferred entry and reverted the host away from the Grimmory-enabled system. The anchor should be checked immediately after any switch, independent of deploy.sh's post-switch tail.
- **Unowned profile pointer:** repairing the anchor to `nk1cn3…` moved the profile from `system-1102-link` (`rbfris…`) to `system-1103-link` (`nk1cn3…`) without coordinating with the session that built `rbfris…`; that preserves the store generation but may have changed which system the next actor expects to be current.
- **Wrong/misleading intermediate readings:** `systemctl show ... -d` produced blank unit lines in one diagnostic command, and an earlier `readlink /nix/var/nix/profiles/system` printed the relative link name rather than its target; both were corrected before acting, but they cost attention.
- **Time spent:** most of the session was spent fighting unrelated upstream/FOD/CV/lock breakages and the host IO storm rather than the Grimmory integration itself. The integration and its tests were done early; deploy verification took hours.

### e) WHAT WE SHOULD IMPROVE

- Make deploy execution durable: run it under a transient unit or a script with a log and a post-switch anchor checker that survives the calling session. A deploy that dies after `switch-to-configuration` must still repair the profile and boot entry.
- Check anchor invariants (`profile == /run/current-system`, preferred boot entry `init == running /init`, boot-mirror sync) immediately after every activation, not only in deploy.sh's tail.
- Preflight frozen deploy worktrees with `nix eval` of one cheap target before building anything; catch NAR-hash/lock drift before a multi-minute build.
- Keep a single deploy owner when concurrent sessions are active; inspect running `nixos-rebuild-switch-to-configuration.service` and profile generations before switching, and coordinate before pointing the profile at a different generation.
- Treat `post-crash-calm-gate` during a switch as a known blocker: `switch-to-configuration` waits on its unit start up to the gate's max wait; document the expected 60-minute wait and decide whether the gate should be excluded from activation ordering.
- Investigate why the journal Go test takes longer than 600 s under guard pauses; a deploy-critical package test should either fit the timeout under load or not be coupled to the switch path.
- Add an automated post-deploy Grimmory assertion: unit active + port response + `grimmory` config entry loaded + one real sensor value + no Grimmory error lines since start.
- Add a restart test: restart Home Assistant after seeding and verify the entry remains unchanged and loads without re-login; current seeding is idempotent, but live restart is unproven.
- Keep verification evidence with timestamps and exact commands; avoid claiming a deploy complete from a partial log tail.
- Keep temporary deploy worktrees and lock probes out of the shared tree and trash them once the anchor is verified.

### f) UP TO 50 THINGS TO GET DONE NEXT

1. Add a post-deploy check/battery section for Grimmory (unit active, `127.0.0.1:8130` HTTP 200, config entry present, `sensor.grimmory_book_count` not unknown, journal clean).
2. Add a targeted Home Assistant restart test after seeding and assert the Grimmory entry still loads without duplicate entry/login.
3. Run `nix run .#pre-reboot-check` against the current anchored generation 1103 and read the boot-entry/ESP verdicts.
4. Compare `nk1cn3…` (running gen 1103) with `rbfris…` (gen 1102) and decide whether the other session's newer build must be deployed.
5. Confirm with the other session/owner that moving the profile to `nk1cn3…` did not orphan intended changes.
6. Run a current-tree full `nix flake check --no-build` (or the relevant checks) after all concurrent commits settle.
7. Re-run `nix build .#checks.x86_64-linux.home-assistant-grimmory-selftest` at current HEAD.
8. Re-run `CASES=hagrimmory,hagrimmory-control bash scripts/negative-test-lints.sh` at current HEAD.
9. Re-run `dprint check docs/services/grimmory.md docs/services/home-assistant.md` at current HEAD.
10. Investigate why `journal-7e7ca3d7…` hit the 600 s Go test timeout under the storm/guard; measure clean test duration and guard pauses.
11. Decide whether journal package tests should be bounded/fixed for deploy reliability; do not silently disable checks.
12. Investigate `post-crash-calm-gate.service` failing at 09:01:33 after the 60-min wait and whether its failure should block/alert differently.
13. Document the switch-to-configuration + calm-gate interaction in the systemd/deploy runbook.
14. Add an anchor watchdog/check that reports `profile != /run/current-system` or boot-entry mismatch outside deploy runs.
15. Add a standalone anchor-repair helper/app so it is not an ad-hoc sequence under pressure.
16. Clean up temporary worktrees under `~/.cache/grimmory-deploy*` and `~/.cache/nemail-lock*` (trash, not rm).
17. Leave or coordinate the foreign `platforms/nixos/secrets/pim-sync.yaml` working-tree change; do not commit it from this session.
18. Check that the next deploy's post-deploy battery runs to completion and includes the anchor check.
19. Verify `home-assistant-grimmory-entry.py` live file mode/owner and that `.storage/core.config_entries` is mode 0600 after HA's own writes.
20. Verify the live `custom_components/grimmory` symlink/copy resolves to version 1.1.0 and manifest domain `grimmory`.
21. Inspect `image.grimmory_last_read_book_book_cover` and `sensor.grimmory_last_read_book_read_progress` being `unknown`/`unavailable`; determine whether this is expected for the current book or a card/entity issue.
22. Verify cover image URL responds through the integration and Home Assistant proxy.
23. Decide whether `library_id` should remain `null` (all libraries, currently 87 books) or pin one library (Kanyu vs Audible).
24. Check the default update/poll interval of the Grimmory integration and whether a shorter interval is wanted.
25. Test the Grimmory login failure path live on a scratch instance or unit test with a wrong password (fixture covers refused login; live path not re-tested).
26. Add module-level test/eval case asserting `grimmoryEnabled` is false when `services.grimmory.enable` is false and no component/entry step appears.
27. Add a test asserting the `ExecStartPre` root `+` ordering and the presence of the seeding script path on evo-x2.
28. Verify there is no duplicate `grimmory` config entry after HA restarts; idempotency is fixture-proven and live entry is single.
29. Check whether `grimmory-provision.service`/Grimmory startup ordering should explicitly precede HA's seeding step; currently retry handles it.
30. Verify `grimmory_admin_password` sops metadata/ownership without reading its value.
31. Add a short runbook note showing how to verify entity states from the recorder DB or HA UI after a deploy.
32. Add a Home Assistant dashboard/Overview tile for the Grimmory book count if the owner wants it visible.
33. Check whether `grimmory` entities should be added to any health/energy/display dashboard (owner preference).
34. Confirm Home Assistant's `configCheck` result includes `grimmory` config flow and check it still does after future deploys.
35. Check `home-assistant.service` journal after a fresh HA restart for any Grimmory warnings beyond the expected "custom integration not tested" warning.
36. Verify Grimmory API calls succeed with real library data after a refresh button press (`button.grimmory_refresh_libraries`) if safe.
37. Add a test/negative leg for a wrong/expired token or refresh flow (upstream behavior) if wanted.
38. Verify the Home Assistant package version (`2026.12.4`) in the running closure and record it in the runbook if it matters.
39. Check whether `grimmory` is available on any other host (broadwell/kaby) and should remain evo-x2-only.
40. Run `nix eval` of broadwell/kaby toggles if `services.grimmory` is ever enabled there; currently it should be off.
41. Verify `flake.lock` contains no stale nix-email NAR mismatch in any other worktree/session; re-check `nix flake metadata` from main.
42. Review auto-commit splits of Grimmory files to ensure no unrelated changes rode the same commits.
43. Check `git status` for untracked temporary files created by the deploy/builds; none expected.
44. Confirm `system-1102-link` (`rbfris…`) remains reachable in profile history and is not garbage-collected before owner decision.
45. Check whether `boot-mirror-sync` path unit is healthy after the manual restart; current run exited 0 and the mirror diff was clean.
46. Inspect the preferred boot entry file suffix (`+3`) after boot counting settles; current loader.conf names the plain hash and disk has `+3`, expected.
47. Add this deploy's recovery lessons (worktree lock preflight, killed-deploy anchor repair, calm-gate wait) to the deploy runbook.
48. Harvest selected follow-ups into `TODO_LIST.md` and `docs/todo/services.md` when queue edits are allowed (not done here by choice).
49. Delete/trash scratch `/tmp` or `~/.cache` probe artifacts from the Grimmory testing after confirming no secrets remain; earlier scratch HA profiles were trashed.
50. Confirm with the owner whether `DEPLOY_FORCE_PRESSURE=2` should be avoided for future integration-only deploys by waiting for a calm window instead.

### g) QUESTIONS (up to 3)

1. Should the Grimmory entry use all libraries (`library_id = null`, currently 87 books across Kanyu and Audible) or be pinned to one library?
2. Generation `system-1102-link` (`rbfris…`, built by a concurrent session) was current before my anchor repair to running `nk1cn3…` (`system-1103-link`). Do you want the next deploy to land that newer build, or should `nk1cn3…` stay the baseline?
3. I deliberately did not harvest the §f follow-ups into `TODO_LIST.md`/`docs/todo/services.md` because you asked for a report and wait, and the queue is shared with active sessions. Should I harvest them now?

## Verification ledger

- `pkgs/home-assistant-grimmory.nix` + `tests/fixtures/...selftest.py` + docs are tracked; current HEAD `13cf0fd1d`.
- `nix build .#checks.x86_64-linux.home-assistant-grimmory-selftest` green (39 PASS); negative legs `CASES=hagrimmory,hagrimmory-control` green (5 passed, 0 failed).
- Live system `nk1cn3dq8n54yvb40wx51mlh5q0bcjd3-nixos-system-evo-x2-27.05.20261229.0a961f2`; `system-1103-link` and preferred boot entry both point at it; boot-mirror-sync exited 0.
- Live HA: `active (running)`, started 06:57:06; journal contains `the Grimmory config entry was seeded from the local admin account` and no Grimmory error line in the checked window.
- Live `grimmory.service`: active since 06:55:06; port 8130 listening; HTTP 200.
- Recorder latest states: `book_count=87`, `reading_book_count=1`, `read_book_count=0`, `last_read_book=The Rape of the Mind`, `kobo_sync_enabled=off`, `bookdrop_pending_review=0`.
- Foreign uncommitted change observed and left untouched: `platforms/nixos/secrets/pim-sync.yaml`.

_No TODO/queue harvest in this report pass: owner asked for a status report and wait; follow-ups are enumerated in §f for a later harvest._
