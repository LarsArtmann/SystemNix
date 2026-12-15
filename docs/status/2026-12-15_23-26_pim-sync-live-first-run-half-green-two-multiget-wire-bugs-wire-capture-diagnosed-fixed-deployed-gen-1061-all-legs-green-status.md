# pim-sync LIVE: first run half-green exposed two multiget wire bugs, wire-capture diagnosed, fixed upstream and deployed through generations 1059-1061, all four legs green — status report

**When:** 2026-12-15 23:26 CET (the evening arc: 22:09 → 23:26, continuation of the 17:06 report, which carries an addendum naming what moved)
**Scope:** landing the go-live deploy the watcher held all afternoon, the first live run's failure class, the two upstream fixes, and the final green verdict.
**Tree:** SystemNix gen 1061 deployed 23:18:56 (rc 0, boot-entry anchored); pim-sync origin/master at `bc11457` (three commits today: `310fdd3` pagination, `f91f988` collection, `bc11457` body hrefs); all deploys through `nix run .#deploy`, every rc=0 with `✓ Boot-entry anchored`.

## a) FULLY DONE

1. **The deploy landed three times today, all clean.** gen 1059 at 22:25 (watcher v3 fired after the foreign 18:39 deploy finished; drv-equality guard added to the watcher), gen 1060 at 22:54, gen 1061 at 23:18. Each anchor-verified, boot entry green.
2. **The pagination fix works in production.** The 22:19 first LIVE run: `contacts-in` personal landed **546 changes**, work **380** — the years-old full-sync 400 is gone for good.
3. **Bug 1 root-caused and fixed (`f91f988`):** the per-card read-back multigets passed an EMPTY collection, so the REPORT landed on the server root → Stalwart answered 200, not the 207 multistatus the wire requires → `multiget : status 200` for all 926 cards. The path was never exercised (dry runs don't read cards; the books were empty; the contract fake routed multigets by body alone). Fix: `davwire.ParentCollection` + the fake now routes multiget REPORTs by target tree too — proven to bite (reverting the call sites fails four OUT-leg tests).
4. **Bug 2 root-caused and fixed (`bc11457`) with a wire capture:** gen 1060 still failed every read with `card missing from multiget` — a localhost reverse-proxy wire capture showed the REPORT's BODY hrefs went out fully decoded (`Contacts (work)`, raw space) while the target URL was properly escaped. Stalwart resolves body hrefs against its canonical spellings (`%28`/`%29`). Live A/B: `%20%28work%29` resolves the card, raw parens resolve NOTHING, raw `@` resolves fine. Fix, two layers: `canonicalEscape` teaches `EscapeHref` the server's dialect (`@`→`%40`, parens→`%28`/`%29`), and the multiget body builder escapes each href before XML-escaping it. The fake matches normalized on both sides; the wire-contract test pins the escaped spelling.
5. **Proven BEFORE deploying:** the fixed binary ran a DRY-RUN of the work account against the real Stalwart (state redirected to scratch, credentials never on a command line): `OUT: unchanged=380 errors=0` — the exact leg that failed 380/380.
6. **The go-live verdict (23:16 run on gen 1061):** first fully green LIVE receipt — all four legs green, exit 0, work book converged `unchanged=380`; Stalwart books hold **546 + 380 = 926 cards**; metrics published; both Gatus checks (`pim-sync-dashboard`, `pim-sync-metrics-published`) green in its sqlite. The 5-minute timer now runs green instead of exit-4-failing every tick.
7. **Docs + queue updated (correction discipline):** runbook State section rewritten (the live verdict, the two bugs, the technique), the 17-06 report carries a dated addendum naming what moved, `docs/todo/services.md`: row "run receipts before the live flip" ticked DONE (the receipt is live), "soak week kickoff" updated to startable.

## b) WHAT I ALMOST GOT WRONG (and the lesson)

1. **The vacuous green that nearly closed the incident early.** The 22:50 receipt read personal-OUT green with 0 changes and 0 errors — on the OLD binary. That leg had nothing pending to READ (its sync token had advanced past the 22:19 writes), so the multiget never ran and the green was empty, not earned. The work book still had 380 pending and told the truth. Lesson applied: a leg is green because it verified its entities, or it is vacuous — check the entity counts, never the flag alone.
2. **The fake is a contract, not a courtesy.** Bug 1 survived the full suite because the fake answered any multiget REPORT with 207 regardless of target; bug 2 would have been invisible even with target-routing (the fake matched body hrefs as raw strings against escaped stored keys, and the test hrefs carried no special characters). Both fakes now model the server's real resolution rules, and the negative proof (revert the fix, watch four tests fail) is the standard.
3. **`url.PathEscape` is not the server's dialect.** Go escapes what RFC 3986 allows it to leave raw; Stalwart's canonical spelling encodes `@` and parens that Go leaves. Any wire spelling must round-trip through the SERVER's encoder, not the client language's default.

## c) STILL OPEN

1. **Publishing status of the OAuth app (owner glance, 30 s):** presumed In production (no unverified interstitial on any consent page), unverified. If still Testing, the 2026-12-15 tokens die **2026-12-22** and the consent harness repeats (10 min, documented in the runbook).
2. **Dashboard bearer recipe returned 401** on my `/api/summary.json` probe (the sops `pim_sync_ui_token` value was refused); Gatus `pim-sync-dashboard` is green, so the dashboard itself answers authorized probes — the discrepancy is in MY probe recipe, not the service. Worth one look when the dashboard is next verified by hand.
3. **Calendar legs**: four live calendar grants, zero config — the timer runs contacts only. Decision row, not work.
4. **`maxChanges` tightening to steady state (50-100)** after the soak proves quiet — currently 1000, deliberately sized for the first full sync.
5. **Soak week** (queue row updated): legs are live; the daily evidence is the receipts JSONL + dashboard + freshness stamp.

## d) EVIDENCE

- Deploy logs: `~/.cache/pimsync-probe/deploy5.log` (gen 1059), `deploy6.log` (1060), `deploy7.log` (1061); watcher logs `watcher3.log`.
- Wire capture: `~/.cache/pimsync-probe/wire.log` (the proxy transcripts showing decoded body hrefs before the fix, escaped after); proxy source `~/.cache/pimsync-probe/proxy/`.
- Live A/B probes: `~/.cache/pimsync-probe/dav-workbook.sh` (PROPFIND 404 on the raw-paren spelling), the canonical-vs-raw multiget runs in the transcript.
- Receipts: `/var/lib/pim-sync/receipts/sync-contacts.jsonl` (the 22:19 half-green run, the 22:50 vacuous-green read, the 23:16 fully green run).
- pim-sync commits: `310fdd3`, `f91f988`, `bc11457` (all pushed); SystemNix lock floats committed (`7814415b1` + the 23:xx float).
- Scratch credentials (browser-profile token copies, DAV env copies) shredded after use; the copied Helium profile was trashed at consent time.
