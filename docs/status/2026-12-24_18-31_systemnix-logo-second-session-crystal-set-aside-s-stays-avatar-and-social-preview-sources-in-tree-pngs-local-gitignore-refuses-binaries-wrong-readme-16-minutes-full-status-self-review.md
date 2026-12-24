# The SystemNix logo, second session: the crystal is set aside and the landed S stays; the avatar and social preview sources are in the tree and their PNGs are local, because `.gitignore` refuses binaries; a wrong README committed for sixteen minutes; what is done, partial, not started, fucked up, to improve, next, three questions (2026-12-24 18:31)

Written on the owner's prompt ("FULL COMPREHENSIVE & DETAILED STATUS UPDATE", sections a to g, up to fifty next items, up to three questions) at 2026-12-24 18:31 CET (the `date` read) on `1f6555bde`, by the interactive session that was asked for "a proper logo for SystemNix, e.g. like crush-daily" and ran next to the session of the 08:06 report of this day. This is the second report on one logo; the daemon commits it. Its state: the S pack of the other session stays and is verified a second time; `docs/brand/avatar.svg` and `docs/brand/social-preview.svg` are in the tree since `1b736163a` and documented since `8afff43ec`; the two PNGs for the upload exist in this checkout only, ignored by git; nothing is uploaded; the 08:06 report still names another picture for the upload and is not annotated; master is level with `origin/master` as far as the last fetch knows.

## What this report verified, and what it did not

**Verified here** (commands run between 18:31 and 18:50 on `1f6555bde`; nothing below is from memory unless it is listed under that word):

- The tree: `git ls-files docs/brand` lists six files (`README.md`, `avatar.svg`, `logo-dark.svg`, `logo-light.svg`, `mark.svg`, `social-preview.svg`). `git status --short --ignored -- docs/brand` shows `avatar.png` and `social-preview.png` as ignored. `git status -sb` reads `## master...origin/master`, nothing ahead.
- The commits: `git show --name-only` of `1b736163a` (13:16:31, the two SVGs), `6b461ebe4` (13:18:32, `README.md`) and `8afff43ec` (13:34:49, `README.md`). All three are daemon commits with heuristic messages; the session committed nothing.
- The five SVGs: each parses (`xml.dom.minidom`); the ids are unique in each file (three in each file that carries the mark, four in `social-preview.svg`); every `url(#…)` and `href="#…"` resolves; no `<text>`; no line with trailing whitespace. The S is one path of 726 characters, SHA-256 prefix `2400880d10b8`, present verbatim in `mark.svg`, `logo-light.svg`, `logo-dark.svg` and `avatar.svg`. The wordmark's two paths (2713 and 852 characters) are the same in both lockups. The lockup nested in `social-preview.svg` equals the content of `logo-dark.svg`, ids and whitespace aside.
- The renders: resvg 0.51.0 (the store path `k05zj3dci…`) renders the two SVGs of the tree byte-identical to `docs/brand/avatar.png` (1024 by 1024, 27,789 bytes, SHA-256 prefix `fe797fc0bcea`) and `docs/brand/social-preview.png` (1280 by 640, 22,797 bytes, prefix `e83b756d3a0a`), at 18:49:49. The preview is fully opaque; the avatar's alpha is 0 only in the four corners outside the rounded tile (mean 0.959).
- The circle crop, with the instrument proven first (an opaque square reads 1.001): `docs/brand/avatar.png` reads 1.001, the circle is fully painted; `~/.cache/systemnix-logo/export/mark-1024.png`, the picture the 08:06 report names for the upload, reads 0.956, about 4 % of the circle is transparent. A vector control of the bordered tile of `mark.svg` (48 px margin, radius 240) reads 0.933.
- Favicon sizes: both marks rendered at 16, 24, 32 and 48 px, upscaled four times with nearest neighbour, viewed on a light and on a dark ground (`~/.cache/systemnix-logo/final-cmp.z8S0FX/light.png` and `dark.png`). The S reads as an S at 16 px; the crystal is a blob at 16 px and reads as a star from 24 px. That is an eye's verdict, not a measurement.
- Formatters and links: `prettier --check` (3.10.1, the treefmt binary) passes on `docs/brand/README.md` and on `docs/status/README.md`; `dprint check` on the same two files exits 0; `scripts/check-doc-links.sh` prints its OK line.
- `.gitignore`, lines 99 to 105: the comment "Binary documentation (should not be committed)" stands above `*.png` (line 100). Four PNGs under `assets/` are tracked all the same (`git ls-files '*.png'`).
- This session's transcript (`…/.crush/compaction/43e025c2-19d6-4304-8254-9affe68b5d1b/1798117268-79c1fc126521.txt`): the owner's answer at line 5781 reads "User provided: what looks best?". The session's first commands (lines 44 to 50) are `git log --oneline -15`, `git status -sb` and a search for logo files, in crush-daily and in SystemNix. At message 17 (line 1406) the session noted another session's uncommitted `README.md` and wrote that it must read that diff; the tool calls that followed read `theme.nix` and `AGENTS.md`, not the diff.
- The 08:06 report: sections f and g read (items 1, 3, 9 and 25; questions 1 and 2; "Twenty-eight items. Nothing was padded to fifty.").
- `CHANGELOG.md`: no match for `brand` or `logo` among its newest entries is the SystemNix pack (the newest match is dated 2026-12-23). `modules/nixos/services/caddy.nix`: five comments name branded error pages; none names the mark.

