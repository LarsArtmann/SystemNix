# Hardware split (desktop, server, build, cache): GMKtec and Bargain Hardware compared, ETB unverified

**Session:** 2026-12-03, about 19:00 to 23:27 CET (continuation of the EPYC/Xeon/Threadripper report session)
**HEAD at writing:** SystemNix `b725c6712`, reports `c062a3c`
**Scope:** this session only. Nothing deployed, nothing in the Nix tree touched.

## a) Fully done

| Item                                            | Evidence                                                                                                                                             |
| ----------------------------------------------- | ---------------------------------------------------------------------------------------------------------------------------------------------------- |
| EPYC/Xeon/Threadripper report, second pass      | `reports/2026-12-02_used-epyc-vs-ryzen-ai-max-395.md`, 753 lines, committed by the daemon in `6180bcc`/`c062a3c`; tree clean at 23:27                |
| GMKtec prices for all 8 linked products         | Shopify product JSON read first-hand, 8 files in `~/.cache/gmktec/*.json`                                                                            |
| Benchmarks for 8 CPUs on one source (cputronic) | `~/.cache/gmktec/ct-*.html`, extracted with `bench-grep.sh`                                                                                          |
| NEO-X1 Pro storage and RAM facts                | product page HTML: 2× M.2 PCIe 5.0 x4 (one 22110), shipped SSD PCIe 4.0, 2× SO-DIMM DDR5-5600 up to 96 GB, 2.5GbE, 500 W PSU, 160 W performance mode |
| Bargain Hardware EPYC inventory                 | agent-read, 35 listings, in-stock and out-of-stock prices with VAT columns                                                                           |
| Recommendation for a four-role split            | desktop NEO-X1 Pro, server EVO-X2, build second NEO-X1 Pro, cache used EPYC                                                                          |

## b) Partially done

- **ETB Technologies: not compared.** The eBay store returns HTTP 403 to a direct fetch. A search subagent ran 84 tool calls over 80 minutes, mostly on rate-limited searches, and reported nothing; I stopped it at 23:27. No ETB price, warranty or VAT fact was read.
- **Bargain Hardware: chassis "from" prices only.** No configured total (chassis + CPU + RAM + drives) exists. Whether import VAT applies to a private German buyer is unresolved; the site's "no import VAT" line names EU businesses.
- **The GMKtec comparison is not in any report file.** It exists only in the chat and in the cached JSON/HTML under `~/.cache/gmktec/`.

## c) Not started

- A section (or a new report file) for the GMKtec machines and the four-role plan in `/home/lars/projects/reports`.
- Power and noise measurements for the NEO-X1 Pro and for any Bargain Hardware rack server.
- Nix-side work for new hosts (host configs, DNS names, Gatus checks, dashboard tiles, sops keys).
- Trashing `~/.cache/epyc-395-report/` (31 MB) and `~/.cache/gmktec/` (2.8 MB).

## d) What went wrong

1. **I recommended a second 395 mini PC at a stale price.** My first answer and the report's verdict say "a second 395 mini PC costs $1,795–2,000, the same band as the EPYC builds". That figure is launch-era 2025 (report lines 495, 738). GMKtec's list today is $3,499.99 for 128 GB + 1 TB and $3,649.99 for 128 GB + 2 TB, which the owner had to tell me. The report's "Value" paragraph and its decision-guide row "A second machine as capable as the evo-x2" are wrong by about $1,700–1,900 and need a dated correction. With the current price, a used EPYC build ($1,400–2,800) is clearly cheaper than a second 395, and the Threadripper 7960X build ($3,100–6,900) is no longer "far more" than a mini PC.
2. **Two benchmark bases for the same CPU in one conversation.** The report quotes PassMark at 4,144 / 54,713 for the 395; my GMKtec table used cputronic's 3,959 / 49,524. I stated the caveat, but the owner now holds two sets of ratios that do not line up.
3. **Search subagent left unwatched for 80 minutes.** After the first agent reported I should have checked the second or stopped it; its last calls were all errors.
4. **Eight wasted fetches.** The GMKtec product pages are JavaScript-rendered and the plain fetch returned titles only; the `.json` endpoint worked on the first try afterwards.
5. **A slow `find` over `/home/lars/projects` went to the background** to locate a file I had saved myself two calls earlier.

