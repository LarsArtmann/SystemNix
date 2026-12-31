# Status 2026-12-06 21:30: media-atlas docs-drift root closed, lock floated to `36dadcb`, deploy landed, hub slot still unclaimed (full status, self-review, next tasks)

**Session:** turn 1 on 2026-12-06 from 08:19 to about 11:05 CET, prompt "fix" with a pasted deploy that died on `atlas-4741720` (one interruption: a hook blocked my `rm -rf` at about 09:45 and the owner typed "resume"); turn 2 from 20:40 to 21:35 CET, this report.
**Scope:** only the media-atlas build root and what I noticed on the way. HEAD at report time: `ffcc86512` (`git rev-parse --short HEAD`, 2026-12-06 21:30:13 CET; this tree gets a daemon commit every few minutes, so the pin ages fast).

## Scope line

**Verified here, first-hand** (command or artifact in brackets):

1. The pasted failure has one root: `~/.cache/deploy-unfree-fix/keepgoing.log:20828` (`--- FAIL: TestCLIDocsMatchGeneratedTree`), `:21109` (`Cannot build '…ky3zvkgzx…-atlas-4741720.drv'`), `:21142` to `:29306` (seven dependent `Cannot build` lines, all media-atlas units).
2. Live hub state at 08:2x: `ls -la /var/lib/media-atlas/` (readable then): `atlas.db` 1278160896 bytes, `last-success-poll-embeddings` and `last-success-umap` at 03:13, `last-success-lane-join` at 04:31; running unit `atlas-15d7cac` with `--api-key-file`, generation 1039.
3. The gap: lock `4741720a` (revCount 536) against GitHub `36dadcbabeaf` (556), `git log 4741720..36dadcb` 20 commits, `git diff --shortstat` 45 files (+2155/-564); `docs/cli.md` is 63039 bytes at `4741720`, 30225 at `36dadcb`, 28885 at `f8fab3c`, and `f8fab3c` is an ancestor of `4741720` (`git merge-base --is-ancestor`).
4. The test at the tip: `go test ./internal/cli -run TestCLIDocsMatchGeneratedTree -count=1` in a detached worktree at `36dadcb` printed `ok … 0.058s`.
5. The float in a frozen SystemNix worktree, including a poisoned `narHash` that never reached the shared tree: first `nix flake update media-atlas --refresh` (09:05:33) wrote `sha256-UtJl+R5…`; the worktree eval (09:25:05 to 09:25:52) exited 102 with `NAR hash mismatch in input '…&shallow=1', expected 'sha256-g1toeb…' but got 'sha256-UtJl…'`; `nix flake prefetch --json --refresh` gave store path `/nix/store/y4dabkcdyac7vrlf0l5p0b3h8bdm5qwx-source` with `hash` and `narHash` `sha256-g1toebSl…`; `git archive 36dadcb | tar -x` then `nix hash path --mode nar --algo sha256` gave the same value (10:11:06); a second update (10:11:33) wrote it into the lock; `git diff -U0 flake.lock` showed only the 4 lines of that node.
6. Toplevel eval at the new lock: worktree rc 0 at 10:15:10 (`/nix/store/0iib5f5swfpgc9zxgk9d78gkarlv0kjj-nixos-system-evo-x2-27.05.20261201.c555305.drv`); main tree at `cfb0fa272` rc 0 at 10:22:36 (`/nix/store/hp27z941n6qqq9val98jlprhy5z8g3p9-…c555305.drv`).
7. The root built in the sandbox: `nix-store --realise --keep-going /nix/store/9qnbbsayw1hwrh3r1gr0hdaz39bnzqcy-atlas-36dadcb.drv` rc 0 at 10:18:49, output `/nix/store/fswkcc55y0sy8ar9p5fgdpnz1j5w4ga9-atlas-36dadcb`; checkPhase `ok` for 8 packages (cli 12.503s, css 0.011s, domain 1.212s, federation 0.379s, identity 5.594s, immich 0.319s, syncstream 4.073s, ui 0.011s), 0 `FAIL` lines, 1m17s.
8. The lock ported atomically after `git rev-parse HEAD:flake.lock` still answered `9fda853586…`; daemon commit `cfb0fa272` (10:20:08, `flake.lock`, 4 insertions, 4 deletions, 1 file).
9. The whole toplevel builds at `cfb0fa272`: `nix build --dry-run` listed 32 derivations to build and 0 to fetch (units, `system-path`, `activate`, toplevel); `nix build --keep-going --no-link .#nixosConfigurations.evo-x2.config.system.build.toplevel` rc 0 at 10:25:21 (`~/.cache/atlas-float/keepgoing2.log`); output `/nix/store/svfxbx36l746kg9gyv8qgcpmca4v40wm-nixos-system-evo-x2-27.05.20261201.c555305` is valid.
10. The second NixOS host evaluates at the new lock: rpi3-dns toplevel eval rc 0 at 10:31:39.
11. Box state while I worked: 08:21 io PSI some avg10 35.81 %, cpu PSI some avg10 64.94 %, load 117.57 / 141.71 / 130.53, another session's `cargo … --jobs 8` polars build and a duckdb build running; guard last trip 06:49:49 then, 10:27:47 at 10:29.
12. `dead-guard-lint` is red: `nix build --no-link .#checks.x86_64-linux.dead-guard-lint` rc 1 at 10:49:36 and again at 21:09:15 at `ffcc86512`, 6 `DEAD GUARD` lines.
13. CI run 47612378016 ("Negative lint tests", scheduled, failed): its control builds fail on `Failed to fetch git repository 'ssh://git@github.com/LarsArtmann/audiblesync'`, on `HTTP error 404` for the `go-structure-linter` tarball `3c9cace…`, and on the dead guards of item 12.
14. Read at 20:40, not done by me: `/var/log/systemnix-deploys/2026-12-06_13-28-14.log` built HEAD `c0115286fc4ff3bcfbcd4d2e8101fc995f376f6e` (an ancestor check confirms it contains `cfb0fa272`) and ended `deploy exited code=0 at 2026-12-06 13:57:25 after 1751s` with `✓ Boot-entry anchored` and `PASS media-atlas auth gate: login page 200 with the MediaAtlas marker, anonymous /api/assets 401`; `2026-12-06_18-36-33.log` ended `code=0 at 2026-12-06 19:31:15 after 3282s` with the same two lines. Nine other attempts were refused with `code=12` after 1 to 3 s (10:57, 12:08, 12:55, 12:58, 13:27, 14:48, 14:55, 14:58, 15:01); the 10:57 log shows the memory pressure gate (`I/O PSI some avg10 = 40.81% … disk busy = 101.1%`), the 12:55 log the guard trip-recency gate (`tripped inside the last 60 min (1676s ago)`).
15. Running now: `readlink /run/current-system` equals the target of `system-1041-link` (newest by `sort -V`). `/etc/systemd/system/media-atlas.service` runs `atlas-36dadcb … --auth-public-url https://map.home.lan --auth-max-users 1 … --auth-admin-email lars@…`, no `--api-key-file`. The lock at HEAD is still `36dadcbabeaf`, revCount 556, `sha256-g1toebSlqfzqy0W…`; cv `ad887fe6`, crm `97e646f5`.
16. Hub journal since 13:00: stopped and started 13:34:40 to 13:35:22, 13:44:01 to 13:44:07, 19:24:42 to 19:24:50; every start logs `atlas ready addr=127.0.0.1:8493 db=/var/lib/media-atlas/atlas.db login=passkeys` and `WARN setup: admin panel is mounted but nobody holds admin or super_admin in the wildcard domain`. Request census since 13:30: `GET / 200` x1381, `GET /health/ready 200` x912, `GET /health/timers 200` x32, `GET /api/assets 401` x4, `GET /auth/oauth/pocket-id/begin 500` x1 (19:01:28, `ERROR panic recovered panic="runtime error: invalid memory address or nil pointer dereference"`), `GET /auth/oauth/pocket-id/ 404` x1, no POST at all.
17. media-atlas `github/master` reflog: pushed to `fbbff47` at 10:42:44, `9fbd2a3` at 18:26:18, `efe260f` at 19:42:01.
18. `journalctl _COMM=sudo` has 0 `COMMAND` lines between 04:50 and 06:20; the same query for 18:30 to 18:50 has 4 (the known-positive control).

