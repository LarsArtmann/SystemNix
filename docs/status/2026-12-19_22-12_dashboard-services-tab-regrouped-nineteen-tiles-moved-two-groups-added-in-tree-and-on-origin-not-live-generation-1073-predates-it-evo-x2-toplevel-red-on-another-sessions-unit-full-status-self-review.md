# The Services tab of the dashboard is regrouped in tree and on origin (nineteen tiles moved, Marketing and Career & CRM added, Review Tools dissolved) and proven on the last green base plus the change, and on the host's assertions at HEAD, all but one that belongs to another session's unit; it is not live: generation 1073 was built from a tree of 09:03, and the evo-x2 toplevel fails at HEAD on that one assertion (full status and self-review, 2026-12-19 22:12)

**Created:** 2026-12-19 22:12 CET, by the agent session that executed the regroup (16:24 to 22:12). Basis: this session's own work and what it read on the way. The rest of the project was not researched (the owner's constraint for this report).

**Scope.** This report covers one session: the owner's ruling to regroup the Services tab of `dash.home.lan`, the follow-up "improve the grouping", and the verification of both. The state is that of 2026-12-19 22:12. The last evaluation ran on `6518f81a7`; HEAD was `e78be1f7d` when this was written. **Verified here, each by a command of this session:**

1. **Before and after the change.** The registry mapping of evo-x2 (`nix eval --json .#nixosConfigurations.evo-x2.config.services.integration --apply …`) in a detached worktree at `810dd99ae`, before and after the patch (`~/.cache/dashboard-regroup/integration-before.json`, `integration-after.json`): 95 entries, 53 with a tile before and after, 19 with another group after.
2. **What the tab will show.** The `services.json` that the evo-x2 configuration renders, read through a reference derivation that takes the unit's `restartTriggers` as its input: at `810dd99ae` plus the patch `/nix/store/6q0bqfqizffc4gf7j9b6qj72i9skz635-services.json` (twelve groups, 57 tiles); at `328c8d9b3` in a clean worktree `/nix/store/1gxbamr4na5x8zzjplqks7aqwvz2az7a-services.json` (58 tiles; the one difference is the `Paperless Facts` tile of another session, in Finance).
3. **The whole toplevel on base plus change.** Worktree at `810dd99ae` plus `regroup.patch` (21 files): `nix eval --raw .#nixosConfigurations.evo-x2.config.system.build.toplevel.drvPath` rc 0, `/nix/store/jb5c03plhdxwvpyfx0nl82xad0sbh915-nixos-system-evo-x2-27.05.20261216.23bf328.drv`; `config.assertions` filtered to the failed ones is an empty list, rc 0. The toplevels of kaby, broadwell and rpi3-dns evaluate on the same tree (rc 0 each).
4. **At HEAD `6518f81a7`** (clean worktree, 21:47 to 22:01, load 150 to 250): `config.assertions` has exactly one failed assertion, `io-tier-coverage-audit: boot-gated unit(s) without an IO tier: paperless-facts`, and the toplevel evaluation fails on it (rc 1). Every other assertion of the host passes there, the dashboard's and the integration registry's among them. The 54 registry tiles (`services.papdashboard.extraTiles`, read at `0de6935a5`) sit in exactly the twelve declared groups, and no group carries a tile name twice.
5. **Earlier readings of the same tree.** At `5a7509e` (the deploy attempt of 19:03, refused in pre-deploy §11 after 201 s) and at `0de6935a5` (19:20) the toplevel failed one step earlier: `modules/nixos/services/paperless-facts.nix:68` reads `cfg.user`, "attribute 'user' missing". That is gone at `6518f81a7`; the assertion of item 4 is the next defect of the same module.
6. **Checks built in the worktrees.** `checks.x86_64-linux.knowledge-graph`, `integration-registry` and `statix`: rc 0 at base plus change and at `328c8d9b3`. `deadnix`: rc 1 at both, on `modules/nixos/services/home-assistant-television.nix:43` (unused binding `stateDir`; the file is another session's and still carries it at `e78be1f7d`).
7. **Negative leg.** The pin in `tests/test-knowledge-graph.nix` put back to `Development`: `checks.knowledge-graph` fails with `FAIL dashboard-tile: … under Utilities`. Restored, the file is `cmp`-identical to the committed one.
8. **Formatter.** `nix fmt --fail-on-change` on the 20 changed Nix files without `ai-meter.nix`: 0 changed, rc 0. In `ai-meter.nix` the pinned formatter also wants two blocks that this change does not touch (lines 959 to 1012); that reformat was put back by hand and the file's diff is one line. `dprint check` rc 0 on the six runbooks and on `docs/todo/services.md`; `CHANGELOG.md` is outside dprint's scope (rc 14).
9. **Live reads at 21:47.** `/run/current-system` equals `/nix/var/nix/profiles/system-1073-link`, built 18:50:03. The live `/etc/papdashboard/services.json` holds twelve groups and 57 tiles in the old order (`Infrastructure, Sync & Backup, Media, Development, AI, Monitoring, Productivity, Review Tools, Services, Finance, Files, Utilities`). Deploy logs of 19:02, 19:03, 21:22 and 21:33: exit 12, 1, 12, 12.
10. **On origin.** `994729ca4`, `7184f4383`, `f4c1bfa08`, `c00bc17b6`, `766f6d9b1`, `19159c728` and `6f1064215` are ancestors of the remote tip (`git ls-remote origin refs/heads/master` = `e78be1f7d`, 22:11; 0 unpushed commits).
11. **TODO gate** at 18:2x: rc 0, "OK: TODO queue/library structure clean", with 132 queue/library drift WARNs and 186 unharvested reports before this one.

**Not verified here.** No deploy was run by this session, and the page `dash.home.lan` was not opened: what the tab shows today is read from the file the running generation carries, and what it will show from the rendered file, never from a browser. The host's eval-time audits have run over this change on base plus change (item 3), not on HEAD, whose toplevel does not evaluate (item 4). `nix flake check --no-build --all-systems`, the pre-commit walk, never ran over this change: the daemon committed it with `--no-verify`. The other hosts' derivations were not compared before and after the change; they evaluate with it (item 3). Gatus' page and its groups were not read. The GitHub workflows and the failed units come from the session probe at 16:24 and were not read again. The four deploy logs were read by their last lines and their FAIL lines, not diagnosed.

## What the change is

The tile's group is `services.integration.<name>.homepage.group`, one string in the service's module. Nineteen modules changed that one line, three of them adding the key (`994729ca4`, 17:31:59, twenty files with `papdashboard.nix`); `dashboard.groups` in `modules/nixos/services/papdashboard.nix` lists all twelve groups in display order, and `Review Tools` is gone from it. The order of the groups is the old one, with the two new groups after Productivity.

| Tile                  | Before                  | After         |
| --------------------- | ----------------------- | ------------- |
| ai-meter              | Services (no group set) | AI            |
| Hermes                | Infrastructure          | AI            |
| EMEET PIXY            | Infrastructure          | Media         |
| GeoMetrikks           | Infrastructure          | Monitoring    |
| Home Assistant        | Services (no group set) | Monitoring    |
| systemd-graph         | Review Tools            | Monitoring    |
| systemd-timer-monitor | Review Tools            | Monitoring    |
| Kith CRM              | Productivity            | Career & CRM  |
| CV                    | Development             | Career & CRM  |
| CV Agent              | Development             | Career & CRM  |
| OpenSEO               | Productivity            | Marketing     |
| Storbi                | Productivity            | Finance       |
| File Renamer          | Productivity            | Files         |
| Paperless             | Productivity            | Files         |
| Knowledge Graph       | Development             | Utilities     |
| mr-sync               | Development             | Sync & Backup |
| pim-sync              | Services (no group set) | Sync & Backup |
| Taskwarrior           | Productivity            | Sync & Backup |
| Project Discovery     | Services (no group set) | Development   |

The result, as the rendered file holds it (moved tiles in bold):

| Group              | Tiles                                                                                                                                      |
| ------------------ | ------------------------------------------------------------------------------------------------------------------------------------------ |
| Infrastructure (5) | Caddy, PostgreSQL, Redis, DNS Blocker, Pocket ID                                                                                           |
| Sync & Backup (6)  | Browser History, DiscordSync, InboxClean, **mr-sync**, **pim-sync**, **Taskwarrior**                                                       |
| Media (5)          | AudibleSync, **EMEET PIXY**, Immich, MediaAtlas, Miniflux                                                                                  |
| Development (7)    | Architecture Catalog, Forgejo, Hydra, index, nextd, Overview, **Project Discovery**                                                        |
| AI (7)             | **ai-meter**, Crush Daily, **Hermes**, llama.cpp Chat, llama.cpp RAG, Quotaboard, tq Agent Pool                                            |
| Monitoring (10)    | Node Exporter, Gatus, **GeoMetrikks**, health, **Home Assistant**, Monitor365, Parca, SigNoz, **systemd-graph**, **systemd-timer-monitor** |
| Productivity (3)   | Reports, SearXNG, Summit Planner                                                                                                           |
| Career & CRM (3)   | **Kith CRM**, **CV**, **CV Agent**                                                                                                         |
| Marketing (1)      | **OpenSEO**                                                                                                                                |
| Finance (5)        | Bank Sync, Invoices, Hauptbuch, **Storbi**, Timesheets                                                                                     |
| Files (3)          | **File Renamer**, OpenCloud, **Paperless**                                                                                                 |
| Utilities (2)      | **Knowledge Graph**, Tracking Papers                                                                                                       |

Before, Productivity held nine tiles, Development ten, and the default group four. `Review Tools` held two. The Gatus `checks[].group` values were not changed: a Gatus endpoint keeps its history under its group and name, and Gatus is a second taxonomy (question 1).

## What was forgotten, what could have been better, what can still improve

**Forgotten in this session**

- I called the change proven without evaluating the evo-x2 toplevel. I had the rendered file and three checks; the toplevel, the thing a deploy builds and the only evaluation that runs every audit and assertion of the host, came at 21:31 on base plus change. On HEAD it fails, and I did not know that when I wrote "the evo-x2 build's rendered `services.json`" into the CHANGELOG and into my answer: there is no evo-x2 build at HEAD. The wording is corrected with this report; the proof gap is closed as far as another session's defect allows.
- I did not say which generation the host runs, nor that the change cannot go live yet. "In tree" was true and said; "and the next deploy cannot carry it" was not.
- The first CHANGELOG version said 61 tiles. The render has 57. I had added the numbers in my head. Corrected at 17:56 (`2602aa06e`).
- I read a reference file out of three of the same name and took HEAD's render for byte-identical to the verified one. HEAD's has one more tile. A count caught it before the answer did.
- A status read a second time (`echo rc=$?` after another `echo`) said rc 0 for a failed `deadnix` build. The log said otherwise.
- Twenty edits were refused because I had not viewed the file first.
- `nix fmt --fail-on-change` reformatted two blocks of `ai-meter.nix` that are not mine before I looked at what it had changed. Put back; it should have run on a copy.

**Could have been better**

- Order of proof: toplevel first (one evaluation says whether the host builds), then the render (says what it shows), then the targeted checks. I ran them backwards and the first never.
- A tile count, a store path and an exit status are each read from the command that produced them, once. Three rules of `AGENTS.md`, all met the hard way in two hours.
- The CHANGELOG entry went in before the proof was complete and was corrected twice. An entry written after the last verification needs one version.
- Nine heuristic commits carry this change (`994729ca4` to `6f1064215`), none with a message that names the work, and the hook saw none of them. I did not use the daemon-pause lease.

**Can still improve**

- The grouping itself: section e, items 1 to 3, and question 3 (two names, the order, Home Assistant's place).
- The proof on HEAD: complete once the paperless-facts unit has an IO tier (section d, item 1); then the toplevel evaluates and a deploy can carry the change.

## a) FULLY DONE

1. **The regroup is in tree and on origin.** Nineteen tiles in twelve groups, two groups added, `Review Tools` dissolved, the default group empty. Evidence: scope items 1, 2 and 10. The daemon committed it at 17:31:59 and 17:32:00 (`994729ca4`, `7184f4383`); the push of 19:06:26 carried it to origin.
2. **The test moved with its tile.** `tests/test-knowledge-graph.nix` pins the Knowledge Graph tile under Utilities, and the check fails when the pin is put back (scope item 7).
3. **Six runbook lines corrected, one runbook bullet added.** `docs/services/geometrikks.md` (also its icon name, which the module no longer carries), `openseo.md`, `knowledge-graph.md`, `cvagent.md`, `storbi.md`, `emeet-pixyd.md` (`f4c1bfa08`, `c00bc17b6`); three tables realigned with `dprint` (`766f6d9b1`, alignment only, word multisets compared). `docs/services/papdashboard.md` gained a bullet on the order of `groups[]` and on Gatus being a second taxonomy.
4. **A CHANGELOG entry** at the top of the list ("The dashboard's Services tab is regrouped …", `01c007170`, corrected in `2602aa06e` and `19159c728`); its wording is corrected once more with this report (the render is the configuration's, not a build's).
5. **The Gatus question is on file**: `docs/todo/services.md`, row "Gatus check groups: follow the 2026-12-19 dashboard regroup, or keep them" (`6f1064215`, 18:31:12).
6. **The proof**: scope items 1 to 8, and the verification worktrees are removed (the evidence stays under `~/.cache/dashboard-regroup/`, 520 KB).

## b) PARTIALLY DONE

1. **Live: no.** Generation 1073 was built at 18:50:03 from a worktree at `e8d652a84` (09:03), eight hours before the change; the live `services.json` shows the old grouping. What remains: one deploy of evo-x2 from a tree at or after `7184f4383`, then a read of the tab in a browser. Blocked by section d, item 1.
2. **Proven on HEAD: all but the toplevel.** Every assertion of the host passes at `6518f81a7` except one that belongs to another session's unit (scope item 4). The eval-time audits of the whole host have not run over this change on HEAD; they ran on base plus change (scope item 3).
3. **The hook never ran over this change.** Done by hand instead: parse of the 21 files, the pinned formatter, statix, deadnix, three checks. Not done: the full `nix flake check --no-build --all-systems` and gitleaks (the diff changes strings in existing attrsets and adds no file).
4. **Four names are mine, not confirmed**: `Career & CRM`; `Monitoring` and not "Monitoring & Logging"; Home Assistant under Monitoring; the old order of the groups kept (question 3).
5. **Gatus keeps its own groups**, so its page still shows `Review Tools` (question 1).

## c) NOT STARTED

1. The deploy and the read of the tab in a browser (b, item 1).
2. An eval-time gate on the group name of a tile (e, item 1).
3. A warning for tiles that fall into the default group (e, item 2).
4. A generated table of groups and tiles in the runbook (e, item 1).
5. A rename of Monitoring, a new order of the groups, Gatus' groups: all wait on question 1 and question 3.
6. Nothing else of the dashboard was touched: descriptions, icons, the tile-logo decision of 2026-10-17.

## d) TOTALLY FUCKED UP

1. **evo-x2 cannot be built from any current tree.** At `6518f81a7` the toplevel fails on `io-tier-coverage-audit: boot-gated unit(s) without an IO tier: paperless-facts`; at 19:03 and 19:20 it failed one step earlier in the same module (`cfg.user`, scope item 5). Every deploy of evo-x2 from a tree after 13:54 is refused until that unit has an `ioTier.*` fragment in its serviceConfig or a row in `services.io-tier-coverage-audit.allow` with a justification. The module is another session's and changes by the hour (its last commit `0602b9b87`, 22:15:19, after the evaluation of scope item 4). Nothing landed today after 09:03 is live on evo-x2: this regroup is one of many waiting. No todo row names the module by name.
2. **Four deploys since 18:24 brought no current tree live**: the 18:36 deploy is the one that built generation 1073 at 18:50:03, from a tree of 09:03 (by its times), and ended exit 3 after 1373 s (226 PASS, 6 FAIL, 6 SKIP, 17 WARN, 2 STORM-SUSPECT); 19:03 was refused in pre-deploy §11 (exit 1, the `cfg.user` error); 21:22 and 21:33 were refused by the entry gates (exit 12 after 3 s and 1 s). The six failed checks of 18:36, read from the log and not diagnosed: DNS Blocker (`/health` 503 on `:9090`), the llama-chat router (`/v1/models` unreachable), paperless-gpt (`:8106` not loopback-only), Health Hub (`/readyz` 503), the service sanity journal (`buildcache-gc.service` 2500 lines a minute), Hydra (three jobsets whose last evaluation failed).
3. **`checks.deadnix` is red**: unused binding `stateDir` at `modules/nixos/services/home-assistant-television.nix:43`. It fails `nix flake check` for every session. Not this change's file.
4. **Read at 16:24 and not again**: three failed units (`catalog-inventory-sync`, `inboxclean-sync`, `service-health-check`), five of eight GitHub workflows red, the tq read model trailing the journal by 30,098 facts.
5. **The box was at load 150 to 250 from 21:45**: one toplevel evaluation took 7 to 14 minutes; three deploys were in flight at 21:47. Not investigated.
6. **My own errors**: listed under "Forgotten in this session" and "Could have been better". None reached a runbook or the tree; one (the "build" wording) reached the CHANGELOG and is corrected with this report.

## e) WHAT WE SHOULD IMPROVE

1. **The grouping has no one place.** A tile's group is a string in its service module (53 tiles; 63 service modules name `homepage`), the twelve headings are a list in `papdashboard.nix`, and the whole is visible only through an evaluation. The owner found nineteen misplacements by reading the page; a review from the tree is not possible; a forgotten group opens a thirteenth section (four tiles sat in the default one), and a typo would open another. Fix: an eval-time assertion that every `homepage.group` names a group of `dashboard.groups` (the tile-icon form of 2026-10-17 is the model); a WARN for a tile that falls into the default group; a generated table (group, tiles) written into `docs/services/papdashboard.md` by a check with a drift gate, the way `registry-matrix` writes the Service Matrix of `docs/agents/integration-registry.md`. One afternoon. Negative legs in `scripts/negative-test-lints.sh`.
2. **Two taxonomies with one vocabulary.** Gatus check groups and dashboard tile groups are maintained separately and now disagree: Gatus still shows `Review Tools`; the twelve checks of CV sit under Productivity while its tile left it. Fix: decide (question 1), then derive one from the other or write the split down where both are authored.
3. **Runbooks restate the group of a tile.** Six lines drifted within minutes. Fix: a runbook links its tile to the registry entry and names no group; the generated table of item 1 is the one place.
4. **The hook is skipped for everything the daemon commits.** This change has nine heuristic commits, no message of its own, and met neither gitleaks nor the lint legs nor the walk. Fix: use the daemon-pause lease for an owner-requested change, and the helper script `AGENTS.md` names as missing.
5. **The pinned formatter rewrites what is not yours.** `nix fmt --fail-on-change` on a touched file reformats unrelated blocks (`ai-meter.nix` 959 to 1012). Fix: run it on a copy first, as `dprint` is run here, or make the tree canonical once in a quiet hour.
6. **"What will the dashboard show" has no one command.** It took a mapping evaluation, a look at the module's fold and a reference derivation with a context-carrying attribute; a plain store path in a builder is not an input (the reference built and the file did not), and `nix-store --realise` of the output path answered that no substituter can build it (seen once, on this nix). Fix: item 1's generated table, or a flake app that prints it.

## f) Things to get done next

Ranked by impact; effort is S (under an hour), M (an afternoon), L (more). Twenty-two items: the list is not padded to fifty, and what is already queued is named as such.

1. Deploy evo-x2 from a tree at or after `7184f4383` and read the Services tab in a browser: twelve groups, no `Review Tools`, no `Services`. Impact: the owner's request becomes visible. Effort S. Dashboard. Blocked by item 2.
2. Make evo-x2 buildable again: an IO tier or an allowlist row for `paperless-facts`, then `nix eval --raw .#nixosConfigurations.evo-x2.config.system.build.toplevel.drvPath` rc 0 from a clean worktree. Impact: unblocks every deploy of the day. Effort S. Its session; else whoever deploys next.
3. Decide the Gatus check groups (row of 18:31 in `docs/todo/services.md`, question 1). Impact: one vocabulary or a documented split. Effort: one answer, then S to M. Owner.
4. Eval gate on the group name, warning for the default group, generated table (e, item 1). Impact: no thirteenth group, no misplacement without a failing check, the whole tab readable from a file. Effort M. Dashboard.
5. Names and order (question 3). Impact: the tab reads as the owner wants it. Effort S after the answer. Owner, then dashboard.
6. Remove the unused binding `stateDir` in `home-assistant-television.nix:43` so `checks.deadnix` and `nix flake check` are green again. Impact: the hook's walk loses one red. Effort: one line. Its session.
7. Runbooks name no group (e, item 3), once item 4's table exists. Effort S. Documentation.
8. Give the three tiles of the default group (`dash`, `problems`, `tq`) an explicit group or a documented default, so that the warning of item 4 is clean from its first run. Effort S. Decision of the owner.
9. The six failed checks of the 18:36 deploy (d, item 2), each in its own domain: DNS Blocker 503, llama-chat router unreachable, paperless-gpt on `:8106` not loopback-only, Health Hub 503, `buildcache-gc` 2500 lines a minute, three Hydra jobsets. I did not check which are queued.
10. `catalog-inventory-sync`, `inboxclean-sync`, `service-health-check`: failed at 16:24; rows exist in the libraries.
11. Five of eight GitHub workflows red (16:24). Rows about the workflows exist in `docs/todo/pipeline.md`; whether each red one is covered was not checked.
12. The TODO gate's 132 queue/library drifts and 186 unharvested reports (18:2x). Rows exist.
13. The daemon-pause lease helper for a commit with its own message (e, item 4). Pipeline. `AGENTS.md` records that the repository has none.
14. A quiet-hour canonicalization of the files the pinned formatter wants to rewrite (`ai-meter.nix`; two runbook tables were not canonical before today). Effort S each. Whoever meets the file next.
15. Ninety-three worktrees were listed at 19:04, most of them under `~/.cache`; two were mine and are removed. Which of the others are stale was not read, and no prune row was found by name: a prune needs that inventory first.
16. The load of 150 to 250 at 21:45 with three deploys in flight: the stability library owns it.
17. The IO tier audit's message says "on the QLC"; the root disk is TLC (`AGENTS.md`, 2026-12-10). One word, with the relabel that is under way.
18. A read of the tab in a browser as a step of the deploy's verification, the way a Gatus check reads its rows (a screenshot is the proof of a UI claim). Effort S. Dashboard. Part of item 1.
19. A second look at Home Assistant's place (Monitoring today) once the owner has seen the tab. Part of item 5.
20. A second look at Productivity (three tiles left: Reports, SearXNG, Summit Planner): fold it into Utilities, or keep it. Part of item 5.
21. The evidence directory `~/.cache/dashboard-regroup/` once item 1 is done: `trash` it. Effort: one command. Mine, after the deploy.
22. This report's four questions to the owner (section g) answered; until then items 3, 5 and 8 wait.

**Harvest of this list.** HARVESTED into `docs/todo/services.md` (library only; no queue row, the queue takes `[ready]` one-liners and these wait on a deploy or an answer): item 1 as `[blocked:deploy]` "Deploy and live-verify the dashboard regroup"; item 2 as `[watch]` "Make evo-x2 buildable from a current tree again"; item 4 as `[decision]` "Tile groups: an eval gate on the group name, a warning for the default group and a generated table"; item 6 as `[watch]` "Remove the unused binding `stateDir`" (its file is another session's). Each row cites this report. Item 3 has its row since 18:31. NOT HARVESTED, on purpose: item 5, 8, 19 and 20 are question 3 and wait for the answer; item 7 waits for item 4's table; items 9 to 16 belong to other domains (rows exist for 10 and 12; 9, 11, 13 and 14 were not checked row by row; 15 needs an inventory before it is a row); item 17 is one word of a relabel under way; item 21 is mine and done after the deploy; items 18 and 22 are parts of other items.

## g) Questions I cannot answer myself

1. **Gatus' check groups.** The dashboard no longer has `Review Tools`; Gatus still shows it, and CV's checks sit under Productivity while its tile is in Career & CRM. Shall the Gatus groups follow the dashboard's twelve (each check moves under its `(group, name)`, which makes it a new row in Gatus' history), or keep their own order as a second taxonomy?
2. **The deploy.** evo-x2 cannot be built from any current tree until `paperless-facts` has an IO tier, in a module another session is working on. Shall I add that tier (or its allowlist row) and deploy evo-x2 myself as soon as the toplevel evaluates, or leave both to that session and to the next deploy of anyone?
3. **Four choices I made.** `Career & CRM` as the name; `Monitoring` and not "Monitoring & Logging"; Home Assistant under Monitoring; the old order of the twelve groups kept, the two new ones after Productivity. Keep them, or tell me what to change?

**Live state at 22:12.** HEAD `e78be1f7d` equals the remote tip (`git ls-remote`), so the regroup is on origin. evo-x2 runs generation 1073 (built 18:50:03 from `e8d652a84`), profile and running system equal, with the old grouping in `/etc/papdashboard/services.json`. No deploy of a current tree succeeded today after 09:03; the last two attempts (21:22, 21:33) were refused by the entry gates. Load 250 at 21:55. `.tq/` holds `daemon-pause.deadman1`, another session's. Nothing of this session is uncommitted in the tree; the daemon will commit this report, its README entry, the four library rows and the CHANGELOG wording.
