# pim-sync continuation: stale report caught and corrected, Stalwart verified back, personal legs GREEN, outcome watch found DEPLOYED and already firing in production — full status a-to-g self-review

- **Session window (continuation):** 2027-01-01 01:24 CET to 05:44 CET, resuming after an hours-long interruption of the 2026-12-31 session. Prior report: `docs/status/2026-12-31_20-42_pim-sync-consent-death-renewed-2of4-stalwart-14-lift-crashloop-diagnosed-outcome-watch-landed-full-status-a-to-g-self-review.md` (corrected in place, see a.1).
- **Scope:** the same pim-sync/Stalwart double outage — no new research beyond re-pinning the live state the fix depends on.
- **Head at authoring:** `805f35192`. **Verdict: 3 of 4 sync legs are green; the entire remaining fix is ONE owner step (the work Google sign-in). The outcome watch went live overnight and fired its first production expiry at 05:35:24 CET.**

## The hour-by-hour of this continuation

1. **01:24:** resumed, read the pbx runbook to assemble the step-by-step — found the **EXECUTED banner**: the Stalwart 1.4.0 migration ladder ran 18:13 to 18:45 UTC on 2026-12-31, by the evening's mail session over ssh under the owner's direct FIX order. My 20:42 report had declared the ladder "NOT STARTED" — it had been finished for an hour before I wrote that.
2. **01:25:** read-only stalwart review re-proved the recovery end to end (details in a.2). Hand sync run: **personal legs GREEN** (`errors=0`, fresh success stamps, no personal error lines); work legs still `invalid_grant`. One puzzle: the metrics file read leg-line-free minutes earlier — chased (see a.5), not reported as a bug.
3. **01:26 to 01:30:** corrected the two stale surfaces — `docs/services/pim-sync.md` State banner rewritten to the 2027-01-01 state (ladder executed, two live corrections the execution taught, personal green proof, the remaining sign-in step), and the 20:42 report annotated with a CORRECTION section naming the wrong claims and their post-state.
4. **05:37:** verification batch for this report found the **outcome watch deployed and firing**: the live unit's ExecStart is the exact derivation the green selftest embeds (`3aq2857…`, byte-identity between proof and deployment), three arguments `… 1800 1800`, and the journal's first production fire at 05:35:24: `published metrics expired (leg success 120980s old, max 1800s): removed …/pim-sync.prom` — the work legs' last success (Dec 30 20:19 CET) minus now, exactly as designed. The overnight deploy of master (not mine — a parallel session; the generation deriver names a 2026-12-29 nixpkgs base) carried it live.
5. **The 01:25 "lost leg lines" mystery resolved itself in the same finding:** the expirer timer removed the file at 01:25:24, my grep ran at 01:25:2x, my hand run republished at 01:25:43. No anomaly — the watch doing its job. Since then publisher and expirer alternate every 5 minutes while the work legs stay dead (see b.2).

## a) FULLY DONE

