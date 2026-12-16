# pim-sync LIVE and green for 4 h 13 min: the multiget two-fix arc, wire-capture diagnosis, gen 1061, 43 consecutive green receipts — status report

**When:** 2026-12-16 03:30 CET (the evening/night arc 22:09 → 03:30; the day report is `docs/status/2026-12-15_17-06_*` with its 23:25 addendum, the arc report `docs/status/2026-12-15_23-26_*`)
**Scope:** landing the go-live, the first live run's two wire bugs, the diagnosis technique, the overnight green streak, and everything this arc forgot.
**Tree:** SystemNix HEAD clean (daemon-committed); gen **1061** deployed 23:18:56 (rc 0, boot-entry anchored), running pim-sync `bc11457` with `--live --max-changes 1000`; pim-sync origin/master at `bc11457` (three commits today: `310fdd3` pagination, `f91f988` collection, `bc11457` body hrefs — all pushed).

## The verdict first

**54 receipts, 54 live, 43 exit-0 — every failure pre-23:17 (the last: 23:12:15), then 4 h 13 min of unbroken green.** Since the 23:16 run: 258 sync leg lines, 86 OUT converges (`created=0 updated=0` every time — the mesh agrees), 0 ERROR lines. Stalwart holds **546 + 380 = 926 cards**; metrics publish every run; both Gatus checks green in its sqlite. The 5-minute timer that exit-4-failed every tick for nine days now runs green every tick.

## a) FULLY DONE