**Not verified here:**

- Whether the owner passkey is registered. The state dir answers `Permission denied` for `lars` since the deploys; the "no account" reading rests on the hub journal alone (item 16).
- That registration is open at `36dadcb`. I took it from the runbook `docs/services/media-atlas.md` and did not read or exercise the upstream code.
- Which rev the 18:36 deploy built and who fired either deploy (not read).
- The pre-deploy battery's own verdicts (§11, §16, §19) inside the 55 to 83 KB logs.
- The nightly lanes on the new binary (first runs tonight).
- Where the poisoned `narHash` came from, and which commit took `docs/cli.md` from 28885 bytes back to 63039.
- Why the owner's 05:00 attempt left no deploy log (newest log before 10:57 is `2026-12-05_18-09-11.log`).
- Whether my builds contributed to the 10:27:47 guard trip (my keep-going had ended at 10:25:21; no attribution done).
- The three later GitHub pushes (not built, not evaluated), `nix flake check --no-build --all-systems` at the final lock, and the formatter on my edited files.

## Headline

The deploy blocker is closed and the fix is live. The pasted failure had one root, the media-atlas package at the locked rev `4741720` failing its docs-drift test; the lock now points at `36dadcb`, where upstream regenerated `docs/cli.md`. I proved the package, the toplevel eval and the full toplevel build in the morning; another session deployed it at 13:57 (generation 1040) and again at 19:31 (generation 1041), and the live hub is `atlas-36dadcb`.

