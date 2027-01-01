# pim-sync double outage: consent death renewed 2/4 + Stalwart 1.4.0 lift crash-loop — personal leg fixed, work owner-gated, pbx ladder owner-run, outcome watch landed — full status a-to-g self-review

- **Session window:** 2026-12-31 ~06:46 CET → 20:42 CET
- **Scope:** the pasted `pimsync.home.lan` dashboard (sync-contacts red, 100 runs in a row) — diagnosis, agent-side repair, the recurrence-gap fix, and owner handover. No other repos touched except read-only diagnosis in `pbx-artmann`.
- **Head at authoring:** `4acd53062`. **Verdict up front: the sync is NOT green yet — two of the four blockers are owner-gated (Stalwart ladder, work Google sign-in). Everything agent-side is done and verified.**

## The incident, in one paragraph

Two independent failures were stacked on one dashboard. (1) The **Google consent death arrived on schedule**: the app is still in Testing status, so the four refresh tokens consented 2026-12-24 05:33 CET died 168 h later (~05:33 CET today; first failing timer run 05:37). (2) The **CardDAV 502 streak started earlier** — Dec 30 20:34 CET — because the pbx host's 19:00 UTC switch that evening carried the Stalwart 0.16 → 1.4.0 lift **before the migration ladder ran**: the unit crash-looped 60 starts on `The data store was created by a Stalwart version prior to 1.0 and cannot be opened by this version` and sits `start-limit-hit` since 19:06:41 UTC. Both legs of the sync touch BOTH endpoints, so neither failure alone explains the dashboard — together they do.

## a) FULLY DONE