1. **Three clean deploys through the real gates** (gen 1059 22:25, 1060 22:54, 1061 23:18 — each rc 0, each `✓ Boot-entry anchored`, no domino, no forced flag). The 4-hour watcher wait ended when the foreign 18:39 deploy drained; watcher v3 added a drv-equality no-op guard before firing.
2. **The pagination fix proven in production:** the 22:19 first LIVE run landed **546 personal + 380 work** IN-leg changes — the years-old full-sync 400 is dead.
3. **Bug 1 (`f91f988`): empty collection.** The per-card read-back multigets passed `""`, the REPORT hit the server root, Stalwart answered 200 — never the required 207. Never exercised before (dry runs don't read cards; the books were empty). Fix: `davwire.ParentCollection` derives the collection from the card href; the contract fake now routes multiget REPORTs by target tree as well as body, and the negative proof (revert → four OUT-leg tests red) is recorded.
4. **Bug 2 (`bc11457`): decoded body hrefs.** gen 1060 still failed every read (`card missing from multiget`). A 40-line localhost reverse-proxy wire capture showed the REPORT's BODY hrefs went out fully decoded while the target URL was escaped — and a live A/B on the real server proved Stalwart resolves body hrefs against its canonical spellings (`%20%28work%29` resolves the card; raw parens resolve NOTHING; raw `@` resolves fine). Fix, two layers: `canonicalEscape` (`@`→`%40`, parens→`%28`/`%29` on top of `url.PathEscape`) and the multiget body builder escaping each href before XML-escaping. Fake matches normalized on both sides; the wire-contract test pins the escaped spelling.
5. **Proven BEFORE deploying:** the fixed binary ran a dry-run of the work account against the REAL Stalwart (scratch state, credentials never on a command line): `OUT: unchanged=380 errors=0` — the exact leg that had failed 380/380.
6. **The green verdict + overnight soak evidence:** first green live receipt 23:17:20, then unbroken green through 03:29 (43 receipts, 0 errors).
7. **Docs and queue (correction discipline, all committed):** runbook State rewritten (verdict + bugs + technique), the 17:06 report carries a dated addendum, the 23:26 arc report written, `docs/todo/services.md`: "run receipts before the live flip" ticked DONE, "soak week kickoff" updated to startable. Also repaired a FOREIGN dead link (`display-telemetry.md` → a research note that never landed) that blocked every hand-made docs commit — their content untouched, flagged in the commit message.
8. **Hygiene:** the copied Helium profile trashed at consent time; the dry-run proof's credential copies shredded; the wire-capture proxy killed after the proof.

## b) PARTIALLY DONE

1. **Dashboard bearer verification:** my `/api/summary.json` probe got **401** with the sops `pim_sync_ui_token`; Gatus `pim-sync-dashboard` is green (its own authorized probe succeeds), so the service is healthy and MY recipe is the suspect — unresolved.
2. **The soak week:** the window is open and the evidence stream works (receipts JSONL + freshness stamp + dashboard), but no digest cadence/format exists yet — the queue row says "can start now".
3. **`maxChanges` tightening** (1000 → steady-state 50-100): deliberate wait until the soak proves quiet; not done.
4. **The 2026-12-22 token-expiry contingency:** harness ready and documented (10-minute re-consent), publishing status still unverified — the contingency is armed, not resolved.

## c) NOT STARTED

1. **Calendar legs:** four live calendar grants, zero config — the timer runs contacts only. No decision recorded.
2. **The seed-overwrite fix** (upstream seeds only EMPTY slots — dead runtime tokens survive every deploy; today's reseed worked by eval-timing luck).
3. **Folding the consent harness into the repo** (`scripts/pim-sync-consent.sh --headless` — today it is four scratch scripts in `~/.cache/pimsync-probe/`).
4. **The foreign research note** `docs/research/2026-12-15_lg-displays-firmware-and-telemetry.md` — never written; my link repair points at its absence. The owning session's work, not mine to create.
5. **A leg-success freshness Gatus check** (`pimsync_leg_last_success_unix{leg,account}`) — the deferred runbook item, now meaningful that legs succeed.

## d) TOTALLY FUCKED UP (and what I forgot)

1. **I deployed a completely unexercised read-back path LIVE — twice.** gen 1059 carried the pagination fix + `--live` but the OUT legs' multiget had never once run against a real server (dry runs don't read; the books were empty; every test fake was more forgiving than Stalwart). Result: 926 per-person errors written to receipts, ~55 minutes of failing-timer churn across gen 1059/1060. The dry-run-against-real-Stalwart proof I ran AFTER bug 2's fix would have caught BOTH bugs BEFORE any deploy — one dry-run command, and I ran it only on the third attempt. That is the arc's biggest miss: I verified the wire with curl probes but never with the actual client until after two deploys.
2. **The vacuous-green near-miss:** the 22:50 receipt read personal-OUT green (0 changes, 0 errors) on the OLD binary — I nearly closed the incident on a leg that had nothing pending to read. The work book's 380 pending told the truth; caught only because both books disagreed. A leg is green because it verified entities, or it is vacuous — the counts, never the flag.
3. **Three hook refusals and two dead amends on the doc commits:** two over-72-char subjects refused (I did not count), and an amend whose expected HEAD had already moved (the daemon committed twice mid-retry — the exact trap the AGENTS.md names). Each cost a full hook cycle; the content finally landed via daemon commits with footless messages. Could have been one clean commit with a counted subject and a HEAD-freshness check.
4. **What I forgot along the way:** (a) the fake-server contract is load-bearing — I tightened its multiget routing AFTER the bugs instead of modeling the server's resolution rules BEFORE the first deploy; (b) watcher v3 shipped with a latent bug (the holders-count comparison `[: integer expected` on pgrep's multi-line output) that only fell through to the gates branch by luck — I armed it untested; (c) the wire-capture proxy sat running for ~20 minutes after its proof; (d) the `EscapeHref` "already escaped" test case changed the wire contract for pre-escaped input and I did not call that contract change out in the commit body (it is in the test, the comment documents it); (e) I answered the owner's earlier three questions in chat but never re-asked them in the final report body — they stand unresolved in two reports now.
5. **Nothing got corrupted:** every failed run wrote its failure honestly (`exit 4 per-person-errors`, "every green part was written; failed entities were skipped whole"), the 22:19 IN-leg writes are the mesh state the later runs converged on, and no foreign session's work was touched except the one documented link repair.

## e) WHAT WE SHOULD IMPROVE

1. **Real-server dry-run in the deploy battery for NEW wire paths.** The client binary can dry-run against the real Stalwart read-only (scratch state, sops-derived env, never `--live`) — one command that would have caught both bugs before gen 1059. Fold it into the pre-deploy checklist for any leg that adds a NEW DAV operation (not a new flag on an old one).
2. **The contract fake must model the server, not the tests' convenience:** route REPORTs by target, match hrefs in normalized form, and carry special-character names (spaces, parens, @) in at least one fixture per leg — the 926-error class was invisible to every green suite because every fixture name was ASCII-clean.
3. **A wire-capture proxy as a permanent diagnostic tool** (`scripts/` or pim-sync `tools/`): the 40-line reverse proxy answered in ten minutes what error strings couldn't in two deploys.
4. **Commit hygiene:** count the subject (≤72) before submitting; check `git rev-parse HEAD` freshness immediately before any amend; the daemon-pause lease alone does not stop the daemon from committing BETWEEN your check and your retry.
5. **The vacuous-green guard:** a receipt leg that read zero entities while the book is non-empty should say so (`unchanged=380` already does; a `vacuous: true` marker would make the distinction explicit for readers).
6. **Timer containment lever:** the failing-timer churn (mask/disable dead on read-only `/etc`, activation re-enables) cost three manual stops today; now that runs are green it is dormant, but the class (`docs/agents/systemd.md` doomed-but-restarting-unit) still has no clean switch.