## e) Claims in this session that were NOT read from a page (treat as unverified)

| Claim                                                       | Status                                                           |
| ----------------------------------------------------------- | ---------------------------------------------------------------- |
| Dell R7525 has up to 24 front bays                          | from memory, not read                                            |
| H11SSL-i has IPMI                                           | from memory, not read                                            |
| EVO-X1 Pro RAM is capped at 64 GB                           | not read; only its largest listed variant is 64 GB               |
| "96 GB is tight for a browser build such as Helium"         | inference, no measurement                                        |
| The build cache sits on the USB-attached DAS at 68–247 IOPS | taken from AGENTS.md (freeze #68), not probed this session       |
| EPYC at 70–100 W idle                                       | forum reports, as labelled in the report; no measurement         |
| NEO-X1 idle and load power                                  | not measured; only its 160/170 W performance mode is on the page |

Read first-hand this session: all GMKtec prices, the NEO-X1 storage/RAM/NIC/PSU facts, the cputronic benchmark rows, the Bargain Hardware list (agent-read with URLs).

## f) What we should improve

- Put a "price date" on every price in a recommendation, and re-read the current shop price before repeating a figure from an older report.
- Keep one benchmark source per table, and say which when a table mixes sources.
- Watch a background agent after its first few minutes; stop it when its calls turn into errors.
- For a shop with JavaScript pages, go to the Shopify `.json` endpoint first.
- Record the four-role decision in a report file, not only in chat.

## g) Next tasks (in order)

1. Correct the report's mini PC price (lines 40, 495, 519, 599, 738) to the 2026-12-03 GMKtec list prices and keep the launch price labelled as history.
2. Re-state the report's "Value" verdict with the corrected price.
3. Add a GMKtec section (8 machines, prices, cputronic ratios) to the report or a new report file.
4. Add the four-role plan and its open items to that file.
5. Get a configured quote from Bargain Hardware for the R7425 and the H11DSU (CPU, 128 GB, 4 NVMe) to replace the "from" prices.
6. Re-check Bargain Hardware stock for the R7525, H12DSU-iN, R7515 and DL325 Gen10 Plus; they are the cheap cache candidates.
7. Read ETB's own site (not eBay) or have the owner open the store, and record prices, warranty and VAT terms.
8. Resolve the VAT question: private or business purchase, import VAT from the UK to Germany.
9. Read the bay count of the R7525 and the IPMC/IPMI facts of the H11SSL-i from a page.
10. Read the slot count, RAM cap and NIC speed of every other GMKtec box (X1 Pro, T1, T2, K12, X3) before ruling them out for a role.
11. Find out what differs between the EVO-X2 and the EVO-X3 (product feed has an empty description).
12. Decide whether the cache is disposable; if not, plan two mirrored NVMe drives.
13. Decide whether the cache needs 10 GbE (2.5GbE tops out near 300 MB/s).
14. Measure or find review figures for NEO-X1 Pro idle power and noise.
15. Decide whether the build box must exceed 96 GB RAM (Helium, browser builds).
16. Decide the migration order: cache server up and verified before the DAS cache is retired.
17. Plan the Nix-side work per new host: host config, local DNS name, Gatus check, dashboard tile (eval-enforced), sops key.
18. Put the Nix cache signing key into sops for the cache host.
19. Add the new machines to the backup schedule.
20. Check the UPS capacity for server + cache + build box.
21. Check the NVIDIA driver need for the RTX 5070 box on NixOS.
22. Trash `~/.cache/epyc-395-report/` and `~/.cache/gmktec/` once the facts are in a report file.
23. Owner read of the corrected report.

Harvesting: none of these went into `TODO_LIST.md` or a domain library, deliberately. Items 1–4 belong in the reports repo; 5–15 and 22–23 are owner-gated purchase decisions; 16–21 only become SystemNix tasks once the owner decides to buy.

## h) Questions for the owner

1. What is the total budget for the split, and does it include the NVMe drives for the cache?
2. Will you buy as a private person or through a business (decides UK import VAT)?
3. What must the cache server hold (Nix store, Go build caches, both), and does your network have a 10 GbE path to it?
