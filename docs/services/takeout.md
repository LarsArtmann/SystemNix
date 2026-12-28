# Google Takeout — Auth & Download Runbook

Fleet context lives in the TODO library (`docs/todo/services.md`), the registry
(`scripts/takeout-accounts.tsv`), and the fleet plan
(`docs/planning/2026-11-13_multi-account-takeout-fleet-plan.md`). This runbook
owns the ONE hard mechanical lesson of the pipeline: **the rart wall** —
distilled from the racedriver8k marathon
(docs/status/2026-11-11_20-58_takeout-g1-auth-marathon-full-status.md §e3).

## The rart wall (read FIRST, every account)

Google wraps Takeout download URLs in an **interactive re-auth interstitial**:
requesting a part URL with ANY non-browser client returns a `302` whose
`Location` carries `rart=` among its params (typically
`passive/osid/continue/followup/rart`). Proven dead ends — all bounce
identically, do NOT retry this arms-race:

1. curl + cookie jar + fresh `rapt`
2. curl + SAPISIDHASH auth + Origin/Referer/Chrome UA parity
3. headless real Chromium with cookies VERIFIED applied (21 cookies, UA override)
4. `curl_chrome150` TLS/HTTP2 impersonation (curl-impersonate)

The wall is NOT a cookie/fingerprint problem — Google demands a live
password step-up for Takeout exports. **One 302 dump answers this**; the
3-hour client arms-race that preceded the discovery was the avoidable cost.

## Step 1 — the rart-first probe (one command diagnostic)

```bash
bash scripts/takeout-probe.sh <staging-root>
```

The probe's FIRST action is a `--max-redirs 0 -D -` dump of the first export
URL (param-NAMES only — never URL values, never cookies):

- `PROBE: RART WALL — 302 Location params: …` (exit 5) → go to the
  owner-browser flow below. Do not try harder clients.
- `302 without rart` or a direct 200 → the bulk probe continues normally
  (smallest un-held part, zip magic + exact size → installs it).

## Account flow (distilled from racedriver8k)

1. **Request the export** at takeout.google.com; note the expiry (racedriver8k
   export: 2026-11-18 03:13). Register the account + staging root in
   `scripts/takeout-accounts.tsv` (the account column is the page's e-mail; the
   intake gate matches it). Create the staging root before the owner's browser
   points at it: the parent `google-takeout` on the pool is root-owned, so a
   plain `mkdir` as the user fails;
   `sudo -n install -d -o lars -g users -m 700 <root> <root>/{zips,logs,extracted}`.
   Before the request, know what a Takeout does
   not contain (reported 2026-12-19 by a search of support.google.com, not a raw
   read; re-read answers 9666875 and 3024190 before relying on it): the Locked
   Folder and the trash are left out (move what you need out of both first),
   archived items are included, partner-shared items only when saved to your
   library.
2. **DOM save**: open the export/download page in the OWNER's logged-in browser
   and save it (Ctrl+S, HTML). Do NOT dictate a filename — the browser default
   ("Google Takeout.html") is fine; intake is glob-based (next step).
3. **Intake (glob, not magic filename)**:
   `bash scripts/takeout-intake.sh --account <account>` installs ANY
   takeout-looking `.html` from `~/Downloads` as `<staging>/links.html`
   (validated, 0600), then extracts the href-form URIs (`i=0..N`, shared
   `rapt`) into `href-uris.txt` → `urls.txt` and writes `parts.tsv` (part →
   expected bytes → file name).
4. **Owner-browser downloads** (the ONLY path through the rart wall): the owner
   opens `<staging>/download-all.html` in that browser, sets its download dir
   to `<staging>/zips` and clicks the parts top to bottom, or the "Download
   all" button once (that button's behaviour against Google's endpoint is
   unproven; the single links are the fallback). The page is rendered by
   `bash scripts/takeout-download.sh <staging> render-page`, which
   `takeout-download.sh <staging> ingest-html` also runs at its end: one
   link per part in page order with file name and size, mode 0600 because it
   carries the signed URLs, and it refuses a link count that differs from
   the part count. The `takeout-g1-rename` loop folds raw `takeout-*.zip`
   names into `part-NN.zip` (CRC-checked via `unzip -t`).
