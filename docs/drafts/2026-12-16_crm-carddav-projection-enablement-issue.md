Title: The carddav projection is built but off: crm.home.lan shows nobody from the 926 contacts pim-sync synced into Stalwart

## Problem

pim-sync went live on 2026-12-15 and synced both Google accounts into Stalwart: 546 personal + 380 work cards, four green legs, receipts at `/var/lib/pim-sync/receipts/sync-contacts.jsonl` (43 consecutive green runs overnight, gen 1061). The mesh row for this projection (`docs/DATA-MESH.md` §2, "Kith people projection") has been code-complete since 2026-10-30 — `crm-server -carddav-projection`, one-shot, per-account, links not copies — and `docs/ops/CARDDAV-PROJECTION.md` documents it. It is off by default and has never run against the live mesh, so `crm.home.lan` shows nobody from the owner's actual address book: the journal's people view is empty of the 926.

## Why this matters now

The 2026-10-29 amendment moved the Contacts truth owner to Stalwart precisely because the journal held zero people (the free window before data lands). That window closed on 2026-12-15: the cards are in the hub, relations and deals still reference a projection that has never been populated, and every new Google contact widens the gap while the sync keeps running every 5 minutes.

## Ask

1. Run the projection for both accounts (default book `Contacts` + `-carddav-in-account work` for `Contacts (work)`), idempotent by key, DAV sync-token state outside the journal as documented.
2. Wire a cadence — the one-shot fits a systemd timer beside the sync (or into pim-sync's flow); OnFailure already has the alert routing pattern.
3. Re-point the doc: `docs/ops/CARDDAV-PROJECTION.md` still shows `https://pbx.artmann.tech` as the example DAV URL — that host is the retired telephony app; the DAV endpoint is `https://mail.artmann.tech` since the 2026-12-07 pim-sync fix (SystemNix gen 1042).

## Evidence

- DATA-MESH §2 row "Kith people projection": IN one-way read-only, join key `carddav-in:<account>` (vCard UID), machine actor `bot:carddav-projection`, match ladder reused, journal never writes back.
- The live mesh: `systemctl cat pim-sync.service` ExecStart `sync-contacts --live --max-changes 1000`; books at `/dav/card/bot.pim-sync%40larsartmann.cloud/` hold 546 + 380 cards (PROPFIND counts, 2026-12-16 00:0x).
- The retired-host doc line: `docs/ops/CARDDAV-PROJECTION.md` "Run (one-shot)" example.

💘 Generated with Crush
