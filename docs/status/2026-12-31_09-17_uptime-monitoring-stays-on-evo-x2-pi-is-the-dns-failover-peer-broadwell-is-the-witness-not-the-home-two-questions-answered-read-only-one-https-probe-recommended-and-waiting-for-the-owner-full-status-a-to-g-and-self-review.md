# Uptime monitoring stays on evo-x2: the Pi is the DNS failover peer with 231 MiB to spare and broadwell is the witness, not the home; two questions answered read-only, one HTTPS probe recommended and waiting for the owner — full status a to g and self-review

## Scope

Two questions were put to this session on 2026-12-31 and answered from live reads and the tree: whether website uptime monitoring (Gatus, on evo-x2) should move to the Pi (`rpi3-dns`), and then whether it should move to broadwell. Nothing was built, changed or deployed: before this report no file of the tree was touched, no unit was started or stopped, no host was written to, and no queue row was minted. The tree was clean at 08:52 (`git status --short` printed nothing) on `13cf0fd1d`; this file was placed at 09:17 CET with HEAD at `c1c9daf95`. At placement the working tree held six modified files of another session (`flake/parts/checks/selftests.nix`, `modules/nixos/services/llama-rag.nix`, `modules/nixos/services/nsfw-classifier.nix`, `modules/nixos/services/post-crash-calm-gate.nix`, `pkgs/post-crash-calm-gate.nix` and `platforms/nixos/secrets/pim-sync.yaml`, the last one staged); none is this session's and none was read. One file of the tree was changed by a check of this report and restored: (d) item 5.

**Verified here** (all read-only, run in the minutes before 08:52 CET; the outputs are quoted as they came):