5. **Post-first-part**: optionally re-run `takeout-probe.sh` — if the owner's
   re-auth elevated the shared session, remaining parts may go scripted
   (deliberately opportunistic; never assume it).
6. **Verify (G2)**: `bash scripts/takeout-verify.sh <staging>` — CRC over the
   declared parts (from `parts.tsv` filename column), product coverage,
   per-product size bands. Background it, it is hours for large exports.
   An account manifest (export-page product list) upgrades completeness
   from UNPROVEN to proven: `--manifest scripts/takeout-manifests/<account>.products.tsv`
   (tab-separated `product / expected-size / present`; racedriver8k is the
   first resident there). With a manifest in play, a folder the manifest
   does not list is a hard FAIL (the manifest is proven partial) — without
   one, expectations self-derive from the zips with a loud UNPROVEN WARN.
   `--no-hash` skips the SHA256SUMS pass for quick re-runs.

## After the download: extract, import, audit (G3, G3.5)

1. **Import the Photos product only** (the default since 2026-12-19):
   `bash scripts/takeout-ingest-photos.sh <staging> --dry-run`, then without.
   `INGEST_SCOPE=photos` feeds immich-go the extracted product tree
   (`extracted/Takeout`; `takeout-extract.sh --members 'Takeout/Google Photos/*'`
   makes it from the declared zips when it is absent, and a dry-run without it
   prints that plan and uploads nothing). The whole-zip feed that ran before
   put 238 Drive images into the photo library on 2026-11-15; `INGEST_SCOPE=all`
   keeps it for a replay.