Two things are wrong right now. The hub has run in session-login mode since 13:35:22 with no account in it: its own start warning says nobody holds admin, and no registration request reached it in seven hours, so the single open slot is still unclaimed. And `dead-guard-lint` is red at HEAD with six findings.

## a) FULLY DONE

| #  | Item                                                                                                                                                                                                                   | Proof                                                          |
| -- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | -------------------------------------------------------------- |
| 1  | Confirmed the pasted failure has one root and eleven dependents                                                                                                                                                        | `keepgoing.log:20828`, `:21109`, `:21142-29306` (scope item 1) |
| 2  | Overturned the inherited "seed the journal first" premise with live state                                                                                                                                              | state dir listing and unit at 08:2x (scope item 2)             |
| 3  | Measured the gap between lock and tip                                                                                                                                                                                  | scope item 3                                                   |
| 4  | Ran the failing test at the tip                                                                                                                                                                                        | scope item 4                                                   |
| 5  | Floated the input in a frozen worktree and caught the poisoned `narHash` before it reached the shared tree                                                                                                             | scope item 5                                                   |
| 6  | Toplevel eval green at the new lock, worktree and main tree                                                                                                                                                            | scope item 6                                                   |
| 7  | Built the root in the sandbox, whole checkPhase green                                                                                                                                                                  | scope item 7                                                   |
| 8  | Ported the lock atomically; daemon commit `cfb0fa272`                                                                                                                                                                  | scope item 8                                                   |
| 9  | Full toplevel build green at `cfb0fa272`                                                                                                                                                                               | scope item 9                                                   |
| 10 | rpi3-dns eval green at the new lock                                                                                                                                                                                    | scope item 10                                                  |
| 11 | Closed `docs/todo/upstream.md:488` and `docs/todo/pipeline.md:1300` with evidence (daemon commit `b6a064f19`); closed `docs/todo/pipeline.md:1294` this turn                                                           | rows read back at HEAD                                         |
| 12 | Corrected the routed docs: `docs/agents/nix-flakes.md:27`, `docs/services/media-atlas.md:43` and `:71`, `platforms/nixos/system/configuration.nix:780-784` (daemon commit `d15aa6d40`, `nix-instantiate --parse` rc 0) | scope item 12 of the morning log, `git grep` at HEAD           |
| 13 | TODO structure gate rc 0 at 10:44:22 (`OK: TODO queue/library structure clean`)                                                                                                                                        | `~/.cache/atlas-float/todo-gate.log`                           |
| 14 | Removed both throwaway worktrees, trashed the archive extraction and the GC root; logs kept                                                                                                                            | `git worktree list` shows none                                 |
| 15 | Observed: the fix is deployed and anchored (generation 1041, auth gate PASS twice, lock unchanged 39+ commits later)                                                                                                   | scope items 14 and 15                                          |