- Gatus on evo-x2, from `/proc`: pid 4023204 is `gatus-5.38.0`, `VmRSS` 54,960 kB, `VmHWM` 80,552 kB, 9 threads, started 842,580 s into an uptime of 897,733 s (about 15 h before the read). `pgrep -af gatus | scripts/redact-argv.sh` showed one more process of the set, pid 3828090: `gatus-alert-relay-1.1.0 -listen 127.0.0.1:9411 ... -tq-url http://127.0.0.1:8112/api/v1/errors`, with the mute list of the Monitoring checks. `/proc/4023204/io` and `/var/lib/gatus/` answered `Permission denied` (the directory is the service user's).
- Memory and disk on three hosts. evo-x2, `/proc/meminfo`: `MemTotal` 129,963,376 kB, `MemAvailable` 66,000,912 kB. rpi3-dns (`ssh -n root@192.168.1.151`, rc 0): `MemTotal` 906,856 kB, `MemAvailable` 236,580 kB, `SwapTotal` 453,116 kB, `SwapFree` 333,472 kB, uptime 2,090,737 s, `/dev/mmcblk0p2` 30 G with 7.9 G used and 21 G free. broadwell (`ssh -n lars@192.168.1.47`, rc 0): `MemTotal` 8,007,452 kB, `MemAvailable` 7,180,980 kB, `SwapTotal` 4,003,324 kB, `/dev/sda2` 465 G with 453 G free.
- The tree at `13cf0fd1d`. `modules/nixos/services/gatus-config.nix`: 99 lines with `url`, 87 of them with a loopback literal (`127.0.0.1`, `localhost`, `[::1]`); the alert hook at line 54 is `http://127.0.0.1:${toString relayPort}/hook`; check URLs at lines 331 (cv `/health`), 501 (papdashboard ingest), 533 (caddy metrics), 539 (pocket-id healthz) and 555 (node-exporter metrics); `broadwellChecks` at line 306, its first check `broadwell SSH` at lines 308 to 310. `platforms/nixos/broadwell/watchdog.nix`: lines 9 and 10 (the header: one run a minute, it pings evo-x2, reaches its ssh port and asks the DNS virtual address for one name) and line 20 (the test's stand-ins: a ping, a dig, a tcp-probe and a curl that answer from files). `docs/agents/monitoring.md:41`: the laptop and evo-x2 are each other's witness (2026-12-29).
- A ratified plan or an open row on the placement: none. `rg -i gatus` over `docs/brainstorming/`, `docs/planning/`, `docs/todo/` and `docs/agents/monitoring.md`, crossed with rpi, broadwell, off-box, external, vantage, move and migrate, finds no row about moving Gatus off evo-x2; the nearest open row is the page-storm decision at `docs/todo/monitoring.md:176`.

**NOT verified here:**

- The size and the write rate of `gatus.db`: unreadable from the agent shell. The SD-card argument of the first answer rests on the rule and on the hot-db move, not on a measured byte rate.
- The endpoint count: 370 is the documented figure of 2026-12-25 (`docs/DOMAIN_LANGUAGE.md`), not re-evaluated.
- Which generated checks target the LAN address: inferred from Caddy binding 443 on the LAN address only (documented, live on 2026-10-16); the endpoints were not evaluated.
- The watchdog's script body: `scripts/broadwell-watchdog.sh` was not opened. Its probe list here is the module header and the domain language; the curl of line 20 is a stand-in of the test.
- The Pi at rest: what uses about 650 MiB of its 886 MiB, and whether its 442 MiB of swap is zram or on the card.
- Nothing was read per process on broadwell, and no TLS probe was tried from broadwell to Caddy.

## a) FULLY DONE

Answering only; nothing was built.

1. **The first question, answered: no move to the Pi.** Evidence: the three memory reads of the scope and the two documented thrashes of the board in December (a benchmark run of about two hours with keepalived in FAULT; a bare `nix` call that silenced the board for 2 h 12 min and ended in a global OOM kill). The legs: the Pi is the DNS failover peer, so an evo-x2 outage is when it must stay calm and when a Gatus there would run every check failing plus the alert burst; `gatus.db` is write-heavy SQLite that already had to leave the root disk of evo-x2 for a hot-db subvolume (`docs/todo/storage.md:160`), and the card is the one the SD-card discipline rule protects; the relay is loopback-bound to tq. Recommended instead: one HTTPS probe in the watchdog of broadwell, which has watched evo-x2 from off the box since 2026-12-29.
2. **The second question, answered: no full move to broadwell either.** Evidence: 87 of the 99 `url` lines of `gatus-config.nix` are loopback; the alert path is Gatus to the relay at `127.0.0.1` (line 54) to tq at `127.0.0.1:8112`; evo-x2's Gatus watches broadwell (`broadwellChecks`, line 306), so a Gatus living on broadwell could not page about its own host; broadwell is a two-core CI runner and the check door, three weeks into server duty. Verdict: the watchdog plus one HTTPS probe now; a second small Gatus there only if per-site off-box history is wanted.
3. **The pre-read before designing:** `docs/brainstorming/` and `docs/planning/` carry no ratified plan on Gatus placement, and no todo row covers it (scope).

Scope: no file, module or unit affected. All probe commands returned rc 0.

## b) PARTIALLY DONE

1. **The recommended probe is specified, not written.** What is known: what it should do (one TLS handshake against Caddy on the LAN address of evo-x2, with the server name of one canonical vHost and a short timeout), where it lands (`scripts/broadwell-watchdog.sh`, a new verdict word in `/var/lib/broadwell-watchdog/last-run`, a scenario leg in its test), and what it closes (the class of the 2026-12-15 wedge: port 80 answering, every 443 handshake queued, 1 h 47 min). What remains: the code, the leg and the runbook line. Blocker: the owner's yes (the session was asked a question, not for a change; question 1 of (g)). Effort: S.
2. **The off-box gap is read from the watchdog's header, not its script.** Remains: open `scripts/broadwell-watchdog.sh` and confirm the probe list and the binaries its unit can reach (the PATH trap of 2026-12-18). Blocker: none; not done because the session was told to report. Effort: S.
3. **The split of the check set is a line count, not an evaluation.** 87 of 99 counts lines, and the 99 include the alert hook and comment lines. Remains: one `nix eval` of `services.gatus.settings.endpoints` on evo-x2, with the URLs grouped as loopback, LAN and public. Blocker: none; a toplevel evaluation was not spent on a question. Effort: S to M.

## c) NOT STARTED

1. The HTTPS probe in the watchdog and its scenario leg: waiting on question 1 of (g). Priority: high if the owner wants the wedge class seen from off the box.
2. A second small Gatus on broadwell: waiting on question 2 of (g). Priority: the owner's.
3. An outside-in probe for reachability from the internet: waiting on question 3 of (g). Priority: the owner's; all three LAN boxes share the router and the ISP.
4. The record of the ruling: a bullet on why Gatus lives on evo-x2 in `docs/agents/monitoring.md`, and a `[decision]` row in `docs/todo/monitoring.md` until the owner rules. Not started because the ruling is open.
5. **Harvest: deliberately not harvested.** Every item of (f) is gated on one of the three answers of (g); a row minted now would be rewritten or closed at the first answer, and the queue's intake rule asks to close as many rows as one mints. The one item with a home already (the page deduplication between the probe and evo-x2's own wedge check) belongs under the open decision row at `docs/todo/monitoring.md:176` once the probe is approved.

## d) TOTALLY FUCKED UP!

Nothing is broken. The session changed nothing, so it broke nothing. What was wrong in its own work:

1. **The first answer argued a load it had not measured.** It weighed the Pi with "370 failing checks plus the Discord alert burst" while the measurement, in the same batch, said Gatus itself holds 55 MB RSS and 80 MB peak: the steady-state cost would have fit the board. The verdict stands on the other legs (231 MiB available with 117 MiB already in swap at rest; two thrashes; the card; the failover role), but the burst leg is an estimate. Severity: low, the recommendation holds. Root cause: the argument was framed before the reading came back. Mitigation: this report weighs the legs; the next design question gets its probes first.
2. **A documented count was quoted as current.** 370 endpoints is the figure of 2026-12-25. Severity: low.
3. **The session-start discipline was skipped.** No `scripts/session-start-probe.sh`, no boot id and no HEAD pin at the start; HEAD was pinned at report time only. Severity: low for a read-only session; still a miss of the rule of 2026-11-26.
4. **"Move broadwell?" was read as "move Gatus to broadwell", and that reading was not confirmed.** If the question meant something else, item 2 of (a) answers a question that was not asked. Severity: low; the owner can correct it.
5. **A check of this report overwrote a tracked ledger of another session.** `docs-gates freshness . --pre-flight`, run to learn how the gate judges a section (f) line, rewrites `.docs-gates-preflight.json`, the land-parity ledger of the last SAFE pre-flight batch (local editor state by the gate's own note, but tracked since before this session: commits of 2026-12-30 at 18:14 and 19:32). My call replaced the record of 2026-12-16 (six rows of the memory review) with my test line, and the auto-commit daemon committed that at 09:29:16 (`98ccb88a9`). Severity: medium while it stood (a `--land-parity` run of that session would have named its rows missing). Root cause: a state-writing tool run in the shared tree to learn a marker. Mitigation: my diff reverse-applied at about 09:33 and verified identical to the record before the call (`git diff --quiet '98ccb88a9^' -- .docs-gates-preflight.json`); the daemon carries the restore. The tracked state of the file is older than this session and stays: (f) item 13.

## e) WHAT WE SHOULD IMPROVE

1. **The off-box watcher has no HTTP leg.** Impact: the wedge class is invisible to ping, SSH and DNS; on 2026-12-15 it lasted 1 h 47 min. Fix: the probe of (b) item 1, with the watchdog's own guard as its deduplication (three bad runs, then a page every half hour, one page on recovery).
2. **The placement question has no recorded answer.** Impact: every session asked again re-derives it. Fix: one bullet in `docs/agents/monitoring.md` once the owner rules (loopback-bound checks, the relay and tq on loopback, the mutual witness, the Pi as the failover peer under SD-card discipline, broadwell as the witness), and a `[decision]` row in `docs/todo/monitoring.md` until then.
3. **The check set is only grepped.** Impact: a placement or a split is argued from line counts. Fix: evaluate the endpoints once and write the three counts into the same bullet.
4. **`gatus.db` is unmeasured.** Impact: retention and placement questions have no number. Fix: two textfile gauges from the existing collectors, the size of the database and the write bytes of the unit.
5. **Measure before arguing.** The memory leg of the first answer was framed from the check count before the reading arrived. Fix: probes first, the argument after both readings of a batch are in.
6. **The session-start probe is skipped on question-only sessions.** Fix: run it anyway (read-only, exit 0 always), or say in the answer that it was skipped.

## f) UP TO 50 THINGS TO GET DONE NEXT

Thirteen, all from this session; the first four are the probe, the rest hang on the owner's answers. None is harvested (see (c) item 5).

1. **Add one HTTPS probe to `scripts/broadwell-watchdog.sh`**: a TLS handshake against Caddy on the LAN address of evo-x2 with the server name of one canonical vHost and a short timeout; a new verdict word in `last-run`; a line in the page that names the probe. Impact: High. Effort: S. Category: Feature. Gated on (g) question 1.
2. **Add two scenario legs to the watchdog's test**: a stand-in that answers port 80 and hangs the 443 handshake (a bad run), and one that completes the handshake (a good run). Impact: High. Effort: S. Category: Quality.
3. **Settle the page deduplication between the probe and evo-x2's own check "Caddy TLS Handshake (the wedge)"** while both watchers live; it belongs under the open decision row at `docs/todo/monitoring.md:176`. Impact: Medium. Effort: S. Category: Design.
4. **Open `scripts/broadwell-watchdog.sh` and confirm its probe list and the binaries its unit can reach** (openssl or curl by store path). Impact: Medium. Effort: S. Category: Verification.
5. **Record the ruling** in `docs/agents/monitoring.md` (why Gatus lives on evo-x2) and as a `[decision]` row in `docs/todo/monitoring.md` until it is given. Impact: Medium. Effort: S. Category: Documentation.
6. **Evaluate `services.gatus.settings.endpoints` on evo-x2 and count loopback, LAN and public URLs.** Impact: Medium. Effort: S to M. Category: Documentation.
7. **Publish the size of `gatus.db` and the write bytes of the Gatus unit as textfile gauges.** Impact: Medium. Effort: S. Category: Monitoring.
8. **Decide on a second small Gatus on broadwell** (per-site off-box history against a second service and double pages). Impact: Medium. Effort: M. Category: Feature. Gated on (g) question 2.
9. **Decide on an outside-in probe** for reachability from the internet. Impact: Medium. Effort: M. Category: Feature. Gated on (g) question 3.
10. **If 9 is yes: choose the vantage and the alert route** (a hosted probe, its cost, which names it watches). Impact: Medium. Effort: M. Category: Feature. Owner.
11. **Read the Pi's memory per process**: 231 MiB available and 117 MiB in swap at rest on an 886 MiB board, with a memory-capped Helium in tree and labwc. A read-only breakdown first. Impact: Medium. Effort: S. Category: Investigation.
12. **Read whether the Pi's swap is zram or on the card**, and its write class: the swap is a second writer on the SD card the first answer wants to protect. Impact: Low. Effort: S. Category: Verification.
13. **Untrack `.docs-gates-preflight.json` and add it to `.gitignore`**: the land-parity ledger is local editor state (the gate's own note), and while it is tracked every session's pre-flight overwrites the last record and the daemon commits it ((d) item 5). Impact: Medium. Effort: S. Category: Cleanup.

## g) QUESTIONS FOR THE OWNER (up to 3)

1. **Should the HTTPS probe go into broadwell's watchdog now?** Everything needed to write it is known; what cannot be decided here is a change to a running service, asked for as an opinion.
2. **Do you want per-site off-box history (a second small Gatus on broadwell), knowing it pages twice with evo-x2's Gatus for every site outage while evo-x2 is alive, unless the two are deduplicated?** This is a choice about alert noise that only the owner holds.
3. **Should "reachable from the internet" be monitored at all, and which public names must be up for outsiders?** All three LAN boxes share the router and the ISP, so no read of the tree or of the boxes can answer it, and whether a hosted probe is worth its cost is the owner's call.

## Self-review

**What did you forget?**

- `modules/nixos/services/gatus-coverage-audit.nix`: the evaluation gate that makes every in-use port of evo-x2 a Gatus check. It is a fourth reason a Gatus elsewhere cannot replace the one on evo-x2 (the audit reads evo-x2's configuration), and neither answer named it.
- The flap guard: a probe on broadwell pages outside the flap window and rearm guard of `gatus-alert-relay`. The watchdog's own three-run rule stands in; the first answer did not say so.
- The Pi's swap as a second writer on its card (442 MiB, 117 MiB in use at the read); it belongs in the SD-wear leg of the first answer.
- The one thing in favour of the Pi: its own dnsblockd would let a Gatus there resolve names during an evo-x2 outage. The answer dismissed the host without saying what it had going for it.
- The open decision row at `docs/todo/monitoring.md:176` (the page storm), which is where the deduplication question of the probe belongs; the answers did not know of it.
- The session-start probe and a HEAD pin at the start.
- That `docs-gates freshness --pre-flight` writes a ledger into the tree: run as a probe for a marker, it overwrote another session's record ((d) item 5).

**What could you have done better?**

- Measure first, then argue: the memory leg of the first answer was framed before the 55 MB reading came back.
- Count the real endpoints by evaluation instead of grepping lines.
- Open the watchdog's script instead of trusting its header.
- Read the Pi's swap type and its process list while on the box; both were one more line in the same ssh.
- Confirm what "Move broadwell?" meant before answering it.
- Read the gate's usage to the end before running it: `--land-parity` names the ledger the pre-flight writes; I ran it in the shared tree without weighing what it writes.

**What could you still improve?**

- The six items of (e), in that order; the first is the probe, which waits on question 1 of (g).
- The report discipline of a question-only session: run the session-start probe, pin HEAD at the start, and state the limits of each reading in the answer itself rather than in the report that follows.

## Sources

- Live reads of this session: the commands and outputs of the scope.
- `modules/nixos/services/gatus-config.nix` lines 54, 300 to 310, 331, 501, 533, 539, 555.
- `platforms/nixos/broadwell/watchdog.nix` lines 9, 10, 20.
- `docs/agents/monitoring.md` line 41; `docs/todo/monitoring.md` line 176; `docs/todo/storage.md` line 160; `docs/DOMAIN_LANGUAGE.md` (Gatus, rpi3-dns, SD card discipline, off-box watchdog).
- `.docs-gates-preflight.json`: read in its three states (before my call, after it, restored); commits `8b035ad86` and `6bcffac3e` (2026-12-30), `98ccb88a9` (2026-12-31 09:29:16).