**From memory, not re-read** (the first 202 messages of the session were compacted; these rest on the checkpoint and on file times): the crystal's design and build (`~/.cache/systemnix-logo/`, scripts from `gen.py` at 00:19:08 to `build_brand.py` at 04:39:58, the pack in `dist/` at 04:39:59, `compare.png` at 05:20:58); the contrast ratios of the landed pack (dark 13.09 and 10.58 on `#0d1117`, light 7.99 and 3.18 on white); its renders in ImageMagick and librsvg 2.63.4; the two local PNGs viewed at about 13:45.

**Not verified here**: the gate (`nix flake check`, BuildFlow, `docs-gates`) was not run; the session changed markdown and SVG only, and the tree is busy. The lockup on the live GitHub page and on the Forgejo twin was not looked at. The other session's `social-preview-1280x640.png` was not viewed (its size and its missing alpha only). Which edit of `README.md` was uncommitted at message 17 is not established (`README.md` changed in `54c1acfe5` at 01:41:13, one line, and in `f671d04f4` at 04:14:03, the lockup). The marks were not seen at 16 px on a real display. Nothing was uploaded, annotated or harvested.

## a) FULLY DONE

1. **The mark is decided: the S stays, the crystal is set aside.** The owner answered the session's question with "what looks best?" (transcript line 5781); the session's judgment was the S, tonight confirmed from 16 to 48 px. The decision is recorded in `docs/brand/README.md`, "Considered and set aside" (`8afff43ec`). Nothing of the crystal is in the tree (`git ls-files docs/brand`).
2. **`docs/brand/avatar.svg`**: the S on a full-bleed tile (64 by 64, radius 14, no border), derived from `mark.svg` (the same S path). In the tree since `1b736163a`. A circle crop of its render is fully painted (1.001 on the proven instrument).
3. **`docs/brand/social-preview.svg`**: the dark lockup at four times its size, centred on a 1280 by 640 field that carries the tile's gradient. In the tree since `1b736163a`.
4. **`docs/brand/README.md`**: the two files in the Variants table, a Renders section with the two `resvg` commands and the reason for the full-bleed tile, the PNG policy, the open upload under "Not wired yet", and the set-aside crystal (`8afff43ec`). prettier and dprint agree on the file.
5. **The landed pack, verified a second time**: the five SVGs, as listed in the scope.
6. **The two PNGs for the upload**: rendered from the tree, byte-stable, viewed (`avatar.png` and `social-preview.png` in `docs/brand/` of this checkout; git ignores them).

## b) PARTIALLY DONE

1. **Repository picture and social preview.** What works: the sources are in the tree and the PNGs are rendered and checked. Open: the four uploads (picture and preview, GitHub and Forgejo). Blocker: GitHub offers no endpoint for either; both are settings pages. Effort: S, the owner's.
2. **One instruction for the owner.** The 08:06 report still says the choice between the marks is open (its item 1) and names `mark-1024.png` as the picture to upload (its item 3), a render that leaves about 4 % of a circle crop transparent. This report corrects both; the older report and its entry in `docs/status/README.md` are not annotated. Effort: S.
3. **The brand note in `AGENTS.md` (line 172)** names three canonical files; the two derived sources are documented in `docs/brand/README.md` only. Left alone on purpose: a 321 KB file that other sessions edit every few minutes. Effort: S, at the next touch.
4. **The crystal's files** exist in the shared cache only (`~/.cache/systemnix-logo/dist/`, three SVGs, and `compare.png`). Where they go, or whether they are dropped, is undecided (the 08:06 report, item 9). Effort: S, a decision.
5. **Harvest.** Section f of this report and the open items of the 08:06 report live in two files. Not run: the owner said to wait.