## b) PARTIALLY DONE

| # | Item                                                | What is missing                                                                                                                                                                                                                                  | Effort                                  |
| - | --------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ | --------------------------------------- |
| 1 | Lock-float proof                                    | covers `cfb0fa272` only; 39+ commits and two deploys landed since. The deploy logs are the proof for what runs                                                                                                                                   | S                                       |
| 2 | The hub session-login switch                        | live since 13:35:22, but no account exists: `nobody holds admin or super_admin` at 19:24:50 and no POST, `/login` or `/register` request from 13:30 to 20:50. Owner hands; row `docs/todo/services.md:1350`, moved to `[blocked:user]` this turn | S (owner)                               |
| 3 | Retired key file `/var/lib/media-atlas/hub-api-key` | delete after registration; I cannot even list the dir now                                                                                                                                                                                        | S (owner)                               |
| 4 | `docs/agents/nix-flakes.md:27`                      | two imprecise sentences from the morning fixed this turn; the mechanical guard does not exist                                                                                                                                                    | M, row in `docs/todo/pipeline.md`       |
| 5 | Rendered hub unit                                   | not read before the deploy (two failed evals of a non-existent `systemd.units.<name>.service.text`); read now from `/etc/systemd/system/media-atlas.service` only                                                                                | done                                    |
| 6 | Pre-deploy battery                                  | never run by me; the two successful deploys ran it with exit code 0                                                                                                                                                                              | S                                       |
| 7 | `dead-guard-lint`                                   | red at HEAD, 6 findings, reported not fixed                                                                                                                                                                                                      | S, row in `docs/todo/pipeline.md`       |
| 8 | media-atlas upstream                                | GitHub master is three pushes past the lock; none built                                                                                                                                                                                          | M, watch row in `docs/todo/upstream.md` |
| 9 | Formatter                                           | never run on my 4 Markdown and 1 Nix edits                                                                                                                                                                                                       | S                                       |

## c) NOT STARTED

- Nightly lanes on the new binary (02:00 poll, 03:00 UMAP, 04:00 lane join, 05:00 dump including `identity.db` once an account exists).
- Pocket ID login for the hub (`hub.auth.oidc.*`, row `docs/todo/services.md:1351`, owner gate).
- The commit that re-staled `docs/cli.md`, the origin of the poisoned `narHash`, the nil-pointer panic, the stale upstream flip-card: all four are rows now, none started.
- Classification of the other red CI workflows (I looked at one run).
- Attribution of the 10:27:47 guard trip.

## d) TOTALLY FUCKED UP

Self-review questions are answered inline; "forgot" is 5 and 6, "could have done better" is 2, 5 to 8 and 11, "did you lie" is 9 and 10.