1. **The stale-report correction, with named surfaces and post-state.** The 20:42 report's "c) NOT STARTED: the Stalwart ladder" and its "sync NOT green" verdict were both stale; the CORRECTION section now in that file states the ladder's execution window, its numbers, and the narrowed verdict (only the work legs fail). The runbook State banner carries the same record for the next session. This is the "a correction claim must NAME the corrected surface(s) and show the post-state" rule applied to my own report.
2. **Stalwart recovery verified read-only (the sanctioned review path).** The two units active; `ActiveEnterTimestamp=Thu 2026-12-31 18:46:42 UTC` on the 1.4.0 binary (`vxb57zs1…stalwart-1.4.0` in ExecStart, behind the recovery-admin env wrapper); provision `Result=success`, `NRestarts=0`, its apply log `Done: 50 updated, 1 created` (18:46:40); migration marker present; premigrate tar `/root/stalwart-premigrate.tar` 15 MB on disk; the store now 84 MB (11 MB pre-migration); live mail flow in the journal (`Queued message`, `DSN success notification`, `Delivery completed` through 21:54 UTC host-local); the DKIM2 schema served live by `/api/schema` (Ed25519/RSA/ML-DSA enums — the 1.x payoff); exactly the expected one leftover failure: the `pbx-fetcher-stall` canary.
3. **Personal legs proven green on the live stack.** The 01:17:37 timer run and my 01:25:33 hand run: `== account personal (book "Contacts", live) ==` completed `created=0 updated=0 unchanged=0 … errors=0`, `pimsync_leg_last_success_unix` fresh on both personal legs (01:25:35), NO `pimsync_leg_last_error` on them; the unit exits 1 only on the two work legs' `invalid_grant` ("the Google grant of account work is dead").
4. **The outcome watch proven deployed, byte-identical, and correctly armed.** Deployed ExecStart: `…/3aq2857…/bin/pim-sync-metrics-expire /var/lib/prometheus-node-exporter/textfile_collectors 1800 1800` — the same derivation my selftest embedded and my real-data probe ran. First production fire 05:35:24 CET with the designed message and the designed trigger (the work legs' stale success stamp, 120980 s against the 1800 s max). The dark-test question from the previous report's list ("will it page on a real failure?") is answered by production itself: it fires exactly when a leg is dead and stops when legs go green.
5. **Mystery chased to mechanism, not narrated.** The leg-line-free read at 01:25 could have shipped as "the metrics file lost its data"; reading the deployed expirer's journal first showed the removal was the watch's own correct fire. Zero false anomalies in the record.

## b) PARTIALLY DONE

1. **The pim-sync fix: 3 of 4 legs.** Personal contacts-in and contacts-out are green end to end (fresh Google token, live Stalwart). Work contacts-in and contacts-out still fail with `invalid_grant` — the copied work session died on 2026-12-31 and only the owner's Helium sign-in as `lars@helpless.ai` (browser open), then my narrowed round (`LAUNCHER_ARGS="--no-browser --account work"`) + `--from-sops` + one hand run completes them.
2. **The monitoring story, now live, has a wrinkle to decide.** While any leg is dead, the 5-minute sync timer republishes the file (with the stale work stamps) and the 5-minute expirer removes it again — so the collector file's presence oscillates on a roughly 5-minute rhythm. Gatus's `pim-sync-metrics-published` therefore reads alternating present/absent at scrape time and likely flaps (repeating pages rather than one held red). Also: the personal legs' green is masked from the live prom while work is dead — the file is removed even though two stamps are fresh. This is the design I chose (ONE stale leg expires the copy, because the point is to page) meeting production; it works, and it is noisy. The module comment already carries the rationale; the flap is a new, separate observation.

## c) NOT STARTED

1. **The work-account consent** — owner sign-in, then my three commands. The only remaining path to all-green and to ending the pages.
2. **Ladder follow-ups on the pbx (runbook §10b steps 13–14):** the verify-live mail legs, one webmail (Bulwark) login, the Gmail POP3 pull proof, the webadmin 2.3.1 UI check (the stale-blob caveat), the DMARC page serving data, then removing `stalwartMigratePkg` from systemPackages, striking TODO `nixemail-stalwart-1x-migration`, and the cleanup commit.
3. **The expirer-flap decision** (b.2) — hold-steady-red vs keep-the-flap; recorded as owner question g.1, deliberately not minted as a queue row while the decision is pending.
4. **CHANGELOG entry for the outcome watch** (the file carried a parallel session's hunks; deferred), **`docs/status/README.md` rows** for both reports (same race), and the **properly-messaged follow-up commit** referencing `ad0364530`/`e7583328c`/`94d25b247`.
5. **AGENTS.md trap entries** for the three new lessons (f.29 to f.31 below).
6. **Day-six personal renewal** — scheduled for 2027-01-06 (the personal grants die 2027-01-07 about 09:01 CET).

## d) TOTALLY FUCKED UP

Nothing in this continuation broke anything — but the record has one real wound:

1. **My 20:42 report went stale before it was read.** It declared the ladder "NOT STARTED" while the ladder had finished at 18:45 UTC — one hour before I wrote the report — because I assembled the report from session memory WITHOUT re-pinning the pbx state at authoring time. The "re-pin the live state before any close-out" rule exists precisely for this, and the report is the most durable close-out surface there is. Corrected within hours, but the fleet's record spent its first hours wrong on its central claim.
2. **The 01:25 surprise was avoidable.** Reading "no leg lines in the prom file" and treating it as an anomaly cost a debugging loop; the expirer's journal was the first read that should have happened (the watch had gone live hours earlier — I did not even know it was deployed until 05:37). Half a miss: the resolution is right, the surprise was not.
3. **Filename by stale clock, again.** The review capture is named `post-ladder-2050.log` for a run that happened at 01:24 — I re-used the interrupted timeline's hour. The documented trap ("a report's file name and header time are read from the clock in the command that places the file") — repeated anyway. Cosmetic, but it is the same class twice.

## e) WHAT WE SHOULD IMPROVE

1. **Re-pin at AUTHORING time, not session time.** A status report written hours after the last verification must re-run its key probes in the same batch that writes it. This report does exactly that (the 05:37 verification batch is its evidence base); the 20:42 one did not.
2. **Decide the flap deliberately (g.1).** Three honest options: (a) keep the flap — pages fire, noisy; (b) expirer wins: the publisher skips writing while any leg stamp is stale, so the file stays absent and Gatus holds one steady red until all legs are fresh again — my recommendation, one condition in the publisher or the sync's publish step; (c) a second per-leg-age Gatus check and let the file live — most signal, most moving parts.
3. **Masking is the price of coarse paging — say so in the runbook.** While work is dead, personal green lives only in the journal and the 0600 dashboard snapshot. One runbook sentence (pending) saves the next reader the confusion I almost shipped.
4. **First-fire observation is now done — the runbook should record it.** The watch's first production fire (05:35:24, correct message, correct trigger, correct self-stop semantics) belongs in the module's record next to the selftest legs.
5. **Correct the previous report's health-hub claim:** the `checks unhealthy: none` line in the review tail belongs to the WEBPHONE's own health payload (`version=dev`, federation replica, uptime 54 h across the outage) — not to a host health hub. The host's real hub (the failed-units list) DID show the outage. My e.5 there was misattributed; the webphone healthz 503 thread closes with it (that payload shows healthy with 54 h uptime — it predates the outage entirely).
6. **Deploy provenance for overnight deploys:** the watch went live through a parallel session's deploy of master; nothing in my surfaces said so until I probed the unit. The "re-pin the live state" rule extends to "which generation is running" before any in-tree claim of "deploy pending".
7. **Probe-first habit (still pending):** `ROUND_PROBE_ONLY=1` before any consent round; the day-six run in January should be its first user.
8. **The rename-by-clock trap:** place long-lived evidence files with an explicit name argument, never an inline `$(date +%H%M)` that re-expands.

## f) UP TO 50 THINGS TO GET DONE NEXT

*The fix (finishing it):*

1. **Owner:** open Helium, sign in to Google as `lars@helpless.ai`, keep the browser open — then say so.
2. Agent: narrowed round `LAUNCHER_ARGS="--no-browser --account work"` + `--from-sops` + one hand run; expect four fresh success stamps, no error lines, exit 0.
3. Confirm the pages stop (the expirer keeps the file once all four stamps are fresh — its journal should show no further removals).
4. Dashboard check: the `pimsync.home.lan` chips green, the streak counter reset, a fresh receipt row with `mode live`.
5. Correct the runbook State banner again after the work renewal (2 of 4 becomes 4 of 4, with the renewal timestamps).
6. Day-six renewal: 2027-01-06 (personal dies 2027-01-07 about 09:01 CET) — probe first, then the round, then `--from-sops`.
7. **Owner (the permanent fix):** publish the OAuth app `pim-sync` in the GCP console — ends the weekly ritual entirely.
8. g.1 decision (flap semantics) — if (b) wins: publisher-side staleness gate + a fixture leg in the selftest + runbook sentence.
9. If the work account keeps failing its weekly sign-in, revisit g.2 (drop the work legs until the app is published).

*Stalwart / pbx close-out (mostly owner-side):*

10. Ladder step 13 verification: `verify-live.sh` mail legs, one webmail (Bulwark) login, the Gmail POP3 pull proof.
11. The webadmin UI version check (2.3.1 vs the stale 0.16-era stored blob caveat).
12. The DMARC page (`/manage/reports/dmarc`) serving data — the 1.x jmap registry payoff.
13. Confirm the `pbx-fetcher-stall` canary went green on its next run (the only failed unit left at 01:25).
14. Ladder step 14 cleanup: remove `stalwartMigratePkg` from systemPackages, strike TODO `nixemail-stalwart-1x-migration`, cleanup commit with the evidence lines.
15. Keep the premigrate tar (`/root/stalwart-premigrate.tar`) until step 13's verification lands, then decide its retention (it is the only rollback path now).
16. A pbx pre-deploy guard with teeth: refuse a stalwart major jump without migration state (the prose rule failed once; the recovery cost a day of mail).
17. Resolve the Caddy-vs-nginx contradiction on `mail.artmann.tech :443` (probe answered `Server: Caddy`, mail.md says nginx owns it).
18. Post-outage pbx status report while the ~46 h journal window still holds the crash evidence.
19. The missing-secret class the ladder taught (`mail_facts_webhook_key` mimicking a migration failure): a pre-switch check that every declared LoadCredential source exists on the host.

*SystemNix repo hygiene:*

20. Correct the previous report's e.5 health-hub misattribution in its own file (one line; it already carries a CORRECTION section — extend it).
21. CHANGELOG entry for the outcome watch, once the file is clean.
22. `docs/status/README.md` rows for both reports, once the parallel session's edit lands.
23. The properly-messaged follow-up commit referencing the three daemon commits (`ad0364530`, `e7583328c`, `94d25b247`) — docs-only, no history rewrite.
24. AGENTS.md trap: "derive the probe binary from the verifying derivation, never `ls -dt` a store glob" (2026-12-31 false-negative near-miss).
25. AGENTS.md trap: "the daemon sweep can beat a lease taken minutes earlier — commit from a clean worktree when parallel sessions are visibly active" (the 13:33 counterexample).
26. AGENTS.md rule sharpening: "a status report re-pins its key facts in the batch that writes it" (the 20:42 aging).
27. Investigate the daemon-pause marker miss in projects-management-automation (batch-start vs boundary checks) with the 13:33 sweep as the repro.
28. Record the watch's first production fire in the module comment or runbook (date, message, trigger age) — the live twin of the fixture legs.
29. Runbook sentence: while any leg is dead the collector file flaps and personal green is journal-only (pending from e.3).
30. The expirer probe scratch dir `~/.cache/pimsync-expire-probe/` — trash it.
31. The `post-ladder-2050.log` name — rename to its true time or leave with a note; stop naming evidence by inline clock (e.8).
32. Verify the deployed expirer STOPS removing once the work legs renew (step 3 doubles as this).

*Monitoring / upstream:*

33. A per-leg `pimsync_leg_last_error` presence Gatus check (complements the age watch; names the leg in the page).
34. A pre-death WARN at day six on the sops token mtimes (page BEFORE the death, not after).
35. Upstream (verify-before-filing first): the auth error hint could name the fleet's headless round.
36. Upstream: contacts-in burns Google quota before DAV discovery; an early DAV pre-flight spares it during outages.
37. Launcher: grant order personal-first (a dead work session must not cost personal grants).
38. Launcher selftest: a "work session dead" mutation leg (the captcha class of 2026-12-31).
39. Renewal-day one-script: probe, round, `--from-sops`, hand run, verdict — twice-proven by hand, worth automating.
40. Clarify the headless script's "1 Google session cookie(s)" line (cookies, not accounts).
41. SigNoz: annotate leg-failure-cause flips (invalid_grant to carddav) — the personal-fix proof was found by grepping the metrics file.

*Process / discipline:*

42. The push: the branch sits 14+ commits ahead of origin with mixed-session attribution debt — the owner decides when; before any push, read what rides it.
43. The untracked status reports and the parallel session's mid-flight rename (`…unconfined…`) — that session's close-out; verify its README row landed before the archive ritual counts them.
44. Keep the interrupted-session rule fresh: a resumed session re-pins clock, HEAD and state before ANY write (this continuation did; make it reflex for reports too).
45. The pbx front-door question (Caddy or nginx) from the 2026-12-31 session — fold into item 17.
46. Consider recording the 18:13–18:45 ladder execution in the SystemNix runbook's next State update with its numbers (it is in the pbx banner; one cross-reference sentence is missing).
47. The sops `work.json` staleness invariant: `--from-sops` intentionally overwrites runtime work.json with stale bytes during partial renewal — document in the runbook (pending from the previous list).
48. Watch the 2027-01-07 death date on the personal grants — it moves only if the app gets published or the day-six round runs.
49. Gatus flapping observation (b.2): capture one hour of the check's state history after the next failure window to confirm the flap pattern before deciding g.1.
50. Long-standing pre-existing rows, untouched: crm#21 Kith projection spoke, crm#22 duplicate visibility, `pim-sync pbx production provisioning` `[blocked:deploy]`.

## g) THREE QUESTIONS I CANNOT FIGURE OUT MYSELF

1. **Alerting semantics while a leg is dead:** tonight the collector file flaps — the sync republishes it every 5 minutes (with stale work stamps), the expirer removes it at the next tick — so Gatus/Discord likely page intermittently instead of holding one steady alert until the work sign-in happens. Do you want the expirer to WIN (publisher skips while any leg stamp is stale; one steady red until all four legs are fresh again — my recommendation), or is the flap acceptable noise?
2. **The work account's weekly ritual:** until the OAuth app is published, the work grants cost you a Helium sign-in every week and its session demonstrably dies faster than personal's (yesterday's captcha page). Keep the ritual, or drop the work legs from the sync (config change) until the app is published?
3. **Automate the day-six renewal?** A scheduled transient unit could run probe + round + `--from-sops` + verify weekly, unattended, writing sops and clicking Allow with your copied session. That is an autonomy decision on a credential-writing flow — yours, not mine.

## Self-harvest note (report obligation)

This continuation's direct follow-ups: the work-consent completion (items 1–5) is recorded in `docs/services/pim-sync.md` State 2027-01-01 — `[blocked:user]`, deliberately not minted into the queue. The flap decision (item 8) is owner question g.1 — `[decision]`-shaped, deliberately not minted while pending. The first-fire record (item 28), the runbook flap sentence (item 29) and the health-hub correction (item 20) are small, concrete and queued HERE deliberately rather than in the todo library because they edit files this session already owns and land with its next commit batch.

— Waiting for instructions. The work sign-in is the one remaining fix step; the pages stop when it lands.