## c) NOT STARTED

1. **A dashboard tile** (`services.papdashboard.extraIcons`): PapDashboard has no SystemNix tile, so there is nothing to register yet. Wanted the day a tile exists.
2. **Variants**: a favicon-size mark, a monochrome and a `currentColor` mark, a stacked lockup. No surface asks for one today.
3. **The branded error pages of `caddy.nix`** (404 and 5xx): no line names the mark. Whether a SystemNix page should carry it was not decided; the file was read in the session and left alone.
4. **A guard for the brand's invariants.** The brand README asks that the S stay identical in its files and that no `<text>` return; no check enforces either. The flake was not searched for one.
5. **A CHANGELOG entry for the pack**: none among the newest entries.
6. **A licence note for the outlined typeface** (JetBrains Mono, SIL OFL 1.1): the brand README names the licence in its regeneration section; `docs/brand/` carries no notice file.
7. **The tracking result** of this session's `dist/lock-tr-*.svg` files (the wordmark's default tracking against +0.03 to +0.07 em): built, never written down.

## d) TOTALLY FUCKED UP

1. **Two sessions built one logo, and this session was the second.** The facts: this session's first file is `gen.py` at 00:19:08; it looked at the tree once, at its start, when nothing was there; the other session's pack landed at 04:00:34 (`adbc09a13`); this session wrote its final crystal at 04:39:59 and its comparison at 05:20:58, after that landing. Root cause: one request reached two sessions (by intent or not is not known), no claim marks a build as taken, both wrote into the same cache directory, and this session never looked at the tree again before it finished. Cost: about four hours of design, 202 messages and 205,775 tokens compacted, and two reports with opposite instructions for the upload. No damage to the tree. Mitigation: the S stayed, and the crystal is recorded as set aside.
2. **At message 17 the session held the clue and did not read it.** It saw another session's uncommitted `README.md` and wrote that it must read that diff; the next tool calls read other files. Which edit that was is not established. Had it been the lockup, one `git diff` would have ended the duplicate work four hours earlier.
3. **A wrong README was committed for sixteen minutes** (`6b461ebe4` at 13:18:32 to `8afff43ec` at 13:34:49). Its table listed `avatar.png` and `social-preview.png` as files of the pack while `.gitignore` ignores every PNG. Cause: the PNGs were copied into the tree and the table written before `git check-ignore` was run. Fixed in `8afff43ec`. What remains: two ignored binaries in `docs/brand/` of this checkout, invisible to `git status`, absent from any clone.
4. **The owner was asked a question the session could have answered.** "Which mark should SystemNix keep?" went to the owner with a preview; the answer was "what looks best?", the call handed back. The first attempt failed on a 205-character choice description. Cost: one round trip of the owner's time.
5. **A formatter rabbit hole.** After prettier and dprint both accepted the file (shortly after 13:34), the session spent about ten more tool calls, across its interruption, on why the two had disagreed on the earlier table (96 against 94 dashes in the committed content). Its last experiment inserted a hand-padded row, so all four variants of that test "disagreed" and it proved nothing. No conclusion, no note; the session was cut off for length right after.
6. **Three instruments were wrong before one was right** (tonight; the first two caught by a control). "The longest path is the S" picked the wordmark in the lockups. "Mean alpha inside the circle" measured the mask (0.786, a quarter of π, for both files). Luminance spread as a legibility proxy read 0.996 for both marks at every size and was discarded. `AGENTS.md` line 341 says it already: prove the instrument first.

## e) WHAT WE SHOULD IMPROVE