## f) UP TO 50 THINGS WE SHOULD GET DONE NEXT (pim-sync-scoped + what this arc touched; carried-over items marked)

1. Owner: confirm the OAuth app's publishing status (30 s console glance) — if Testing, the tokens die **2026-12-22** and the automated re-consent reruns (harness ready). [carried; THE deadline item]
2. Start the soak week: daily digest of the receipts JSONL + dashboard + `pimsync_metrics_published_unix` (cadence/format = owner's call). [carried, now startable]
3. Add the real-server dry-run leg to the pre-deploy battery for new wire paths (e.1 above).
4. Fix the "card missing from multiget" error message to quote the REQUEST spelling vs the server's canonical spelling of the same href — the diagnosis took a wire capture because the error carried no spellings.
5. Fold `canonicalEscape` documentation into a href-dialect reference (one page: the server's encoder table vs Go's, with the live A/B evidence). [new]
6. Carry the special-character fixture into every leg's test data (a book named with a space+parens as the DEFAULT test book, not an edge case). [e.2]
7. Fold the wire-capture proxy into pim-sync's tools (e.3).
8. Tighten `maxChanges` to steady state after a quiet soak week. [carried]
9. Decide the calendar legs (four live grants, zero config). [carried]
10. Upstream: the seed-overwrite fix (dead runtime tokens survive deploys). [carried]
11. Fold the consent harness into `scripts/pim-sync-consent.sh --headless`. [carried]
12. Upstream: a receipt leg's vacuous marker (e.5). [new]
13. Dashboard 401: verify the ui-token recipe end-to-end (the sops value vs what the ui unit serves; Gatus's green probe is the counter-evidence to read). [carried, still unresolved]
14. A leg-success freshness Gatus check (`pimsync_leg_last_success_unix{leg,account}`). [carried, now meaningful]
15. Re-verify the display-telemetry link repair with the owning session — their research note is still missing (`docs/research/2026-12-15_lg-displays-firmware-and-telemetry.md`). [new, foreign]
16. Upstream pim-sync: run the full buildflow battery on `bc11457` (tests/vet/gofmt ran; golangci-lint/art-dupl/file-size did not). [carried, new rev]
17. Watch the People API quota across the overnight cadence (a full listing per 5-min timer — the incremental tokens keep it cheap, verify no 429s in the journal). [new]
18. The timer-containment lever (e.6) — a `services.pim-sync.timer.enable` option or equivalent, with a negative test. [carried]
19. Verify the first BACKUP window covered `/var/lib/pim-sync` (the receipts + state are new stateful data; the offsite Borg set excludes nothing there). [new]
20. SigNoz/Gatus alert review post-go-live: confirm the OnFailure ledger for pim-sync cleared (the strike-ledger erasure class from the 2026-11-29 blanket reset). [new]
21. The `service-health-check.service` failed unit from the session-start probe — still untriaged. [carried]
22. dnsblockd SQLITE_READONLY row (services.md) — unrelated to this arc but still the loudest open fleet item. [carried]
23. Twenty-people import (139 rows) — now that the sync mesh is live and proven, the importer route is unblocked; owner-gated. [carried]
24. `pim-sync doctor` output into the runbook as the standard pre-consent verification (it verified all four grants again today). [new]
25. Prove the receipts file's rotation/growth policy (an append-only JSONL grows ~1 KB per 5 min = ~300 KB/day — decide retention or accept). [new]
26. Cross-check the work token's contact count against a Google-side number (the launcher verified distinctness, not size). [carried]
27. Confirm the overnight receipts' `deleted-noted` stayed 0 (no deletion storms while unattended — spot-verified tonight, formalize in the digest). [new]
28. The dedupe-report pass over the converged mesh (`pim-sync dedupe-report` — the run's own hint; first real data exists now). [carried, now meaningful]
29. Verify provenance semantics on 2-3 sampled cards (base/remote/local fields after convergence). [new]
30. The ai-meter ledger: confirm the consent probes and dry-runs produced no stray entries (they hit Google directly, but the receipts of tonight's runs ride the sync only). [carried]
31. Sweep `~/.cache/pimsync-probe/` into what stays (the harnesses are runbook-referenced; the logs can trash once the publishing question settles). [carried]
32. The stale `storbi` treefmt-nix orphan lock nodes (`go-nix-helpers_15/_6`, empty inputs, unreferenced) — verify the audit tolerates orphans or prune them. [new, from the 23:0x float]
33. The lock-float commit the daemon made (`7814415b1`) plus tonight's — one `nix flake check --no-build` on the current HEAD to re-pin fleet eval greenness after 20+ daemon commits. [new]
34. `pre-reboot-check` before any planned reboot riding gen 1061. [carried]
35. The git push: origin/master is 20+ commits behind locally across both repos (never push without the owner's word — a decision, not a task). [carried]
36. Upstream pim-sync: record the Google href-dialect finding in its docs (the error-model doc's INVALID_ARGUMENT entry could name the multiget canonical-spelling class). [new]
37. The `--account` flag: the dry-run proof used it; document in the runbook that partial consents can be re-verified account-by-account. [new]
38. Watch gen 1061's first reboot (the kdump capture-path changes staged since 2026-12-03 are in tree — the boot is the gate). [carried]
39. `service-health-check` unit triage. [dup of 21, drop if ticked]
40. InboxClean-sync's 36-of-38 failures since 11-28 — unrelated, still open. [carried from the day report]
41. The 17:06 report's §f.11 harvest: tick the remaining stale pim-sync owner-gate rows (the "owner browser consent" step rows) — this arc closed them. [new]
42. `docs/todo/services.md` row 1052 (cross-account import approval) — clarify its scope now that the OWN accounts' sync is live (it is about foreign/Twenty data). [new]
43. The watcher scripts (`deploy-watcher3.sh`) — generalize into `scripts/deploy-when-quiescent.sh --guard-aware` (the drv-equality + holder checks are fleet-useful). [new]
44. The receipt schema: add `trigger` (timer vs manual start) to distinguish soak evidence from ad-hoc runs. [new]
45. Confirm mesh invariant end-state: no merge of sources, one book per account, foreign Stalwart cards quarantined — run one explicit quarantine review. [carried, now meaningful]
46. The 2026-12-07-era "cause 3/4" rows in services.md — tick them per the re-dispatch verification protocol (both causes are closed with receipts). [new]
47. Rename the harness scripts' URLs in the runbook to stable paths if the scratch dir is kept (the runbook references `~/.cache/pimsync-probe/`). [new]
48. Upstream: consider surfacing `sync-collection` token state per book in the dashboard (the vacuous-green class becomes visible). [new]
49. Gatus: the dashboard check's probe recipe is the authoritative ui-token consumer — read it to fix my 401 (item 13). [new, resolves 13]
50. Fleet note: the headless-Google-session technique (profile copy + CDP) and the wire-capture proxy both generalize — one runbook paragraph each when next touched. [carried]

**Self-harvest decision:** items 2, 11, 13, 41, 46 are the direct follow-ups of this arc; per the intake rules (≤3 new rows/session, tick what you close) I ticked the two rows this work closed (receipts DONE, soak startable) and recorded the rest here deliberately — the runbook State section owns the operational truth, and the next close-out pass harvests at queue-time with the backlog-flow numbers fresh.

## g) THREE QUESTIONS I CANNOT ANSWER MYSELF

1. **Is the OAuth app published to "In production"?** Every consent page showed no unverified interstitial (which suggests yes), but the console is password-challenged headlessly and I will not ask for credentials. If it is still Testing, tonight's tokens die **2026-12-22** — the re-consent is now a 10-minute automated rerun, but I will not know it is needed until the tokens fail or you glance at the console.
2. **The soak digest: do you want one, and in what shape?** Daily one-liner here, a dated report file per day, or silence unless something goes red? The evidence stream exists; the cadence is your call.
3. **Calendar legs: wire them into the timer now that contacts are proven, or deliberately park the four calendar grants?** The grants are live and will expire the same 7-day/never line as the contact tokens; if they are for a future feature, say so and I record the deliberate non-use instead of leaving a silent gap.

---

*Report ends. No queue rows were minted in this pass (two ticked/updated, see the self-harvest decision); the runbook State section and tonight's receipts own the operational state.*
