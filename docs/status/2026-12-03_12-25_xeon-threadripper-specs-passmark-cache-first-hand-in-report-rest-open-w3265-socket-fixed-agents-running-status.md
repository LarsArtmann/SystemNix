# Status: Xeon and Threadripper added to the EPYC-vs-395 report (specs, PassMark, cache first-hand; platform and benchmarks still open; agents running)

**Scope line.** Written 2026-12-03 12:25–12:40 CET. Describes `reports` at `d41698a` (auto-commit
12:08:43, touches only `2026-12-02_used-epyc-vs-ryzen-ai-max-395.md`: 289 insertions, 158 deletions,
which is the 05:59 dprint reformat plus this session's first edit batch) and `SystemNix` at
`f66e4069e` (auto-commit 12:19:51).

**Verified here (first-hand, reproducible from the named artifacts):**

- `date` run at 12:25:36 CET; `git rev-parse --short HEAD` in both repos at 12:30.
- PassMark: 34 pages saved with the `download` tool under `~/.cache/epyc-395-report/passmark/`,
  extracted by `bash ~/.cache/epyc-395-report/extract-passmark.sh` into `passmark-extract.txt`
  (34 lines), ratios into `ratio-table.txt` (31 rows). Three pages resolved to a near-match variant
  (6338 → 6338N, 8280 → 8280L, W-3265 → W-3265M); the correct pages were fetched with the clock
  appended and the variant files are unused. 31 CPUs are in the report (15 Threadripper, 16 Xeon).
- Official specs: raw Wikipedia wikitext saved under `~/.cache/epyc-395-report/raw/`
  (`wiki-tr-{2000,3000,5000,7000}.txt` via `Template:AMD_Ryzen_Threadripper_<gen>_series`;
  `wiki-xeon-{skylake,cascadelake,icelake}-page.txt`; `wiki-sapphire-rapids-page.txt`).
- Xeon 12-month used ranges: `amcompute.com/appraisals/cpus` (403 KB) saved and converted to
  `raw/amcompute-cpus.txt`; 30 Xeon rows read.
- `bash check-tables.sh <report>`: every table in the report has a constant column count (run 12:02,
  before the W-3265 fix; the fix changed no column count).
- Three sub-agent report files read in full at 12:26 (272 lines); `agent_status` at 12:25.
- `journalctl -u dnsblockd --since '2026-12-03 10:50' --until '2026-12-03 11:30'` (read-only).

**NOT verified here:**

- No Xeon or Threadripper figure in sections 4.2 to 11 and the appendices: nothing is written there
  yet. The committed report is therefore half-integrated (see d).
- Every sub-agent figure is unverified: I did not re-read one cited page, except the sTRX4 listing
  block of `https://perunitprice.com/cpu/strx4/`, which I read myself and which agrees with the
  agent's rows for 3960X, 3970X and 3990X.
- The seven new tables are not dprint-aligned: `buildflow -s dprint-format` was not run (more edits
  are coming). `d41698a` holds a non-canonical file.
- The W-3265 socket correction (three edits at 12:31) is in the working tree, uncommitted at report
  time and unformatted.
- The 10 saved `perunitprice.com/cpu/<socket>/` index pages are not parsed; only the sTRX4 page was
  read by eye.
- `scripts/session-start-probe.sh` was not run at session start (second session in a row).
- The upstream DNS outage was read from the journal, not diagnosed.
- The three owner questions of the 06:01 report (amd.com specs, evo-x2 power mode, HTML twin) are
  still unanswered; nothing was done on them.

## Headline

The Xeon and Threadripper candidates are in the report's spec, PassMark and cache sections, every
figure read first-hand. The strongest first-hand result: **Threadripper 7960X is the only part that
matches the 395 per thread and beats it in multi-thread** (PassMark 4,126 against 4,144 single
thread, 83,425 against 54,713 multi-thread, 374 samples). The lead paragraph, Executive Summary,
Cinebench, Geekbench, platform and cost, traps, decision guide, verdict and sources still speak only
about EPYC. Three research agents are running and have filled most of the asking-price block and
almost nothing of boards, coolers, power and benchmarks. On the owner's order I am waiting.

## First-hand results now in the report (at `d41698a`)

PassMark against the 395 (multi-thread / single-thread, samples):

| CPU                     | CPU Mark | vs 395 | Single | vs 395 | n    | Margin |
| ----------------------- | -------- | ------ | ------ | ------ | ---- | ------ |
| Threadripper 7960X      | 83,425   | 1.52   | 4,126  | 1.00   | 374  | low    |
| Threadripper 7970X      | 99,210   | 1.81   | 4,173  | 1.01   | 341  | low    |
| Threadripper PRO 7965WX | 82,233   | 1.50   | 4,010  | 0.97   | 186  | low    |
| Threadripper 3990X      | 79,396   | 1.45   | 2,556  | 0.62   | 323  | low    |
| Threadripper PRO 5975WX | 75,046   | 1.37   | 3,321  | 0.80   | 283  | low    |
| Threadripper PRO 5965WX | 65,926   | 1.20   | 3,320  | 0.80   | 159  | low    |
| Threadripper 3970X      | 62,899   | 1.15   | 2,657  | 0.64   | 1480 | low    |
| Threadripper PRO 3975WX | 62,423   | 1.14   | 2,649  | 0.64   | 249  | low    |
| Threadripper 3960X      | 54,721   | 1.00   | 2,681  | 0.65   | 1335 | low    |
| Threadripper 2990WX     | 31,819   | 0.58   | 2,272  | 0.55   | 415  | low    |
| Xeon w9-3475X           | 64,043   | 1.17   | 3,301  | 0.80   | 62   | low    |
| Xeon Platinum 8380      | 62,318   | 1.14   | 2,385  | 0.58   | 1    | high   |
| Xeon W-3365             | 57,312   | 1.05   | 2,587  | 0.62   | 2    | high   |
| Xeon w7-2495X           | 57,191   | 1.05   | 3,460  | 0.83   | 105  | low    |
| Xeon Gold 6430          | 53,878   | 0.98   | 2,320  | 0.56   | 6    | medium |
| Xeon Gold 6338          | 41,307   | 0.75   | 2,107  | 0.51   | 8    | medium |
| Xeon Platinum 8280      | 31,287   | 0.57   | 2,196  | 0.53   | 5    | high   |
| Xeon Platinum 8160      | 29,419   | 0.54   | 2,066  | 0.50   | 14   | medium |
| Xeon Gold 6148          | 28,093   | 0.51   | 2,068  | 0.50   | 42   | low    |

The 7960X's 1.00× is 4,126 against 4,144, that is 0.4% below. Threadripper sample counts are
150–1,750; Xeon Scalable counts are 1–42 and PassMark rates most of them "high" margin of error.

Prices read first-hand: amcompute 12-month used ranges through August 2026 (Platinum 8160 $36–42,
Gold 6148 $54–70, Gold 6248R $260–340, Platinum 8280 $380–430, Gold 6338 $940–1,300, Gold 6330
$520–600, Platinum 8380 $1,000–1,300, Gold 6430 $1,100–1,400, Platinum 8358 $1,700–1,800);
perunitprice sTRX4 page "Updated Dec 03, 2026 10:20 UTC": 3970X used $630–700 plus a Lenovo-locked
unit at $429.99, 3960X used $630 and $685. Neither is in the report yet.

## a) FULLY DONE

| What                                                                                                                                                                                                                                      | Evidence                                                                                     | Scope                                                 |
| ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | -------------------------------------------------------------------------------------------- | ----------------------------------------------------- |
| PassMark scores for 15 Threadripper and 16 Xeon parts, read first-hand from saved pages, with resolved names checked                                                                                                                      | `passmark-extract.txt` (34 lines), `ratio-table.txt` (31 rows); script `extract-passmark.sh` | `~/.cache/epyc-395-report/`                           |
| Official specs: 14 Threadripper and 16 Xeon parts from Wikipedia's raw tables                                                                                                                                                             | `raw/wiki-tr-*.txt`, `raw/wiki-xeon-*.txt`, `raw/wiki-sapphire-rapids-page.txt`              | same                                                  |
| Xeon 12-month used ranges, 30 models, first-hand                                                                                                                                                                                          | `raw/amcompute-cpus.txt`                                                                     | same                                                  |
| Report sections 3.1–3.3 (three spec tables with notes), 4.1 (two PassMark tables and a sample-size paragraph), 4.4 (one bullet), 5 (20 cache rows, one paragraph, two bullets); title, date, question, scope, not-covered and method rows | `d41698a`, lines 1–335 of the report; `check-tables.sh` found no column mismatch             | `reports/2026-12-02_used-epyc-vs-ryzen-ai-max-395.md` |
| Bounded DNS wait loop instead of a hanging probe                                                                                                                                                                                          | `wait-dns.sh` ("DNS ok at 11:24:54")                                                         | `~/.cache/epyc-395-report/wait-dns.sh`                |

The report edits count as done only for content. The formatter has not run on them, so the file as
committed is not canonical (see b, item 1).

## b) PARTIALLY DONE

| # | What works now                                                                                                                                                                                                                                                         | What remains open                                                                                                                                                           | Blocker                                        | Effort |
| - | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ---------------------------------------------- | ------ |
| 1 | Report covers three families in sections 1 (title and scope rows only), 3, 4.1, 4.4, 5                                                                                                                                                                                 | Lead paragraph, Executive Summary bullets, 4.1 heading date, 4.2, 4.3, 6.1–6.4, 7, 8, 9, 10, 11, Appendix A and B; then dprint-format                                       | Owner ordered a stop ("wait for instructions") | M      |
| 2 | Xeon W-3265 socket corrected to LGA3647 and 6-channel DDR4-2933; "C421A" removed; socket note rewritten                                                                                                                                                                | Uncommitted at report time, unformatted                                                                                                                                     | Daemon picks it up                             | S      |
| 3 | 10 `perunitprice.com/cpu/<socket>/` index pages saved; listing JSON located (`<script type="application/json" id="d">`, row = price per core, total, shipping, cores, qty, model, socket, memory, generation, condition, title, URL, kind, copies, lock flag, ES flag) | Parser not written; only sTRX4 read by eye                                                                                                                                  | None                                           | S      |
| 4 | Agent `geraldo-tr-prices-platform` (30 calls, $0.05): block A complete for 18 CPUs (asking), block C 3 of 5 facts, block D partial                                                                                                                                     | Blocks B (boards), E (coolers), F (power), G (traps) all "not found" at 12:21                                                                                               | Still running                                  | M      |
| 5 | Agent `akiko-xeon-prices-platform` (43 calls, $0.06): asking prices for 6148, 6338, 8380, W-3265, 6430, 8468, 8480+, w5-3435X, w7-2495X, w9-3475X; 5 hardwarehoard board prices; 5 compatibility facts; 10 memory rows                                                 | 14 Xeon models "not found"; no sold median for any Xeon (pcpartvalue Xeon pages not found); 8352V and W-3365 untracked at perunitprice (404); blocks E, F, G empty at 12:24 | Still running                                  | M      |
| 6 | Agent `athena-tr-xeon-benchmarks` (28 calls, $0.03): 7960X Cinebench R23 1,980 / 50,400, Cinebench 2024 119 / 2,850 (pcpartvalue), Geekbench 6 2,780 / 23,950 (cpu-monkey) and 2,794 / 23,330 (cputronic)                                                              | 29 CPUs open; dual-socket block and sustained-clock block empty at 12:14                                                                                                    | Still running                                  | M      |
| 7 | The 06:01 report's item 12 (Threadripper PRO 5000 and 7000 as the higher-clocked alternative to Milan): PassMark rows are in                                                                                                                                           | Price and benchmark rows for the same parts                                                                                                                                 | Depends on items 4 and 6                       | S      |

## c) NOT STARTED

| What                                                                                                                | Why not                                                                       | Still wanted?                |
| ------------------------------------------------------------------------------------------------------------------- | ----------------------------------------------------------------------------- | ---------------------------- |
| Cinebench and Geekbench 6 rows for 29 Threadripper and Xeon CPUs                                                    | Agent has 1 of 30 after 28 calls                                              | Yes, for the shortlist       |
| Measured two-socket results for Platinum 8160 / 8280, Gold 6248R / 6148, Platinum 8380                              | PassMark has no "Dual Xeon" entries (three 404s); agent block 2 empty         | Yes, one source is enough    |
| Board, cooler and wall-power data for 9 sockets (TR4, sTRX4, sWRX8, sTR5; LGA3647, LGA4189, LGA4677, W790, LGA2066) | Both price agents returned "not found" in those blocks                        | Yes, decides the build costs |
| Build-cost rows for Threadripper and Xeon builds                                                                    | Needs the three rows above                                                    | Yes                          |
| Traps for Threadripper and Xeon                                                                                     | Needs sources; two are already visible (Lenovo-locked PRO parts, ES flags)    | Yes                          |
| Decision Guide and Verdict for the two new families                                                                 | Second edit pass                                                              | Yes                          |
| Sources, "What I Could Not Verify", Appendix A and B                                                                | Second edit pass                                                              | Yes                          |
| `buildflow -s dprint-format` on the report                                                                          | Deferred until the second pass is in                                          | Yes                          |
| EUR prices for Threadripper and Xeon CPUs, boards, DDR5 RDIMM                                                       | Not attempted                                                                 | Nice to have                 |
| HTML twin of the report                                                                                             | Owner question open since 06:01                                               | Owner decides                |
| amd.com check of the three contested EPYC specs (7532, 7663, 7543P)                                                 | Owner question open since 06:01; amd.com serves JavaScript shells to my tools | Owner decides                |
| evo-x2 power mode (55 W or 120 W)                                                                                   | Owner question open since 06:01; not readable from userspace                  | Owner decides                |
| Xeon E5 v4 and dual LGA2011-3, Threadripper 1000 spec rows                                                          | Deliberately excluded ("Not covered" row); 1950X has a PassMark row only      | No, unless asked             |

## d) TOTALLY FUCKED UP

1. **A remembered figure overwrote a read one: Xeon W-3265 listed as LGA2066 in the committed report.**
   - What: table cell and one bullet in `d41698a` say the Xeon W-3200 sits on LGA2066; the table cell
     also carried a remembered chipset ("C421A") for the Xeon W-3300.
   - Evidence it is wrong: Wikipedia's Cascade Lake page row says `sock=3647`, `6× DDR4-2933` and its
     W-32xx header says 12 DIMMs; the W-22xx rows above it say `sock=2066`, `4× DDR4-2933`; PassMark's
     page says FCLGA3647; perunitprice's W-3265 page says LGA3647, 6 channels, platform C621.
   - Root cause: I had read the Wikipedia row, judged it a wiki error from memory, and typed my
     memory. Same class as the 7532 / 7663 episode of 2026-12-02.
   - Severity: medium. One cell and one sentence in a committed file; no decision depends on it yet.
   - Mitigation: corrected in the working tree at 12:31 (three edits, `rg -c LGA2066` on the report
     prints nothing). Uncommitted and unformatted at report time.
2. **The committed report is half-integrated.**
   - What: `d41698a` has a three-family title, scope and sections 3–5, and an EPYC-only lead
     paragraph, Executive Summary, sections 4.2 to 11 and appendices. Its summary omits the 7960X
     result that its own tables show.
   - Root cause: I edited the live file in two planned passes instead of drafting in a scratch file
     and applying once; the auto-commit daemon landed the first pass 61 seconds after the edit.
   - Severity: medium-high for the deliverable's credibility; no data loss.
   - Mitigation: second pass (default) or revert, owner decides (question 1).
3. **Upstream DNS outage, box-wide, about 26 minutes.**
   - What: `dnsblockd` logged 1,180 "forwarder query failed" lines between 10:50 and 11:25, first at
     10:58:40 ("read tcp …->1.1.1.1:853: i/o timeout"), last at 11:24:59; 9.9.9.9:853 timed out as
     well; PID 4279 stayed up; a normal "domain blocked" line at 11:27:14. Every fetch on the box
     failed with "no such host". Second occurrence in two days (2026-12-02: "lookup … on 9.9.9.9:53:
     i/o timeout").
   - Root cause: not investigated (WAN path or the two upstream resolvers; not a dnsblockd restart).
   - Mitigation used: `wait-dns.sh` (bounded loop, `timeout 6 getent`); the first probe without a
     timeout hung a shell call.
4. **Sub-agent briefs too wide.** Three agents, seven blocks each, 45-call budget. After 28–43 calls
   and $0.14: asking prices mostly done, boards / coolers / power / traps empty, benchmarks 1 of 30.
   Root cause: no entry URLs in the brief; I found the per-socket index pages and the embedded JSON
   only after dispatch. Mitigation: next round gets narrow briefs with entry URLs.
5. **Auto-commit latency in `reports` (not mine).** The 05:59:49 dprint reformat stayed uncommitted
   until 12:08:43 (6 h 9 min); the next change was committed in 61 s. Cause unknown; noting only.

## e) WHAT WE SHOULD IMPROVE

| Pattern that is suboptimal                      | Impact                                               | Fix                                                                                                       |
| ----------------------------------------------- | ---------------------------------------------------- | --------------------------------------------------------------------------------------------------------- |
| Editing a published file in several passes      | Half-integrated commit                               | Draft in a scratch file, apply once, format before the daemon can commit (or work in a detached worktree) |
| Agent briefs with many blocks and no entry URLs | $0.14 and 35 minutes for a third of the work         | 2–3 blocks per agent, entry URL and one worked example per block, file written per block                  |
| Trusting memory over a read figure              | One wrong cell in a commit (second time in two days) | Rule: a read figure wins; on disagreement read a third source, never type from memory                     |
| Unbounded network probes in the agent shell     | One hung call during the outage                      | `timeout N` on `getent` and similar; loops go in a script file                                            |
| Searching product pages before index pages      | Wasted agent calls                                   | Check the site's index first (perunitprice `/cpu/<socket>/`, hardwarehoard `/prices`)                     |
| Reading big pages with `fetch`                  | Context cost, 100 KB cap                             | `download` + local `grep` for anything above 50 KB; keep the extraction script                            |
| Outage start times reconstructed afterwards     | Window known only to ±5 minutes                      | Note the time at the first failed call                                                                    |
| Session-start probe skipped                     | Two sessions                                         | Run `scripts/session-start-probe.sh` first thing                                                          |

## What I forgot, what I could have done better, what I can still improve

**Forgotten this session**

- `scripts/session-start-probe.sh` (again).
- The three open owner questions were not restated when this turn began.
- The formatter run before the daemon committed.
- The exact time of the first DNS failure.
- That the reports repo has no `TODO_LIST.md` at its root (checked now: none), which decides where
  next-task items can live.

**Could have done better**

- Applied all report edits in one pass after the data was complete.
- Given the agents the perunitprice socket indexes, the hardwarehoard index and the pcpartvalue slug
  pattern `amd-amd-ryzen-threadripper-<model>` (the benchmark agent found it; the price agent did
  not).
- Caught the W-3265 socket by comparing my table against the Wikipedia row before typing.
- Written the perunitprice JSON parser before dispatching, so first-hand asking prices for all 33
  CPUs would exist now.

**Can still improve**

- Finish the report's second pass and format it.
- Put the three scripts and the JSON recipe into Appendix B so the numbers can be reproduced.
- Re-read the EPYC PassMark pages first-hand with the same script (10 downloads; the 06:01 report
  lists them as agent-read).
- Trash the 11 MB cache directory when the report is finished.

## Tool behaviour learned this session

- `download` plus a local `grep` script reads a 95 KB PassMark page at zero context cost; 31 pages
  took one script run.
- `cpubenchmark.net/cpu.php?cpu=<name>` resolves without `id`. A bare model number can land on a
  variant (6338N, 8280L, W-3265M); the resolved name sits in `myCmp.addCPU('<id>','<name>'`.
  Append the clock ("@ 2.00GHz") to disambiguate. `/autocomplete/cpu/` answers 403 to `fetch`.
- PassMark's description block (clocks, TDP, L2) contains errors (6248R "L2 6 x 1024 KB", 6430 base
  1.9 GHz, 6348 "1 x 1280 KB"); use it for scores only. "Dual Xeon …" names return 404.
- Wikipedia raw sections: `index.php?title=<page>&action=raw&section=N`; the Xeon list page's
  modern sections are link lists, the tables live on "(Skylake-based)", "(Cascade Lake–based)" with
  an en dash, "(Ice Lake-based)" and "Sapphire Rapids". `Template:AMD_Ryzen_Threadripper_<gen>_series`.
- perunitprice pages embed their listings as JSON in `<script type="application/json" id="d">`
  with lock and ES flags per row, and a `cfg` block with the update time.
- `rg -c` exits 1 on a zero count; a following `;` command still runs, so read the output, not the status.
- In a script, `sed -E "s/$1/\1/"` breaks when the pattern contains a slash; `grep -oP '…\K…'` is
  the simpler extractor.
- Crush `bash`: `getent` without `timeout` can hang a call past the 60 s auto-background.

## f) Next tasks (33, ranked by impact; first 18 are the task in flight and wait for the owner's word)

| #  | Task                                                                                                                                                                                                                                                                                                             | Impact | Effort | Category      |
| -- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ------ | ------ | ------------- |
| 1  | Second edit pass on the report: lead paragraph, Executive Summary bullets, 4.1 heading date, 4.2 and 4.3 rows, 6.1–6.4, 7, 8, 9, 10, 11, Appendix A and B                                                                                                                                                        | High   | M      | Documentation |
| 2  | Parse the 10 saved perunitprice socket index pages (embedded JSON) into one listing table with price, cores, condition, lock and ES flags                                                                                                                                                                        | High   | S      | Documentation |
| 3  | Verify the agent figures first-hand by downloading the cited pages (perunitprice CPU pages for 6148, 6338, 8380, W-3265, 6430, 8468, 8480+, w5-3435X, w7-2495X, w9-3475X; hardwarehoard `/prices`; orbitbymicah `server-ram.html`; pcpartvalue, cpu-monkey and cputronic for the 7960X) and grepping the numbers | High   | M      | Documentation |
| 4  | Cinebench R23 / 2024 and Geekbench 6 for the remaining 29 CPUs, using the slug patterns the benchmark agent found for Threadripper and discovering Xeon slugs through search                                                                                                                                     | High   | M      | Documentation |
| 5  | Boards per socket with price and memory type (TR4, sTRX4, sWRX8, sTR5; LGA3647, LGA4189, LGA4677, W790): hardwarehoard index, Supermicro and ASUS spec pages                                                                                                                                                     | High   | L      | Documentation |
| 6  | Wall-power measurements for Threadripper 3000, PRO 5000 and 7000 and for Xeon LGA3647, LGA4189, LGA4677 and W790 builds from reviews                                                                                                                                                                             | High   | M      | Documentation |
| 7  | Build-cost rows for 128 GB builds on 3960X, 3970X, 7960X, PRO 3975WX, two Platinum 8160, Gold 6338, Gold 6430 and w7-2495X, each with its assumptions                                                                                                                                                            | High   | M      | Documentation |
| 8  | Sources, "What I Could Not Verify", Appendix A and B: Wikipedia raw URLs, PassMark URL pattern with ids, perunitprice index pages, amcompute, the outage, the three wrong PassMark variants                                                                                                                      | High   | S      | Documentation |
| 9  | Run `buildflow -s dprint-format` in the background on the reports repo, read the log, confirm the seven new tables are aligned, check `git status`                                                                                                                                                               | High   | S      | Quality       |
| 10 | One measured two-socket result for a Platinum 8160 / 8280, Gold 6248R or Platinum 8380 pair, or drop the "pair of 8160" build from the cost table                                                                                                                                                                | Medium | M      | Documentation |
| 11 | Traps: Threadripper (Lenovo-locked PRO parts, lock flags in the listing JSON, 3990WX memory mode, memory type on TRX50) and Xeon (ES/QS chips, OEM-only 8175M and 8259CL, Cascade Lake needs a BIOS update in Skylake boards)                                                                                    | Medium | S      | Documentation |
| 12 | Decide the Xeon row set: keep the rows with 1–3 PassMark samples (8380, 8358, 8352V, W-3365, 6330, 6348, 8280, W-3265) under the caveat, or cut them, and say so in the Decision Guide                                                                                                                           | Medium | S      | Documentation |
| 13 | Coolers with prices for sTR4, sTRX4, sTR5, LGA3647 square and narrow, LGA4189 and LGA4677                                                                                                                                                                                                                        | Medium | S      | Documentation |
| 14 | EUR prices for Threadripper and Xeon CPUs, boards and DDR5 RDIMM (perunitprice has a UK page)                                                                                                                                                                                                                    | Medium | M      | Documentation |
| 15 | Put `extract-passmark.sh`, `ratio-table.sh`, `check-tables.sh` and the perunitprice JSON recipe into Appendix B as "how to reproduce"                                                                                                                                                                            | Medium | S      | Documentation |
| 16 | Re-read the ten EPYC PassMark pages and the 395 page first-hand with `extract-passmark.sh` (the 06:01 report lists them as agent-read)                                                                                                                                                                           | Medium | S      | Documentation |
| 17 | Cite the three Wikipedia headers actually read for the "two sockets are allowed" note (Skylake line 239, Cascade Lake, Ice Lake "up to two sockets"); label the Xeon W-3300 board chipset and Ice Lake AVX-512 as background or verify them                                                                      | Low    | S      | Documentation |
| 18 | Trash `~/.cache/epyc-395-report/` (11 MB: 34 PassMark pages, 43 raw pages) when the report is finished                                                                                                                                                                                                           | Low    | S      | Cleanup       |
| 19 | HTML twin of the report per the reports repo's convention for deep dives (owner question open since 06:01)                                                                                                                                                                                                       | Medium | M      | Documentation |
| 20 | amd.com check: EPYC 7532 32 or 64 cores, 7663 56 or 64, 7543P 256 MB / 225 W or 128 MB / 180 W (owner)                                                                                                                                                                                                           | High   | S      | Documentation |
| 21 | evo-x2 power mode, 55 W or 120 W (owner, BIOS)                                                                                                                                                                                                                                                                   | High   | S      | Documentation |
| 22 | Cinebench for the EPYC 7532, 7R32, 9354 and 9355 rows that are still empty, same pcpartvalue method                                                                                                                                                                                                              | Medium | M      | Documentation |
| 23 | Current street prices of the 395 mini PCs and the SP5 cooler price (06:01 report)                                                                                                                                                                                                                                | Low    | M      | Documentation |
| 24 | SystemNix: check `docs/todo/stability.md` and `services.md` for a row on the upstream DoT forwarder outage (10:58–11:25 today, 2026-12-02 yesterday); add a `[watch]` row with the journal command if none exists                                                                                                | High   | S      | Bug           |
| 25 | SystemNix: decide whether dnsblockd needs a forwarder that does not fail together with 1.1.1.1:853 and 9.9.9.9:853 (both timed out at once), or an alert on forwarder failures                                                                                                                                   | Medium | M      | Feature       |
| 26 | Reports repo: auto-commit daemon held one modified file for 6 h 9 min, then committed the next in 61 s (owner's tooling; cause unknown)                                                                                                                                                                          | Low    | S      | Bug           |
| 27 | Reports repo: there is no `TODO_LIST.md`; if these report items should be tracked, the owner names the file                                                                                                                                                                                                      | Low    | S      | Documentation |
| 28 | Add a Threadripper 1950X spec row (Wikipedia template for the 1000 series) or keep it PassMark-only, as now                                                                                                                                                                                                      | Low    | S      | Documentation |
| 29 | Xeon E5 v4 two-socket route (E5-2699 v4 at $81–90 each on amcompute): a two-line sidebar or stay excluded                                                                                                                                                                                                        | Low    | S      | Documentation |
| 30 | Verify on a board spec page that Xeon W-3200 boards take 12 DIMMs in 6 channels (the Wikipedia header says so; no board page read yet)                                                                                                                                                                           | Low    | S      | Documentation |
| 31 | Keep `check-tables.sh` as a step before every format run                                                                                                                                                                                                                                                         | Low    | S      | Quality       |
| 32 | Record the first-failure time of any outage in the moment, not from file mtimes afterwards                                                                                                                                                                                                                       | Low    | S      | Quality       |
| 33 | Run `scripts/session-start-probe.sh` at the start of the next session                                                                                                                                                                                                                                            | Low    | S      | Quality       |

**Harvest decision.** Not harvested into `TODO_LIST.md`, deliberately. Items 1–23 belong to the
`reports` repo, which has no `TODO_LIST.md`; they are one task in flight whose continuation is
gated on the owner's instruction, not independent queue rows. Items 24–26 are the only SystemNix
candidates and need a look at the existing stability and services rows first. On a HARVEST order I
load `docs-health` and route 24–26 (and 27 if a queue file is named).

## g) Questions I can not answer myself

1. **Finish in place or revert?** `d41698a` holds a half-integrated report. My default is to finish
   it in the same file (second pass, first-hand verification of the agent figures, then dprint-format).
   "Continue" starts that; "split" moves Xeon and Threadripper into a separate file and restores
   the EPYC-only text.
2. **How much to spend on the missing data?** Boards, coolers, power and 29 benchmark rows are
   open. (a) Three narrow zai agents with the index URLs and the JSON recipe, about $0.15–0.30;
   (b) first-hand only, about 40 download-and-grep cycles, no agent cost, slower; (c) publish with
   "not found" for those blocks. I would take (a) for benchmarks and power and do prices myself.
3. **On amd.com in a browser:** is the EPYC 7532 listed with 32 or 64 cores, the 7663 with 56 or
   64, and the 7543P with 256 MB / 225 W or 128 MB / 180 W? Open since 06:01; amd.com serves
   JavaScript shells to every tool I have; the report's section 3 note and section 10 wait for it.

Still open from 06:01 and not repeated as questions: the evo-x2 power mode and the HTML twin.

## State at 12:40

- Waiting for the owner's instructions. No edit in progress.
- Three agents still running (`geraldo-tr-prices-platform`, `akiko-xeon-prices-platform`,
  `athena-tr-xeon-benchmarks`; $0.14 so far). When they report, I file their output under
  `~/.cache/epyc-395-report/agents/` and keep waiting.
- Files of mine: `reports/2026-12-02_used-epyc-vs-ryzen-ai-max-395.md` (513 lines; `d41698a` plus
  the uncommitted W-3265 fix), this file, and `~/.cache/epyc-395-report/` (scripts, saved pages,
  agent files).
- Not mine, untouched: everything else in both repos; SystemNix HEAD moved from `c4b3ec3b1` (06:01)
  to `f66e4069e` through eight other sessions' status reports today.

## Addendum (12:45 CET, after the first version was committed as `2b20f573c`)

- Two sub-agents ended their turns with interim notes (akiko-xeon-prices-platform: 48 calls, $0.06;
  athena-tr-xeon-benchmarks: 47 calls, $0.06) and reported that 8 and 9 background fetch batches
  respectively were still in flight. The batches keep landing: `agents/tr-xeon-benchmarks.md` grew
  from 24 lines (12:14) to 13.3 KB (12:44, rebuilt through `report.sh`), `agents/tr-prices-platform.md`
  from 15.5 KB (12:21) to 18.5 KB (12:42). I have not read the new content; nothing of it is verified.
- `geraldo-tr-prices-platform` is still running (51 min, 39 calls, $0.06), currently on EU board prices.
- Agent spend so far: $0.18 for the three agents, plus the in-flight fetch batches, which the status
  view does not price.
- The agents wrote scratch files into the cache root (`report.sh`, `gold.md`, `check_cm.sh`,
  `check_rank.sh`); the directory holds 11 MB before cleanup.
- `reports` HEAD is now `ff40a2d` (12:36:25): the W-3265 socket correction is committed. The file is
  still not dprint-formatted and still half-integrated.
- `SystemNix` HEAD is now `2b20f573c` (12:41:27), which committed the first version of this report.
- Still waiting for the owner's instructions. No follow-up was sent to any agent.

## Addendum 2 (17:05 CET, written with the 16:50 status report)

- **Correction of the cost line in the 12:45 addendum** ("Agent spend so far: $0.18 for the three
  agents, plus the in-flight fetch batches, which the status view does not price") and of the title's
  "agents running": `agent_status` at 16:50 shows the three round-1 agents at $0.31, $0.27 and $0.19
  ($0.77), with 54, 50 and 49 tool calls, last written 13:32, 14:02 and 14:07. They were woken by
  their own in-flight background searches after the 12:45 addendum had called two of them finished.
  With the search helpers they spawned (about $0.09 certain, $0.04 unattributed) and the three
  round-2 agents ($0.06, all dead on "Usage limit reached for 5 hour", reset 22:23:16 CET), today's
  spend is about $0.92 to $0.96. The 12:50 estimate for three more agents ("about $0.15 to 0.30")
  was wrong by the same mechanism.
- **The agent files grew after the 12:26 full read** (from 103, 70 and 156 lines to 112, 103 and 165).
  The new rows (Threadripper coolers, Xeon wall power, Xeon Cinebench) are unread in full and
  unverified.
- **The report is unchanged since 12:36** (`reports` HEAD `ff40a2d`): still half-integrated, still not
  dprint-formatted. Prices and benchmark scores are in hand first-hand now; see
  `2026-12-03_16-50_xeon-threadripper-prices-benchmarks-first-hand-in-hand-report-still-half-integrated-round2-agents-dead-usage-limit-status.md`.