1. **Look again before finishing, not only before starting.** A build that takes hours in a shared tree needs a second look at `git log --since`, at its target directory and at `ls -t docs/status | head` before its last step. `AGENTS.md` line 196 asks this for fixes; a build deserves the same line.
2. **A claim for a build.** The plan tombstone (`AGENTS.md` line 195) marks a plan as taken; a creative request has no such mark, so two sessions can take one prompt. A one-line claim where the next session looks would have shown the second session the first at 00:20.
3. **One scratch directory per session.** Both sessions wrote into `~/.cache/systemnix-logo/`; tonight the files can be told apart by time and name only. `mktemp -d` under the topic directory costs nothing.
4. **Read the ignore rules before a binary lands.** `git check-ignore -v <file>` takes a second; it would have kept the PNGs out of `docs/brand/` and the wrong table out of `6b461ebe4`.
5. **Finish an edit in one pass.** The daemon commits any state within minutes. A markdown file with a policy question in it is written to scratch and moved into place when it is final; other reports on this box already do it ("skeleton first, filled in place").
6. **Decide, then tell.** With a comparison in hand and a clear preference, the session should have written its recommendation into the brand README and told the owner, with the preview, instead of asking.
7. **Time-box a tool discrepancy.** One control, one experiment, then stop and write down what is known. Here the file was already clean under both formatters.
8. **One markdown arbiter.** CI's treefmt runs prettier, BuildFlow's gate runs dprint, and the two disagreed on one table (96 against 94 dashes). Until one is chosen, every markdown edit is checked with both.
9. **A render is not a render.** `mark.svg` keeps a margin of 3 units around its tile; under a circle crop its render shows transparent gaps. A source per use (tile, circle, preview) beats one source rendered at sizes. The pack has that now.
10. **Prove the instrument, also for a one-off.** Three of tonight's five instruments were wrong at first; each control cost one command.
11. **The `question` tool's limits** (one `label` per choice, descriptions up to 200 characters) cost one failed call; they belong in the crush-config reminder or lessons.
12. **Observed, not judged**: `.docs-gates.json` of this repository holds `audit_max: 15364`, so its unharvested-items gate cannot fail. Whether that pin is meant is the owner's call.

## f) Things to do next

Ranked by impact. "Owner" marks what only the owner can do. Thirty-five items; nothing was padded to fifty.