2. **Stacking**: RAW+JPEG and HEIC+JPEG pairs arrive stacked with the JPEG as
   the cover, bursts arrive stacked (`INGEST_MANAGE_RAW_JPEG`,
   `INGEST_MANAGE_HEIC_JPEG`, `INGEST_MANAGE_BURST`; the three values are passed
   explicitly, so immich-go's default does not decide). The `Keep*` values of
   immich-go upload one format and skip the other: the wrapper refuses them, the
   importer never drops a file. The import key carries `stack.create`. The
   2026-11-15 run passed no stacking flag and left 870 RAW+JPEG pairs side by
   side.
3. **Audit by content (G3.5)**: the wrapper runs
   `scripts/takeout-audit-immich.sh <staging>` after a clean upload and exits
   1 on a FAIL (`INGEST_SKIP_AUDIT=1` skips it and says so). Every file of the
   Photos product that is not a JSON sidecar, an extension-less component
   included, is joined to an Immich asset by the SHA-1 checksum; taken time
   (1 s), place (0.0001 deg), description and favorite are compared with the
   sidecar. A file in no asset, or a difference, is a FAIL. The key needs
   `asset.read` and travels in a 0600 header file, never in argv. Standalone:
   `bash scripts/takeout-audit-immich.sh <staging> [--source auto|extracted|zips]`.
   Not covered: albums, tags, stacks, files without a sidecar. Worked
   example: the G3.5 addendum of the helpless.ai staging's
   `verification-report.md` (1,755 of 1,755 files, PASS).
4. **immich-go on PATH**: a system package on evo-x2 since 2026-12-20
   (`platforms/nixos/system/configuration.nix`, live from the next deploy).
   Until then, or on another host, build the locked one and put it first on
   PATH: `nix build --no-link --print-out-paths
   github:NixOS/nixpkgs/<rev of the nixpkgs input>#immich-go`, then
   `PATH=<that path>/bin:$PATH bash scripts/takeout-ingest-photos.sh ...`
   (2026-12-20: `kbcig4salwqav2bvd3ix8djibmivgmif-immich-go-0.32.0`). The
   wrapper's own fallback, `nix shell nixpkgs#immich-go`, takes the registry's
   nixpkgs, whose version can move.
5. **The first run on a new export is the test of the test**: the stacking
   flags were proven against a stub immich-go and the documentation; the real
   0.32.0 accepted the wrapper's whole command line in a dry run on 2026-12-20
   (a copied subset of the helpless.ai extract: 8 assets, all known to the
   server, every flag `origin=cli`). Not proven before that first run: a stack
   made on a real upload. So sample first: extract two or three album folders
   with RAW+JPEG pairs into `extracted/Takeout/Google Photos/` (the wrapper
   feeds what is there and extracts only when the tree is absent), run the
   wrapper once without `--dry-run`, read the stacks in Immich and the audit
   line, then run `bash scripts/takeout-extract.sh <staging> --members
   'Takeout/Google Photos/*'` for the rest and the wrapper again (files the
   sample run uploaded are `server has duplicate` the second time). Record
   immich-go's log lines and the AUDIT line in the staging's
   `verification-report.md`.
6. **An extension-less motion photo video is an `unknown file` to immich-go**:
   it uploads no `PXL_….MP` without an extension (`reason=useless file`,
   2026-11-15 and the 2026-12-20 dry run). Its bytes still reach Immich as the
   live-photo video that Immich cuts out of the sibling `.MP.jpg` when it
   ingests it (`<name>.MP.mp4`; checked 2026-12-20 with the metadata search on
   the helpless.ai file), and G3.5 joins it by checksum. A FAIL on such a file
   means no JPEG sits beside it: a hand decision, never an importer fix.

## Fleet status (one command)

```bash
bash scripts/takeout-status.sh            # table: parts N/M, ledger, preflight, last verify
bash scripts/takeout-status.sh --account <a>
```

One line per registered account (from `scripts/takeout-accounts.tsv`): parts
present/declared, ledger rows + bytes, the `takeout-dedup balance --preflight`
verdict (PASS/FAIL/SKIP — SKIP means no zips downloaded yet, G1 outstanding),
and the staging's last verification-report stamp (G2 GREEN/FAIL + date).

## Post-deploy battery (§25)

`scripts/post-deploy-check.sh` carries a Takeout leg: the Immich key
converger's output is asserted (env file 0400 + key line, the
`takeout-import (nix-managed)` api_key row with 16 permissions via
sudo+setpriv psql, WARN-skip without sudo), the mint/converge journal
markers (fresh mint this deploy window, else mint-or-converge inside 30h —
daily timer + 6h jitter), and the balance `--preflight` sweep over every
registered staging with downloaded zips (a MISMATCH blocks any import).

## Traps

- **Never instruct a filename** in the handoff — glob intake exists precisely
  because the browser's default name won what the watcher watched.
- **Sort keys must be bounded**: `sort -n` on tab-joined lines mis-sorts
  (racedriver8k probed the wrong part once); sort by an explicit field.
- **State claims carry the verifying command's output** — "part already held"
  with an empty `zips/` was a red-probe exit, not a hold (§d.1).
- **Trim the cookie jar to the needed domain set on arrival** — probing with a
  full browser jar leaks unrelated cookies into the staging root.
- rart walls recur on EVERY new export request (7-day clock restarts + a NEW
  wall), so this runbook applies per-cycle, not once per account.
- **A sidecar belongs to exactly one file**: pairing by name prefix lends a
  sibling's JSON to a shorter name (`PXL_20211106_102753356.MP`, a motion
  photo video shipped without an extension, took the place of
  `PXL_20211106_102753356.MP.jpg`). Accept `<media>.supplemental-metadata.json`,
  `<media>.json`, then `<media>(n).json`, nothing else.
- **Immich 3.4.3 lists archived assets twice**: the main search listing already
  contains them and the `visibility: archive` listing returns them again
  (1,400 of 1,400 on 2026-12-19). Count assets by id before comparing totals.
- **A Takeout zip holds every product**: `from-google-photos` on whole zips
  uploads what it finds anywhere in them. Feed it the extracted product tree.
- **immich-go skips an extension-less motion photo video** (`unknown file`),
  and the audit still finds it: it is the live-photo video Immich made from the
  sibling JPEG (section "After the download", point 6).
