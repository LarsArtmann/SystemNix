Title: Same human in Google personal AND Google work is invisible: no cross-account duplicate view exists

## Problem

The contacts mesh syncs two Google accounts into two separate Stalwart books by design (one book per account, no merge; DATA-MESH §1). The journal's match ladder (`internal/gcontacts`: external ID → email → name+company → create) keys external IDs per-account (`carddav-in:personal` vs `carddav-in:work`), so the same human arriving from both accounts becomes two journal rows whenever their emails differ — and nothing in the CRM surfaces that they are the same person.

`pim-sync dedupe-report` already computes exactly this analysis on the Google side (read-only, nothing merges): shared email = strong candidate, normalized name+org = weaker. Live run tonight (2026-12-16, both accounts, 546 + 380 people):

- **3 cross-account pairs**, all email-match: Colin Geith (`colin.geith@live.de`), Felix Becker (`felix.becker@juhn.com`), Mateusz / Matthew Parol (`mateusz.parol@alior.pl`)
- 4 within-personal pairs, 11 within-work pairs (recruiter boilerplate and agency clones dominate the name-org class)
- 18 candidate pairs total; nothing merged or written

Same-email people like those three collapse to one journal row automatically once the carddav projection runs (the ladder's email step is namespace-agnostic). The class with no signal anywhere is **same human, different emails** — a personal address and a work address — which only the name+org heuristic catches, and only in the pim-sync CLI today.

## Ask

1. Surface cross-account duplicate candidates in the people view (a badge, a filter, or a report door — the shape is yours), fed by the dedupe heuristics: shared email strong, normalized name+org weaker.
2. Ground the candidates in the journal, not a second Google listing: once the carddav projection links both accounts' cards (the same-email cases above collapse automatically), the journal holds both rows and can pair them by the same heuristics.
3. Keep the ladder's contract: candidates are findings for the owner's review, never an automatic merge (the dedupe-report's own rule; principle #1 — no second truth owner).

## Evidence

- `pim-sync dedupe-report` output 2026-12-16 02:5x: "18 candidate pair(s) across 2 account(s); nothing was merged or written" (the full listing is in this session's evidence, reproducible with the command).
- The per-account namespace keys: DATA-MESH §2 "Kith people projection" row, join key `carddav-in:<account>`.
- The ladder's email step collapsing same-email cross-account cards: `docs/ops/CARDDAV-PROJECTION.md` "Match ladder reused (internal/gcontacts): external ID → email → name+company → create".

💘 Generated with Crush