| #  | Task                                                                                                                                                                  | Impact | Effort | Category      |
| -- | --------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ------ | ------ | ------------- |
| 1  | Owner: upload `docs/brand/avatar.png` of this checkout (ignored by git) as the repository picture on GitHub                                                           | High   | S      | Feature       |
| 2  | Owner: the same picture on the Forgejo twin                                                                                                                           | High   | S      | Feature       |
| 3  | Owner: upload `docs/brand/social-preview.png` as the social preview on GitHub                                                                                         | High   | S      | Feature       |
| 4  | Owner: the same preview on the Forgejo twin                                                                                                                           | High   | S      | Feature       |
| 5  | Session: annotate the 08:06 report and its entry in `docs/status/README.md`: the choice is closed, and the picture to upload is `avatar.png`, not `mark-1024.png`     | High   | S      | Documentation |
| 6  | Session: after the uploads, view both repository pages in light and dark mode and record what the circle crop and the preview show                                    | Medium | S      | Quality       |
| 7  | Session: harvest section f of this report and the open items of the 08:06 report into the repository's todo files, once the owner says so                             | Medium | M      | Documentation |
| 8  | Session: a flake check for the brand files (XML, unique ids, resolved references, no `<text>`, the S path identical in the five files, resvg renders)                 | Medium | M      | Quality       |
| 9  | Session: a flake app that renders the two PNGs with the pinned resvg, so the upload does not depend on a typed store path                                             | Medium | S      | Feature       |
| 10 | Session: one `AGENTS.md` bullet for the lesson of the duplicate build: look at the tree, at the target directory and at the newest reports again before the last step | Medium | S      | Documentation |
| 11 | Session: a claim marker for creative requests, like the plan tombstone of `AGENTS.md` line 195                                                                        | Medium | S      | Process       |
| 12 | Session: one scratch directory per session (`mktemp -d` under the topic directory); a line in the crush-config lessons                                                | Medium | S      | Process       |
| 13 | Owner: rule the PNG policy (renders on demand, or force-added like `assets/`); the session writes the answer into the brand README                                    | Medium | S      | Decision      |
| 14 | Owner: choose one markdown arbiter (prettier or dprint) so a table cannot be clean under one and red under the other                                                  | Medium | M      | Decision      |
| 15 | Session: confirm the verdict at 16 px on a real display and write the result into the brand README                                                                    | Low    | S      | Quality       |
| 16 | Session: add the circle-crop numbers to the brand README (0.956 for a plain render of `mark.svg`, 1.001 for `avatar.svg`)                                             | Low    | S      | Documentation |
| 17 | Session: at the next touch of `AGENTS.md`, name the two derived sources and the circle-crop rule in the brand note (line 172)                                         | Low    | S      | Documentation |
| 18 | Session: a favicon-size variant of the S for the day a SystemNix page is served                                                                                       | Low    | S      | Feature       |
| 19 | Session: a monochrome and a `currentColor` variant of the mark                                                                                                        | Low    | S      | Feature       |
| 20 | Session: a stacked lockup                                                                                                                                             | Low    | S      | Feature       |
| 21 | Session: smaller avatar renders (256 and 512 px) for surfaces that want them                                                                                          | Low    | S      | Feature       |
| 22 | Session: a light social preview for light-mode link previews, if a surface shows one                                                                                  | Low    | S      | Feature       |
| 23 | Session: a sizes table in the brand README (smallest mark, smallest lockup, clear space) once the 16 px verdict is measured                                           | Low    | S      | Documentation |
| 24 | Session: a SystemNix tile in PapDashboard, then its `services.papdashboard.extraIcons` entry                                                                          | Low    | M      | Feature       |
| 25 | Owner: rule the crystal's fate (dropped, or kept where you name); then the session clears this session's files from `~/.cache/systemnix-logo/`                        | Low    | S      | Decision      |
| 26 | Session: decide whether the branded 404 and 5xx pages of `caddy.nix` carry the mark; leave them if no SystemNix page is served                                        | Low    | S      | Decision      |
| 27 | Session: write down, or drop, the tracking result in this session's `dist/lock-tr-*.svg` files                                                                        | Low    | S      | Cleanup       |
| 28 | Session: after the uploads, remove or keep the two ignored PNGs in `docs/brand/`                                                                                      | Low    | S      | Cleanup       |
| 29 | Session: a licence note for JetBrains Mono (SIL OFL 1.1) in `docs/brand/`                                                                                             | Low    | S      | Documentation |
| 30 | Session: a CHANGELOG entry for the brand pack, if that file's convention asks for one                                                                                 | Low    | S      | Documentation |
| 31 | Session: a controlled experiment on the dprint and prettier table disagreement (one row changed at a time), then one `AGENTS.md` bullet with the exact trigger        | Low    | S      | Quality       |
| 32 | Session: `git check-ignore -v` before any binary lands in a tree; a line in the lessons                                                                               | Low    | S      | Process       |
| 33 | Session: finish a markdown edit in one pass (scratch first, moved into place when final) so the daemon never commits an intermediate state                            | Low    | S      | Process       |
| 34 | Session: the `question` tool's limits (a `label` per choice, 200 characters per description) into the crush-config reminder                                           | Low    | S      | Process       |
| 35 | Session: time-box a tool discrepancy: one control, one experiment, then write down what is known                                                                      | Low    | S      | Process       |

## g) Questions I cannot answer myself

1. **Is the S the final mark of SystemNix?** You handed the call back with "what looks best?"; the session took the S and recorded the crystal as set aside. A brand is taste, and taste is yours: confirm it, or reopen it with `~/.cache/systemnix-logo/compare.png` and tonight's strip of both marks from 16 to 48 px (`~/.cache/systemnix-logo/final-cmp.z8S0FX/light.png`).
2. **Are brand PNGs renders on demand, or files of the tree?** `.gitignore` says binary documentation is not committed, and four PNGs under `assets/` are tracked all the same. The session followed the rule; which reading you meant decides whether `avatar.png` is force-added.
3. **May a session do the Forgejo uploads with a credential you name, or do the four uploads stay yours?** On your instruction to stay with this session's work, the session looked for neither an endpoint nor a token.

Addendum (18:59): the table of section f was written by hand and swept by the daemon in that state (`febcb63cb`, 18:53:57). `dprint fmt` on this one file then gave it the layout that both formatters keep; `prettier` alone had called the hand-made layout clean. That is item 5 of section e, once more before the ink dried.

Not harvested: section f waits in this file until the owner says so.

_Generated by Crush after the logo session of 2026-12-24. Waiting for instructions._