1. **Diagnosis, both tracks.** Google: the runbook's predicted 7-day death, confirmed by the syncToken-bearing errors and the sops mtime (2026-12-24 05:33:48, untouched). Stalwart: read-only `PBX_REVIEW_ONLY=stalwart` review over SSH (the pbx repo's owner-authorized exception), which read the unit props (`NRestarts=60`, `ExecMainStatus` on `stalwart-1.4.0`), the crash journal, the provision guard failure (`refusing ... 8080`, the webphone's port), and the recovery-preconditions leg (migrate tool `7pm0l3r…-stalwart-migrate-1.2.0`, CLI `s80j5ps3…-stalwart-cli-2.0.2`, refused binary `vxb57zs1…-stalwart-1.4.0`, store `/var/lib/stalwart/db` 11 MB, v016 marker present — leftover from the 0.15→0.16 migration, expected). The pbx runbook §10b already carried this ladder **with live measurements from 06:05 CET today, written by a parallel session** — my review independently confirmed those numbers at 09:18 CET.
2. **Google personal grants renewed (2 of 4).** `scripts/pim-sync-consent-headless.sh` round 09:01:25–09:02:02 CET: personal contacts + personal calendar granted (~6 s each, launcher's per-grant API checks passed, sops writes verified by hash). Grant 3 (work contacts) landed on Google's sign-in page with a captcha — the copied work session is dead — and the round ended per design ("a password page ends the round"). Scratch profile verified removed ("scratch removed, no browser of this round left").
3. **Tokens landed at runtime and the fix is PROVEN.** `scripts/pim-sync-consent.sh --from-sops` at 09:09:42 CET restored 3 of 4 (work.json took the still-dead sops bytes — byte-identical to what was there; work-calendar.json already matched). The 09:14:48 hand run proves it: `pimsync_leg_last_error{contacts-in,personal}` flipped from `invalid_grant` to `carddav … 502` (metrics textfile read directly) — that leg now passes Google and dies only at the down Stalwart.
4. **The recurrence gap closed (the reason today sat 10 h green).** The metrics file carries two clocks; only the publisher stamp was watched (`pim-sync-metrics-published`, green through 1973 failed runs in the 2026-12-07 incident — and green through today's). The module comment even said the outcome check comes "only after it" (the live flip, 2026-12-15) — it had never landed. Now: `metricsExpirer` takes a third argument (`legSuccessMaxAgeSeconds`, default 1800, armed only when `live`; the module passes 0 under dry-run where the stamps read 0 by design), collects the `pimsync_leg_last_success_unix` stamps (prefix match — the metric lines carry `{leg=…,account=…}` labels), and expires the collector copy when ONE stamp is older than the max. The existing Gatus presence check then pages on the **outcome** — a dead grant, a down Stalwart — not only on liveness.
5. **Verification, three layers.** (a) `checks.x86_64-linux.pim-sync-secret-gate-selftest` built GREEN: the eval-time contract now pins the four-argument ExecStart (`lib.elemAt expireWords 3 == legMaxAgeHost`), and five new fixture legs pass (fresh leg kept; stale leg removes + names the age; disarmed 0 keeps; never-green 0 stamp expires once armed; malformed stamp skipped quietly). (b) Real-data probe with the binary the GREEN selftest derivation embeds (`3aq2857…`): against a copy of the live `pim-sync.prom` — `published metrics expired (leg success 64101s old, max 1800s): removed …`; disarmed call keeps the file. (c) `nix-instantiate --parse` on both edited files in the same batch as each edit.
6. **Runbook record.** `docs/services/pim-sync.md` State banner replaced with the 2026-12-31 state: the scheduled death, the pbx outage and its ladder pointer, the 2-of-4 renewal with the work sign-in instruction and the narrowed-round command (`LAUNCHER_ARGS="--no-browser --account work"`), the next-death dates, and the outcome-watch record.
7. **Lease + deadman discipline ran as prescribed.** `.tq/daemon-pause` created 13:03:10 with holder line; deadman armed as its own command (45 min, `daemon-pause-deadman-pimsync`); it released the marker at 13:48 after the sequence ended.

## b) PARTIALLY DONE

1. **The Google renewal: 2 of 4 grants.** Personal contacts + calendar are live at runtime; work contacts + work calendar are still dead until you sign in to `lars@helpless.ai` once in Helium — then one narrowed round (`--account work`) finishes it, followed by `--from-sops`.
2. **The sync fix overall.** Root causes found and documented; the personal legs are unblocked at the Google side; **full green is blocked on the pbx ladder** (all four legs fail at carddav until Stalwart is back) and on the work consent. The last timer runs still fail (10 error lines in the 6 min before authoring) — expected, and the 5-minute timer keeps trying.
3. **The properly-messaged commit.** My lease commit passed its hook ("All validation checks passed") but found an EMPTY index: the auto-commit daemon had swept my staged files at 13:33 into `ad0364530` (module), `e7583328c` (selftests), `94d25b247` (runbook) — **despite the daemon-pause marker being present since 13:03** (the batch-start race; the batch apparently predates the marker). Content verified complete in HEAD (`git grep` finds the option name and the expiry message; `git diff HEAD` on all three files is empty). Per the daemon-race policy I did NOT rewrite history — two more commits sit on top, some not mine. The heuristic messages stand; the runbook carries the real record.

## c) NOT STARTED

1. **Deploy of the outcome watch to evo-x2** — in tree only; it rides the next deploy. Until then production still has the two-argument expirer and the green-on-failure blind spot.
2. **The Stalwart ladder** — owner-run by the pbx repo's no-mutation rule (read-only review is the only sanctioned SSH). Runbook §10b, steps 1–14, with the contingency (schema errors → re-source from the nightly staging tar).
3. **Work-account consent** — needs your Helium sign-in first.
4. **Full-green verification** — blocked on both of the above; the command is `sudo systemctl start pim-sync.service` + journal + metrics textfile with all four `pimsync_leg_last_error` lines gone.
5. **This report's `docs/status/README.md` row** — README.md is mid-edit by a parallel session (also `docs/services/caddy.md` and a status-report rename sit dirty); editing it now would sweep foreign hunks into a pathspec commit. Deferred; the daemon carries files anyway.
6. **Queue mints** — deliberately none: the follow-ups are `[watch]`/`[blocked:user]` shapes, which are library-only per the queue rules, and both are already recorded in the runbook State section (the self-harvest obligation of this report is thus discharged THERE, not in TODO_LIST).

## d) TOTALLY FUCKED UP

Nothing I did broke production — every mutation I made is in tree, verified, and the sync was already down before I started. But three own-goals, honestly:

1. **I destroyed a 14-minute evidence run with `| tail -120`.** The first stalwart review (14 m 15 s) was piped through a tail — its early legs (the unit status I actually needed) were discarded before I read them. This is the KNOWN capture-once rule ("any command whose output will be inspected more than once redirects to a file FIRST") and I violated it under time pressure. The scoped re-run (20 s) recovered everything, but the burn was self-inflicted.
2. **I probed the wrong binary and nearly believed it.** `ls -dt /nix/store/*pim-sync-metrics-expire` picked the output path of the FAILED shellcheck build; that probe ran the old script and returned green no-ops, which would have read as "the watch does not fire" — a false NEGATIVE on my own fix. I caught it only by deriving the probe subject from the GREEN selftest's derivation text instead of store listing order. Rule now: the verifying artifact names its own tool; never `ls -dt` a store glob.
3. **I lost my commit message to the daemon sweep despite the lease.** I armed the marker BEFORE the first edit (per the 2026-12-17 lesson), and still the batch that committed at 13:33 had evidently started before the marker existed — or the marker check missed. The content is safe; the attribution and message are not. With a parallel session visibly active (README.md, caddy.md, a report rename mid-flight), the clean-worktree + `git update-ref` path was available and I did not take it.

## e) WHAT WE SHOULD IMPROVE

1. **Capture-once must be reflex, not rule.** The pipe-through-tail burn cost a 14-minute SSH walk. Every remote/long command gets `> file 2>&1` BEFORE it starts.
2. **Probe before burning a consent round.** `ROUND_PROBE_ONLY=1` exists precisely to read which accounts the copied session holds; running it first would have shown the dead work session before grant 3 died mid-round. Add it to the runbook's standard sequence.
3. **The daemon-pause marker has a demonstrable hole.** Present since 13:03, sweep at 13:33 anyway. Either the daemon's batch-start/boundary checks need re-reading in the projects-management-automation source, or the convention needs "commit from a clean worktree when parallel sessions are visibly active". Worth an upstream investigation with this session as the counterexample.
4. **Consent-round ordering.** The round died at grant 3 (work) and had already banked grants 1–2 (personal) — luck of ordering. If work were ever first, a dead work session would cost all four. A launcher tweak (personal first, or continue past a sign-in page for accounts whose sessions are alive) removes the fragility.
5. **The health hub can say "checks unhealthy: none" during a multi-service outage** — it printed exactly that while stalwart, mail-health, surface-health, webphone healthz and four other units were failing. The hub's arm list needs stalwart (or the failed-units feed) or it will keep reassuring during outages.
6. **The lift rode a switch despite a documented "never let a switch reach the host before the ladder" rule.** The runbook documents this exact burn ("happened live 2026-12-30 19:00 UTC"). A guard with teeth (pre-deploy check that refuses when the tree's stalwart version jumps major without the migration state) is the fix; today the rule is prose.
7. **Contradiction left unresolved:** my 502 probe answered `Server: Caddy`, but the pbx mail doc says "nginx owns :80/:443" for mail.artmann.tech. One of the two is stale. I did not resolve it (out of session scope) — it belongs in the pbx repo's docs.
8. **The error flip is only visible in the journal/metrics.** When a leg's failure CAUSE changes (invalid_grant → carddav 502), nothing highlights it; I found it by grepping the metrics textfile. A one-line "the failure changed" annotation in the dashboard's leg row would have made the personal-fix proof self-evident.
9. **Gatus loses per-leg visibility when the expirer fires.** Removing the whole prom file (required by the presence-check design) also removes per-leg data from panels during exactly the periods people are looking at them. The 0600 dashboard snapshot still has it — acceptable, but worth a design note in the runbook (done: the module comment carries the rationale).
10. **My anchors failed twice in one edit batch** (comment block starting mid-line; alert tail). The second attempt used the tool's own closest-match output — that habit (copy the anchor from the error, not from memory) should be the default on any file I've only read through `sed`.

## f) UP TO 50 THINGS TO GET DONE NEXT

*pim-sync / Google (agent unless tagged owner):*

1. **Owner:** run the Stalwart ladder (pbx runbook §10b) — the single unblock for contacts-out and for personal contacts-in's write side.
2. **Owner:** sign in to Google as `lars@helpless.ai` in Helium — then I run the narrowed round + `--from-sops` + hand-run verify.
3. After both: verify all four legs green (journal + metrics textfile + dashboard chip + a receipt row with `mode live`, exit 0).
4. Until the app is published: day-six renewal round on 2027-01-06, then `--from-sops` (personal grants die 2027-01-07 ~09:01 CET).
5. **Owner (the permanent fix):** publish the OAuth app `pim-sync` (GCP console, In production) — this kills the entire weekly ritual.
6. Deploy the outcome watch to evo-x2 (next deploy window; rides routine deploys).
7. Post-deploy: read `systemctl cat pim-sync-metrics-expire` and confirm the third argument is live on the host.
8. Post-deploy: arm-verify the Gatus path once — the next failing window (or the 2027-01-07 death if the ladder/consent slip) should page within ~30 min instead of never.
9. Add `ROUND_PROBE_ONLY=1` as step 1 of the runbook's consent-round command block (probe before burning a round).
10. Launcher improvement: order grants personal-first, or continue past a sign-in page for accounts whose sessions are alive (so one dead account cannot cost the others' grants).
11. Launcher selftest: add a "work session dead" mutation leg (the captcha/sign-in-page class the driver hit today).
12. Consider scripting the whole renewal day (probe → round → `--from-sops` → hand run → verdict) as one checked script — the flow is now twice-proven by hand.
13. Clarify the headless script's "1 Google session cookie(s)" probe line (it counts cookies, not accounts — it read as misleading today).
14. Upstream (verify-before-filing first): the leg error hint says `pim-sync auth --account <stem>` — on this fleet the answer is the headless round; the hint could say so.
15. Upstream: contacts-in burns Google API calls before discovering the dead DAV; an early DAV pre-flight would spare quota during Stalwart outages.
16. Runbook note: during an expiry, the dashboard's per-leg "last green 10h38m ago" cell is the fastest single read — it pinpointed the 20:34 streak start that the journal then confirmed.
17. `docs/status/README.md` row for THIS report, once the parallel session's README edit lands.
18. CHANGELOG entry for the outcome watch once CHANGELOG.md is clean (another session's hunks are parked in it now).
19. A properly-messaged follow-up commit referencing `ad0364530`/`e7583328c`/`94d25b247` (docs-only; no history rewrite).
20. AGENTS.md trap candidate: "the verifying artifact names its own tool — derive probe binaries from the derivation, never `ls -dt` a store glob" (today's false-PNE).
21. AGENTS.md trap candidate: the daemon sweep DESPITE the marker (this session as counterexample) — or a fix in projects-management-automation if the source read explains it.
22. Tidy: trash `~/.cache/pimsync-expire-probe/` (holds a sanitized copy of the prom file; harmless but pointless).

*Stalwart / pbx (owner-run unless noted):*

23. **Owner:** ladder step 13 verification — verify-live mail legs, Gmail POP3 pull, webadmin login, the DMARC page finally serving data (the 1.x payoff).
24. **Owner:** ladder step 14 — remove `stalwartMigratePkg` from systemPackages, strike TODO `nixemail-stalwart-1x-migration`, cleanup commit.
25. Re-run `PBX_REVIEW_ONLY=stalwart` after the ladder: units active, provision `Result=success`, tracer orphan check clean.
26. `pbx-mail-health` (failed 07:48 UTC) must go green after the ladder; its 38 s run is the fleet canary for this class.
27. `pbx-surface-health` (includes the stalwart greeting arm) — green after.
28. `pbx-fetcher-stall` (POP3 Gmail coexistence drain) — green after; it was blind to stalwart being down? It failed, so it DID notice — confirm its alert actually fired.
29. `pbx-maumi-quiet-canary` — the girlfriend's forward lane depends on stalwart outbound; verify her lane end-to-end after.
30. `pbx-crm-reachability` failure — determine whether it is stalwart-dependent or a real NetBird/CRM issue; it failed alongside.
31. `telephony-health` failure — trace which arm (sofia profiles vs the webphone healthz coupling) and decouple if it is the healthz.
32. The webphone `/healthz` 503s since 07:29 UTC while the process prints "healthy" — identify the dependency that flipped at 07:29 (stalwart? the crm resolver?).
33. Fix the health hub's blind spot (e.5): add stalwart or the failed-units feed to "checks unhealthy".
34. Resolve the Caddy-vs-nginx contradiction on mail.artmann.tech :443 (my probe: `Server: Caddy`; mail.md: nginx owns it) — one doc or one topology is wrong.
35. A lift guard with teeth: a pbx pre-deploy gate that refuses a stalwart major jump without migration state (the prose rule failed once already).
36. The `stalwart-provision` identity guard answered `Result=timeout` with `ExecMainStatus=15` — after the ladder, confirm its 3-min bound is the shape the contract pins (it should FAIL fast, not wait out the timeout).
37. Investigate why the 19:00 UTC switch reached the host at all: who/what fired it (deploy log, deploy-status ledger on the pbx) — intent is owner knowledge.
38. Post-outage: the journal retains ~46 h — pull the stalwart crash evidence into a pbx status report before it rotates out.

*Fleet hygiene noticed in passing:*

39. Gatus: consider a per-leg `_last_error` presence alert (complementing the age watch) so the PAGE names the leg without reading the journal.
40. The expirer's whole-file removal hides per-leg panels during failures — optional second marker file design note (runbook).
41. `pim-sync` README/runbook: document that `--from-sops` intentionally overwrites runtime work.json with stale sops bytes during a partial renewal (today it was byte-identical; state the invariant).
42. Consider a Gatus check that the sops token files' mtime is < 7 days (pre-death warning at day 6) — the outcome watch pages AFTER death; a pre-death WARN would let the round run before it.
43. Re-check the 2026-12-24 "leg 24 byte-identity" note: after today, runtime tokens and sops diverge for work until the next consent — `--reseed` stays forbidden (runbook already says so; nothing to do, just do not forget).
44. Verify `verify --calls`-style post-deploy battery has a pim-sync leg that would catch a red sync at deploy time (the battery's service sanity reads unit state, which is `failed` — it should already FAIL; confirm it did in the next deploy log).
45. The three 13:33 daemon commits changed 22+ files across sessions (994729ca4 carried 20) — attribution debt is accumulating in the unpushed range; the fleet push discipline (unpushed ≠ safe) applies before any push.
46. docs/status has a mid-flight rename by a parallel session (`…unsandboxed…` deleted, `…unconfined…` untracked) — its README row and the link check are that session's close-out; do not touch.
47. `docs/services/caddy.md` dirty with parallel work (the TLS-wedge/admin-off arc) — same.
48. Qmd/paperless-gpt deliberate-pin traces in every nix build log — cosmetic, but they drown real warnings in `tail -8` output (twice today).
49. The selftest fixture count language in its final OK line should name the new legs (it does — verified); keep the count-hygiene rule (a leg that grows must never shrink) in mind for the next edit.
50. Long-standing pre-existing rows (NOT mine, still open): crm#21 Kith projection spoke, crm#22 duplicate visibility, `pim-sync pbx production provisioning` `[blocked:deploy]`.

## g) THREE QUESTIONS I CANNOT FIGURE OUT MYSELF

1. **The 2026-12-30 19:00 UTC pbx switch: was the Stalwart 1.4.0 lift SUPPOSED to ride it?** If you intended "switch, then run the ladder immediately", the missing piece is what interrupted you; if the lift sneaked in unnoticed (a float), we need the pre-deploy guard from e.6 and an audit of how 1.4.0 entered the tree. I cannot see your intent from the journals.
2. **Do you want the weekly work-account ritual at all?** Until the app is published, the work grants cost you a Helium sign-in every week (today's captcha page says its session dies faster than personal's). The alternative is disabling the work legs (`--account` narrowing to personal + a config change) until the app is published. Owner preference; I cannot derive it.
3. **Should the day-six renewal become fully automatic?** A scheduled transient unit could run probe + round + `--from-sops` + verify every week without anyone looking (it writes sops and clicks Allow on four grants, unattended, using your copied session). That is an autonomy decision on a credential-writing flow — yours to make, not mine.

## Self-harvest note (report obligation)

This report's direct follow-ups (deploy the watch → f.6/f.7/f.8; work consent → f.2; ladder verification → f.25; day-six renewal → f.4) are recorded in `docs/services/pim-sync.md` State 2026-12-31 — deliberately NOT minted into TODO_LIST because each is `[watch]`/`[blocked:user]`/`[blocked:deploy]` shaped, which the queue deliberately does not harvest. The README-row deferral (c.5) and the CHANGELOG deferral (f.18) are race-driven and named above.

## CORRECTION 2027-01-01 01:30 CET — the report aged in one hour; the ladder is DONE and the personal legs are GREEN

Written 2026-12-31 20:42 CET, corrected after re-pinning live state at 2027-01-01 01:24 to 01:30 CET (the session was interrupted for hours). Two claims below are stale, corrected here and in `docs/services/pim-sync.md` (State banner rewritten):

1. **c) "NOT STARTED: the Stalwart ladder" is WRONG.** The ladder was EXECUTED 2026-12-31 18:13 to 18:45 UTC — one hour BEFORE this report was written — by the evening's mail session over ssh under the owner's direct FIX order (read from the pbx runbook's EXECUTED banner, then re-proven by a fresh read-only review: stalwart ACTIVE on the 1.4.0 binary since 18:46:42 UTC, provision `Result=success` / `Done: 50 updated, 1 created`, live `Delivery completed` journal lines, migration marker present, premigrate tar 15 MB on disk, migration numbers `run 1: ok`, verify `6 accounts checked, 0 mismatches`). The pbx's only failed unit left is the `pbx-fetcher-stall` canary.
2. **The verdict "the sync is NOT green" narrows to the two WORK legs.** Since the 2027-01-01 01:17 CET timer run (re-proven by the 01:25 hand run): personal contacts-in and contacts-out complete LIVE with `errors=0`, fresh `pimsync_leg_last_success_unix` (01:25:35), no error lines on the personal legs; the unit exits 1 only on the two work legs' expected `invalid_grant`.

What remains of the whole fix is ONE owner step: open Helium, sign in to Google as `lars@helpless.ai` once (browser stays open), then the narrowed round `LAUNCHER_ARGS="--no-browser --account work"` + `--from-sops` + one hand run — all four legs green. The g) questions stand except Q1's urgency: the burn already happened and the recovery is done; only the guard design (e.6) and the intent question remain.

— Waiting for instructions. The work sign-in is the only path to all-green; say the word and I run the narrowed round and verify.
