# The data-mesh intake, fourth report: full status after the manager stretch — what was forgotten and is read now, the four services stable for three hours and a quarter, both sites the forced deploy's battery failed answer again, the register is empty on both sides, thirty-nine next steps, three questions

**Scope:** the owner's prompt of 2027-01-02 03:40 CET ("GET EVERYTHING THAT MATTERS DONE! You are the manager, not the worker"; subagents on z.ai only; one item, its verification commands and a five-line report each; at most three at once) and the prompt of 07:00 (a full status with sections a to g, then wait). This report covers this session's run from 2027-01-02 03:40 to 2027-01-02_07-12 and what the session noticed; nothing else was researched. Written at 2027-01-02_07-12 CET on `c8a4e050b`, after `date`, `git rev-parse HEAD` and `git status --short` (clean). The third report of 06:34 holds the evidence lines of the same stretch ([third](./2027-01-02_06-34_data-mesh-intake-third-report-four-services-live-since-generation-1111-vm-tests-green-by-the-stores-own-record-hook-stops-early-auth-gateway-3xx-verdict-docs-say-live-upstream-document-line-full-status-a-to-g-self-review.md)); this one adds the forgotten reads, the honest list, the next list and the questions.

## a) FULLY DONE

1. **The four services are live and stable.** Live since 2027-01-02 03:46 CET through another session's forced deploy (generation `system-1111`, the system built from `627a28e62`, the services commit `92d59a071` in it). Read at 07:04, three hours and a quarter after the switch: all four `active (running)`, `NRestarts` 0 on each, memory 24 MB (gmbhg), 16 MB (contract-automation), 125 MB (legal-graph), 14 MB (ksef-sandbox) against ceilings of 256 MiB, 1 GiB, 1 GiB and 256 MiB; no line with a warning, an error or a failure in any of the four journals since 03:45; every health path 200 when last probed (06:41); the register's first backup on the pool; the boot anchor holding (running system = profile = 1111).
2. **The two sites that deploy's battery failed newly answer again.** `banksync.home.lan/` 200 and `knowledge.home.lan/` 200 at 07:04: failures of the storm hour, not of this task's change (d) 7).
3. **The register is empty on both sides, by design or by state.** The live register (`/var/lib/gmbhg/gmbhg.db`) answers an empty company list, and the owner's own prototype store `~/projects/GmbH/data/gmbhg.db` holds zero rows in `companies` too (read-only): nothing was left behind by the service form.
4. **The four VM tests on the landed bytes:** green by the store's record (valid outputs at master's tip, runs ending 2027-01-01; a VM test's build is its run).
5. **The pre-commit hook stops before the flake check when a cheap leg failed:** `229941a33`, the daemon's unwalked commit amended under the lease through the hook; proven in a throwaway clone on the mechanism (d) 11).
6. **The battery's auth-gateway probe judges a 3xx by the backend's own answer:** `e4c46df6d`; 12 of 12 fixture checks; both pinning flake checks green; the live call prints PASS for `legal-graph`.
7. **Documents:** the four FEATURES rows, the CHANGELOG line, the four runbooks and the glossary say live (`doc-counts` and `features-drift` green); the upstream todo row names the fourth local commit; one memory bullet in AGENTS.md; the third report with its README row; `bash scripts/check-doc-links.sh` OK.
8. **The upstream document line:** GBCA `ed7af6e9` on `93e7246`, local, on no remote, build and suite green (the parent's own run).
9. **Eight subagents, one item each:** glossary (glm-5.3-flash), GBCA document line (glm-5.4), hook early stop, first VM test, 3xx verdict, FEATURES rows, runbook headers, CHANGELOG line; each report checked by a parent reading before it counted.
10. **Scratch:** two finished worktrees removed, the subagents' `/tmp` scratch and the throwaway clone trashed, no lease marker left, no unit of the session alive.

## b) PARTIALLY DONE

- **The mesh claim, one reading short:** the nine Gatus checks of the four services are declared and every path they request answered the demanded body; the monitor's own rows were not read (its API answers 401 on loopback, its directory is unreadable for the user).
- **The upstream fixes are local commits only** (ksef-sandbox `8f40992`; GBCA `93e7246`, `ed7af6e9`): the SystemNix lock still builds `fe338df` and `da772ed`, so two listeners stay wildcard behind the firewall and the address filter, and the ksef unit keeps its exit-status allowance.
- **The hook's early stop is proven on the mechanism, not on the intended leg:** in the clone the walk stopped at the nix-import-lint PATH leg; statix did not flag the sample line.
- **Live use of the services, beyond health:** gmbhg — no account made, no authenticated call (the signing key is installed: the activation's `adding rendered secret: gmbhg-env`); contract-automation — no calculation through `contracts.<domain>`; legal-graph — health, ready and one search, no latency reading; ksef-sandbox — `/health` only.
- **The generated documents were not regenerated for the four:** the Service Matrix of [docs/agents/integration-registry.md](../agents/integration-registry.md) ("generated — do not hand-edit", 119 table lines, none of the four) and the root README's "387 health checks" (the four add nine).
- **Report 3's follow-ups were not harvested into the todo libraries at authoring time** (the standing rule); f) lists them, none is landed yet. No queue row of this task exists in `TODO_LIST.md` (one library row waits on the owner: [docs/todo/services.md](../todo/services.md), the two doors).

## c) NOT STARTED

- A restore drill of the register's first copy (mode 0600 of `gmbhg`: the parent's copy was refused).
- The lock float of the two inputs after the owner's push, and what follows it (f) 7 to 12).
- An off-box probe that ports 8133 and 8135 are unreachable from the LAN (the VM tests prove the rule in a guest; no live read from another machine).
- Hydra's record of the four VM outputs (who built them).
- A 24-hour reading of the four units and the second backup.

## d) TOTALLY FUCKED UP (what was forgotten, what was worse than it needed to be)

1. **The store-record probe was wrong twice** (`.outputs[0]` on a set; no `registrationTime` on this nix) and said "not built" four times while four outputs were valid; four VM builds under a storm were one dispatch away.
2. **The hook edit went into the main tree** because the brief did not name the worktree; the daemon committed it ten minutes later with no hook walk; the amend under the lease repaired it only because the commit was still the unpushed HEAD.
3. **The first VM "PASS in 22 seconds" was reported without a question** by the subagent and nearly accepted by the parent; the duration gave it away.
4. **The parent's verification script had three defects of its own:** a missing closing quote, the vHost name `contract-automation.home.lan` where the site is `contracts.home.lan`, and `ActiveEnterTimestamp` read for a oneshot.
5. **A memory bullet overclaimed in its first version** ("the runs of 16:18 to 16:34" for outputs whose logs end on 2027-01-01); corrected within the hour.
6. **The first restore attempt printed `integrity: ok`** from an empty scratch file after the copy had failed; the same output held the refusal.
7. **Forgotten, read now:** when the forced deploy's battery printed two NEW failures, report 3 wrote "other sessions' services" without one probe. Both answer 200 at 07:04; the statement stood on names, not on a reading.
8. **Forgotten, read now:** report 3 carried no memory reading of the four units. A services intake under a storm without one is half a verification; they sit far under their ceilings.
9. **Forgotten, found now:** two generated documents do not know the four services (the Service Matrix; the README's check count), and nothing in the tree's gates made that visible.
10. **Forgotten, found now:** report 3's follow-ups were not harvested at authoring time.
11. **Forgotten, found now:** the hook proof's failing leg was not the one the brief intended; the mechanism is proven, the statix leg is not.
12. **Calls burned on a closed door:** four attempts to read the monitor (API, database, process environment, unit file) after the first 401 had answered the question.
13. **The upstream todo row's title says "three fixes"; four exist.**
14. **Two reports where one would have done:** the owner's pattern (work, then "full status, then wait") is known; report 3 was written an hour before this prompt and most of it stands here again.

## e) WHAT WE SHOULD IMPROVE

1. **A door for the monitor's rows** for an agent session: per-endpoint success exported into the Prometheus textfile directory, or the statuses served on loopback by the alert relay.
2. **The register's backup judges its own copy** (`PRAGMA integrity_check` as the service user before the copy counts as written; a fixture leg; a restore leg in the VM test), so the drill has an owner.
3. **The probe's `200 | 301 | 302 | 303` case** should compare with the backend as 4xx and the other 3xx do now.
4. **The generated documents regenerate behind a check or a documented command** (the Service Matrix, the README counts), so an intake cannot skip them silently.
5. **The subagent brief, as a template:** name the tree (worktree for gates and hooks, main tree for documents); name the leg a negative proof must trip; say that an instant result is a question; demand the failing leg's own line.
6. **A manager's close-out checklist** — probe the deploy's new failures for one's own change; read memory; regenerate the generated documents; harvest the follow-ups; name the long-run watch. This report's d) 7 to 11 is that checklist, learned.
7. **The daemon's sweep of a subagent's edit** is now a written rule (AGENTS.md): gates and hooks in a worktree, documents alone in the main tree.

## f) Up to 50 things to get done next (thirty-nine; the owner's first)

**The owner (1 to 6)**
1. Rule on the push of the three upstream commits (g5; question 1).
2. Rule on the register's door ([docs/todo/services.md](../todo/services.md), the row "two doors"; question 3).
3. Rule on the exchange-rate fallback: log line and document line, or a refused request (g3).
4. Rule on GBCA's default listener becoming `localhost` with `93e7246` (g4).
5. Decide the restore drill: by hand once (the runbook's Restore step), or by the unit (e) 2).
6. One read of the nine checks in the Gatus page and of the four tiles on the dashboard; the first account in gmbhg and one authenticated call.

**After the push (7 to 12)**
7. Float `ksef-sandbox` and `german-business-contract-automation` in a detached worktree, byte-identical lock in the main tree.
8. Re-prove `ksef-sandbox-bin`, `contract-automation-bin` and the four VM tests on the new lock.
9. ksef-sandbox: bind loopback through `-host`; drop `SuccessExitStatus = [ 1 ]`; flip the deliberate failure of the `-bin` check.
10. GBCA: `server.host: 127.0.0.1` in the unit; keep or drop `loopbackOnlyTcpPort` with a stated reason.
11. Deploy from a frozen worktree when the gates allow; read the first run of both units and the battery.
12. Close the upstream row.

**Small and ready (13 to 24)**
13. Regenerate the Service Matrix of the registry document (119 table lines; the four missing).
14. Re-derive the README's Gatus check count and the Gatus figure of `docs/DOMAIN_LANGUAGE.md` with the documented command.
15. Prove the hook's early stop on a real statix finding (one leg in a throwaway clone).
16. The probe's 301 to 303 case compares with the backend (three lines, two fixture legs).
17. `gmbhg-backup`: the integrity check, its fixture leg, the restore leg in the VM test.
18. The agent-readable export of the monitor's results (e) 1).
19. One line in [docs/services/legal-graph.md](../services/legal-graph.md): the battery prints PASS for the root redirect since `e4c46df6d`.
20. The upstream row's title: three fixes, four.
21. FEATURES.md's Updated stamp (it still says 2026-12-20).
22. Land the follow-ups of reports 3 and 4 as library rows (at most three new; the queue pairing where a row is ready).
23. Live use, read-only: one calculation through `contracts.<domain>`; the ksef auth challenge; three timed searches on legal-graph.
24. An off-box probe of ports 8133 and 8135 from broadwell.

**Upstream, after the owner's word (25 to 30)**
25. ksef-sandbox: a test for the `-host` flag and the clean stop (the packages have none).
26. GBCA: the `/api/document` preview and download paths name the fallback too, or say that they fetch no rate.
27. GBCA: the twelve regenerated `_templ.go` files — commit them, ignore them, or generate them in the build.
28. GBCA: one end-to-end run on the ECB-reachable path when the bank answers (today only the goldens prove the unchanged wording).
29. GmbH: nothing pending from this task.
30. legal-graph-ai-system: nothing pending from this task.

**Watches (31 to 36)**
31. After 24 hours: states, restarts, memory and journals of the four units.
32. The second backup (Sun 2027-01-03 03:35:39) and its freshness metric.
33. legal-graph's index time at its next restart (41 s at the first).
34. The next deploy's battery: the PASS line for legal-graph's redirect.
35. The next lock wave: the four inputs follow identity (the lock audit).
36. The four services under the next guard storm (none restarted in this one).

**Close-out (37 to 39)**
37. Trash `~/.cache/datamesh-intake/` (two worktrees, scratch, evaluation outputs) when the task closes.
38. Archive reports 1 to 3 into the manifest when the cadence demands it.
39. Record the verdict on the queue's task record if one exists (none found in `TODO_LIST.md`).

## g) Three questions this session cannot answer itself

1. **May the three upstream commits be pushed** — ksef-sandbox `8f40992`, GBCA `93e7246` and `ed7af6e9` — or do you review them first?
2. **What should "part of the data mesh" make these four do for each other** beyond being registered services with an owner, a class, a restore path, a runbook and registry entries — for example the register feeding the parties of a contract, the sandbox's invoices into the facts ledger, legal-graph over contract text — or is registration the whole of it for now?
3. **The register's door:** the standard door with the app's own accounts (today's tree), or the unconditional form of the same door, so the LAN signs in too?

Also open, not asked here: g3 (the fallback), g4 (GBCA's listener), g6 (the drill).

## Self-review

- **Read at 07:04 on master `55c343220`, tree clean, no lease:** the running revision and profile; the four units' states, restarts, memory and ceilings; their journals since 03:45; both sites the battery failed; the owner's prototype register (read-only, one count); the todo surfaces; the two generated documents; the doc links.
- **Taken from the third report without a new reading:** the health bodies, the listeners, the vHosts, the backup's record, the store's outputs and logs of the VM tests, the upstream commit (build and tests re-run by the parent at 06:10).
- **Not proven, and said so:** the monitor's rows; the restore; who built the four VM outputs; the ECB-reachable path of GBCA end to end; the live firewall rule from another machine; which session ran the forced deploy; the behaviour over a night; the statix leg of the hook's early stop.