1. **The hub's open slot is unclaimed seven hours after the flip (HIGH).** Live since 13:35:22 with `login=passkeys`; the hub warns `nobody holds admin or super_admin` at every start, the latest at 19:24:50, and no registration request reached it. Root cause: my 11:05 handoff said "register right after the switch", but the switch came two and a half hours later through another session's deploy, and nothing in the deploy or the post-deploy check enforces registration. Mitigation: the owner registers at `https://map.home.lan` (row `docs/todo/services.md:1350`); f.11 adds a check.
2. **I typed `rm -rf`.** The house rule is `trash`, the hook blocked it, and the turn died until the owner typed "resume".
3. **A poisoned lock was one command away from the shared tree (avoided).** The first `--refresh` float wrote a wrong `narHash`. Only the comparison against `nix flake prefetch` caught it. Origin unknown.
4. **A reachable panic on the live hub.** `GET /auth/oauth/pocket-id/begin` answered 500 through a recovered nil-pointer dereference at 19:01:28 on `atlas-36dadcb`.
5. **Forgot:** the rendered unit (guessed an attribute twice), the battery, the formatter, and a `question` to the owner about firing the deploy instead of a handoff paragraph.
6. **Forgot to validate a negative query.** My "no poisoned row" claim rested on a `LIKE` whose key format I never identified; the claim went into a routed doc in that form.
7. **Built in a storm.** I read the gate at 08:21 (cpu PSI some 65 %, load 117 to 141, another session's build running) and went ahead with evals, a package build and a 32-derivation build. The guard tripped at 10:27:47, two minutes after my keep-going ended; attribution not done.
8. **Slow.** About 2 h 45 min for a 4-line lock change; roughly 25 minutes went into store-path decoding side quests (two silent `nix hash convert` calls, a hand-rolled base32 formula that failed all three controls, `ls -t` on store dirs that carry mtime 1970) and a noisy unfiltered cache dump.
9. **Imprecise claims, two of them written down.** `docs/agents/nix-flakes.md:27` said "on GitHub hours before" (I only know it was on GitHub before the 09:05 float) and the unvalidated absence of item 6. Both fixed this turn. Not a deliberate lie, but a reader would have taken them for facts.
10. **One of my own claims is still inferred, not first-hand.** "Journal seed done since gen 979" (now in `configuration.nix:783` and `docs/services/media-atlas.md:43`) comes from the runbook's gen-979 entry plus the state dir, not from the journal file's creation.
11. **An inherited claim was false and I nearly inherited it.** The 07:48 report held the float behind a journal-seed flip-card contract; live state says the journal has been in service for weeks. I corrected two docs and the TODO row. "Registration is open with one slot" is the next inherited claim of that report and the runbook, and I have still not read it in code.
12. **Re-verification scorecard (question 12 of the self-review).** Re-verified and confirmed: "the fix is on master" (test ok, sandbox green). Re-verified and overturned: the flip-card premise, and "`--refresh` cures a poisoned `narHash`" (the first `--refresh` run poisoned, the second cured; the original doc line is annotated in place, a mechanical gate is queued, not built). Not re-verified: open registration; "since gen 979".
13. **Ghost systems and split brains (questions 7 and 10).** Found: the M11 switch sat in tree from 12-04 while production ran the API-key build (resolved by today's deploy); the OAuth begin route is mounted but panics without OIDC; the upstream `docs/deploy/flip-card.md` still reads as pending while the journal is live (a split brain between the upstream card and this repo's runbook, row queued). I created none and removed nothing useful; the stale seed-journal sentence was replaced, its flip-card pointer kept.
14. **Scope creep (question 8).** Yes: the fetcher-cache forensics and the CI classification went past the need. The check and the re-run were enough.

## e) WHAT WE SHOULD IMPROVE

| # | Pattern                                                                                                          | Impact                                                                                                                                                                                             | Fix                                                                                                                                                 |
| - | ---------------------------------------------------------------------------------------------------------------- | -------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | --------------------------------------------------------------------------------------------------------------------------------------------------- |
| 1 | `scripts/deploy.sh:866` runs a plain `nh os switch .`                                                            | a blocked deploy stops at the first failing derivation after building everything before it: the owner lost 1 h 09 min, then a separate 64-minute keep-going was needed to learn the root was alone | pass `--keep-going` to the build leg, or run `nix build --dry-run` first and print the count; pin with a fixture leg (f.5)                          |
| 2 | A hand lock float is trusted as written                                                                          | a wrong `narHash` in the shared lock kills every session's eval; it happened on 2026-11-27 and again today                                                                                         | `scripts/verify-lock-float.sh <input>` comparing the lock node with `nix flake prefetch --json --refresh`, plus a selftest (f.6)                    |
| 3 | Deploy-contract prose goes stale silently                                                                        | the "seed the journal first" comment held an owner question and a one-day hold on a fix that needed none                                                                                           | give such a sentence its generation and what a deploy flips; re-read it at every switch                                                             |
| 4 | Upstream regenerates `docs/cli.md`, then a later commit puts the stale file back                                 | deploys died for two days on a test-only defect                                                                                                                                                    | find the commit (f.7), then guard the regen in the daemon's commit gate                                                                             |
| 5 | An owner-coupled flip has no tripwire after the switch                                                           | the slot stayed open for seven hours                                                                                                                                                               | a post-deploy block that WARNs `hub slot unclaimed` while the running hub reports no admin (f.11)                                                   |
| 6 | Build-time lint checks only bind hand commits (the daemon commits `--no-verify`, CI cannot fetch private inputs) | `dead-guard-lint` can rot for days, as now                                                                                                                                                         | build the lint checks in a host timer or the pre-commit hook for eval-relevant diffs (f.4 fixes the current six)                                    |
| 7 | Agent habits that cost time today                                                                                | minutes per call                                                                                                                                                                                   | read nix JSON with python, run one known-positive control before any absence claim, never type `rm -r`, stop at the check that answers the question |

## f) Up to 50 things to do next (ranked)

Impact: Critical / High / Medium / Low. Effort: S (<30 min) / M (30 min to 2 h) / L (>2 h).

1. Register the owner passkey at `https://map.home.lan`; the slot is open since 13:35:22 (Critical, S, Security, owner). Row `docs/todo/services.md:1350`.
2. Delete `/var/lib/media-atlas/hub-api-key` after that (High, S, Security, owner). Same row.
3. media-atlas: make `GET /auth/oauth/pocket-id/begin` fail closed when OIDC is unconfigured instead of dereferencing nil (High, S, Bug, repo: media-atlas). Row in `docs/todo/upstream.md`.
4. Fix the six dead guards so `nix flake check` builds green: `_forgejo-scripts.nix:1238`, `:1243`, `:1464`, `memory-emergency-guard.nix:1199`, `monitor365.nix:1139`, `home.nix:748` (High, S, Quality). Row in `docs/todo/pipeline.md`.
5. deploy.sh: `--keep-going` or a dry-run count in the build leg, with a fixture leg (High, M, Quality). Row in `docs/todo/pipeline.md`.
6. Lock floats: the verify script and selftest (High, M, Quality). Row in `docs/todo/pipeline.md`.
7. media-atlas: name the commit that re-staled `docs/cli.md` between `f8fab3c` and `4741720`, then guard the regen (Medium, S, Bug, repo: media-atlas). Row in `docs/todo/upstream.md`.
8. media-atlas: GitHub master is at `efe260f`, three pushes past the lock; build `atlas-<rev>` when the next lock wave floats it (Medium, M, Watch). Row in `docs/todo/upstream.md`.
9. Tomorrow: read the first nightly runs on `atlas-36dadcb` (stamps 02:00, 03:00, 04:00; 05:00 dump) (Medium, S, Verification). Not harvested: gatus `MediaAtlas nightly stale` and the freshness rows already watch it.
10. Post-deploy check: WARN `hub slot unclaimed` while the running hub has no account (High, S, Quality). Row in `docs/todo/services.md`.
11. media-atlas: fill in and close `docs/deploy/flip-card.md`, which still reads as pending (Low, S, Documentation, repo: media-atlas). Row in `docs/todo/upstream.md`.
12. Run the formatter on my 5 edited files (Low, S, Quality). Not harvested: do it at the next touch of those files.
13. Root-cause the poisoned `narHash` (Low, M, Quality). Not harvested: the verify script removes the damage, a reproduction costs more than it saves until it recurs a third time.
14. The owner's 05:00 attempt has no deploy log; if it was `nix run .#deploy`, logging is broken (Medium, S, Bug). Not harvested until question g.2 is answered.
15. Carried from the 07:48 report, not re-checked by me: `crm-server` store path, PMA gate commits, kdump §26 until the next reboot. Existing rows own them; not harvested.
16. CI: the `go-structure-linter` tarball 404 and the private-input fetch failures (Medium, S, CI). The "Red-CI pair" row and plan v6 T02 own it; not harvested.
17. `TestEndpointsListingCoversEveryRouteGated` binds a fixed port (37081) and collided once on 12-04; it passed twice today (Low, S, Bug, repo: media-atlas). Not harvested.
18. `/tmp/atlas-head` is a prunable worktree in the media-atlas checkout and its Forgejo mirror was 23 commits behind GitHub this morning (Low, S, Cleanup). Notes only.
19. Prune `~/.cache/atlas-float/` once this report is consumed (Low, S, Cleanup). Mine.

## g) Questions I cannot answer myself

1. **The hub slot is open since 13:35:22 and no account exists. When will you register at `https://map.home.lan`?** I cannot: it needs your passkey in a browser. I read the journal and the request census; the state dir is unreadable for me now.
2. **Was your 05:00 attempt `nix run .#deploy` or a raw `nh os switch`?** No deploy log exists before 10:57 and the sudo journal has no command between 04:50 and 06:20 (the query has a working control). If it was the flake app, its logging failed and f.14 becomes a row; if it was raw nh, the battery and the boot-entry repair were bypassed.
3. **When a tree flips a live service's auth, should an agent fire the deploy with a heads-up, or always hand off?** I handed off at 11:05; another session deployed at 13:28 and the slot stayed open for seven hours. Your ruling sets the rule for the next session.

## Harvest record

- Queue rows minted: 0. The queue holds 3589 open rows against a cap of 3555 and this session closed no queue row, so the `[ready]` items below stay library rows marked `queue twin owed`.
- Library rows minted: `docs/todo/pipeline.md` three (f.4, f.5, f.6); `docs/todo/upstream.md` four (f.3, f.7, f.8, f.11); `docs/todo/services.md` one (f.10).
- Rows changed: `docs/todo/services.md:1350` moved from `[ready]` to `[blocked:user]` (f.1, f.2); `docs/todo/pipeline.md:1294` closed.
- Deliberately not harvested, with the reason in the item: f.9, f.12, f.13, f.14, f.15, f.16, f.17, f.18, f.19.

## Evidence paths

- `~/.cache/atlas-float/`: `lock-float.log`, `lock.after-first-update.lock`, `prefetch.out`, `lock-float-2.log`, `wt-eval.err`, `wt-eval.drvpath`, `atlas.drvpath`, `atlas-build.err`, `main-eval.drvpath`, `main-dryrun.log`, `keepgoing2.log`, `rpi3-eval.drvpath`, `todo-gate.log`, `dead-guard.out`, `dead-guard-2.out`
- Earlier enumeration: `~/.cache/deploy-unfree-fix/keepgoing.log`
- Deploys: `/var/log/systemnix-deploys/2026-12-06_13-28-14.log`, `2026-12-06_18-36-33.log`, and the nine refusals of the day
- Hub: `journalctl -u media-atlas.service --since "2026-12-06 13:00"`
- Commits: SystemNix `cfb0fa272` (lock), `b6a064f19` (rows), `d15aa6d40` (docs); media-atlas `36dadcbabeaf`
